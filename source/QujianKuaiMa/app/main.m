//
//  main.m — 取件快码 Assit / Author: AssitDev
//  3.5.6：查件 / 取件 / 在途 / 设置 / 自检 五个 Tab，支持 qujiankuaima:// 深链跳转。
//  设置从查件首页的按钮升级为独立 Tab（排在「在途」旁边），深链 settings 直达该 Tab。
//
//  3.1.4 修复桌面 App 秒退：
//   ① 二进制改成 arm64 + arm64e 双切片（platform-application 在 arm64e 设备上
//      必须提供 arm64e 切片，否则 AMFI 拒绝加载）——由 build_app.sh 完成。
//   ② 增加启动分阶段日志与崩溃捕获，全部写到 USB 可读的 Downloads/QujianKuaiMa，
//      以后任何闪退都能直接读到原因，不需要 SSH、不需要用户在手机上敲命令。
//   ③ 本 App 位于 /var/jb/Applications 以 root 运行，负责执行 SpringBoard 转交的
//      USB 自安装指令（install.cmd → dpkg -i → install.txt），实现「下次直接装好」。
//

#import <UIKit/UIKit.h>
#import <mach-o/loader.h>
#import <execinfo.h>
#import <signal.h>
#import <unistd.h>
#import <spawn.h>
#import "QKMRootViewController.h"

extern char **environ;
#import "QKMCodesViewController.h"
#import "QKMDiagnosticsViewController.h"
#import "QKMTransitViewController.h"
#import "QKMSettingsViewController.h"
#import "QKMTransit.h"
#import "QKMConfig.h"

extern const struct mach_header_64 _mh_execute_header;

static NSString *QKMAppLogDir(void) {
    return @"/var/mobile/Media/Downloads/QujianKuaiMa";
}
static void QKMAppLog(NSString *line) {
    @try {
        NSString *dir = QKMAppLogDir();
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                               withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *p = [dir stringByAppendingPathComponent:@"app_launch.log"];
        NSFileManager *fm = [NSFileManager defaultManager];
        if (![fm fileExistsAtPath:p]) [fm createFileAtPath:p contents:nil attributes:nil];
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"MM-dd HH:mm:ss";
        NSString *entry = [NSString stringWithFormat:@"[%@] %@\n",
                           [f stringFromDate:[NSDate date]], line ?: @""];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
        if (fh) {
            [fh seekToEndOfFile];
            [fh writeData:[entry dataUsingEncoding:NSUTF8StringEncoding]];
            [fh closeFile];
        }
    } @catch (__unused NSException *e) {}
}

static void QKMCrashLog(NSString *title, NSArray<NSString *> *extra) {
    @try {
        NSString *dir = QKMAppLogDir();
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                               withIntermediateDirectories:YES attributes:nil error:nil];
        NSMutableString *s = [NSMutableString string];
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        [s appendFormat:@"=== %@ · %@ ===\n", [f stringFromDate:[NSDate date]], title];
        const struct mach_header *mh = (const struct mach_header *)&_mh_execute_header;
        [s appendFormat:@"进程架构: cputype=%d cpusubtype=0x%x\n",
            mh->cputype, (unsigned)mh->cpusubtype];
        [s appendFormat:@"Bundle: %@\n", [[NSBundle mainBundle] bundleIdentifier] ?: @"?"];
        [s appendFormat:@"路径: %@\n", [[NSBundle mainBundle] bundlePath] ?: @"?"];
        for (NSString *l in extra) [s appendFormat:@"%@\n", l];
        void *frames[64];
        int n = backtrace(frames, 64);
        char **syms = backtrace_symbols(frames, n);
        if (syms) {
            [s appendString:@"--- 调用栈 ---\n"];
            for (int i = 0; i < n; i++) [s appendFormat:@"%s\n", syms[i]];
            free(syms);
        }
        NSString *p = [dir stringByAppendingPathComponent:@"app_crash.log"];
        [s writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
    } @catch (__unused NSException *e) {}
}

/// iOS SDK 把 system() 标成 unavailable，用 posix_spawn 起 /bin/sh。
/// 不等子进程：postinst 会 killall SpringBoard，dpkg 作为孤儿进程继续装完。
static void QKMSpawnShell(NSString *sh) {
    const char *cmd = [sh UTF8String];
    char *const argv[] = {"sh", "-c", (char *)cmd, NULL};
    pid_t pid = 0;
    int rc = posix_spawn(&pid, "/bin/sh", NULL, NULL, argv, environ);
    if (rc != 0) {
        QKMAppLog([NSString stringWithFormat:@"⓪ posix_spawn 失败 rc=%d", rc]);
    }
}

