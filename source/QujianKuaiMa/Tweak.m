//
//  Tweak.m — 取件快码 Assit / Author: AssitDev
//
//  SpringBoard 注入端 3.1.5（默认深链配置 + 底部胶囊筛选条）
//   · runtime swizzle 读通知文本 → 本机正则抓码 → 落盘 plist → App 实时同步
//   · 独立置顶窗口挂悬浮球（待取角标 / 透明度），点开是内置清单面板
//   · 写 USB 可读的状态日志，便于实时调试
//
//  3.1.5：
//   · 默认配置直填淘宝 / 拼多多的「身份码」「待取」深链（不再只打开 App 首页），
//     并补齐京东、抖音、快手、得物、美团、饿了么入口。
//   · 悬浮窗的「全部 / 待取 / 已取」从顶部挪到窗口最底部的白色胶囊条（图标 + 文字，
//     选中染色、待取带条数角标），单手更好按。
//
//  3.1.4 修复（用户真机：悬浮窗里复制短信粘贴后整机卡住，SpringBoard 被看门狗杀掉）：
//   ① 面板内不再有任何可编辑输入框 —— UITextField / UITextView 在 SpringBoard 进程里
//      会拉起系统键盘，而 com.apple.TextInput 的宿主就是 SpringBoard，等于自己等自己。
//      现在筛选用分段控件、添加用「从剪贴板读取」、保留天数用步进器、关键词用 chip。
//   ② 剪贴板读取全部挪到后台串行队列，优先直读系统 pboard 文件（零 IPC），
//      不再在 SpringBoard 主线程同步等 pasteboardd。
//   ③ 解析放后台、写盘留主线程并加防重入锁，一次粘贴不再放大成几十次全量解析。
//   ④ QKMHandleNewCodes 一律异步到主线程，避免在 QKMStore.save 的调用栈里被
//      Darwin 通知回环重入；同时本进程内的变更不再重复弹横幅。
//
//  3.1.2 抓码修复（关键）：
//   ① 3.1.1 只硬编码 hook 了 publishBulletin:destinations: 与
//      publishBulletin:destinations:alwaysOn:，真机日志显示 (3=0 2=1)，
//      即 3 参版本根本不存在 —— iOS 16.3.1 的短信/推送很可能走别的签名，
//      所以真实通知一条都没抓到。现在改为运行时枚举 BBServer 全部
//      publish* 方法，按参数个数 4/5/6 自动适配并校验返回类型与参数类型。
//   ② 每条到达的通知都写诊断日志（sectionID / 正文预览 / 抓到几条），限流防刷屏。
//   ③ USB 调试通道新增 __STATUS__ / __BBDUMP__ / __NOTIFY__ 指令，
//      可在真机端到端验证「通知 → 钩子 → 解析 → plist → App」整条链路。
//
//  3.1.1 启动稳定性修复（保留）：
//   ① 移除 UIWindowDidBecomeVisibleNotification → mount 的同步无限递归。
//   ② constructor 只注册 Darwin 通知，所有 UIKit / plist / 偏好读写延迟到 bootstrap。
//   ③ 系统通知永远先调用原实现，解析放后台、入库回主线程。
//   ④ safe.txt 紧急降级 + 反复崩溃看门狗，桌面一定优先于插件。
//
//  刻意不使用 Logos / MSHookMessageEx：dylib 不链接 CydiaSubstrate。
//

#import "QKMConfig.h"
#import "QKMBubble.h"
#import "QKMPanel.h"
#import "QKMOverlay.h"
#import "QKMParser.h"
#import "QKMStore.h"
#import "QKMTransit.h"
#import <objc/runtime.h>
#import <unistd.h>
#import <sys/types.h>
#import <signal.h>
#import <dlfcn.h>
#import <spawn.h>
#import <mach-o/dyld.h>
#import <sys/sysctl.h>

extern char **environ;

typedef void (*QKMPub4)(id, SEL, id, uintptr_t);
typedef void (*QKMPub5)(id, SEL, id, uintptr_t, uintptr_t);
typedef void (*QKMPub6)(id, SEL, id, uintptr_t, uintptr_t, uintptr_t);

#define QKM_MAX_HOOKS 12
static SEL   _qkmCmd[QKM_MAX_HOOKS];
static void *_qkmOrig[QKM_MAX_HOOKS];
static int   _qkmArgc[QKM_MAX_HOOKS];
static int   _qkmCount = 0;
static BOOL  _booted = NO;
static BOOL  _bail = NO;
static NSUInteger _lastPending = 0;
static NSUInteger _seenBulletins = 0;
static dispatch_source_t _timer = NULL;
static NSTimeInterval _lastPullTick = 0;   // 3.4.4：后台自动拉取节拍

#pragma mark - 通知抓码

static NSString *QKMBulletinString(id b, NSString *key) {
    @try {
        id v = [b valueForKey:key];
        return [v isKindOfClass:[NSString class]] ? v : nil;
    } @catch (__unused NSException *e) {
        return nil;
    }
}

static void QKMHandleNewCodes(BOOL allowBanner) {
    // 3.1.4：一律异步到主线程再做 store/UI 操作。
    // 原因是 QKMStore.save 会发 Darwin 通知，同一进程内会立刻回环到 QKMCodesDidChange，
    // 若同步执行就会插进 save 的调用栈里再 reload 一遍，既重入又拖慢写盘。
    dispatch_async(dispatch_get_main_queue(), ^{
        if (_bail) return;
        [[QKMStore shared] reload];
        NSUInteger n = [[QKMStore shared] pendingCount];
        [[QKMBubble shared] refresh];
        [[QKMPanel shared] refresh];
        if (allowBanner && n > _lastPending) {
            for (NSDictionary *r in [[QKMStore shared] records]) {
                if ([r[QKMKeyDone] boolValue]) continue;
                if ([QKMStore isReminder:r]) continue;   // 3.5.1：无码提醒不弹「码」横幅
                [[QKMPanel shared] showBannerForCode:r[QKMKeyCode] ?: @""
                                              station:r[QKMKeyStation] ?: @"本机"];
                break;
            }
        }
        _lastPending = n;
    });
}

/// 只做本机 plist 入库，始终在主线程执行，避免 QKMStore 跨线程竞态。
/// withDiagnostics=YES 时额外把「通知到达」写进 status.txt，便于真机验证。
static void QKMHiveHarvest(void);   // 3.5.2：进丰巢取订单详情（定义在下面）

static void QKMProcessText(NSString *text, NSString *title, NSString *section, BOOL withDiagnostics) {
    if (_bail || !_booted) return;
    if (![QKMConfig masterEnabled] || ![QKMConfig autoCapture]) return;
    @try {
        if (text.length > 2000) text = [text substringToIndex:2000];
        NSInteger added = [[QKMStore shared] ingestText:text section:section ?: @""];
        // 3.5.1：正文里没有码，但确实是「有快递待取」的提醒（菜鸟 / 丰巢 / 支付宝的推送
        // 大多只有一句「您有1个快递到丰巢柜啦！」）。以前这类通知会被整条丢掉，
        // 用户看到 5 条提示、插件里却一条都没有。现在落一张「待取件」卡片，
        // 点一下直接跳去对应 App 看码；同一波推送 30 分钟内只留一张。
        BOOL reminder = NO;
        if (added == 0) {
            reminder = [[QKMStore shared] ingestReminderText:text title:title ?: @"" section:section ?: @""];
        }
        // 3.4.6：短信 / 通知里带运单号时立刻收进在途，不用等手动点「立即刷新轨迹」。
        // waybillsInText 是纯本地正则，绝大多数通知会在这里直接返回，不产生额外开销。
        if ([QKMTransit waybillsInText:text].count) [QKMTransit scanRecords];
        if (added > 0) QKMHandleNewCodes(YES);   // 真实通知：要弹横幅
        if (reminder) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [[QKMBubble shared] refresh];
                [[QKMPanel shared] refresh];
            });
            // 3.5.2：待取提醒正文里没有码 → 自动进丰巢把订单详情里的取件码取回来。
            // 5 分钟内只跑一趟，避免连续几条推送把 App 反复拉起来。
            if ([QKMConfig hiveAuto]) {
                BOOL bare = NO;
                for (NSDictionary *r in [[QKMStore shared] records]) {
                    if (![QKMStore isReminder:r] || [r[QKMKeyDone] boolValue]) continue;
                    NSDate *dt = r[QKMKeyDate];
                    if ([dt isKindOfClass:[NSDate class]] &&
                        -[dt timeIntervalSinceNow] < 15 * 60) { bare = YES; break; }
                }
                static NSTimeInterval lastHive = 0;
                NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
                if (bare && now - lastHive > 300) {
                    lastHive = now;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{ QKMHiveHarvest(); });
                }
            }
        }
        if (withDiagnostics) {
            _seenBulletins++;
            // 有码必记；无码每 10 条记一次，避免微信等高频通知刷屏
            if (added > 0 || _seenBulletins % 10 == 1) {
                NSString *preview = text.length > 36 ? [text substringToIndex:36] : text;
                preview = [preview stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
                [QKMConfig writeStatus:[NSString stringWithFormat:
                    @"通知到达 #%lu · section=%@ · 长度=%lu · 抓到=%ld · 预览=%@",
                    (unsigned long)_seenBulletins, section.length ? section : @"?",
                    (unsigned long)text.length, (long)added, preview]];
            }
        }
    } @catch (NSException *e) {
        [QKMConfig writeStatus:[NSString stringWithFormat:@"★ 通知解析异常: %@", e.reason]];
    }
}

/// 在后台只取纯字符串，不持有 bulletin 跨线程、不碰 UI / plist。
static void QKMExtractAndParse(id obj, BOOL withDiagnostics) {
    @try {
        NSMutableArray *parts = [NSMutableArray array];
        for (NSString *k in @[@"title", @"subtitle", @"message"]) {
            NSString *s = QKMBulletinString(obj, k);
            if (s.length) [parts addObject:s];
        }
        if (!parts.count) return;
        NSString *text = [parts componentsJoinedByString:@"\n"];
        NSString *title = QKMBulletinString(obj, @"title") ?: @"";
        NSString *section = QKMBulletinString(obj, @"sectionID") ?: @"";
        dispatch_async(dispatch_get_main_queue(), ^{
            @autoreleasepool { QKMProcessText(text, title, section, withDiagnostics); }
        });
    } @catch (__unused NSException *e) {
    }
}

static void *QKMOrigForCmd(SEL cmd) {
    for (int i = 0; i < _qkmCount; i++) {
        if (sel_isEqual(_qkmCmd[i], cmd)) return _qkmOrig[i];
    }
    return NULL;
}

/// 系统通知永远先正常投递；插件解析只是旁路，绝不能改变系统行为。
static void QKMAfterBulletin(id bulletin) {
    if (_bail || !_booted || !bulletin) return;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        @autoreleasepool { QKMExtractAndParse(bulletin, YES); }
    });
}

static void QKMRep4(id self, SEL _cmd, id bulletin, uintptr_t d1) {
    QKMPub4 o = (QKMPub4)QKMOrigForCmd(_cmd);
    if (o) o(self, _cmd, bulletin, d1);
    QKMAfterBulletin(bulletin);
}
static void QKMRep5(id self, SEL _cmd, id bulletin, uintptr_t d1, uintptr_t d2) {
    QKMPub5 o = (QKMPub5)QKMOrigForCmd(_cmd);
    if (o) o(self, _cmd, bulletin, d1, d2);
    QKMAfterBulletin(bulletin);
}
static void QKMRep6(id self, SEL _cmd, id bulletin, uintptr_t d1, uintptr_t d2, uintptr_t d3) {
    QKMPub6 o = (QKMPub6)QKMOrigForCmd(_cmd);
    if (o) o(self, _cmd, bulletin, d1, d2, d3);
    QKMAfterBulletin(bulletin);
}

/// 枚举 BBServer（含父类）所有 publish* 方法，按参数个数自动 hook。
/// 通过 _cmd 查原 IMP，多个方法可共用同一个替换函数。
static NSString *QKMSwizzleBBServer(void) {
    if (_bail) return @"安全模式，未安装钩子";
    @try {
        Class cls = objc_getClass("BBServer");
        if (!cls) return @"BBServer 类尚未加载，下次自检再试";
        if (_qkmCount > 0) return [NSString stringWithFormat:@"已安装 %d 个钩子", _qkmCount];

        NSMutableString *dump = [NSMutableString stringWithString:@"BBServer publish* 方法清单:\n"];
        Class c = cls;
        for (int depth = 0; c && depth < 3; c = class_getSuperclass(c), depth++) {
            unsigned int n = 0;
            Method *list = class_copyMethodList(c, &n);
            for (unsigned int i = 0; i < n; i++) {
                Method m = list[i];
                const char *name = sel_getName(method_getName(m));
                if (!name || (strstr(name, "ublish") == NULL)) continue;
                int argc = method_getNumberOfArguments(m);
                char ret[64] = {0}, arg2[64] = {0};
                method_getReturnType(m, ret, sizeof(ret));
                if (argc >= 3) method_getArgumentType(m, 2, arg2, sizeof(arg2));
                [dump appendFormat:@"  [%s] %s argc=%d ret=%s arg2=%s enc=%s\n",
                    class_getName(c), name, argc, ret, arg2,
                    method_getTypeEncoding(m) ?: "?"];

                if (_qkmCount >= QKM_MAX_HOOKS) continue;
                if (ret[0] != 'v' && ret[0] != 'V') continue;   // 只 hook void 返回
                if (arg2[0] != '@') continue;                    // 第 3 参必须是对象（bulletin）
                if (argc < 4 || argc > 6) continue;
                if (strncmp(name, "publish", 7) != 0 && strncmp(name, "_publish", 8) != 0) continue;
                BOOL dup = NO;
                for (int k = 0; k < _qkmCount; k++) {
                    if (sel_isEqual(_qkmCmd[k], method_getName(m))) { dup = YES; break; }
                }
                if (dup) continue;

                IMP rep = argc == 4 ? (IMP)QKMRep4 : argc == 5 ? (IMP)QKMRep5 : (IMP)QKMRep6;
                IMP old = method_setImplementation(m, rep);
                if (!old) continue;
                _qkmCmd[_qkmCount]  = method_getName(m);
                _qkmOrig[_qkmCount] = (void *)old;
                _qkmArgc[_qkmCount] = argc;
                _qkmCount++;
            }
            if (list) free(list);
        }
        [dump appendFormat:@"  → 成功安装 %d 个抓码钩子\n", _qkmCount];
        for (int k = 0; k < _qkmCount; k++) {
            [dump appendFormat:@"     hooked %s (%d 参数)\n",
                sel_getName(_qkmCmd[k]), _qkmArgc[k]];
        }
        [QKMConfig writeStatus:dump];
        return dump;
    } @catch (NSException *e) {
        NSString *s = [NSString stringWithFormat:@"★ hook 失败（已跳过）: %@", e.reason];
        [QKMConfig writeStatus:s];
        return s;
    }
}

