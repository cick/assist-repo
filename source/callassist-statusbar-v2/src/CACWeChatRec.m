//
//  CACWeChatRec.m
//  微信视频通话自动录音 —— 检测端（只在 WeChat 进程）
//
//  原理：微信视频/语音通话会把 AVAudioSession 切到 PlayAndRecord +
//  VideoChat/VoiceChat 模式；挂断后切回 Ambient 或失活。
//  检测到「进入」→ 发 Darwin 通知 wxrec.start；检测到「退出」→ wxrec.stop。
//  SpringBoard 侧（CACCallRecord.m）收到通知后给录音 daemon 下指令。
//
//  ★ 不直接写 daemon 的命令文件：WeChat 沙盒写不了 /var/mobile/Library/CallAssist。
//  ★ Darwin 通知的 userInfo 不跨进程（真机实锤），所以只发「有/无」信号。
//  ★ 全程 @try/@catch + 日志，任何异常都不影响微信本身。
//

#import "CACWeChatRec.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static NSString *const kWXRecStartNotify = @"com.dev.callassiststatusbar.wxrec.start";
static NSString *const kWXRecStopNotify  = @"com.dev.callassiststatusbar.wxrec.stop";

static BOOL     gWXInstalled = NO;
static BOOL     gWXInCall    = NO;   // 本进程认为当前正在微信通话
static NSString *gWXLastCat    = nil;
static NSString *gWXLastMode   = nil;
static BOOL      gWXLastActive = NO;

// ★ v0.9.253：视频来电在「响铃阶段」根本不碰 AVAudioSession（只有接通后才切
//   VideoChat），靠音频轮询永远抓不到锁屏视频来电。改为接管 PushKit：
//   VoIP 推送一到就知道「来电话了」，还能拿到微信放在 payload 里的对端信息。
static NSString *const kWXStateNotify = @"com.dev.callassiststatusbar.wxstate";
static NSTimeInterval gWXLastPush = 0;
static BOOL           gWXIncoming = NO;
static NSString      *gWXPushName = nil;
static NSString      *gWXPushKind = nil;
static NSString      *gWXKind     = nil;   // video / voice（本通）
static NSString      *gWXBestName = nil;
static NSInteger      gWXBestScore = -999;
static NSInteger      gWXGeneration = 0;

// ★ v0.9.260：响铃心跳。以前 state 只在响铃开始时写一次，用户拒接后 SpringBoard
//   完全无从得知，只能一直震。现在响铃期间每 1.5s 刷一次 ts，SB 超过 8s 没收到
//   心跳就判定「已挂断」并停止震动/收卡。
static BOOL           gWXRingingPhase = NO;
static NSTimeInterval gWXRingBeat     = 0;
static BOOL           gWXSeenVoIPWin  = NO;   // 这通响铃见过 VoIP 窗口（界面已起来）
static int            gWXWinMisses    = 0;    // 连续几次没看到窗口

// 前向声明（PushKit 钩子在名字抓取实现之前）
static void CACWXScanRingUI(NSInteger gen, NSTimeInterval pushTs);
static void CACWXSaveName(NSString *name);

#pragma mark - 日志（沙盒内 tmp 一定能写，Media 尽力）

static void CACWXLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [wxrec] %@\n", [NSDate date], msg ?: @""];
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
        for (NSString *p in @[[NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-wxrec.log"],
                              @"/var/mobile/Media/cac-wxrec.log"]) {
            @try {
                NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
                if (fh) { [fh seekToEndOfFile]; [fh writeData:d]; [fh closeFile]; }
                else { [d writeToFile:p atomically:YES]; }
            } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}
}

/// ★ v0.9.227：响铃阶段（PlayAndRecord 但还没接通）就告诉 daemon「微信来电了」，
///   让它不要抢音频会话 —— 否则微信 setActive 失败，锁屏既没铃声也没震动、
///   视频来电连界面都不弹。
static void CACWXPostRing(void) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.dev.callassiststatusbar.wxring"),
                                         NULL, NULL, YES);
}

static void CACWXPost(BOOL start) {
    CFStringRef name = (__bridge CFStringRef)(start ? kWXRecStartNotify : kWXRecStopNotify);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         name, NULL, NULL, YES);
}

#pragma mark - 通话状态共享（给 SpringBoard / 守护进程）

/// ★ v0.9.253：微信沙盒写不了 /var/mobile/Media，也写不了
///   /var/mobile/Library/CallAssist —— 只能写自己容器的 tmp。
///   守护进程收到 wxstate 通知后会把这份文件镜像到 Library/CallAssist，
///   SpringBoard 再从镜像读（锁屏卡与录音命名都用它）。
static NSString *CACWXStatePath(void) {
    return [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-wxstate.plist"];
}

static void CACWXWriteState(NSString *phase, NSString *name, NSString *kind, BOOL incoming) {
    @try {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        d[@"phase"]    = phase ?: @"idle";
        if (name.length) d[@"name"] = name;
        if (kind.length) d[@"kind"] = kind;
        d[@"incoming"] = @(incoming);
        d[@"ts"]       = @([[NSDate date] timeIntervalSince1970]);
        [d writeToFile:CACWXStatePath() atomically:YES];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)kWXStateNotify,
                                             NULL, NULL, YES);
        CACWXLog(@"state=%@ name=%@ kind=%@ incoming=%d",
                 phase, name ?: @"-", kind ?: @"-", (int)incoming);
    } @catch (NSException *e) {}
}

#pragma mark - PushKit（VoIP 推送）

