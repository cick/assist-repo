//
//  CACTimeHook.m
//  CallAssistStatusBar v2
//

#import "CACTimeHook.h"
#import "CACTimeDSL.h"
#import "CACTimeCanvas.h"
#import "CACPrefs.h"
#import "CACLayoutPresets.h"     // ★ v0.9.16：每格式推荐布局 + 布局记忆键（与设置面板共用）
#import "CACShared.h"             // ★ v0.9.64：CACSharedProcessIsSpringBoard（长按手势仅桌面进程生效）
#import "CACFloatingShared.h"     // ★ v0.9.88：CACAllWindowsNow（多路窗口，含封面壳 / 锁屏）
#import "CACStatusSpeed.h"         // ★ v0.9.104：状态栏内嵌网速
#import <objc/runtime.h>
#import <objc/message.h>
#include <unistd.h>
#include <string.h>
#include <ctype.h>

#pragma mark - 私有方法声明

@interface CACTimeHook (Private)
+ (void)cac_ensureTimer;
+ (void)cac_tick;
+ (void)cac_reloadGlobals;
+ (void)cac_restoreAll;
+ (void)cacTimeModuleLongPress:(UILongPressGestureRecognizer *)g;   // ★ v0.9.64
@end

/// 把 cls 上的 sel 换成 newImp，原实现写回 outOld。
/// ★ 不用 MSHookMessageEx / substrate：
///   class_addMethod 先把覆盖加到子类上，这样绝不会误伤父类（UILabel 的 setText:
///   是全 App 共用的，直接 method_setImplementation 会把所有 UILabel 一起改掉）。
static void CACSwizzle(Class cls, SEL sel, IMP newImp, IMP *outOld) {
    if (!cls || !sel || !newImp) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    IMP old = method_getImplementation(m);
    const char *types = method_getTypeEncoding(m);
    if (class_addMethod(cls, sel, newImp, types)) {
        // 该类本来没有自己的实现 → 我们刚加上的，old 仍是父类的实现
        if (outOld) *outOld = old;
    } else {
        IMP prev = method_setImplementation(m, newImp);
        if (outOld) *outOld = prev;
    }
}

#pragma mark - 静态状态

static BOOL                    gInstalled   = NO;
static NSHashTable            *gTimeViews   = nil;   // 弱引用，时间视图
static NSTimer                *gTimer       = nil;
static NSInteger               gApplyDepth  = 0;     // 防 setAttributedText: 递归
static NSInteger               gPrevPreset  = NSNotFound;  // 上次格式序号，检测切换

// 偏好缓存（每次 reloadFromPrefs 刷新，hook 里只读缓存，不碰 CFPreferences）
static BOOL     gMasterOn     = NO;   // isShowTimeText  时间格式总开
static BOOL     gUseCustom    = NO;   // isTimeFormatSwitch 自定格式开关
static NSInteger gPresetIdx   = 4;    // timeFormat 预设序号（原版默认 4 = 格式五）
static NSString *gCustomDSL   = nil;  // timeFormatParma
static BOOL     gLockVisible  = NO;   // isLockScreenShowTime 时间锁屏显示
static BOOL     gEnglish      = NO;   // isShowTimeEnglish
static BOOL     gCalendarEnglish = NO; // isCalendarEnglish（日历英文语言）
static BOOL     gDebugBorder  = NO;   // isShowTimeLableBorder 显示调试边框
static BOOL     gFloatMode   = NO;   // ★ v0.9.36：isTimeFloatMode 悬浮时间窗模式（开启时不接管状态栏时间）
static CGFloat  gScaling      = 1.0;  // timeFrameScaling
static CGFloat  gLineSpacing  = 0.0;  // timelineSpacing
static CGFloat  gOffTop       = 0.0;  // timeFrameOriginTop
static CGFloat  gOffLeft      = 0.0;  // timeFrameOriginLeft
static CGFloat  gWidth        = 0.0;  // timeFrameSizeWidth 时间整体宽度（0 = 不限制）
static NSInteger gAlign       = 1;    // timeAlignment 0左 1中 2右
static NSInteger gLockAlign   = 1;    // ★ v0.9.85：lockTimeAlignment 锁屏时间 0左 1中 2右（独立设置）
static CACTimeCanvas *gLockCanvas = nil;   // ★ v0.9.83：锁屏上自己画的时间（isLockScreenShowTime）
static BOOL     gFollowIsland = NO;   // ★ v0.9.83：isFollowSmartIsland 模块跟随灵动

// ★★★ v0.9.84：启动期保护（修「装完卡在注销界面不动」）
//   根因：`+install` 是在 %ctor 里同步调的，而它一路会走到 cac_tick →
//   CACUpdateLockScreenCanvas → CACLockScreenWindow → `[UIApplication sharedApplication]`。
//   %ctor 运行时 SpringBoard 才刚装载完 dylib、main 还没跑，UIApplication 体系根本没建好，
//   这时候去取 sharedApplication / 窗口列表会把进程挂在启动阶段 —— 表现就是
//   「注销菊花一直转，进不了系统」。
//   所以：所有「要碰 UIApplication / 窗口体系」的代码，必须等进程真正跑起来才允许。
static NSTimeInterval gBootTs    = 0;      // 本进程 dylib 装载时刻
static BOOL     gUISafe         = NO;      // 启动 8 秒后才允许碰 UIApplication

// 看门狗：锁屏画布如果反复重建（说明窗口判定不稳定），本次启动直接停用，
// 宁可没有这个功能，也绝不让它把 SpringBoard 拖死。
static BOOL        gLockCanvasBlocked = NO;
static NSInteger   gLockCanvasSpins   = 0;
static NSTimeInterval gLockSpinWindow = 0;

// 灵动岛左缘缓存（1 秒内复用，避免每秒深遍历视图树）
static NSTimeInterval gIslandCacheTs = 0;
static CGFloat        gIslandCacheX  = -1.0;

// ★ v0.9.83：自定义运营商 / 数据标识（原逻辑只在 CACIconFilter 的 SpringBoard 扫描里，
//   各 App 自己的状态栏收不到 → 用户看到「设置不生效」。改成在 setText 钩子里直接改写，
//   任意进程 / 任意界面都生效；CACIconFilter 那份继续留着当兜底。）
static NSString *gCarrier1    = nil;  // CarrierName   卡1
static NSString *gCarrier2    = nil;  // CarrierName2  卡2
/// ★ v0.9.87：自定义运营商生效卡（carrierSlot）0=自动 1=强制卡1 2=强制卡2。
///   双卡机型上「哪块文本属于哪张卡」有时真的判不出来（identifier 为空、
///   系统又不给两张卡的运营商名）。自动判不出来时，用户可以在设置里直接指定。
static NSInteger gCarrierSlot = 0;
static NSString *gSignalText  = nil;  // SignalText    数据标识文本
static BOOL      gRep4G       = NO;   // isRep4GText   改数据标识

// ★ v0.9.85：运营商 / 数据标识「改了不生效」的根因是**系统不会重新 setText**。
//   运营商名不会自己变，所以设置里改完我们只是更新了 gCarrier*，屏幕上那块文字
//   还是旧值，要等系统下次刷新（往往要切飞行模式 / 注销）才更新。
//   这里把「我们改写过的状态栏文本视图」和「它的系统原文」都记下来，
//   偏好一变就主动用原文重新 setText 一遍 —— 走的还是同一个钩子，立即生效。
static NSHashTable *gCellViews   = nil;   // 改写过的 _UIStatusBarStringView（弱引用）
static const void  *kCACOrigText = &kCACOrigText;   // 关联对象：系统原文
static const void  *kCACLastOut  = &kCACLastOut;    // 关联对象：我们上次写出去的值

/// 画布挂在时间视图上的关联键（画布是 label 的子视图）
static const void *kCACCanvasKey = &kCACCanvasKey;
/// 记下「系统 label 有字时」的尺寸；label 万一塌成 0 也能拿它当锚点
static const void *kCACAnchorKey = &kCACAnchorKey;
/// 记下「系统 label 还是原色时」的前景色。
/// ★★ v0.9.1「时间透明了，看不到」的根源就在这里：
///   我们为了隐藏系统原字，会把 label 的 attributedText 前景改成 clearColor；
///   而 v0.9.1 又直接把 `lb.textColor` 当默认前景色传给 DSL →
///   从第二次刷新（1 秒后）开始拿到的就是透明色 → 整段时间被画成透明的。
///   缓存一份原色：拿到非透明色就存下来，之后一律用缓存的。
static const void *kCACOrigColorKey = &kCACOrigColorKey;

/// ★ v0.9.64：长按状态栏时间模块切换「悬浮时间窗模式」的手势关联键
static const void *kCACTimeLongPressKey = &kCACTimeLongPressKey;
static const void *kCACTimeLongPressKey2 = &kCACTimeLongPressKey2;   // ★ v0.9.69：容器兜底手势
static const void *kCACTimeLongPressKey3 = &kCACTimeLongPressKey3;   // ★ v0.9.85：窗口级（左上角整块时间窗）
static const void *kCACTimeLongPressKey4 = &kCACTimeLongPressKey4;   // ★ v0.9.87：状态栏容器级（兜底）
/// ★ v0.9.88：见过的**系统运营商原文**（例如「中国移动」「中国联通」）。
///   用途：通知中心 / 锁屏里的状态栏是**新建**的一组视图，如果它们是在偏好还没生效时
///   被系统写入的，就永远不会走到我们的 setText 钩子（系统此后不再改这个名字）。
///   有了这个集合，「屏幕上出现一块写着已知运营商名的短文本」就能被认出来并收编 ——
///   而不必依赖 identifier（iOS 16/17 经常为空）或 CT 接口（双卡同运营商时区分不了）。
///   ★ 只收「被我们改写过的原文」，所以「个人 / 商务」这类 SIM 卡标签永远不会进来。
static NSMutableSet<NSString *> *gCarrierOrigSeen = nil;

/// ★ v0.9.87：这个运营商文本视图属于**哪张卡**（NSNumber 0=卡1 / 1=卡2）。
///   双卡机型上状态栏会有两块运营商文字（上下叠着），而 `identifier` 在 iOS 16/17
///   上经常取不到，于是一直按「卡1」处理 → 用户配的卡2自定义文字永远不出现。
static const void *kCACSlotKey = &kCACSlotKey;

#pragma mark - 让系统 label「留着字但看不见」