static void QKMSignalHandler(int sig) {
    QKMCrashLog([NSString stringWithFormat:@"信号崩溃 signal=%d", sig], @[]);
    signal(sig, SIG_DFL);
    raise(sig);
}

static void QKMExceptionHandler(NSException *e) {
    QKMCrashLog(@"未捕获异常", @[
        [NSString stringWithFormat:@"name=%@", e.name ?: @"?"],
        [NSString stringWithFormat:@"reason=%@", e.reason ?: @"?"],
        [[e callStackSymbols] componentsJoinedByString:@"\n"]
    ]);
}

/// 3.5.6：跨进程偏好变更桥。悬浮窗面板 / iOS 设置后台改开关（液态、透明度、
/// 竖条、菜单显示…）走的是 Darwin 通知，App 原来只有进程内的观察者，
/// 用户得退出 App 重进才能看到新状态。这里把 Darwin 通知桥接成进程内通知，
/// 让首页 / 取件码 / 在途 / 设置 / 自检所有页面当场刷新。
static void QKMAppPrefsDarwinCB(CFNotificationCenterRef center, void *observer,
                                CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [QKMConfig reloadFromDisk];
        [[NSNotificationCenter defaultCenter] postNotificationName:QKMPrefsLocalNotification
                                                            object:nil];
    });
}

@interface QKMAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UITabBarController *tabs;
@property (nonatomic, strong) UINavigationController *navHome;
@property (nonatomic, strong) UINavigationController *navCodes;
@property (nonatomic, strong) UINavigationController *navTransit;
@property (nonatomic, strong) UINavigationController *navSettings;
@property (nonatomic, strong) UINavigationController *navDiag;
- (void)runPendingInstall;
- (void)applyTransitVisibility;
@end

@implementation QKMAppDelegate

