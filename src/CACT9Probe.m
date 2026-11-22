//
//  CACT9Probe.m
//  CallAssistStatusBar v2
//
//  ★ v0.9.109：T9 拨号盘现场取证（临时诊断，只读）。
//
//  ── v0.9.108 为什么崩（真机：「输入一个数字就闪退」）──────────────────────────
//  上一版在 `-_updateName` 的**调用栈里**直接做全量快照：KVC 取所有 ivar、
//  再递归整棵视图树。`_updateName` 是文本变化驱动的，很可能被包在系统的
//  「改文本 → 重排 → 通知」链路中；在里面读视图树等于在布局过程中再碰布局，
//  是真机最容易炸的那类写法（而且它属于信号级崩溃，@try 抓不到，
//  所以 crash-MobilePhone.txt 里一个字都没有）。
//
//  这一版按「先证明，再取证」拆成三层，任何一层出问题都能从痕迹里点名：
//    ① 只留痕：`_updateName` 里只写 enter / exit 两行裸 fd 日志（不碰 ObjC）；
//    ② 挪出栈：真正的快照用 dispatch_after 推迟到 0.6s 后、主线程跑，
//       已不在系统回调栈里，此时布局早已稳定；
//    ③ 弱引用：延迟期间 VC 可能已经销毁，block 里只持 __weak，
//       取不到就直接放弃 —— 绝不对可能野掉的指针读 ivar。
//
//  另外把 KVC 换成 `object_getIvar`（纯内存读，不触发任何访问器 / Swift 属性
//  的副作用），视图用 `viewIfLoaded`（不会触发 loadView 重入），
//  并去掉 `-[UIButton titleForState:]`（它会触发按钮配置刷新）。
//

#import "CACT9Probe.h"
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <stdarg.h>
#include <stdio.h>

static const NSInteger kCACT9MaxDumps   = 4;     // 每次进程启动最多导 4 份
static const NSInteger kCACT9MaxNodes   = 300;   // 视图树节点上限
static const NSInteger kCACT9MaxDepth   = 24;
static const NSUInteger kCACT9MaxStrLen = 300;

static NSInteger gCACT9DumpCount = 0;
static BOOL      gCACT9Scheduled = NO;

#pragma mark - 裸 fd 留痕（不碰 ObjC，崩溃也能落地）

static char gCACT9TracePath[512];

