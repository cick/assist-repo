//
//  CACSuspendBar.m
//  悬浮底栏（图标胶囊）
//
//  ── 几条硬约束（都是踩过坑换来的）──
//   1) **绝不改 viewControllers**。iOS 16 的电话 App 有 5 个 tab，装配阶段过滤会改数量
//      且不改 selectedIndex，结果是空白页（0.9.213 已踩过）。这里只让原生 tabBar
//      `alpha = 0`（保留占位、不参与命中测试），切换仍走 `selectedIndex`，索引永远是对应的。
//   2) 原生 tabBar 只是透明，不移除、不 hidden —— 子页面的高度/安全区因此完全不变。
//   3) 胶囊自己画，图标用 SF Symbols；选中态靠 setSelectedIndex: 的 swizzle + 0.8s 兜底同步。
//   4) 任何一步异常都要能回到原生：总开关关掉立刻 alpha=1。
//

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CACSuspendBar.h"
#import "CACPrefs.h"
#import "CACDialerBG.h"   // ★ 0.9.285：拨号页深色背景时，胶囊要跟着换成深色材质/白图标

static NSString *const kSBPrefsNotify = @"com.dev.callassiststatusbar/prefs";
static const char kSBBarKey = 0;

#pragma mark - 日志

static void SBLog(NSString *fmt, ...) {
    @try {
        va_list ap;
        va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [sbar] %@\n", [NSDate date], msg];
        NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-suspendbar.log"];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
        if (!fh) {
            [line writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:NULL];
            return;
        }
        [fh seekToEndOfFile];
        [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    } @catch (NSException *e) {}
}

#pragma mark - 项类型

typedef NS_ENUM(NSInteger, SBKind) {
    SBKindUnknown = 0,
    SBKindRecents,
    SBKindContacts,
    SBKindKeypad,
    SBKindRecordings,
};

static NSString *SBHaystack(UIViewController *vc) {
    NSMutableString *hay = [NSMutableString string];
    UIViewController *c = vc;
    for (NSInteger guard = 0; c && guard < 6; guard++) {
        [hay appendFormat:@"%@ ", NSStringFromClass([c class])];
        [hay appendFormat:@"%@ ", c.tabBarItem.title ?: @""];
        [hay appendFormat:@"%@ ", c.title ?: @""];
        if ([c isKindOfClass:[UINavigationController class]]) {
            NSArray *stack = ((UINavigationController *)c).viewControllers;
            c = stack.firstObject;
            if (c) {
                [hay appendFormat:@"%@ ", NSStringFromClass([c class])];
                [hay appendFormat:@"%@ ", c.tabBarItem.title ?: @""];
                [hay appendFormat:@"%@ ", c.title ?: @""];
            }
            break;
        }
        break;
    }
    return hay;
}

static SBKind SBKindOf(UIViewController *vc) {
    if (!vc) return SBKindUnknown;
    NSString *hay = SBHaystack(vc);
    if ([hay containsString:@"Recents"] || [hay containsString:@"最近通话"]) return SBKindRecents;
    if ([hay containsString:@"Contact"] || [hay containsString:@"通讯录"]) return SBKindContacts;
    if ([hay containsString:@"Keypad"] || [hay containsString:@"拨号键盘"]) return SBKindKeypad;
    if ([hay containsString:@"Recordings"] || [hay containsString:@"录音"]) return SBKindRecordings;
    // 没换录音 Tab 时，第 4 项是系统语音留言 —— 同一个位置、同一个用途
    if ([hay containsString:@"Voicemail"] || [hay containsString:@"语音留言"]) return SBKindRecordings;
    if ([hay containsString:@"Favorites"] || [hay containsString:@"个人收藏"]) return SBKindUnknown;
    return SBKindUnknown;
}

static NSString *SBSymbol(SBKind k) {
    switch (k) {
        case SBKindRecents:    return @"clock.arrow.circlepath";
        case SBKindContacts:   return @"person.crop.circle";
        case SBKindKeypad:     return @"circle.grid.3x3.fill";
        case SBKindRecordings: return @"waveform";
        default:               return @"circle";
    }
}

static NSString *SBTitle(SBKind k) {
    switch (k) {
        case SBKindRecents:    return @"最近通话";
        case SBKindContacts:   return @"通讯录";
        case SBKindKeypad:     return @"拨号键盘";
        case SBKindRecordings: return @"录音文件";
        default:               return @"";
    }
}

static BOOL SBEnabled(SBKind k) {
    switch (k) {
        case SBKindRecents:    return [CACPrefs boolForKey:@"suspendTabRecents"    def:YES];
        case SBKindContacts:   return [CACPrefs boolForKey:@"suspendTabContacts"   def:YES];
        case SBKindKeypad:     return [CACPrefs boolForKey:@"suspendTabKeypad"     def:YES];
        case SBKindRecordings: return [CACPrefs boolForKey:@"suspendTabRecordings" def:YES];
        default:               return NO;
    }
}


#pragma mark - 菜单拖动排序（v0.9.295）

/// 偏好里的排序 id → kind（与设置页 CACOrderEditor.m 的 CACOrderKeyForItem 一致）
static SBKind SBKindFromOrderKey(NSString *key) {
    if ([key isEqualToString:@"recents"])    return SBKindRecents;
    if ([key isEqualToString:@"contacts"])   return SBKindContacts;
    if ([key isEqualToString:@"keypad"])     return SBKindKeypad;
    if ([key isEqualToString:@"recordings"]) return SBKindRecordings;
    return SBKindUnknown;
}
/// 读 suspendTabOrder（用户拖动后的顺序），归一化成 kind 数组；没写过时用默认顺序。
static NSArray<NSNumber *> *SBDesiredKinds(void) {
    NSArray *raw = [CACPrefs arrayForKey:@"suspendTabOrder" def:nil];
    NSMutableArray<NSNumber *> *out = [NSMutableArray array];
    if ([raw isKindOfClass:[NSArray class]]) {
        for (id x in raw) {
            if (![x isKindOfClass:[NSString class]]) continue;
            SBKind k = SBKindFromOrderKey(x);
            if (k == SBKindUnknown) continue;
            if ([out containsObject:@(k)]) continue;
            [out addObject:@(k)];
        }
    }
    // 默认顺序补齐缺失项：最近通话 → 通讯录 → 拨号键盘 → 录音文件
    for (NSNumber *n in @[@(SBKindRecents), @(SBKindContacts), @(SBKindKeypad), @(SBKindRecordings)]) {
        if (![out containsObject:n]) [out addObject:n];
    }
    return out;
}

#pragma mark - 胶囊视图

@interface CACSuspendBarView : UIView
@property (nonatomic, weak)   UITabBarController *owner;
@property (nonatomic, strong) UIVisualEffectView *blur;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, copy)   NSArray<NSNumber *> *indexes;
@property (nonatomic, assign) BOOL built;
@property (nonatomic, assign) BOOL darkLook;   // 当前胶囊是不是深色玻璃（避免反复重设 effect）
@end

