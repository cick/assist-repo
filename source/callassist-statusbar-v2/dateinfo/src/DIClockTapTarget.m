//
//  DIClockTapTarget.m
//  由 DateInfo.dylib 反编译重建
//
//  作用：点状态栏时钟时，把「时钟在哪」告诉插件，让气泡贴着时钟弹出来。
//
//  难点在于时钟没有公开 API。原实现是往上找父视图，找到响应
//  `frameForDisplayItemWithIdentifier:` 的状态栏（SpringBoard 里是
//  STUIStatusBarForegroundView / _UIStatusBarForegroundView），再用
//  STUIStatusBarTimeItem 的三个 displayIdentifier 去问它的 frame。
//

#import "DIClockTapTarget.h"
#import "DIGeometry.h"
#import <objc/message.h>

// 复用 DateInfo 的统一日志（写到 com.zhuifeng.dateinfo.log）
extern void DIWeatherLog(NSString *format, ...);

#pragma mark - 原二进制里的两个全局

BOOL gDIStatusBarHotspotEnabled = NO;
void (^gDIClockTapHandler)(UIWindowScene *scene, DIClockTapAnchor anchor) = nil;

// ★ 0.9.354 补回：热点视图/回调/固定坐标范围（原二进制 DAT_00066380~000663b8）
CGRect gDIHotspotRect = {0};
static NSHashTable<UIView *> *gDIHotspotViews = nil;
static DIClockTapTarget *gDIHotspotTarget = nil;
static void (^gDIHotspotTapHandler)(void) = nil;
static char kDIHotspotAssocKey;

#pragma mark - 找状态栏时钟的 frame

// 对应原二进制 FUN_000237d4：在状态栏视图里定位「时间」item
// 返回 YES 时把时钟 rect（view 坐标系）写进 outRect
static BOOL DIClockFrameInView(UIView *view, CGRect *outRect)
{
    if (!view || !outRect) {
        return NO;
    }
    UIView *bar = view.superview;
    if (!bar) {
        return NO;
    }
    SEL frameForItem = NSSelectorFromString(@"frameForDisplayItemWithIdentifier:");
    if (![bar respondsToSelector:frameForItem]) {
        return NO;
    }

    // iOS 13 之前是 _UI 前缀，之后是 STUI
    NSString *barClass = NSStringFromClass([bar class]);
    NSString *itemName = [barClass hasPrefix:@"STUI"] ? @"STUIStatusBarTimeItem"
                                                     : @"_UIStatusBarTimeItem";
    Class itemClass = NSClassFromString(itemName);
    if (!itemClass) {
        return NO;
    }

    // 依次尝试三种时间显示标识：普通 / 短格式 / 胶囊
    NSArray<NSString *> *identifiers = @[ @"timeDisplayIdentifier",
                                          @"shortTimeDisplayIdentifier",
                                          @"pillTimeDisplayIdentifier" ];
    CGFloat barWidth = CGRectGetWidth(view.bounds);

    for (NSString *name in identifiers) {
        SEL idSel = NSSelectorFromString(name);
        if (![itemClass respondsToSelector:idSel]) {
            continue;
        }
        id identifier = ((id (*)(id, SEL))objc_msgSend)(itemClass, idSel);
        if (!identifier) {
            continue;
        }
        CGRect inBar = ((CGRect (*)(id, SEL, id))objc_msgSend)(bar, frameForItem, identifier);
        CGRect r = [view convertRect:inBar fromView:bar];

        if (CGRectIsEmpty(r) || CGRectIsNull(r) || CGRectIsInfinite(r)) {
            continue;
        }
        if (!isfinite(r.origin.x) || !isfinite(r.origin.y) ||
            !isfinite(r.size.width) || !isfinite(r.size.height)) {
            continue;
        }
        // 时钟不会太窄也不会太宽，也不会高到 60pt 以上 —— 用来排除取错的 item
        if (r.size.width < 10.0 || r.size.width > 160.0) {
            continue;
        }
        if (r.size.height < 6.0 || r.size.height > 60.0) {
            continue;
        }
        // 中心不能贴到左右边缘
        CGFloat midX = CGRectGetMidX(r);
        if (midX < 10.0 || midX > barWidth - 10.0) {
            continue;
        }
        *outRect = r;
        return YES;
    }
    return NO;
}

#pragma mark - 给 sendEvent: 钩子用的时钟命中区