/// payload 里找对端昵称。微信不同版本字段名不一样，按常见键名递归找。
static NSString *CACWXFindName(NSDictionary *d, int depth) {
    if (depth > 4 || ![d isKindOfClass:[NSDictionary class]]) return nil;
    static NSArray *keys = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // ★ 真机取证（2026-11-27 21:26 的 VoIP 推送）：微信把发起人昵称放在
        //   cgcontent.lckinviter（"喜爱手工的儿子"），旧的键名一个都不命中，
        //   卡上只能显示「微信来电」。lckinviter 必须排最前。
        keys = @[@"lckinviter", @"lckInviter", @"inviter", @"inviterName",
                 @"nickname", @"nickName", @"fromNickname", @"fromNickName",
                 @"callerName", @"callerNickname", @"displayName", @"nickname_zh",
                 @"from", @"sender", @"name"];
    });
    for (NSString *k in keys) {
        id v = d[k];
        if (![v isKindOfClass:[NSString class]]) continue;
        NSString *t = [(NSString *)v stringByTrimmingCharactersInSet:
                       [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length < 1 || t.length > 32) continue;
        NSString *low = t.lowercaseString;
        if ([low isEqualToString:@"video"] || [low isEqualToString:@"voice"] ||
            [low isEqualToString:@"audio"] || [low isEqualToString:@"call"] ||
            [t hasPrefix:@"{"]) continue;
        return t;
    }
    for (id v in d.allValues)
        if ([v isKindOfClass:[NSDictionary class]]) {
            NSString *r = CACWXFindName(v, depth + 1);
            if (r.length) return r;
        }
    return nil;
}

/// 语音 / 视频。看不懂就不猜（卡片显示「微信来电」）。
static NSString *CACWXFindKind(NSDictionary *d, int depth) {
    if (depth > 4 || ![d isKindOfClass:[NSDictionary class]]) return nil;
    for (NSString *k in @[@"callType", @"mediaType", @"video", @"isVideo", @"type", @"mode"]) {
        id v = d[k];
        if (![v isKindOfClass:[NSString class]]) continue;
        NSString *t = [(NSString *)v lowercaseString];
        if ([t containsString:@"video"] || [t containsString:@"视频"]) return @"video";
        if ([t containsString:@"voice"] || [t containsString:@"audio"] ||
            [t containsString:@"语音"]) return @"voice";
    }
    for (id v in d.allValues)
        if ([v isKindOfClass:[NSDictionary class]]) {
            NSString *r = CACWXFindKind(v, depth + 1);
            if (r.length) return r;
        }
    return nil;
}

static IMP   gOrigSetDelegateIMP = NULL;
static IMP   gOrigPushIMP        = NULL;
static Class gHookedPushDelegate = Nil;

static void CACWXPushHook(id self, SEL _cmd, id registry, id payload, id type, id completion);

/// 老签名（iOS 8~10）：没有 completionHandler
static void CACWXPushHook3(id self, SEL _cmd, id registry, id payload, id type) {
    CACWXPushHook(self, _cmd, registry, payload, type, nil);
    if (gOrigPushIMP)
        ((void (*)(id, SEL, id, id, id))gOrigPushIMP)(self, _cmd, registry, payload, type);
}

static void CACWXPushHook(id self, SEL _cmd, id registry, id payload, id type, id completion) {
    @try {
        NSDictionary *dict = nil;
        @try { dict = [payload valueForKey:@"dictionaryPayload"]; } @catch (NSException *e) {}
        if (![dict isKindOfClass:[NSDictionary class]]) {
            @try { dict = [payload valueForKey:@"payload"]; } @catch (NSException *e) {}
        }
        CACWXLog(@"VoIP 推送 type=%@ payload=%@", type,
                 [dict isKindOfClass:[NSDictionary class]] ? dict : (payload ?: @"nil"));

        NSString *nm = [dict isKindOfClass:[NSDictionary class]] ? CACWXFindName(dict, 0) : nil;
        NSString *kd = [dict isKindOfClass:[NSDictionary class]] ? CACWXFindKind(dict, 0) : nil;

        gWXLastPush = [[NSDate date] timeIntervalSince1970];
        gWXIncoming = YES;
        gWXPushName = [nm copy];
        gWXPushKind = [kd copy];
        CACWXLog(@"★ VoIP 来电 name=%@ kind=%@", nm ?: @"?", kd ?: @"?");
        // 名字抓不到就让卡片先显示通用文案，接通后 UI 采样还会补
        CACWXWriteState(@"ring", nm, kd, YES);
        // ★ 响铃阶段只做一件事：判断「语音 / 视频」，**绝不改名字**。
        //   0.9.255 用全窗口采样抓名字，把聊天列表里的「二实小四6班家长群」
        //   当成来电人，卡上显示了群名 —— 已回退，名字只认推送里的 lckinviter。
        NSTimeInterval pushTs0 = gWXLastPush;
        NSInteger gen0 = gWXGeneration;
        for (NSNumber *d in @[@(0.6), @(1.4), @(2.4)]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                         (int64_t)([d doubleValue] * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ CACWXScanRingUI(gen0, pushTs0); });
        }
        // 60 秒没人接：把「来电」标记清掉。否则 5 分钟内用户主动拨出的微信电话
        // 会被误判成来电（方向、记录、tag 全错），自绘卡也不会自动收。
        NSTimeInterval pushTs = gWXLastPush;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(60.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (gWXInCall) return;
            if (gWXLastPush != pushTs) return;
            gWXIncoming = NO;
            CACWXLog(@"来电 60s 未接通 -> 清除来电标记并收起卡");
            CACWXWriteState(@"idle", gWXPushName, gWXPushKind, NO);
        });
    } @catch (NSException *e) {
        CACWXLog(@"推送处理异常 %@", e.reason ?: @"?");
    }

    // 必须继续交给微信自己（CallKit 上报 / 收尾 completion 都由它做）
    if (gOrigPushIMP && completion) {
        ((void (*)(id, SEL, id, id, id, id))gOrigPushIMP)(self, _cmd, registry, payload, type, completion);
    } else if (gOrigPushIMP) {
        // 3 参回调：不能在这里按 4 参调，由 CACWXPushHook3 负责链回原实现
    } else if (completion) {
        @try { ((void (^)(void))completion)(); } @catch (NSException *e) {}
    }
}