/// 3.1.4 USB 自安装：桌面 App 位于 /var/jb/Applications，以 root 运行。
/// SpringBoard(mobile) 收到 __INSTALL__ 后把 deb 路径写进 install.cmd 并拉起本 App，
/// 由本 App 执行 dpkg -i。日志全部由 shell 自己写，postinst 杀 SpringBoard 也不会丢。
- (void)runPendingInstall {
    NSString *dir = QKMAppLogDir();
    NSString *cmd = [dir stringByAppendingPathComponent:@"install.cmd"];
    NSString *log = [dir stringByAppendingPathComponent:@"install.txt"];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *deb = [[NSString stringWithContentsOfFile:cmd encoding:NSUTF8StringEncoding error:nil]
                     stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!deb.length) return;
    [fm removeItemAtPath:cmd error:nil];
    QKMAppLog([NSString stringWithFormat:@"⓪ 收到 USB 自安装指令 · uid=%d · deb=%@",
               (int)getuid(), deb]);

    if (getuid() != 0) {
        NSString *msg = [NSString stringWithFormat:
            @"=== USB 自安装中止 ===\n桌面 App uid=%d 非 root，无法写 /var/jb。\n"
            @"请在 Sileo 安装 OpenSSH 后由 Mac 直接 dpkg -i。\n", (int)getuid()];
        [msg writeToFile:log atomically:YES encoding:NSUTF8StringEncoding error:nil];
        QKMAppLog(@"⓪ 非 root，自安装中止（详见 install.txt）");
        return;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        @autoreleasepool {
            NSString *sh = [NSString stringWithFormat:
                @"{ echo '=== USB 自安装 (桌面 App uid=0) ==='; date; "
                @"for d in /var/jb/usr/bin/dpkg /usr/bin/dpkg /var/jb/bin/dpkg /usr/local/bin/dpkg; do "
                @"if [ -x \"$d\" ]; then echo \"DPKG=$d\"; \"$d\" -i '%@' 2>&1; "
                @"echo \"DPKG_EXIT=$?\"; break; fi; done; echo '=== done ==='; } > '%@' 2>&1",
                deb, log];
            QKMSpawnShell(sh);
        }
    });
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    QKMAppLog([NSString stringWithFormat:@"① didFinishLaunching 进入 · uid=%d euid=%d",
               (int)getuid(), (int)geteuid()]);
    [self runPendingInstall];
    signal(SIGABRT, QKMSignalHandler);
    signal(SIGBUS,  QKMSignalHandler);
    signal(SIGSEGV, QKMSignalHandler);
    signal(SIGILL,  QKMSignalHandler);
    NSSetUncaughtExceptionHandler(&QKMExceptionHandler);

    @try {
        const struct mach_header *mh = (const struct mach_header *)&_mh_execute_header;
        QKMAppLog([NSString stringWithFormat:@"② 已加载切片 cputype=%d subtype=0x%x",
                   mh->cputype, (unsigned)mh->cpusubtype]);

        self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        self.window.backgroundColor = [UIColor colorWithRed:0.965 green:0.976 blue:0.973 alpha:1.0];
        QKMAppLog(@"③ UIWindow 创建完成");

        QKMRootViewController *tab1 = [[QKMRootViewController alloc] init];
        tab1.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemSearch tag:0];
        tab1.tabBarItem.title = @"查件";
        UINavigationController *nav1 = [[UINavigationController alloc] initWithRootViewController:tab1];
        QKMAppLog(@"④ Tab1 查件 完成");

        QKMCodesViewController *tab2 = [[QKMCodesViewController alloc] init];
        // 3.5.4：底部 Tab 文案从「书签」改成「取件」——用户找的是取件码，不是书签
        UIImage *bookImage = nil;
        @try { bookImage = [UIImage systemImageNamed:@"bookmark.fill"]; }
        @catch (__unused NSException *e) {}
        if (bookImage) tab2.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"取件" image:bookImage tag:1];
        else tab2.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemBookmarks tag:1];
        tab2.tabBarItem.title = @"取件";
        UINavigationController *nav2 = [[UINavigationController alloc] initWithRootViewController:tab2];
        QKMAppLog(@"⑤ Tab2 取件 完成");

        // 3.4.5：书签（取件码）旁边加一个「在途」Tab
        QKMTransitViewController *tabT = [[QKMTransitViewController alloc] init];
        UIImage *truck = nil;
        @try { truck = [UIImage systemImageNamed:@"shippingbox.fill"]; } @catch (__unused NSException *e) {}
        if (truck) tabT.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"在途" image:truck tag:2];
        else tabT.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemRecents tag:2];
        tabT.tabBarItem.title = @"在途";
        UINavigationController *navT = [[UINavigationController alloc] initWithRootViewController:tabT];
        QKMAppLog(@"⑥ Tab3 在途 完成");

        // 3.5.6：设置升级为独立 Tab，就排在「在途」旁边（原来藏在查件首页底部按钮里）
        QKMSettingsViewController *tabS = [[QKMSettingsViewController alloc] init];
        UIImage *gear = nil;
        @try { gear = [UIImage systemImageNamed:@"gearshape.fill"]; } @catch (__unused NSException *e) {}
        if (gear) tabS.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"设置" image:gear tag:4];
        else tabS.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemFeatured tag:4];
        tabS.tabBarItem.title = @"设置";
        UINavigationController *navS = [[UINavigationController alloc] initWithRootViewController:tabS];
        self.navSettings = navS;
        QKMAppLog(@"⑥½ Tab4 设置 完成");

        QKMDiagnosticsViewController *tab3 = [[QKMDiagnosticsViewController alloc] init];
        tab3.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemMore tag:3];
        tab3.tabBarItem.title = @"自检";
        UINavigationController *nav3 = [[UINavigationController alloc] initWithRootViewController:tab3];
        QKMAppLog(@"⑦ Tab5 自检 完成");

        UITabBarController *tabs = [[UITabBarController alloc] init];
        tabs.viewControllers = @[nav1, nav2, navT, navS, nav3];
        self.tabs = tabs;
        self.navHome = nav1;
        self.navCodes = nav2;
        self.navTransit = navT;
        self.navDiag = nav3;
        self.window.rootViewController = tabs;
        [self.window makeKeyAndVisible];
        QKMAppLog(@"⑧ makeKeyAndVisible 完成 · 启动成功");

        // 3.5.0：在途核心功能关着时不放这个 Tab；开关一变当场增删
        [self applyTransitVisibility];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(prefsDidChange)
                                                     name:QKMPrefsLocalNotification object:nil];
        // 3.5.6：监听跨进程的偏好变更（悬浮窗面板 / iOS 设置后台），桥接成本地通知
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
            QKMAppPrefsDarwinCB, (__bridge CFStringRef)QKMPrefsDarwinNotification,
            NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

        [QKMConfig writeStatus:[NSString stringWithFormat:@"桌面 App 启动成功 · 数据目录=%@", [QKMConfig sharedDir]]];
    } @catch (NSException *e) {
        QKMCrashLog(@"启动阶段异常（已拦下，不会秒退）", @[
            [NSString stringWithFormat:@"name=%@", e.name ?: @"?"],
            [NSString stringWithFormat:@"reason=%@", e.reason ?: @"?"],
            [[e callStackSymbols] componentsJoinedByString:@"\n"]
        ]);
        @try {
            if (!self.window) self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
            UIViewController *fallback = [[UIViewController alloc] init];
            fallback.view.backgroundColor = [UIColor whiteColor];
            UITextView *tv = [[UITextView alloc] initWithFrame:CGRectMake(20, 100,
                CGRectGetWidth(self.window.bounds) - 40, 300)];
            tv.editable = NO;
            tv.font = [UIFont systemFontOfSize:12];
            tv.text = [NSString stringWithFormat:@"启动遇到问题：%@\n\n已写入 app_crash.log，可在「文件」App 的下载目录查看。",
                       e.reason ?: @"未知"];
            [fallback.view addSubview:tv];
            self.window.rootViewController = fallback;
            [self.window makeKeyAndVisible];
        } @catch (__unused NSException *e2) {}
    }
    return YES;
}