#pragma mark - USB 调试指令通道（纯本机文件，不联网）
//
// Mac 侧通过 AFC 写 /var/mobile/Media/Downloads/QujianKuaiMa/cmd.txt，
// SpringBoard 每 8 秒读取一次，执行后把结果写回 result.txt 并删除指令。
// 真机验证完全不需要 SSH、不需要在手机上敲任何命令。

static NSString *QKMCmdPath(void) {
    return [[QKMConfig statusDir] stringByAppendingPathComponent:@"cmd.txt"];
}
static NSString *QKMResultPath(void) {
    return [[QKMConfig statusDir] stringByAppendingPathComponent:@"result.txt"];
}
static void QKMWriteResult(NSString *s) {
    [s writeToFile:QKMResultPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

#pragma mark - USB 自安装通道（3.1.2）
//
// 设备没有 sshd 时，用 AFC 可见目录 + SpringBoard/桌面 App 完成「下次直接装好」：
//   Mac 把 deb 推到 /var/mobile/Media/Downloads/qujiankuaima_update.deb，
//   再往 cmd.txt 写 __INSTALL__。SpringBoard 收到后：
//     · uid==0 → 直接后台 dpkg -i，输出写 install.txt
//     · uid!=0 → 把 deb 路径写进 install.cmd，并拉起以 root 运行的桌面 App，
//                由 App 在启动时执行 dpkg -i（App 在 /var/jb/Applications）。
//   两种路径都不需要 SSH、不需要用户在手机上敲终端命令。
//   postinst 会 killall SpringBoard，因此日志一律由 shell 自己写，避免进程被杀丢失。

static NSString *QKMDefaultDebPath(void) {
    return @"/var/mobile/Media/Downloads/qujiankuaima_update.deb";
}

/// iOS SDK 把 system() 标成 unavailable，用 posix_spawn 起 /bin/sh。
/// 不等子进程：postinst 会 killall SpringBoard，dpkg 作为孤儿进程继续装完。
static void QKMSpawnShell(NSString *sh) {
    const char *cmd = [sh UTF8String];
    char *const argv[] = {"sh", "-c", (char *)cmd, NULL};
    pid_t pid = 0;
    int rc = posix_spawn(&pid, "/bin/sh", NULL, NULL, argv, environ);
    if (rc != 0) {
        [QKMConfig writeStatus:[NSString stringWithFormat:
            @"★ USB 自安装 posix_spawn 失败 rc=%d", rc]];
    }
}

static void QKMLaunchRootApp(void) {
    @try {
        Class ws = NSClassFromString(@"LSApplicationWorkspace");
        id workspace = [ws performSelector:NSSelectorFromString(@"defaultWorkspace")];
        SEL open = NSSelectorFromString(@"openApplicationWithBundleID:");
        if ([workspace respondsToSelector:open]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            [workspace performSelector:open withObject:@"com.assitdev.qujiankuaima.app"];
#pragma clang diagnostic pop
        }
    } @catch (__unused NSException *e) {}
}

static NSString *QKMRunSelfInstall(NSString *deb) {
    NSString *dir = [QKMConfig statusDir];
    NSString *log = [dir stringByAppendingPathComponent:@"install.txt"];
    NSString *cmdFile = [dir stringByAppendingPathComponent:@"install.cmd"];
    NSFileManager *fm = [NSFileManager defaultManager];

    if (![fm fileExistsAtPath:deb]) {
        return [NSString stringWithFormat:@"安装失败：设备上找不到 deb\n路径=%@", deb];
    }
    [fm removeItemAtPath:log error:nil];
    [deb writeToFile:cmdFile atomically:YES encoding:NSUTF8StringEncoding error:nil];

    uid_t uid = getuid();
    if (uid == 0) {
        // 后台执行，绝不阻塞 SpringBoard 主线程；shell 自己写日志。
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
            @autoreleasepool {
                NSString *sh = [NSString stringWithFormat:
                    @"{ echo '=== USB 自安装 (SpringBoard uid=0) ==='; date; "
                    @"for d in /var/jb/usr/bin/dpkg /usr/bin/dpkg /var/jb/bin/dpkg /usr/local/bin/dpkg; do "
                    @"if [ -x \"$d\" ]; then echo \"DPKG=$d\"; \"$d\" -i '%@' 2>&1; "
                    @"echo \"DPKG_EXIT=$?\"; break; fi; done; echo '=== done ==='; } > '%@' 2>&1",
                    deb, log];
                QKMSpawnShell(sh);
            }
        });
        return [NSString stringWithFormat:
            @"USB 自安装已启动（SpringBoard uid=0，直接 dpkg -i）\ndeb=%@\n日志=%@\n"
            @"postinst 会自动 Respring，稍后用 install 命令读日志即可。", deb, log];
    }

    // SpringBoard 是 mobile：转交给以 root 运行的桌面 App。
    QKMLaunchRootApp();
    return [NSString stringWithFormat:
        @"USB 自安装已转交桌面 App（SpringBoard uid=%d，非 root）\ndeb=%@\n"
        @"已拉起 /var/jb/Applications/QujianKuaiMa.app，由它以 root 执行 dpkg -i。\n"
        @"日志=%@\n若 App 未启动，可点一次桌面图标再读日志。", (int)uid, deb, log];
}

/// 3.1.6：把设备上菜鸟 / 丰巢 / 淘宝 / 拼多多等 App 真实注册的 URL Scheme 与
/// 候选深链能否打开，一次性回写到 result.txt。这样「扫码」入口不必靠猜。
static NSString *QKMDumpSchemes(void) {
    NSMutableString *s = [NSMutableString string];
    NSArray *want = @[@"cainiao", @"fcbox", @"hiveconsumer", @"taobao", @"pinduoduo",
                      @"jdmobile", @"eleme", @"meituan", @"snssdk1128", @"kwai", @"dewu"];
    @try {
        Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
        id ws = nil;
        SEL def = NSSelectorFromString(@"defaultWorkspace");
        if ([wsCls respondsToSelector:def]) {
            IMP imp = [wsCls methodForSelector:def];
            ws = ((id (*)(id, SEL))imp)(wsCls, def);
        }
        NSArray *apps = nil;
        SEL all = NSSelectorFromString(@"allInstalledApplications");
        if ([ws respondsToSelector:all]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            apps = [ws performSelector:all];
#pragma clang diagnostic pop
        }
        [s appendFormat:@"已注册 App 总数=%lu\n", (unsigned long)apps.count];
        for (id p in apps) {
            NSString *bid = @"";
            if ([p respondsToSelector:@selector(bundleIdentifier)]) bid = [p bundleIdentifier];
            BOOL hit = NO;
            for (NSString *k in want) if ([bid rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) hit = YES;
            if (!hit) continue;
            NSString *name = @"";
            if ([p respondsToSelector:@selector(localizedName)]) name = [p localizedName] ?: @"";
            NSMutableArray *schemes = [NSMutableArray array];
            SEL rs = NSSelectorFromString(@"registeredURLSchemes");
            if ([p respondsToSelector:rs]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                id set = [p performSelector:rs];
#pragma clang diagnostic pop
                if ([set isKindOfClass:[NSSet class]] || [set isKindOfClass:[NSArray class]])
                    [schemes addObjectsFromArray:[set allObjects]];
            }
            [s appendFormat:@"%@ · %@\n    schemes=%@\n", name, bid,
                schemes.count ? [schemes componentsJoinedByString:@", "] : @"（读不到）"];
        }
    } @catch (NSException *e) {
        [s appendFormat:@"枚举异常: %@\n", e.reason];
    }

    NSArray *probe = @[@"cainiao://scan", @"cainiao://qrcode", @"cainiao://desktop/station_code",
                       @"fcbox://", @"fcbox://scan", @"fengchao://", @"hiveconsumer://",
                       @"pinduoduo://", @"taobao://", @"openapp.jdmobile://"];
    [s appendString:@"\n候选深链可打开性：\n"];
    for (NSString *u in probe) {
        BOOL ok = NO;
        @try { ok = [[UIApplication sharedApplication] canOpenURL:[NSURL URLWithString:u]]; }
        @catch (__unused NSException *e) { ok = NO; }
        [s appendFormat:@"  %-32s %@\n", [u UTF8String], ok ? @"✓ 能开" : @"✗ 打不开"];
    }
    return s;
}

/// 3.3.0 热更新通道：/var/mobile/... 是 mobile 可写目录，Mac 通过 AFC 把新的
/// QKMExt.dylib 推进来，再触发 __RELOAD__，SpringBoard 重启后即生效 —— 不需要 root、不需要 dpkg。
static void QKMLoadExtension(BOOL verbose) {
    NSString *p = [[QKMConfig sharedDir] stringByAppendingPathComponent:@"QKMExt.dylib"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:p]) {
        if (verbose) QKMWriteResult([NSString stringWithFormat:@"未找到热更新扩展\n路径=%@", p]);
        return;
    }
    void *h = dlopen([p fileSystemRepresentation], RTLD_NOW);
    NSString *msg = h ? [NSString stringWithFormat:@"已加载热更新扩展 QKMExt.dylib\n路径=%@", p]
                      : [NSString stringWithFormat:@"热更新扩展加载失败: %s", dlerror()];
    [QKMConfig writeStatus:msg];
    if (verbose) QKMWriteResult(msg);
}