/// ★ 为什么不清空文本，而是把字改成透明：
///   系统那个 `_UIStatusBarStringView` 的尺寸是跟着它的文本算出来的。
///   一旦把文本清空，label 会塌成 0×0 —— 我们挂在它上面的画布
///   （居中于 label.bounds）就会跑到左上角去，位置整个歪掉。
///   保留原文、只把前景色设成透明，字符数/字体都没变，布局纹丝不动，
///   而字又完全看不见，正好。
static void CACMakeLabelInvisible(UILabel *lb) {
    if (lb == nil) return;
    gApplyDepth++;
    @try {
        NSAttributedString *cur = lb.attributedText;
        if (cur.length > 0) {
            // 已经是透明的就别再赋值了（省掉每秒一次的富文本拷贝）
            UIColor *c0 = [cur attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
            if ([c0 isKindOfClass:[UIColor class]] && CGColorGetAlpha(c0.CGColor) <= 0.01) return;

            NSMutableAttributedString *m = [cur mutableCopy];
            [m addAttribute:NSForegroundColorAttributeName
                      value:[UIColor clearColor]
                      range:NSMakeRange(0, m.length)];
            lb.attributedText = m;
        }
        // 文本为空 → 本来就没有可见的字，什么都不用做。
        // ★★ 这里**绝不能**再写 `lb.textColor = clearColor`（v0.9.0/0.9.1 就是
        //    这么写的）：那会把 label 自己的颜色属性永久污染成透明，
        //    之后再想拿「原色」当默认前景色就只能拿到透明色 —— 上面的
        //    early-return 还会顺手漏掉 gApplyDepth-- ，把计数器顶高不放。
    } @finally {
        gApplyDepth--;
    }
}

/// 取系统 label 的「原始前景色」：优先当前值（非透明就顺手缓存），
/// 其次是缓存值，最后兜底 labelColor。永远不返回透明色。
static UIColor *CACOriginalTextColor(UILabel *lb) {
    @try {
        UIColor *c = lb.textColor;
        if ([c isKindOfClass:[UIColor class]] && CGColorGetAlpha(c.CGColor) > 0.01) {
            objc_setAssociatedObject(lb, kCACOrigColorKey, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return c;
        }
    } @catch (NSException *e) {}

    UIColor *saved = objc_getAssociatedObject(lb, kCACOrigColorKey);
    if ([saved isKindOfClass:[UIColor class]] && CGColorGetAlpha(saved.CGColor) > 0.01) return saved;

    return [UIColor labelColor];
}

/// 有没有「被我们改过、需要还原」的痕迹
static BOOL CACNeedsRestore(UILabel *lb) {
    CACTimeCanvas *c = objc_getAssociatedObject(lb, kCACCanvasKey);
    if (c && !c.hidden) return YES;
    NSAttributedString *cur = lb.attributedText;
    if (cur.length > 0) {
        UIColor *c0 = [cur attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
        if ([c0 isKindOfClass:[UIColor class]] && CGColorGetAlpha(c0.CGColor) <= 0.01) return YES;
    }
    return NO;
}

/// ★ 把系统 label 还原成「原生时间」：画布收起来 + 前景色恢复成缓存的原始色。
///   触发场景（都必须还原，否则会留在屏幕上不刷新，或者原字被永久透明化）：
///     · 选「无格式」/ 总开关关掉
///     · 锁屏或通知中心（下拉封面壳）显示时 `时间锁屏显示` 是关的
static void CACRestoreToSystem(UIView *v) {
    @try {
        if (![v isKindOfClass:[UILabel class]]) return;
        UILabel *lb = (UILabel *)v;

        CACTimeCanvas *c = objc_getAssociatedObject(lb, kCACCanvasKey);
        if (c && !c.hidden) c.hidden = YES;

        if (!CACNeedsRestore(lb)) return;

        NSAttributedString *cur = lb.attributedText;
        if (cur.length == 0) return;

        UIColor *orig = objc_getAssociatedObject(lb, kCACOrigColorKey);
        if (![orig isKindOfClass:[UIColor class]] || CGColorGetAlpha(orig.CGColor) <= 0.01) {
            orig = [UIColor labelColor];
        }

        NSMutableAttributedString *m = [cur mutableCopy];
        [m addAttribute:NSForegroundColorAttributeName value:orig range:NSMakeRange(0, m.length)];
        // ★ 闸门必须成对：@try/@finally 而不是靠 catch 兜底。
        //   「计数器只增不减」会让 setText: 钩子里的 gApplyDepth == 0 永久为假
        //   → 之后新出现的时间标签再也不会被接管（v0.9.1 踩过）。
        gApplyDepth++;
        @try {
            lb.attributedText = m;
        } @finally {
            gApplyDepth--;
        }
    } @catch (NSException *e) {}
}

/// label 的「可信尺寸」：优先当前（够大就用当前并记下），否则用记下的，最后兜底
static CGSize CACAnchorSize(UILabel *lb) {
    CGSize s = lb.bounds.size;
    if (s.width >= 4.0 && s.height >= 4.0) {
        objc_setAssociatedObject(lb, kCACAnchorKey, [NSValue valueWithCGSize:s],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return s;
    }
    NSValue *v = objc_getAssociatedObject(lb, kCACAnchorKey);
    if (v) return [v CGSizeValue];
    return CGSizeMake(54.0, 24.0);
}

#pragma mark - 小工具

static BOOL CACIsSpringBoard(void) {
    static int sb = -1;
    if (sb < 0) {
        const char *p = getprogname();
        sb = (p && strcmp(p, "SpringBoard") == 0) ? 1 : 0;
    }
    return sb == 1;
}

/// 锁屏是否正在显示。只有 SpringBoard 才可能有锁屏。
/// 结果缓存 0.4 秒，避免 1 秒刷新之外的额外开销。
static BOOL CACIsLockScreenVisible(void) {
    if (!CACIsSpringBoard()) return NO;

    static NSTimeInterval lastCheck = 0;
    static BOOL lastValue = NO;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (lastCheck > 0 && (now - lastCheck) < 0.4) return lastValue;
    lastCheck = now;

    @try {
        Class m = objc_getClass("SBLockScreenManager");
        if (m) {
            SEL sShared = NSSelectorFromString(@"sharedInstance");
            SEL sLock   = NSSelectorFromString(@"isLockScreenShowing");
            if ([m respondsToSelector:sShared]) {
                id inst = ((id (*)(id, SEL))objc_msgSend)((id)m, sShared);
                if (inst && [inst respondsToSelector:sLock]) {
                    lastValue = ((BOOL (*)(id, SEL))objc_msgSend)(inst, sLock);
                    return lastValue;
                }
            }
        }
    } @catch (NSException *e) {}
    lastValue = NO;
    return NO;
}

/// 这个视图是不是活在「锁屏 / 通知中心（下拉出来的封面壳 CoverSheet）」那一层。
///
/// ★ 原版二进制里同时引用了 `SBLockScreenManager` 与 `SBCoverSheetPresentationManager`
///   （见 `23-2` 轮 xref），说明它就是靠这两个管理器判断「现在是不是锁屏/通知中心」，
///   再按 `时间锁屏显示`(isLockScreenShowTime) 决定露不露。
///   我们两条路都走：
///     ① 视图树启发式（最稳）：状态栏视图往上找，或它所在的窗口，类名里带
///        CoverSheet / LockScreen / NotificationCenter → 判为封面壳那一层。
///        走到 UIWindow 就停，避免误判普通界面（主页/App 里的窗口不叫这些名字）。
///     ② 管理器兜底：`SBCoverSheetPresentationManager` 的 isPresented 等选择器。
static BOOL CACIsCoverSheetView(UIView *v) {
    if (!CACIsSpringBoard()) return NO;      // 只有 SpringBoard 才有锁屏/通知中心

    @try {
        UIWindow *w = v.window;
        if (w) {
            NSString *wc = NSStringFromClass([w class]) ?: @"";
            if ([wc containsString:@"CoverSheet"] || [wc containsString:@"LockScreen"]) return YES;
        }

        UIView *p = v;
        for (int i = 0; i < 12 && p; i++) {
            NSString *cls = NSStringFromClass([p class]) ?: @"";
            if ([cls containsString:@"CoverSheet"] ||
                [cls containsString:@"LockScreen"]   ||
                [cls containsString:@"NotificationCenter"]) {
                return YES;
            }
            if ([p isKindOfClass:[UIWindow class]]) break;   // 到窗口为止，别再往上
            p = p.superview;
        }
    } @catch (NSException *e) {}
    return NO;
}

/// `SBCoverSheetPresentationManager` 是不是正处于「已弹出」状态（兜底用）
static BOOL CACIsCoverSheetPresented(void) {
    if (!CACIsSpringBoard()) return NO;
    @try {
        Class c = objc_getClass("SBCoverSheetPresentationManager");
        if (!c) return NO;
        SEL sShared = NSSelectorFromString(@"sharedInstance");
        if (![c respondsToSelector:sShared]) return NO;
        id inst = ((id (*)(id, SEL))objc_msgSend)((id)c, sShared);
        if (!inst) return NO;

        for (NSString *name in @[@"isPresented", @"isCoverSheetPresented"]) {
            SEL s = NSSelectorFromString(name);
            if ([inst respondsToSelector:s] &&
                ((BOOL (*)(id, SEL))objc_msgSend)(inst, s)) {
                return YES;
            }
        }
    } @catch (NSException *e) {}
    return NO;
}

/// 「锁屏 / 通知中心」这一层现在是不是被压着不让显示插件时间
static BOOL CACCoverSheetBlocksTime(UIView *v) {
    if (gLockVisible) return NO;                             // 开了「时间锁屏显示」→ 一律放行
    if (v && CACIsCoverSheetView(v)) return YES;             // 视图就在封面壳里
    if (CACIsCoverSheetPresented()) return YES;              // 封面壳正弹着
    if (CACIsLockScreenVisible()) return YES;                // 传统锁屏状态
    return NO;
}

static BOOL CACAllDigits(NSString *s) {
    if (s.length == 0) return NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        if (!isdigit((int)[s characterAtIndex:i])) return NO;
    }
    return YES;
}

/// 文本像不像一个「时钟」：9:41 / 09:41 / 9:41:07 / 9:41 AM / 上午9:41
/// 注意 AM/PM 前是 U+202F NARROW NO-BREAK SPACE，不是普通空格。
static BOOL CACLooksLikeClock(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || s.length == 0 || s.length > 20) return NO;

    NSString *t = [s stringByReplacingOccurrencesOfString:@"\u202F" withString:@" "];
    t = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (t.length == 0) return NO;

    for (NSString *p in @[@"上午", @"下午", @"中午", @"凌晨", @"凌晨", @"早上", @"晚上"]) {
        if ([t hasPrefix:p]) { t = [t substringFromIndex:p.length]; break; }
    }
    t = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

    for (NSString *p in @[@"AM", @"PM", @"am", @"pm"]) {
        if ([t hasSuffix:p]) { t = [t substringToIndex:t.length - p.length]; break; }
    }
    for (NSString *p in @[@"AM", @"PM", @"am", @"pm"]) {
        if ([t hasPrefix:p]) { t = [t substringFromIndex:p.length]; break; }
    }
    t = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

    NSArray<NSString *> *comp = [t componentsSeparatedByString:@":"];
    if (comp.count < 2 || comp.count > 3) return NO;
    if (comp[0].length < 1 || comp[0].length > 2) return NO;
    if (comp[1].length != 2) return NO;
    if (!CACAllDigits(comp[0]) || !CACAllDigits(comp[1])) return NO;
    if (comp.count == 3 && (!CACAllDigits(comp[2]) || comp[2].length != 2)) return NO;
    return YES;
}

#pragma mark - 时间视图识别

/// 判定一个视图是不是「状态栏上的那个时间视图」。
/// 三条并集（任一命中）：
///   ① 自身或 4 层内的父视图类名含 TimeItem / DateItem
///   ② item.identifier（KVC）含 time / date
///   ③ 类名含 StatusBarStringView / StatusBarTime，且传入文本是纯时钟串
static BOOL CACIsTimeView(UIView *v, NSString *text) {
    if (![v isKindOfClass:[UIView class]]) return NO;

    @try {
        NSString *cls = NSStringFromClass([v class]) ?: @"";

        if ([cls containsString:@"TimeItem"] || [cls containsString:@"DateItem"]) return YES;

        UIView *p = v.superview;
        for (int i = 0; i < 4 && p; i++) {
            NSString *pc = NSStringFromClass([p class]) ?: @"";
            if ([pc containsString:@"TimeItem"] || [pc containsString:@"DateItem"]) return YES;
            p = p.superview;
        }

        @try {
            id item = [v valueForKey:@"item"];
            if (item) {
                id ident = nil;
                @try { ident = [item valueForKey:@"identifier"]; } @catch (NSException *e) {}
                NSString *is = nil;
                if ([ident isKindOfClass:[NSString class]]) is = ident;
                else if (ident) is = [ident description];
                is = [is lowercaseString];
                if (is.length && ([is containsString:@"time"] || [is containsString:@"date"])) return YES;
            }
        } @catch (NSException *e) {}

        if ([cls containsString:@"StatusBarStringView"] || [cls containsString:@"StatusBarTime"]) {
            return CACLooksLikeClock(text);
        }
    } @catch (NSException *e) {}

    return NO;
}

#pragma mark - 生效条件

/// 不带视图的版本：只按总开关 + 锁屏状态判断（定时器兜底用）
static BOOL CACShouldTakeOver(void) {
    if (!gInstalled) return NO;
    if (gFloatMode) return NO;                                 // ★ v0.9.36：悬浮时间窗模式不接管状态栏
    if (![CACPrefs boolForKey:@"Enabled" def:NO])  return NO;   // 总开关（根页）
    if (!gMasterOn) return NO;                                  // 时间格式总开
    if (CACCoverSheetBlocksTime(nil)) return NO;                 // 锁屏/通知中心：看「时间锁屏显示」
    return YES;
}

/// 带视图的版本：多一条「这个视图本身就在封面壳视图树里」的判断。
/// 状态栏时间在每个进程、每个界面都出现（这就是原版「任意界面都有」的原因），
/// 唯独锁屏 / 通知中心要按用户的开关放行。
static BOOL CACShouldTakeOverForView(UIView *v) {
    if (!gInstalled) return NO;
    if (gFloatMode) return NO;                                 // ★ v0.9.36：悬浮时间窗模式不接管状态栏
    if (![CACPrefs boolForKey:@"Enabled" def:NO])  return NO;
    if (!gMasterOn) return NO;
    if (CACCoverSheetBlocksTime(v)) return NO;
    return YES;
}

#pragma mark - 当前 DSL

static NSString *CACCurrentDSL(void) {
    if (gUseCustom && gCustomDSL.length > 0) return gCustomDSL;
    // ★ 长按格式编辑：每个格式可单独保存一份 DSL 覆盖（timeFormatDSL_<idx>），
    //   有覆盖时优先用覆盖，否则用内置预设。
    NSString *ovKey = [NSString stringWithFormat:@"timeFormatDSL_%ld", (long)gPresetIdx];
    NSString *ov = [CACPrefs stringForKey:ovKey def:nil];
    if (ov.length > 0) return ov;
    NSString *s = [CACTimeDSL presetDSLAtIndex:gPresetIdx];
    return s ?: @"";
}

#pragma mark - ★ v0.9.83：模块跟随灵动 / 运营商文本改写

/// 找「灵动岛 / 刘海」那条居中宽条，返回它左缘在 **lb 坐标系** 里的 x。
/// 找不到返回 -1（非灵动岛机型 → 调用方原样走旧逻辑，绝不硬改位置）。
///
/// 为什么要逐层往上找：状态栏层级在不同 iOS 版本 / 机型上不一样
/// （`_UIStatusBar` / `UIStatusBar_Modern` / item 容器…），固定取某一层必挂。
/// 判定只要「宽 > 90、高 < 60、水平居中」—— 刘海传感器区与灵动岛都满足。
static CGFloat CACIslandLeftXInLabel(UILabel *lb) {
    if (!lb) return -1.0;

    // ★ v0.9.84：1 秒内复用上次结果。这个函数要逐层遍历视图树 + isDescendantOfView，
    //   每秒对每个时间视图都跑一遍成本不低，而灵动岛位置根本不会秒级变化。
    NSTimeInterval nowTs = [NSDate timeIntervalSinceReferenceDate];
    if (gIslandCacheTs > 0 && (nowTs - gIslandCacheTs) < 1.0) return gIslandCacheX;
    gIslandCacheTs = nowTs;
    gIslandCacheX  = -1.0;

    @try {
        UIView *root = lb.superview;
        for (NSInteger up = 0; up < 5 && root && root.superview; up++) {
            root = root.superview;
            CGFloat W = CGRectGetWidth(root.bounds);
            CGFloat H = CGRectGetHeight(root.bounds);
            if (W < 120.0 || H < 10.0 || H > 80.0) continue;
            for (UIView *v in root.subviews) {
                if (!v || v == lb) continue;
                if ([v isDescendantOfView:lb]) continue;
                CGRect f = v.frame;
                if (f.size.width < 90.0 || f.size.height < 8.0 || f.size.height > 60.0) continue;
                if (fabs(CGRectGetMidX(f) - W * 0.5) > 26.0) continue;   // 只认居中的宽条
                if (CGRectGetMinX(f) < 40.0) continue;                   // 贴左边缘的不是它
                CGPoint p = [lb convertPoint:CGPointMake(CGRectGetMinX(f), 0) fromView:root];
                if (p.x > 1.0) { gIslandCacheX = p.x; return p.x; }
            }
        }
    } @catch (NSException *e) {}
    return -1.0;
}

/// 这个类用 KVC 取 `item` / `identifier` 会不会抛异常 —— 按类名探测一次并缓存。
///
/// ★ v0.9.84：以前每次 setText: 都 `@try [v valueForKey:@"item"]`。如果类上没有这个键，
///   KVC 会抛 NSException。状态栏文本每秒要更新很多次，异常展开在主线程非常昂贵，
///   启动期（状态栏频繁重建）足以把 SpringBoard 拖住。现在抛过一次就永久跳过这个类。
static BOOL CACCellularKVCThrows(UIView *v) {
    static NSMutableDictionary<NSString *, NSNumber *> *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; });

    NSString *cn = NSStringFromClass([v class]) ?: @"?";
    NSNumber *hit = nil;
    @synchronized (cache) { hit = cache[cn]; }
    if (hit) return hit.boolValue;

    BOOL throws = NO;
    @try { (void)[v valueForKey:@"item"]; }
    @catch (NSException *e) { throws = YES; }
    @synchronized (cache) { cache[cn] = @(throws); }
    return throws;
}