@implementation CACSuspendBarView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor clearColor];
    self.autoresizingMask = UIViewAutoresizingNone;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.16;
    self.layer.shadowRadius = 14.0;
    self.layer.shadowOffset = CGSizeMake(0, 6);

    _blur = [[UIVisualEffectView alloc] initWithEffect:
             [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
    _blur.userInteractionEnabled = YES;
    _blur.clipsToBounds = YES;
    _blur.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_blur];

    _stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    _stack.axis = UILayoutConstraintAxisHorizontal;
    _stack.distribution = UIStackViewDistributionFillEqually;
    _stack.alignment = UIStackViewAlignmentFill;
    _stack.spacing = 0;
    [_blur.contentView addSubview:_stack];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = CGRectGetHeight(self.bounds);
    CGFloat w = CGRectGetWidth(self.bounds);
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds
                                                       cornerRadius:h / 2.0].CGPath;
    _blur.frame = self.bounds;
    _blur.layer.cornerRadius = h / 2.0;
    _stack.frame = CGRectMake(8.0, 6.0, MAX(0.0, w - 16.0), MAX(0.0, h - 12.0));
}

- (void)rebuild {
    for (UIView *v in [_stack.arrangedSubviews copy]) {
        [_stack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    UITabBarController *tbc = self.owner;
    NSArray<UIViewController *> *vcs = tbc.viewControllers;
    // ★ v0.9.295：先按 kind 建「vc 下标 → kind」表，再按用户拖动的顺序生成按钮。
    //   按钮 tag 仍是真实的 vc 下标，点击照旧走 selectedIndex，不影响跳转。
    NSMutableDictionary<NSNumber *, NSNumber *> *kindAtIndex = [NSMutableDictionary dictionary];
    for (NSUInteger i = 0; i < vcs.count; i++) {
        SBKind k = SBKindOf(vcs[i]);
        if (k != SBKindUnknown) kindAtIndex[@(i)] = @(k);
    }
    NSMutableArray<NSNumber *> *idx = [NSMutableArray array];
    for (NSNumber *kn in SBDesiredKinds()) {
        SBKind k = kn.integerValue;
        if (!SBEnabled(k)) continue;
        // 找到该 kind 对应的真实 vc 下标
        NSNumber *found = nil;
        for (NSNumber *i in kindAtIndex.allKeys) {
            if ([kindAtIndex[i] isEqualToNumber:kn]) { found = i; break; }
        }
        if (!found) continue;                    // 当前 tab 里没有这个入口
        NSUInteger real = found.unsignedIntegerValue;
        [idx addObject:found];

        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = 1000 + (NSInteger)real;
        UIImage *img = [UIImage systemImageNamed:SBSymbol(k)];
        if (!img) img = [UIImage systemImageNamed:@"circle"];
        [b setImage:img forState:UIControlStateNormal];
        b.tintColor = [UIColor secondaryLabelColor];
        b.accessibilityLabel = SBTitle(k);
        b.imageView.contentMode = UIViewContentModeScaleAspectFit;
        [b addTarget:self action:@selector(tapItem:) forControlEvents:UIControlEventTouchUpInside];
        [_stack addArrangedSubview:b];
    }
    self.indexes = idx;
    self.built = YES;
    [self setNeedsLayout];
    [self updateSelection];
    // v0.9.295：记录胶囊按钮的实际排列（便于验证拖动排序生效）
    {
        NSMutableArray *names = [NSMutableArray array];
        for (UIButton *b in _stack.arrangedSubviews) {
            if ([b isKindOfClass:[UIButton class]]) [names addObject:b.accessibilityLabel ?: @"?"];
        }
        SBLog(@"胶囊按钮顺序：%@", [names componentsJoinedByString:@" → "]);
    }
}

- (void)tapItem:(UIButton *)b {
    UITabBarController *tbc = self.owner;
    if (!tbc) return;
    NSInteger i = b.tag - 1000;
    if (i < 0 || i >= (NSInteger)tbc.viewControllers.count) return;
    NSInteger before = (NSInteger)tbc.selectedIndex;
    tbc.selectedIndex = (NSUInteger)i;
    [self updateSelection];
    @try {
        UIImpactFeedbackGenerator *g =
            [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [g impactOccurred];
    } @catch (NSException *e) {}
    if (before != i) SBLog(@"切到第 %ld 项（%@）", (long)i,
                           SBTitle(SBKindOf(tbc.viewControllers[(NSUInteger)i])));
}

- (void)updateSelection {
    UITabBarController *tbc = self.owner;
    NSInteger sel = tbc ? (NSInteger)tbc.selectedIndex : -1;

    // 只有「当前就在拨号键盘页 + 开了背景 + 背景偏暗」时才切成深色玻璃 + 白图标，
    // 其它页面（白底）必须保持原生浅色，否则图标会消失。
    BOOL darkPage = NO;
    if (sel >= 0 && sel < (NSInteger)tbc.viewControllers.count) {
        SBKind k = SBKindOf(tbc.viewControllers[(NSUInteger)sel]);
        if (k == SBKindKeypad && [CACPrefs boolForKey:@"dialerBGEnable" def:NO]) {
            CGFloat lum = CACDialerBGLastLuminance();
            darkPage = (lum >= 0.0 && lum < 0.55);
        }
    }
    if (darkPage != self.darkLook) {
        self.darkLook = darkPage;
        _blur.effect = [UIBlurEffect effectWithStyle:
                        darkPage ? UIBlurEffectStyleSystemUltraThinMaterialDark
                                 : UIBlurEffectStyleSystemThinMaterial];
    }

    UIColor *idle = darkPage ? [UIColor colorWithWhite:1.0 alpha:0.94]
                             : [UIColor secondaryLabelColor];
    UIColor *hot  = darkPage ? [UIColor colorWithRed:0.36 green:0.62 blue:1.0 alpha:1.0]
                             : [UIColor systemBlueColor];
    for (UIView *v in _stack.arrangedSubviews) {
        if (![v isKindOfClass:[UIButton class]]) continue;
        UIButton *b = (UIButton *)v;
        BOOL on = ((b.tag - 1000) == sel);
        b.tintColor = on ? hot : idle;
        b.transform = on ? CGAffineTransformMakeScale(1.08, 1.08) : CGAffineTransformIdentity;
    }
}

@end

#pragma mark - 查找 tab bar

static UITabBarController *SBFindIn(UIViewController *vc, NSInteger depth) {
    if (!vc || depth > 8) return nil;
    if ([vc isKindOfClass:[UITabBarController class]]) return (UITabBarController *)vc;
    UIViewController *p = vc.presentedViewController;
    if (p) {
        UITabBarController *t = SBFindIn(p, depth + 1);
        if (t) return t;
    }
    for (UIViewController *c in vc.childViewControllers) {
        UITabBarController *t = SBFindIn(c, depth + 1);
        if (t) return t;
    }
    return nil;
}

static UITabBarController *SBLiveTabBar(void) {
    @try {
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                    UITabBarController *t = SBFindIn(w.rootViewController, 0);
                    if (t) return t;
                }
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            UITabBarController *t = SBFindIn(w.rootViewController, 0);
            if (t) return t;
        }
#pragma clang diagnostic pop
    } @catch (NSException *e) {}
    return nil;
}

#pragma mark - 安装 / 刷新

static void SBApply(void) {
    UITabBarController *tbc = SBLiveTabBar();
    if (!tbc) return;

    BOOL on = [CACPrefs boolForKey:@"suspendBar" def:YES];
    CACSuspendBarView *bar = objc_getAssociatedObject(tbc, &kSBBarKey);

    if (!on) {
        if (tbc.tabBar.alpha < 1.0) {
            tbc.tabBar.alpha = 1.0;
            tbc.tabBar.userInteractionEnabled = YES;
            SBLog(@"总开关关闭，还原原生 tabBar");
        }
        if (bar) {
            [bar removeFromSuperview];
            objc_setAssociatedObject(tbc, &kSBBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }

    if (tbc.tabBar.alpha > 0.01) {
        tbc.tabBar.alpha = 0.0;             // 只透明，不改布局/不改数量
        tbc.tabBar.userInteractionEnabled = NO;
        SBLog(@"接管 tabBar（%lu 项）", (unsigned long)tbc.viewControllers.count);
    }

    if (!bar || bar.superview != tbc.view) {
        bar = [[CACSuspendBarView alloc] initWithFrame:CGRectZero];
        bar.owner = tbc;
        bar.built = NO;
        objc_setAssociatedObject(tbc, &kSBBarKey, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [tbc.view addSubview:bar];
    }
    bar.hidden = NO;
    if (!bar.built) [bar rebuild];
    else {
        // 开关变了：项数/索引可能变，重建一次（很轻）
        // ★ v0.9.295：want 必须带顺序比较 —— 只换顺序、项数不变时也要重建胶囊
        NSMutableArray<NSNumber *> *want = [NSMutableArray array];
        NSArray<UIViewController *> *vcs = tbc.viewControllers;
        NSMutableDictionary<NSNumber *, NSNumber *> *kindAt = [NSMutableDictionary dictionary];
        for (NSUInteger i = 0; i < vcs.count; i++) {
            SBKind k = SBKindOf(vcs[i]);
            if (k != SBKindUnknown) kindAt[@(i)] = @(k);
        }
        for (NSNumber *kn in SBDesiredKinds()) {
            if (!SBEnabled(kn.integerValue)) continue;
            for (NSNumber *i in kindAt.allKeys) {
                if ([kindAt[i] isEqualToNumber:kn]) { [want addObject:i]; break; }
            }
        }
        if (![want isEqualToArray:bar.indexes ?: @[]]) {
            [bar rebuild];
            SBLog(@"底栏项/顺序变化 → 重建（%lu 项）", (unsigned long)want.count);
        }
    }
    [bar updateSelection];

    CGFloat W = CGRectGetWidth(tbc.view.bounds);
    CGFloat H = CGRectGetHeight(tbc.view.bounds);
    if (W < 40.0 || H < 80.0) return;
    CGFloat sb = tbc.view.safeAreaInsets.bottom;
    if (sb < 1.0) sb = 8.0;                 // 无 home indicator 的机型
    CGFloat h = 52.0;
    CGFloat w = MIN(300.0, W - 48.0);
    CGFloat tabH = 49.0;
    CGFloat y = H - sb - tabH + (tabH - h) / 2.0;
    bar.frame = CGRectMake((W - w) / 2.0, y, w, h);
    [tbc.view bringSubviewToFront:bar];
    {
        static BOOL sOnce = NO;
        if (!sOnce) {
            sOnce = YES;
            SBLog(@"胶囊布局 frame=%@ 屏=%.0fx%.0f safeB=%.0f 项=%lu",
                  NSStringFromCGRect(bar.frame), W, H, sb, (unsigned long)bar.indexes.count);
        }
    }

    // 当前选中的项被关掉了 → 自动落到第一个可见项
    NSInteger sel = (NSInteger)tbc.selectedIndex;
    if (bar.indexes.count && ![bar.indexes containsObject:@(sel)]) {
        NSUInteger first = bar.indexes.firstObject.unsignedIntegerValue;
        if (first < tbc.viewControllers.count) {
            tbc.selectedIndex = first;
            [bar updateSelection];
            SBLog(@"当前项已被隐藏，自动切到第 %lu 项", (unsigned long)first);
        }
    }
}

#pragma mark - 选中态同步

static void (*gSBOrigSetSelected)(id, SEL, NSUInteger) = NULL;

static void SBCSetSelectedIndex(id self, SEL _cmd, NSUInteger idx) {
    if (gSBOrigSetSelected) gSBOrigSetSelected(self, _cmd, idx);
    @try {
        CACSuspendBarView *bar = objc_getAssociatedObject(self, &kSBBarKey);
        [bar updateSelection];
    } @catch (NSException *e) {}
}

static void SBSwizzle(Class cls, SEL sel, IMP imp, void **orig) {
    if (!cls || !sel) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    if (orig) *orig = (void *)method_getImplementation(m);
    method_setImplementation(m, imp);
}

#pragma mark - 偏好变化

static void SBRefreshAsync(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { SBApply(); } @catch (NSException *e) { SBLog(@"刷新异常 %@", e.reason); }
    });
}

static void SBPrefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name,
                           const void *object, CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    SBRefreshAsync();
}

void CACSuspendBarInstall(void) {
    static BOOL installed = NO;
    if (installed) return;

    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"";
    if (![bid isEqualToString:@"com.apple.mobilephone"] &&
        ![pname isEqualToString:@"MobilePhone"]) {
        return;
    }
    installed = YES;

    SBSwizzle([UITabBarController class], @selector(setSelectedIndex:),
              (IMP)SBCSetSelectedIndex, (void **)&gSBOrigSetSelected);

    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                    &SBPrefsChanged, (__bridge CFStringRef)kSBPrefsNotify,
                                    NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

    // 冷启动时 TabBar 装配晚于 %ctor，这里先补一次，再挂常驻定时器
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @try { SBApply(); } @catch (NSException *e) {}
    });

    [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:YES block:^(NSTimer *t) {
        (void)t;
        @autoreleasepool {
            @try { SBApply(); } @catch (NSException *e) {}
        }
    }];

    SBLog(@"已安装（suspendBar=%d）", (int)[CACPrefs boolForKey:@"suspendBar" def:YES]);
}
