//
//  DateInfoMain.m
//  由 DateInfo.dylib 反编译重建 —— 入口
//
//  原二进制的 %ctor（__init_offsets 指向 0x4000）做的事：
//    1. 判断当前进程是不是 com.apple.springboard
//    2. hook UIApplication 的 -sendEvent:，用触摸位置判断「点到了状态栏时钟」
//    3. 注册开关变更回调、开始监听配置
//    4. 注册锁屏/息屏的 Darwin 通知
//    5. 初始化 DIWeatherProvider 单例、网络监听、天气回调
//    6. 注册 com.zhuifeng.dateinfo/ClearLog 清日志通知
//
//  ⚠️ 这里的 install 流程按反编译结果重建；-sendEvent: 的具体触摸判定
//     在 decompiled/C_Functions.c 的 FUN_00004318 里，尚未逐行翻译。
//

#import "DateInfo.h"
#import "DIWeatherProvider.h"
#import "DIHolidayProvider.h"
#import "DIOverlayWindow.h"
#import "DIBubbleView.h"
#import "DIClockTapTarget.h"
#import "DISystemMonitor.h"
#import "DISystemSnapshot.h"

// CydiaSubstrate 只有 MSHookMessageEx 一个符号用得到，直接声明，省掉头文件依赖
extern void MSHookMessageEx(Class cls, SEL sel, IMP imp, IMP *result);
#import <notify.h>
#import <objc/runtime.h>

extern void DIWeatherLog(NSString *format, ...);

static BOOL gDISpringBoard = NO;
static BOOL gDILockedOrBlanked = NO;
static DIOverlayWindow *gDIOverlayWindow = nil;
static DIBubbleView *gDIBubble = nil;

static void (*orig_sendEvent)(id, SEL, UIEvent *);

static CGRect gDIBubbleScreenRect = {0};
static CGPoint gDIBubbleAnchor = {0, 0};
static BOOL gDIBubbleAnchorValid = NO;
static DISystemMonitor *gDISystemMonitor = nil;
static DIInfoProvider *gDIInfoProvider = nil;   // ★ 0.9.360：日期/时间/网速条的数据源

#pragma mark - 锁屏/息屏状态

static BOOL DICurrentLockedOrBlanked(void)
{
    // 原实现用 notify_register_check + notify_get_state 读
    // com.apple.springboard.lockstate / hasBlankedScreen
    int token = 0;
    uint64_t state = 0;
    if (notify_register_check("com.apple.springboard.lockstate", &token) == NOTIFY_STATUS_OK) {
        notify_get_state(token, &state);
        notify_cancel(token);
        if (state != 0) {
            return YES;
        }
    }
    if (notify_register_check("com.apple.springboard.hasBlankedScreen", &token) == NOTIFY_STATUS_OK) {
        notify_get_state(token, &state);
        notify_cancel(token);
        if (state != 0) {
            return YES;
        }
    }
    return NO;
}

static void DIUpdateLockedState(void)
{
    gDILockedOrBlanked = DICurrentLockedOrBlanked();
    [[DIWeatherProvider sharedProvider] setLockedOrBlanked:gDILockedOrBlanked];
    [[DIHolidayProvider sharedProvider] setLockedOrBlanked:gDILockedOrBlanked];
}

static void DIBubbleRefresh(void);   // 前置声明（下面设置变更回调要用）

static void DIDIPrefsChanged(CFNotificationCenterRef center, void *observer,
                             CFStringRef name, const void *object,
                             CFDictionaryRef userInfo)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        DIBubbleRefresh();
    });
}

static void DIDarwinStateChanged(CFNotificationCenterRef center, void *observer,
                                 CFStringRef name, const void *object,
                                 CFDictionaryRef userInfo)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        DIUpdateLockedState();
    });
}

#pragma mark - 尺寸与摆位

