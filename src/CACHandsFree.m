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
- (instancetype)initWithCallUUID:(id)uuid;      // CXAnswerCallAction
- (instancetype)initWithActions:(NSArray *)actions;
@end

static NSString *const kHFLockKey   = @"handsFreeLock";    // 锁屏免提接听
static NSString *const kHFUnlockKey = @"handsFreeUnlock";  // 解锁免提接听
static NSString *const kHFMuteLockKey   = @"handsFreeMuteLock";    // 锁屏免提静音
static NSString *const kHFMuteUnlockKey = @"handsFreeMuteUnlock";  // 解锁免提静音
static NSString *const kICCmdFile = @"/var/mobile/Library/CallAssist/island_call_cmd.plist"; // 0.9.369 上岛卡指令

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

// ★ 免提静音：锁屏「提醒我/信息」中间一颗红圆钮；横幅最左侧两颗红圆钮
//   （0.9.263：红色圆形 + 两行文字，原生拒绝/接听键不再挪位置）
static UIView *gMuteLockBtn      = nil;
static UIView *gMuteLockNativeRef = nil;
static UIView *gMuteUnlockBtn    = nil;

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

    // 把所有跟「静音」有关的私有方法列出来 —— 真机上调不到的要靠这个找替代入口
    for (NSString *n in @[@"TUCall", @"TUCallCenter", @"TUCallServicesInterface", @"TUAudioSystemController"]) {
        Class c = NSClassFromString(n);
        if (!c) continue;
        NSMutableArray<NSString *> *m = [NSMutableArray array];
        unsigned int cnt = 0;
        Method *ms = class_copyMethodList(c, &cnt);
        for (unsigned int i = 0; i < cnt; i++) {
            NSString *sel = NSStringFromSelector(method_getName(ms[i])).lowercaseString;
            if ([sel containsString:@"mut"] || [sel containsString:@"audio"])
                [m addObject:NSStringFromSelector(method_getName(ms[i]))];
        }
        if (ms) free(ms);
        CACHFLog(@"[api] %@ 静音/音频方法=[%@]", n,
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

static id CACHFCurrentCall(void);        // 定义在下方「免提静音」段
static id CACHFCallUUID(id call);
static BOOL CACHFOnScreen(UIView *v, UIWindow *win);
static void CACHFFindAnswerPair(UIWindow *win, UIView **answer, UIView **decline);

/// ★ CallKit 标准接听（0.9.263 起）。
/// 为什么需要它：系统电话走「模拟点原生按钮 / slider delegate」都能接起来，
/// 但**第三方 VoIP（微信语音/视频）不吃这套** —— delegate 调完 CallKit 界面收掉、
/// 微信侧却没接通，几秒后又弹回来继续响（用户反馈「点免提静音就如图」）。
/// CXAnswerCallAction 是 Apple 给所有 provider 的标准入口，微信这类只有在
/// CallKit 层提交 action 才会真正接起。
static BOOL CACHFAnswerViaCallKit(void) {
    id call = CACHFCurrentCall();
    if (!call) { CACHFLog(@"[ans] CallKit 接听：拿不到当前通话"); return NO; }
    id uuid = CACHFCallUUID(call);
    Class ac = NSClassFromString(@"CXAnswerCallAction");
    Class tc = NSClassFromString(@"CXTransaction");
    Class cc = NSClassFromString(@"CXCallController");
    if (!uuid || !ac || !tc || !cc) {
        CACHFLog(@"[ans] CallKit 接听：缺类/缺 uuid (uuid=%@)", uuid ? @"有" : @"无");
        return NO;
    }
    @try {
        id action = [[ac alloc] initWithCallUUID:uuid];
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
            CACHFLog(@"[ans] CXAnswerCallAction 回调 err=%@",
                     e.localizedDescription ?: @"nil");
        };
        [inv setArgument:&done atIndex:3];
        [inv invoke];
        return YES;
    } @catch (NSException *e) {
        CACHFLog(@"[ans] CallKit 接听异常 %@", e.reason ?: @"?");
        return NO;
    }
}

/// 接听结果复核：2s 后原生「接听键」还在屏幕上 = 这通根本没接起来，
/// 换 CallKit 再走一次。用界面判断而不是查 status —— 各家 provider 的状态枚举不一致。
static void CACHFScheduleAnswerVerify(UIWindow *win, NSString *from) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIView *a = nil, *d = nil;
        if (!win) return;
        CACHFFindAnswerPair(win, &a, &d);
        if (!a || !CACHFOnScreen(a, win)) return;   // 界面已收 → 接起来了
        CACHFLog(@"[ans] 2s 后接听键仍在（from=%@）→ 判定没接起，改走 CallKit", from);
        BOOL ok = CACHFAnswerViaCallKit();
        CACHFLog(@"[ans] CallKit 接听提交 ok=%d", (int)ok);
    });
}

