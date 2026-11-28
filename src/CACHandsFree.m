//
//  CACHandsFree.m
//  免提接听
//
//  设计要点（与之前论证的方案一致）：
//  1. 只在 InCallService 进程做事 —— 来电界面（锁屏 / 解锁）都在这个进程渲染。
//  2. 完全不修改 / 不隐藏系统原生控件，只在它的 superview 里「加兄弟视图」：
//       · 锁屏：找到 PHActionSlider（滑动来接听），在其正下方加一条「免提接听」滑块；
//       · 解锁：找到接听/拒接按钮条（PHBottomBar），在两颗圆钮中间加黄色「接听免提」键。
//     开关一关，把我们加的视图 removeFromSuperview，系统界面立刻恢复原样。
//  3. 触发顺序：先打「本通强制免提」标记（CACAudioRoute 里的全局），再调系统原生接听逻辑。
//     复用原生接听 = 走 Apple 自己的路径，比自己调私有 API 可靠得多；多层 fallback 兜底。
//  4. 优先级：通话中用户手动切音路 > 本通免提接听覆盖 > 原有「来电」设置；拨出永远不受影响。
//
//  ★ 所有私有 API 调用一律 @try/@catch + respondsToSelector，任何一步失败都不动系统 UI。
//

#import "CACHandsFree.h"
#import "CACPrefs.h"
#import "CACAudioRoute.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// 私有/运行时选择器：ARC 无法静态判断返回值所有权，这条告警没有意义
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"

/// 编译期声明（运行期由 CallKit 提供）。Class 变量上直接 alloc/init 时，
/// 编译器不知道这两个初始化方法的签名，必须显式告诉它。
@interface NSObject (CACCallKitInitShim)
- (instancetype)initWithCallUUID:(id)uuid muted:(BOOL)muted;
- (instancetype)initWithActions:(NSArray *)actions;
@end

static NSString *const kHFLockKey   = @"handsFreeLock";    // 锁屏免提接听
static NSString *const kHFUnlockKey = @"handsFreeUnlock";  // 解锁免提接听
static NSString *const kHFMuteLockKey   = @"handsFreeMuteLock";    // 锁屏免提静音
static NSString *const kHFMuteUnlockKey = @"handsFreeMuteUnlock";  // 解锁免提静音

static NSTimer *gHFTimer       = nil;
static BOOL     gHFInstalled   = NO;
static BOOL     gHFVideoSkip   = NO;      // ★ v0.9.231：视频通话期间只记录一次
static BOOL     gHFLogged      = NO;      // 类/方法探测日志只写一次
static BOOL     gHFTreeDumped   = NO;      // 本通来电视图树只 dump 一次
static NSInteger gHFAnswerSeq  = 0;       // 本通已触发次数（防止重复接听）

// 我们加的视图（静态持有，重建即弃）
static UIView *gLockSliderView  = nil;
static UIView *gLockNativeRef   = nil;    // 原生 slider（用于判断是否需要重排）
static UIView *gUnlockBtnView   = nil;
static UIView *gUnlockNativeRef = nil;    // 原生按钮条

// ★ 0.9.262 免提静音：锁屏顶部那排中间一颗 + banner 挂断键左侧一颗
static UIView *gMuteLockBtn      = nil;
static UIView *gMuteLockNativeRef = nil;
static UIView *gMuteUnlockBtn    = nil;
// banner 三键排版：挪动原生红/绿键腾出中间位置，记录原 frame 供还原
static UIView *gUnlockOrigDeclineView  = nil;
static UIView *gUnlockOrigAnswerView   = nil;
static CGRect  gUnlockOrigDeclineFrame;  // 零初始化
static CGRect  gUnlockOrigAnswerFrame;   // 零初始化

// 我们加的视图 tag —— 扫视图树时靠它区分「我们的」和「系统的」
static const NSInteger kHFTagSlider = 0x4C4B0001;  // LK
static const NSInteger kHFTagButton = 0x4C4B0002;  // BT
static const NSInteger kHFTagMute   = 0x4C4B0003;  // MT（免提静音）

#pragma mark - 日志（多路径）

static void CACHFLog(NSString *fmt, ...) {
    @autoreleasepool {
        va_list ap;
        va_start(ap, fmt);
        NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%.0f [hf] %@\n",
                          [[NSDate date] timeIntervalSince1970], s ?: @""];
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
        NSArray<NSString *> *paths = @[
            [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-hf.log"],
            @"/var/mobile/Media/cac-hf.log",
        ];
        for (NSString *p in paths) {
            @try {
                NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
                if (fh) { [fh seekToEndOfFile]; [fh writeData:d]; [fh closeFile]; }
                else { [d writeToFile:p atomically:YES]; }
            } @catch (NSException *e) {}
        }
    }
}

#pragma mark - 窗口 / 视图树工具

static NSArray<UIWindow *> *CACHFWindows(void) {
    NSMutableArray<UIWindow *> *all = [NSMutableArray array];
    @try {
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                [all addObjectsFromArray:((UIWindowScene *)sc).windows];
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        [all addObjectsFromArray:[UIApplication sharedApplication].windows];
#pragma clang diagnostic pop
    } @catch (NSException *e) {}
    return all;
}

/// ★ v0.9.231：当前是否有「视频」通话（含视频来电）。
///
/// 为什么要问这一句：这套免提 UI 是照**音频通话**的界面（PHActionSlider / PHBottomBar）
/// 做的，而 CallKit 的**视频**通话是另一套界面（本地预览 + 视频控件）。以前不区分，
/// 视频来电时照样往窗口里塞黑底滑块、还会去挪原生按钮 —— 微信视频来电「黑屏 / 看不到
/// 界面」就是在这条路径上被我们插手的。视频通话一律不碰，系统怎么画就怎么画。
/// ★ v0.9.235：视图层兜底判定（见 CACHFWindowLooksLikeVideo 的实现）。
static BOOL CACHFWindowLooksLikeVideo(void);