// ★ 0.9.359：气泡尺寸必须「按当前真实内容」算，且内容一变就重算。
//   旧实现只在展示那一刻算一次（那时天气/工具卡的可见性和数据都还没灌进去），
//   等数据到了内容变高变宽，frame 却没跟着变 → 卡片只露出上半截（用户看到的「只有半截」）。
// 把热点矩形换算成「窗口坐标里的锚点」。窗口刚建/坐标系未稳定时换算可能失真
// （实测出现过 x=-378），所以这里做范围校验，越界就退回固定坐标并夹到窗口内。
static CGPoint DIResolveBubbleAnchor(void)
{
    CGRect winBounds = gDIOverlayWindow.bounds;
    CGPoint mid = CGPointMake(CGRectGetMidX(winBounds), 40.0);
    // ★ 0.9.361：气泡的语义是「贴着状态栏时钟弹」，锚点的 y 不可能跑到屏幕中部。
    //   状态栏高度最多 ~60pt，留一点余量后仍超过 80 就一定是坐标被污染了。
    const CGFloat kMaxAnchorY = 80.0;
    CGRect screenBounds = gDIOverlayWindow.screen.bounds;
    BOOL hotspotSane = CGRectGetWidth(screenBounds) <= 0.0
        || (CGRectGetMinY(gDIHotspotRect) >= 0.0 && CGRectGetMinY(gDIHotspotRect) <= kMaxAnchorY);
    if (CGRectIsEmpty(gDIHotspotRect) || !hotspotSane) {
        return mid;
    }
    id<UICoordinateSpace> fixed = gDIOverlayWindow.screen.fixedCoordinateSpace;
    if (!fixed) {
        return mid;
    }
    CGPoint p = CGPointMake(CGRectGetMidX(gDIHotspotRect), CGRectGetMaxY(gDIHotspotRect));
    CGPoint a = [gDIOverlayWindow convertPoint:p fromCoordinateSpace:fixed];
    if (a.x < 0.0 || a.x > CGRectGetWidth(winBounds) ||
        a.y < 0.0 || a.y > kMaxAnchorY) {
        CGFloat x = MIN(MAX(p.x, 24.0), MAX(24.0, CGRectGetWidth(winBounds) - 24.0));
        CGFloat y = MIN(MAX(p.y, 0.0), kMaxAnchorY);
        DIWeatherLog(@"气泡 | 锚点换算失真 %.0f,%.0f → 退回固定坐标 %.0f,%.0f",
                     a.x, a.y, x, y);
        return CGPointMake(x, y);
    }
    return a;
}

static void DILayoutBubbleAtAnchor(void)
{
    DIBubbleView *bubble = gDIBubble;
    if (!bubble || !gDIOverlayWindow || !gDIBubbleAnchorValid) {
        return;
    }
    CGRect winBounds = gDIOverlayWindow.bounds;
    if (CGRectGetWidth(winBounds) <= 0.0 || CGRectGetHeight(winBounds) <= 0.0) {
        return;
    }
    CGSize size = [bubble preferredSize];
    if (size.width <= 0.0 || size.height <= 0.0) {
        return;
    }
    CGFloat x = gDIBubbleAnchor.x - size.width * 0.5;
    CGFloat y = gDIBubbleAnchor.y + 2.0;
    // ★ 0.9.361：无论锚点怎么来的，卡片都必须贴在状态栏下方
    y = MAX(0.0, MIN(y, MIN(82.0, CGRectGetHeight(winBounds) - size.height - 8.0)));
    x = MAX(8.0, MIN(x, CGRectGetWidth(winBounds) - size.width - 8.0));
    CGRect target = CGRectMake(x, y, size.width, size.height);
    if (!CGRectEqualToRect(bubble.frame, target)) {
        bubble.frame = target;
        DIWeatherLog(@"气泡 | 重算尺寸 %.0fx%.0f frame=%@", size.width, size.height,
                     NSStringFromCGRect(target));
    }
    CGFloat arrow = gDIBubbleAnchor.x - x;
    arrow = MIN(MAX(arrow, 18.0), MAX(18.0, size.width - 18.0));
    bubble.arrowX = arrow;
}