static BOOL CACLooksLikeCarrierTextView(UIView *v, NSString *trim);   // 前向声明（下面才定义）

/// 状态栏运营商 / 数据标识文本改写（返回要写的文本；不需改写原样返回）。
///   ① 数据标识：4G / 5G / LTE … → SignalText（isRep4GText 开）
///   ② 运营商：identifier 含 service / carrier / sim … 的视图 → CarrierName(/2)
/// 双卡区分：identifier 带 secondary / sim2 / slot2 的用卡2文本，其余用卡1。
/// 系统两张卡的运营商名（best-effort，30 秒缓存）。
/// 只用来做一件事：状态栏上显示的**系统原文**如果等于其中某张卡的名字，
/// 就说明这块文本属于那张卡 —— 这是双卡机型上唯一可靠的归属线索
/// （identifier 在 iOS 16/17 上经常取不到）。
/// 拿不到（比如 iOS 16 起 carrierName 可能返回空）就返回空数组，调用方自然退回旧逻辑。
static NSArray<NSString *> *CACSystemCarrierNames(void) {
    static NSArray<NSString *> *cache = nil;
    static NSTimeInterval ts = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (cache && (now - ts) < 30.0) return cache;

    NSMutableArray<NSString *> *names = [NSMutableArray array];
    @try {
        Class C = objc_getClass("CTTelephonyNetworkInfo");
        id info = C ? ((id (*)(id, SEL))objc_msgSend)((id)[C alloc], sel_registerName("init")) : nil;
        id providers = nil;
        SEL sProv = NSSelectorFromString(@"serviceSubscriberCellularProviders");
        if (info && [info respondsToSelector:sProv])
            providers = ((id (*)(id, SEL))objc_msgSend)(info, sProv);
        if ([providers isKindOfClass:[NSDictionary class]]) {
            NSArray *keys = [[(NSDictionary *)providers allKeys]
                             sortedArrayUsingSelector:@selector(compare:)];
            for (id k in keys) {
                id c = [(NSDictionary *)providers objectForKey:k];
                NSString *n = nil;
                @try { n = [c valueForKey:@"carrierName"]; } @catch (NSException *e) {}
                if (![n isKindOfClass:[NSString class]]) n = @"";
                [names addObject:n];
            }
        }
    } @catch (NSException *e) {}
    cache = [names copy];
    ts = now;
    return cache;
}

/// 用「系统原文 == 某张卡的系统名」反推卡槽；推不出来返回 -1。
static NSInteger CACSlotByCarrierName(NSString *trim) {
    if (![trim isKindOfClass:[NSString class]] || trim.length == 0) return -1;
    NSArray<NSString *> *sys = CACSystemCarrierNames();
    if (sys.count == 0) return -1;
    for (NSUInteger i = 0; i < sys.count && i < 2; i++) {
        NSString *n = sys[i];
        if (![n isKindOfClass:[NSString class]] || n.length == 0) continue;
        if ([trim isEqualToString:n] ||
            [trim containsString:n] || [n containsString:trim]) return (NSInteger)i;
    }
    return -1;
}

/// 视图所属卡槽：0=卡1 / 1=卡2 / -1=不知道。
/// 优先级：① 上一轮按屏幕上下顺序贴的标签（双卡叠排最可靠）
///         ② identifier 里的 secondary / sim2 / slot2
///         ③ 系统原文与两张卡的系统名比对
static NSInteger CACSlotOfView(UIView *v, NSString *trim, NSString *ident) {
    NSNumber *tag = objc_getAssociatedObject(v, kCACSlotKey);
    if ([tag isKindOfClass:[NSNumber class]]) {
        NSInteger i = tag.integerValue;
        if (i == 0 || i == 1) return i;
    }
    NSString *low = [ident isKindOfClass:[NSString class]] ? [ident lowercaseString] : @"";
    if (low.length > 0 &&
        ([low containsString:@"secondary"] || [low containsString:@"sim2"] ||
         [low containsString:@"slot2"])) return 1;
    NSInteger byName = CACSlotByCarrierName(trim);
    if (byName >= 0) return byName;
    return -1;
}

/// 按卡槽取目标文字。只有一张卡配了文字时，另一张直接沿用那一张（旧行为）。
static NSString *CACTargetCarrierText(NSInteger slot) {
    if (gCarrierSlot == 1) slot = 0;              // 手动指定：全部按卡1
    else if (gCarrierSlot == 2) slot = 1;         // 手动指定：全部按卡2
    if (slot == 1) return gCarrier2.length ? gCarrier2 : gCarrier1;
    if (slot == 0) return gCarrier1.length ? gCarrier1 : gCarrier2;
    return gCarrier1.length ? gCarrier1 : gCarrier2;
}

static BOOL CACIsSignalMarkText(NSString *trim);   // 定义在后面，这里先声明

/// 把一个「系统原文」记进集合（只收形态像运营商名的短文本）。
static void CACRememberCarrierOriginal(NSString *t) {
    if (![t isKindOfClass:[NSString class]]) return;
    NSString *trim = [t stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trim.length == 0 || trim.length > 12) return;
    if (CACIsSignalMarkText(trim)) return;
    if (!gCarrierOrigSeen) gCarrierOrigSeen = [NSMutableSet set];
    if (gCarrierOrigSeen.count > 24) return;          // 防御：不无限增长
    [gCarrierOrigSeen addObject:trim];
}

/// 这个原文是不是「我们已知的某张卡的系统名」？（包含关系也算：有的系统会拼上 5G 之类）
static BOOL CACIsKnownCarrierOriginal(NSString *t) {
    if (![t isKindOfClass:[NSString class]] || t.length == 0) return NO;
    if (gCarrierOrigSeen.count == 0) return NO;
    if ([gCarrierOrigSeen containsObject:t]) return YES;
    for (NSString *k in gCarrierOrigSeen) {
        if (k.length < 2) continue;
        if ([t containsString:k] || [k containsString:t]) return YES;
    }
    return NO;
}

static NSString *CACOverrideCellularText(UIView *v, NSString *text) {
    if (![text isKindOfClass:[NSString class]] || text.length == 0) return text;
    BOOL wantCarrier = (gCarrier1.length > 0 || gCarrier2.length > 0);
    BOOL wantSignal  = (gRep4G && gSignalText.length > 0);
    if (!wantCarrier && !wantSignal) return text;

    // ★ v0.9.84：运营商名 / 数据标识都很短。超长的字符串（时间串、无障碍标签、
    //   第三方塞进来的长文本）一律不做运营商匹配，直接放过 —— 省掉后面所有开销。
    if (text.length > 24) return text;

    static NSSet *marks = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        marks = [NSSet setWithObjects:@"4G",@"5G",@"LTE",@"4G LTE",@"5G+",@"5G UW",@"5G+ UW",
                 @"3G",@"2G",@"E",@"EDGE",@"GPRS",@"1X",@"VoLTE",nil];
    });

    NSString *trim = [text stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];

    // ① 数据标识
    if (wantSignal && [marks containsObject:trim]) return gSignalText;
    if (!wantCarrier) return text;

    // ② 运营商
    // ★★★ v0.9.86：**挂着时间画布的视图一律不参与运营商改写**。
    //   时间模块的文本（如「申时」）同样是「短文本 + 汉字 + 左上角」，
    //   新加的「主动认领」会把它误认成运营商名，进而把时间文字改成运营商文字。
    if (objc_getAssociatedObject(v, kCACCanvasKey)) return text;

    // ★ v0.9.84：先问一次「这个类支持 KVC 吗」（按类缓存），不支持就彻底不碰，
    //   避免每帧抛 NSException。
    if (CACCellularKVCThrows(v)) {
        // 连 item 都取不到 → 只能靠位置 + 文本形态判断
        if (!CACLooksLikeCarrierTextView(v, trim)) return text;
        NSString *t0 = CACTargetCarrierText(CACSlotOfView(v, trim, nil));
        if (t0.length > 0 && ![trim isEqualToString:t0]) return t0;
        return text;
    }

    @try {
        NSString *ident = nil;
        id item = [v valueForKey:@"item"];
        if (item) {
            id raw = [item valueForKey:@"identifier"];
            if ([raw isKindOfClass:[NSString class]]) ident = raw;
            else if (raw) ident = [raw description];
        }
        if (!ident) {
            id raw = [v valueForKey:@"identifier"];
            if ([raw isKindOfClass:[NSString class]]) ident = raw;
            else if (raw) ident = [raw description];
        }

        NSString *low = [ident isKindOfClass:[NSString class]] ? [ident lowercaseString] : @"";
        BOOL hit = (low.length > 0 &&
                    ([low containsString:@"service"] || [low containsString:@"carrier"] ||
                     [low containsString:@"operator"] || [low containsString:@"sim"] ||
                     [low containsString:@"cellular"] || [low containsString:@"telephony"] ||
                     [low containsString:@"subscriber"]));

        // ★ v0.9.85：identifier 没命中（iOS 16/17 上非常常见）→ 用位置兜底，
        //   不能因为取不到 identifier 就整条功能失效（这正是「设置了不生效」的主因之一）。
        if (!hit) hit = CACLooksLikeCarrierTextView(v, trim);
        if (!hit) return text;
        if ([marks containsObject:trim]) return text;      // 数据网络类型不动

        // ★★★ v0.9.87：按「这块文本属于哪张卡」选目标文字。
        //   旧实现只要 identifier 里没有 secondary 就一律当卡1 →
        //   双卡机型上两块运营商文字都被写成卡1的自定义内容，**卡2 永远不出现**。
        NSInteger slot = CACSlotOfView(v, trim, ident);
        NSString *target = CACTargetCarrierText(slot);
        if (target.length > 0 && ![trim isEqualToString:target]) return target;
    } @catch (NSException *e) {}
    return text;
}