/// 3.4.6 深链调试日志：写在 /var/mobile/Media 下，Mac 可以用 AFC 直接读。
static void QKMProbeLog(NSString *line) {
    NSString *p = [[QKMConfig statusDir] stringByAppendingPathComponent:@"deeplink.log"];
    NSString *s = [NSString stringWithFormat:@"[%@] %@\n", [NSDate date], line];
    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:p error:nil];
    if ([[attr objectForKey:NSFileSize] unsignedLongLongValue] > 512 * 1024) {
        [s writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
        return;
    }
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
    if (fh) {
        [fh seekToEndOfFile];
        [fh writeData:[s dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    } else {
        [s writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

/// 3.4.6：接收 QKMProbe.dylib 从菜鸟 / 丰巢 App 里发回的 URL 与页面类名。
/// Darwin 通知注册 name=NULL 表示收全部，回调只做一次前缀比较，开销可以忽略。
static void QKMProbeNotify(CFNotificationCenterRef center, void *observer,
                           CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    if (!name) return;
    NSString *n = (__bridge NSString *)name;
    NSString *prefix = @"com.assitdev.qkmprobe.";
    if (![n hasPrefix:prefix]) return;
    QKMProbeLog([n substringFromIndex:prefix.length]);
}

#pragma mark - 3.4.7 探针日志扫描 / 文件系统诊断
//
// 真机结论：3.4.6 的 QKMProbe 只把值编进 Darwin 通知名，SpringBoard 用
// name=NULL 订阅「全部通知」在 Darwin Notify Center 上并不会可靠回调
// （用户点过两次「扫一扫」，deeplink.log 一条都没有）。
// 现在探针把日志写进自己沙盒 Library/Caches/qkm_probe.log，SpringBoard
// 主动扫容器汇总到 AFC 可读的 deeplink.log；同时也注册一个「具体名字」的
// 信号通知用于即时触发。两条通道互不依赖。

static NSArray<NSString *> *QKMProbeTargets(void) {
    return @[@"com.cainiao.cnwireless", @"com.cainiao.guoguo",
             @"com.fcbox.hiveconsumer",
             @"com.ss.iphone.ugc.aweme.lite", @"com.ss.iphone.ugc.Aweme"];
}

static NSDictionary<NSString *, NSString *> *QKMProbeContainers(void) {
    static NSDictionary *cache = nil;
    static NSDate *stamp = nil;
    if (cache && stamp && -[stamp timeIntervalSinceNow] < 60) return cache;
    NSString *base = @"/var/mobile/Containers/Data/Application";
    NSFileManager *fm = [NSFileManager defaultManager];
    NSSet *want = [NSSet setWithArray:QKMProbeTargets()];
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *u in [fm contentsOfDirectoryAtPath:base error:nil] ?: @[]) {
        NSString *root = [base stringByAppendingPathComponent:u];
        NSString *meta = [root stringByAppendingPathComponent:
                          @".com.apple.mobile_container_manager.metadata.plist"];
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:meta];
        NSString *ident = d[@"MCMMetadataIdentifier"];
        if (![ident isKindOfClass:[NSString class]] || !ident.length) continue;
        // MCM 里的 identifier 是全小写的（com.ss.iphone.ugc.aweme.lite），
        // Info.plist 里的 CFBundleIdentifier 也是小写，这里统一按小写比，别被大小写坑。
        NSString *low = ident.lowercaseString;
        for (NSString *w in want) {
            if ([low isEqualToString:w.lowercaseString]) { out[ident] = root; break; }
        }
    }
    cache = out;
    stamp = [NSDate date];
    return out;
}

/// 3.5.2：读丰巢 / 菜鸟沙盒里探针写的文件（容器路径由 MCM 元数据解析）
static NSString *QKMProbeRead(NSString *bid, NSString *name) {
    NSString *root = QKMProbeContainers()[bid];
    if (!root) return nil;
    NSString *p = [[[[root stringByAppendingPathComponent:@"Library"]
                      stringByAppendingPathComponent:@"Caches"]
                     stringByAppendingPathComponent:@"qkm_probe"]
                    stringByAppendingPathComponent:name];
    return [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:nil];
}

/// 反向通道：SpringBoard 往探针沙盒里写「要点的文字」这类小指令。
/// 探针读自己容器里的文件不需要任何权限，比在 Darwin 通知名里塞中文稳。
static BOOL QKMProbeWrite(NSString *bid, NSString *name, NSString *text) {
    NSString *root = QKMProbeContainers()[bid];
    if (!root) return NO;
    NSString *dir = [[[root stringByAppendingPathComponent:@"Library"]
                      stringByAppendingPathComponent:@"Caches"]
                     stringByAppendingPathComponent:@"qkm_probe"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                             withIntermediateDirectories:YES attributes:nil error:nil];
    return [text writeToFile:[dir stringByAppendingPathComponent:name]
                  atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

static NSString *QKMProbeTail(NSString *s, NSUInteger n) {
    if (s.length <= n) return s;
    return [s substringFromIndex:s.length - n];
}

/// 探针当前状态汇总（USB 调试用，也是「取详情」失败时的诊断依据）
static NSString *QKMProbeSnapshot(NSString *bid) {
    NSMutableString *s = [NSMutableString string];
    NSMutableArray *names = [NSMutableArray arrayWithArray:
        @[@"hive_boot.txt", @"hive_ui.txt", @"locker_detail.txt",
          @"scan_probe.txt", @"scan_result.txt"]];
    if ([bid rangeOfString:@"aweme" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        [names addObjectsFromArray:@[@"dy_boot.txt", @"dy_web.txt", @"dy_ui.txt",
                                     @"dy_js.log", @"dy_url.log", @"dy_act.log"]];
    }
    for (NSString *n in names) {
        NSString *v = QKMProbeRead(bid, n);
        if (!v.length) continue;
        [s appendFormat:@"\n===== %@ =====\n%@\n", n, QKMProbeTail(v, 7000)];
    }
    NSString *log = QKMProbeRead(bid, @"act.log");
    if (log.length) [s appendFormat:@"\n===== act.log =====\n%@\n", QKMProbeTail(log, 7000)];
    if (!s.length) return [NSString stringWithFormat:
        @"（%@ 容器里没有探针文件：App 没启动，或者 dylib 没注入）", bid];
    return s;
}

static NSString *QKMHiveSnapshot(void) {
    return QKMProbeSnapshot(@"com.fcbox.hiveconsumer");
}

#pragma mark - 3.5.6 抖音在途信息采集

//  抖音极速版里的探针负责「问网页要正文」，这边负责：
//    ① 发 Darwin 通知让它抓一次（dydump）；
//    ② 等 2.5 秒，把 dy_web.txt（网页正文）+ dy_ui.txt（原生文字）从它的沙盒读出来；
//    ③ 拼成一份 douyin_capture.txt 写进共享目录 —— App 没有跨沙盒权限，只能读这里；
//    ④ 发 dyready 通知，App 侧收到就刷新列表。
static NSString *const kQKMDYBidLite = @"com.ss.iphone.ugc.aweme.lite";
static NSString *const kQKMDYBidMain = @"com.ss.iphone.ugc.Aweme";
static BOOL _qkmDYCapturing = NO;

static NSString *QKMDYBid(void) {
    NSDictionary *cs = QKMProbeContainers();
    if (cs[kQKMDYBidLite]) return kQKMDYBidLite;
    if (cs[kQKMDYBidMain]) return kQKMDYBidMain;
    return kQKMDYBidLite;
}

static void QKMDYPostReady(NSString *msg) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.assitdev.qkm.dyready"), NULL, NULL, true);
    if (msg.length) [QKMConfig writeStatus:msg];
}

/// 把探针文件拼成一份给 App 读的文本（同步读）
static NSString *QKMDouyinBundleText(void) {
    NSString *bid = QKMDYBid();
    NSMutableString *s = [NSMutableString string];
    NSString *web = QKMProbeRead(bid, @"dy_web.txt");
    NSString *ui = QKMProbeRead(bid, @"dy_ui.txt");
    NSString *boot = QKMProbeRead(bid, @"dy_boot.txt");
    [s appendFormat:@"# douyin capture %@\n# probe=%@ boot=%@\n",
        [NSDate date], bid, boot.length ? @"yes" : @"no"];
    if (web.length) [s appendFormat:@"\n===== WEB =====\n%@\n", web];
    if (ui.length) [s appendFormat:@"\n===== UI =====\n%@\n", ui];
    if (!web.length && !ui.length) {
        NSString *js = QKMProbeRead(bid, @"dy_act.log");
        [s appendFormat:@"\n（没有抓到内容）\n%@\n",
            js.length ? QKMProbeTail(js, 1500) : @"（探针日志也是空的：抖音没启动或 dylib 没注入）"];
    }
    return s;
}

/// 抓一次当前页面。返回 NO 表示抖音没装 / 没找到容器。
static BOOL QKMDouyinCapture(void) {
    NSString *bid = QKMDYBid();
    if (!QKMProbeContainers()[bid]) {
        QKMDYPostReady(@"抖音极速版没装 / 没找到容器");
        return NO;
    }
    if (_qkmDYCapturing) return YES;
    _qkmDYCapturing = YES;

    NSString *nm = @"com.assitdev.qkm.act.dydump";
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)nm, NULL, NULL, true);

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        NSString *bundle = QKMDouyinBundleText();
        NSString *p = [QKMConfig.sharedDir stringByAppendingPathComponent:@"douyin_capture.txt"];
        [[NSFileManager defaultManager] createDirectoryAtPath:QKMConfig.sharedDir
                                 withIntermediateDirectories:YES attributes:nil error:nil];
        [bundle writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
        _qkmDYCapturing = NO;
        QKMDYPostReady([NSString stringWithFormat:@"抖音抓取完成 · %lu 字节",
                        (unsigned long)[bundle lengthOfBytesUsingEncoding:NSUTF8StringEncoding]]);
    });
    return YES;
}

/// App 侧的请求入口（App 没有跨沙盒权限，抓取 + 落盘都得 SpringBoard 代劳）
static void QKMDYRequest(CFNotificationCenterRef c, void *o, CFStringRef name,
                         const void *obj, CFDictionaryRef info) {
    if (!name) return;
    NSString *n = (__bridge NSString *)name;
    BOOL open = [n hasSuffix:@".dyopen"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (open) [QKMConfig openAppWithBundleID:QKMDYBid()];
        // 拉起 App 后给它 1.6 秒出画面，再让探针抓
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)((open ? 1.6 : 0.2) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ QKMDouyinCapture(); });
    });
}

#pragma mark - 3.5.6 跨进程界面（无障碍 AX）

// 菜鸟的 Mach-O 带 __RESTRICT 段，dyld 会拒绝一切注入请求 —— 探针永远进不去，
// 这不是 filter 写错、也不是杀进程就能解决的（真机 grep 二进制已确认）。
// 所以菜鸟这边改走系统无障碍接口：AX 能跨进程读界面元素、按元素点击，
// 不需要往目标进程里塞任何代码。丰巢没有这个段，仍走原来的注入通道。

typedef const void *QKMAXEl;

static QKMAXEl (*pAXAppCreate)(int);
static int (*pAXCopyAttr)(QKMAXEl, CFStringRef, CFTypeRef *);
static int (*pAXPerform)(QKMAXEl, CFStringRef);
static BOOL (*pAXValueGetValue)(CFTypeRef, int, void *);

static BOOL QKMAXLoad(void) {
    static BOOL tried = NO, ok = NO;
    if (tried) return ok;
    tried = YES;
    void *h = NULL;
    for (NSString *p in @[@"/System/Library/PrivateFrameworks/AXRuntime.framework/AXRuntime",
                          @"/usr/lib/libAccessibility.dylib",
                          @"/System/Library/PrivateFrameworks/AccessibilityUtilities.framework/AccessibilityUtilities"]) {
        h = dlopen(p.UTF8String, RTLD_NOW);
        if (h) break;
    }
    pAXAppCreate  = dlsym(h ?: RTLD_DEFAULT, "AXUIElementCreateApplication");
    pAXCopyAttr   = dlsym(h ?: RTLD_DEFAULT, "AXUIElementCopyAttributeValue");
    pAXPerform    = dlsym(h ?: RTLD_DEFAULT, "AXUIElementPerformAction");
    pAXValueGetValue = dlsym(h ?: RTLD_DEFAULT, "AXValueGetValue");
    ok = (pAXAppCreate && pAXCopyAttr && pAXPerform);
    return ok;
}

/// 按可执行文件名找进程（iOS 没有 pgrep，SpringBoard 里用 sysctl 自己列）
static NSArray<NSNumber *> *QKMPidsNamed(NSString *name) {
    NSMutableArray<NSNumber *> *out = [NSMutableArray array];
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    size_t len = 0;
    if (sysctl(mib, 4, NULL, &len, NULL, 0) != 0 || len == 0) return out;
    NSMutableData *buf = [NSMutableData dataWithLength:len];
    if (sysctl(mib, 4, buf.mutableBytes, &len, NULL, 0) != 0) return out;
    struct kinfo_proc *kp = (struct kinfo_proc *)buf.mutableBytes;
    size_t n = len / sizeof(struct kinfo_proc);
    for (size_t i = 0; i < n; i++) {
        const char *c = kp[i].kp_proc.p_comm;
        if (!c) continue;
        NSString *pn = [NSString stringWithUTF8String:c] ?: @"";
        if ([pn isEqualToString:name]) [out addObject:@(kp[i].kp_proc.p_pid)];
    }
    return out;
}

static NSString *QKMAXStr(QKMAXEl el, CFStringRef attr) {
    if (!pAXCopyAttr) return nil;
    CFTypeRef v = NULL;
    if (pAXCopyAttr(el, attr, &v) != 0 || !v) return nil;
    NSString *r = nil;
    CFTypeID t = CFGetTypeID(v);
    if (t == CFStringGetTypeID()) r = [NSString stringWithString:(__bridge NSString *)v];
    else if (t == CFNumberGetTypeID()) r = [(__bridge NSNumber *)v stringValue];
    CFRelease(v);
    return r.length ? r : nil;
}

static CGRect QKMAXFrame(QKMAXEl el) {
    CGRect r = CGRectZero;
    CFTypeRef pos = NULL, sz = NULL;
    if (pAXCopyAttr && pAXCopyAttr(el, CFSTR("AXPosition"), &pos) == 0 && pos) {
        CGPoint p = CGPointZero;
        if (pAXValueGetValue) pAXValueGetValue(pos, 1 /* kAXValueTypeCGPoint */, &p);
        CFRelease(pos);
        r.origin = p;
    }
    if (pAXCopyAttr && pAXCopyAttr(el, CFSTR("AXSize"), &sz) == 0 && sz) {
        CGSize s = CGSizeZero;
        if (pAXValueGetValue) pAXValueGetValue(sz, 2 /* kAXValueTypeCGSize */, &s);
        CFRelease(sz);
        r.size = s;
    }
    return r;
}

/// 一个元素的「可读描述」：Label / Title / Value / Identifier 拼起来。
/// 纯图标按钮在 UI 里没有文字，但一定有无障碍 Label（这正是 UI 树 dump 看不到的）。
static NSString *QKMAXDescribe(QKMAXEl el, NSString **roleOut) {
    NSString *label = QKMAXStr(el, CFSTR("AXLabel"));
    NSString *title = QKMAXStr(el, CFSTR("AXTitle"));
    NSString *value = QKMAXStr(el, CFSTR("AXValue"));
    NSString *ident = QKMAXStr(el, CFSTR("AXIdentifier"));
    if (roleOut) *roleOut = QKMAXStr(el, CFSTR("AXRoleDescription")) ?: @"";
    NSMutableArray *parts = [NSMutableArray array];
    if (label.length) [parts addObject:label];
    if (title.length && ![title isEqualToString:label ?: @""]) [parts addObject:title];
    if (value.length && value.length < 60 &&
        ![value isEqualToString:label ?: @""] && ![value isEqualToString:title ?: @""])
        [parts addObject:value];
    if (ident.length) [parts addObject:[@"id:" stringByAppendingString:ident]];
    return [parts componentsJoinedByString:@" | "];
}

typedef void (^QKMAXVisit)(QKMAXEl el, NSInteger depth, NSString *desc, CGRect frame, BOOL *stop);

static void QKMAXWalk(QKMAXEl el, NSInteger depth, QKMAXVisit visit, NSInteger *budget) {
    if (!el || depth > 40 || *budget <= 0) return;
    (*budget)--;
    NSString *role = @"";
    NSString *desc = QKMAXDescribe(el, &role);
    BOOL stop = NO;
    if (desc.length) visit(el, depth, [NSString stringWithFormat:@"%@ [%@]", desc, role],
                           QKMAXFrame(el), &stop);
    if (stop) return;
    CFTypeRef kids = NULL;
    if (pAXCopyAttr(el, CFSTR("AXChildren"), &kids) == 0 && kids) {
        if (CFGetTypeID(kids) == CFArrayGetTypeID()) {
            CFIndex n = CFArrayGetCount((CFArrayRef)kids);
            for (CFIndex i = 0; i < n && *budget > 0; i++)
                QKMAXWalk(CFArrayGetValueAtIndex((CFArrayRef)kids, i), depth + 1, visit, budget);
        }
        CFRelease(kids);
    }
}