static void CACT9Trace(const char *fmt, ...) {
    if (!gCACT9TracePath[0]) return;
    char buf[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);

    int fd = open(gCACT9TracePath, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return;
    write(fd, buf, strlen(buf));
    write(fd, "\n", 1);
    close(fd);
}

#pragma mark - 摘要

static NSString *CACT9Clip(NSString *s) {
    if (![s isKindOfClass:[NSString class]]) return @"";
    if (s.length <= kCACT9MaxStrLen) return s;
    return [[s substringToIndex:kCACT9MaxStrLen] stringByAppendingString:@"…"];
}

static NSString *CACT9Describe(id v) {
    if (!v || v == [NSNull null]) return @"nil";
    if ([v isKindOfClass:[NSString class]]) return [NSString stringWithFormat:@"\"%@\"", CACT9Clip((NSString *)v)];
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    if ([v isKindOfClass:[UIView class]]) {
        UIView *w = (UIView *)v;
        return [NSString stringWithFormat:@"<%@ %p frame=%.1f,%.1f,%.1f,%.1f>",
                NSStringFromClass([w class]), w,
                w.frame.origin.x, w.frame.origin.y, w.frame.size.width, w.frame.size.height];
    }
    if ([v isKindOfClass:[NSArray class]]) {
        NSArray *a = (NSArray *)v;
        NSMutableString *s = [NSMutableString stringWithFormat:@"(%lu)[", (unsigned long)a.count];
        NSUInteger n = MIN(a.count, (NSUInteger)5);
        for (NSUInteger i = 0; i < n; i++) {
            [s appendString:CACT9Describe(a[i])];
            if (i + 1 < n) [s appendString:@", "];
        }
        if (a.count > n) [s appendString:@"…"];
        [s appendString:@"]"];
        return s;
    }
    return [NSString stringWithFormat:@"<%@ %p>", NSStringFromClass([v class]), v];
}

#pragma mark - 视图树（只读，且只用 viewIfLoaded 拿到的那棵）

static NSMutableString *gCACT9Buf = nil;
static NSInteger gCACT9NodeCount = 0;

static void CACT9Line(NSString *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    if (!gCACT9Buf) gCACT9Buf = [NSMutableString string];
    [gCACT9Buf appendString:s];
    [gCACT9Buf appendString:@"\n"];
}

static void CACT9DumpView(UIView *v, NSInteger depth) {
    if (!v || depth > kCACT9MaxDepth || gCACT9NodeCount >= kCACT9MaxNodes) return;
    gCACT9NodeCount++;

    NSMutableString *pad = [NSMutableString string];
    for (NSInteger i = 0; i < depth; i++) [pad appendString:@"  "];

    NSMutableString *extra = [NSMutableString string];
    // ★ 只问「是不是 UILabel / UITextField」，并且只读 .text / .attributedText；
    //   不去碰 UIButton 的 titleForState:（会触发按钮配置刷新，属于布局副作用）。
    if ([v isKindOfClass:[UILabel class]]) {
        UILabel *l = (UILabel *)v;
        if (l.text.length) [extra appendFormat:@" text=\"%@\"", CACT9Clip(l.text)];
        if (l.attributedText.length) [extra appendFormat:@" attr=\"%@\"", CACT9Clip(l.attributedText.string)];
        [extra appendFormat:@" font=%.1f", l.font.pointSize];
    } else if ([v isKindOfClass:[UITextField class]]) {
        UITextField *t = (UITextField *)v;
        if (t.text.length) [extra appendFormat:@" text=\"%@\"", CACT9Clip(t.text)];
        [extra appendFormat:@" font=%.1f", t.font.pointSize];
    }

    CACT9Line(@"%@<%@ %p> f=(%.1f,%.1f,%.1f,%.1f)%@%@",
              pad, NSStringFromClass([v class]), v,
              v.frame.origin.x, v.frame.origin.y, v.frame.size.width, v.frame.size.height,
              v.hidden ? @" HIDDEN" : @"", extra);

    for (UIView *sub in v.subviews) CACT9DumpView(sub, depth + 1);
}

#pragma mark - 快照本体（一定在稳定时机、主线程、弱引用前提下调用）

static void CACT9Dump(UIViewController *vc) {
    if (!vc) return;
    if (gCACT9DumpCount >= kCACT9MaxDumps) return;
    gCACT9DumpCount++;
    gCACT9NodeCount = 0;
    if (gCACT9Buf) [gCACT9Buf setString:@""]; else gCACT9Buf = [NSMutableString string];

    CACT9Line(@"\n===== [%ld] %@  pid=%d =====",
              (long)gCACT9DumpCount, [NSDate date], (int)getpid());

    // 类链（父类可能才是真正的容器）
    for (Class c = [vc class]; c && c != [NSObject class]; c = class_getSuperclass(c)) {
        CACT9Line(@"class: %@", NSStringFromClass(c));
    }

    // ivar：沿类链一路读（纯 object_getIvar，不走 KVC，不触发访问器）
    CACT9Line(@"---- ivars ----");
    for (Class c = [vc class]; c && c != [NSObject class]; c = class_getSuperclass(c)) {
        unsigned int ic = 0;
        Ivar *ivs = class_copyIvarList(c, &ic);
        for (unsigned int i = 0; i < ic; i++) {
            const char *nm = ivar_getName(ivs[i]);
            const char *tp = ivar_getTypeEncoding(ivs[i]);
            NSString *name = nm ? @(nm) : @"?";
            NSString *type = tp ? @(tp) : @"?";
            if (tp && tp[0] == '@') {
                id val = nil;
                @try { val = object_getIvar(vc, ivs[i]); } @catch (NSException *e) {}
                CACT9Line(@"  [%@] %@ : %@ = %@", NSStringFromClass(c), name, type, CACT9Describe(val));
            } else {
                CACT9Line(@"  [%@] %@ : %@", NSStringFromClass(c), name, type);
            }
        }
        if (ivs) free(ivs);
    }

    // 视图树：viewIfLoaded 不会触发 loadView
    CACT9Line(@"---- view tree ----");
    UIView *root = nil;
    @try { root = [vc viewIfLoaded]; } @catch (NSException *e) {}
    if (root) {
        CACT9DumpView(root, 0);
        if (gCACT9NodeCount >= kCACT9MaxNodes) {
            CACT9Line(@"...(达上限 %ld)", (long)kCACT9MaxNodes);
        }
    } else {
        CACT9Line(@"(view 尚未加载，跳过)");
    }

    // 名字入口：只调无参方法
    SEL nameSel = NSSelectorFromString(@"_metadataNameForDialerText");
    if ([vc respondsToSelector:nameSel]) {
        @try {
            NSMethodSignature *sig = [vc methodSignatureForSelector:nameSel];
            if (sig && sig.numberOfArguments == 2) {
                id r = ((id (*)(id, SEL))objc_msgSend)(vc, nameSel);
                CACT9Line(@"-_metadataNameForDialerText => %@", CACT9Describe(r));
            }
        } @catch (NSException *e) {
            CACT9Line(@"_metadataNameForDialerText 异常: %@", CACT9Clip(e.reason));
        }
    }

    NSData *data = [gCACT9Buf dataUsingEncoding:NSUTF8StringEncoding];
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-t9probe.log"];
    [data writeToFile:tmp atomically:YES];
    CACT9Trace("dump[%ld] written, %lu bytes", (long)gCACT9DumpCount, (unsigned long)data.length);
}

/// 把一个 VC 的快照推迟到主线程 0.6s 后执行（已脱离系统回调栈），只持弱引用。
static void CACT9ScheduleDump(UIViewController *vc, NSString *why) {
    if (!vc || gCACT9Scheduled) return;
    if (gCACT9DumpCount >= kCACT9MaxDumps) return;
    gCACT9Scheduled = YES;
    CACT9Trace("schedule(%s)", [why UTF8String]);

    __weak UIViewController *weakVC = vc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        gCACT9Scheduled = NO;
        UIViewController *strongVC = weakVC;
        if (!strongVC) { CACT9Trace("schedule -> vc 已释放，放弃"); return; }
        @try {
            CACT9Dump(strongVC);
        } @catch (NSException *e) {
            CACT9Trace("dump 抛异常: %s", [[e reason] UTF8String] ?: "?");
        }
    });
}