/// 数据网络类型（4G / 5G / LTE …）—— 它们同样是「短文本 + 带字母」，
/// 绝不能被当成运营商名（否则双卡贴卡槽时会把「5G」也排进去，卡2 又错位）。
static BOOL CACIsSignalMarkText(NSString *trim) {
    static NSSet *marks = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        marks = [NSSet setWithObjects:@"4G",@"5G",@"LTE",@"4G LTE",@"5G+",@"5G UW",@"5G+ UW",
                 @"3G",@"2G",@"E",@"EDGE",@"GPRS",@"1X",@"VoLTE",nil];
    });
    return [marks containsObject:trim];
}

/// 短文本「长得像运营商名」的形态检查（不依赖视图是否已经上树）。
///   · 运营商名很短（中文 2~6 字 / 英文 3~12 字符）
///   · 不带冒号（时间）、不带百分号（电量 / 音量 / 耳机电量）
///   · 必须含字母或汉字（排除 "5" / "123" 这类纯数字的信号格数）
static BOOL CACCarrierTextShape(NSString *trim) {
    if (![trim isKindOfClass:[NSString class]]) return NO;
    if (trim.length == 0 || trim.length > 12) return NO;
    if ([trim containsString:@":"] || [trim containsString:@"%"]) return NO;
    NSCharacterSet *letters = [NSCharacterSet letterCharacterSet];
    if ([trim rangeOfCharacterFromSet:letters].location == NSNotFound) return NO;
    return YES;
}

/// 「这个状态栏文本视图看起来是运营商名吗」—— identifier 拿不到时的**位置兜底**。
/// ★★★ v0.9.86：`v.window == nil` 不再直接判 NO。
///   锁屏 / 通知中心下拉时，状态栏文本视图是**新建**的，系统常常先 setText: / setAttributedText:
///   再把它挂进窗口 —— 旧实现这一步就 return NO，于是那两个界面永远显示默认运营商
///   （用户反馈：「下拉通知栏没改，锁屏也还是卡1的运营商」）。
///   没 window 时退回「纯文本形态」判断：状态栏里同时满足「短、有字母汉字、无冒号、无百分号、
///   不是 4G/5G 数据标识」的文本，只可能是运营商名，误伤面几乎为零。
static BOOL CACLooksLikeCarrierTextView(UIView *v, NSString *trim) {
    if (!v || !CACCarrierTextShape(trim)) return NO;
    if (CACIsSignalMarkText(trim)) return NO;          // ★ v0.9.87：「5G / LTE」这类不是运营商

    UIWindow *w = v.window;
    if (!w) {
        // 还没上树：形态够像就先认下来（后面 CACRepairCellularTexts 每拍会再校验一次）
        return YES;
    }
    CGFloat W = CGRectGetWidth(w.bounds);
    if (W < 100.0) return NO;
    CGRect f = [v convertRect:v.bounds toView:w];
    if (CGRectGetMinY(f) > 110.0) return NO;           // 顶部区域（锁屏状态栏比 App 内略低）
    if (CGRectGetMaxX(f) > W * 0.62) return NO;        // 左半边
    if (f.size.width < 6.0 || f.size.width > W * 0.45) return NO;
    return YES;
}

/// 把改写过的状态栏文本按当前偏好重刷一遍（原文 → 重新走钩子 → 新值）。
/// 只在 carrier / signal 相关偏好真的变化时调用，不会造成每秒重排。
static void CACRefreshCellularTexts(void) {
    if (!gCellViews) return;
    NSArray *views = gCellViews.allObjects;
    for (UIView *v in views) {
        @try {
            NSString *orig = objc_getAssociatedObject(v, kCACOrigText);
            if (![orig isKindOfClass:[NSString class]] || orig.length == 0) continue;
            if (![v isKindOfClass:[UILabel class]]) continue;
            if (!v.window && !v.superview) continue;   // 已经不在树里了，跳过
            [(UILabel *)v setText:orig];               // 走我们的钩子 → 用新偏好重新改写
        } @catch (NSException *e) {}
    }
}

/// ★★★ v0.9.86：运营商文本「自愈」。
///
/// 用户反馈的现象：注销后锁屏上短暂显示自定义文字，**下拉通知中心 / 再回锁屏就变回默认运营商**。
/// 根因不是判定失败，而是「写进去之后又被系统盖掉」：
///   · 锁屏 / 通知中心每次出现都会重建状态栏，系统用 `_UIStatusBarData` 把运营商名重新写一遍，
///     这次写入可能走私有 setter（不经过我们钩的 setText:/setAttributedText:），
///   · 于是我们上次写的自定义文字被覆盖，而系统此后不会再调 setText（名字没变），
///     屏幕上就一直停在默认值。
///
/// 对策：每秒（tick 里）把「我们改写过的视图」对一遍 ——
///   期望值 = `CACOverrideCellularText(原文)`，当前值 ≠ 期望值就用原文重放一次（重走钩子）。
/// 视图数量只有个位数，开销可以忽略；而这一拍能把上面所有「被覆盖」的路径都救回来。
static void CACRepairCellularTexts(void) {
    if (gCarrier1.length == 0 && gCarrier2.length == 0 &&
        !(gRep4G && gSignalText.length > 0)) return;
    if (!gCellViews) return;

    for (UIView *v in gCellViews.allObjects) {
        @try {
            if (![v isKindOfClass:[UILabel class]]) continue;
            if (!v.window && !v.superview) continue;      // 已经不在树里
            NSString *orig = objc_getAssociatedObject(v, kCACOrigText);
            if (![orig isKindOfClass:[NSString class]] || orig.length == 0) continue;

            NSString *want = CACOverrideCellularText(v, orig);
            if (![want isKindOfClass:[NSString class]] || want.length == 0) continue;

            UILabel *lb = (UILabel *)v;
            // 富文本路径下 text 可能与 attributedText 不一致，以实际可见的为准
            NSString *cur = lb.attributedText.length > 0 ? lb.attributedText.string : lb.text;
            if ([cur isEqualToString:want]) continue;

            [lb setText:orig];                             // 重放原文 → 钩子按当前偏好改写
        } @catch (NSException *e) {}
    }
}

