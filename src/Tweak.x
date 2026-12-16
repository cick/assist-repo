//
//  Tweak.x
//  CallAssistStatusBar v2
//
//  ★ 与旧版最大的区别：本文件【没有任何 %hook】。
//
//  旧版在 UIStatusBar/_UIStatusBar 的 layoutSubviews 里 addSubview + 改 frame +
//  隐藏状态栏 item，会把状态栏拖进「重排 → hook → 再重排」的循环，
//  SpringBoard 因此在启动/respring 阶段直接卡死（装完就死机）。
//
//  现在只做两件事：
//    1) 注册偏好变更的 Darwin 通知
//    2) 启动 1.5 秒后按偏好决定是否启动叠加层定时器
//  挂载完全由 CACController 自己的 NSTimer 完成，频率可控、幂等、可重入保护。
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "CACPrefs.h"           // ★ 0.9.367：总开关 masterEnabled
#import "CACController.h"
#import "CACTimeHook.h"
#import "CACIconFilter.h"
#import "CACCrash.h"        // ★ v0.9.29：崩溃现场记录器（未捕获异常 + 致命信号）
#import "CACShared.h"        // ★ v0.9.89：CACSharedIsAppHostProcess()（进程宿主判定）
#import "CACStatusItemGeometry.h"  // ★ v0.9.106：状态栏单 item 的位置 / 缩放微调
#import "CACVibration.h"           // ★ v0.9.107：接通 / 断开振动
#import "CACT9Probe.h"             // ★ v0.9.108：T9 拨号盘现场取证（临时诊断，只读）
#import "CACT9.h"                  // ★ v0.9.110：拨号盘 T9 拼音搜号
#import "CACCallRecord.h"          // ★ v0.9.170：通话录音（指令端；采集在 root 守护进程）
#import "CACRecPlayback.h"        // ★ v0.9.174：通话记录详情页内嵌录音播放条
#import "CACRecordingsTab.h"       // ★ v0.9.184：录音文件列表替换语音留言 Tab
#import "CACCPUFreq.h"            // ★ v0.9.322：胶囊 CPU MHz 实时估算
#import "CACBubbleExtra.h"

extern void CACHolidayAlarmInstall(void);        // ★ v0.9.324：胶囊扩展行（长按设置 / 日出日落 / 机型 / 节日…）
#import "CACSuspendBar.h"         // ★ v0.9.282：悬浮底栏（图标胶囊）+ Tab 显隐
#import "CACDialerBG.h"          // ★ v0.9.282：拨号键盘页背景（图片/视频）
#import "CACCallerName.h"        // ★ v0.9.206：来电/去电/最近通话的名字（通讯录优先）
#import "CACHandsFree.h"         // ★ v0.9.219：免提接听（锁屏滑块 / 解锁黄色键）
#import "CACWeChatRec.h"       // ★ v0.9.223：微信视频自动录音检测端
#import "CACRecentsMerge.h"   // ★ v0.9.226：最近通话同号码归纳
#import "CACVideoRing.h"
#import "CACIslandCall.h"    // ★ 0.9.369 上岛适配
// ★ v0.9.232：视频来电锁屏自绘提示
#include <sys/time.h>          // ★ v0.9.197：分段打点用 gettimeofday
#include <sys/sysctl.h>        // ★ 0.9.368：按进程名枚举 PID
#include <signal.h>
#include <unistd.h>
#include <string.h>


static NSString *const kCACPrefsNotify = @"com.dev.callassiststatusbar/prefs";
static BOOL gCACMasterLast = YES;   // ★ 0.9.367：总开关上次值，变化即 respring

/// ★ v0.9.107：设置面板点「测试振动」→ 在这里按当前偏好振一次。
/// 设置面板是独立进程，直接振没有上下文（也没权限），所以走一条 Darwin 通知。
static void CACVibTestCallback(CFNotificationCenterRef center,
                               void *observer,
                               CFStringRef name,
                               const void *object,
                               CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    if (![CACPrefs masterEnabled]) return;   // ★ 0.9.367：总开关关 = 没装，测试也不响应
    CACVibrationPlayNow();
}

/// ★ v0.9.115：设置面板点「重建联系人索引」→ 通知电话进程重新遍历通讯录。
static void CACT9ReloadCallback(CFNotificationCenterRef center,
                                void *observer,
                                CFStringRef name,
                                const void *object,
                                CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    if (![CACPrefs masterEnabled]) return;   // ★ 0.9.367：总开关关 = 没装
    CACT9ReloadIndex();
}