- (void)prefsDidChange {
    [QKMConfig reloadFromDisk];
    [self applyTransitVisibility];
}

/// 3.5.0：在途快递总开关 → App 的「在途」Tab 同步出现 / 消失。
/// 关掉时如果正停在在途页，退回查件页，避免停在一个已经不存在的 Tab 上。
/// 3.5.6：无论在途开不开，「设置」都固定跟在它后面的位置上。
- (void)applyTransitVisibility {
    if (!self.tabs) return;
    BOOL on = [QKMTransit enabled];
    BOOL showing = [self.tabs.viewControllers containsObject:self.navTransit];
    if (on == showing) return;          // 状态没变，不动 TabBar（避免闪一下）

    NSMutableArray *vcs = [NSMutableArray arrayWithObjects:self.navHome, self.navCodes, nil];
    if (on) [vcs addObject:self.navTransit];
    [vcs addObject:self.navSettings];
    [vcs addObject:self.navDiag];
    self.tabs.viewControllers = vcs;

    if (!on && self.tabs.selectedViewController == self.navTransit) self.tabs.selectedIndex = 0;
}

- (NSUInteger)indexOfNav:(UINavigationController *)nav {
    NSUInteger i = [self.tabs.viewControllers indexOfObject:nav];
    return (i == NSNotFound) ? 0 : i;
}

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url
            options:(NSDictionary<UIApplicationOpenURLOptionsKey, id> *)options {
    NSString *host = url.host ?: @"";
    if ([host isEqualToString:@"install"]) {
        [self runPendingInstall];
    } else if ([host isEqualToString:@"codes"] || [host isEqualToString:@"list"]) {
        self.tabs.selectedIndex = [self indexOfNav:self.navCodes];
    } else if ([host isEqualToString:@"transit"]) {
        // 在途被关掉时深链不生效，落回查件页
        if ([QKMTransit enabled]) self.tabs.selectedIndex = [self indexOfNav:self.navTransit];
        else self.tabs.selectedIndex = [self indexOfNav:self.navHome];
    } else if ([host isEqualToString:@"diagnostics"]) {
        self.tabs.selectedIndex = [self indexOfNav:self.navDiag];
    } else if ([host isEqualToString:@"scan"]) {
        // 悬浮窗点「本机扫码」→ qujiankuaima://scan → 这里拉起相机
        self.tabs.selectedIndex = 0;
        UINavigationController *nav = self.tabs.viewControllers[0];
        QKMRootViewController *root = (QKMRootViewController *)nav.viewControllers.firstObject;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{ [root presentScanner]; });
    } else if ([host isEqualToString:@"settings"]) {
        // 3.5.6：设置已是独立 Tab，深链直接切过去（不再从查件页弹模态）
        self.tabs.selectedIndex = [self indexOfNav:self.navSettings];
    }
    return YES;
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([QKMAppDelegate class]));
    }
}