static BOOL CACHFAnyVideoCall(void) {
    // ★ v0.9.235：先看界面本身。
    //   TUCallCenter 在第三方视频来电的锁屏界面里可能拿不到当前 call，
    //   只看 hasVideo 会漏判；随后 CACHFTick 会往视频窗口塞黑底滑块、
    //   挪原生按钮，微信视频来电就会被搞成「看不到界面」。
    if (CACHFWindowLooksLikeVideo()) return YES;
    @try {
        Class cc = NSClassFromString(@"TUCallCenter");
        if (!cc) return NO;
        SEL sh = NSSelectorFromString(@"sharedInstance");
        if (![cc respondsToSelector:sh]) return NO;
        id center = nil;
        @try { center = [cc performSelector:sh]; } @catch (NSException *e) {}
        if (!center) return NO;
        NSArray *calls = nil;
        for (NSString *k in @[@"currentAudioAndVideoCalls", @"currentCalls", @"calls"]) {
            @try {
                id v = [center valueForKey:k];
                if ([v isKindOfClass:[NSArray class]] && [(NSArray *)v count]) { calls = v; break; }
            } @catch (NSException *e) {}
        }
        for (id c in calls) {
            @try { if ([[c valueForKey:@"hasVideo"] boolValue]) return YES; } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}
    return NO;
}

static UIView *CACHFFindByClass(UIView *root, NSString *cls, int depth) {
    if (!root || depth > 40) return nil;
    if ([NSStringFromClass([root class]) isEqualToString:cls]) return root;
    for (UIView *v in root.subviews) {
        UIView *r = CACHFFindByClass(v, cls, depth + 1);
        if (r) return r;
    }
    return nil;
}

/// ★ v0.9.235：从界面本身判断当前是不是视频来电/视频通话。
/// 这几个类与官方原版（CallAssist 2.9.7）hook 的视频 VoIP 类是同一组：
/// VideoVoipReceiverView / VideoVoipCallerView / VoIPReceiverViewController /
/// VoIPCallerViewController。它们只在视频通话时出现，命中就绝不插免提控件。
static BOOL CACHFWindowLooksLikeVideo(void) {
    static NSArray<NSString *> *kVideoClasses = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        kVideoClasses = @[ @"VideoVoipReceiverView", @"VideoVoipCallerView",
                           @"VoIPReceiverViewController", @"VoIPCallerViewController",
                           @"PHVideoCallViewController", @"PHVideoCallControlsView" ];
    });

    for (UIWindow *w in CACHFWindows()) {
        if (w.hidden || w.alpha < 0.05) continue;
        NSString *vcName = NSStringFromClass([w.rootViewController class]);
        for (NSString *cn in kVideoClasses) {
            if ([vcName isEqualToString:cn]) return YES;
            if (CACHFFindByClass(w, cn, 0)) return YES;
        }
    }
    return NO;
}

/// 递归找所有同类视图（ignature: 不需要顺序，够用即可）
static void CACHFCollectByClass(UIView *root, NSString *cls, NSMutableArray<UIView *> *out, int depth) {
    if (!root || depth > 40 || out.count >= 24) return;
    if ([NSStringFromClass([root class]) isEqualToString:cls]) [out addObject:root];
    for (UIView *v in root.subviews) CACHFCollectByClass(v, cls, out, depth + 1);
}

static NSString *CACHFViewText(UIView *v) {
    NSMutableString *s = [NSMutableString string];
    if (v.accessibilityLabel.length)      [s appendFormat:@" lab='%@'", v.accessibilityLabel];
    if (v.accessibilityIdentifier.length) [s appendFormat:@" id='%@'", v.accessibilityIdentifier];
    if (v.accessibilityHint.length)       [s appendFormat:@" hint='%@'", v.accessibilityHint];
    if ([v respondsToSelector:NSSelectorFromString(@"controlType")]) {
        @try {
            id t = [v valueForKey:@"controlType"];
            if (t) [s appendFormat:@" ct=%@", t];
        } @catch (NSException *e) {}
    }
    return s;
}

static BOOL CACHFTextHasAnswer(NSString *s) {
    NSString *l = s.lowercaseString;
    return ([l containsString:@"接听"] || [l containsString:@"answer"] ||
            [l containsString:@"接聽"]);
}

static BOOL CACHFTextHasDecline(NSString *s) {
    NSString *l = s.lowercaseString;
    return ([l containsString:@"拒绝"] || [l containsString:@"拒接"] ||
            [l containsString:@"挂断"] || [l containsString:@"decline"] ||
            [l containsString:@"reject"] || [l containsString:@"end call"]);
}

#pragma mark - 一次性 API 探测（写日志，真机对照用）

static void CACHFDumpAPIs(void) {
    if (gHFLogged) return;
    gHFLogged = YES;
    CACHFLog(@"[api] === 开始探测接听相关类/方法 ===");
    NSArray<NSString *> *names = @[
        @"PHActionSlider", @"PHBottomBar", @"PHBottomBarButton",
        @"PHAudioControlsButton", @"PHAudioCallControlsView",
        @"PHInCallRootViewController", @"PHAudioCallViewController",
        @"TUCall", @"TUCallCenter",
    ];
    NSArray<NSString *> *wanted = @[
        @"answerIncomingCallWithBehavior:", @"answerCall:", @"answerWithRequest:",
        @"actionSliderDidCompleteSlide:", @"actionSliderDidBeginSlide:",
        @"_acceptButton", @"acceptButton", @"controlType",
    ];
    for (NSString *n in names) {
        Class c = NSClassFromString(n);
        if (!c) { CACHFLog(@"[api] %@ = 不存在", n); continue; }
        NSMutableArray<NSString *> *m = [NSMutableArray array];
        unsigned int cnt = 0;
        Method *ms = class_copyMethodList(c, &cnt);
        for (unsigned int i = 0; i < cnt; i++) {
            NSString *sel = NSStringFromSelector(method_getName(ms[i]));
            for (NSString *w in wanted) if ([sel isEqualToString:w]) { [m addObject:sel]; break; }
        }
        if (ms) free(ms);
        CACHFLog(@"[api] %@ 命中方法=[%@]", n,
                 m.count ? [m componentsJoinedByString:@", "] : @"(无)");
    }
}

#pragma mark - 原生接听：模拟点击（最可靠，走 Apple 自己的路径）

/// 在视图树里找「看起来像接听键」的 UIControl，模拟一次 TouchUpInside
static BOOL CACHFAnswerByControl(UIView *root, int depth, BOOL answerOnly) {
    if (!root || depth > 30) return NO;
    if ([root isKindOfClass:[UIControl class]] && !root.hidden && root.alpha > 0.05) {
        UIControl *c = (UIControl *)root;
        if (c.tag != kHFTagButton && c.tag != kHFTagSlider) {
            NSString *txt = CACHFViewText(c);
            if (answerOnly && CACHFTextHasAnswer(txt)) {
                [c sendActionsForControlEvents:UIControlEventTouchUpInside];
                CACHFLog(@"[ans] 模拟点击接听键 %@ %@", NSStringFromClass([c class]), txt);
                return YES;
            }
            // KVC 取 PHActionSlider 的 _acceptButton
            for (NSString *k in @[@"_acceptButton", @"acceptButton"]) {
                @try {
                    id acc = [c valueForKey:k];
                    if ([acc isKindOfClass:[UIControl class]]) {
                        [(UIControl *)acc sendActionsForControlEvents:UIControlEventTouchUpInside];
                        CACHFLog(@"[ans] 模拟点击 slider.%@ → %@", k, NSStringFromClass([acc class]));
                        return YES;
                    }
                } @catch (NSException *e) {}
            }
        }
    }
    for (UIView *v in root.subviews) {
        if (CACHFAnswerByControl(v, depth + 1, answerOnly)) return YES;
    }
    return NO;
}