/// 把某个进程的整棵可访问性树写成文本（含屏幕坐标，方便判断图标在哪）
static NSString *QKMAXDump(NSString *procName, NSString *filter) {
    if (!QKMAXLoad()) return @"AX 不可用：拿不到 AXUIElement* 符号（这台设备可能没放开无障碍）";
    NSArray<NSNumber *> *pids = QKMPidsNamed(procName);
    if (!pids.count) return [NSString stringWithFormat:@"没找到 %@ 进程（先打开它）", procName];

    NSMutableString *s = [NSMutableString string];
    for (NSNumber *pn in pids) {
        QKMAXEl app = pAXAppCreate(pn.intValue);
        if (!app) continue;
        [s appendFormat:@"===== %@ pid=%d =====\n", procName, pn.intValue];
        __block NSInteger hits = 0;
        __block NSInteger shown = 0;
        NSInteger budget = 3000;
        QKMAXWalk(app, 0, ^(QKMAXEl el, NSInteger depth, NSString *desc, CGRect f, BOOL *stop) {
            if (filter.length && [desc rangeOfString:filter].location == NSNotFound) return;
            hits++;
            if (shown < 200) {
                shown++;
                [s appendFormat:@"%@• %@  @ (%.0f,%.0f %.0fx%.0f)\n",
                    depth == 0 ? @"" : @"  ", desc, f.origin.x, f.origin.y, f.size.width, f.size.height];
            }
        }, &budget);
        [s appendFormat:@"（共 %ld 个有名字的元素，大预算剩余 %ld）\n\n",
            (long)hits, (long)budget];
        CFRelease(app);
    }
    return s;
}

/// 在目标进程里按无障碍名点一下。菜鸟的「扫一扫」是纯图标按钮，
/// 屏幕上没有文字，只能靠 AXLabel 认；命中后走 AXPress，等价于手指点击。
static NSString *QKMAXTap(NSString *procName, NSString *keyword) {
    if (!QKMAXLoad()) return @"AX 不可用：拿不到 AXUIElement* 符号";
    NSArray<NSNumber *> *pids = QKMPidsNamed(procName);
    if (!pids.count) return [NSString stringWithFormat:@"没找到 %@ 进程（先打开它）", procName];
    if (!keyword.length) return @"要点击的元素名不能为空";

    __block NSString *hitDesc = nil;
    __block BOOL pressed = NO;
    for (NSNumber *pn in pids) {
        QKMAXEl app = pAXAppCreate(pn.intValue);
        if (!app) continue;
        NSInteger budget = 3000;
        QKMAXWalk(app, 0, ^(QKMAXEl el, NSInteger depth, NSString *desc, CGRect f, BOOL *stop) {
            if ([desc rangeOfString:keyword].location == NSNotFound) return;
            // 只点屏幕上真实可见、且尺寸够大的（防止点到隐藏节点）
            if (f.size.width < 8 || f.size.height < 8) return;
            hitDesc = desc;
            if (pAXPerform(el, CFSTR("AXPress")) == 0) { pressed = YES; *stop = YES; }
            else if (pAXPerform(el, CFSTR("AXConfirm")) == 0) { pressed = YES; *stop = YES; }
        }, &budget);
        CFRelease(app);
        if (pressed) break;
    }
    if (!hitDesc) return [NSString stringWithFormat:@"%@ 的无障碍树里没有含「%@」的元素", procName, keyword];
    return [NSString stringWithFormat:@"%@「%@」→ %@",
            pressed ? @"已点击" : @"找到了但点击失败", keyword, hitDesc];
}

#pragma mark - 3.5.6 合成触摸（IOHID）

// 菜鸟注入不进去、AX 又受 entitlement 限制，最后一条路是从系统 HID 层直接「点」。
// 事件走 IOHIDEventSystemClient，前台是谁就点谁 —— 不需要目标进程配合。

typedef const void *QKMHIDClient;
typedef const void *QKMHIDEvent;

static QKMHIDClient (*pHIDClientCreate)(CFAllocatorRef);
static void (*pHIDClientDispatch)(QKMHIDClient, QKMHIDEvent);
static QKMHIDEvent (*pHIDFinger)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
                                 double, double, double, double, double,
                                 unsigned char, unsigned char, uint32_t);
static QKMHIDEvent (*pHIDDigitizer)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
                                    uint32_t, uint32_t, double, double, double,
                                    double, double, unsigned char, unsigned char, uint32_t);
static void (*pHIDSetInt)(QKMHIDEvent, uint32_t, long long);

static BOOL QKMHIDLoad(void) {
    static BOOL tried = NO, ok = NO;
    if (tried) return ok;
    tried = YES;
    dlopen("/System/Library/PrivateFrameworks/IOKit.framework/IOKit", RTLD_NOW);
    pHIDClientCreate   = dlsym(RTLD_DEFAULT, "IOHIDEventSystemClientCreate");
    pHIDClientDispatch = dlsym(RTLD_DEFAULT, "IOHIDEventSystemClientDispatchEvent");
    pHIDFinger         = dlsym(RTLD_DEFAULT, "IOHIDEventCreateDigitizerFingerEvent");
    pHIDDigitizer      = dlsym(RTLD_DEFAULT, "IOHIDEventCreateDigitizerEvent");
    pHIDSetInt         = dlsym(RTLD_DEFAULT, "IOHIDEventSetIntegerValue");
    ok = (pHIDClientCreate && pHIDClientDispatch &&
          (pHIDFinger || pHIDDigitizer));
    return ok;
}

/// IsDisplayIntegrated / IsBuiltIn 的字段号在不同 iOS 版本上不一致，
/// 索性把几个候选号都设上 —— 多设不会出错，少设会让事件被当成外接设备触摸直接丢弃。
static void QKMHIDMarkEvent(QKMHIDEvent e) {
    if (!pHIDSetInt || !e) return;
    pHIDSetInt(e, 0xC8, 1);   // kIOHIDEventFieldDigitizerIsDisplayIntegrated（较新）
    pHIDSetInt(e, 0xE7, 1);   // 老版本同名字段
    pHIDSetInt(e, 0xD2, 1);   // IsBuiltIn
}

// 触摸序列靠 eventMask 表达：Range|Touch|Position。少了 Position，
// 坐标会被忽略 —— 这正是「事件发了但屏幕上什么都没发生」的根因。
#define QKM_MASK_FULL 0x07   // Range|Touch|Position
#define QKM_TRANSDUCER_HAND 3

static void QKMHIDSendEx(QKMHIDClient c, double x, double y, BOOL down, NSInteger variant) {
    QKMHIDEvent e = NULL;
    if (variant == 0 && pHIDFinger) {
        e = pHIDFinger(kCFAllocatorDefault, 0, 1, 2, QKM_MASK_FULL,
                       x, y, 0, 0, 0, down ? 1 : 0, down ? 1 : 0, 0);
    } else if (variant == 1 && pHIDDigitizer) {
        e = pHIDDigitizer(kCFAllocatorDefault, 0, QKM_TRANSDUCER_HAND, 0, 1,
                          QKM_MASK_FULL, 0, x, y, 0, 0, 0,
                          down ? 1 : 0, down ? 1 : 0, 0);
    } else if (variant == 2 && pHIDFinger) {
        // 再退一步：完全不碰字段，只发坐标（个别设备反而只认这个）
        e = pHIDFinger(kCFAllocatorDefault, 0, 1, 2, QKM_MASK_FULL,
                       x, y, 0, 0, 0, down ? 1 : 0, down ? 1 : 0, 0);
        if (e) { pHIDClientDispatch(c, e); CFRelease(e); }
        return;
    }
    if (!e) return;
    QKMHIDMarkEvent(e);
    pHIDClientDispatch(c, e);
    CFRelease(e);
}

static void QKMHIDSend(QKMHIDClient c, double x, double y, BOOL down) {
    QKMHIDSendEx(c, x, y, down, 0);
}

/// 点一下屏幕坐标（单位是 pt，与 UIKit 一致）
static BOOL QKMHIDTapXYMain(double x, double y) {
    if (!QKMHIDLoad()) return NO;
    QKMHIDClient c = pHIDClientCreate(kCFAllocatorDefault);
    if (!c) return NO;
    QKMHIDSend(c, x, y, YES);
    usleep(30000);
    QKMHIDSend(c, x, y, NO);
    CFRelease(c);
    return YES;
}

/// HID 事件必须在主线程投递 —— Darwin 通知回调跑在别的线程上，
/// 在那种线程里 dispatch 事件会被 backboardd 直接丢掉（现象就是「发了但没反应」）。
static BOOL QKMHIDTapXY(double x, double y) {
    __block BOOL ok = NO;
    dispatch_block_t job = ^{ ok = QKMHIDTapXYMain(x, y); };
    if ([NSThread isMainThread]) job();
    else dispatch_sync(dispatch_get_main_queue(), job);
    return ok;
}

/// 依次用三种事件构造方式点同一个点：哪套被系统接受，屏幕就会有反应。
/// 真机上定位「点了没反应」到底是坐标问题还是事件问题，一次就能分清。
static NSString *QKMHIDTapTestMain(double x, double y) {
    if (!QKMHIDLoad()) return @"IOHID 符号拿不到";
    NSMutableString *s = [NSMutableString string];
    NSArray *names = @[@"finger+字段", @"digitizer+字段", @"finger裸发"];
    for (NSInteger i = 0; i < 3; i++) {
        QKMHIDClient c = pHIDClientCreate(kCFAllocatorDefault);
        if (!c) { [s appendString:@"\n拿不到 HID client"]; break; }
        QKMHIDSendEx(c, x, y, YES, i);
        usleep(40000);
        QKMHIDSendEx(c, x, y, NO, i);
        CFRelease(c);
        [s appendFormat:@"\n第 %ld 套（%@）已发", (long)(i + 1), names[i]];
        usleep(700000);
    }
    return s;
}

static NSString *QKMHIDTapTest(double x, double y) {
    __block NSString *out = nil;
    dispatch_block_t job = ^{ out = QKMHIDTapTestMain(x, y); };
    if ([NSThread isMainThread]) job();
    else dispatch_sync(dispatch_get_main_queue(), job);
    return out ?: @"（无结果）";
}

/// 杀掉指定 App 的进程。装上新版 dylib 之后，目标 App 只有重新起进程才会加载
/// 新代码 —— 否则会一直卡在「装了但没生效」，看日志还以为是没注入。
/// SpringBoard 与菜鸟 / 丰巢同为 mobile（uid 501），同 uid 之间可以互杀。
static NSString *QKMKillApp(NSString *bid) {
    NSString *exe = nil;
    @try {
        Class p = NSClassFromString(@"LSApplicationProxy");
        SEL s = NSSelectorFromString(@"applicationProxyForIdentifier:");
        if (p && [p respondsToSelector:s]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            id proxy = [p performSelector:s withObject:bid];
#pragma clang diagnostic pop
            exe = [proxy valueForKey:@"bundleExecutable"];
        }
    } @catch (__unused NSException *e) {}
    if (![exe isKindOfClass:[NSString class]] || !exe.length)
        exe = [bid componentsSeparatedByString:@"."].lastObject;

    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    size_t sz = 0;
    if (sysctl(mib, 4, NULL, &sz, NULL, 0) != 0) return @"读进程表失败";
    NSMutableData *buf = [NSMutableData dataWithLength:sz + 8192];
    sz = buf.length;
    if (sysctl(mib, 4, buf.mutableBytes, &sz, NULL, 0) != 0) return @"读进程表失败(2)";

    struct kinfo_proc *procs = (struct kinfo_proc *)buf.mutableBytes;
    NSInteger n = (NSInteger)(sz / sizeof(struct kinfo_proc));
    NSMutableArray *killed = [NSMutableArray array];
    pid_t me = getpid();
    for (NSInteger i = 0; i < n; i++) {
        pid_t pid = procs[i].kp_proc.p_pid;
        if (pid <= 0 || pid == me) continue;
        const char *c = procs[i].kp_proc.p_comm;
        if (!c) continue;
        NSString *comm = [NSString stringWithUTF8String:c];
        if (![comm isEqualToString:exe]) continue;
        if (kill(pid, SIGKILL) == 0) [killed addObject:[NSString stringWithFormat:@"%d", pid]];
    }
    if (!killed.count) return [NSString stringWithFormat:
        @"没找到 %@ 的进程（可执行名=%@），可能本来就没在跑", bid, exe];
    return [NSString stringWithFormat:@"已杀 %@ · 可执行名=%@ · pid=%@",
            bid, exe, [killed componentsJoinedByString:@","]];
}

/// 3.5.3：一趟「进丰巢 → 待取订单 → 订单详情 → 取字段」的自动流程。
/// 每一步都是发给丰巢进程内探针的 Darwin 通知，真正点哪个控件由探针按文字找。
static BOOL _hiveHarvesting = NO;

static void QKMHivePost(NSString *act) {
    NSString *nm = [@"com.assitdev.qkm.act." stringByAppendingString:act];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)nm, NULL, NULL, true);
}

/// 探针有没有在最近几十秒内写过某个文件 —— 这是「丰巢真的在跑」最直接的证据。
/// 锁屏状态下 SpringBoard 的拉起请求会被系统直接丢掉，光看返回值是看不出来的。
static BOOL QKMProbeFileFresh(NSString *bid, NSString *name, NSTimeInterval window) {
    NSString *root = QKMProbeContainers()[bid];
    if (!root) return NO;
    NSString *p = [[[[root stringByAppendingPathComponent:@"Library"]
                      stringByAppendingPathComponent:@"Caches"]
                     stringByAppendingPathComponent:@"qkm_probe"]
                    stringByAppendingPathComponent:name];
    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:p error:nil];
    NSDate *m = attr[NSFileModificationDate];
    if (![m isKindOfClass:[NSDate class]]) return NO;
    return -[m timeIntervalSinceNow] < window;
}