#pragma mark - hook

static void (*gCACT9OrigUpdateName)(id, SEL) = NULL;
static void (*gCACT9OrigViewDidLoad)(id, SEL) = NULL;

static void CACT9UpdateName(id self, SEL _cmd) {
    CACT9Trace("_updateName enter");
    if (gCACT9OrigUpdateName) gCACT9OrigUpdateName(self, _cmd);
    CACT9Trace("_updateName exit");
    @try { CACT9ScheduleDump(self, @"_updateName"); } @catch (NSException *e) {}
}

static void CACT9ViewDidLoad(id self, SEL _cmd) {
    CACT9Trace("viewDidLoad enter");
    if (gCACT9OrigViewDidLoad) gCACT9OrigViewDidLoad(self, _cmd);
    CACT9Trace("viewDidLoad exit");
    @try { CACT9ScheduleDump(self, @"viewDidLoad"); } @catch (NSException *e) {}
}

static BOOL CACT9SwizzleOwn(Class cls, NSString *selName, IMP newImp, IMP *outOld) {
    if (!cls || !selName) return NO;
    SEL sel = NSSelectorFromString(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    unsigned int mc = 0;
    Method *ms = class_copyMethodList(cls, &mc);
    BOOL own = NO;
    for (unsigned int i = 0; i < mc; i++) {
        if (method_getName(ms[i]) == sel) { own = YES; break; }
    }
    if (ms) free(ms);
    if (!own) return NO;
    if (outOld) *outOld = method_getImplementation(m);
    class_replaceMethod(cls, sel, newImp, method_getTypeEncoding(m));
    return YES;
}

#pragma mark - 安装

void CACT9ProbeInstall(void) {
    static BOOL installed = NO;
    if (installed) return;

    NSString *pname = [[NSProcessInfo processInfo] processName];
    if (![pname isEqualToString:@"MobilePhone"]) return;

    Class kp = NSClassFromString(@"MPKeypadViewController");
    if (!kp) return;
    installed = YES;

    // 痕迹文件路径先算好（沙盒内 tmp，一定可写）
    NSString *tp = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-t9trace.log"];
    snprintf(gCACT9TracePath, sizeof(gCACT9TracePath), "%s", [tp UTF8String] ?: "/tmp/cac-t9trace.log");

    CACT9Trace("[install] begin");

    BOOL a = CACT9SwizzleOwn(kp, @"_updateName", (IMP)CACT9UpdateName, (IMP *)&gCACT9OrigUpdateName);
    BOOL b = CACT9SwizzleOwn(kp, @"viewDidLoad", (IMP)CACT9ViewDidLoad, (IMP *)&gCACT9OrigViewDidLoad);

    CACT9Trace("[install] _updateName=%d viewDidLoad=%d", (int)a, (int)b);
}