/// 直接调 slider delegate 的 actionSliderDidCompleteSlide:
static BOOL CACHFAnswerBySliderDelegate(UIWindow *win) {
    NSMutableArray<UIView *> *sliders = [NSMutableArray array];
    CACHFCollectByClass(win, @"PHActionSlider", sliders, 0);
    for (UIView *s in sliders) {
        id del = nil;
        @try { del = [s valueForKey:@"delegate"]; } @catch (NSException *e) {}
        if (!del) @try { del = [s valueForKey:@"_delegate"]; } @catch (NSException *e) {}
        SEL sel = NSSelectorFromString(@"actionSliderDidCompleteSlide:");
        if (del && [del respondsToSelector:sel]) {
            @try {
                ((void (*)(id, SEL, id))[del methodForSelector:sel])(del, sel, s);
                CACHFLog(@"[ans] 调 delegate actionSliderDidCompleteSlide: (%@)", NSStringFromClass([del class]));
                return YES;
            } @catch (NSException *e) {
                CACHFLog(@"[ans] delegate 调用异常 %@", e.reason ?: @"?");
            }
        }
    }
    return NO;
}

/// PHBottomBar 的 answerCall:
static BOOL CACHFAnswerByBottomBar(UIWindow *win) {
    NSMutableArray<UIView *> *bars = [NSMutableArray array];
    CACHFCollectByClass(win, @"PHBottomBar", bars, 0);
    for (UIView *b in bars) {
        for (NSString *sn in @[@"answerCall:", @"answerWithRequest:"]) {
            SEL sel = NSSelectorFromString(sn);
            if ([b respondsToSelector:sel]) {
                @try {
                    // 两个签名都是单对象参数；传 nil 让系统自己取当前来电
                    ((void (*)(id, SEL, id))[b methodForSelector:sel])(b, sel, nil);
                    CACHFLog(@"[ans] 调 PHBottomBar %@", sn);
                    return YES;
                } @catch (NSException *e) {
                    CACHFLog(@"[ans] %@ 异常 %@", sn, e.reason ?: @"?");
                }
            }
        }
    }
    return NO;
}

/// TUCall 的 answerIncomingCallWithBehavior:（行为传 0 = 普通音频接听）
static BOOL CACHFAnswerByTUCall(void) {
    Class cc = NSClassFromString(@"TUCallCenter");
    if (!cc || ![cc respondsToSelector:NSSelectorFromString(@"sharedInstance")]) return NO;
    id center = nil;
    @try { center = [cc performSelector:NSSelectorFromString(@"sharedInstance")]; } @catch (NSException *e) {}
    if (!center) return NO;
    id call = nil;
    for (NSString *sn in @[@"frontmostCall", @"currentCall"]) {
        @try {
            if ([center respondsToSelector:NSSelectorFromString(sn)]) {
                call = [center performSelector:NSSelectorFromString(sn)];
            }
        } @catch (NSException *e) {}
        if (call) break;
    }
    if (!call) return NO;
    SEL sel = NSSelectorFromString(@"answerIncomingCallWithBehavior:");
    if (![call respondsToSelector:sel]) return NO;
    @try {
        NSMethodSignature *sig = [call methodSignatureForSelector:sel];
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        [inv setTarget:call];
        [inv setSelector:sel];
        NSInteger behavior = 0;
        [inv setArgument:&behavior atIndex:2];
        [inv invoke];
        CACHFLog(@"[ans] 调 TUCall answerIncomingCallWithBehavior:0 (%@)", NSStringFromClass([call class]));
        return YES;
    } @catch (NSException *e) {
        CACHFLog(@"[ans] TUCall 接听异常 %@", e.reason ?: @"?");
        return NO;
    }
}

/// 真正执行接听：找窗口 → 按可靠性顺序尝试（免提标记由调用方先打）
static void CACHFAnswerNow(NSString *from) {
    (void)from;

    // ② 找窗口
    UIWindow *win = nil;
    for (UIWindow *w in CACHFWindows()) {
        if (w.hidden || w.alpha < 0.05) continue;
        if (CACHFFindByClass(w, @"PHActionSlider", 0) ||
            CACHFFindByClass(w, @"PHBottomBar", 0) ||
            CACHFFindByClass(w, @"PHAudioControlsButton", 0)) {
            win = w;
            break;
        }
    }
    if (!win) {
        CACHFLog(@"[ans] 找不到来电窗口，接听失败（免提标记已打，下通会复位）");
        return;
    }

    // ③ 依次尝试，成功即停
    if (CACHFAnswerByControl(win, 0, YES)) return;
    if (CACHFAnswerBySliderDelegate(win))    return;
    if (CACHFAnswerByBottomBar(win))         return;
    if (CACHFAnswerByTUCall())               return;
    CACHFLog(@"[ans] 所有接听路径都失败");
}

/// 总入口：先打强制免提标记，再按可靠性顺序尝试原生接听
static void CACHFTriggerAnswer(NSString *from) {
    gHFAnswerSeq++;
    CACHFLog(@"[ans] ★ 触发免提接听 from=%@ seq=%ld", from, (long)gHFAnswerSeq);

    // ① 打标记（必须在接听前）—— audio route 会在接通后强制切免提
    CACAudioRouteForceSpeakerForCurrentCall();

    CACHFAnswerNow(from);
}

#pragma mark - 免提静音：接听 + 强制外放 + 麦克风静音（v0.9.262）

