//
//  CACShared.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.30：跨进程「谁画这条图标条」的归属约定（新增）
//
//  ── 真机根因（这一轮截图 + 像素级取证给出的结论）──
//
//  SpringBoard 和前台 App **各自都有一个状态栏**，而本插件把这两类进程都注入了。
//  App 在前台时，SpringBoard 那份状态栏窗口的层级（UIWindowLevelStatusBar）
//  **高于** App 自己的窗口 —— 所以两块状态栏同时存在、同时被我们画了一条图标条。
//
//  证据（对用户截图做的像素级取证，不是猜）：
//    · 同一行里每种图标各出现**两次**（闹钟 ×2、蓝牙 ×2、耳机 ×2）；
//    · 但「0%」这个耳机电量数值**只有一个**；
//    · 两行错开约 10pt（= 那个数值槽宽度的一半）—— 因为两行都按「居中」摆，
//      带数值的那行更宽 → 起点更靠左；
//    · 右侧信号/WiFi/电池那一簇完全重合（右对齐、宽度相同 → 看不出来）。
//  ⇒ 两行内容只差一个数值槽：**SpringBoard 那份能问蓝牙栈（有耳机电量），App 那份问不到**。
//    而且 SpringBoard 那份压在所有内容最上面 —— 正是用户说的「不要置顶层」。
//
//  ── 为什么必须靠文件通信 ──
//
//  两块状态栏在同一个屏幕上，但分属两个进程，**互相看不见对方的视图**
//  （所以「多宿主只画一个」那套进程内去重对它完全无效 —— 前几轮一直没修好就是这个原因）。
//  只能约定一个双方都能碰的文件来对齐。
//
//  ── 约定 ──
//
//    · **只有 SpringBoard 写认领**（文件里一行 Unix 秒），每个 tick 写一次。
//      写的条件：本进程确实有一块「在窗口上、且没被 hidden/alpha 抹掉」的状态栏宿主 ——
//      这种宿主必然在 UIWindowLevelStatusBar 层级，一定压在 App 窗口之上，
//      所以只要它可见，**App 让位之后用户一定还看得见我们这一行**。
//    · **App 只读**：认领新鲜（< TTL）→ 自己不画（那份是重复的、而且在更上层）；
//      认领过期 → 照常自己画（SpringBoard 没在画 / 被杀 / 关掉了插件）。
//    · 读不到、写不了、时钟异常 —— 一律按「没人认领」处理，**退回老行为**：
//      宁可重复画，也绝不让图标凭空消失。
//    · TTL 由调用方按刷新间隔算（默认 1s 一拍 → 取 2.5s 以上）。
//      所以 SpringBoard 意外退出后 2~3 秒内 App 就会自己接手，不会永久空白。
//
//  ⚠️ 本文件里全部是**只读 + 只写一个小文件**的纯 Foundation 代码：
//     不 dlopen、不碰私有类、不注册任何东西。
//     上一个版本（v0.9.28）正是因为 dlopen 私有框架把「设置」搞崩过，这条是红线。
//

#import <Foundation/Foundation.h>
#import <unistd.h>
#import <string.h>
#import <stdlib.h>
#import <time.h>

/// 认领文件（两个进程都读得到、都写得动 —— 和崩溃日志同一个目录，已证明可用）
static NSString *const kCACSharedClaimPath =
    @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.SBclaim";

/// 本进程是不是 SpringBoard。
/// 先用 getprogname()（零成本、零风险），再用两个**只在 SpringBoard 里存在**的类兜底。
static inline BOOL CACSharedProcessIsSpringBoard(void) {
    const char *p = getprogname();
    if (p && strcmp(p, "SpringBoard") == 0) return YES;
    @try {
        if (NSClassFromString(@"SBLockScreenManager") != nil) return YES;
        if (NSClassFromString(@"SpringBoard") != nil)         return YES;
    } @catch (NSException *e) {}
    return NO;
}