static void CACWXSetDelegateHook(id self, SEL _cmd, id delegate) {
    if (gOrigSetDelegateIMP)
        ((void (*)(id, SEL, id))gOrigSetDelegateIMP)(self, _cmd, delegate);
    if (!delegate) return;
    @try {
        Class cls = object_getClass(delegate);
        if (cls == gHookedPushDelegate) return;

        // 微信 8.0.80 的代理类是 VoIPPushService，用的不一定是 4 参新回调；
        // 先把所有 push 相关方法打出来，再按实际签名挂。
        unsigned int cnt = 0;
        Method *ms = class_copyMethodList(cls, &cnt);
        for (unsigned int i = 0; i < cnt; i++) {
            NSString *sn = NSStringFromSelector(method_getName(ms[i]));
            if ([sn rangeOfString:@"push" options:NSCaseInsensitiveSearch].location != NSNotFound)
                CACWXLog(@"  VoIPPushService 方法 %@", sn);
        }
        if (ms) free(ms);

        SEL sel4 = NSSelectorFromString(@"pushRegistry:didReceiveIncomingPushWithPayload:forType:completionHandler:");
        // ★ 微信 8.0.80 的真实签名（真机枚举出来的）：withCompletionHandler:
        SEL sel4b = NSSelectorFromString(@"pushRegistry:didReceiveIncomingPushWithPayload:forType:withCompletionHandler:");
        SEL sel3 = NSSelectorFromString(@"pushRegistry:didReceiveIncomingPushWithPayload:forType:");
        Method m = class_getInstanceMethod(cls, sel4);
        if (!m) m = class_getInstanceMethod(cls, sel4b);
        if (m) {
            gOrigPushIMP = method_getImplementation(m);
            method_setImplementation(m, (IMP)CACWXPushHook);
            gHookedPushDelegate = cls;
            CACWXLog(@"已接管 PushKit 4 参回调 %@", NSStringFromClass(cls));
            return;
        }
        m = class_getInstanceMethod(cls, sel3);
        if (m) {
            gOrigPushIMP = method_getImplementation(m);
            method_setImplementation(m, (IMP)CACWXPushHook3);
            gHookedPushDelegate = cls;
            CACWXLog(@"已接管 PushKit 3 参回调 %@", NSStringFromClass(cls));
            return;
        }
        CACWXLog(@"PushKit 代理 %@ 没有可挂的回调", NSStringFromClass(cls));
    } @catch (NSException *e) {
        CACWXLog(@"接管 PushKit 异常 %@", e.reason ?: @"?");
    }
}

/// 必须尽早装（CACWeChatRecInstall 里同步调用），不能等到 0.4s/4s 的延迟之后 ——
/// 微信在启动早期就会 setDelegate，晚了就抓不到代理类。
static void CACWXInstallPushHook(void) {
    @try {
        Class cls = NSClassFromString(@"PKPushRegistry");
        if (!cls) { CACWXLog(@"没有 PKPushRegistry"); return; }
        SEL sel = NSSelectorFromString(@"setDelegate:");
        Method m = class_getInstanceMethod(cls, sel);
        if (!m) { CACWXLog(@"PKPushRegistry 没有 setDelegate:"); return; }
        gOrigSetDelegateIMP = method_getImplementation(m);
        method_setImplementation(m, (IMP)CACWXSetDelegateHook);
        CACWXLog(@"PushKit setDelegate 已挂");
    } @catch (NSException *e) {
        CACWXLog(@"装 PushKit 异常 %@", e.reason ?: @"?");
    }
}

#pragma mark - 抓取对端显示名（给录音文件名用）

/// v0.9.224：微信通话接通时，从当前界面上的 UILabel 找对端昵称/备注。
/// 微信的 MM.sqlite 是加密的，daemon 读不到，只能由微信进程自己抓 UI。
/// 过滤掉按钮/系统文案，取候选里最像人名的那个，写到容器 tmp 给 daemon 读。