/// 取当前来电的 TUCall（只服务系统电话；微信不在此列）。
static id CACHFCurrentCall(void) {
    @try {
        Class cc = NSClassFromString(@"TUCallCenter");
        if (!cc) return nil;
        SEL sh = NSSelectorFromString(@"sharedInstance");
        if (![cc respondsToSelector:sh]) return nil;
        id center = ((id (*)(id, SEL))[cc methodForSelector:sh])(cc, sh);
        if (!center) return nil;

        for (NSString *k in @[@"frontmostCall", @"currentCall"]) {
            SEL sel = NSSelectorFromString(k);
            if (![center respondsToSelector:sel]) continue;
            id c = ((id (*)(id, SEL))[center methodForSelector:sel])(center, sel);
            if (c) return c;
        }
        for (NSString *k in @[@"currentAudioAndVideoCalls", @"currentCalls"]) {
            id arr = nil;
            @try { arr = [center valueForKey:k]; } @catch (NSException *e) {}
            if ([arr isKindOfClass:[NSArray class]] && [(NSArray *)arr count])
                return [(NSArray *)arr firstObject];
        }
    } @catch (NSException *e) {
        CACHFLog(@"[mute] 取当前通话异常 %@", e.reason ?: @"?");
    }
    return nil;
}

/// 直接改 TUCall 的静音状态。
/// ★ 参数是 BOOL，必须按方法签名走 NSInvocation —— 标量参数不能走 performSelector:。
static BOOL CACHFMuteViaTUCall(id call, BOOL muted) {
    for (NSString *sn in @[@"setMuted:", @"setMuted:reason:"]) {
        SEL sel = NSSelectorFromString(sn);
        if (![call respondsToSelector:sel]) continue;
        @try {
            NSMethodSignature *sig = [call methodSignatureForSelector:sel];
            if (!sig) continue;
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setTarget:call];
            [inv setSelector:sel];
            BOOL v = muted;
            [inv setArgument:&v atIndex:2];
            if (sig.numberOfArguments > 3) {
                NSString *reason = @"callassist";
                [inv setArgument:&reason atIndex:3];
            }
            [inv invoke];
            CACHFLog(@"[mute] TUCall %@ -> %d", sn, (int)muted);
            return YES;
        } @catch (NSException *e) {
            CACHFLog(@"[mute] TUCall %@ 异常 %@", sn, e.reason ?: @"?");
        }
    }
    return NO;
}

/// 兜底：CallKit 公开事务（CXSetMutedCallAction），由系统电话 provider 执行。
static BOOL CACHFMuteViaCallKit(id call, BOOL muted) {
    id uuid = nil;
    for (NSString *k in @[@"callUUID", @"uniqueProxyIdentifierUUID", @"UUID"]) {
        @try { id v = [call valueForKey:k]; if (v) { uuid = v; break; } } @catch (NSException *e) {}
    }
    if (!uuid) { CACHFLog(@"[mute] 拿不到 callUUID，CallKit 路径跳过"); return NO; }
    Class ac = NSClassFromString(@"CXSetMutedCallAction");
    Class tc = NSClassFromString(@"CXTransaction");
    Class cc = NSClassFromString(@"CXCallController");
    if (!ac || !tc || !cc) { CACHFLog(@"[mute] 缺少 CallKit 类"); return NO; }
    @try {
        id action = [[ac alloc] initWithCallUUID:uuid muted:muted];
        if (!action) return NO;
        id tx = [[tc alloc] initWithActions:@[action]];
        id ctrl = [[cc alloc] init];
        SEL sel = NSSelectorFromString(@"requestTransaction:completion:");
        if (![ctrl respondsToSelector:sel]) return NO;
        NSMethodSignature *sig = [ctrl methodSignatureForSelector:sel];
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        [inv setTarget:ctrl];
        [inv setSelector:sel];
        [inv setArgument:&tx atIndex:2];
        void (^done)(NSError *) = ^(NSError *e) {
            CACHFLog(@"[mute] CXSetMutedCallAction muted=%d err=%@",
                     (int)muted, e.localizedDescription ?: @"nil");
        };
        [inv setArgument:&done atIndex:3];
        [inv invoke];
        return YES;
    } @catch (NSException *e) {
        CACHFLog(@"[mute] CallKit 异常 %@", e.reason ?: @"?");
        return NO;
    }
}

/// 接通瞬间 provider 可能还没准备好，失败就隔 0.8s 再试，最多 4 次。
static void CACHFAttemptMute(int attempt) {
    @autoreleasepool {
        id call = CACHFCurrentCall();
        if (!call) {
            CACHFLog(@"[mute] 第 %d 次：还拿不到通话对象", attempt);
            if (attempt < 5) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ CACHFAttemptMute(attempt + 1); });
            }
            return;
        }
        BOOL ok = CACHFMuteViaTUCall(call, YES);
        if (!ok) ok = CACHFMuteViaCallKit(call, YES);

        BOOL nowMuted = NO;
        @try { nowMuted = [[call valueForKey:@"muted"] boolValue]; } @catch (NSException *e) {}
        CACHFLog(@"[mute] 第 %d 次 结果 ok=%d nowMuted=%d", attempt, (int)ok, (int)nowMuted);

        if (!nowMuted && attempt < 4) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ CACHFAttemptMute(attempt + 1); });
        }
    }
}

static void CACHFTriggerMuteAnswer(NSString *from) {
    gHFAnswerSeq++;
    CACHFLog(@"[mute] ★ 触发免提静音 from=%@ seq=%ld", from, (long)gHFAnswerSeq);

    // ① 先打「本通强制免提」标记（必须在接听前）
    CACAudioRouteForceSpeakerForCurrentCall();
    // ② 走和免提接听完全相同的原生接听路径
    CACHFAnswerNow(from);
    // ③ 接通后再把麦克风静音
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ CACHFAttemptMute(1); });
}

#pragma mark - 自定义控件：锁屏「免提接听」滑块

@interface CACHFSlider : UIControl
@property (nonatomic, strong) UIView *knob;
@property (nonatomic, strong) UILabel *label;
@end

@implementation CACHFSlider

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.tag = kHFTagSlider;
    self.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.30];
    self.layer.cornerRadius = frame.size.height / 2.0;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = YES;

    UILabel *lab = [[UILabel alloc] initWithFrame:CGRectMake(48, 0,
                        frame.size.width - 96, frame.size.height)];
    lab.text = @"免提接听";
    lab.textColor = [UIColor whiteColor];
    lab.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    lab.textAlignment = NSTextAlignmentCenter;
    lab.userInteractionEnabled = NO;
    [self addSubview:lab];
    self.label = lab;

    CGFloat ks = frame.size.height - 6.0;
    UIView *knob = [[UIView alloc] initWithFrame:CGRectMake(3, 3, ks, ks)];
    knob.layer.cornerRadius = ks / 2.0;
    knob.backgroundColor = [UIColor colorWithRed:0.30 green:0.85 blue:0.40 alpha:1.0];
    knob.userInteractionEnabled = NO;
    UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectInset(knob.bounds, 7, 7)];
    if (@available(iOS 13.0, *)) {
        iv.image = [UIImage systemImageNamed:@"phone.fill"];
    }
    iv.tintColor = [UIColor whiteColor];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    [knob addSubview:iv];
    [self addSubview:knob];
    self.knob = knob;

    // ★ 不再用 UIPanGestureRecognizer：锁屏原生父视图/secure window 的手势会抢走它。
    //   直接 override touchesMoved 自己跟手指，系统手势抢不走。
    self.exclusiveTouch = YES;
    return self;
}

