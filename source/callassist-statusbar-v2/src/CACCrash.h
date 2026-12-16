//
//  CACCrash.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.29：崩溃现场记录器（新增）
//
//  为什么需要它：v0.9.28 在真机上出现「点开设置（com.apple.Preferences）直接闪退」。
//  查这类问题的第一原则是**别猜**：
//    ① 面板 bundle 与上一版字符串表逐条比对完全相同 → 面板不是崩溃源；
//    ② 那么崩溃只能来自 dylib，而 dylib 里只有「本版新增的系统探针层」会在每个被注入
//       进程里无条件跑（含设置 App）；
//    ③ 但探针里调用的是私有框架，**硬崩（SIGSEGV/SIGILL/SIGTRAP）`@try` 是抓不到的**，
//       光看代码无法断定是哪一个探针 —— 必须让崩溃现场自己说话。
//
//  于是本文件做两件事：
//    A) 装「未捕获异常 + 致命信号」处理器，把异常名/原因/调用栈 或 信号号+调用栈
//       追加写到设备上可直接读取的文件：
//         /var/mobile/Library/Preferences/com.dev.callassiststatusbar.crash-<进程名>.txt
//    B) 提供 `CACCrashNote()` 给探针层留痕（每个探针「开始/完成」各写一行，**每进程只写一次**）：
//       一旦发生硬崩，文件最后一行就是最后一个「开始」而没等到「完成」的探针 —— 直接点名。
//
//  ⚠️ 信号处理器里**只能用 async-signal-safe 的调用**（open/write/close/snprintf/
//     backtrace_symbols_fd/raise），绝不能碰 Objective-C 运行时或 malloc 出来的对象。
//     所以路径预先算好存进 C 数组，写文件走裸 fd。
//

#import <Foundation/Foundation.h>
#import <signal.h>
#import <execinfo.h>
#import <unistd.h>
#import <fcntl.h>
#import <string.h>
#import <stdlib.h>
#import <stdio.h>

// 每个进程一份（静态变量在头文件里按编译单元各存一份，互不影响，指向同一个文件）
static char gCACCrashPath[512];

/// 把崩溃日志路径补好（幂等）。**故意幂等且可重入**：信号处理器里也可能调到它。
static inline void CACCrashEnsurePath(void) {
    if (gCACCrashPath[0]) return;
    const char *p = getprogname();
    snprintf(gCACCrashPath, sizeof(gCACCrashPath),
             "/var/mobile/Library/Preferences/com.dev.callassiststatusbar.crash-%s.txt",
             p ? p : "unknown");
}

/// 裸 fd 追加一行（async-signal-safe）
static inline void CACCrashWrite(const char *s) {
    if (!s) return;
    CACCrashEnsurePath();
    int fd = open(gCACCrashPath, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return;
    write(fd, s, strlen(s));
    close(fd);
}

/// 给探针层 / 关键路径留痕用的高层接口（正常上下文，可以用 NSString）
static inline void CACCrashNote(NSString *line) {
    if (!line) return;
    CACCrashEnsurePath();
    CACCrashWrite([[line stringByAppendingString:@"\n"] UTF8String]);
}

#pragma mark - 应急开关

/// ★ v0.9.29：应急总闸 —— 设备上**只要存在这个文件**，整个插件就不接管任何东西。
///   路径：`/var/mobile/Library/Preferences/com.dev.callassiststatusbar.disabled`
///   用途：某一版万一把某个宿主（比如「设置」）搞崩了，用户用文件管理器新建一个空文件
///   就能自救（respirng 后生效），不必等我发新版、也不用心疼数据。
///   这是一个插件该有的基本礼貌：**永远给用户留一条不依赖本插件的退路**。
static inline BOOL CACDisabledByFlag(void) {
    return access("/var/mobile/Library/Preferences/com.dev.callassiststatusbar.disabled", F_OK) == 0;
}

#pragma mark - 处理器

/// 致命信号：记下信号号 + 调用栈，然后把信号按默认方式重发（保留系统的崩溃日志行为）
/// ★ 必须 `static inline`：本头文件会被多个编译单元包含，只有 Tweak.x 真正用到这两个
///   处理器；写成普通 `static` 会在别的编译单元里变成「未使用的静态函数」→
///   Theos 默认 `-Werror` 下直接编译失败。
static inline void CACSignalHandler(int sig) {
    char head[96];
    // snprintf 是 async-signal-safe 的（POSIX 明列）
    snprintf(head, sizeof(head), "\n★ 致命信号 signal=%d（调用栈见下）\n", sig);
    CACCrashWrite(head);

    CACCrashEnsurePath();
    int fd = open(gCACCrashPath, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd >= 0) {
        void *bt[64];
        int n = backtrace(bt, 64);
        if (n > 0) backtrace_symbols_fd(bt, n, fd);
        close(fd);
    }
    signal(sig, SIG_DFL);
    raise(sig);
}

/// 未捕获的 NSException（这类是 `@try` 没包住的地方，属于我们的锅）
static inline void CACUncaughtHandler(NSException *e) {
    NSString *s = [NSString stringWithFormat:
        @"\n★ 未捕获异常 %@\n原因：%@\n调用栈：\n%@\n",
        e.name ?: @"(无名)", e.reason ?: @"(无原因)",
        [[e callStackSymbols] componentsJoinedByString:@"\n"]];
    CACCrashWrite([s UTF8String]);
}

/// 装处理器 + 写一行「本进程已装载」的启动标记（便于确认文件是这一版写的）
static inline void CACCrashInstall(void) {
    @try {
        CACCrashEnsurePath();

        NSSetUncaughtExceptionHandler(&CACUncaughtHandler);

        int sigs[] = { SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGTRAP, SIGFPE, SIGSYS };
        for (size_t i = 0; i < sizeof(sigs) / sizeof(sigs[0]); i++) {
            signal(sigs[i], CACSignalHandler);
        }

        // __DATE__/__TIME__ 是**本文件被编译的时刻**，足以区分是哪一版产物写下的现场
        NSString *banner = [NSString stringWithFormat:
            @"\n==== 已装载 build=%s %s 进程=%s pid=%d ====",
            __DATE__, __TIME__, getprogname() ?: "?", getpid()];
        CACCrashNote(banner);
    } @catch (NSException *e) {
        // 记录器自己出问题绝不影响宿主
    }
}