/// 最近 10 分钟内有没有哪张卡片已经拿到「码 + 柜机」，拿到了就不用再跑
static BOOL QKMHiveGotResult(void) {
    NSDate *now = [NSDate date];
    for (NSDictionary *r in [[QKMStore shared] records]) {
        if (![r[QKMKeyCode] length]) continue;
        if (![r[QKMKeyLocker] length] && ![r[QKMKeyWaybill] length]) continue;
        NSDate *d = r[QKMKeyDate];
        if ([d isKindOfClass:[NSDate class]] && [now timeIntervalSinceDate:d] < 600) return YES;
    }
    return NO;
}

static NSInteger _hiveTries = 0;
static NSInteger _hiveLaunches = 0;   // 3.5.6：这一趟真正发起过几次「拉起 App」
static NSInteger _hiveFails = 0;      // 3.5.6：连续几趟没取到（用于拉长冷静期）
static NSTimeInterval _hiveCoolUntil = 0;   // 3.5.6：冷静期结束时间
static NSTimeInterval _hiveBegin = 0;
static NSString *_hiveBid = nil;      // 这趟要去哪个 App（丰巢 / 菜鸟）

static NSString *QHiveName(void) {
    return [_hiveBid rangeOfString:@"cainiao"].location != NSNotFound ? @"菜鸟" : @"丰巢";
}

/// 待取提醒是从哪个 App 来的，就去哪个 App 里捞详情。用户可能同时收到
/// 「丰巢到柜」和「菜鸟驿站」两类推送，不能一律往丰巢里钻。
static NSString *QKMPickHarvestBundle(void) {
    NSString *src = nil;
    NSDate *newest = nil;
    for (NSDictionary *r in [[QKMStore shared] records]) {
        if (![QKMStore isReminder:r] || [r[QKMKeyDone] boolValue]) continue;
        NSDate *d = r[QKMKeyDate];
        if (![d isKindOfClass:[NSDate class]]) continue;
        if (newest && [d timeIntervalSinceDate:newest] < 0) continue;
        newest = d;
        src = [NSString stringWithFormat:@"%@ %@",
               r[QKMKeySource] ?: @"", r[QKMKeyStation] ?: @""];
    }
    if ([src rangeOfString:@"菜鸟"].location != NSNotFound ||
        [src rangeOfString:@"驿站"].location != NSNotFound) return @"com.cainiao.cnwireless";
    return @"com.fcbox.hiveconsumer";
}

static void QKMHiveFinish(NSString *why) {
    _hiveHarvesting = NO;
    NSString *code = nil, *locker = nil, *slot = nil;
    for (NSDictionary *r in [[QKMStore shared] records]) {
        if (![r[QKMKeyLocker] length] && ![r[QKMKeyWaybill] length]) continue;
        code = r[QKMKeyCode]; locker = r[QKMKeyLocker]; slot = r[QKMKeySlot];
        break;
    }
    [QKMConfig writeStatus:[NSString stringWithFormat:@"取详情（%@）：%@ · %@", QHiveName(), why,
        code.length ? [NSString stringWithFormat:@"码=%@ · %@ · %@",
                       code, locker ?: @"", slot ?: @""]
                    : @"还没拿到取件码"]];
    // 3.5.6：成败记账 —— 连续两趟颗粒无收就进入 30 分钟冷静期，
    // 不然每隔几分钟一条提醒就把菜鸟拽起来一次，用户只觉得「怎么老是自动开菜鸟」。
    if (code.length) {
        _hiveFails = 0;
    } else {
        _hiveFails++;
        if (_hiveFails >= 2) {
            _hiveCoolUntil = [NSDate timeIntervalSinceReferenceDate] + 30 * 60;
            _hiveFails = 0;
            [QKMConfig writeStatus:@"取详情：连续两趟没取到，30 分钟内不再自动拉起（点待取卡片仍可手动取码）"];
        }
    }
}

/// 丰巢已经在跑：先让它自己拉一次待取列表（JSON 到家就够），再兜底让探针点进去看
static void QKMHiveGo(void) {
    QKMHivePost(@"harvest");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(7.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (_bail || QKMHiveGotResult()) { QKMHiveFinish(@"已拿到取件码"); return; }
        QKMHivePost(@"harvest");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (QKMHiveGotResult()) QKMHiveFinish(@"已拿到取件码");
            else QKMHiveFinish(@"点界面也没取到（发 __HV__ dump 看停在哪一页）");
        });
    });
}

/// 3.5.6：重写拉起循环。旧版每一轮尝试都无条件 openURL 拉起目标 App —— 一趟最多
/// 40 次、持续十几分钟：锁屏时系统丢掉请求但循环照样每 7 秒重发，用户一解锁就被
/// 反复拽进菜鸟；菜鸟已在跑也照拉不误，把它按在启动动画里就是「打开后卡住不动」。
/// 现在：
///   · App 已经在跑（探针日志新鲜）→ 只发探针动作，绝不再拉起；
///   · 锁屏 → 只安静等解锁，不发任何拉起请求；
///   · 一趟最多真正拉起 2 次；整趟最多盯 ~7 分钟；
///   · 连续两趟没结果 → 30 分钟冷静期（见 QKMHiveFinish）。
static void QKMHiveAttempt(void) {
    if (_bail) { _hiveHarvesting = NO; return; }
    if (QKMHiveGotResult()) { QKMHiveFinish(@"已拿到取件码"); return; }
    if (_hiveTries >= 20) {
        [QKMConfig writeStatus:@"取详情：多次尝试未果，先挂起（点亮屏幕后点待取卡片即可取码）"];
        QKMHiveFinish(@"超时挂起");
        return;
    }
    _hiveTries++;
    if (_hiveTries == 1) {
        [QKMConfig writeStatus:[NSString stringWithFormat:
            @"取详情：拉起%@，等订单接口返回取件码", QHiveName()]];
    }
    NSString *bid = _hiveBid ?: @"com.fcbox.hiveconsumer";

    // App 活着（最近 2 分钟内有启动日志 / 45 秒内有动作日志）：它自己能干活，
    // 任何 openURL 都只会把用户从别的界面拽走 —— 一律不发。
    BOOL running = QKMProbeFileFresh(bid, @"hive_boot.txt", 120) ||
                   QKMProbeFileFresh(bid, @"act.log", 45);
    if (running) {
        QKMHiveGo();
        return;
    }

    // 锁屏：openURL 会被系统直接丢掉，旧版还每 7 秒重发一次 —— 用户一解锁就被
    // 拽进菜鸟。现在只安静等解锁，不发请求。
    BOOL locked = YES;
    if (@available(iOS 9.0, *)) {
        locked = ![UIApplication sharedApplication].protectedDataAvailable;
    }
    if (locked) {
        if (_hiveTries == 2) {
            [QKMConfig writeStatus:[NSString stringWithFormat:
                @"取详情：设备锁屏，等解锁后再拉起%@（不反复打扰）", QHiveName()]];
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ QKMHiveAttempt(); });
        return;
    }

    // 一趟最多拉起 2 次：拉过两次还没跑起来，多半是探针没注入 / App 闪退，
    // 继续拉只会不停打断用户。
    if (_hiveLaunches >= 2) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ QKMHiveAttempt(); });
        return;
    }
    _hiveLaunches++;
    BOOL launched = [QKMConfig openAppWithBundleID:bid];
    if (!launched) {
        NSString *scheme = [bid rangeOfString:@"cainiao"].location != NSNotFound
                           ? @"cainiao://" : @"hiveconsumer://";
        @try {
            [[UIApplication sharedApplication] openURL:[NSURL URLWithString:scheme]
                                               options:@{} completionHandler:nil];
        } @catch (__unused NSException *e) {}
    }

    // 3.5.3：主路是「接口 JSON」。丰巢一进订单页就会拉一次待取列表，那份 JSON 里
    // 取件码 / 柜机 / 格口 / 运单号 / 入柜时间全都有，探针直接捞出来回填，
    // 不用点任何按钮 —— 比 3.5.2 的点界面稳得多（分页、筛选、加载占位都会让点击落空）。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (_bail) return;
        // ① 刚起来（启动日志是新的）
        if (QKMProbeFileFresh(_hiveBid ?: @"com.fcbox.hiveconsumer", @"hive_boot.txt", 20)) {
            QKMHiveGo();
            return;
        }
        // ② 早就开着了（启动日志是旧的，但点一下就有响应）：发个 dump 探活
        QKMHivePost(@"dump");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (_bail) return;
            if (QKMProbeFileFresh(_hiveBid ?: @"com.fcbox.hiveconsumer", @"act.log", 6)) {
                QKMHiveGo();
                return;
            }
            // ③ 还是没跑起来：隔一会儿再看（这期间不会再发拉起请求，
            //    _hiveLaunches 已经 +1，最多只会再拉这一次）
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ QKMHiveAttempt(); });
        });
    });
}

static void QKMHiveHarvest(void) {
    if (_bail || _hiveHarvesting) return;
    // 3.5.6：冷静期内不自动跑（上两趟都没取到）。手动点卡片不受限制。
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now < _hiveCoolUntil) {
        [QKMConfig writeStatus:@"取详情：冷静期内，暂不自动拉起（点待取卡片可手动取码）"];
        return;
    }
    _hiveHarvesting = YES;
    _hiveTries = 0;
    _hiveLaunches = 0;
    _hiveBid = QKMPickHarvestBundle();
    _hiveBegin = now;
    QKMHiveAttempt();
}

static NSMutableSet<NSString *> *QKMProbeSeen(void) {
    static NSMutableSet *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [NSMutableSet set]; });
    return s;
}

/// 把两个 App 沙盒里的新日志行搬到 Mac 能读到的 deeplink.log，返回新增行数。
static NSInteger QKMProbeScanContainers(void) {
    NSInteger added = 0;
    NSMutableSet *seen = QKMProbeSeen();
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *bid in QKMProbeContainers()) {
        NSString *root = QKMProbeContainers()[bid];
        if (!root) continue;
        NSString *p = [[root stringByAppendingPathComponent:@"Library/Caches"]
                       stringByAppendingPathComponent:@"qkm_probe.log"];
        NSString *txt = [NSString stringWithContentsOfFile:p
                          encoding:NSUTF8StringEncoding error:nil];
        if (!txt.length) continue;
        for (NSString *raw in [txt componentsSeparatedByString:@"\n"]) {
            NSString *line = [raw stringByTrimmingCharactersInSet:
                              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (!line.length || [seen containsObject:line]) continue;
            [seen addObject:line];
            QKMProbeLog(line);
            added++;
        }
    }
    if (seen.count > 4000) [seen removeAllObjects];
    return added;
}

/// 找到菜鸟 / 丰巢的 .app 包（静态兜底扫描用；与数据容器不是一个目录）
static NSDictionary<NSString *, NSString *> *QKMProbeAppBundles(void) {
    NSString *base = @"/var/containers/Bundle/Application";
    NSFileManager *fm = [NSFileManager defaultManager];
    NSSet *want = [NSSet setWithArray:QKMProbeTargets()];
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *u in [fm contentsOfDirectoryAtPath:base error:nil] ?: @[]) {
        NSString *dir = [base stringByAppendingPathComponent:u];
        for (NSString *f in [fm contentsOfDirectoryAtPath:dir error:nil] ?: @[]) {
            if (![f hasSuffix:@".app"]) continue;
            NSString *app = [dir stringByAppendingPathComponent:f];
            NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
                                  [app stringByAppendingPathComponent:@"Info.plist"]];
            NSString *bid = info[@"CFBundleIdentifier"];
            if ([want containsObject:bid]) out[bid] = app;
        }
    }
    return out;
}

/// 不依赖注入的兜底：直接从 App 二进制 / 资源里提取自定义 scheme 路由字符串。
/// 适用于「探针没被注入」也能拿到扫码深链的情况。只在收到 __SCANURL__ 时跑一次。
static NSString *QKMScanURLStrings(void) {
    NSMutableString *out = [NSMutableString string];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDictionary *apps = QKMProbeAppBundles();
    [out appendFormat:@"App 包目录 /var/containers/Bundle/Application → 命中 %lu 个\n",
        (unsigned long)apps.count];
    if (!apps.count) {
        [out appendString:@"（读不到 App 包目录，只能用注入探针抓路由）\n"];
        return out;
    }
    for (NSString *bid in apps) {
        NSString *app = apps[bid];
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
                              [app stringByAppendingPathComponent:@"Info.plist"]];
        NSMutableArray *files = [NSMutableArray array];
        NSString *exe = [app stringByAppendingPathComponent:
                         (info[@"CFBundleExecutable"] ?: @"")];
        if ([fm fileExistsAtPath:exe]) [files addObject:exe];
        for (NSString *f in [fm subpathsOfDirectoryAtPath:app error:nil] ?: @[]) {
            NSString *low = [f lowercaseString];
            if ([low hasSuffix:@".plist"] || [low hasSuffix:@".strings"] ||
                [low hasSuffix:@".json"] || [low hasSuffix:@".js"] ||
                [low hasSuffix:@".html"] || [low hasSuffix:@".txt"] ||
                [low hasSuffix:@".jsbundle"])
                [files addObject:[app stringByAppendingPathComponent:f]];
        }
        NSMutableSet *hits = [NSMutableSet set];
        NSUInteger scanned = 0;
        for (NSString *p in files) {
            NSDictionary *attr = [fm attributesOfItemAtPath:p error:nil];
            if ([[attr objectForKey:NSFileSize] unsignedLongLongValue] > 90 * 1024 * 1024) continue;
            NSData *data = [NSData dataWithContentsOfFile:p
                             options:NSDataReadingMappedIfSafe error:nil];
            if (!data.length) continue;
            scanned += data.length;
            const unsigned char *b = (const unsigned char *)data.bytes;
            NSUInteger start = 0;
            for (NSUInteger i = 0; i <= data.length; i++) {
                unsigned char c = (i < data.length) ? b[i] : 0;
                BOOL ok = (c >= 32 && c < 127);
                if (ok && i < data.length) continue;
                NSUInteger len = i - start;
                if (len >= 8 && len <= 180) {
                    NSString *s = [[NSString alloc] initWithBytes:b + start length:len
                                    encoding:NSASCIIStringEncoding];
                    NSString *l = [s lowercaseString];
                    BOOL custom = ([l rangeOfString:@"://"].location != NSNotFound &&
                                   ![l hasPrefix:@"http"] && ![l hasPrefix:@"file"] &&
                                   ![l hasPrefix:@"data"] && ![l hasPrefix:@"ftp"]);
                    BOOL scanish = ([l rangeOfString:@"scan"].location != NSNotFound ||
                                    [l rangeOfString:@"qrcode"].location != NSNotFound ||
                                    [l rangeOfString:@"qr_"].location != NSNotFound ||
                                    [l rangeOfString:@"saoma"].location != NSNotFound ||
                                    [l rangeOfString:@"pickup"].location != NSNotFound ||
                                    [l rangeOfString:@"take"].location != NSNotFound);
                    if (s && (custom || (scanish && [l rangeOfString:@" "].location == NSNotFound)))
                        [hits addObject:s];
                }
                start = i + 1;
            }
        }
        NSArray *sorted = [[hits allObjects] sortedArrayUsingSelector:@selector(compare:)];
        [out appendFormat:@"\n【%@】%@\n扫描 %lu 个文件 / %lu 字节，命中 %lu 条：\n",
            bid, app, (unsigned long)files.count, (unsigned long)scanned,
            (unsigned long)sorted.count];
        NSUInteger n = 0;
        for (NSString *h in sorted) {
            if (n++ >= 180) break;
            [out appendFormat:@"  %@\n", h];
        }
    }
    return out;
}