// 直接触摸跟踪状态
static CGPoint gHFSliderStart;
static BOOL    gHFSliderDragging = NO;

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];
    UITouch *t = touches.anyObject;
    gHFSliderStart = [t locationInView:self];
    gHFSliderDragging = YES;
    CACHFLog(@"[touch] began x=%.0f", gHFSliderStart.x);
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesMoved:touches withEvent:event];
    if (!gHFSliderDragging) return;
    UITouch *t = touches.anyObject;
    CGFloat dx = [t locationInView:self].x - gHFSliderStart.x;
    CGRect f = self.knob.frame;
    CGFloat maxX = self.bounds.size.width - f.size.width - 3.0;
    f.origin.x = MIN(maxX, MAX(3.0, 3.0 + dx));
    self.knob.frame = f;
    self.label.alpha = 1.0 - (f.origin.x - 3.0) / MAX(1.0, maxX) * 0.6;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];
    if (!gHFSliderDragging) return;
    gHFSliderDragging = NO;
    CGRect f = self.knob.frame;
    CGFloat maxX = self.bounds.size.width - f.size.width - 3.0;
    BOOL reached = (f.origin.x >= maxX * 0.60);
    CACHFLog(@"[touch] ended knobX=%.0f maxX=%.0f reached=%d",
             f.origin.x, maxX, (int)reached);
    f.origin.x = 3.0; self.knob.frame = f; self.label.alpha = 1.0;
    if (reached) CACHFTriggerAnswer(@"锁屏免提滑块");
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];
    CACHFLog(@"[touch] cancelled");
    gHFSliderDragging = NO;
    CGRect f = self.knob.frame; f.origin.x = 3.0; self.knob.frame = f;
    self.label.alpha = 1.0;
}

@end

#pragma mark - 自定义控件：解锁「接听免提」黄色按钮

// target/action 指向单例，避免在 C 函数里用 self
@interface CACHFButtonTarget : NSObject
+ (instancetype)shared;
- (void)tap;
- (void)tapMute;
@end
@implementation CACHFButtonTarget
+ (instancetype)shared {
    static CACHFButtonTarget *o = nil;
    static dispatch_once_t t; dispatch_once(&t, ^{ o = [CACHFButtonTarget new]; });
    return o;
}
- (void)tap { CACHFTriggerAnswer(@"解锁免提按钮"); }
- (void)tapMute { CACHFTriggerMuteAnswer(@"免提静音按钮"); }
@end

static UIButton *CACHFMakeUnlockButtonFixed(CGRect frame) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = kHFTagButton;
    b.frame = frame;
    b.backgroundColor = [UIColor colorWithRed:1.0 green:0.84 blue:0.0 alpha:1.0];
    b.layer.cornerRadius = frame.size.height / 2.0;
    b.clipsToBounds = YES;
    [b setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    [b setTitle:@"接听\n免提" forState:UIControlStateNormal];
    b.titleLabel.numberOfLines = 2;
    b.titleLabel.textAlignment = NSTextAlignmentCenter;
    b.titleLabel.font = [UIFont boldSystemFontOfSize:MAX(9, MIN(13, frame.size.height * 0.28))];
    [b addTarget:[CACHFButtonTarget shared]
          action:@selector(tap)
        forControlEvents:UIControlEventTouchUpInside];
    return b;
}

#pragma mark - 移除 / 摆放

static void CACHFRemoveLock(void) {
    if (gLockSliderView) {
        [gLockSliderView removeFromSuperview];
        gLockSliderView = nil;
        CACHFLog(@"[ui] 移除锁屏免提滑块");
    }
    gLockNativeRef = nil;
}

static void CACHFRemoveUnlock(void) {
    // 先还原被挪动过的系统原生按钮，界面立刻恢复原样
    if (gUnlockOrigDeclineView) {
        gUnlockOrigDeclineView.frame = gUnlockOrigDeclineFrame;
        gUnlockOrigDeclineView = nil;
    }
    if (gUnlockOrigAnswerView) {
        gUnlockOrigAnswerView.frame = gUnlockOrigAnswerFrame;
        gUnlockOrigAnswerView = nil;
    }
    if (gUnlockBtnView) {
        [gUnlockBtnView removeFromSuperview];
        gUnlockBtnView = nil;
        CACHFLog(@"[ui] 移除解锁免提按钮（原生键已还原）");
    }
    gUnlockNativeRef = nil;
}

/// 锁屏：在原生「滑动来接听」正下方加一条「免提接听」滑块
/// ★ 只按窗口底部判断，不用 parent.bounds（父视图可能只包住滑块本身）
static void CACHFPlaceLockSlider(UIView *native, UIWindow *win) {
    if (!native || !win) return;
    // ★ 不挂原生 slider 的父视图（可能禁交互/手势抢占），直接挂窗口最上层
    UIView *parent = win;
    CGRect nf = [native convertRect:native.bounds toView:win];
    if (nf.size.width < 120 || nf.size.height < 30) return;

    CGFloat h = 62.0;
    CGFloat gap = 12.0;
    CGRect f = CGRectMake(nf.origin.x, CGRectGetMaxY(nf) + gap,
                          nf.size.width, h);
    if (CGRectGetMaxY(f) > win.bounds.size.height - 8) {
        f.origin.y = nf.origin.y - gap - h;   // 下方没位置才放上面
        if (CGRectGetMinY(f) < 8) return;
    }

    BOOL needNew = !gLockSliderView ||
                   gLockSliderView.superview != parent ||
                   gLockNativeRef != native;
    if (needNew) {
        [gLockSliderView removeFromSuperview];
        gLockSliderView = [[CACHFSlider alloc] initWithFrame:f];
        [parent addSubview:gLockSliderView];
        [parent bringSubviewToFront:gLockSliderView];
        gLockNativeRef = native;
        CACHFLog(@"[ui] 放置锁屏免提滑块(挂窗口) frame=%@ native=%@ parentOld=%@ win=%@",
                 NSStringFromCGRect(f), NSStringFromCGRect(nf),
                 NSStringFromClass([native.superview class]),
                 NSStringFromClass([win class]));
    } else {
        gLockSliderView.frame = f;
        [parent bringSubviewToFront:gLockSliderView];
    }
}