#pragma mark - 自定义节日（设置里「自定义节日」→ 直接进气泡倒计时）

// 与设置侧（CACHoliday.m）同一份数据：com.zhuifeng.dateinfo / CACHolidays
//   @[ @{ name, date:"yyyy-MM-dd", note, yearly } ]
static NSInteger DIDaysFromDetailText(NSString *detail)
{
    if (!detail.length) return 999;
    if ([detail isEqualToString:@"今天"] || [detail isEqualToString:@"假期中"]) return 0;
    if ([detail isEqualToString:@"明天"]) return 1;
    NSInteger days = 0;
    for (NSUInteger i = 0; i < detail.length; i++) {
        unichar c = [detail characterAtIndex:i];
        if (c < '0' || c > '9') break;
        days = days * 10 + (c - '0');
    }
    return days;
}

static NSArray<DIHolidayCountdown *> *DICustomHolidayItems(void)
{
    static NSString *const kDomain = @"com.zhuifeng.dateinfo";
    CFPropertyListRef flag = CFPreferencesCopyAppValue(CFSTR("CACHolidayCustomEnabled"),
                                                       (__bridge CFStringRef)kDomain);
    BOOL enabled = YES;
    if (flag) {
        enabled = [(__bridge NSNumber *)flag boolValue];
        CFRelease(flag);
    }
    if (!enabled) {
        return @[];
    }

    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
    CFPropertyListRef raw = CFPreferencesCopyAppValue(CFSTR("CACHolidays"),
                                                      (__bridge CFStringRef)kDomain);
    if (!raw) {
        return @[];
    }

    NSMutableArray<DIHolidayCountdown *> *out = [NSMutableArray array];
    if (CFGetTypeID(raw) == CFArrayGetTypeID()) {
        NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"yyyy-MM-dd";
        fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        fmt.timeZone = [NSTimeZone localTimeZone];

        NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        cal.timeZone = [NSTimeZone localTimeZone];
        NSDate *today = [cal startOfDayForDate:[NSDate date]];

        for (id it in (__bridge NSArray *)raw) {
            if (![it isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary *d = it;
            NSString *name = d[@"name"];
            NSString *dateStr = d[@"date"];
            if (![name isKindOfClass:[NSString class]] || name.length == 0) continue;
            if (![dateStr isKindOfClass:[NSString class]]) continue;
            NSDate *date = [fmt dateFromString:dateStr];
            if (!date) continue;

            if ([d[@"yearly"] boolValue]) {
                NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth |
                                                       NSCalendarUnitDay) fromDate:date];
                NSInteger thisYear = [cal component:NSCalendarUnitYear fromDate:today];
                c.year = thisYear;
                NSDate *cand = [cal dateFromComponents:c];
                if ([cand compare:today] == NSOrderedAscending) {
                    c.year = thisYear + 1;
                    cand = [cal dateFromComponents:c];
                }
                date = cand;
            }

            NSDate *day = [cal startOfDayForDate:date];
            if ([day compare:today] == NSOrderedAscending) continue;   // 一次性节日已过

            NSInteger days = (NSInteger)([day timeIntervalSinceDate:today] / 86400.0 + 0.5);
            NSString *detail = (days <= 0) ? @"今天"
                                : (days == 1) ? @"明天"
                                : [NSString stringWithFormat:@"%ld天后", (long)days];

            DIHolidayCountdown *item = [[DIHolidayCountdown alloc] init];
            item.name = name;
            item.detail = detail;
            [out addObject:item];
        }
    }
    CFRelease(raw);
    return out;
}