/// __FS__：一次性回答「dylib 到底在不在、有没有被加载、探针日志有没有落盘」
static NSString *QKMProbeFSReport(void) {
    NSMutableString *s = [NSMutableString string];
    NSFileManager *fm = [NSFileManager defaultManager];
    [s appendFormat:@"版本=%@ · 进程=%@ · uid=%d\n", QKMVersionString,
        [[NSBundle mainBundle] bundleIdentifier] ?: @"?", (int)getuid()];

    [s appendString:@"\n【当前进程已加载的本插件镜像】\n"];
    uint32_t n = _dyld_image_count();
    BOOL found = NO;
    for (uint32_t i = 0; i < n; i++) {
        const char *p = _dyld_get_image_name(i);
        if (!p) continue;
        NSString *name = [NSString stringWithUTF8String:p] ?: @"";
        if ([name rangeOfString:@"QujianKuaiMa"].location != NSNotFound ||
            [name rangeOfString:@"QKMProbe"].location != NSNotFound) {
            [s appendFormat:@"  ✓ %@\n", name]; found = YES;
        }
    }
    if (!found) [s appendString:@"  （无）\n"];

    NSString *dl = @"/var/jb/Library/MobileSubstrate/DynamicLibraries";
    [s appendFormat:@"\n【%@】\n", dl];
    NSArray *list = [fm contentsOfDirectoryAtPath:dl error:nil];
    if (!list.count) [s appendString:@"  （目录读不到 / 不存在）\n"];
    for (NSString *f in list ?: @[]) {
        NSDictionary *a = [fm attributesOfItemAtPath:[dl stringByAppendingPathComponent:f] error:nil];
        [s appendFormat:@"  %@  %@ bytes\n", f, a[NSFileSize] ?: @"?"];
    }
    NSDictionary *fp = [NSDictionary dictionaryWithContentsOfFile:
                        [dl stringByAppendingPathComponent:@"QujianKuaiMa.plist"]];
    [s appendFormat:@"  主 tweak Filter = %@\n", fp[@"Filter"] ?: @"（读不到）"];

    [s appendString:@"\n【菜鸟 / 丰巢数据容器】\n"];
    NSDictionary *cs = QKMProbeContainers();
    for (NSString *bid in QKMProbeTargets()) {
        NSString *root = cs[bid];
        if (!root) { [s appendFormat:@"  %@ → 未找到容器\n", bid]; continue; }
        // 3.5.5：3.5.x 的探针写 hive_boot.txt / act.log，qkm_probe.log 是 3.4 时代的老文件名，
        // 拿它判断注入状态会把「已注入」误报成「没注入」。
        NSString *base = [root stringByAppendingPathComponent:@"Library/Caches/qkm_probe"];
        NSMutableArray *hits = [NSMutableArray array];
        for (NSString *n in @[@"hive_boot.txt", @"act.log", @"hive_ui.txt",
                              @"locker_detail.plist", @"scan_probe.txt"]) {
            NSDictionary *a = [fm attributesOfItemAtPath:
                               [base stringByAppendingPathComponent:n] error:nil];
            if (a) [hits addObject:[NSString stringWithFormat:@"%@(%@B)", n, a[NSFileSize] ?: @"?"]];
        }
        [s appendFormat:@"  %@ → %@\n    探针文件：%@\n", bid, root,
            hits.count ? [hits componentsJoinedByString:@" "] : @"无 ✗ 探针没进这个进程"];
    }
    NSString *deep = [[QKMConfig statusDir] stringByAppendingPathComponent:@"deeplink.log"];
    NSDictionary *da = [fm attributesOfItemAtPath:deep error:nil];
    [s appendFormat:@"\n【deeplink.log】%@ (%@ bytes)\n", da ? @"存在" : @"不存在",
        da[NSFileSize] ?: @"-"];
    [s appendString:@"\n提示：菜鸟 / 丰巢改完代码后必须先杀进程再打开，新 dylib 才会加载。\n"];
    return s;
}

static void QKMProbeSignal(CFNotificationCenterRef center, void *observer,
                           CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    // Darwin 回调不在主线程，文件 I/O 一律丢回主队列，2 秒节流防止刷屏
    static NSDate *last = nil;
    NSDate *now = [NSDate date];
    if (last && [now timeIntervalSinceDate:last] < 2) return;
    last = now;
    dispatch_async(dispatch_get_main_queue(), ^{ QKMProbeScanContainers(); });
}

