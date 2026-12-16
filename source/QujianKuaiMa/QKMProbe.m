//
//  QKMProbe.m — 取件快码 Assit / Author: AssitDev
//
//  3.4.6 真机深链探针：只注入「菜鸟 / 丰巢」两个 App，记录它们内部真正用来
//  打开扫码页的 URL 与被 present 的页面类名。
//
//  菜鸟、丰巢都是 App Store 沙盒 App，写不到 /var/mobile/Media（Mac 的 AFC 只能读那里），
//  所以这里用 Darwin 通知把字符串回传给 SpringBoard，由 tweak 落到 deeplink.log：
//      通知名 = com.assitdev.qkmprobe.<bundle>.<tag>.<payload>
//  Darwin 通知不带 payload，因此把值编进通知名；只保留 ASCII 可见字符，最长 220 字节。
//  这是纯本地调试，不联网、不上传任何内容。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <CoreFoundation/CoreFoundation.h>

static NSString *const kQKMProbePrefix = @"com.assitdev.qkmprobe.";

#pragma mark - 通知名编码

static NSString *QKMFlat(NSString *s) {
    NSMutableString *out = [NSMutableString string];
    NSData *d = [(s ?: @"") dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    const unsigned char *p = (const unsigned char *)d.bytes;
    for (NSUInteger i = 0; i < d.length && out.length < 150; i++) {
        unsigned char c = p[i];
        if (c >= 32 && c < 127 && c != '|' && c != '.') [out appendFormat:@"%c", c];
        else [out appendString:@"_"];
    }
    return out;
}

/// 同一个值 8 秒内只发一次，避免 NSURL 高频调用把 SpringBoard 刷爆
static NSMutableDictionary<NSString *, NSDate *> *QKMLastSent(void) {
    static NSMutableDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [NSMutableDictionary dictionary]; });
    return d;
}

/// 3.4.7：主通道改成「先写进自己沙盒，再由 SpringBoard 扫描容器」。
/// 之前只靠把值编进 Darwin 通知名回传，SpringBoard 用 name=NULL 订阅全部通知，
/// 在 Darwin Notify Center 上并不能 reliably 收到（真机一条都没回传）。
/// 现在 App 侧一律落盘到 Caches/qkm_probe.log —— 这个路径 SpringBoard 读得到。
static NSString *QKMProbeFilePath(void) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory,
                         NSUserDomainMask, YES) firstObject] ?: @"/tmp";
    return [dir stringByAppendingPathComponent:@"qkm_probe.log"];
}

static void QKMProbeWriteLine(NSString *line) {
    @try {
        NSString *p = QKMProbeFilePath();
        NSFileManager *fm = [NSFileManager defaultManager];
        if (![fm fileExistsAtPath:p]) [fm createFileAtPath:p contents:nil attributes:nil];
        NSDictionary *attr = [fm attributesOfItemAtPath:p error:nil];
        if ([[attr objectForKey:NSFileSize] unsignedLongLongValue] > 512 * 1024)
            [[NSString string] writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
        if (fh) {
            [fh seekToEndOfFile];
            [fh writeData:[[line stringByAppendingString:@"\n"]
                           dataUsingEncoding:NSUTF8StringEncoding]];
            [fh closeFile];
        }
    } @catch (__unused NSException *e) {}
}

static void QKMSend(NSString *tag, NSString *value) {
    if (!value.length) return;
    @try {
        NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"?";
        NSString *key = [NSString stringWithFormat:@"%@|%@|%@", bid, tag, value];
        NSMutableDictionary *last = QKMLastSent();
        @synchronized (last) {
            NSDate *t = last[key];
            if (t && -[t timeIntervalSinceNow] < 8) return;
            [last setObject:[NSDate date] forKey:key];
            if (last.count > 400) [last removeAllObjects];
        }
        // ① 落盘（可靠主通道）
        QKMProbeWriteLine([NSString stringWithFormat:@"[%@] %@ | %@ | %@",
                           [NSDate date], bid, tag, value]);
        // ② 固定名字的「有新日志」信号 —— Darwin center 必须注册具体名字才会回调
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            CFSTR("com.assitdev.qkmprobe.signal"), NULL, NULL, YES);
        // ③ 兼容旧接收端：仍把值编进名字发一份
        NSString *name = [NSString stringWithFormat:@"%@%@.%@.%@", kQKMProbePrefix,
                          QKMFlat(bid), QKMFlat(tag), QKMFlat(value)];
        if (name.length > 220) name = [name substringToIndex:220];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)name, NULL, NULL, YES);
    } @catch (__unused NSException *e) {}
}