/// ★ 0.9.368：杀掉所有被本插件注入的进程（SpringBoard 自己除外）。
///   根因：Filter 白名单里 MobilePhone / InCallService / Preferences / MobileSMS 等
///   都是独立进程，SpringBoard 的 respring 不会重启它们 —— 它们内存里的旧 dylib
///   还挂着全部 hook，所以关掉总开关后「最近通话还是归纳成一条」。
///   只有把这些进程也杀掉，它们被系统重新拉起时 %ctor 才会按新总开关重新决策。
static void CACKillInjectedHosts(void) {
    static const char *const kHosts[] = {
        "MobilePhone", "InCallService", "Preferences", "MobileSMS",
        "MobileAddressBook", "MobileSlideshow", "BusinessChatViewService",
        "CallHistorySyncHelper", "imagent", "WeChat",
        NULL
    };
    int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
    size_t size = 0;
    if (sysctl(mib, 4, NULL, &size, NULL, 0) != 0) return;
    struct kinfo_proc *procs = (struct kinfo_proc *)malloc(size);
    if (!procs) return;
    if (sysctl(mib, 4, procs, &size, NULL, 0) != 0) { free(procs); return; }
    size_t count = size / sizeof(struct kinfo_proc);
    for (size_t i = 0; i < count; i++) {
        const char *name = procs[i].kp_proc.p_comm;
        if (!name) continue;
        for (int j = 0; kHosts[j] != NULL; j++) {
            if (strcmp(name, kHosts[j]) != 0) continue;
            pid_t pid = procs[i].kp_proc.p_pid;
            if (pid > 0 && pid != getpid()) kill(pid, SIGKILL);
            break;
        }
    }
    free(procs);
}

/// ★ v0.9.117：设置面板右上角「注销」。
///   设置进程（Preferences）没有权限动 SpringBoard，所以由注进 SpringBoard 的这里接单。
///   exit(0) 之后 launchd 会立刻把 SpringBoard 重新拉起来，效果等同 respring。
static void CACRespringCallback(CFNotificationCenterRef center,
                                void *observer,
                                CFStringRef name,
                                const void *object,
                                CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    if (!CACSharedProcessIsSpringBoard()) return;   // 别的 App 收到这条通知绝不自尽
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        exit(0);
    });
}

static void CACPrefsChangedCallback(CFNotificationCenterRef center,
                                    void *observer,
                                    CFStringRef name,
                                    const void *object,
                                    CFDictionaryRef userInfo) {
    // ★ 0.9.367：总开关是真正的总闸 —— 任何变化都用 respring 让 %ctor 重新决定装不装。
    //   关掉 → 新进程 %ctor 读到关闭 → 一个 hook 都不装（完全等同没装插件）；
    //   打开 → 新进程全装。只在 SpringBoard 做，避免多进程同时 exit。
    BOOL masterNow = [CACPrefs masterEnabled];
    if (masterNow != gCACMasterLast) {
        gCACMasterLast = masterNow;
        if (CACSharedProcessIsSpringBoard()) {
            // ★ 0.9.369：关总开关的瞬间先给录音 daemon 发 stop，别等通话自然结束。
            //   daemon 独立进程，dylib 一停就再没人发 stop，否则它会一直录下去。
            if (!masterNow) {
                @try {
                    NSDictionary *stopCmd = @{ @"action": @"stop",
                                               @"ts": @([[NSDate date] timeIntervalSince1970]) };
                    [stopCmd writeToFile:@"/var/mobile/Library/CallAssist/rec_cmd.plist" atomically:YES];
                    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                        CFSTR("com.dev.callassiststatusbar.reccmd.stop"), NULL, NULL, YES);
                } @catch (NSException *e) {}
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                // ★ 0.9.368：只 respring SpringBoard 不够 —— MobilePhone / InCallService /
                //   Preferences 等进程仍带着旧 hook 在跑（典型症状：总开关关了，
                //   最近通话还是被归纳成一条）。必须逐个杀掉让它们重启后重新决策。
                CACKillInjectedHosts();
                exit(0);
            });
        }
        return;
    }
    if (!masterNow) return;   // 总开关关着：hook 本就没装，不必再转发偏好变更
    // ★ v0.9.134：Darwin 通知的 userInfo 不跨进程（接收方拿到恒为 NULL，
    //   v0.9.131~133 靠「通知带值」的整条链路从未生效过 —— 真机实锤）。
    //   state 通道：设置面板写 → 各进程从 state 同步。
    //   ★ SpringBoard 额外担当「state 权威」：它读 CFPreferences 真值无阻，
    //     每次收到偏好变更都重写 state —— 即使 Preferences 自己写 state 失败，
    //     运行时切换也由 SB 在同一条通知里兜底覆盖。
    @try {
        if (CACSharedProcessIsSpringBoard()) CACT9SeedMasterState();
        CACT9SyncMasterFromState();
    } @catch (NSException *e) {}
    @try {
        [[CACController shared] handlePrefsChanged];
    } @catch (NSException *e) {
        // 绝不影响宿主进程
    }
    @try {
        CACT9HandlePrefsChanged();   // ★ v0.9.128：T9 总开关实时生效（关→原生 / 开→T9）
    } @catch (NSException *e) {}
    @try {
        CACCallRecordHandlePrefsChanged();   // ★ v0.9.170：录音总开关关掉→通知守护进程停录
    } @catch (NSException *e) {}
    @try {
        CACRecentsMergeHandlePrefsChanged(); // ★ v0.9.226：归纳开关关掉→立刻还原原生列表
    } @catch (NSException *e) {}
}