/// 本进程是不是「该显示状态栏的 App 进程」（SpringBoard 或 `*.app`）。
///
/// ★ v0.9.89：**必须挡在 `%ctor` 最前面**。
///
///   真机崩溃报告（iOS 16.3.1，FinHealthXPCServices，EXC_BAD_ACCESS / objc_retain，
///   栈：`cacScheduleTimer` ← `start` ← `startIfEnabled` ← logos 装配块）给出的结论：
///   本插件的 Filter 里有 `Classes = ("UIApplication")` —— 这条是为了「任意 App 都能显示」
///   而加的，但 iOS 16 上 **很多系统 XPC 服务 / 守护进程也链接了 UIKit**
///   （FinHealthXPCServices 就是 passd 的一个 XPC 服务），于是 dylib 被注进去、
///   `%ctor` 里 1.5 秒后照样 `startIfEnabled` → 在没有任何界面的进程里建
///   CACController / NSTimer / 去碰主 RunLoop，直接把宿主进程带走。
///
///   一次性根治：**只认真正有界面的宿主**。
///     · SpringBoard：`mainBundle.bundlePath` = `…/SpringBoard.app` ✓
///     · 普通 App：`…/WeChat.app` ✓
///     · XPC 服务：`…/FinHealthXPCServices.xpc` ✗
///     · 守护进程：`/usr/libexec/imagent` ✗
///   这样既保住「任意 App 都生效」，又不再污染系统 XPC 服务。
static inline BOOL CACSharedIsAppHostProcess(void) {
    @try {
        NSString *path = [NSBundle mainBundle].bundlePath;
        if (path.length > 0 && [path.pathExtension isEqualToString:@"app"]) return YES;
    } @catch (NSException *e) {}
    // 兜底：某些环境 mainBundle 解析不到（.app 被裁过 / 走 dyld 直接起），仍认 SpringBoard
    return CACSharedProcessIsSpringBoard();
}

/// SpringBoard 每个 tick 调一次：宣告「这条图标条由我画」。
/// 失败无所谓（下一个 tick 会再写）；过期判断会自然退回老行为。
static inline void CACSharedPostClaim(void) {
    @try {
        NSString *s = [NSString stringWithFormat:@"%.0f\n", (double)time(NULL)];
        [s writeToFile:kCACSharedClaimPath atomically:YES
              encoding:NSUTF8StringEncoding error:NULL];
    } @catch (NSException *e) {}
}

/// 认领是否还新鲜（ttl 秒内）。任何异常 / 读不到都返回 NO（= 没人认领）。
static inline BOOL CACSharedClaimFresh(double ttl) {
    @try {
        if (!(ttl > 0.5)) ttl = 2.5;
        NSString *s = [NSString stringWithContentsOfFile:kCACSharedClaimPath
                                                encoding:NSUTF8StringEncoding error:NULL];
        if (s.length == 0) return NO;
        double t = strtod(s.UTF8String, NULL);
        if (!(t > 0)) return NO;
        double age = (double)time(NULL) - t;
        // age < 0 = 时钟被回拨过（或跨了时区/夏令时）→ 按「有效但刚刚写的」宽容处理，
        // 但不能无限宽容，否则一次回拨能让 App 永久不画。
        if (age < 0) return (age > -60.0);
        return (age <= ttl);
    } @catch (NSException *e) {}
    return NO;
}

/// 给诊断用：认领文件的年龄（秒）。-1 = 没有 / 读不到。
static inline double CACSharedClaimAge(void) {
    @try {
        NSString *s = [NSString stringWithContentsOfFile:kCACSharedClaimPath
                                                encoding:NSUTF8StringEncoding error:NULL];
        if (s.length == 0) return -1.0;
        double t = strtod(s.UTF8String, NULL);
        if (!(t > 0)) return -1.0;
        return (double)time(NULL) - t;
    } @catch (NSException *e) {}
    return -1.0;
}