static void QKMPollCommandFile(void) {
    if (_bail) return;
    NSString *p = QKMCmdPath();
    NSString *text = [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:nil];
    if (!text.length) return;

    // 3.4.6 真机验证修复：AFC 写文件不是原子操作，SpringBoard 可能恰好读到写了一半的
    // cmd.txt，把「取件码8-3-2015」读成「取件码8-3-2」并入库（真机模拟短信复现过：
    // 8-3-2 / 2-3-0502 / 77319876 都是这么来的）。
    // 新指令统一以 __EOF__ 收尾；没有收尾标记时先「不删、不处理」，等下一轮读完整。
    // 兼容旧工具：如果连续两轮读到的内容完全一致，也认为写入已结束。
    static NSString *pendingPartial = nil;
    BOOL complete = [text hasSuffix:@"__EOF__"];
    if (!complete) {
        if (pendingPartial && [pendingPartial isEqualToString:text]) complete = YES;
        else { pendingPartial = [text copy]; return; }
    }
    pendingPartial = nil;
    if ([text hasSuffix:@"__EOF__"])
        text = [text substringToIndex:text.length - @"__EOF__".length];
    text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    [[NSFileManager defaultManager] removeItemAtPath:p error:nil];
    if (!text.length) return;

    // ① 状态查询：注入、钩子、本机记录数、偏好开关
    if ([text hasPrefix:@"__STATUS__"]) {
        NSArray *recs = [[QKMStore shared] records];
        NSMutableString *s = [NSMutableString string];
        [s appendFormat:@"版本=%@\n注入=%@\n启动完成=%@\n安全模式=%@\n进程 uid=%d\n",
            QKMVersionString,
            [QKMConfig injectionDetected] ? @"是" : @"否", _booted ? @"是" : @"否",
            _bail ? @"是" : @"否", (int)getuid()];
        [s appendFormat:@"钩子数=%d\n通知到达累计=%lu\n本机记录=%lu 待取=%lu\n",
            _qkmCount, (unsigned long)_seenBulletins, (unsigned long)recs.count,
            (unsigned long)[[QKMStore shared] pendingCount]];
        [s appendFormat:@"总开关=%d 自动抓码=%d 悬浮球=%d 横幅=%d\n",
            [QKMConfig masterEnabled], [QKMConfig autoCapture],
            [QKMConfig bubbleEnabled], [QKMConfig bannerEnabled]];
        [s appendFormat:@"主题=%ld 液态=%d(浮=%d App=%d) 竖条=%d(边=%ld 色=%ld) 排序=%d\n",
            (long)[QKMConfig themeMode], [QKMConfig liquidEnabled],
            [QKMConfig liquidFloat], [QKMConfig liquidApp],
            [QKMConfig dockEnabled], (long)[QKMConfig dockSide],
            (long)[QKMConfig dockNeon], [QKMConfig sortMode]];
        [s appendFormat:@"身份码 %lu / 查件 %lu / 扫码 %lu（已过滤关闭的入口）\n",
            (unsigned long)[[QKMConfig entriesForGroup:@"identity"] count],
            (unsigned long)[[QKMConfig entriesForGroup:@"query"] count],
            (unsigned long)[[QKMConfig entriesForGroup:@"scan"] count]];
        [s appendFormat:@"数据文件=%@\n", [[QKMStore shared] filePath]];
        [s appendFormat:@"在途=%lu 单 · 总开关=%d · 自动拉取=%d\n",
            (unsigned long)[QKMTransit items].count,
            [QKMTransit enabled], [QKMTransit autoPullEnabled]];
        for (NSDictionary *t in [QKMTransit items]) {
            [s appendFormat:@"  [在途] %@ · %@ · %@ · 来源=%@\n",
                t[QKMTransitKeyNum] ?: @"?", t[QKMTransitKeyComName] ?: @"?",
                t[QKMTransitKeyStateText] ?: @"?", t[QKMTransitKeyFrom] ?: @"?"];
        }
        for (NSDictionary *r in recs) {
            [s appendFormat:@"  [%@] %@ · %@ · %@ · done=%d\n",
                r[QKMKeySource] ?: @"?", r[QKMKeyCode] ?: @"?",
                r[QKMKeyStation] ?: @"?", r[QKMKeyCategory] ?: @"?",
                [r[QKMKeyDone] boolValue]];
        }
        QKMWriteResult(s);
        [QKMConfig writeStatus:@"USB 调试指令：状态查询已回写"];
        return;
    }

    // ② 重新枚举 BBServer 并写日志
    if ([text hasPrefix:@"__BBDUMP__"]) {
        if (_qkmCount == 0) QKMWriteResult(QKMSwizzleBBServer());
        else QKMWriteResult([NSString stringWithFormat:@"已安装 %d 个钩子，详见 status.txt", _qkmCount]);
        [QKMConfig writeStatus:@"USB 调试指令：BBServer 方法清单已回写"];
        return;
    }

    // ③ 自安装：Mac 推好 deb 后写 __INSTALL__[可选 deb 绝对路径]，全程不需要 SSH
    if ([text hasPrefix:@"__INSTALL__"]) {
        NSString *arg = [text substringFromIndex:@"__INSTALL__".length];
        arg = [arg stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *deb = arg.length ? arg : QKMDefaultDebPath();
        NSString *out = QKMRunSelfInstall(deb);
        QKMWriteResult(out);
        [QKMConfig writeStatus:[NSString stringWithFormat:@"USB 自安装指令：%@", deb]];
        return;
    }

    // ③.5 枚举设备上相关 App 的真实 URL Scheme（调试「扫码」深链用）
    if ([text hasPrefix:@"__SCHEMES__"]) {
        QKMWriteResult(QKMDumpSchemes());
        [QKMConfig writeStatus:@"USB 调试指令：已回写各 App 的 URL Scheme 清单"];
        return;
    }

    // ③.5a 真机深链调试：让 SpringBoard 打开任意 URL，回写 canOpenURL 与实际动作。
    //      用来逐条验证菜鸟 / 丰巢的扫码候选路径到底会不会进扫码页。
    if ([text hasPrefix:@"__OPENURL__"]) {
        NSString *u = [[text substringFromIndex:@"__OPENURL__".length]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSURL *url = u.length ? [NSURL URLWithString:u] : nil;
        BOOL can = url ? [[UIApplication sharedApplication] canOpenURL:url] : NO;
        NSString *how = @"未发起（URL 无效或 scheme 不可用）";
        if (can && url) {
            @try {
                [[UIApplication sharedApplication] openURL:url options:@{}
                                        completionHandler:^(BOOL ok) {
                    QKMProbeLog([NSString stringWithFormat:@"openURL 回调 %@ → %@",
                                 u, ok ? @"成功" : @"失败"]);
                }];
                how = @"UIApplication openURL 已发起";
            } @catch (NSException *e) {
                how = [NSString stringWithFormat:@"UIApplication 异常：%@", e.reason];
                @try {
                    Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
                    id ws = [wsCls performSelector:NSSelectorFromString(@"defaultWorkspace")];
                    SEL op = NSSelectorFromString(@"openURL:");
                    if ([ws respondsToSelector:op]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                        [ws performSelector:op withObject:url];
#pragma clang diagnostic pop
                        how = @"LSApplicationWorkspace openURL 已发起";
                    }
                } @catch (__unused NSException *e2) {}
            }
        }
        QKMProbeLog([NSString stringWithFormat:@"__OPENURL__ %@ | can=%d | %@", u, can, how]);
        QKMWriteResult([NSString stringWithFormat:@"URL=%@\ncanOpenURL=%@\n动作=%@",
                        u, can ? @"YES" : @"NO", how]);
        [QKMConfig writeStatus:[NSString stringWithFormat:@"USB 调试指令：打开 URL %@", u]];
        return;
    }

    // ③.5b 先扫一遍两个 App 的沙盒日志，再读回汇总后的 deeplink.log
    if ([text hasPrefix:@"__PROBELOG__"]) {
        NSInteger n = QKMProbeScanContainers();
        NSString *p = [[QKMConfig statusDir] stringByAppendingPathComponent:@"deeplink.log"];
        NSString *s = [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:nil]
                      ?: @"（还没有探针日志。请先从后台杀掉菜鸟 / 丰巢，重新打开点一次「扫一扫」）";
        if (s.length > 200000) s = [s substringFromIndex:s.length - 200000];
        QKMWriteResult([NSString stringWithFormat:@"本次从容器新收录 %ld 行\n\n%@", (long)n, s]);
        return;
    }

    // ③.5b2 文件系统体检：探针 dylib 在不在、有没有被加载、沙盒日志有没有落盘
    if ([text hasPrefix:@"__FS__"]) {
        QKMProbeScanContainers();
        QKMWriteResult(QKMProbeFSReport());
        return;
    }

    // ③.5b3 只扫描并汇报新增行数
    if ([text hasPrefix:@"__PROBESCAN__"]) {
        NSInteger n = QKMProbeScanContainers();
        QKMWriteResult([NSString stringWithFormat:@"容器扫描完成 · 新收录 %ld 行\n\n%@",
                        (long)n, QKMProbeFSReport()]);
        return;
    }

    // ③.5b4 不依赖注入的兜底：从 App 二进制 / 资源里直接捞自定义 scheme 路由
    if ([text hasPrefix:@"__SCANURL__"]) {
        QKMWriteResult(@"正在扫描 App 包内的 URL 字符串，约 10~30 秒后结果会覆盖本文件…");
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
            @autoreleasepool { QKMWriteResult(QKMScanURLStrings()); }
        });
        return;
    }

    // ③.5d 清理在途里的模拟单号（只删参数里列出的，不动手动添加的真实单）
    if ([text hasPrefix:@"__DELTRANSIT__"]) {
        NSString *arg = [[text substringFromIndex:@"__DELTRANSIT__".length]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableArray *done = [NSMutableArray array];
        for (NSString *num in [arg componentsSeparatedByCharactersInSet:
             [NSCharacterSet characterSetWithCharactersInString:@",，、 \n\t"]]) {
            if (!num.length) continue;
            [QKMTransit removeWaybill:num];
            [done addObject:num];
        }
        QKMWriteResult([NSString stringWithFormat:@"在途清理完成：移除 %lu 个单号（%@），剩余 %lu 单",
            (unsigned long)done.count, [done componentsJoinedByString:@", "],
            (unsigned long)[QKMTransit items].count]);
        return;
    }

    // ③.5c 按码精确清理（模拟短信验证后把测试记录删掉，不动真实记录）
    if ([text hasPrefix:@"__DELLIST__"]) {
        NSString *arg = [[text substringFromIndex:@"__DELLIST__".length]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableSet *want = [NSMutableSet set];
        for (NSString *c in [arg componentsSeparatedByCharactersInSet:
             [NSCharacterSet characterSetWithCharactersInString:@",，、 \n\t"]]) {
            NSString *u = [c uppercaseString];
            if (u.length) [want addObject:u];
        }
        NSInteger n = 0;
        for (NSDictionary *r in [[QKMStore shared] records]) {
            NSString *code = [(r[QKMKeyCode] ?: @"") uppercaseString];
            NSString *rid = r[QKMKeyID];
            if (rid.length && [want containsObject:code]) {
                [[QKMStore shared] removeID:rid];
                n++;
            }
        }
        [[QKMStore shared] reload];
        QKMWriteResult([NSString stringWithFormat:@"按码清理完成：删除 %ld 条，剩余 %lu 条",
            (long)n, (unsigned long)[[QKMStore shared] records].count]);
        return;
    }

    // ③.6 热更新：加载 /var/mobile/... 下的 QKMExt.dylib（mobile 可写目录，不需要 root）
    if ([text hasPrefix:@"__EXTL__"]) {
        QKMLoadExtension(YES);
        return;
    }

    // ③.7 重启 SpringBoard，让新 dylib 生效（自己杀自己，不需要 root）
    if ([text hasPrefix:@"__RELOAD__"]) {
        QKMWriteResult(@"收到重启指令：1 秒后重启 SpringBoard");
        [QKMConfig writeStatus:@"USB 调试指令：重启 SpringBoard 以加载新代码"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            kill(getpid(), SIGKILL);
        });
        return;
    }

    // ③.8 在途扫描诊断（3.4.4）：每个 App 容器能不能读、抓到几个候选，一次回写
    if ([text hasPrefix:@"__PULL__"]) {
        QKMWriteResult([QKMTransit diagnosePull]);
        [QKMConfig writeStatus:@"USB 调试指令：已回写在途扫描报告"];
        return;
    }

    // ③.9 强制扫一次并把入库结果回写（跳过 10 分钟节流）
    if ([text hasPrefix:@"__PULLNOW__"]) {
        [QKMConfig writeStatus:@"USB 调试指令：开始强制拉取 App 单号"];
        [QKMTransit pullNow:^(NSInteger added) {
            NSMutableString *s = [NSMutableString string];
            [s appendFormat:@"强制拉取完成 · 新增 %ld 单\n\n", (long)added];
            for (NSDictionary *it in [QKMTransit items]) {
                [s appendFormat:@"%@ · %@ · %@ · 来源=%@ · %@\n",
                    it[QKMTransitKeyNum] ?: @"?", it[QKMTransitKeyComName] ?: @"?",
                    it[QKMTransitKeyStateText] ?: @"?",
                    it[QKMTransitKeyFrom] ?: @"?", it[QKMTransitKeyLatest] ?: @""];
            }
            QKMWriteResult(s);
        }];
        return;
    }

    // ③.85 跨进程无障碍通道（3.5.6）—— 菜鸟注入不进去时的替代方案
    //   __AX__ cn dump             → 把菜鸟整棵无障碍树写出来（含屏幕坐标）
    //   __AX__ cn dump 扫           → 只列名字里含「扫」的元素
    //   __AX__ cn tap 扫一扫        → 在菜鸟里按无障碍名点一下
    //   __AX__ hv dump             → 同上，用在丰巢上对照
    if ([text hasPrefix:@"__AX__"]) {
        NSString *arg = [[text substringFromIndex:@"__AX__".length]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableArray<NSString *> *tok = [NSMutableArray array];
        for (NSString *p in [arg componentsSeparatedByCharactersInSet:
                             [NSCharacterSet whitespaceCharacterSet]])
            if (p.length) [tok addObject:p];
        NSString *who  = tok.count > 0 ? tok[0] : @"cn";
        NSString *act  = tok.count > 1 ? tok[1] : @"dump";
        NSMutableArray *rest = [tok mutableCopy];
        if (rest.count) [rest removeObjectAtIndex:0];
        if (rest.count) [rest removeObjectAtIndex:0];
        NSString *kw = [rest componentsJoinedByString:@" "];
        NSString *proc = [who isEqualToString:@"hv"] ? @"HiveConsumer" : @"Cainiao4iPhone";

        NSString *out = [act isEqualToString:@"tap"] ? QKMAXTap(proc, kw)
                                                     : QKMAXDump(proc, kw);
        QKMWriteResult(out);
        [QKMConfig writeStatus:[NSString stringWithFormat:@"无障碍调试：%@ %@", act, proc]];
        return;
    }

    // ③.87 合成触摸（3.5.6）
    //   __TAP__ 398 66          → 在屏幕坐标 (398,66) 点一下
    //   __TAP__ cn              → 点菜鸟右上角的扫码图标（预设坐标）
    if ([text hasPrefix:@"__TAP__"]) {
        NSString *arg = [[text substringFromIndex:@"__TAP__".length]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        double x = -1, y = -1;
        if ([arg isEqualToString:@"cn"] || !arg.length) {
            CGRect sb = [UIScreen mainScreen].bounds;
            x = CGRectGetWidth(sb) - 34;   // 右上角图标：离右边约 34pt
            y = 62;
        } else {
            NSArray *p = [arg componentsSeparatedByCharactersInSet:
                          [NSCharacterSet whitespaceCharacterSet]];
            NSMutableArray *v = [NSMutableArray array];
            for (NSString *s in p) if (s.length) [v addObject:s];
            if (v.count >= 2) { x = [v[0] doubleValue]; y = [v[1] doubleValue]; }
        }
        if (x < 0 || y < 0) {
            QKMWriteResult(@"坐标无效：__TAP__ x y 或 __TAP__ cn");
            return;
        }
        BOOL ok = QKMHIDTapXY(x, y);
        QKMWriteResult([NSString stringWithFormat:@"合成点击 %@ (%.0f, %.0f)%@",
                        ok ? @"已发送" : @"失败", x, y,
                        ok ? @"" : @"（拿不到 IOHID 符号）"]);
        [QKMConfig writeStatus:[NSString stringWithFormat:@"合成点击 (%.0f,%.0f)", x, y]];
        return;
    }

    if ([text hasPrefix:@"__TAPTEST__"]) {
        NSString *arg = [[text substringFromIndex:@"__TAPTEST__".length]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        double x = CGRectGetWidth([UIScreen mainScreen].bounds) - 30, y = 80;
        if (![arg isEqualToString:@"cn"] && arg.length) {
            NSArray *p = [arg componentsSeparatedByCharactersInSet:
                          [NSCharacterSet whitespaceCharacterSet]];
            NSMutableArray *v = [NSMutableArray array];
            for (NSString *s in p) if (s.length) [v addObject:s];
            if (v.count >= 2) { x = [v[0] doubleValue]; y = [v[1] doubleValue]; }
        }
        QKMWriteResult([NSString stringWithFormat:@"合成点击三连试 (%.0f, %.0f)%@",
                        x, y, QKMHIDTapTest(x, y)]);
        return;
    }

    // ③.9 菜鸟联调通道（3.5.5）
    //   __CN__ kill     → 杀掉菜鸟进程（换 dylib 后必须重起才加载新代码）
    //   __CN__ open     → 拉起菜鸟，再回写探针状态
    //   __CN__ collect  → 只读菜鸟容器里的探针文件
    //   __CN__ probe    → 摸底：列出带「扫」的控件（不点）
    //   __CN__ scan     → 找扫一扫入口并点进去，用相机层验收
    //   其余字符串一律当成探针动作名发给菜鸟进程
    if ([text hasPrefix:@"__CN__"]) {
        NSString *arg = [[text substringFromIndex:@"__CN__".length]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!arg.length) arg = @"collect";
        NSString *cnBid = @"com.cainiao.cnwireless";

        if ([arg isEqualToString:@"kill"]) {
            NSString *out = QKMKillApp(cnBid);
            QKMWriteResult(out);
            [QKMConfig writeStatus:[NSString stringWithFormat:@"菜鸟联调：%@", out]];
            return;
        }
        if ([arg isEqualToString:@"open"]) {
            BOOL ok = [QKMConfig openAppWithBundleID:cnBid];
            QKMProbeLog([NSString stringWithFormat:@"__CN__ open → %@", ok ? @"已发起" : @"失败"]);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                QKMWriteResult([NSString stringWithFormat:@"拉起菜鸟=%@\n%@",
                    ok ? @"已发起" : @"失败", QKMProbeSnapshot(cnBid)]);
            });
            return;
        }
        if ([arg isEqualToString:@"collect"]) {
            QKMWriteResult(QKMProbeSnapshot(cnBid));
            return;
        }
        NSString *nm = [@"com.assitdev.qkm.act." stringByAppendingString:arg];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)nm, NULL, NULL, true);
        [QKMConfig writeStatus:[NSString stringWithFormat:@"菜鸟探针动作：%@", arg]];
        // scan 要等点击 + 1.6s 验收，多留点时间
        NSTimeInterval wait = ([arg isEqualToString:@"scan"] ||
                               [arg isEqualToString:@"probe"]) ? 3.6 : 2.2;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            QKMWriteResult(QKMProbeSnapshot(cnBid));
        });
        return;
    }

    // ③.95 丰巢取件信息联调通道（3.5.2）
    //   __HV__ open        → 打开丰巢，再把探针状态回写（看有没有注入）
    //   __HV__ dump        → 让丰巢里的探针 dump 当前界面文字，回写
    //   __HV__ orders/pickup/first/back/detail/scanall → 走到订单详情并取数
    //   __HV__ collect     → 只读容器里最新的探针文件
    if ([text hasPrefix:@"__HV__"]) {
        NSString *arg = [[text substringFromIndex:@"__HV__".length]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!arg.length) arg = @"collect";
        if ([arg isEqualToString:@"open"]) {
            NSURL *u = [NSURL URLWithString:@"hiveconsumer://"];
            [[UIApplication sharedApplication] openURL:u options:@{}
                                    completionHandler:^(BOOL ok) {
                QKMProbeLog([NSString stringWithFormat:@"打开丰巢 → %@", ok ? @"成功" : @"失败"]);
            }];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ QKMWriteResult(QKMHiveSnapshot()); });
            return;
        }
        if ([arg isEqualToString:@"collect"]) {
            QKMWriteResult(QKMHiveSnapshot());
            return;
        }
        if ([arg isEqualToString:@"auto"]) {
            QKMHiveHarvest();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(24.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ QKMWriteResult(QKMHiveSnapshot()); });
            return;
        }
        NSString *nm = [@"com.assitdev.qkm.act." stringByAppendingString:arg];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)nm, NULL, NULL, true);
        [QKMConfig writeStatus:[NSString stringWithFormat:@"探针动作：%@", arg]];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ QKMWriteResult(QKMHiveSnapshot()); });
        return;
    }

    // ③.96 抖音在途信息联调通道（3.5.6）
    //   __DY__ open   → 拉起抖音极速版，1.6s 后抓一次当前页面
    //   __DY__ dump   → 只抓（抖音已在前台时用）
    //   __DY__ status → 回写探针文件快照（看注入有没有成功）
    //   __DY__ kill   → 杀掉抖音进程（换 dylib 后必须重起）
    if ([text hasPrefix:@"__DY__"]) {
        NSString *arg = [[text substringFromIndex:@"__DY__".length]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!arg.length) arg = @"status";
        NSString *bid = QKMDYBid();
        if ([arg isEqualToString:@"kill"]) {
            NSString *out = QKMKillApp(bid);
            QKMWriteResult(out);
            [QKMConfig writeStatus:[NSString stringWithFormat:@"抖音联调：%@", out]];
            return;
        }
        if ([arg isEqualToString:@"status"]) {
            QKMWriteResult(QKMProbeSnapshot(bid));
            return;
        }
        if ([arg hasPrefix:@"tap "]) {
            NSString *kw = [[arg substringFromIndex:4]
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (!QKMProbeWrite(bid, @"dy_cmd.txt", kw)) {
                QKMWriteResult(@"抖音容器没找到，写不进指令");
                return;
            }
            NSString *nm = @"com.assitdev.qkm.act.dytap";
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                (__bridge CFStringRef)nm, NULL, NULL, true);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                QKMWriteResult(QKMDouyinBundleText());
            });
            return;
        }
        if ([arg isEqualToString:@"open"]) {
            BOOL ok = [QKMConfig openAppWithBundleID:bid];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.2 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ QKMDouyinCapture(); });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.4 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                QKMWriteResult([NSString stringWithFormat:@"拉起抖音=%@\n%@",
                    ok ? @"已发起" : @"失败", QKMDouyinBundleText()]);
            });
            return;
        }
        QKMDouyinCapture();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.4 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            QKMWriteResult(QKMDouyinBundleText());
        });
        return;
    }

    // ④ 模拟一条真实通知，走完整「钩子 → 后台取串 → 主线程解析 → plist → Darwin 通知」链路
    if ([text hasPrefix:@"__NOTIFY__"]) {        NSString *body = [text substringFromIndex:@"__NOTIFY__".length];
        body = [body stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        // 3.4.9：标题不能写「取件通知」——它会给正文凭空注入取件语境词，
        // 让误报文本在调试通道里被误收，真机验证结果失真。改用中性标题。
        NSDictionary *fake = @{ @"title": @"USB调试", @"message": body,
                                @"sectionID": @"com.apple.MobileSMS" };
        NSInteger before = (NSInteger)[[QKMStore shared] records].count;
        QKMExtractAndParse(fake, YES);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            NSArray *recs = [[QKMStore shared] records];
            NSInteger added = (NSInteger)recs.count - before;
            NSMutableString *s = [NSMutableString string];
            [s appendFormat:@"模拟通知：走完整抓码链路\n原文=%@\n新增=%ld\n本机记录=%lu 待取=%lu\n",
                body, (long)added, (unsigned long)recs.count,
                (unsigned long)[[QKMStore shared] pendingCount]];
            for (NSDictionary *r in recs) {
                [s appendFormat:@"  %@ · %@ · %@\n", r[QKMKeyCode] ?: @"?",
                    r[QKMKeyStation] ?: @"?", r[QKMKeySource] ?: @"?"];
            }
            QKMWriteResult(s);
        });
        [QKMConfig writeStatus:@"USB 调试指令：模拟通知已投递到抓码链路"];
        return;
    }

    // ⑤ 默认：把整段短信当一条通知文本解析入库（原有行为）
    NSArray *codes = [QKMParser codesFromText:text];
    NSInteger n = [[QKMStore shared] ingestText:text section:@"com.apple.MobileSMS"
                                          source:@"USB调试" force:YES];
    NSString *station = [QKMParser stationFromText:text section:@""];
    NSString *category = [QKMParser categoryFromText:text section:@""];
    NSString *out = [NSString stringWithFormat:
        @"原文长度=%lu\n识别码=%@\n归类=%@ (%@)\n新增条数=%ld\n本机待取=%lu\n数据文件=%@\n",
        (unsigned long)text.length, [codes componentsJoinedByString:@", "], station, category,
        (long)n, (unsigned long)[[QKMStore shared] pendingCount], [[QKMStore shared] filePath]];
    QKMWriteResult(out);
    [QKMConfig writeStatus:[NSString stringWithFormat:@"USB 调试指令：新增 %ld 条 · %@",
        (long)n, [codes componentsJoinedByString:@", "]]];
    QKMHandleNewCodes(NO);   // 下面自己弹横幅，避免重复
    if (codes.firstObject) [[QKMPanel shared] showBannerForCode:codes.firstObject station:station];
}