/// 微信通话界面上的操作文案，绝不能当成人名（0.9.224 真机把「转发」写成了对端名）
static BOOL CACWXIsJunkText(NSString *t) {
    static NSArray *bad = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        bad = @[@"接听", @"拒绝", @"挂断", @"接", @"免提", @"静音", @"视频", @"语音",
                @"取消", @"返回", @"提醒", @"信息", @"消息", @"通话", @"通话中",
                @"正在", @"等待", @"连接", @"网络", @"摄像", @"扬声", @"麦克风",
                @"对方", @"未知", @"号码", @"微信", @"WeChat", @"sip", @"00:",
                @"切换", @"添加", @"保持", @"拒接", @"忙线", @"无应答", @"转发",
                @"复制", @"收藏", @"删除", @"更多", @"头像", @"图片", @"表情",
                @"拍摄", @"相册", @"位置", @"红包", @"发送", @"按住", @"输入",
                @"确定", @"完成", @"编辑", @"关闭", @"稍后", @"知道了", @"全屏",
                @"小窗", @"最小化", @"画质", @"清晰度", @"美颜", @"滤镜", @"特效",
                @"聊天", @"群聊", @"邀请", @"来电", @"去电", @"呼叫", @"铃声",
                @"振铃", @"结束", @"对方忙", @"未接", @"录音", @"10MB"];
    });
    for (NSString *b in bad)
        if ([t rangeOfString:b options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}

/// 给候选文字打分：通话页顶部的名字字号大、位置靠上；按钮/菜单文字字号小、带 Button trait。
static NSInteger CACWXNameScore(NSString *t, UILabel *lab, UIView *v) {
    if (![t isKindOfClass:[NSString class]]) return -1000;
    if (t.length < 2 || t.length > 24) return -1000;
    if ([t rangeOfString:@"\n"].location != NSNotFound) return -1000;
    if (CACWXIsJunkText(t)) return -1000;
    NSRange r = [t rangeOfString:@"[\\u4e00-\\u9fffA-Za-z]" options:NSRegularExpressionSearch];
    if (r.location == NSNotFound) return -1000;
    if (v.hidden || v.alpha < 0.2) return -1000;

    NSInteger sc = 0;
    CGFloat fs = lab.font.pointSize;
    if (fs >= 20) sc += 70;
    else if (fs >= 16) sc += 45;
    else if (fs >= 13) sc += 12;
    else sc -= 30;

    CGRect f = [v convertRect:v.bounds toView:nil];
    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
    if (sh <= 0) sh = 812;
    CGFloat midY = CGRectGetMidY(f);
    if (midY < sh * 0.45) sc += 45;
    else if (midY > sh * 0.75) sc -= 35;

    NSString *cls = NSStringFromClass([v class]);
    NSString *sup = NSStringFromClass([v.superview class]);
    for (NSString *k in @[@"Name", @"Nick", @"Title", @"Contact"]) {
        if ([cls rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [sup rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) sc += 55;
    }
    if ((v.accessibilityTraits & UIAccessibilityTraitButton) != 0) sc -= 180;
    if (lab.textAlignment == NSTextAlignmentCenter) sc += 8;
    return sc;
}

static void CACWXCollectCandidates(UIView *v, NSMutableArray *out, int depth) {
    if (!v || depth > 24 || v.hidden || v.alpha < 0.05) return;
    NSString *cls = NSStringFromClass([v class]);
    if ([cls rangeOfString:@"CAC"].location != NSNotFound) return;
    if ([v isKindOfClass:[UILabel class]]) {
        UILabel *lab = (UILabel *)v;
        NSString *t = lab.text;
        NSInteger sc = CACWXNameScore(t, lab, v);
        if (sc > -500) {
            CGRect f = [v convertRect:v.bounds toView:nil];
            [out addObject:@{@"text": t, @"score": @(sc), @"cls": cls,
                             @"y": @((int)f.origin.y), @"font": @(lab.font.pointSize)}];
        }
    }
    for (UIView *sub in v.subviews) CACWXCollectCandidates(sub, out, depth + 1);
}

/// 首次接通时打一份视图树摘要，下一版要精确定位可以直接看日志，不再靠猜。
static void CACWXDumpTreeOnce(void) {
    static BOOL dumped = NO;
    if (dumped) return;
    dumped = YES;
    @try {
        NSMutableString *m = [NSMutableString stringWithString:@"视图树: "];
        id app = [UIApplication sharedApplication];
        NSArray *wins = [app valueForKey:@"windows"] ?: @[];
        for (UIWindow *w in wins) {
            [m appendFormat:@"\nW(%@ lev=%ld) ", NSStringFromClass([w class]), (long)w.windowLevel];
            NSArray *cands = [NSMutableArray array];
            CACWXCollectCandidates(w, (NSMutableArray *)cands, 0);
            for (NSDictionary *d in cands) {
                [m appendFormat:@"\n  %@ y=%@ fs=%@ score=%@ [%@]",
                 d[@"text"], d[@"y"], d[@"font"], d[@"score"], d[@"cls"]];
            }
        }
        CACWXLog(@"%@", m);
    } @catch (NSException *e) { CACWXLog(@"dump 异常 %@", e.reason ?: @"?"); }
}

/// 响铃阶段只判「语音 / 视频」，名字一律不碰（只认推送里的 cgcontent.lckinviter）。
///
/// ★ v0.9.258 关键修复：微信的 VoIP 界面是 present 在聊天界面之上的，
///   `VoIPMainWindow` 的视图树里同时挂着 presenter（整个聊天列表 + 会话页）。
///   0.9.257 扫整棵树，聊天记录里的「邀请你视频通话」气泡被当成本次来电类型，
///   于是语音来电被判成 video，全屏卡把微信原生的语音界面整个盖住。
///   现在先找「接听」按钮，只扫它所在的那个整屏容器（真正的来电界面）。
static UIView *CACWXPanelForView(UIView *v, UIWindow *win) {
    // 只取「最近的全屏祖先」= 来电界面自己的根视图。
    // 不能一路走到 window 的直接子视图 —— 那很可能就是 presenter 的根视图，
    // 里面挂着整个聊天列表，污染就回来了。
    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
    if (sh <= 0) sh = 812;
    UIView *cur = v;
    int guard = 0;
    while (cur && cur != win && guard++ < 40) {
        if (cur.bounds.size.height >= sh * 0.7) return cur;
        if (cur.superview == win) return nil;
        cur = cur.superview;
    }
    return nil;
}

static NSString *CACWXFlatTitle(NSString *t) {
    if (![t isKindOfClass:[NSString class]]) return nil;
    NSString *f = [t stringByReplacingOccurrencesOfString:@"\n" withString:@""];
    f = [f stringByReplacingOccurrencesOfString:@"\r" withString:@""];
    f = [f stringByReplacingOccurrencesOfString:@" " withString:@""];
    return f;
}

static void CACWXScanRingUI(NSInteger gen, NSTimeInterval pushTs) {
    @try {
        if (gWXInCall) return;
        if (gWXLastPush != pushTs) return;

        NSArray *wins = [[UIApplication sharedApplication] valueForKey:@"windows"] ?: @[];
        UIWindow *voipWin = nil;
        UIView   *panel   = nil;
        CGFloat   bestArea = 0;
        BOOL      foundVoIPWindow = NO;

        for (UIWindow *w in wins) {
            NSString *wc = NSStringFromClass([w class]);
            if ([wc rangeOfString:@"VoIP" options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
            foundVoIPWindow = YES;
            if (!voipWin) voipWin = w;

            // 找「接听」按钮：聊天页的历史通话气泡里也可能有同文案的按钮，
            // 所以取「所在容器面积最大」的那个 —— 来电界面是整屏的。
            NSMutableArray *stack = [NSMutableArray arrayWithObject:w];
            int guard = 0;
            while (stack.count && guard++ < 6000) {
                UIView *v = stack.lastObject;
                [stack removeLastObject];
                if ([v isKindOfClass:[UIButton class]]) {
                    NSString *flat = CACWXFlatTitle([((UIButton *)v) titleForState:UIControlStateNormal]);
                    // 「接听」键必须落在屏幕下半部分 —— 聊天详情页的通话气泡里
                    // 也有同文案的按钮，靠位置把它排除掉。
                    CGRect bf = [v convertRect:v.bounds toView:nil];
                    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
                    if ([flat isEqualToString:@"接听"] && sh > 0 && bf.origin.y > sh * 0.5) {
                        UIView *p = CACWXPanelForView(v, w);
                        if (p) {
                            CGFloat a = p.bounds.size.width * p.bounds.size.height;
                            if (a > bestArea) { bestArea = a; panel = p; }
                        }
                    }
                }
                for (UIView *sub in v.subviews) [stack addObject:sub];
            }
        }

        if (!panel) {
            CACWXLog(@"VoIP 窗口=%@ 没找到整屏来电容器（界面还没建好），本轮不判定",
                     foundVoIPWindow ? @"有" : @"无");
            return;
        }

        NSMutableString *all = [NSMutableString string];
        NSString *kind = nil;
        BOOL hasVideoPreview = NO;
        NSMutableArray *st = [NSMutableArray arrayWithObject:panel];
        int g2 = 0;
        while (st.count && g2++ < 6000) {
            UIView *v = st.lastObject;
            [st removeLastObject];
            NSString *vc = NSStringFromClass([v class]);
            if ([vc rangeOfString:@"VideoPreview" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [vc rangeOfString:@"CameraPreview" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [vc rangeOfString:@"VideoRender" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [vc rangeOfString:@"GLKView" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                hasVideoPreview = YES;
                [all appendFormat:@"<预览:%@> ", vc];
            }
            NSString *t = nil;
            if ([v isKindOfClass:[UILabel class]]) t = ((UILabel *)v).text;
            else if ([v isKindOfClass:[UIButton class]]) t = [((UIButton *)v) titleForState:UIControlStateNormal];
            if (t.length) {
                [all appendFormat:@"[%@] ", CACWXFlatTitle(t)];
                if (!kind) {
                    if ([t rangeOfString:@"视频"].location != NSNotFound ||
                        [t rangeOfString:@"翻转"].location != NSNotFound ||
                        [t rangeOfString:@"摄像头"].location != NSNotFound ||
                        [t rangeOfString:@"切换"].location != NSNotFound) kind = @"video";
                    else if ([t rangeOfString:@"语音"].location != NSNotFound ||
                             [t rangeOfString:@"免提"].location != NSNotFound) kind = @"voice";
                }
            }
            for (UIView *sub in v.subviews) [st addObject:sub];
        }
        if (hasVideoPreview) kind = @"video";

        CACWXLog(@"来电容器 %dx%d 预览=%d 文案=%@ -> kind=%@",
                 (int)panel.bounds.size.width, (int)panel.bounds.size.height,
                 (int)hasVideoPreview, all.length ? all : @"(空)", kind ?: @"?");

        if (!kind.length) return;   // 判不出就当语音：不弹卡，交回微信原生界面
        if (gWXPushKind.length == 0 || ![gWXPushKind isEqualToString:kind]) {
            gWXPushKind = [kind copy];
            gWXKind = [kind copy];
            CACWXWriteState(@"ring", gWXPushName, kind, YES);
            CACWXLog(@"响铃判定 kind=%@（名字保持 %@）", kind, gWXPushName ?: @"-");
        }
    } @catch (NSException *e) {
        CACWXLog(@"响铃判定异常 %@", e.reason ?: @"?");
    }
}

static void CACWXSaveName(NSString *name) {
    NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-wxname.txt"];
    [name writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    // ★ v0.9.250：微信去电时 SpringBoard 里没有 CXCall，拿不到对端信息；
    //   录音文件名只能靠这个共享文件（SB 读不到微信容器的 tmp 路径）。
    @try {
        [name writeToFile:@"/var/mobile/Media/cac-wxname.txt"
               atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    } @catch (NSException *e) {}
    CACWXLog(@"★ 存对端名字 %@ score=%ld -> %@", name, (long)gWXBestScore, p);
}

/// 多轮采样：接通瞬间 UI 往往还没填好，0.5s / 1.2s / 2.5s 各抓一次，取分数最高的。
static void CACWXGrabAndSaveName(NSInteger gen) {
    @try {
        NSMutableArray *cands = [NSMutableArray array];
        id app = [UIApplication sharedApplication];
        NSArray *wins = [app valueForKey:@"windows"] ?: @[];
        for (UIWindow *w in wins) CACWXCollectCandidates(w, cands, 0);
        [cands sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"score" ascending:NO]]];
        if (cands.count) {
            NSMutableArray *top = [NSMutableArray array];
            for (NSUInteger i = 0; i < MIN((NSUInteger)8, cands.count); i++) {
                NSDictionary *d = cands[i];
                [top addObject:[NSString stringWithFormat:@"%@(%@,%@,%@)",
                                d[@"text"], d[@"score"], d[@"y"], d[@"cls"]]];
            }
            CACWXLog(@"候选 %lu: %@", (unsigned long)cands.count, [top componentsJoinedByString:@" | "]);
        }
        NSDictionary *best = cands.firstObject;
        NSString *name = best[@"text"];
        NSInteger score = [best[@"score"] integerValue];
        if (gen != gWXGeneration) return;          // 通话已结束，别再落盘
        if (name.length && score >= 40 && score > gWXBestScore) {
            gWXBestName = name;
            gWXBestScore = score;
            CACWXSaveName(name);
        }
    } @catch (NSException *e) {
        CACWXLog(@"抓名字异常 %@", e.reason ?: @"?");
    }
}

/// 会话是否处于「微信通话」形态
/// 响铃/通话界面在不在（只看顶层窗口类名，别去扫整棵树 —— 每 0.5s 一次扛不住）。
static BOOL CACWXHasVoIPWindow(void) {
    @try {
        NSArray *wins = [[UIApplication sharedApplication] valueForKey:@"windows"] ?: @[];
        for (UIWindow *w in wins) {
            if ([NSStringFromClass([w class]) rangeOfString:@"VoIP"
                                                    options:NSCaseInsensitiveSearch].location != NSNotFound)
                return YES;
        }
    } @catch (NSException *e) {}
    return NO;
}

static BOOL CACWXIsVoIPSession(AVAudioSession *s) {
    NSString *cat = s.category ?: @"";
    NSString *mode = s.mode ?: @"";
    BOOL playAndRecord = [cat isEqualToString:AVAudioSessionCategoryPlayAndRecord];
    BOOL voipMode = ([mode isEqualToString:AVAudioSessionModeVideoChat] ||
                     [mode isEqualToString:AVAudioSessionModeVoiceChat]);
    return playAndRecord && voipMode;
}

static void CACWXOnAudioChange(NSNotification *n) {
    @autoreleasepool {
        @try {
            AVAudioSession *s = [AVAudioSession sharedInstance];
            NSString *cat  = s.category  ?: @"(nil)";
            NSString *mode = s.mode      ?: @"(nil)";
            BOOL active = NO;
            @try { active = [[s valueForKey:@"active"] boolValue]; } @catch (NSException *e) {}
            // 轮询每 0.5s 一次，只在状态变化时写日志，免得刷屏
            if (n || ![cat isEqualToString:gWXLastCat] ||
                ![mode isEqualToString:gWXLastMode] || active != gWXLastActive) {
                CACWXLog(@"event=%@ cat=%@ mode=%@ active=%d inCall=%d",
                         n.name ?: @"(poll)", cat, mode, (int)active, (int)gWXInCall);
            }

            // 响铃：微信已切到 PlayAndRecord 但还没进入通话模式
            BOOL nowVoIP = CACWXIsVoIPSession(s);
            BOOL ringing = [cat isEqualToString:AVAudioSessionCategoryPlayAndRecord] &&
                           !gWXInCall && !nowVoIP;
            if (ringing) {
                static NSTimeInterval lastRing = 0;
                NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
                if (now - lastRing > 3.0) {
                    lastRing = now;
                    CACWXPostRing();
                    CACWXLog(@"响铃 cat=%@ mode=%@ active=%d -> wxring", cat, mode, (int)active);
                }

                if (!gWXRingingPhase) {
                    gWXRingingPhase = YES;
                    gWXRingBeat = now;
                    gWXSeenVoIPWin = NO;
                    gWXWinMisses = 0;
                    NSString *nm = gWXBestName.length ? gWXBestName : gWXPushName;
                    CACWXWriteState(@"ring", nm, gWXPushKind ?: @"voice", YES);
                    CACWXLog(@"响铃开始（心跳启动）kind=%@", gWXPushKind ?: @"voice");
                } else if (now - gWXRingBeat >= 1.5) {
                    // 心跳：只刷 ts，让 SpringBoard 知道这通还在响
                    gWXRingBeat = now;
                    NSString *nm = gWXBestName.length ? gWXBestName : gWXPushName;
                    NSString *kd = gWXPushKind.length ? gWXPushKind : (gWXKind ?: @"voice");
                    CACWXWriteState(@"ring", nm, kd, YES);
                }

                // 「界面还在不在」是拒接/挂断最直接的证据：
                // 响铃时微信必定有自己的 VoIP 窗口，被拒接后这个窗口就被收掉了。
                if (CACWXHasVoIPWindow()) {
                    gWXSeenVoIPWin = YES;
                    gWXWinMisses = 0;
                } else if (gWXSeenVoIPWin) {
                    gWXWinMisses++;
                    if (gWXWinMisses >= 3) {   // 连续 ~1.5s 没窗口 -> 判定结束
                        gWXRingingPhase = NO;
                        gWXWinMisses = 0;
                        NSString *nm = gWXBestName.length ? gWXBestName : gWXPushName;
                        CACWXWriteState(@"idle", nm, gWXKind ?: @"voice", YES);
                        CACWXLog(@"来电界面已消失 -> idle（拒接/挂断）");
                    }
                }
            } else if (gWXRingingPhase && !nowVoIP) {
                // 响铃状态掉了但没接通 = 拒接 / 超时 / 对方取消
                gWXRingingPhase = NO;
                NSString *nm = gWXBestName.length ? gWXBestName : gWXPushName;
                CACWXWriteState(@"idle", nm, gWXKind ?: (gWXPushKind ?: @"voice"), YES);
                CACWXLog(@"响铃结束但未接通 -> idle cat=%@ mode=%@", cat, mode);
            }
            if (nowVoIP && !gWXInCall) {
                gWXInCall = YES;
                gWXGeneration++;
                NSInteger gen = gWXGeneration;
                gWXBestName = nil;
                gWXBestScore = -999;
                NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
                // ★ v0.9.253：方向只认 PushKit —— 微信无论来电去电都不进 CallKit，
                //   以前用「有没有 CXCall」判断，来电去电全错。5 分钟内收到过 VoIP
                //   推送就算来电（挂断时会把 gWXIncoming 清掉）。
                BOOL incoming = (gWXIncoming && gWXLastPush > 0 && (now - gWXLastPush < 300.0));
                NSString *kind = [mode isEqualToString:AVAudioSessionModeVideoChat] ? @"video" : @"voice";
                if (!incoming && gWXPushKind.length) kind = gWXPushKind;
                gWXKind = [kind copy];
                // 上一通残留的名字先清掉，免得串到这一通
                @try {
                    NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-wxname.txt"];
                    [[NSFileManager defaultManager] removeItemAtPath:p error:NULL];
                } @catch (NSException *e) {}
                gWXRingingPhase = NO;
                // ★ v0.9.260：接通这一帧必须立刻开始录音。
                //   以前这里是「抓界面名字 → 等 0.25s 让守护进程镜像 state → 再发 start」，
                //   再叠加 0.5s 的音频轮询，用户接听后头一两句经常丢。
                //   名字用推送里的 lckinviter 就够（录音文件命名也用得到），
                //   界面抓取挪到 start 之后再做。
                NSString *nm = gWXPushName;
                if (!nm.length) nm = @"微信通话";
                CACWXWriteState(@"talking", nm, kind, incoming);
                CACWXPost(YES);
                CACWXLog(@"★ START 发出 wxrec.start（cat=%@ mode=%@ incoming=%d kind=%@ name=%@）",
                         cat, mode, (int)incoming, kind, nm);
                // 名字随后补抓，命中后写进 txt 给 daemon 改文件名
                CACWXDumpTreeOnce();
                CACWXGrabAndSaveName(gen);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ CACWXGrabAndSaveName(gen); });
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ CACWXGrabAndSaveName(gen); });
            } else if (!nowVoIP && gWXInCall) {
                gWXInCall = NO;
                gWXRingingPhase = NO;
                gWXGeneration++;
                NSInteger gen = gWXGeneration;
                BOOL incoming = gWXIncoming;
                NSString *nm = gWXBestName.length ? gWXBestName : gWXPushName;
                if (!nm.length) nm = @"微信通话";
                NSString *kind = gWXKind.length ? gWXKind : (gWXPushKind ?: @"voice");
                CACWXWriteState(@"idle", nm, kind, incoming);
                CACWXPost(NO);
                CACWXLog(@"★ STOP 发出 wxrec.stop（cat=%@ mode=%@ incoming=%d kind=%@）",
                         cat, mode, (int)incoming, kind);
                gWXIncoming = NO;
                // 不能立刻删：daemon 收 stop 后还要混流，名字文件要留到它改完名。
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    if (gen != gWXGeneration) return;
                    @try {
                        NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-wxname.txt"];
                        [[NSFileManager defaultManager] removeItemAtPath:p error:NULL];
                    } @catch (NSException *e) {}
                });
            }
            gWXLastCat = cat;
            gWXLastMode = mode;
            gWXLastActive = active;
        } @catch (NSException *e) {
            CACWXLog(@"exception=%@", e.reason ?: @"?");
        }
    }
}

#pragma mark - AVAudioSession 即时判定（v0.9.260）

/// 轮询最快也要 0.25s。接听瞬间微信必定会 setActive:YES 并切换 category/mode，
/// 把这两个方法钩住，就能在「接听那一帧」立刻判定，而不是等下一次轮询。
static void CACWXTriggerPoll(void) {
    static BOOL inFlight = NO;
    if (inFlight) return;
    inFlight = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        @autoreleasepool {
            @try { CACWXOnAudioChange(nil); } @catch (NSException *e) {}
            inFlight = NO;
        }
    });
}

static BOOL (*gWXOrigSetActive)(id, SEL, BOOL, NSError **) = NULL;
static BOOL CACWXSetActiveHook(id self, SEL _cmd, BOOL active, NSError **outError) {
    BOOL r = gWXOrigSetActive ? gWXOrigSetActive(self, _cmd, active, outError) : NO;
    if (active) CACWXTriggerPoll();
    return r;
}

static BOOL (*gWXOrigSetCat)(id, SEL, NSString *, NSString *, NSUInteger, NSError **) = NULL;
static BOOL CACWXSetCatHook(id self, SEL _cmd, NSString *cat, NSString *mode,
                            NSUInteger opts, NSError **outError) {
    BOOL r = gWXOrigSetCat ? gWXOrigSetCat(self, _cmd, cat, mode, opts, outError) : NO;
    CACWXTriggerPoll();
    return r;
}

static void CACWXInstallAudioHooks(void) {
    @try {
        Class c = NSClassFromString(@"AVAudioSession");
        if (!c) { CACWXLog(@"没有 AVAudioSession 类"); return; }
        Method m1 = class_getInstanceMethod(c, @selector(setActive:error:));
        if (m1) {
            gWXOrigSetActive = (BOOL (*)(id, SEL, BOOL, NSError **))method_getImplementation(m1);
            method_setImplementation(m1, (IMP)CACWXSetActiveHook);
        }
        SEL s2 = @selector(setCategory:mode:options:error:);
        Method m2 = class_getInstanceMethod(c, s2);
        if (m2) {
            gWXOrigSetCat = (BOOL (*)(id, SEL, NSString *, NSString *, NSUInteger, NSError **))
                            method_getImplementation(m2);
            method_setImplementation(m2, (IMP)CACWXSetCatHook);
        }
        CACWXLog(@"AVAudioSession 钩子 setActive=%d setCategory=%d", m1 != NULL, m2 != NULL);
    } @catch (NSException *e) {
        CACWXLog(@"装 AVAudioSession 钩子异常 %@", e.reason ?: @"?");
    }
}

#pragma mark - 安装

static void CACWXStartPolling(void) {
    @try {
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        NSOperationQueue *q = [NSOperationQueue mainQueue];
        // SDK 没有 CategoryChange 通知，主要靠 0.5s 轮询；这两个通知用于即时响应
        [nc addObserverForName:AVAudioSessionRouteChangeNotification
                        object:nil queue:q
                   usingBlock:^(NSNotification *n) { CACWXOnAudioChange(n); }];
        [nc addObserverForName:AVAudioSessionInterruptionNotification
                        object:nil queue:q
                   usingBlock:^(NSNotification *n) { CACWXOnAudioChange(n); }];
        // ★ v0.9.226：锁屏视频来电只有震动、没有横幅时，用生命周期日志判断
        //   微信到底有没有被 VoIP push 唤醒（唤醒但没界面 ≠ 没收到 push）。
        [nc addObserverForName:UIApplicationWillResignActiveNotification
                        object:nil queue:q
                   usingBlock:^(NSNotification *n) {
            CACWXLog(@"生命周期 将失活 inCall=%d", (int)gWXInCall);
        }];
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification
                        object:nil queue:q
                   usingBlock:^(NSNotification *n) {
            CACWXLog(@"生命周期 已后台 inCall=%d", (int)gWXInCall);
        }];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil queue:q
                   usingBlock:^(NSNotification *n) {
            CACWXLog(@"生命周期 已激活 inCall=%d", (int)gWXInCall);
        }];
        // 装的时候通话可能已经开始，读一次当前状态兜底
        CACWXOnAudioChange(nil);
        // ★ 轮询：微信切换 category/mode 没有公开通知，只能定时读
        static NSTimer *timer = nil;
        // ★ v0.9.260：0.5s → 0.25s。接通的判定完全靠这个轮询（兜底），
        //   间隔越短，录音开始得越早；setActive/setCategory 钩子负责更快的即时判定。
        timer = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES
                                                block:^(NSTimer *t) { (void)t; CACWXOnAudioChange(nil); }];
        [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    } @catch (NSException *e) {
        CACWXLog(@"install exception=%@", e.reason ?: @"?");
    }
}