/// 解锁/banner：把原生「拒绝」「接听」两颗键排到左右，中间插黄色「接听免提」
/// ★ 必须只认「当前可见」的键：系统还保留一套 84x84 大键在窗口外(y=-106)，
///   之前误选了它们，黄键被放到 y=-100 完全看不见。
static void CACHFPlaceUnlockButton(UIView *answer, UIView *decline) {
    UIView *parent = answer.superview;
    if (!parent || !decline || decline.superview != parent) return;

    CGRect ar = [answer convertRect:answer.bounds toView:parent];
    CGRect dr = [decline convertRect:decline.bounds toView:parent];

    CGFloat side = MIN(MIN(ar.size.width, ar.size.height),
                       MIN(dr.size.width, dr.size.height));
    side = MAX(36.0, MIN(44.0, side));
    CGFloat gap = 8.0;
    CGFloat left   = MIN(CGRectGetMinX(ar), CGRectGetMinX(dr));
    CGFloat right  = MAX(CGRectGetMaxX(ar), CGRectGetMaxX(dr));
    CGFloat cy     = (CGRectGetMidY(ar) + CGRectGetMidY(dr)) / 2.0;
    CGFloat total  = side * 3 + gap * 2;
    CGFloat x0     = (left + right - total) / 2.0;
    // ★ banner 的按钮实际挂在零尺寸 UILabel 下，bounds.width=0，不能按它钳制
    if (parent.bounds.size.width >= total + 8.0) {
        x0 = MAX(4.0, MIN(x0, parent.bounds.size.width - total - 4.0));
    }

    CGRect dFrame = CGRectMake(x0, cy - dr.size.height / 2.0,
                               dr.size.width, dr.size.height);
    CGRect yFrame = CGRectMake(x0 + side + gap, cy - side / 2.0, side, side);
    CGRect aFrame = CGRectMake(x0 + 2 * (side + gap), cy - ar.size.height / 2.0,
                               ar.size.width, ar.size.height);

    // 记下原始 frame（只记第一次），供关开关/通话结束时还原
    if (gUnlockOrigDeclineView != decline) {
        gUnlockOrigDeclineView  = decline;
        gUnlockOrigDeclineFrame = decline.frame;
    }
    if (gUnlockOrigAnswerView != answer) {
        gUnlockOrigAnswerView  = answer;
        gUnlockOrigAnswerFrame = answer.frame;
    }
    decline.frame = dFrame;
    answer.frame  = aFrame;

    BOOL needNew = !gUnlockBtnView ||
                   gUnlockBtnView.superview != parent ||
                   gUnlockNativeRef != answer;
    if (needNew) {
        [gUnlockBtnView removeFromSuperview];
        gUnlockBtnView = CACHFMakeUnlockButtonFixed(yFrame);
        [parent insertSubview:gUnlockBtnView aboveSubview:answer];
        gUnlockNativeRef = answer;
        CACHFLog(@"[ui] 放置banner黄键 frame=%@ 红=%@ 绿=%@ parent=%@",
                 NSStringFromCGRect(yFrame), NSStringFromCGRect(dFrame),
                 NSStringFromCGRect(aFrame), NSStringFromClass([parent class]));
    } else {
        gUnlockBtnView.frame = yFrame;
    }
}

/// 控件是否真的落在窗口可见区（排除系统留在窗口外的那一套大按钮）
static BOOL CACHFOnScreen(UIView *v, UIWindow *win) {
    if (!v || v.hidden || v.alpha <= 0.05) return NO;
    CGRect r = [v convertRect:v.bounds toView:win];
    return CGRectIntersectsRect(r, win.bounds) &&
           CGRectGetMinY(r) < CGRectGetMaxY(win.bounds) - 2 &&
           CGRectGetMaxY(r) > 2;
}

static UIView *CACHFPickSmallest(NSArray<UIView *> *a) {
    UIView *best = nil;
    CGFloat minArea = CGFLOAT_MAX;
    for (UIView *v in a) {
        CGFloat area = v.bounds.size.width * v.bounds.size.height;
        if (area < minArea) { minArea = area; best = v; }
    }
    return best;
}

/// 全窗口递归找「可见的」接听键 / 拒绝键，取尺寸最小那对（banner 里的 40x40）
static void CACHFCollectVisibleButtons(UIView *root, UIWindow *win,
                                       NSMutableArray<UIView *> *ans,
                                       NSMutableArray<UIView *> *dec, int depth) {
    if (!root || depth > 24) return;
    if ([root isKindOfClass:[UIControl class]] &&
        root.tag != kHFTagButton && root.tag != kHFTagSlider &&
        CACHFOnScreen(root, win)) {
        NSString *t = CACHFViewText(root);
        if (CACHFTextHasAnswer(t))  [ans addObject:root];
        if (CACHFTextHasDecline(t)) [dec addObject:root];
    }
    for (UIView *v in root.subviews)
        CACHFCollectVisibleButtons(v, win, ans, dec, depth + 1);
}

static void CACHFFindAnswerPair(UIWindow *win, UIView **answer, UIView **decline) {
    *answer = nil; *decline = nil;
    if (!win) return;
    NSMutableArray<UIView *> *ans = [NSMutableArray array];
    NSMutableArray<UIView *> *dec = [NSMutableArray array];
    CACHFCollectVisibleButtons(win, win, ans, dec, 0);
    *answer  = CACHFPickSmallest(ans);
    *decline = CACHFPickSmallest(dec);
}

#pragma mark - 免提静音控件（v0.9.262）

/// 锁屏来电顶部那排的样式：图标在上、单行文字在下，透明底，不挡壁纸。
@interface CACHFMuteTile : UIControl
@end

@implementation CACHFMuteTile

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.tag = kHFTagMute;
    self.backgroundColor = [UIColor clearColor];
    self.accessibilityLabel = @"免提静音";
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.userInteractionEnabled = YES;

    CGFloat w = frame.size.width;
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:26
                                                        weight:UIImageSymbolWeightRegular];
    UIImage *img = [UIImage systemImageNamed:@"speaker.wave.2.fill" withConfiguration:cfg];
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.tintColor = [UIColor whiteColor];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.userInteractionEnabled = NO;
    iv.frame = CGRectMake((w - 34.0) / 2.0, 12.0, 34.0, 30.0);
    [self addSubview:iv];

    UILabel *lab = [[UILabel alloc] initWithFrame:CGRectMake(0, CGRectGetMaxY(iv.frame) + 2.0, w, 20.0)];
    lab.text = @"免提静音";
    lab.textColor = [UIColor whiteColor];
    lab.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    lab.textAlignment = NSTextAlignmentCenter;
    lab.userInteractionEnabled = NO;
    [self addSubview:lab];

    [self addTarget:[CACHFButtonTarget shared]
             action:@selector(tapMute)
   forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];
    self.alpha = 0.55;
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];
    self.alpha = 1.0;
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];
    self.alpha = 1.0;
}