/// 真正执行接听：找窗口 → 按可靠性顺序尝试（免提标记由调用方先打）
/// 返回是否成功提交（找不到来电窗口返回 NO，供上岛指令重试）
static BOOL CACHFAnswerNow(NSString *from) {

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
        // 没有原生窗口（微信等第三方 VoIP 可能没有 PHBottomBar/PHActionSlider）：
        // 仍尝试 TUCall 私有方法 + CallKit（InCallService 里权限正常）
        CACHFLog(@"[ans] 找不到来电窗口，改走 TUCall / CallKit 兜底");
        BOOL ok = CACHFAnswerByTUCall();
        if (!ok) ok = CACHFAnswerViaCallKit();
        CACHFLog(@"[ans] 无窗口兜底 ok=%d from=%@", (int)ok, from);
        return ok;
    }

    // ③ 依次尝试，成功即停
    BOOL ok = CACHFAnswerByControl(win, 0, YES);
    if (!ok) ok = CACHFAnswerBySliderDelegate(win);
    if (!ok) ok = CACHFAnswerByBottomBar(win);
    if (!ok) ok = CACHFAnswerByTUCall();
    if (!ok) ok = CACHFAnswerViaCallKit();
    CACHFLog(@"[ans] 接听路径 ok=%d from=%@", (int)ok, from);
    if (ok) CACHFScheduleAnswerVerify(win, from);
    return ok;
}