void CACWeChatRecInstall(void) {
    if (gWXInstalled) return;
    NSString *pn = [[NSProcessInfo processInfo] processName] ?: @"";
    if (![pn isEqualToString:@"WeChat"]) return;
    gWXInstalled = YES;

    // ★ v0.9.253：PushKit 必须同步装（微信启动早期就 setDelegate）
    CACWXInstallPushHook();
    // ★ v0.9.260：接听瞬间即时判定，不再只靠轮询
    CACWXInstallAudioHooks();
    CACWXLog(@"install process=%@", pn);

    // ★ v0.9.251：微信进程被 VoIP push 冷启动时，不能在头几秒就开始 0.5s 轮询
    //   （0.9.226 的「锁屏视频来电只震动、不弹界面」就是冷启动阶段抢了主线程）。
    //   去电场景微信早就在前台，这里立即装；后台被唤醒则延后 4 秒。
    BOOL active = NO;
    @try {
        active = ([UIApplication sharedApplication].applicationState == UIApplicationStateActive);
    } @catch (NSException *e) {}
    // PushKit 已经提前接管，轮询只负责「接通/挂断」；后台唤醒 1.5s 足够，
    // 太长会把接通后的头几秒录丢（0.9.253 之前是 4s）。
    NSTimeInterval delay = active ? 0.4 : 1.5;
    CACWXLog(@"install process=%@ state=%d delay=%.1fs", pn, (int)active, delay);

    if (delay <= 0.0) {
        CACWXStartPolling();
    } else {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ CACWXStartPolling(); });
    }
}