#pragma mark - 生命周期

static void QKMBootstrap(void) {
    if (_booted) return;
    _booted = YES;
    @autoreleasepool {
        [QKMConfig writeStatus:[NSString stringWithFormat:
            @"=== %@ bootstrap 开始（SpringBoard 已就绪） ===", QKMVersionString]];

        if ([QKMConfig safeMode]) {
            _bail = YES;
            [QKMConfig writeStatus:@"★ 安全模式：检测到 safe.txt，本次不挂悬浮球/不装钩子（桌面可正常启动）"];
            return;
        }
        if ([QKMConfig noteBootAndShouldBail]) {
            _bail = YES;
            return;
        }

        [QKMConfig markInjected];
        _lastPending = [[QKMStore shared] pendingCount];

        QKMLoadExtension(NO);   // 有热更新扩展就先加载，后面 UI 直接用它注入的实现

        dispatch_async(dispatch_get_main_queue(), ^{
            [[QKMOverlay shared] mount];
            [[QKMBubble shared] mount];
            [[QKMOverlay shared] startMonitoring];
            [QKMConfig noteBootSuccess];
            [QKMConfig writeStatus:[NSString stringWithFormat:
                @"%@ UI 就绪 · 悬浮球已挂载 · 看门狗计数已清零", QKMVersionString]];
        });

        // 抓码钩子晚 3 秒，避开启动期通知风暴
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ QKMSwizzleBBServer(); });

        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
            queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
                if (_bail) return;
                [[QKMOverlay shared] refresh];
                [[QKMBubble shared] refresh];
            }];

        // 单一 8 秒定时器：窗口自检 + 钩子补装 + USB 调试指令轮询
        _timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                        dispatch_get_main_queue());
        dispatch_source_set_timer(_timer,
            dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)),
            8 * NSEC_PER_SEC, 2 * NSEC_PER_SEC);
        dispatch_source_set_event_handler(_timer, ^{
            if (_bail) return;
            [[QKMOverlay shared] refresh];
            if (_qkmCount == 0) QKMSwizzleBBServer();
            QKMPollCommandFile();
            // 3.4.7：每 24 秒把菜鸟 / 丰巢沙盒里的探针日志搬到 Mac 可读的 deeplink.log
            static int probeTick = 0;
            if (++probeTick % 3 == 0) QKMProbeScanContainers();

            // 3.4.4：每 5 分钟让在途模块自己扫一次 App 缓存（内部还有 10 分钟节流，
            // 没开「自动拉取」时直接返回，不会白跑磁盘）
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            if (now - _lastPullTick > 300) {
                _lastPullTick = now;
                [QKMTransit pullFromApps:^(NSInteger added) {
                    if (added > 0) {
                        [QKMConfig writeStatus:[NSString stringWithFormat:
                            @"在途：自动从 App 拉到 %ld 个运单号", (long)added]];
                    }
                }];
            }
        });
        dispatch_resume(_timer);

        [QKMConfig writeStatus:[NSString stringWithFormat:@"%@ bootstrap 完成 · 无同步阻塞、无窗口递归", QKMVersionString]];
    }
}

static void QKMLockerDetailArrived(CFNotificationCenterRef center, void *observer,
                                   CFStringRef name, const void *object,
                                   CFDictionaryRef userInfo) {
    if (!_booted || _bail) return;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:
        [QKMConfig.sharedDir stringByAppendingPathComponent:@"locker_detail.plist"]];
    if (![d isKindOfClass:[NSDictionary class]] || !d.count) {
        // 共享目录被沙盒拦住时，从丰巢容器里读
        NSString *root = QKMProbeContainers()[@"com.fcbox.hiveconsumer"];
        if (root) {
            NSString *p = [[[[root stringByAppendingPathComponent:@"Library"]
                              stringByAppendingPathComponent:@"Caches"]
                             stringByAppendingPathComponent:@"qkm_probe"]
                            stringByAppendingPathComponent:@"locker_detail.plist"];
            d = [NSDictionary dictionaryWithContentsOfFile:p];
        }
    }
    if (![d isKindOfClass:[NSDictionary class]] || !d.count) {
        [QKMConfig writeStatus:@"丰巢详情：收到通知但读不到文件"];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL changed = [[QKMStore shared] mergeLockerDetail:d];
        if (!changed) {
            [QKMConfig writeStatus:@"丰巢详情：没有可回填的卡片"];
            return;
        }
        [[QKMBubble shared] refresh];
        [[QKMPanel shared] refresh];
        NSDictionary *rec = nil;
        // 3.5.6：mergeLockerDetail 入库的运单号是去空格 + 大写后的标准形态，查找时对齐
        NSString *wb = [d[@"waybill"] isKindOfClass:[NSString class]]
            ? [[d[@"waybill"] stringByReplacingOccurrencesOfString:@" " withString:@""]
               uppercaseString] : @"";
        for (NSDictionary *r in [[QKMStore shared] records]) {
            if ((wb.length && [r[QKMKeyWaybill] isEqualToString:wb]) ||
                [r[QKMKeyLocker] isEqualToString:d[@"locker"] ?: @""]) { rec = r; break; }
        }
        if (rec) {
            [[QKMPanel shared] showBannerForCode:rec[QKMKeyCode] ?: @""
                                          station:rec[QKMKeyStation] ?: @"丰巢"];
        }
    });
}

static void QKMPrefsDidChange(CFNotificationCenterRef center, void *observer,
                              CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    if (!_booted || _bail) return;
    [QKMConfig reloadFromDisk];
    [QKMConfig writeStatus:[NSString stringWithFormat:
        @"偏好变更 · 总开关=%d 悬浮球=%d 抓码=%d 透明度=%.2f",
        [QKMConfig masterEnabled], [QKMConfig bubbleEnabled],
        [QKMConfig autoCapture], [QKMConfig bubbleOpacity]]];
    [[QKMBubble shared] refresh];
    // 3.5.0：App 设置页里的开关（液态 / 在途核心功能 / 入口显示…）要立刻反映到悬浮菜单。
    // 面板没展开时这个方法本身什么也不做。
    [[QKMPanel shared] rebuildKeepingTab];
}

static void QKMCodesDidChange(CFNotificationCenterRef center, void *observer,
                              CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    if (!_booted || _bail) return;
    QKMHandleNewCodes(NO);   // 本进程内的变更由操作方自己弹横幅
}

static void QKMForceMount(CFNotificationCenterRef center, void *observer,
                          CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    if (!_booted || _bail) return;
    [QKMConfig writeStatus:@"收到「重新挂载悬浮球」请求"];
    [[QKMOverlay shared] refresh];
    [[QKMBubble shared] mount];
}

__attribute__((constructor)) static void QKMInit(void) {
    // 3.4.7：主 tweak 也注入菜鸟 / 丰巢（这两个 App 的 filter 已加进 plist）。
    // 那两个进程里只跑 QKMAppProbeInit（JSON 观察 + 界面文字采集 + 按文字点击），
    // 绝不注册下面的偏好通知、绝不 bootstrap UI —— 否则会在菜鸟里挂出悬浮窗。
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    if (![bid isEqualToString:@"com.apple.springboard"]) {
        // 3.5.2：取件信息采集器（丰巢 / 菜鸟）
        // 3.5.6：抖音极速版也在名单里 —— 它没有 __RESTRICT 段，注入得进去，
        //        只读网页正文 / JSON，不碰它的业务方法，也不弹任何 UI。
        if ([bid isEqualToString:@"com.fcbox.hiveconsumer"] ||
            [bid isEqualToString:@"com.cainiao.wireless"] ||
            [bid isEqualToString:@"com.cainiao.cnwireless"] ||
            [bid caseInsensitiveCompare:@"com.ss.iphone.ugc.aweme.lite"] == NSOrderedSame ||
            [bid isEqualToString:@"com.ss.iphone.ugc.Aweme"]) {
            extern void QKMAppProbeInit(NSString *bundleID);
            QKMAppProbeInit(bid);
        }
        return;
    }

    // constructor 运行在 dyld 加载阶段，只允许纯 C 操作：
    // 注册 Darwin 通知 + 一次延迟调度。UIKit / NSUserDefaults / 文件 I/O 全部推迟。
    CFNotificationCenterRef nc = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(nc, NULL, QKMPrefsDidChange,
        (__bridge CFStringRef)QKMPrefsDarwinNotification, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(nc, NULL, QKMCodesDidChange,
        (__bridge CFStringRef)QKMCodesDarwinNotification, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(nc, NULL, QKMForceMount,
        (__bridge CFStringRef)QKMForceMountDarwinNotification, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(nc, NULL, QKMForceMount,
        (__bridge CFStringRef)QKMTestDarwinNotification, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    // 3.4.6 深链探针回传通道（name=NULL 观察全部 Darwin 通知，回调内过滤前缀）
    CFNotificationCenterAddObserver(nc, NULL, QKMProbeNotify, NULL, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    // 3.4.7 主通道：固定名字的「有日志」信号，Darwin center 只对具体名字可靠回调
    CFNotificationCenterAddObserver(nc, NULL, QKMProbeSignal,
        CFSTR("com.assitdev.qkmprobe.signal"), NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    // 3.5.2 丰巢订单详情回传通道
    CFNotificationCenterAddObserver(nc, NULL, QKMLockerDetailArrived,
        CFSTR("com.assitdev.qkm.lockerdetail"), NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    // 3.5.6 抖音在途信息：App → SpringBoard 的抓取请求
    CFNotificationCenterAddObserver(nc, NULL, QKMDYRequest,
        CFSTR("com.assitdev.qkm.req.dy"), NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(nc, NULL, QKMDYRequest,
        CFSTR("com.assitdev.qkm.req.dyopen"), NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ QKMBootstrap(); });
}