/// 总入口：先打强制免提标记，再按可靠性顺序尝试原生接听
static void CACHFTriggerAnswer(NSString *from) {
    gHFAnswerSeq++;
    CACHFLog(@"[ans] ★ 触发免提接听 from=%@ seq=%ld", from, (long)gHFAnswerSeq);

    // ① 打标记（必须在接听前）—— audio route 会在接通后强制切免提
    CACAudioRouteForceSpeakerForCurrentCall();

    (void)CACHFAnswerNow(from);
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

/// 从 TUCall 上取 callUUID（不同系统版本属性名不一样，逐个试）
static id CACHFCallUUID(id call) {
    if (!call) return nil;
    for (NSString *k in @[@"callUUID", @"uniqueProxyIdentifierUUID", @"UUID"]) {
        @try { id v = [call valueForKey:k]; if (v) return v; } @catch (NSException *e) {}
    }
    return nil;
}

/// 直接改 TUCall 的静音状态。
/// ★ 参数是 BOOL，必须按方法签名走 NSInvocation —— 标量参数不能走 performSelector:。
static BOOL CACHFMuteViaTUCall(id call, BOOL muted) {
    // ★ 先试带 reason 的那条：系统自己的静音按钮很可能走它（会把动作带到 call services）
    for (NSString *sn in @[@"setMuted:reason:", @"setMutedWithReason:", @"setMuted:"]) {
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

/// 读上行（麦克风）静音状态
static BOOL CACHFCallUplinkMuted(id call) {
    @try {
        SEL sel = NSSelectorFromString(@"isUplinkMuted");
        if ([call respondsToSelector:sel]) {
            BOOL (*fp)(id, SEL) = (BOOL (*)(id, SEL))[call methodForSelector:sel];
            return fp(call, sel);
        }
    } @catch (NSException *e) {}
    return NO;
}

/// ★★ 真正的麦克风开关：`TUCall setUplinkMuted:`。
/// 真机 API 探测（0.9.266 的 [api] 日志）显示 TUCall 同时有
///   setMuted:/isMuted（CallKit 那套“静音标志”，只影响系统 UI 状态）
///   setUplinkMuted:/isUplinkMuted（上行音频 = 麦克风，这才是关麦）
/// 之前一直调 setMuted:，所以日志永远是 nowMuted=1、对方却照样听得见。
static BOOL CACHFMuteViaUplink(id call, BOOL muted) {
    SEL sel = NSSelectorFromString(@"setUplinkMuted:");
    if (![call respondsToSelector:sel]) return NO;
    @try {
        NSMethodSignature *sig = [call methodSignatureForSelector:sel];
        if (!sig) return NO;
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        [inv setTarget:call];
        [inv setSelector:sel];
        BOOL v = muted;
        [inv setArgument:&v atIndex:2];
        [inv invoke];
        CACHFLog(@"[mute] TUCall setUplinkMuted: -> %d", (int)muted);
        return YES;
    } @catch (NSException *e) {
        CACHFLog(@"[mute] setUplinkMuted: 异常 %@", e.reason ?: @"?");
        return NO;
    }
}

/// 同一条链路的更底层入口：TUCallServicesInterface 按 uniqueProxyIdentifier 设上行静音
static BOOL CACHFMuteViaServices(id call, BOOL muted) {
    Class c = NSClassFromString(@"TUCallServicesInterface");
    if (!c) return NO;
    id svc = nil;
    SEL sh = NSSelectorFromString(@"sharedInstance");
    if ([c respondsToSelector:sh])
        svc = ((id (*)(id, SEL))[c methodForSelector:sh])(c, sh);
    if (!svc) return NO;
    id ident = nil;
    @try { ident = [call valueForKey:@"uniqueProxyIdentifier"]; } @catch (NSException *e) {}
    if (!ident) return NO;
    SEL sel = NSSelectorFromString(@"setUplinkMuted:forCallWithUniqueProxyIdentifier:");
    if (![svc respondsToSelector:sel]) return NO;
    @try {
        NSMethodSignature *sig = [svc methodSignatureForSelector:sel];
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        [inv setTarget:svc];
        [inv setSelector:sel];
        BOOL v = muted;
        [inv setArgument:&v atIndex:2];
        [inv setArgument:&ident atIndex:3];
        [inv invoke];
        CACHFLog(@"[mute] Services setUplinkMuted:forCall -> %d (%@)", (int)muted, ident);
        return YES;
    } @catch (NSException *e) {
        CACHFLog(@"[mute] Services 异常 %@", e.reason ?: @"?");
        return NO;
    }
}

/// 走 TUCallCenter 的 `setMuted:forCall:`（系统 UI 侧常用的写法，可能才是真到 provider 的那条）
static BOOL CACHFMuteViaCenter(id call, BOOL muted) {
    Class cc = NSClassFromString(@"TUCallCenter");
    if (!cc) return NO;
    SEL sh = NSSelectorFromString(@"sharedInstance");
    if (![cc respondsToSelector:sh]) return NO;
    id center = ((id (*)(id, SEL))[cc methodForSelector:sh])(cc, sh);
    if (!center) return NO;
    for (NSString *sn in @[@"setMuted:forCall:", @"setMuted:forCall:reason:"]) {
        SEL sel = NSSelectorFromString(sn);
        if (![center respondsToSelector:sel]) continue;
        @try {
            NSMethodSignature *sig = [center methodSignatureForSelector:sel];
            if (!sig) continue;
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setTarget:center];
            [inv setSelector:sel];
            BOOL v = muted;
            [inv setArgument:&v atIndex:2];
            [inv setArgument:&call atIndex:3];
            if (sig.numberOfArguments > 4) {
                NSString *reason = @"callassist";
                [inv setArgument:&reason atIndex:4];
            }
            [inv invoke];
            CACHFLog(@"[mute] TUCallCenter %@ -> %d", sn, (int)muted);
            return YES;
        } @catch (NSException *e) {
            CACHFLog(@"[mute] TUCallCenter %@ 异常 %@", sn, e.reason ?: @"?");
        }
    }
    return NO;
}

/// 兜底：CallKit 公开事务（CXSetMutedCallAction），由系统电话 provider 执行。
static BOOL CACHFMuteViaCallKit(id call, BOOL muted) {
    id uuid = CACHFCallUUID(call);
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

/// 读通话的静音状态 / 是否已接通
static BOOL CACHFCallMuted(id call) {
    @try { return [[call valueForKey:@"muted"] boolValue]; } @catch (NSException *e) { return NO; }
}

static BOOL CACHFCallConnected(id call) {
    @try {
        SEL sel = NSSelectorFromString(@"isConnected");
        if ([call respondsToSelector:sel]) {
            BOOL (*fp)(id, SEL) = (BOOL (*)(id, SEL))[call methodForSelector:sel];
            if (fp(call, sel)) return YES;
        }
    } @catch (NSException *e) {}
    return NO;
}

/// 递归收集所有 UIControl
static void CACHFCollectControls(UIView *root, NSMutableArray<UIView *> *out, int depth) {
    if (!root || depth > 40 || out.count >= 200) return;
    if ([root isKindOfClass:[UIControl class]]) [out addObject:root];
    for (UIView *v in root.subviews) CACHFCollectControls(v, out, depth + 1);
}

/// 找原生通话界面里的「静音」键（排除我们自己的控件）
static UIView *CACHFFindNativeMuteControl(UIWindow **winOut) {
    for (UIWindow *w in CACHFWindows()) {
        if (w.hidden || w.alpha < 0.05) continue;
        NSMutableArray<UIView *> *cs = [NSMutableArray array];
        CACHFCollectControls(w, cs, 0);
        for (UIView *v in cs) {
            if (v.tag == kHFTagMute || v.tag == kHFTagButton || v.tag == kHFTagSlider) continue;
            if (!CACHFOnScreen(v, w)) continue;
            NSString *l = [CACHFViewText(v) lowercaseString];
            if ([l containsString:@"静音"] || [l containsString:@"mute"]) {
                if (winOut) *winOut = w;
                return v;
            }
        }
    }
    return nil;
}

static BOOL gCallUIDumped = NO;

/// 诊断用：接起后把通话界面的所有 UIControl 打一遍，确认「静音」键到底叫什么
static void CACHFDumpCallControls(void) {
    int n = 0;
    for (UIWindow *w in CACHFWindows()) {
        if (w.hidden || w.alpha < 0.05) continue;
        NSMutableArray<UIView *> *cs = [NSMutableArray array];
        CACHFCollectControls(w, cs, 0);
        for (UIView *v in cs) {
            if (n++ > 60) return;
            CGRect f = [v convertRect:v.bounds toView:w];
            if (f.size.width < 8 || f.size.height < 8) continue;
            CACHFLog(@"[callui] %@ f=%@ %@", NSStringFromClass([v class]),
                     NSStringFromCGRect(f), CACHFViewText(v));
        }
    }
}

/// 模拟点原生「静音」键 —— 这是系统 UI 自己用的那条链路，provider（微信/电话）一定认。
/// setMuted:/CX 动作在这台机器上都不通（前者只改状态位，后者报“无法与帮助程序通信”）。
static int gNativeMuteTaps = 0;
static BOOL CACHFTapNativeMute(void) {
    UIWindow *w = nil;
    UIView *v = CACHFFindNativeMuteControl(&w);
    if (!v) return NO;
    BOOL sel = NO;
    @try { sel = [(id)v isSelected]; } @catch (NSException *e) {}
    CACHFLog(@"[mute] 原生静音键 %@ f=%@ selected=%d text=%@",
             NSStringFromClass([v class]),
             NSStringFromCGRect([v convertRect:v.bounds toView:w]), (int)sel, CACHFViewText(v));
    if (sel) return YES;                 // 已经是静音态，别重复点（会把静音点掉）
    if (gNativeMuteTaps >= 2) return NO;
    gNativeMuteTaps++;
    [(UIControl *)v sendActionsForControlEvents:UIControlEventTouchUpInside];
    CACHFLog(@"[mute] 已模拟点击原生静音键（第 %d 次）", gNativeMuteTaps);
    return YES;
}

/// 静音执行：**以 `TUCall setMuted:` 为主**（0.9.262 起实测这条是真能让麦克风闭嘴的），
/// CallKit 的 `CXSetMutedCallAction` 只作为“顺带通知 provider”的补充。
/// ★ 0.9.264 的教训：当时为了“更正规”改成「等接通 + 只发 CX 动作」，
///   结果 CX 动作发得出去（sent=1）但 provider 不执行，而原来有效的 setMuted: 被跳过，
///   表现就是「只有免提、没有静音」。所以两条都必须发，且不能因为 isConnected 为假就不发。
/// ★ 微信/电话在**接通那一刻会重置**静音状态，所以接通后要补发几次（每 1s 一次，共 6 次）。
static void CACHFAttemptMute(int attempt) {
    @autoreleasepool {
        if (attempt > 6) { CACHFLog(@"[mute] 静音补发结束"); return; }
        id call = CACHFCurrentCall();
        if (!call) {
            CACHFLog(@"[mute] 第 %d 次：还拿不到通话对象", attempt);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ CACHFAttemptMute(attempt + 1); });
            return;
        }

        BOOL viaUI  = CACHFTapNativeMute();              // ① 原生静音键（真到 provider）
        BOOL viaUp  = CACHFMuteViaUplink(call, YES);     // ② ★ 麦克风（上行）静音
        BOOL viaSvc = CACHFMuteViaServices(call, YES);   // ③ 底层服务按 callID 设上行静音
        BOOL viaCtr = CACHFMuteViaCenter(call, YES);     // ④ TUCallCenter setMuted:forCall:
        BOOL viaTU  = CACHFMuteViaTUCall(call, YES);     // ⑤ setMuted:(:reason:) 系统 UI 状态位
        BOOL viaCX  = CACHFMuteViaCallKit(call, YES);    // ⑥ provider 事务（本机报“无法通信”，留档）
        BOOL nowMuted = CACHFCallMuted(call);
        BOOL upMuted  = CACHFCallUplinkMuted(call);
        CACHFLog(@"[mute] 第 %d 次 UI=%d Up=%d Svc=%d Ctr=%d TU=%d CX=%d connected=%d muted=%d uplinkMuted=%d",
                 attempt, (int)viaUI, (int)viaUp, (int)viaSvc, (int)viaCtr,
                 (int)viaTU, (int)viaCX,
                 (int)CACHFCallConnected(call), (int)nowMuted, (int)upMuted);

        if (upMuted || nowMuted) {
            CACHFLog(@"[mute] ✅ 静音状态已置上（第 %d 次）", attempt);
        }
        if (attempt < 6) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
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
    (void)CACHFAnswerNow(from);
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

/// 红色圆钮底色（与原生「拒绝」同一色系）
static UIColor *CACHFRedFill(void) {
    return [UIColor colorWithRed:0.93 green:0.29 blue:0.25 alpha:1.0];
}

/// 圆形按钮 + 两行文字（每行两个字），文字居中。
/// 免提静音 = 红底白字；接听免提 = 黄底黑字（保持原来那颗黄色键的样子）。
static UIButton *CACHFMakeRoundTextButton(NSString *text, CGRect frame,
                                          UIColor *bg, UIColor *fg) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = frame;
    CGFloat side = MIN(frame.size.width, frame.size.height);
    b.backgroundColor = bg;
    b.layer.cornerRadius = side / 2.0;
    b.clipsToBounds = NO;
    b.layer.shadowColor = [UIColor blackColor].CGColor;
    b.layer.shadowOpacity = 0.30;
    b.layer.shadowRadius = MAX(4.0, side * 0.12);
    b.layer.shadowOffset = CGSizeMake(0, MAX(2.0, side * 0.05));
    // 用 UILabel 而不是 setTitle：UIButton 的多行 title 在小尺寸圆钮里行高不稳，
    // 两行「每行两个字」会被压成一行或裁掉。
    CGFloat fs = MAX(10.0, MIN(18.0, side * 0.23));
    UILabel *lab = [[UILabel alloc] initWithFrame:b.bounds];
    lab.text = text;
    lab.textColor = [UIColor whiteColor];
    lab.textColor = fg;
    lab.font = [UIFont boldSystemFontOfSize:fs];
    lab.textAlignment = NSTextAlignmentCenter;
    lab.numberOfLines = 2;
    lab.lineBreakMode = NSLineBreakByClipping;
    lab.userInteractionEnabled = NO;
    lab.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [b addSubview:lab];
    b.accessibilityLabel = [text stringByReplacingOccurrencesOfString:@"\n" withString:@""];
    b.exclusiveTouch = YES;
    return b;
}

static UIButton *CACHFMakeUnlockButtonFixed(CGRect frame) {
    UIButton *b = CACHFMakeRoundTextButton(@"接听\n免提", frame,
                                           [UIColor colorWithRed:1.0 green:0.84 blue:0.0 alpha:1.0],
                                           [UIColor blackColor]);
    b.tag = kHFTagButton;
    b.accessibilityLabel = @"接听免提";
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
    if (gUnlockBtnView) {
        [gUnlockBtnView removeFromSuperview];
        gUnlockBtnView = nil;
        CACHFLog(@"[ui] 移除解锁免提按钮");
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

/// 解锁/banner：原生「拒绝 / 接听」保持系统原位，我们只在它们左侧加红圆钮。
/// ★ 0.9.263 修正 0.9.262 的两个坑：
///   1) 以前把原生拒绝键挪到 x=-20 —— 落在 PHBannerButtonsView(96pt) 的 bounds 之外，
///      不但黄键排在屏幕外，连「挂断」都变得很难点；现在一颗原生键都不动。
///   2) 我们自己的键也不再挂 PHBannerButtonsView，而是找能容下它们的祖先当宿主，
///      否则 -68 这种位置收不到触摸（点了完全没反应 = 用户说的「解锁后没实现」）。
static BOOL gBannerBailLogged = NO;   // 放不下时只写一次日志，避免 0.5s 刷屏

static BOOL CACHFBannerFrames(UIView *decline, UIView **hostOut,
                              CGRect *muteF, CGRect *hfF) {
    if (!decline || !decline.window) return NO;
    UIWindow *win = decline.window;
    CGRect dr0 = [decline convertRect:decline.bounds toView:win];
    CGFloat native = MIN(dr0.size.width, dr0.size.height);
    if (native < 28.0 || native > 96.0) {
        if (!gBannerBailLogged) {
            gBannerBailLogged = YES;
            CACHFLog(@"[ui] banner 拒绝键尺寸 %.0f 不在 28~96，暂不排圆钮 frame=%@",
                     native, NSStringFromCGRect(dr0));
        }
        return NO;   // 只处理 banner 那套小圆键
    }
    // ★ 用户要求「按钮大一点 + 两颗之间留间距」：自绘键 48pt（原生 40），间距 12pt。
    CGFloat side = MAX(48.0, MIN(84.0, native));
    CGFloat gap  = MAX(12.0, side * 0.22);
    CGFloat needX = dr0.origin.x - 2.0 * (side + gap);

    UIView *host = win;
    UIView *node = decline.superview;
    while (node && node != win) {
        CGRect nb = [node convertRect:node.bounds toView:win];
        if (CGRectGetMinX(nb) <= needX + 0.5 &&
            CGRectGetMaxX(nb) >= CGRectGetMaxX(dr0) - 0.5 &&
            CGRectGetMinY(nb) <= CGRectGetMinY(dr0) + 0.5 &&
            CGRectGetMaxY(nb) >= CGRectGetMaxY(dr0) - 0.5) {
            host = node;
            break;
        }
        node = node.superview;
    }

    CGRect dr = [decline convertRect:decline.bounds toView:host];
    CGFloat y = CGRectGetMidY(dr) - side / 2.0;
    CGRect hf   = CGRectMake(CGRectGetMinX(dr) - side - gap, y, side, side);
    CGRect mute = CGRectMake(CGRectGetMinX(hf) - side - gap, y, side, side);
    if (CGRectGetMinX(mute) < 2.0) {             // 左边放不下（锁屏全屏那套 84pt 大键）
        if (!gBannerBailLogged) {
            gBannerBailLogged = YES;
            CACHFLog(@"[ui] banner 左侧放不下 muteX=%.0f 拒绝=%@ host=%@",
                     CGRectGetMinX(mute), NSStringFromCGRect(dr0), NSStringFromClass([host class]));
        }
        return NO;
    }
    gBannerBailLogged = NO;

    if (hostOut) *hostOut = host;
    if (muteF)   *muteF   = mute;
    if (hfF)     *hfF     = hf;
    return YES;
}

/// 「接听免提」：拒绝键左边第一颗
static void CACHFPlaceUnlockButton(UIView *answer, UIView *decline) {
    (void)answer;
    UIView *host = nil; CGRect mf = CGRectZero, hf = CGRectZero;
    if (!CACHFBannerFrames(decline, &host, &mf, &hf)) { CACHFRemoveUnlock(); return; }

    BOOL needNew = !gUnlockBtnView || gUnlockBtnView.superview != host;
    if (needNew) {
        [gUnlockBtnView removeFromSuperview];
        gUnlockBtnView = CACHFMakeUnlockButtonFixed(hf);
        [host addSubview:gUnlockBtnView];
        CACHFLog(@"[ui] 放置banner免提接听 frame=%@ 拒绝=%@ host=%@ bounds=%@",
                 NSStringFromCGRect(hf),
                 NSStringFromCGRect([decline convertRect:decline.bounds toView:host]),
                 NSStringFromClass([host class]), NSStringFromCGRect(host.bounds));
    } else {
        gUnlockBtnView.frame = hf;
    }
    [host bringSubviewToFront:gUnlockBtnView];
    gUnlockNativeRef = decline;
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

#pragma mark - 免提静音控件（0.9.263 红色圆钮）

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

/// 锁屏那排「提醒我 / 信息」是否在屏上 —— 用它判断「当前是锁屏全屏来电」。
/// ★ 微信这类第三方 VoIP 的锁屏来电**没有** PHActionSlider，0.9.262 只认滑动条，
///   于是整条免提静音链路一次都没上过锁屏（用户截图里锁屏根本没有这个按钮）。
static BOOL CACHFSupplementalVisible(void) {
    int n = 0;
    for (UIWindow *w in CACHFWindows()) {
        if (w.hidden || w.alpha < 0.05) continue;
        NSMutableArray<UIView *> *all = [NSMutableArray array];
        CACHFCollectByClass(w, @"PHBottomBarSupplementalButton", all, 0);
        for (UIView *v in all) {
            if (v.tag == kHFTagMute || v.hidden || v.alpha <= 0.05) continue;
            if (CACHFOnScreen(v, w)) n++;
        }
    }
    return n >= 2;
}

/// 锁屏：插在「提醒我 / 信息」两颗 84pt 圆钮正中间，红色圆形、两行文字。
/// 这两颗的 accessibilityLabel 是空的，只能靠类名 PHBottomBarSupplementalButton + 屏幕位置认。
static void CACHFPlaceMuteLock(void) {
    NSMutableArray<UIView *> *vis = [NSMutableArray array];
    UIWindow *host = nil;
    for (UIWindow *w in CACHFWindows()) {
        if (w.hidden || w.alpha < 0.05) continue;
        NSMutableArray<UIView *> *all = [NSMutableArray array];
        CACHFCollectByClass(w, @"PHBottomBarSupplementalButton", all, 0);
        NSMutableArray<UIView *> *on = [NSMutableArray array];
        for (UIView *v in all) {
            if (v.tag == kHFTagMute || v.hidden || v.alpha <= 0.05) continue;
            if (!CACHFOnScreen(v, w)) continue;
            [on addObject:v];
        }
        if (on.count >= 2) { vis = on; host = w; break; }
    }
    if (vis.count < 2 || !host) { CACHFRemoveMuteLock(); return; }

    [vis sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat ax = [a convertRect:a.bounds toView:host].origin.x;
        CGFloat bx = [b convertRect:b.bounds toView:host].origin.x;
        if (ax < bx) return NSOrderedAscending;
        if (ax > bx) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    UIView *left  = vis.firstObject;
    UIView *right = vis.lastObject;
    CGRect lr = [left convertRect:left.bounds toView:host];
    CGRect rr = [right convertRect:right.bounds toView:host];
    if (fabs(CGRectGetMidY(lr) - CGRectGetMidY(rr)) > 12.0) {
        CACHFRemoveMuteLock(); return;             // 不在同一排，别乱插
    }
    CGFloat side = MIN(lr.size.width, rr.size.width);
    if (side < 60.0) { CACHFRemoveMuteLock(); return; }

    CGFloat midX = (CGRectGetMidX(lr) + CGRectGetMidX(rr)) / 2.0;
    CGFloat free = CGRectGetMinX(rr) - CGRectGetMaxX(lr);
    CGFloat s2 = side;
    if (free > 12.0 && free < side) s2 = MAX(56.0, free - 8.0);
    CGRect f = CGRectMake(midX - s2 / 2.0,
                          lr.origin.y + (lr.size.height - s2) / 2.0, s2, s2);

    BOOL needNew = !gMuteLockBtn || gMuteLockBtn.superview != host;
    if (needNew) {
        [gMuteLockBtn removeFromSuperview];
        UIButton *b = CACHFMakeRoundTextButton(@"免提\n静音", f,
                                               CACHFRedFill(), [UIColor whiteColor]);
        b.tag = kHFTagMute;
        b.accessibilityLabel = @"免提静音";
        [b addTarget:[CACHFButtonTarget shared]
              action:@selector(tapMute)
    forControlEvents:UIControlEventTouchUpInside];
        gMuteLockBtn = b;
        [host addSubview:gMuteLockBtn];
        gMuteLockNativeRef = left;
        CACHFLog(@"[ui] 放置锁屏免提静音 frame=%@ 左=%@ 右=%@ win=%@",
                 NSStringFromCGRect(f), NSStringFromCGRect(lr), NSStringFromCGRect(rr),
                 NSStringFromClass([host class]));
    } else {
        gMuteLockBtn.frame = f;
    }
    [host bringSubviewToFront:gMuteLockBtn];
}

/// 解锁横幅：最左侧一颗，位置由 CACHFBannerFrames 统一算（拒绝键左边第二颗）
static void CACHFPlaceMuteUnlock(UIView *answer, UIView *decline) {
    (void)answer;
    UIView *host = nil; CGRect mf = CGRectZero, hf = CGRectZero;
    if (!CACHFBannerFrames(decline, &host, &mf, &hf)) { CACHFRemoveMuteUnlock(); return; }

    BOOL needNew = !gMuteUnlockBtn || gMuteUnlockBtn.superview != host;
    if (needNew) {
        [gMuteUnlockBtn removeFromSuperview];
        UIButton *b = CACHFMakeRoundTextButton(@"免提\n静音", mf,
                                               CACHFRedFill(), [UIColor whiteColor]);
        b.tag = kHFTagMute;
        b.accessibilityLabel = @"免提静音";
        [b addTarget:[CACHFButtonTarget shared]
              action:@selector(tapMute)
    forControlEvents:UIControlEventTouchUpInside];
        gMuteUnlockBtn = b;
        [host addSubview:gMuteUnlockBtn];
        CACHFLog(@"[ui] 放置banner免提静音 frame=%@ host=%@ bounds=%@",
                 NSStringFromCGRect(mf), NSStringFromClass([host class]),
                 NSStringFromCGRect(host.bounds));
    } else {
        gMuteUnlockBtn.frame = mf;
    }
    [host bringSubviewToFront:gMuteUnlockBtn];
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

            // ★ 锁屏全屏来电的判定：
            //   系统电话 = 有 PHActionSlider；第三方 VoIP（微信）= 没有滑动条，
            //   但在屏上有「提醒我 / 信息」那一排。两者都算锁屏，绝不出现 banner 键。
            BOOL lockMode = (nativeSlider != nil) || CACHFSupplementalVisible();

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

            // ★ 锁屏「免提静音」：插在「提醒我 / 信息」中间
            if (muteLockOn && lockMode) {
                CACHFPlaceMuteLock();
            } else {
                CACHFRemoveMuteLock();
            }

            if (unlockOn && !lockMode && answerBtn) {
                CACHFPlaceUnlockButton(answerBtn, declineBtn);
            } else {
                CACHFRemoveUnlock();
            }

            // ★ 解锁「免提静音」：横幅最左侧（挂断键左侧第二颗），与「接听免提」同一套几何。
            //   0.9.263 起原生键不再挪位置，两颗都按原生拒绝键换算，顺序无所谓。
            if (muteUnlockOn && !lockMode && answerBtn && declineBtn) {
                CACHFPlaceMuteUnlock(answerBtn, declineBtn);
            } else {
                CACHFRemoveMuteUnlock();
            }

            // 通话界面（已接起、没有来电键）：dump 一次控件表，方便定位原生「静音」键
            if (!nativeSlider && !answerBtn && !gCallUIDumped) {
                id cur = CACHFCurrentCall();
                if (cur && CACHFCallConnected(cur)) {
                    gCallUIDumped = YES;
                    CACHFLog(@"[callui] === 通话界面控件表 ===");
                    CACHFDumpCallControls();
                }
            }
            if (!nativeSlider && !answerBtn && !CACHFCurrentCall()) {
                gNativeMuteTaps = 0;     // 本通结束，下一次重新计数
                gCallUIDumped = NO;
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

#pragma mark - 上岛适配接听指令（0.9.369 / 0.9.371 改由 InCallService 真正执行）

/// 上岛卡在 SpringBoard 里，CXAnswerCallAction / CXEndCallAction 从 SpringBoard 提交会
/// 直接返回 requesttransaction 错误 1（不支持）。所以岛上按钮只写指令文件，真正接听/拒接
/// 由本进程（InCallService，通话 UI 和 TUCallCenter 都在这里）执行原生接听/拒接逻辑。

static BOOL CACHFEndViaCallKit(void) {
    id call = CACHFCurrentCall();
    id uuid = CACHFCallUUID(call);
    if (!uuid) return NO;
    Class ac = NSClassFromString(@"CXEndCallAction");
    Class tc = NSClassFromString(@"CXTransaction");
    Class cc = NSClassFromString(@"CXCallController");
    if (!ac || !tc || !cc) return NO;
    @try {
        id action = [[ac alloc] initWithCallUUID:uuid];
        if (!action) return NO;
        id tx = [[tc alloc] initWithActions:@[action]];
        id ctrl = [[cc alloc] init];
        SEL sel = NSSelectorFromString(@"requestTransaction:completion:");
        if (![ctrl respondsToSelector:sel]) return NO;
        NSMethodSignature *sig = [ctrl methodSignatureForSelector:sel];
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        [inv setTarget:ctrl]; [inv setSelector:sel];
        [inv setArgument:&tx atIndex:2];
        void (^done)(NSError *) = ^(NSError *e) {
            CACHFLog(@"[reject] CXEndCallAction 回调 err=%@", e.localizedDescription ?: @"nil");
        };
        [inv setArgument:&done atIndex:3];
        [inv invoke];
        CACHFLog(@"[reject] 已提交 CXEndCallAction");
        return YES;
    } @catch (NSException *e) {
        CACHFLog(@"[reject] CallKit 拒接异常 %@", e.reason ?: @"?");
        return NO;
    }
}

/// 真正执行拒接：原生拒绝键 → TUCall disconnect → CallKit（都在 InCallService 进程里）
static BOOL CACHFRejectNow(NSString *from) {
    // ① 模拟点原生「拒绝/挂断」键
    for (UIWindow *w in CACHFWindows()) {
        if (w.hidden || w.alpha < 0.05) continue;
        if (CACHFFindByClass(w, @"PHActionSlider", 0) ||
            CACHFFindByClass(w, @"PHBottomBar", 0) ||
            CACHFFindByClass(w, @"PHAudioControlsButton", 0) ||
            CACHFFindByClass(w, @"PHBottomBarSupplementalButton", 0)) {
            UIView *ans = nil, *dec = nil;
            CACHFFindAnswerPair(w, &ans, &dec);
            if ([dec isKindOfClass:[UIControl class]]) {
                [(UIControl *)dec sendActionsForControlEvents:UIControlEventTouchUpInside];
                CACHFLog(@"[reject] 模拟点击原生拒绝键 %@ from=%@",
                         NSStringFromClass([dec class]), from ?: @"?");
                return YES;
            }
        }
    }
    // ② TUCall disconnect / disconnectWithReason:
    id call = CACHFCurrentCall();
    if (call) {
        for (NSString *sn in @[@"disconnect", @"disconnectWithReason:"]) {
            SEL sel = NSSelectorFromString(sn);
            if (![call respondsToSelector:sel]) continue;
            @try {
                NSMethodSignature *sig = [call methodSignatureForSelector:sel];
                NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
                [inv setTarget:call]; [inv setSelector:sel];
                if (sig.numberOfArguments > 2) {
                    NSInteger reason = 0;
                    [inv setArgument:&reason atIndex:2];
                }
                [inv invoke];
                CACHFLog(@"[reject] 调 TUCall %@ from=%@", sn, from ?: @"?");
                return YES;
            } @catch (NSException *e) {}
        }
    }
    // ③ CallKit CXEndCallAction
    if (CACHFEndViaCallKit()) return YES;
    return NO;
}

static void CACHFIslandAnswerTry(NSString *from, int attempt) {
    BOOL ok = CACHFAnswerNow(from);
    if (!ok && attempt < 8) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ CACHFIslandAnswerTry(from, attempt + 1); });
    }
}

static void CACHFIslandRejectTry(NSString *from, int attempt) {
    if (CACHFRejectNow(from)) return;
    if (attempt < 6) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ CACHFIslandRejectTry(from, attempt + 1); });
    }
}

static void CACHFIslandHandleAction(NSString *action, NSString *src) {
    CACHFLog(@"[island] 收到指令 action=%@ src=%@", action, src ?: @"?");
    if ([action isEqualToString:@"answer_normal"]) {
        dispatch_async(dispatch_get_main_queue(), ^{ CACHFIslandAnswerTry(@"上岛-正常接听", 1); });
    } else if ([action isEqualToString:@"answer_speaker"]) {
        CACAudioRouteForceSpeakerForCurrentCall();
        CACHFLog(@"[island] 已打免提标记");
        dispatch_async(dispatch_get_main_queue(), ^{ CACHFIslandAnswerTry(@"上岛-免提接听", 1); });
    } else if ([action isEqualToString:@"answer_mute"]) {
        CACAudioRouteForceSpeakerForCurrentCall();
        // 接通那一刻会重置静音，1s 后开始补发（CACHFAttemptMute 内部重试）
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ CACHFAttemptMute(1); });
        CACHFLog(@"[island] 已打免提标记 + 排静音补发");
        dispatch_async(dispatch_get_main_queue(), ^{ CACHFIslandAnswerTry(@"上岛-静音接听", 1); });
    } else if ([action isEqualToString:@"decline"]) {
        dispatch_async(dispatch_get_main_queue(), ^{ CACHFIslandRejectTry(@"上岛-拒接", 1); });
    }
}