// 官方节假日 + 自定义节日合成一份，按剩余天数排序去重，最多 4 条
static NSArray<DIHolidayCountdown *> *DIMergedCountdowns(NSArray *base)
{
    if (!DIEnabled() || !DIHolidayCountdownEnabled()) {
        return @[];   // 设置里关掉「显示节假日倒计时」就整块不显示
    }
    NSMutableArray<DIHolidayCountdown *> *all = [NSMutableArray array];
    for (id it in base) {
        if ([it isKindOfClass:[DIHolidayCountdown class]] &&
            ((DIHolidayCountdown *)it).name.length) {
            [all addObject:it];
        }
    }
    [all addObjectsFromArray:DICustomHolidayItems()];

    [all sortUsingComparator:^NSComparisonResult(DIHolidayCountdown *a, DIHolidayCountdown *b) {
        NSInteger da = DIDaysFromDetailText(a.detail);
        NSInteger db = DIDaysFromDetailText(b.detail);
        if (da < db) return NSOrderedAscending;
        if (da > db) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    NSMutableArray<DIHolidayCountdown *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (DIHolidayCountdown *c in all) {
        NSString *key = c.name ?: @"";
        if ([seen containsObject:key]) continue;
        [seen addObject:key];
        [out addObject:c];
        if (out.count == 4) break;
    }
    return out;
}

#pragma mark - 气泡数据刷新（原 %ctor 里的三个 onUpdate block）

static void DIBubbleRefresh(void)
{
    DIBubbleView *bubble = gDIBubble;
    if (!bubble) {
        return;
    }
    unsigned long long mask = DIEnabled() ? DIActiveToolsMask() : 0ULL;
    bubble.weatherVisible       = DIEnabled() && DIWeatherEnabled();
    bubble.networkSpeedVisible  = (mask & (1ULL << 1)) != 0;   // bit1 网速
    bubble.systemToolsMask      = mask;
    bubble.headerStyle          = DIHeaderStyleValue() ? 1 : 0;

    [bubble updateWeatherSnapshot:[[DIWeatherProvider sharedProvider] latestSnapshot]];
    [bubble updateHolidayCountdowns:DIMergedCountdowns([[DIHolidayProvider sharedProvider] currentCountdowns])];
    [bubble refreshHolidayRows];
    NSMutableString *names = [NSMutableString string];
    for (DIHolidayCountdown *c in bubble.holidayCountdowns) {
        [names appendFormat:@"%@(%@) ", c.name, c.detail];
    }
    DIWeatherLog(@"气泡 | 刷新 mask=%llx 天气=%d 网速=%d 倒计时行=%llu [%@]",
                 mask, (int)bubble.weatherVisible, (int)bubble.networkSpeedVisible,
                 bubble.holidayRowCount, names);

    if (gDISystemMonitor) {
        [gDISystemMonitor updateMask:mask];
        id snapshot = [gDISystemMonitor sampleWithMask:mask forceStatic:NO];
        [bubble updateSystemSnapshot:snapshot];
    }

    // 可见性 / 行数 / 工具卡都改完了，按最终内容重算一次尺寸
    DILayoutBubbleAtAnchor();
}

static void DIBubbleRefreshOnMain(void)
{
    if ([NSThread isMainThread]) {
        DIBubbleRefresh();
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{ DIBubbleRefresh(); });
    }
}

#pragma mark - 展示

static void DIPresentBubble(void)
{
    DIWeatherLog(@"气泡 | 收到展示请求 locked=%d", (int)gDILockedOrBlanked);
    if (gDILockedOrBlanked) {
        DIWeatherLog(@"气泡 | 锁定/息屏，放弃展示");
        return;
    }
    if (!gDIOverlayWindow) {
        UIWindowScene *scene = nil;
        for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]]) {
                scene = (UIWindowScene *)s;
                break;
            }
        }
        if (scene) {
            gDIOverlayWindow = [[DIOverlayWindow alloc] initWithWindowScene:scene];
        } else {
            gDIOverlayWindow = [[DIOverlayWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        }
        gDIOverlayWindow.windowLevel = UIWindowLevelAlert + 1;
    }
    // ★ 0.9.359：这是一个全屏 + level=Alert+1 的透明窗口，必须开「气泡外穿透」。
    //   不开的话只要它存在就会吃掉整屏触摸（气泡收起后依然如此）→ 点哪都没反应（假死）。
    gDIOverlayWindow.passThroughOutsideBubble = YES;
    gDIOverlayWindow.hidden = NO;

    if (!gDIBubble) {
        gDIBubble = [[DIBubbleView alloc] initWithFrame:CGRectZero];
        // 内容尺寸一变（天气到达 / 倒计时行数 / 工具卡采样回来）就立刻重算 frame
        gDIBubble.onPreferredSizeChanged = ^{ DILayoutBubbleAtAnchor(); };
    }

    // ★ 0.9.360：日期行 / 时间行 / 网速条的真正数据源。
    //   DIInfoProvider 之前写好了却**从来没被实例化**，所以这三样永远是空的。
    if (!gDIInfoProvider) {
        gDIInfoProvider = [[DIInfoProvider alloc] initWithUpdateBlock:
            ^(NSString *dateLine, NSString *timeLine, NSString *upload, NSString *download) {
            DIBubbleView *b = gDIBubble;
            if (!b) return;
            [b updateDateLine:dateLine timeLine:timeLine
                   uploadLine:upload downloadLine:download];
            static BOOL loggedOnce = NO;
            if (!loggedOnce) {
                loggedOnce = YES;
                DIWeatherLog(@"气泡 | 顶部数据 日期=%@ 时间=%@ 上传=%@ 下载=%@",
                             dateLine, timeLine, upload, download);
            }
        }];
    }
    gDIInfoProvider.networkSpeedEnabled = (DIActiveToolsMask() & (1ULL << 1)) != 0;
    [gDIInfoProvider start];

    // ★ 0.9.359：先把可见性和数据灌进去，再按真实内容定尺寸。
    //   旧顺序反了 —— 按默认值定完尺寸才灌数据，内容变高变宽后 frame 不跟着变，
    //   卡片就只露出「半截」。DIBubbleRefresh 末尾会重算一次尺寸。
    DIBubbleRefresh();

    CGRect winBounds = gDIOverlayWindow.bounds;
    CGPoint anchor = DIResolveBubbleAnchor();
    gDIBubbleAnchor = anchor;
    gDIBubbleAnchorValid = YES;
    DIWeatherLog(@"气泡 | 坐标系 winFrame=%@ winBounds=%@ hotspot=%@ screenBounds=%@ anchor=%.0f,%.0f",
                 NSStringFromCGRect(gDIOverlayWindow.frame),
                 NSStringFromCGRect(gDIOverlayWindow.bounds),
                 NSStringFromCGRect(gDIHotspotRect),
                 NSStringFromCGRect(gDIOverlayWindow.screen.bounds),
                 anchor.x, anchor.y);
    DILayoutBubbleAtAnchor();
    DIWeatherLog(@"气泡 | 定位 size=%.0fx%.0f anchor=%.0f,%.0f frame=%@",
                 gDIBubble.bounds.size.width, gDIBubble.bounds.size.height,
                 anchor.x, anchor.y, NSStringFromCGRect(gDIBubble.frame));

    @try {
        [gDIOverlayWindow presentBubble:gDIBubble];
        [gDIBubble presentAnimated];
    } @catch (NSException *e) {
        DIWeatherLog(@"气泡 | 展示异常：%@", e);
        return;
    }
    DIWeatherLog(@"气泡 | 已展示 window=%d frame=%@",
                 (int)(gDIBubble.window != nil), NSStringFromCGRect(gDIBubble.frame));
    [[DIWeatherProvider sharedProvider] bubbleDidShow];

    CGRect bubbleRect = [gDIBubble convertRect:gDIBubble.bounds toView:nil];
    CGRect windowRect = [gDIBubble.window convertRect:bubbleRect toWindow:nil];
    UIScreen *screen = gDIBubble.window.screen ?: [UIScreen mainScreen];
    id<UICoordinateSpace> fixedSpace = screen.fixedCoordinateSpace;
    gDIBubbleScreenRect = fixedSpace
        ? [gDIBubble.window convertRect:windowRect toCoordinateSpace:fixedSpace]
        : windowRect;
    DIBubbleRefresh();
}