// 在窗口树里找状态栏前景视图（SpringBoard 里是 STUIStatusBarForegroundView）
static UIView *DIStatusBarForegroundInView(UIView *view, NSInteger depth)
{
    if (!view || depth > 12) {
        return nil;
    }
    NSString *name = NSStringFromClass([view class]);
    if ([name containsString:@"StatusBarForegroundView"]) {
        return view;
    }
    if ([name isEqualToString:@"STUIStatusBar"] || [name isEqualToString:@"_UIStatusBar"]) {
        for (UIView *child in view.subviews) {
            NSString *childName = NSStringFromClass([child class]);
            if ([childName containsString:@"ForegroundView"]) {
                return child;
            }
        }
    }
    for (UIView *child in view.subviews) {
        UIView *found = DIStatusBarForegroundInView(child, depth + 1);
        if (found) {
            return found;
        }
    }
    return nil;
}

CGRect DIClockRectInFixedSpace(UIWindow *window)
{
    UIView *bar = DIStatusBarForegroundInView(window, 0);
    if (!bar) {
        return CGRectZero;
    }

    CGRect clock = CGRectZero;
    if (!DIClockFrameInView(bar, &clock)) {
        return CGRectZero;
    }

    UIScreen *screen = window.screen ?: [UIScreen mainScreen];
    id<UICoordinateSpace> space = screen.fixedCoordinateSpace;
    if (!space) {
        return CGRectZero;
    }
    return [bar convertRect:clock toCoordinateSpace:space];
}

#pragma mark - 状态栏时钟热点（原 FUN_00023b10 / 00023ca4 / 00023fd4）

// 把热点视图摆到时钟上：拿到真实时钟 rect 就以它为中心，宽度 74、高度 max(38, 时钟高+16)；
// 拿不到就退回「状态栏中央偏上 2pt」。与 original 0x23fd4 的公式一致。
static void DIHotspotLayout(UIView *bar, UIView *hotspot)
{
    CGRect clock = CGRectZero;
    BOOL gotClock = DIClockFrameInView(bar, &clock);
    CGFloat x = CGRectGetMidX(bar.bounds) - 37.0;
    CGFloat y = 2.0;
    CGFloat h = 38.0;

    if (gotClock) {
        CGFloat barH = CGRectGetHeight(bar.bounds);
        h = CGRectGetHeight(clock) + 16.0;
        if (h < 38.0) h = 38.0;
        if (barH > 0.0 && h > barH) h = barH;
        x = CGRectGetMidX(clock) - 37.0;
        y = CGRectGetMidY(clock) - h * 0.5;
        if (y < 0.0) y = 0.0;
        if (y > barH - h) y = MAX(0.0, barH - h);
    }

    CGRect f = CGRectMake(x, y, 74.0, h);
    if (!CGRectEqualToRect(hotspot.frame, f)) {
        hotspot.frame = f;
    }
    [bar bringSubviewToFront:hotspot];

    // 同步给 sendEvent: 钩子，避免点时钟时它把刚弹出的气泡收掉
    UIWindow *win = bar.window;
    UIScreen *screen = win.screen ?: [UIScreen mainScreen];
    id<UICoordinateSpace> space = screen.fixedCoordinateSpace;
    if (win && space) {
        gDIHotspotRect = [hotspot convertRect:hotspot.bounds toCoordinateSpace:space];
    }
}

// ★ 0.9.361：SpringBoard 里不止「主屏状态栏」一个前景视图。
//   从设置/其它 App 返回时，iOS 会把 App 的窗口（含它自己那条窄状态栏）
//   暂时摆到屏幕中间做转场，那条状态栏的前景视图同样会走 layoutSubviews，
//   于是热点被挂到它身上、gDIHotspotRect 被写成「屏幕中部」的坐标
//   （实测 hotspot={{86,436.8},{74,38}} → 气泡跑到屏幕中间）。
//   所以只认「贴在屏幕最顶端、宽度接近整屏」的那一条。
static BOOL DIBarIsPrimaryStatusBar(UIView *bar)
{
    if (!bar || !bar.window) {
        return NO;
    }
    UIScreen *screen = bar.window.screen ?: [UIScreen mainScreen];
    id<UICoordinateSpace> space = screen.fixedCoordinateSpace;
    if (!space) {
        return YES;                   // 拿不到坐标空间时按旧逻辑放行，避免完全不工作
    }
    CGRect r = [bar convertRect:bar.bounds toCoordinateSpace:space];
    CGRect screenBounds = space.bounds;
    if (!isfinite(r.origin.x) || !isfinite(r.origin.y) ||
        !isfinite(r.size.width) || !isfinite(r.size.height)) {
        return NO;
    }
    CGFloat screenW = CGRectGetWidth(screenBounds);
    if (screenW > 0.0 && CGRectGetWidth(r) < screenW * 0.5) {
        return NO;
    }
    CGFloat h = CGRectGetHeight(r);
    if (h < 18.0 || h > 90.0) {
        return NO;
    }
    if (CGRectGetMinY(r) > 8.0) {
        return NO;                    // 不在屏幕顶端 → 不是主状态栏
    }
    return YES;
}