@end

static void CACHFRemoveMuteLock(void) {
    if (gMuteLockBtn) {
        [gMuteLockBtn removeFromSuperview];
        gMuteLockBtn = nil;
        CACHFLog(@"[ui] 移除锁屏免提静音");
    }
    gMuteLockNativeRef = nil;
}

static void CACHFRemoveMuteUnlock(void) {
    if (gMuteUnlockBtn) {
        [gMuteUnlockBtn removeFromSuperview];
        gMuteUnlockBtn = nil;
        CACHFLog(@"[ui] 移除解锁免提静音");
    }
}

/// 锁屏：插在「提醒我 / 信息」两颗 84pt 圆钮正中间。
/// 这两颗的 accessibilityLabel 是空的，只能靠类名 PHBottomBarSupplementalButton + 屏幕位置认。
static void CACHFPlaceMuteLock(UIWindow *win) {
    if (!win) { CACHFRemoveMuteLock(); return; }
    NSMutableArray<UIView *> *all = [NSMutableArray array];
    CACHFCollectByClass(win, @"PHBottomBarSupplementalButton", all, 0);

    NSMutableArray<UIView *> *vis = [NSMutableArray array];
    for (UIView *v in all) {
        if (v.tag == kHFTagMute) continue;
        if (v.hidden || v.alpha <= 0.05) continue;
        if (!CACHFOnScreen(v, win)) continue;
        [vis addObject:v];
    }
    if (vis.count < 2) { CACHFRemoveMuteLock(); return; }

    [vis sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat ax = [a convertRect:a.bounds toView:win].origin.x;
        CGFloat bx = [b convertRect:b.bounds toView:win].origin.x;
        if (ax < bx) return NSOrderedAscending;
        if (ax > bx) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    UIView *left  = vis.firstObject;
    UIView *right = vis.lastObject;
    CGRect lr = [left convertRect:left.bounds toView:win];
    CGRect rr = [right convertRect:right.bounds toView:win];
    CGFloat side = MIN(lr.size.width, rr.size.width);
    if (side < 60) { CACHFRemoveMuteLock(); return; }

    CGFloat midX = (CGRectGetMidX(lr) + CGRectGetMidX(rr)) / 2.0;
    CGFloat free = CGRectGetMinX(rr) - CGRectGetMaxX(lr);
    CGFloat s2 = side;
    if (free > 12 && free < side) s2 = MAX(56.0, free - 8.0);
    CGRect f = CGRectMake(midX - s2 / 2.0,
                          lr.origin.y + (lr.size.height - s2) / 2.0, s2, s2);

    BOOL needNew = !gMuteLockBtn || gMuteLockBtn.superview != win;
    if (needNew) {
        [gMuteLockBtn removeFromSuperview];
        gMuteLockBtn = [[CACHFMuteTile alloc] initWithFrame:f];
        [win addSubview:gMuteLockBtn];
        [win bringSubviewToFront:gMuteLockBtn];
        gMuteLockNativeRef = left;
        CACHFLog(@"[ui] 放置锁屏免提静音 frame=%@ 左=%@ 右=%@",
                 NSStringFromCGRect(f), NSStringFromCGRect(lr), NSStringFromCGRect(rr));
    } else {
        gMuteLockBtn.frame = f;
        [win bringSubviewToFront:gMuteLockBtn];
    }
}

static UIButton *CACHFMakeMuteBannerButton(CGRect frame) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = kHFTagMute;
    b.frame = frame;
    b.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.22];
    b.layer.cornerRadius = frame.size.height / 2.0;
    b.clipsToBounds = YES;
    b.accessibilityLabel = @"免提静音";
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:19
                                                        weight:UIImageSymbolWeightMedium];
    UIImage *img = [UIImage systemImageNamed:@"speaker.wave.2.fill" withConfiguration:cfg];
    [b setImage:img forState:UIControlStateNormal];
    b.tintColor = [UIColor whiteColor];
    [b addTarget:[CACHFButtonTarget shared]
          action:@selector(tapMute)
forControlEvents:UIControlEventTouchUpInside];
    return b;
}

/// 解锁横幅：挂在「拒绝」键左侧（用户要求的位置）。
/// ★ 必须在 CACHFPlaceUnlockButton 之后调用 —— 那颗拒绝键会被前一步挪位置。
static void CACHFPlaceMuteUnlock(UIView *answer, UIView *decline) {
    UIView *parent = answer.superview;
    if (!parent || !decline || decline.superview != parent) { CACHFRemoveMuteUnlock(); return; }

    CGRect dr = [decline convertRect:decline.bounds toView:parent];
    CGFloat side = MAX(30.0, MIN(44.0, MIN(dr.size.width, dr.size.height)));
    CGFloat gap = 8.0;
    CGRect f = CGRectMake(CGRectGetMinX(dr) - gap - side,
                          CGRectGetMidY(dr) - side / 2.0, side, side);

    BOOL needNew = !gMuteUnlockBtn || gMuteUnlockBtn.superview != parent;
    if (needNew) {
        [gMuteUnlockBtn removeFromSuperview];
        gMuteUnlockBtn = CACHFMakeMuteBannerButton(f);
        [parent addSubview:gMuteUnlockBtn];
        [parent bringSubviewToFront:gMuteUnlockBtn];
        CACHFLog(@"[ui] 放置banner免提静音 frame=%@ 拒绝=%@ parent=%@ bounds=%@",
                 NSStringFromCGRect(f), NSStringFromCGRect(dr),
                 NSStringFromClass([parent class]), NSStringFromCGRect(parent.bounds));
    } else {
        gMuteUnlockBtn.frame = f;
        [parent bringSubviewToFront:gMuteUnlockBtn];
    }
}

#pragma mark - 视图树 dump（每通一次，便于真机精调）