#pragma mark - sendEvent: 钩子

// 原实现（FUN_00004318）：
//   对 event.allTouches 里 phase == Began 的触点，把坐标换算到屏幕固定坐标系，
//   依次和「状态栏热点区」「气泡自身区域」比较：
//     · 命中任一 → 这条触摸归插件所有，直接跳出（不取消气泡）
//     · 都没命中 → 取消气泡（原 FUN_000063f4(1)）
//   热点区为空时退回几何判断：y ∈ [0, max(左边距, 47)] 且 |x - 时钟中心| ≤ 40。
//
//   注意：原实现里「展开气泡」不在这里，而是由 DIInstallStatusBarHotspot
//   装到状态栏上的手势触发（见 DIClockTapTarget）。
extern CGRect DIClockRectInFixedSpace(UIWindow *window);

static void DIDismissBubble(void)
{
    DIBubbleView *bubble = gDIBubble;
    if (!bubble) {
        return;
    }
    [gDIInfoProvider stop];
    gDIBubble = nil;
    gDIBubbleAnchorValid = NO;
    gDIBubbleScreenRect = CGRectZero;
    DIWeatherLog(@"气泡 | 收起");
    [[DIWeatherProvider sharedProvider] bubbleDidHide];
    [bubble dismissAnimatedWithCompletion:^(BOOL finished) {
        [bubble removeFromSuperview];
        // ★ 0.9.359：气泡收完必须把覆盖窗口藏起来（或没开穿透时会吃掉整屏触摸）。
        //   若这 0.16s 内又点开了新气泡（gDIBubble 已重建），就留着给新气泡用。
        if (gDIOverlayWindow && gDIBubble == nil) {
            gDIOverlayWindow.hidden = YES;
            DIWeatherLog(@"气泡 | 收起完成，覆盖窗口已隐藏");
        }
    }];
}