/// ★ 0.9.367： Darwin 通知监听集中注册 —— 必须早于总开关 gate。
///   总开关关闭时同样注册：这样用户在设置里重新打开开关，dylib 能收到通知并 respring 唤醒。
static void CACRegisterNotifications(void) {
    CFNotificationCenterRef nc = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(nc, NULL, &CACPrefsChangedCallback,
                                    (__bridge CFStringRef)kCACPrefsNotify,
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
    CFNotificationCenterAddObserver(nc, NULL, &CACRespringCallback,
                                    CFSTR("com.dev.callassiststatusbar.respring"),
                                    NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(nc, NULL, &CACT9ReloadCallback,
                                    CFSTR("com.dev.callassiststatusbar.t9reload"),
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
    CFNotificationCenterAddObserver(nc, NULL, &CACVibTestCallback,
                                    CFSTR("com.dev.callassiststatusbar.vibtest"),
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
    CFNotificationCenterAddObserver(nc, NULL, &CACPrefsChangedCallback,
                                    CFSTR("com.apple.UIKit.preferencesChanged"),
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
}

// ★ v0.9.197 诊断：%ctor 分段打点（毫秒时间戳）。
//   真机 01:05 连续三次 MobilePhone scene-create watchdog（19.88s / app CPU 仅 0.088s），
//   日志停在 CACCallRecordInstall 之后、CACT9Install 的 [diag] 之前 —— 中间有四步无法区分。
//   这里给每一步打一行，卡住时"最后一行"就是卡点。
static void CACStep(const char *tag) {
    @try {
        struct timeval tv; gettimeofday(&tv, NULL);
        NSString *pn = [[NSProcessInfo processInfo] processName] ?: @"?";
        NSString *line = [NSString stringWithFormat:@"%ld.%03d %d %@ %s\n",
                          (long)tv.tv_sec, (int)(tv.tv_usec / 1000), getpid(), pn, tag];
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
        NSArray<NSString *> *paths = @[ @"/var/mobile/Library/Preferences/cac_step.log",
                                        [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac_step.log"] ];
        for (NSString *lp in paths) {
            NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:lp];
            if (fh) { [fh seekToEndOfFile]; [fh writeData:d]; [fh closeFile]; }
            else { [d writeToFile:lp atomically:YES]; }
        }
    } @catch (NSException *e) {}
}

%ctor {
    // ★ v0.9.165 诊断：%ctor 一进来就无条件写一行到 ctor.log（不经任何门控），
    //   用来确认 tweak 到底注入了哪些进程 —— 特别是 InCallService。
    @try {
        NSString *pn = [[NSProcessInfo processInfo] processName] ?: @"?";
        NSString *bi = [[NSBundle mainBundle] bundleIdentifier] ?: @"?";
        NSString *line = [NSString stringWithFormat:@"%d %@ %@\n", getpid(), pn, bi];
        NSString *lp = @"/var/mobile/Library/Preferences/cac_ctor.log";
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:lp];
        if (fh) { [fh seekToEndOfFile]; [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [fh closeFile]; }
        else [line writeToFile:lp atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    } @catch (NSException *e) {}

    @try {
        // ★ v0.9.89：**第一件事是「这是不是该我待的进程」**。
        //
        //   真机崩溃报告（iOS 16.3.1）：
        //     进程 FinHealthXPCServices（passd 的 XPC 服务，path 是 `*.xpc`）
        //     EXC_BAD_ACCESS / objc_retain
        //     栈：cacScheduleTimer ← start ← startIfEnabled ← ___logosLocalCtor 的 dispatch_after
        //
        //   根因是本插件 Filter 里的 `Classes = ("UIApplication")`：
        //   这条是为了「任意 App 都显示插件时间」才加的，但 iOS 16 上一大批系统
        //   XPC 服务也链接 UIKit → 它们的进程里也能找到 UIApplication 类 → dylib 被注入。
        //   注进去之后 1.5 秒，`%ctor` 里那个 dispatch_after 照样跑 startIfEnabled，
        //   于是在**完全没有界面的进程里**建控制器、建 NSTimer、碰主 RunLoop —— 宿主直接崩。
        //
        //   这条判断必须排在 CACCrashInstall 之前：别给不相干的系统服务装信号处理器。
        //   判据见 CACSharedIsAppHostProcess()：只认 `*.app`（SpringBoard.app / 各 App）。
        if (!CACSharedIsAppHostProcess()) return;

        // ★ 0.9.367：通知监听先注册（早于总开关 gate，关掉时也能被「重新打开」唤醒）。
        CACRegisterNotifications();

        // ★ 0.9.367 总开关 gate —— 关掉时一个 hook / 定时器 / 悬浮窗都不装，
        //   完全等价于「这个插件根本没装」。打开时所有模块照常安装。
        gCACMasterLast = [CACPrefs masterEnabled];
        if (!gCACMasterLast) {
            CACStep("03b-master-off: nothing installed");
            return;
        }

        // ★ v0.9.225：微信进程只装「微信通话录音检测」，必须在这里就早退。
        //   v0.9.224 的早退放在 CACCrash/CACCallRecord/CACCallerName 之后，
        //   真机 cac-caller.log 实锤微信进程仍被接管 TUCall.displayName ——
        //   这会让微信自己的来电横幅 / 锁屏提示失效。所有 hook 之前先走人。
        if ([[[NSProcessInfo processInfo] processName] isEqualToString:@"WeChat"]) {
            @try { CACWeChatRecInstall(); } @catch (NSException *e) {}
            CACStep("01b-wechat-only-wxrec");
            return;
        }

        // ★ v0.9.29：**第二件事**装崩溃记录器。
        //   必须在任何别的代码之前 —— 否则早期崩溃（比如探针 dlopen 私有框架）什么都留不下来，
        //   而这一版真机出现了「点开设置直接闪退」，正是最需要现场的那类问题。
        CACStep("01-ctor-enter");
        CACCrashInstall();
        CACStep("02-crash-installed");

        // ★ v0.9.29：应急总闸（存在 disabled 文件就完全不接管，见 CACCrash.h）
        if (CACDisabledByFlag()) { CACStep("03a-disabled-flag"); return; }
        CACStep("03-flag-ok");

        // ★ v0.9.170：通话录音指令端（内部只认 SpringBoard，其它进程直接返回）。
        //   采集由 root 守护进程 CACRecDaemon 完成（ATAudioTap + AudioQueue），
        //   本进程只负责「何时开始/停止」——CXCallObserver 在桌面进程能看到全部通话。
        @try { CACCallRecordInstall(); } @catch (NSException *e) {}
        // ★ v0.9.232：视频来电锁屏自绘提示（v0.9.235 起默认关闭）。
        //   官方原版不接管视频来电界面，系统/微信自己的锁屏与解锁提示是正常的；
        //   自绘卡只在偏好显式写 videoRingUI=1 时才会安装。
        @try { CACVideoRingInstall(); } @catch (NSException *e) {}
        // ★ 0.9.369：上岛适配（islandCallUI=1 时普通来电弹灵动岛卡 + 静音/免提接听）
        @try { CACIslandCallInstall(); } @catch (NSException *e) {}
        // ★ v0.9.198：通话界面录音按钮（替换 FaceTime）—— 只在 InCallService 进程真正启动
        @try { CACRecInCallUIInstall(); } @catch (NSException *e) {}
        // ★ v0.9.219：免提接听（锁屏滑块 / 解锁黄色键）—— 只在 InCallService 进程真正启动
        @try { CACHandsFreeInstall(); } @catch (NSException *e) {}
        // ★ v0.9.206：号码 → 通讯录名字（TUCall / CHRecentCall 的名字 getter）。
        //   在 InCallService / MobilePhone / SpringBoard 都装，类不存在就静默跳过。
        @try { CACCallerNameInstall(); } @catch (NSException *e) {}
        CACStep("04-record-installed");

        // 非 GUI 进程不做事（状态栏只存在于有 UIApplication 的进程）
        if (NSClassFromString(@"UIApplication") == nil) return;
        CACStep("05-uikit-ok");

        // ★ 时间接管必须尽早装上：状态栏时间视图可能在 App 启动早期就被创建，
        //   晚一步装上就抓不到（会表现为「这个 App 里时间没替换」）。
        //   只 swizzle setText: 这一个入口，不做任何布局工作，装早了也不会崩。
        [CACTimeHook install];
        CACStep("06-timehook");

        // ★ v0.9.16：定位指示器 / 后台活动定位的 item 级钩子。
        //   必须在状态栏第一次问「这个 item 要不要显示」之前装好，
        //   所以放在 %ctor 里、而不是等 1.5 秒后的 CACController。
        //   （只钩 canEnableDisplayItem:fromData: 这一个「判断」方法，
        //     不做任何布局工作，装早了也不会崩。）
        [CACIconFilter installItemHooks];
        CACStep("07-iconfilter");

        // ★ v0.9.107：接通 / 断开振动。
        //   只在 SpringBoard 里真正启动（CXCallObserver 在桌面进程能看到全部通话），
        //   App 进程调用会立刻返回 —— 否则一通电话会被振 N 次。
        CACVibrationStart();
        CACStep("08-vibration");

        // ★ v0.9.108：T9 拨号盘现场取证（临时诊断）。
        //   只在 MobilePhone 进程生效（内部按进程名 + 类存在双重判断），对别的进程完全无副作用。
        CACT9ProbeInstall();
        CACStep("09-t9probe");

        // ★ v0.9.110：拨号盘 T9 拼音搜号（只在 MobilePhone 进程生效）。
        CACT9Install();
        CACStep("10-t9-installed");

        // ★ v0.9.174：通话记录详情页内嵌录音播放条（只在 MobilePhone 进程生效）。
        @try { CACRecPlaybackInstall(); } @catch (NSException *e) {}
        CACStep("11-recplayback");
        // ★ v0.9.226：最近通话同号码归纳（只在 MobilePhone 生效，开关关=原生）
        @try { CACRecentsMergeInstall(); } @catch (NSException *e) {}
        @try { CACRecordingsTabInstall(); } @catch (NSException *e) {}
        // ★ v0.9.282：悬浮底栏（只在 MobilePhone 生效）
        @try { CACSuspendBarInstall(); } @catch (NSException *e) {}
        @try { CACDialerBGInstall(); } @catch (NSException *e) {}
        CACStep("12-rectab-installed");


        // ★ v0.9.134：开机播种总开关 —— 只在 SpringBoard 做：
        //   它读得到 com.dev.callassiststatusbar 域真值（App 沙盒读不到），
        //   写进 notifyd state 之后所有进程（含 MobilePhone 冷启动）都能读到。
        //   绝不能让 App 进程播种（会把读不到 → 默认 YES 覆盖进 state）。
        if (CACSharedProcessIsSpringBoard()) {
            @try { CACT9SeedMasterState(); } @catch (NSException *e) {}
        }

        // ★ v0.9.322：让胶囊 CPU 行的 MHz 实时变化（只 SpringBoard 生效，内部自带进程判定）
        @try { CACCPUFreqInstallWhenReady(); } @catch (NSException *e) {}

        // ★ v0.9.324：胶囊扩展行（长按开设置 + 几何采样，只 SpringBoard 生效）
        @try { CACBubbleExtraInstallWhenReady(); } @catch (NSException *e) {}

        // ★ 0.9.362：纪念日 / 考试 到点提醒（含闹钟响铃，只 SpringBoard 生效）
        @try { CACHolidayAlarmInstall(); } @catch (NSException *e) {}

        CACStep("13-ctor-done");

        // 启动后延迟 1.5 秒再尝试：规避系统早期布局阶段
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try {
                [[CACController shared] startIfEnabled];
            } @catch (NSException *e) {}
        });
    } @catch (NSException *e) {}
}