static void CACHFDumpWalk(UIView *v, int d, NSMutableString *out) {
    if (!v || d > 24 || out.length > 20000) return;
    BOOL interesting = [v isKindOfClass:[UIControl class]] ||
                       v.accessibilityLabel.length || v.accessibilityIdentifier.length;
    if (interesting) {
        [out appendFormat:@"%*s%@ f=%@ hid=%d %@\n",
         d * 2, "", NSStringFromClass([v class]),
         NSStringFromCGRect([v convertRect:v.bounds toView:nil]),
         (int)v.hidden, CACHFViewText(v)];
    }
    for (UIView *c in v.subviews) CACHFDumpWalk(c, d + 1, out);
}

static void CACHFDumpTreeOnce(UIWindow *win) {
    if (gHFTreeDumped || !win) return;
    gHFTreeDumped = YES;
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"[tree] window=%@ bounds=%@\n",
     NSStringFromClass([win class]), NSStringFromCGRect(win.bounds)];
    CACHFDumpWalk(win, 0, s);
    // 分段写，避免单行过长
    NSArray<NSString *> *lines = [s componentsSeparatedByString:@"\n"];
    for (NSString *ln in lines) if (ln.length) CACHFLog(@"%@", ln);
    CACHFLog(@"[tree] === end ===");
}

#pragma mark - 主循环

static void CACHFTick(void) {
    @autoreleasepool {
        @try {
            BOOL lockOn       = [CACPrefs boolForKey:kHFLockKey def:YES];
            BOOL unlockOn     = [CACPrefs boolForKey:kHFUnlockKey def:YES];
            BOOL muteLockOn   = [CACPrefs boolForKey:kHFMuteLockKey def:YES];
            BOOL muteUnlockOn = [CACPrefs boolForKey:kHFMuteUnlockKey def:YES];

            // ★ v0.9.231：视频通话（微信视频 / FaceTime 视频）整条链路都不参与。
            //   先把我们自己加的视图撤干净，再直接返回 —— 系统视频界面保持原样。
            if (CACHFAnyVideoCall()) {
                if (!gHFVideoSkip) {
                    gHFVideoSkip = YES;
                    CACHFLog(@"[ui] 视频通话 → 不插入任何免提/静音控件（保持系统界面原样）");
                }
                CACHFRemoveLock();
                CACHFRemoveUnlock();
                CACHFRemoveMuteLock();
                CACHFRemoveMuteUnlock();
                return;
            }
            gHFVideoSkip = NO;

            if (!lockOn)       CACHFRemoveLock();
            if (!unlockOn)     CACHFRemoveUnlock();
            if (!muteLockOn)   CACHFRemoveMuteLock();
            if (!muteUnlockOn) CACHFRemoveMuteUnlock();
            if (!lockOn && !unlockOn && !muteLockOn && !muteUnlockOn) return;

            NSArray<UIWindow *> *wins = CACHFWindows();
            UIView *nativeSlider = nil;
            UIWindow *incomingWin = nil;
            UIView *answerBtn    = nil;
            UIView *declineBtn   = nil;

            for (UIWindow *w in wins) {
                if (w.hidden || w.alpha < 0.05) continue;
                if (!nativeSlider) {
                    UIView *s = CACHFFindByClass(w, @"PHActionSlider", 0);
                    if (s) { nativeSlider = s; incomingWin = w; }
                }
                if (!answerBtn) {
                    UIView *a = nil, *d = nil;
                    CACHFFindAnswerPair(w, &a, &d);
                    if (a) {
                        answerBtn = a; declineBtn = d;
                        if (!incomingWin) incomingWin = w;
                    }
                }
                if (nativeSlider && answerBtn) break;
            }

            // ★ 有 PHActionSlider = 锁屏全屏来电：只放锁屏那套，绝不出现 banner 键
            BOOL lockMode = (nativeSlider != nil);

            if (nativeSlider || answerBtn) {
                CACHFDumpTreeOnce(incomingWin);
            } else {
                gHFTreeDumped = NO;   // 通话结束，下一通重新 dump
            }

            if (lockOn && lockMode) {
                CACHFPlaceLockSlider(nativeSlider, incomingWin);
            } else {
                CACHFRemoveLock();
            }

            // ★ 0.9.262 锁屏「免提静音」：插在「提醒我 / 信息」中间
            if (muteLockOn && lockMode) {
                CACHFPlaceMuteLock(incomingWin);
            } else {
                CACHFRemoveMuteLock();
            }

            if (unlockOn && !lockMode && answerBtn) {
                CACHFPlaceUnlockButton(answerBtn, declineBtn);
            } else {
                CACHFRemoveUnlock();
            }

            // ★ 0.9.262 解锁「免提静音」：挂在拒绝键左侧。
            //   必须放在 CACHFPlaceUnlockButton 之后 —— 拒绝键会被上一步挪位置。
            if (muteUnlockOn && !lockMode && answerBtn && declineBtn) {
                CACHFPlaceMuteUnlock(answerBtn, declineBtn);
            } else {
                CACHFRemoveMuteUnlock();
            }

            // 来电界面消失 → 本通结束，复位触发计数
            if (!nativeSlider && !answerBtn) {
                if (gHFAnswerSeq > 0) {
                    CACHFLog(@"[ui] 来电界面消失，复位 seq");
                    gHFAnswerSeq = 0;
                }
                CACHFRemoveLock();
                CACHFRemoveUnlock();
                CACHFRemoveMuteLock();
                CACHFRemoveMuteUnlock();
            }
        } @catch (NSException *e) {
            CACHFLog(@"[tick] 异常 %@", e.reason ?: @"?");
        }
    }
}

#pragma mark - 安装

void CACHandsFreeInstall(void) {
    if (gHFInstalled) return;
    NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"";
    NSString *bid = ([[NSBundle mainBundle] bundleIdentifier] ?: @"").lowercaseString;
    if (!([pname isEqualToString:@"InCallService"] ||
          [bid isEqualToString:@"com.apple.incallservice"])) return;
    gHFInstalled = YES;

    CACHFDumpAPIs();
    CACHFLog(@"[install] 免提接听 锁屏=%d 解锁=%d ｜ 免提静音 锁屏=%d 解锁=%d",
             (int)[CACPrefs boolForKey:kHFLockKey def:YES],
             (int)[CACPrefs boolForKey:kHFUnlockKey def:YES],
             (int)[CACPrefs boolForKey:kHFMuteLockKey def:YES],
             (int)[CACPrefs boolForKey:kHFMuteUnlockKey def:YES]);

    gHFTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES
                                               block:^(NSTimer *t) { (void)t; CACHFTick(); }];
    [[NSRunLoop mainRunLoop] addTimer:gHFTimer forMode:NSRunLoopCommonModes];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ CACHFTick(); });
}