static BOOL DITouchHitsClock(CGPoint point, UIWindow *hostWindow)
{
    CGRect hotspot = gDIHotspotRect;
    if (CGRectIsEmpty(hotspot)) {
        hotspot = DIClockRectInFixedSpace(hostWindow);
    }
    if (!CGRectIsEmpty(hotspot)) {
        return CGRectContainsPoint(CGRectInset(hotspot, -8.0, -8.0), point);
    }

    // 拿不到热点：退回「状态栏左半段 + 时钟中心 ±40」
    CGFloat leftInset = MAX(47.0, 0.0);
    if (point.y < 0.0 || point.y > leftInset) {
        return NO;
    }
    CGFloat centerX = CGRectGetMidX(hostWindow.bounds);
    if (hostWindow && CGRectGetWidth(hostWindow.bounds) > 0.0) {
        centerX = CGRectGetWidth(hostWindow.bounds) * 0.5;
    }
    return fabs(point.x - centerX) <= 40.0;
}

static void DIHookSendEvent(id self, SEL _cmd, UIEvent *event)
{
    if (gDIStatusBarHotspotEnabled && gDIOverlayWindow && gDIBubble) {
        UIScreen *screen = gDIOverlayWindow.screen ?: [UIScreen mainScreen];
        id<UICoordinateSpace> fixedSpace = screen.fixedCoordinateSpace;

        for (UITouch *touch in event.allTouches) {
            if (touch.phase != UITouchPhaseBegan) {
                continue;
            }

            UIWindow *window = touch.window;
            CGPoint point;
            if (window && fixedSpace &&
                CGRectGetWidth(window.bounds) > 0.0 && CGRectGetHeight(window.bounds) > 0.0) {
                point = [touch locationInView:window];
                point = [window convertPoint:point toCoordinateSpace:fixedSpace];
            } else {
                point = [touch locationInView:nil];
            }

            if (DITouchHitsClock(point, gDIOverlayWindow)) {
                break;
            }
            if (!CGRectIsEmpty(gDIBubbleScreenRect) &&
                CGRectContainsPoint(CGRectInset(gDIBubbleScreenRect, -6.0, -6.0), point)) {
                break;
            }
            DIDismissBubble();
        }
    }

    orig_sendEvent(self, _cmd, event);
}