static void DIHotspotAttachToBar(UIView *bar)
{
    if (![bar isKindOfClass:[UIView class]]) {
        return;
    }
    if (CGRectGetWidth(bar.bounds) < 200.0) {
        return;                       // original: 宽度不到 200 不选
    }
    if (!DIBarIsPrimaryStatusBar(bar)) {
        // 已经挂过就摘掉，避免旧热点继续被布局到错误的 bar 上
        UIView *stale = objc_getAssociatedObject(bar, &kDIHotspotAssocKey);
        if (stale) {
            [stale removeFromSuperview];
            [gDIHotspotViews removeObject:stale];
            objc_setAssociatedObject(bar, &kDIHotspotAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    UIView *existing = objc_getAssociatedObject(bar, &kDIHotspotAssocKey);
    if ([existing isKindOfClass:[UIView class]]) {
        DIHotspotLayout(bar, existing);
        return;
    }

    UIView *hotspot = [[UIView alloc] initWithFrame:CGRectZero];
    hotspot.backgroundColor = [UIColor clearColor];
    hotspot.opaque = NO;
    hotspot.multipleTouchEnabled = NO;
    hotspot.userInteractionEnabled = gDIStatusBarHotspotEnabled;

    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:gDIHotspotTarget action:@selector(handleTap:)];
    tap.numberOfTapsRequired = 1;
    tap.numberOfTouchesRequired = 1;
    tap.cancelsTouchesInView = YES;
    tap.delegate = (id<UIGestureRecognizerDelegate>)gDIHotspotTarget;
    [hotspot addGestureRecognizer:tap];

    [bar addSubview:hotspot];
    objc_setAssociatedObject(bar, &kDIHotspotAssocKey, hotspot, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [gDIHotspotViews addObject:hotspot];
    DIHotspotLayout(bar, hotspot);
}

// hook 状态栏前景视图的 layoutSubviews：先调原实现，再把热点贴上去/重排。
static void DIHotspotHookLayoutSubviews(Class cls)
{
    if (!cls) {
        return;
    }
    Method m = class_getInstanceMethod(cls, @selector(layoutSubviews));
    if (!m) {
        return;
    }
    IMP original = method_getImplementation(m);
    IMP hooked = imp_implementationWithBlock(^(UIView *self) {
        if (original) {
            ((void (*)(id, SEL))original)(self, @selector(layoutSubviews));
        }
        DIHotspotAttachToBar(self);
    });
    if (!class_addMethod(cls, @selector(layoutSubviews), hooked, method_getTypeEncoding(m))) {
        method_setImplementation(m, hooked);
    }
}

void DISetStatusBarHotspotEnabled(BOOL enabled)
{
    gDIStatusBarHotspotEnabled = enabled;
    if (!enabled) {
        gDIHotspotRect = CGRectZero;
    }
    for (UIView *v in gDIHotspotViews) {
        v.userInteractionEnabled = enabled;
    }
}

void DIInstallStatusBarHotspot(void (^tapHandler)(void))
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gDIHotspotTapHandler = [tapHandler copy];
        gDIHotspotTarget = [[DIClockTapTarget alloc] init];
        gDIHotspotViews = [NSHashTable weakObjectsHashTable];
        Class legacy = NSClassFromString(@"_UIStatusBarForegroundView");
        Class modern = NSClassFromString(@"STUIStatusBarForegroundView");
        DIHotspotHookLayoutSubviews(legacy);
        DIHotspotHookLayoutSubviews(modern);
        DIWeatherLog(@"状态栏热点 | 安装完成 legacy=%d modern=%d",
                     (int)(legacy != Nil), (int)(modern != Nil));
    });
}

#pragma mark - DIClockTapTarget

@implementation DIClockTapTarget

#pragma mark - handleTap:
- (void)handleTap:(id)arg1
{
    UIGestureRecognizer *recognizer = (UIGestureRecognizer *)arg1;
    if (recognizer.state != UIGestureRecognizerStateEnded) {
        return;
    }
    if (!gDIStatusBarHotspotEnabled) {
        return;
    }
    void (^handler)(void) = gDIHotspotTapHandler;
    DIWeatherLog(@"点击时钟 | 热点手势触发（handler=%d）", (int)(handler != nil));
    if (handler) {
        handler();
    }
}

#pragma mark - gestureRecognizer:shouldRecognizeSimultaneouslyWithGestureRecognizer:
// 原实现固定返回 NO：热点手势不与状态栏原生手势同时识别
- (BOOL)gestureRecognizer:(id)arg1 shouldRecognizeSimultaneouslyWithGestureRecognizer:(id)arg2
{
    return NO;
}

@end