/// 旧通道：只带一条通用通知，靠读共享文件拿 action。
/// ★ 0.9.376：InCallService 沙盒读不到 /var/mobile/Library/CallAssist，这条只做兼容保留。
static void CACHFIslandCmdCallback(CFNotificationCenterRef center, void *observer,
                                   CFStringRef name, const void *object,
                                   CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kICCmdFile];
    if (![d isKindOfClass:[NSDictionary class]]) {
        CACHFLog(@"[island] 旧通知到达但读不到指令文件（沙盒），忽略");
        return;
    }
    NSString *action = d[@"action"];
    double ts = d[@"ts"] ? [d[@"ts"] doubleValue] : 0;
    if (fabs([[NSDate date] timeIntervalSince1970] - ts) > 10.0) return;   // 过期指令
    CACHFIslandHandleAction(action, @"file");
}

// 0.9.376：action 编进 Darwin 通知名，不依赖文件
static void CACHFIslandNotifyNormal(CFNotificationCenterRef c, void *o, CFStringRef n,
                                    const void *obj, CFDictionaryRef u) {
    (void)c; (void)o; (void)n; (void)obj; (void)u;
    CACHFIslandHandleAction(@"answer_normal", @"notify");
}
static void CACHFIslandNotifySpeaker(CFNotificationCenterRef c, void *o, CFStringRef n,
                                     const void *obj, CFDictionaryRef u) {
    (void)c; (void)o; (void)n; (void)obj; (void)u;
    CACHFIslandHandleAction(@"answer_speaker", @"notify");
}
static void CACHFIslandNotifyMute(CFNotificationCenterRef c, void *o, CFStringRef n,
                                  const void *obj, CFDictionaryRef u) {
    (void)c; (void)o; (void)n; (void)obj; (void)u;
    CACHFIslandHandleAction(@"answer_mute", @"notify");
}
static void CACHFIslandNotifyDecline(CFNotificationCenterRef c, void *o, CFStringRef n,
                                     const void *obj, CFDictionaryRef u) {
    (void)c; (void)o; (void)n; (void)obj; (void)u;
    CACHFIslandHandleAction(@"decline", @"notify");
}

#pragma mark - 安装

void CACHandsFreeInstall(void) {
    if (gHFInstalled) return;
    NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"";
    NSString *bid = ([[NSBundle mainBundle] bundleIdentifier] ?: @"").lowercaseString;
    if (!([pname isEqualToString:@"InCallService"] ||
          [bid isEqualToString:@"com.apple.incallservice"])) return;
    gHFInstalled = YES;

    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL, &CACHFIslandCmdCallback,
                                    CFSTR("com.dev.callassiststatusbar.island.answer"),
                                    NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    // 0.9.376：action 走通知名（沙盒进程读不到共享文件）
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL, &CACHFIslandNotifyNormal,
                                    CFSTR("com.dev.callassiststatusbar.island.answer.answer_normal"),
                                    NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL, &CACHFIslandNotifySpeaker,
                                    CFSTR("com.dev.callassiststatusbar.island.answer.answer_speaker"),
                                    NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL, &CACHFIslandNotifyMute,
                                    CFSTR("com.dev.callassiststatusbar.island.answer.answer_mute"),
                                    NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL, &CACHFIslandNotifyDecline,
                                    CFSTR("com.dev.callassiststatusbar.island.answer.decline"),
                                    NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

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
