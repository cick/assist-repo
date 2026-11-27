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

static NSString *const kWXRecStartNotify = @"com.dev.callassiststatusbar.wxrec.start";
static NSString *const kWXRecStopNotify  = @"com.dev.callassiststatusbar.wxrec.stop";

static BOOL     gWXInstalled = NO;
static BOOL     gWXInCall    = NO;   // 本进程认为当前正在微信通话
static NSString *gWXLastCat    = nil;
static NSString *gWXLastMode   = nil;
static BOOL      gWXLastActive = NO;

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

#pragma mark - 抓取对端显示名（给录音文件名用）

/// v0.9.224：微信通话接通时，从当前界面上的 UILabel 找对端昵称/备注。
/// 微信的 MM.sqlite 是加密的，daemon 读不到，只能由微信进程自己抓 UI。
/// 过滤掉按钮/系统文案，取候选里最像人名的那个，写到容器 tmp 给 daemon 读。
static NSString *gWXBestName = nil;
static NSInteger gWXBestScore = -999;
static NSInteger gWXGeneration = 0;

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
            BOOL ringing = [cat isEqualToString:AVAudioSessionCategoryPlayAndRecord] && !gWXInCall;
            if (ringing) {
                static NSTimeInterval lastRing = 0;
                NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
                if (now - lastRing > 3.0) {
                    lastRing = now;
                    CACWXPostRing();
                    CACWXLog(@"响铃 cat=%@ mode=%@ active=%d -> wxring", cat, mode, (int)active);
                }
            }

            BOOL nowVoIP = CACWXIsVoIPSession(s);
            if (nowVoIP && !gWXInCall) {
                gWXInCall = YES;
                gWXGeneration++;
                NSInteger gen = gWXGeneration;
                gWXBestName = nil;
                gWXBestScore = -999;
                // 上一通残留的名字先清掉，免得串到这一通
                @try {
                    NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-wxname.txt"];
                    [[NSFileManager defaultManager] removeItemAtPath:p error:NULL];
                } @catch (NSException *e) {}
                // ★ v0.9.251：把「语音 / 视频」写到共享文件，SpringBoard 侧补通话记录时要用
                //   （它拿不到微信进程的 AVAudioSession，无法自己判断）。
                @try {
                    NSString *kind = [mode isEqualToString:AVAudioSessionModeVideoChat]
                                     ? @"video" : @"voice";
                    [kind writeToFile:@"/var/mobile/Media/cac-wxmode.txt"
                           atomically:YES encoding:NSUTF8StringEncoding error:NULL];
                } @catch (NSException *e) {}
                CACWXPost(YES);
                CACWXLog(@"★ START 发出 wxrec.start（cat=%@ mode=%@）", cat, mode);
                // 0.9.225：三连采样 + 诊断 dump。daemon 在 MEDIA 落盘时会再读一次，
                // 所以晚几秒写文件也能把「未知号码」改成真名。
                CACWXDumpTreeOnce();
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ CACWXGrabAndSaveName(gen); });
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ CACWXGrabAndSaveName(gen); });
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ CACWXGrabAndSaveName(gen); });
            } else if (!nowVoIP && gWXInCall) {
                gWXInCall = NO;
                gWXGeneration++;
                NSInteger gen = gWXGeneration;
                CACWXPost(NO);
                CACWXLog(@"★ STOP 发出 wxrec.stop（cat=%@ mode=%@）", cat, mode);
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
        timer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES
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

    // ★ v0.9.251：微信进程被 VoIP push 冷启动时，不能在头几秒就开始 0.5s 轮询
    //   （0.9.226 的「锁屏视频来电只震动、不弹界面」就是冷启动阶段抢了主线程）。
    //   去电场景微信早就在前台，这里立即装；后台被唤醒则延后 4 秒。
    BOOL active = NO;
    @try {
        active = ([UIApplication sharedApplication].applicationState == UIApplicationStateActive);
    } @catch (NSException *e) {}
    NSTimeInterval delay = active ? 0.4 : 4.0;
    CACWXLog(@"install process=%@ state=%d delay=%.1fs", pn, (int)active, delay);

    if (delay <= 0.0) {
        CACWXStartPolling();
    } else {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ CACWXStartPolling(); });
    }
}