/// 只关心「自定义 scheme 的路由」与含扫码关键词的 URL，普通 https 请求不记
static BOOL QKMWorth(NSString *s) {
    NSString *l = [(s ?: @"") lowercaseString];
    if (!l.length) return NO;
    if ([l hasPrefix:@"cainiao://"] || [l hasPrefix:@"cainiao390://"] ||
        [l hasPrefix:@"hiveconsumer://"] || [l hasPrefix:@"fcapp://"] ||
        [l hasPrefix:@"com.fcbox.hiveconsumer://"] ||
        [l hasPrefix:@"guoguoextension://"] ||
        [l hasPrefix:@"tbopen"] || [l hasPrefix:@"alipay"]) return YES;
    if ([l hasPrefix:@"http"]) return NO;
    if ([l rangeOfString:@"scan"].location != NSNotFound ||
        [l rangeOfString:@"qrcode"].location != NSNotFound ||
        [l rangeOfString:@"qr_"].location != NSNotFound ||
        [l rangeOfString:@"saoma"].location != NSNotFound ||
        [l rangeOfString:@"take"].location != NSNotFound ||
        [l rangeOfString:@"pickup"].location != NSNotFound) return YES;
    return NO;
}

#pragma mark - NSURL 钩子（抓内部路由字符串）

@interface NSURL (QKMProbe)
+ (NSURL *)qkm_URLWithString:(NSString *)s;
@end

@implementation NSURL (QKMProbe)
+ (NSURL *)qkm_URLWithString:(NSString *)s {
    NSURL *u = [self qkm_URLWithString:s];   // 交换后这里就是原实现
    if (s && QKMWorth(s)) QKMSend(@"NSURL", s);
    return u;
}
@end

#pragma mark - UIApplication 钩子（抓跨 App / 内部 openURL）

@interface UIApplication (QKMProbe)
- (void)qkm_openURL:(NSURL *)url options:(NSDictionary *)opt completionHandler:(void (^)(BOOL))done;
- (BOOL)qkm_openURL:(NSURL *)url;
@end

@implementation UIApplication (QKMProbe)
- (void)qkm_openURL:(NSURL *)url options:(NSDictionary *)opt completionHandler:(void (^)(BOOL))done {
    QKMSend(@"openURL", url.absoluteString);
    [self qkm_openURL:url options:opt completionHandler:done];
}
- (BOOL)qkm_openURL:(NSURL *)url {
    QKMSend(@"openURL", url.absoluteString);
    return [self qkm_openURL:url];
}
@end

#pragma mark - UIViewController 钩子（确认最后落到哪个页面）

@interface UIViewController (QKMProbe)
- (void)qkm_presentViewController:(UIViewController *)vc animated:(BOOL)a completion:(void (^)(void))c;
@end

@implementation UIViewController (QKMProbe)
- (void)qkm_presentViewController:(UIViewController *)vc animated:(BOOL)a completion:(void (^)(void))c {
    NSString *cls = NSStringFromClass([vc class]) ?: @"?";
    QKMSend(@"presentVC", cls);
    [self qkm_presentViewController:vc animated:a completion:c];
}
@end

#pragma mark - 安装

static void QKMSwizzle(Class cls, SEL orig, SEL mine, BOOL meta) {
    @try {
        Class target = meta ? object_getClass(cls) : cls;
        Method a = class_getInstanceMethod(target, orig);
        Method b = class_getInstanceMethod(target, mine);
        if (!a || !b) return;
        method_exchangeImplementations(a, b);
    } @catch (__unused NSException *e) {}
}

__attribute__((constructor)) static void QKMProbeInit(void) {
    @autoreleasepool {
        NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
        BOOL wanted = [bid isEqualToString:@"com.cainiao.cnwireless"] ||
                      [bid isEqualToString:@"com.fcbox.hiveconsumer"] ||
                      [bid isEqualToString:@"com.cainiao.guoguo"];
        if (!wanted) return;
        // 留一条「探针已加载」的痕迹：哪怕后面 swizzle 失败，SpringBoard
        // 扫容器时也能一眼看出 dylib 到底有没有进这个进程。
        // 用主队列异步，避免在 dyld 的 constructor 锁里做 ObjC / 文件 I/O。
        dispatch_async(dispatch_get_main_queue(), ^{
            QKMSend(@"probe", [@"loaded:" stringByAppendingString:bid]);
        });
        // 延后到主队列，避开 dyld 加载阶段；UIKit 类此时已完全就绪
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            QKMSwizzle([NSURL class], @selector(URLWithString:), @selector(qkm_URLWithString:), YES);
            QKMSwizzle([UIApplication class],
                       @selector(openURL:options:completionHandler:),
                       @selector(qkm_openURL:options:completionHandler:), NO);
            QKMSwizzle([UIApplication class], @selector(openURL:), @selector(qkm_openURL:), NO);
            QKMSwizzle([UIViewController class],
                       @selector(presentViewController:animated:completion:),
                       @selector(qkm_presentViewController:animated:completion:), NO);
            QKMSend(@"probe", @"hooks_installed");
        });
    }
}