#pragma mark - 安装

__attribute__((constructor)) static void DateInfoInit(void)
{
    @autoreleasepool {
        NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
        gDISpringBoard = [bundleID isEqualToString:@"com.apple.springboard"];
        if (!gDISpringBoard) {
            return;
        }

        Class appClass = objc_getClass("UIApplication");
        MSHookMessageEx(appClass, @selector(sendEvent:), (IMP)DIHookSendEvent, (IMP *)&orig_sendEvent);

        DIUpdateLockedState();

        CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
        CFNotificationCenterAddObserver(darwin, NULL, DIDarwinStateChanged,
                                        CFSTR("com.apple.springboard.lockstate"),
                                        NULL, CFNotificationSuspensionBehaviorCoalesce);
        CFNotificationCenterAddObserver(darwin, NULL, DIDarwinStateChanged,
                                        CFSTR("com.apple.springboard.hasBlankedScreen"),
                                        NULL, CFNotificationSuspensionBehaviorCoalesce);
        // 设置里改「自定义节日 / 显示节假日倒计时」后立即反映到气泡
        CFNotificationCenterAddObserver(darwin, NULL, DIDIPrefsChanged,
                                        CFSTR("com.zhuifeng.dateinfo/Changed"),
                                        NULL, CFNotificationSuspensionBehaviorCoalesce);

        DIWeatherProvider *weather = [DIWeatherProvider sharedProvider];
        [weather startNetworkMonitoring];
        [weather setLockedOrBlanked:gDILockedOrBlanked];
        [weather configureWithEnabled:(DIEnabled() && DIWeatherEnabled())
                                 mode:DIWeatherRefreshModeValue()
                      refreshInterval:DIWeatherRefreshInterval()];

        // ★ 0.9.354 补回：原 %ctor 里漏掉的三件事
        //   1) 节假日倒计时（不 start 就永远没有倒计时）
        DIHolidayProvider *holiday = (DIHolidayProvider *)[DIHolidayProvider sharedProvider];
        [holiday start];
        //   2) 数据回调：天气 / 节假日 / 系统监控异步采完就重画气泡
        weather.onUpdate = ^(id snapshot) { DIBubbleRefreshOnMain(); };
        holiday.onUpdate = ^(NSArray *periods) { DIBubbleRefreshOnMain(); };
        holiday.onLoadingChanged = ^(BOOL loading) { DIBubbleRefreshOnMain(); };
        gDISystemMonitor = [[DISystemMonitor alloc] init];
        [gDISystemMonitor startWithMask:DIActiveToolsMask()];
        gDISystemMonitor.onAsyncUpdate = ^{ DIBubbleRefreshOnMain(); };

        //   3) 配置变更 / 总开关回调，改设置后不用注销
        DISetEnabledChangeHandler(^(BOOL enabled) {
            DISetStatusBarHotspotEnabled(enabled);
            DIBubbleRefreshOnMain();
        });
        DIStartConfigObservation();
        //   4) 状态栏时钟热点 —— 没有它点时间永远不会弹气泡
        // 调试入口：notifyutil -p com.zhuifeng.dateinfo.ToggleBubble 可直接开/关气泡（不依赖点状态栏）
        static int dbgBubbleToken = 0;
        notify_register_dispatch("com.zhuifeng.dateinfo.ToggleBubble", &dbgBubbleToken,
                                 dispatch_get_main_queue(), ^(int token) {
            if (gDIBubble) {
                DIDismissBubble();
            } else {
                DIPresentBubble();
            }
        });

        DISetStatusBarHotspotEnabled(DIEnabled());
        DIInstallStatusBarHotspot(^{
            dispatch_async(dispatch_get_main_queue(), ^{
                if (gDIBubble) {
                    DIDismissBubble();
                } else {
                    DIPresentBubble();
                }
            });
        });
    }
}