/// ★★★ v0.9.87：给「双卡叠排」的两块运营商文字贴卡槽标签。
///
/// 真机反馈：「卡2 自定义不显示」。双卡机型的状态栏左上角会把两张卡的运营商名
/// **上下叠成两行**，但这两块 `_UIStatusBarStringView` 的 `identifier` 在 iOS 16/17
/// 上通常取不到 → 旧实现一律当卡1处理，于是两行都显示卡1的自定义文字。
///
/// 这里按「同一窗口内、屏幕上的上下顺序」贴标签：上面 = 卡1，下面 = 卡2。
/// 只在真的有两块以上时才贴（单卡机型完全不受影响），
/// 而且贴完立刻由 `CACRepairCellularTexts()` 用原文重放一遍。
static void CACAssignCarrierSlots(void) {
    if (!gCellViews) return;
    if (gCarrier1.length == 0 && gCarrier2.length == 0) return;

    NSMutableDictionary<NSValue *, NSMutableArray<UIView *> *> *groups = [NSMutableDictionary dictionary];
    for (UIView *v in gCellViews.allObjects) {
        @try {
            if (![v isKindOfClass:[UILabel class]]) continue;
            if (v.hidden || v.alpha < 0.05) continue;
            UIWindow *w = v.window;
            if (!w) continue;
            if (CGRectGetWidth(v.bounds) < 6.0) continue;
            UILabel *lb = (UILabel *)v;
            NSString *cur = lb.attributedText.length > 0 ? lb.attributedText.string : lb.text;
            NSString *trimCur = [cur stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (CACIsSignalMarkText(trimCur)) continue;   // 数据标识不算一块运营商文本
            NSValue *key = [NSValue valueWithNonretainedObject:w];
            NSMutableArray<UIView *> *arr = groups[key];
            if (!arr) { arr = [NSMutableArray array]; groups[key] = arr; }
            [arr addObject:v];
        } @catch (NSException *e) {}
    }

    for (NSValue *key in groups) {
        NSMutableArray<UIView *> *arr = groups[key];
        if (arr.count < 2) continue;                 // 只有一块 → 不猜
        UIView *host = key.nonretainedObjectValue;
        if (!host) continue;
        [arr sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
            CGRect ra = [a convertRect:a.bounds toView:host];
            CGRect rb = [b convertRect:b.bounds toView:host];
            if (ra.origin.y < rb.origin.y - 0.5) return NSOrderedAscending;
            if (ra.origin.y > rb.origin.y + 0.5) return NSOrderedDescending;
            if (ra.origin.x <= rb.origin.x)      return NSOrderedAscending;
            return NSOrderedDescending;
        }];
        for (NSUInteger i = 0; i < arr.count; i++) {
            NSInteger slot = (i == 0) ? 0 : 1;
            NSNumber *old = objc_getAssociatedObject(arr[i], kCACSlotKey);
            if ([old isKindOfClass:[NSNumber class]] && old.integerValue == slot) continue;
            objc_setAssociatedObject(arr[i], kCACSlotKey, @(slot), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

/// 递归收集状态栏文本视图。
/// ★ v0.9.88：**不再只认类名带 `StatusBarStringView` 的**。
///   通知中心 / 锁屏里的那双「个人 / 商务 + 运营商」是另一套视图（`_UIStatusBar` 下的
///   普通 UILabel 也有），只认一个类名就会漏掉卡2 那一行 —— 那正是「卡2 自定义不显示」。
///   现在：只要在状态栏容器（`_UIStatusBar` / `UIStatusBar`）里面，所有 UILabel 都收进来，
///   由调用方用「文本形态 + 已知运营商原文」两道过滤把非运营商文本挡掉。
static void CACAdoptCarrierViewsIn(UIView *root, NSMutableArray<UIView *> *out,
                                   NSInteger depth, BOOL inStatusBar) {
    if (!root || depth > 16 || out.count > 48) return;
    NSString *cn = NSStringFromClass([root class]) ?: @"";
    BOOL isSB = inStatusBar || [cn isEqualToString:@"_UIStatusBar"] ||
                [cn isEqualToString:@"UIStatusBar"] ||
                [cn hasPrefix:@"_UIStatusBarContainer"];
    if ([root isKindOfClass:[UILabel class]] &&
        ([cn containsString:@"StatusBarStringView"] || isSB)) {
        [out addObject:root];
    }
    for (UIView *sub in root.subviews) CACAdoptCarrierViewsIn(sub, out, depth + 1, isSB);
}

/// ★★★ v0.9.86：**主动认领**运营商视图。
///
/// `gCellViews` 只有「走过我们钩子、且当时判定为运营商」的视图。如果某个界面（典型是锁屏 /
/// 通知中心）的运营商视图是在偏好为空时创建的，它压根不会进来，之后系统也不会再 setText →
/// 光靠自愈永远治不到它。
/// 这里每 3 秒在 SpringBoard 里把状态栏的字符串视图扫一遍，形态像运营商名的直接收编，
/// 紧接着由 `CACRepairCellularTexts()` 统一重写。只在「确实配置了自定义文字」时才跑。
static void CACAdoptCarrierViews(void) {
    if (gCarrier1.length == 0 && gCarrier2.length == 0 &&
        !(gRep4G && gSignalText.length > 0)) return;
    if (!CACIsSpringBoard() || !gUISafe) return;

    @try {
        // ★ v0.9.88：窗口来源换成三路合并（`UIApplication.windows` 在多 scene 下
        //   经常拿不到封面壳 / 锁屏窗口 → 那两个界面的运营商永远认领不到）。
        NSArray<UIWindow *> *wins = CACAllWindowsNow();
        if (wins.count == 0) return;

        NSMutableArray<UIView *> *cands = [NSMutableArray array];
        for (UIWindow *w in wins) {
            if (![w isKindOfClass:[UIWindow class]] || w.hidden) continue;
            CACAdoptCarrierViewsIn(w, cands, 0, NO);
        }
        if (cands.count == 0) return;
        if (!gCellViews) gCellViews = [NSHashTable weakObjectsHashTable];

        for (UIView *v in cands) {
            if (![v isKindOfClass:[UILabel class]]) continue;
            NSString *txt = ((UILabel *)v).attributedText.length > 0
                          ? ((UILabel *)v).attributedText.string
                          : ((UILabel *)v).text;
            if (!CACCarrierTextShape(txt)) continue;
            // ★ v0.9.86：我们自己的时间视图（含「申时」这类短干支）绝不能被收编
            if (objc_getAssociatedObject(v, kCACCanvasKey)) continue;
            if (CACIsTimeView(v, txt)) continue;

            // ★ v0.9.88：**已经管理过的视图**（记过原文）直接认；新视图要求
            //   「文本等于某个已知系统运营商原文」，否则不碰。
            //   这道门很关键：状态栏里还有「个人 / 商务」这类 SIM 卡标签、
            //   以及「5G」这类数据标识，它们形态上和运营商名一样短 ——
            //   不加这道门，卡槽顺序会被它们挤歪（上一版卡2 不显示就有这个成分）。
            NSString *origTxt = objc_getAssociatedObject(v, kCACOrigText);
            BOOL managed = ([origTxt isKindOfClass:[NSString class]] && origTxt.length > 0);
            NSString *basis = managed ? origTxt : txt;
            if (!managed && !CACIsKnownCarrierOriginal(basis)) continue;
            if (!CACLooksLikeCarrierTextView(v, basis)) continue;

            // 只记「系统原文」：已经记过就别覆盖（否则会把我们自己的输出当原文）
            if (!managed) {
                objc_setAssociatedObject(v, kCACOrigText, basis ?: @"",
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            [gCellViews addObject:v];
        }
    } @catch (NSException *e) {}
}

#pragma mark - 渲染并写回

/// 把时间画到「画布」上。
///
/// 架构说明：
///   系统那个 `_UIStatusBarStringView` 是 UILabel，它只会画字 —— 画不出
///   「某一段文字套圆角彩底」（`NSBackgroundColorAttributeName` 只有方角、没有内边距）。
///   原版自己写了一个 TTTAttributedLabel 分支（`CjeMyhOHOqeiaMSe`）+ CoreText 自绘。
///   我们等价处理：系统 label 继续保留自己的文本（保住布局尺寸），把字设成**透明**，
///   再在它上面挂一个自己的 CACTimeCanvas，由画布按同一套 TTT 管线画出【圆角底色 + 文字】。
///   好处是画布是 label 的子视图，位置/旋转/缩放天然跟着系统走，不用手工同步。
static void CACApplyToView(UIView *v) {
    if (![v isKindOfClass:[UILabel class]]) return;
    UILabel *lb = (UILabel *)v;

    @try {
    NSString *dsl = CACCurrentDSL();
    // ★ 没有可用格式（选「无格式」= presetDSLAtIndex 返回空串、或自定义串为空）
    //   → 把时间还给系统，而不是让旧画布继续挂在那儿（v0.9.1 会留个不刷新的旧画面）。
    if (dsl.length == 0) { CACRestoreToSystem(v); return; }

    // ★ 背景/描边等 TTT 属性直接挂在富文本上，由 CACTimeCanvas 逐 CTRun 绘制。
    //   defaultColor 用**系统状态栏标签自己的原始 textColor**（缓存版）：
    //   原版在 `文字颜色` / `文字颜色二` 都没写时会落到一个兜底色
    //   （@0x251110 `ldr x26,[x19,#152]`）；用标签自己的原色最接近「继承外层」。
    //   ⚠️ 千万别直接读 `lb.textColor` —— 我们为了隐藏原字已经把它改成透明了，
    //      读出来就是 clearColor，整段时间会画成透明的（v0.9.1 的 bug）。
    NSAttributedString *as = [CACTimeDSL attributedFromDSL:dsl
                                                     date:[NSDate date]
                                              lineSpacing:gLineSpacing
                                                alignment:gAlign
                                                 baseSize:14.0
                                             defaultColor:CACOriginalTextColor(lb)
                                                  english:gEnglish
                                          calendarEnglish:gCalendarEnglish];
    if (as.length == 0) { CACRestoreToSystem(v); return; }

    // 先用「时间整体宽度」给一个可用宽度排版（原版 OVERALL_SIZE_OF_TIME_WIDTH）。
    // 不给宽度就按自然宽度排，避免被状态栏 label 的窄 bounds 提前折行。
    CGFloat availW = (gWidth > 1.0 ? gWidth : 320.0);
    CGSize nat = [CACTimeCanvas sizeForAttributed:as width:availW];
    // ★★ v0.9.3：这里以前是 `return`（什么都不做）—— 那是**最糟的选择**：
    //    此时系统原字可能已经被上一帧透明化了，而画布又没更新 →
    //    用户看到顶部整块空白，且 1 秒后还是这样。
    //    一律改成 fail-open：算不出尺寸就把原生时间还回去，宁可显示系统时间。
    if (nat.width < 1 || nat.height < 1) { CACRestoreToSystem(v); return; }

    [UIView performWithoutAnimation:^{
        // ★ 关掉隐式动画。不关的话，切界面 / 状态栏重排时我们设的
        //   bounds / center / transform 会被包进系统动画块里 →
        //   用户看到的就是「顶部时间放大一下」。setDisableActions 之外
        //   再套一层 performWithoutAnimation，两边的路径都堵死。
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [CATransaction setAnimationDuration:0];
        @try {

        // ① 系统的字留着（保住 label 尺寸/布局），但设成透明 —— 看不见
        CACMakeLabelInvisible(lb);

        lb.numberOfLines = 0;
        lb.clipsToBounds = NO;
        lb.layer.masksToBounds = NO;
        // 清掉旧版本可能留在系统视图上的 transform
        if (!CGAffineTransformIsIdentity(lb.transform)) {
            lb.transform = CGAffineTransformIdentity;
        }

        // ② 取/建画布
        CACTimeCanvas *c = objc_getAssociatedObject(lb, kCACCanvasKey);
        if (!c) {
            c = [[CACTimeCanvas alloc] initWithFrame:CGRectZero];
            objc_setAssociatedObject(lb, kCACCanvasKey, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // ★★★ v0.9.4：系统重配状态栏时可能移除 label 的子视图，
        //   导致画布脱离 superview。每次接管都检查并重新挂上去。
        if (c.superview != lb) {
            [c removeFromSuperview];
            [lb addSubview:c];
        }
        [lb bringSubviewToFront:c];
        c.attributedText = as;
        c.userInteractionEnabled = NO;   // ★ v0.9.64：不拦截触摸，长按手势才能落到 label 上
        c.debugBorder    = gDebugBorder;

        // ★★★ v0.9.3 关键修复：把画布**显式地重新显出来**。
        //   v0.9.4 追加：每次接管都强制 setNeedsDisplay，确保画布重绘。
        c.hidden = NO;
        c.alpha  = 1.0;
        [c setNeedsDisplay];

        // ③ 位置：水平对齐原时间视图的中心，垂直以它的顶边为基准向下排
        //    （原版就是「大号时间在最上面，后面的行往下接」）
        //    ★ 用「可信尺寸」而不是 lb.bounds：label 万一塌了也不会跑偏。
        CGSize anchor = CACAnchorSize(lb);
        if (fabs(c.bounds.size.width  - nat.width)  > 0.25 ||
            fabs(c.bounds.size.height - nat.height) > 0.25) {
            c.bounds = CGRectMake(0, 0, nat.width, nat.height);
        }
        CGFloat sc = (gScaling > 0.05 ? gScaling : 1.0);

        // ★ v0.9.83：模块跟随灵动（isFollowSmartIsland）。
        //   语义与原版一致：**左右位置不参与调整**，时间右缘自动贴到灵动岛左缘。
        //   · 找不到灵动岛 / 刘海（非灵动岛机型、或视图还没布局完）→ islandX = -1
        //     → cx 保持原来的「居中 + 左右偏移」，与旧版逐像素一致，不会有副作用。
        CGFloat cx = anchor.width * 0.5 + gOffLeft;
        if (gFollowIsland) {
            CGFloat islandX = CACIslandLeftXInLabel(lb);
            if (islandX > 1.0) {
                CGFloat halfW  = nat.width * sc * 0.5;
                CGFloat target = islandX - 6.0 - halfW;   // 右缘与岛左缘留 6pt
                if (target < halfW) target = halfW;       // 不出左边界
                cx = target;
            }
        }
        c.center = CGPointMake(cx, nat.height * 0.5 + gOffTop);

        // ④ 整体缩放 —— ★ 只作用在画布上。
        //    绝不碰系统视图的 transform：那是上一版"切界面放大动画"的元凶。
        c.transform = CGAffineTransformMakeScale(sc, sc);
        } @catch (NSException *e) {}
        [CATransaction commit];
    }];

    } @catch (NSException *e) {
        // 整个「接管」过程里出了任何意外 → 把原生时间还给系统（fail-open）。
        // 以前这里没有外层 @catch，异常会直接冒到 hook 的 catch 里，
        // 结果是「label 已透明 + 画布没跟上」= 顶部没有时间。
        CACRestoreToSystem(v);
    }
}

#pragma mark - ★ v0.9.64：长按状态栏时间模块 → 切换「悬浮时间窗模式」

static void CACHitChainEnableInteraction(UIView *v);

/// 给状态栏时间 UILabel 挂一个一次性长按手势：长按 → 翻转「悬浮时间窗模式」。
/// 仅 SpringBoard 进程挂（悬浮窗只活在 SpringBoard）；设置里关掉「长按时间模块开悬浮窗」就不挂。
static void CACTimeModuleAttachLongPress(UILabel *lb) {
    if (!lb) return;
    @try {
        if (!CACSharedProcessIsSpringBoard()) return;
        if (![CACPrefs boolForKey:@"timeLongPressFloatMode" def:YES]) return;
        // ★ v0.9.69：先确保整条父链可交互（幂等）——系统布局时可能重置 item view 的
        //   userInteractionEnabled，只在首次挂手势时开一次不够，所以每次刷新都确保。
        CACHitChainEnableInteraction(lb);
        lb.userInteractionEnabled = YES;
        if (objc_getAssociatedObject(lb, kCACTimeLongPressKey)) return;   // 已挂过就跳过

        UILongPressGestureRecognizer *g =
            [[UILongPressGestureRecognizer alloc] initWithTarget:[CACTimeHook class]
                                                         action:@selector(cacTimeModuleLongPress:)];
        g.minimumPressDuration = 0.6;
        g.cancelsTouchesInView = NO;     // 不吞掉状态栏的普通点击
        g.delaysTouchesBegan   = NO;
        [lb addGestureRecognizer:g];
        objc_setAssociatedObject(lb, kCACTimeLongPressKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        // ★ v0.9.69 双保险：最近的 TimeItem/DateItem 容器也挂同一手势（label 侧 hitTest
        //   在某些系统版本可能不达标，容器侧兜底）。用另一个 associated key 去重。
        UIView *container = nil;
        for (UIView *p = lb.superview; p; p = p.superview) {
            NSString *cn = NSStringFromClass([p class]) ?: @"";
            if ([cn containsString:@"TimeItem"] || [cn containsString:@"DateItem"]) { container = p; break; }
            if ([p isKindOfClass:[UIWindow class]]) break;
        }
        if (container && !objc_getAssociatedObject(container, kCACTimeLongPressKey2)) {
            container.userInteractionEnabled = YES;
            UILongPressGestureRecognizer *g2 =
                [[UILongPressGestureRecognizer alloc] initWithTarget:[CACTimeHook class]
                                                             action:@selector(cacTimeModuleLongPress:)];
            g2.minimumPressDuration = 0.6;
            g2.cancelsTouchesInView = NO;
            g2.delaysTouchesBegan   = NO;
            [container addGestureRecognizer:g2];
            objc_setAssociatedObject(container, kCACTimeLongPressKey2, g2, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }

        // ★★★ v0.9.85：用户要求「不要只按住文字才生效，按住左上角整块时间窗都能弹」。
        //   系统时间 label 的 bounds 只有文字那么大，四周（整体宽度/高度留出的空白）
        //   完全没反应。这里在**窗口**上再挂一个长按，命中区域在回调里按
        //   「时间画布的实际外框 + 一圈余量」判断 —— 于是整块时间窗都能长按，
        //   又不会误伤桌面图标（图标在 y≈60 以下）。
        UIWindow *win = lb.window ?: (UIWindow *)nil;
        if (win && !objc_getAssociatedObject(win, kCACTimeLongPressKey3)) {
            UILongPressGestureRecognizer *g3 =
                [[UILongPressGestureRecognizer alloc] initWithTarget:[CACTimeHook class]
                                                             action:@selector(cacTimeModuleLongPress:)];
            g3.minimumPressDuration = 0.6;
            g3.cancelsTouchesInView = NO;    // 不吞掉普通点击
            g3.delaysTouchesBegan   = NO;
            [win addGestureRecognizer:g3];
            objc_setAssociatedObject(win, kCACTimeLongPressKey3, g3, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    } @catch (NSException *e) {}
}

/// 「长按点是否落在左上角时间窗里」。
/// 取所有已接管的时间视图（含我们挂在它上面的画布）在 host 坐标系里的外框，
/// 向外各扩一圈余量 —— 这样整体宽度/高度留出的空白也算在窗口内。
static CGRect CACTimeRegionInView(UIView *host) {
    CGRect region = CGRectZero;
    if (!host) return region;
    // ★ v0.9.87：只算**本窗口**的时间视图。gTimeViews 是全局弱引用表，
    //   里面可能残留别的窗口（锁屏 / 通知中心 / 已销毁宿主）的 label，
    //   跨窗口做 convertRect 会算出离谱的坐标 → 长按区域忽大忽小、时灵时不灵。
    UIWindow *hostWin = [host isKindOfClass:[UIWindow class]] ? (UIWindow *)host : host.window;
    @try {
        for (UIView *v in gTimeViews.allObjects) {
            if (!v.superview) continue;
            if (hostWin && v.window && v.window != hostWin) continue;
            CGRect r = [v convertRect:v.bounds toView:host];
            for (UIView *sub in v.subviews) {
                CGRect sr = [sub convertRect:sub.bounds toView:host];
                if (sr.size.width > 10.0 && sr.size.height > 8.0 &&
                    sr.size.width * sr.size.height > r.size.width * r.size.height) {
                    r = sr;   // 画布（整体宽度 x 整体高度）比 label 大，以它为准
                }
            }
            r = CGRectInset(r, -26.0, -14.0);
            region = CGRectIsEmpty(region) ? r : CGRectUnion(region, r);
        }
    } @catch (NSException *e) {}
    if (CGRectIsEmpty(region)) {
        // 还没抓到时间视图 → 退回「左上角一块」的保守区域
        CGFloat W = CGRectGetWidth(host.bounds);
        region = CGRectMake(0, 0, MIN(W * 0.5, 240.0), 72.0);
    }
    // ★ v0.9.87：至少保证「状态栏高度」那块能被按住 —— 画布很小（比如只有 HH:mm）
    //   时，向上/向下几乎没有余量，手指稍偏一点就漏掉。收起裁到状态栏高度上限，避免误伤桌面图标。
    CGFloat minH = 60.0;
    if (CGRectGetHeight(region) < minH) {
        CGFloat cy = CGRectGetMidY(region);
        if (cy < minH * 0.5) cy = minH * 0.5;
        region.origin.y = cy - minH * 0.5;
        region.size.height = minH;
    }
    return region;
}

/// 在一棵视图树里找状态栏容器（`_UIStatusBar` / `UIStatusBar`）。
static UIView *CACFindStatusBarView(UIView *root, NSInteger depth) {
    if (!root || depth > 12) return nil;
    NSString *cn = NSStringFromClass([root class]) ?: @"";
    if ([cn isEqualToString:@"_UIStatusBar"] || [cn isEqualToString:@"UIStatusBar"]) return root;
    for (UIView *sub in root.subviews) {
        UIView *r = CACFindStatusBarView(sub, depth + 1);
        if (r) return r;
    }
    return nil;
}

/// 给某个视图挂「长按切悬浮时间窗」手势（幂等，用不同的关联键区分宿主）。
static void CACAttachLongPressTo(UIView *v, const void *key) {
    if (!v || !key) return;
    if (objc_getAssociatedObject(v, key)) return;
    UILongPressGestureRecognizer *g =
        [[UILongPressGestureRecognizer alloc] initWithTarget:[CACTimeHook class]
                                                     action:@selector(cacTimeModuleLongPress:)];
    g.minimumPressDuration = 0.6;
    g.cancelsTouchesInView = NO;     // 不吞掉状态栏的普通点击
    g.delaysTouchesBegan   = NO;
    [v addGestureRecognizer:g];
    objc_setAssociatedObject(v, key, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

/// ★★★ v0.9.87：把「左上角整块时间窗都能长按」这件事**从 tick 里保证**。
///
/// 旧实现在 `CACTimeModuleAttachLongPress()` 里挂窗口手势，而那个函数是在
/// `setText:` 钩子里调的 —— 那一刻 label 常常**还没进窗口**（`lb.window == nil`），
/// 于是 `if (win && ...)` 直接跳过，窗口级手势从来没被挂上。
/// 结果就是：只有按在文字（label 自己的 bounds）上才有反应，
/// 按在画布 / 调试框范围内其它地方没反应 —— 正是用户反馈的现象。
///
/// 现在每秒在 tick 里补一次：所有可见窗口 + 每个窗口里的状态栏容器各挂一份。
/// 手势用关联对象去重，窗口重建会自然重挂；命中仍然只在时间窗区域（见回调）。
static void CACEnsureTimeLongPress(void) {
    if (!CACSharedProcessIsSpringBoard()) return;
    if (![CACPrefs boolForKey:@"timeLongPressFloatMode" def:YES]) return;
    if (!gUISafe) return;                       // 启动 8 秒内不碰 UI
    NSArray<UIWindow *> *wins = CACAllWindowsNow();   // ★ v0.9.88：多路窗口（含封面壳）
    if (wins.count == 0) return;

    for (UIWindow *w in wins) {
        @try {
            if (![w isKindOfClass:[UIWindow class]]) continue;
            if (w.hidden) continue;
            CACAttachLongPressTo(w, kCACTimeLongPressKey3);
            UIView *sb = CACFindStatusBarView(w, 0);
            if (sb) {
                CACHitChainEnableInteraction(sb);
                sb.userInteractionEnabled = YES;
                CACAttachLongPressTo(sb, kCACTimeLongPressKey4);
            }
        } @catch (NSException *e) {}
    }
}

/// ★ v0.9.69：把从 v 向上直到 _UIStatusBar / UIWindow（**不含**这两个）之间的每一环
///   都开成 userInteractionEnabled=YES。这是「长按 0.6s 没反应」的真正根因：
///   UIGestureRecognizer 要收到触摸，window→view 整条链都必须可交互，而状态栏
///   item view（_UIStatusBarTimeItemView / _UIStatusBarStringView）默认是 NO。
///   保守起见不动 _UIStatusBar 本身与 window，避免改变状态栏整体的命中行为。
static void CACHitChainEnableInteraction(UIView *v) {
    if (!v) return;
    @try {
        for (UIView *p = v.superview; p; p = p.superview) {
            if ([p isKindOfClass:[UIWindow class]]) break;
            NSString *cn = NSStringFromClass([p class]) ?: @"";
            if ([cn isEqualToString:@"_UIStatusBar"] || [cn isEqualToString:@"UIStatusBar"]) break;
            p.userInteractionEnabled = YES;
        }
    } @catch (NSException *e) {}
}

#pragma mark - hook 实现

static void (*orig_setText)(id, SEL, NSString *) = NULL;
static void (*orig_setAttributedText)(id, SEL, NSAttributedString *) = NULL;

/// ★ 抬着闸门调「原实现」。
///   UILabel 的 setText: 内部会转调 setAttributedText: —— 两个都钩了，
///   不放闸就是「钩子调钩子」无限递归。
///   ⚠️ 必须 @try/@finally 配对：任何提前 return / 异常都不能让计数器只增不减
///      （计数器被顶高一次，之后所有 setText: 都会走直通分支，
///        表现为「新出现的状态栏标签再也不被接管」）。
static void CACCallOriginal(id self, SEL _cmd, id arg, void (*orig)(id, SEL, id)) {
    if (!orig) return;
    gApplyDepth++;
    @try { orig(self, _cmd, arg); } @finally { gApplyDepth--; }
}

static void CACSetText(id self, SEL _cmd, NSString *text) {
    BOOL isTime = NO;
    @try { isTime = CACIsTimeView((UIView *)self, text); } @catch (NSException *e) {}

    // 不是时间视图，或者正处在我们自己触发的一轮里 → 原样直通
    if (!isTime || gApplyDepth != 0) {
        // ★ v0.9.83：运营商 / 数据标识文本改写（任意进程都生效）
        // ★ v0.9.85：同时记住「系统原文」。改设置时用它重新 setText 一遍，
        //   否则运营商名不变、系统就不会再调 setText，屏幕上永远是旧值。
        NSString *outText = text;
        if (!isTime && gApplyDepth == 0) {
            @try {
                NSString *lastOut = objc_getAssociatedObject(self, kCACLastOut);
                BOOL ours = (lastOut && text && [text isEqualToString:lastOut]);
                if (!ours) {
                    objc_setAssociatedObject(self, kCACOrigText, text ?: @"",
                                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                outText = CACOverrideCellularText((UIView *)self, text);
                objc_setAssociatedObject(self, kCACLastOut, outText ?: @"",
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (outText && text && ![outText isEqualToString:text]) {
                    if (!gCellViews) gCellViews = [NSHashTable weakObjectsHashTable];
                    [gCellViews addObject:self];
                    CACRememberCarrierOriginal(text);   // ★ v0.9.88：记住系统原文
                }
            } @catch (NSException *e) { outText = text; }
        }
        CACCallOriginal(self, _cmd, outText, (void (*)(id, SEL, id))orig_setText);
        // ★★★ v0.9.4：如果这个视图之前被接管过（有透明文字/画布），
        //   现在系统设了非时钟文本（如空串），不还原就会留着
        //   透明文字 + 隐藏/旧画布 = 白屏。
        if (gApplyDepth == 0 && !isTime) {
            @try {
                if (CACNeedsRestore((UILabel *)self)) {
                    CACRestoreToSystem((UIView *)self);
                }
            } @catch (NSException *e) {}
        }
        return;
    }

    @try {
        if (!gTimeViews) gTimeViews = [NSHashTable weakObjectsHashTable];
        [gTimeViews addObject:self];
        CACTimeModuleAttachLongPress((UILabel *)self);   // ★ v0.9.64：长按时间模块切悬浮窗模式
        [CACTimeHook cac_ensureTimer];

        // ★ 照常把系统文本传下去：label 的尺寸是它算出来的，清空会让它塌掉
        //   （画布挂在 label 上，label 一塌画布位置就全歪）。看不见这事交给
        //   CACMakeLabelInvisible 把颜色改成透明去做。
        CACCallOriginal(self, _cmd, text, (void (*)(id, SEL, id))orig_setText);

        // ★ 锁屏 / 通知中心（下拉封面壳）里要看「时间锁屏显示」：
        //   开关关着就把原生时间还回去，不能只有我们这边一厢情愿地接管。
        if (CACShouldTakeOverForView((UIView *)self)) {
            CACApplyToView((UIView *)self);
        } else {
            CACRestoreToSystem((UIView *)self);
        }
    } @catch (NSException *e) {}
}

static void CACSetAttributedText(id self, SEL _cmd, NSAttributedString *as) {
    BOOL isTime = NO;
    @try { isTime = CACIsTimeView((UIView *)self, as.string); } @catch (NSException *e) {}

    if (!isTime || gApplyDepth != 0) {
        // ★ v0.9.83：同上，富文本路径也要改写（运营商文本常走 attributedText）
        // ★ v0.9.86：必须和 setText: 一样记「系统原文 + 视图」，否则锁屏 / 通知中心
        //   那条富文本路径被系统覆盖回默认值后，我们手上没有原文可重放 = 永远修不回来。
        NSAttributedString *outAS = as;
        if (!isTime && gApplyDepth == 0 && as.length > 0) {
            @try {
                NSString *lastOut = objc_getAssociatedObject(self, kCACLastOut);
                BOOL ours = (lastOut && [as.string isEqualToString:lastOut]);
                if (!ours) {
                    objc_setAssociatedObject(self, kCACOrigText, as.string ?: @"",
                                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                NSString *ov = CACOverrideCellularText((UIView *)self, as.string);
                objc_setAssociatedObject(self, kCACLastOut, ov ?: @"",
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (ov && ![ov isEqualToString:as.string]) {
                    if (!gCellViews) gCellViews = [NSHashTable weakObjectsHashTable];
                    [gCellViews addObject:self];
                    CACRememberCarrierOriginal(as.string);   // ★ v0.9.88：同上
                    NSMutableAttributedString *m = [as mutableCopy];
                    [m replaceCharactersInRange:NSMakeRange(0, m.length) withString:ov];
                    outAS = m;
                }
            } @catch (NSException *e) { outAS = as; }
        }
        CACCallOriginal(self, _cmd, outAS, (void (*)(id, SEL, id))orig_setAttributedText);
        // ★★★ v0.9.4：同 CACSetText，防止非时钟文本导致白屏
        if (gApplyDepth == 0 && !isTime) {
            @try {
                if (CACNeedsRestore((UILabel *)self)) {
                    CACRestoreToSystem((UIView *)self);
                }
            } @catch (NSException *e) {}
        }
        return;
    }

    @try {
        if (!gTimeViews) gTimeViews = [NSHashTable weakObjectsHashTable];
        [gTimeViews addObject:self];
        CACTimeModuleAttachLongPress((UILabel *)self);   // ★ v0.9.64：长按时间模块切悬浮窗模式
        [CACTimeHook cac_ensureTimer];

        // 同上：保留系统文本，靠「透明」隐藏
        CACCallOriginal(self, _cmd, as, (void (*)(id, SEL, id))orig_setAttributedText);

        if (CACShouldTakeOverForView((UIView *)self)) {
            CACApplyToView((UIView *)self);
        } else {
            CACRestoreToSystem((UIView *)self);
        }
    } @catch (NSException *e) {}
}

#pragma mark - 实现

@implementation CACTimeHook

/// 长按动作：翻转 isTimeFloatMode 并广播偏好变更（与四击关模式同一套通知机制）。
+ (void)cacTimeModuleLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;   // 只在「按住满 0.6s」那一刻触发一次

    // ★ v0.9.85：三个手势（label / 容器 / 窗口）可能同时识别 → 会翻转两次等于没变。
    //   0.4 秒内只认第一下。
    static NSTimeInterval lastFire = 0;
    NSTimeInterval nowTs = [NSDate timeIntervalSinceReferenceDate];
    if (lastFire > 0 && (nowTs - lastFire) < 0.4) return;

    // ★ v0.9.85：只认左上角整块时间窗（含四周余量）
    CGRect region = CACTimeRegionInView(g.view);
    CGPoint p = [g locationInView:g.view];
    if (!CGRectIsEmpty(region) && !CGRectContainsPoint(region, p)) return;
    lastFire = nowTs;

    @try {
        BOOL cur  = [CACPrefs boolForKey:@"isTimeFloatMode" def:NO];
        BOOL next = !cur;
        CFPreferencesSetAppValue((__bridge CFStringRef)@"isTimeFloatMode",
                                 (__bridge CFPropertyListRef)@(next),
                                 (__bridge CFStringRef)kCACDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
        // ★ v0.9.69：长按成功给一次轻触反馈，便于确认「按对了」（无感时排查手势是否触发）
        @try {
            UIImpactFeedbackGenerator *fb = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [fb prepare];
            [fb impactOccurred];
        } @catch (NSException *e) {}
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                            (__bridge CFStringRef)@"com.dev.callassiststatusbar/prefs",
                                            NULL, NULL, TRUE);
    } @catch (NSException *e) {}
}

+ (void)cac_ensureTimer {
    if (gTimer) return;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self cac_ensureTimer]; });
        return;
    }
    gTimer = [NSTimer timerWithTimeInterval:1.0
                                     target:self
                                   selector:@selector(cac_tick)
                                   userInfo:nil
                                    repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:gTimer forMode:NSRunLoopCommonModes];
}

#pragma mark - 布局（行距 / 位置上下左右 / 宽高 / 对齐）
//
// ★★★ v0.9.16 修的关键 bug：「改完不生效、过一会又变回格式十一默认」
//
//   旧实现在 `cac_reloadGlobals` 里判断 `newIdx != gPrevPreset` 就写推荐布局，
//   而 `gPrevPreset` 初值是 NSNotFound —— 也就是说**每个进程第一次加载都会写一次**。
//   注入白名单（CallAssistStatusBar.plist）里包含 `com.apple.Preferences`，
//   于是：每打开一次设置 App / 每注销一次 / 每启动一次 SpringBoard，
//   用户手改的 时间整体行距 / 时间位置上下 / 左右 都会被「格式十一推荐值」覆盖回去。
//   用户看到的就是「按了 ± 不生效（其实是被覆盖成默认后再 ±1）、过一会又变默认」。
//
//   新规则（三条，缺一不可）：
//     ① 首次加载只记录，绝不写（realSwitch 要求 gPrevPreset != NSNotFound）；
//     ② 只有真的切换格式那一刻才写；
//     ③ 优先用该格式自己的「布局记忆」(timeLayout_<idx>)；没有记忆才用推荐值。
//   设置面板在用户按 ± 时会把当前 6 个键的快照记进 timeLayout_<idx>（见 CACCells.m），
//   所以「手改过 → 换格式再换回来」用户的值还在，再也不会被预设顶掉。

static NSString *const kCACDomain = @"com.dev.callassiststatusbar";

static void CACWriteLayoutDictionary(NSDictionary<NSString *, id> *vals) {
    if (vals.count == 0) return;
    for (NSString *key in vals) {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)vals[key],
                                 (__bridge CFStringRef)kCACDomain);
    }
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
}

/// 读某格式的布局记忆 —— 用户手动调过才有；没有 / 不是字典 / 空字典 → nil
static NSDictionary *CACLayoutMemoryForIndex(NSInteger idx) {
    CFPropertyListRef v = CFPreferencesCopyAppValue(
        (__bridge CFStringRef)CACLayoutMemoryKey(idx),
        (__bridge CFStringRef)kCACDomain);
    if (!v) return nil;
    id d = (__bridge_transfer id)v;
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    return [(NSDictionary *)d count] ? (NSDictionary *)d : nil;
}

/// 真的切换格式时才动布局键。
/// 决策本身在 CACLayoutPresets.h 的 CACLayoutPlanForSwitch() 里（纯函数、可测），
/// 这里只负责「读记忆 → 问决策 → 写盘」。
static void CACApplyLayoutForPreset(NSInteger idx, BOOL realSwitch) {
    NSDictionary<NSString *, id> *plan =
        CACLayoutPlanForSwitch(idx, CACLayoutMemoryForIndex(idx), realSwitch);
    if (plan.count > 0) CACWriteLayoutDictionary(plan);
}

+ (void)cac_reloadGlobals {
    @try {
        gMasterOn    = [CACPrefs boolForKey:@"isShowTimeText"       def:NO];
        gUseCustom   = [CACPrefs boolForKey:@"isTimeFormatSwitch"   def:NO];
        NSInteger newIdx = [CACPrefs intForKey: @"timeFormat"        def:4];
        gCustomDSL   = [CACPrefs stringForKey:@"timeFormatParma"    def:nil];
        gLockVisible = [CACPrefs boolForKey:@"isLockScreenShowTime" def:NO];
        gEnglish     = [CACPrefs boolForKey:@"isShowTimeEnglish"    def:NO];
        gCalendarEnglish = [CACPrefs boolForKey:@"isCalendarEnglish" def:NO];
        gDebugBorder = [CACPrefs boolForKey:@"isShowTimeLableBorder" def:NO];
        gScaling     = [CACPrefs floatForKey:@"timeFrameScaling"    def:1.0];
        gFloatMode   = [CACPrefs boolForKey:@"isTimeFloatMode"     def:NO];   // ★ v0.9.36

        if (newIdx < 0 || newIdx > 16) newIdx = 4;   // 0~16=预设（15=格式十五，16=格式十六，14=无格式），越界回落格式五

        // ★ 只有「本进程已经加载过一次、且格式号真的变了」才算切换。
        //   gPrevPreset == NSNotFound 是进程第一次读偏好 —— 那时绝不能写布局，
        //   否则设置 App / 微信 / 电话 这些进程一启动就把用户的布局覆盖掉
        //   （这就是「过一会又变回格式十一默认」的根源）。
        BOOL realSwitch = (gPrevPreset != NSNotFound) && (newIdx != gPrevPreset);
        CACApplyLayoutForPreset(newIdx, realSwitch);
        gPrevPreset = newIdx;
        gPresetIdx  = newIdx;

        gLineSpacing = [CACPrefs floatForKey:@"timelineSpacing"     def:0.0];
        gOffTop      = [CACPrefs floatForKey:@"timeFrameOriginTop"  def:0.0];
        gOffLeft     = [CACPrefs floatForKey:@"timeFrameOriginLeft" def:0.0];
        gWidth       = [CACPrefs floatForKey:@"timeFrameSizeWidth"  def:0.0];
        gAlign       = [CACPrefs intForKey:  @"timeAlignment"       def:1];
        gFollowIsland = [CACPrefs boolForKey:@"isFollowSmartIsland"  def:NO];
        NSString *c1 = [CACPrefs stringForKey:@"CarrierName"  def:@""];
        NSString *c2 = [CACPrefs stringForKey:@"CarrierName2" def:@""];
        NSString *sig = [CACPrefs stringForKey:@"SignalText"   def:@""];
        BOOL rep = [CACPrefs boolForKey:@"isRep4GText" def:NO];
        NSInteger slotPref = [CACPrefs intForKey:@"carrierSlot" def:0];
        if (slotPref < 0 || slotPref > 2) slotPref = 0;
        if (![c1 isKindOfClass:[NSString class]])  c1 = @"";
        if (![c2 isKindOfClass:[NSString class]])  c2 = @"";
        if (![sig isKindOfClass:[NSString class]]) sig = @"";

        // ★ v0.9.85：这几项一变，立刻把状态栏上已经画着的文字重刷一遍
        //   （系统不会自己重新 setText，所以不主动刷就「改完不生效」）。
        BOOL cellChanged = (![gCarrier1 isEqualToString:c1] ||
                            ![gCarrier2 isEqualToString:c2] ||
                            ![gSignalText isEqualToString:sig] ||
                            (gRep4G != rep) ||
                            (gCarrierSlot != slotPref));
        gCarrier1   = c1;
        gCarrier2   = c2;
        gSignalText = sig;
        gRep4G      = rep;
        gCarrierSlot = slotPref;
        if (cellChanged) CACRefreshCellularTexts();

        // ★ v0.9.85：锁屏时间位置（左 / 中 / 右）独立设置
        gLockAlign = [CACPrefs intForKey:@"lockTimeAlignment" def:1];
        if (gLockAlign < 0 || gLockAlign > 2) gLockAlign = 1;
    } @catch (NSException *e) {}
}

/// 找锁屏 / 通知中心那一层的窗口。
/// 锁屏时系统顶部**没有**状态栏时间（大时间由 SBFLockScreenDateView 单独绘制），
/// 所以「时间锁屏显示」不能靠接管状态栏实现 —— 必须自己在锁屏窗口上画一块。
///
/// ★★★ v0.9.84：绝不在启动期碰 UIApplication。
///   这个函数以前第一句就是 `[UIApplication sharedApplication].connectedScenes`，
///   而它会在 %ctor 的第一次 tick 里就被调到 —— SpringBoard 直接挂在启动阶段。
///   现在三道闸：
///     ① `gUISafe`：进程启动满 8 秒才放行；
///     ② 优先用**零风险**的办法 —— 从已接管的状态栏时间标签自己的 window 反推
///        （锁屏上状态栏依然存在，信号/电池都在，它就在锁屏窗口里）；
///     ③ 依次退到 `SBLockScreenManager.lockScreenViewController.view.window`，
///        最后才用 `UIApplication.windows`（不用 connectedScenes，后者会触发
///        scene 管理器懒初始化，启动期更容易挂）。
static UIWindow *CACLockScreenWindow(void) {
    if (!CACIsSpringBoard()) return nil;
    if (!gUISafe) return nil;

    // ① 零风险：从状态栏时间标签的窗口反推
    @try {
        for (UIView *v in gTimeViews.allObjects) {
            UIWindow *w = v.window;
            if (!w) continue;
            NSString *cn = NSStringFromClass([w class]) ?: @"";
            if ([cn containsString:@"LockScreen"] || [cn containsString:@"CoverSheet"]) return w;
        }
    } @catch (NSException *e) {}

    // ② 锁屏管理器 → 锁屏 VC 的窗口
    @try {
        Class m = objc_getClass("SBLockScreenManager");
        if (m) {
            SEL sShared = NSSelectorFromString(@"sharedInstance");
            if ([m respondsToSelector:sShared]) {
                id inst = ((id (*)(id, SEL))objc_msgSend)((id)m, sShared);
                SEL sVC = NSSelectorFromString(@"lockScreenViewController");
                if (inst && [inst respondsToSelector:sVC]) {
                    id vc = ((id (*)(id, SEL))objc_msgSend)(inst, sVC);
                    if ([vc isKindOfClass:[UIViewController class]]) {
                        UIWindow *w = [(UIViewController *)vc view].window;
                        if (w && CGRectGetWidth(w.bounds) > 100.0) return w;
                    }
                }
            }
        }
    } @catch (NSException *e) {}

    // ③ 最后兜底：全窗口扫一遍（已过 8 秒冷静期，安全）
    @try {
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (!w || w.hidden || w.alpha < 0.01) continue;
            if (w.windowLevel < UIWindowLevelStatusBar) continue;
            if (CGRectGetWidth(w.bounds) < 100.0) continue;
            NSString *cn = NSStringFromClass([w class]) ?: @"";
            if ([cn containsString:@"LockScreen"] || [cn containsString:@"CoverSheet"]) return w;
        }
    } @catch (NSException *e) {}
    return nil;
}

/// 锁屏时间：开「时间锁屏显示」且确实在锁屏 / 封面壳上时，画一块在顶部居中。
/// 关掉开关 / 解锁 / 切到悬浮时间窗模式 → 立刻移除（宁可没有，也不能留残影）。
static void CACUpdateLockScreenCanvas(void) {
    void (^drop)(void) = ^{
        if (gLockCanvas) { [gLockCanvas removeFromSuperview]; gLockCanvas = nil; }
    };
    if (gLockCanvasBlocked) { drop(); return; }
    if (!gInstalled || !gLockVisible || gFloatMode) { drop(); return; }
    if (!gUISafe) { drop(); return; }          // ★ v0.9.84：启动期一律不碰
    if (!(CACIsLockScreenVisible() || CACIsCoverSheetPresented())) { drop(); return; }

    NSString *dsl = CACCurrentDSL();
    if (dsl.length == 0) { drop(); return; }

    UIWindow *w = CACLockScreenWindow();
    if (!w) { drop(); return; }

    @try {
        NSAttributedString *as = [CACTimeDSL attributedFromDSL:dsl
                                                         date:[NSDate date]
                                                  lineSpacing:gLineSpacing
                                                    alignment:gAlign
                                                     baseSize:14.0
                                                 defaultColor:[UIColor whiteColor]
                                                      english:gEnglish
                                              calendarEnglish:gCalendarEnglish];
        if (as.length == 0) { drop(); return; }
        CGSize nat = [CACTimeCanvas sizeForAttributed:as width:(gWidth > 1.0 ? gWidth : 320.0)];
        if (nat.width < 1 || nat.height < 1) { drop(); return; }

        if (!gLockCanvas || gLockCanvas.superview != w) {
            // ★ v0.9.84 看门狗：3 秒内重建超过 12 次 → 说明窗口判定不稳定，
            //   再重建下去只会把主线程拖死，本次启动彻底停用这个功能。
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            if (now - gLockSpinWindow > 3.0) { gLockSpinWindow = now; gLockCanvasSpins = 0; }
            if (++gLockCanvasSpins > 12) {
                gLockCanvasBlocked = YES;
                drop();
                return;
            }
            drop();
            gLockCanvas = [[CACTimeCanvas alloc] initWithFrame:CGRectZero];
            gLockCanvas.userInteractionEnabled = NO;
            gLockCanvas.backgroundColor = [UIColor clearColor];
            gLockCanvas.clipsToBounds = NO;
            [w addSubview:gLockCanvas];
        }
        gLockCanvas.attributedText = as;
        gLockCanvas.debugBorder    = gDebugBorder;
        gLockCanvas.bounds = CGRectMake(0, 0, nat.width, nat.height);

        CGFloat safeTop = w.safeAreaInsets.top;
        if (safeTop < 20.0) safeTop = 44.0;
        // ★ v0.9.85：锁屏位置用独立设置 lockTimeAlignment（不再跟随状态栏的 timeAlignment）
        CGFloat cx = w.bounds.size.width * 0.5;
        if (gLockAlign == 0)      cx = 8.0 + nat.width * 0.5;
        else if (gLockAlign == 2) cx = w.bounds.size.width - 8.0 - nat.width * 0.5;
        gLockCanvas.center = CGPointMake(cx, safeTop + nat.height * 0.5 + 2.0);
        CGFloat sc = (gScaling > 0.05 ? gScaling : 1.0);
        gLockCanvas.transform = CGAffineTransformMakeScale(sc, sc);
        gLockCanvas.hidden = NO;
        [gLockCanvas setNeedsDisplay];
    } @catch (NSException *e) { drop(); }
}

/// 把所有已接管的时间标签还原成原生时间
+ (void)cac_restoreAll {
    @try {
        for (UIView *v in gTimeViews.allObjects) CACRestoreToSystem(v);
        // ★ v0.9.83：锁屏画布也一起收掉（关闭总开关 / 关闭锁屏显示时不能留残影）
        if (gLockCanvas) { [gLockCanvas removeFromSuperview]; gLockCanvas = nil; }
    } @catch (NSException *e) {}
}

+ (void)cac_tick {
    @try {
        // ★ v0.9.104：网速有自己的开关，不能跟着「时间总开」一起早退。
        //   老写法这里是 `Enabled && gMasterOn` 一票否决，于是「只想要状态栏网速、
        //   把时间关掉」的用户会看到网速永远停在 0（定时器被停了）。
        BOOL enabled = [CACPrefs boolForKey:@"Enabled" def:NO];
        BOOL speedOn = enabled && [[CACStatusSpeed shared] isOn];
        if (!enabled || !gMasterOn) {
            // 总开关关掉 → 先把原生时间还回去，再停表
            // （不还回去 = 屏幕上留着一块不再刷新的旧画布，或者原字被永久透明化）
            [self cac_restoreAll];
            if (gLockCanvas) { [gLockCanvas removeFromSuperview]; gLockCanvas = nil; }

            if (speedOn) {
                // 时间关了、网速还开着 → 只跑网速这条支线，定时器继续跳
                [[CACStatusSpeed shared] refresh];
                return;
            }

            [[CACStatusSpeed shared] teardown];
            [gTimer invalidate];
            gTimer = nil;
            return;
        }

        // ★★★ v0.9.84：启动冷静期。
        //   `+install` 在 %ctor 里会同步跑一次 tick，那时 SpringBoard 的 main 还没跑，
        //   UI 体系（UIApplication / 窗口 / 场景）都还没就绪。以前这一拍会走到锁屏画布
        //   并访问 UIApplication → 进程挂死在启动阶段（「卡在注销界面」）。
        //   这里直接跳过前 1.5 秒的所有绘制，等定时器下一拍再来；对用户完全无感。
        if (gBootTs > 0 && ([NSDate timeIntervalSinceReferenceDate] - gBootTs) < 1.5) return;

        // ★ 兜底轮询：每 2 秒重读一次偏好。
        //   设置里点「格式一~五」时会写 timeFormat 并广播通知；但 stock 的
        //   PSSegmentCell 不发我们的 Darwin 通知，光靠通知会「点了没反应、
        //   要等注销」。自己轮询一遍就即时生效了。
        // ★ v0.9.16：改成每一拍都重读（原来每 2 拍）。
        //   布局键（行距 / 位置上下左右 / 对齐）里有几个是普通文本输入框，
        //   框架写盘不走我们的 Darwin 通知 —— 每拍重读才能做到「改完 1 秒内生效」。
        //   代价只是每秒十几次 CFPreferences 读，可忽略。
        static NSInteger poll = 0;
        if (++poll >= 1) { poll = 0; [self cac_reloadGlobals]; }

        // ★ v0.9.86：运营商 / 数据标识每秒自愈一次（锁屏 / 通知中心会把我们写的值盖回默认）；
        //   另外每 3 秒主动认领一次「从没走过钩子」的状态栏运营商视图。
        // ★ v0.9.87：每次自愈前先把「双卡叠排」的卡槽贴好（卡1/卡2 各用各的自定义文字）。
        CACAssignCarrierSlots();
        CACRepairCellularTexts();
        {
            static NSInteger adoptTick = 0;
            if (++adoptTick >= 2) {
                adoptTick = 0;
                CACAdoptCarrierViews();
                CACAssignCarrierSlots();
                CACRepairCellularTexts();
            }
        }

        // ★ v0.9.87：确保「左上角整块时间窗」都能长按（窗口 + 状态栏容器各挂一份）。
        CACEnsureTimeLongPress();

        for (UIView *v in gTimeViews.allObjects) {
            // ★ v0.9.83：锁屏 / 通知中心切出时 window 可能短暂为 nil，但视图还在树里。
            //   以前直接 continue → 开了「时间锁屏显示」也不刷新，看着像开关无效。
            if (!v.window && !v.superview) continue;
            // 锁屏 / 通知中心：`时间锁屏显示` 关着就不接管（并把原生时间还回去）
            if (!CACShouldTakeOverForView(v)) { CACRestoreToSystem(v); continue; }
            CACApplyToView(v);
        }

        // ★ v0.9.83：锁屏上的时间（独立画布，见 CACUpdateLockScreenCanvas）
        CACUpdateLockScreenCanvas();

        // ★ v0.9.104：状态栏内嵌网速（自己带开关 isStateSpeed，关着时内部会自行拆掉）
        [[CACStatusSpeed shared] refresh];
    } @catch (NSException *e) {}
}

+ (void)install {
    @try {
        if (gInstalled) return;
        if (NSClassFromString(@"UIApplication") == nil) return;   // 非 GUI 进程不装
        Class cls = objc_getClass("_UIStatusBarStringView");
        if (cls) {
            CACSwizzle(cls, @selector(setText:),           (IMP)CACSetText,           (IMP *)&orig_setText);
            CACSwizzle(cls, @selector(setAttributedText:), (IMP)CACSetAttributedText, (IMP *)&orig_setAttributedText);
            gInstalled = YES;
            gTimeViews = [NSHashTable weakObjectsHashTable];

            // ★★★ v0.9.84：这里是 %ctor，进程刚起来。
            //   记下时刻，并**延迟 8 秒**才允许任何 UIApplication / 窗口相关的代码运行。
            //   （dispatch_after 要等主队列被服务，也就是 main 真正跑起来之后才可能触发）
            if (gBootTs <= 0) gBootTs = [NSDate timeIntervalSinceReferenceDate];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                gUISafe = YES;
            });

            [self reloadFromPrefs];
        }
    } @catch (NSException *e) {}
}

+ (void)reloadFromPrefs {
    [self cac_reloadGlobals];

    // ★ v0.9.104：判据加上「状态栏网速」—— 时间关掉但网速开着时，表不能停。
    BOOL enabled = [CACPrefs boolForKey:@"Enabled" def:NO];
    BOOL speedOn = enabled && [[CACStatusSpeed shared] isOn];
    if (!enabled || (!gMasterOn && !speedOn)) {
        // 关掉了 → 立刻还原原生时间（不用等下一次刷新）
        [self cac_restoreAll];
        [[CACStatusSpeed shared] teardown];
        return;
    }

    [self cac_ensureTimer];
    [self cac_tick];
}

+ (void)restoreAll {
    [self cac_restoreAll];
}

+ (BOOL)isEnabledNow {
    return CACShouldTakeOver();
}

+ (NSInteger)trackedViewCount {
    NSInteger n = 0;
    for (UIView *v in gTimeViews.allObjects) if (v.window) n++;
    return n;
}

@end
