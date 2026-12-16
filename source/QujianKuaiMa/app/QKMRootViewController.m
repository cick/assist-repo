//
//  QKMRootViewController.m — 取件快码 Assit / Author: AssitDev
//  查件首页：身份码 / 待取·查件 / 扫码 三组入口。
//
//  ── 3.2.0 ──
//   · 新增「扫码」分组（菜鸟扫一扫 / 丰巢柜机扫码），三组入口排版统一。
//   · 顶部改成一张渐变概览卡：待取件数、记录总数、最近更新。
//   · 卡片配色与悬浮窗一致：品牌色封面上叠品牌名字底纹。
//   · 底部留白按 safeArea + TabBar 高度计算，页脚不再被 TabBar 遮住。
//
//  ── 3.5.6 ──
//   · 设置从首页按钮升级为独立 Tab（见 main.m），首页不再放设置入口。
//

#import "QKMRootViewController.h"
#import "QKMConfig.h"
#import "QKMStore.h"
#import "QKMVisual.h"
#import "QKMScanViewController.h"
#import "QKMCodesViewController.h"
#import "QKMTransitViewController.h"
#import "QKMTransit.h"
#import <objc/runtime.h>

static UIColor *QKMBack(void)  { return [UIColor colorWithRed:0.957 green:0.969 blue:0.965 alpha:1.0]; }
static UIColor *QKMAccent(void){ return [UIColor colorWithRed:0.055 green:0.624 blue:0.557 alpha:1.0]; }
static UIColor *QKMInk(void)   { return [UIColor colorWithRed:0.071 green:0.125 blue:0.122 alpha:1.0]; }
static UIColor *QKMGray(void)  { return [UIColor colorWithRed:0.478 green:0.529 blue:0.522 alpha:1.0]; }
static UIColor *QKMAccentSoft(void) { return [UIColor colorWithRed:0.863 green:0.945 blue:0.925 alpha:1.0]; }

#pragma mark - 主界面
// 3.5.0：设置页整体搬到 QKMSettingsViewController.m（卡片化 + 配色主题 + 即时生效）。
// 3.5.6：设置入口升级为 TabBar 上的独立 Tab，首页不再跳设置。

@interface QKMRootViewController ()
- (void)buildContent;
@end

@implementation QKMRootViewController {
    UIScrollView *_scroll;
    QKMReorder *_reorder;
    CGFloat _usedTop;          // 上次排版用的安全区顶部
    BOOL _rebuildPending;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = QKMBack();
    _scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scroll.alwaysBounceVertical = YES;
    _scroll.showsVerticalScrollIndicator = NO;
    if (@available(iOS 11.0, *)) {
        _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    }
    [self.view addSubview:_scroll];
    // 3.5.0：设置页里一改开关（液态 / 在途 / 入口显示…），首页立刻按新状态重画，
    // 不需要等用户关掉设置页再回来。同一进程内走 NSNotification 最即时。
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(prefsDidChange)
                                                 name:QKMPrefsLocalNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)prefsDidChange {
    [QKMConfig reloadFromDisk];
    if (![self isViewLoaded]) return;
    [[QKMStore shared] reload];
    [self buildContent];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    [[QKMStore shared] reload];
    [self buildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self applySafeInsets];
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self applySafeInsets];
}

/// TabBar 是半透明的，scroll 会一直铺到屏幕底；不补留白，最后的页脚就会被压住。
///
/// 3.5.4：顶部不再靠 contentInset.top 顶。contentInset 只允许「多滚一段」，
/// 首帧 contentOffset 还是 0，于是 y=22 的概览卡会直接钻到状态栏底下，
/// 跟时间 / 信号图标糊在一起（用户截图反馈的就是这个）。改成排版时按安全区
/// 直接留白，contentInset 只负责底部。
- (void)applySafeInsets {
    CGFloat bottom = 0, top = 0;
    if (@available(iOS 11.0, *)) {
        bottom = self.view.safeAreaInsets.bottom;
        top = self.view.safeAreaInsets.top;
    }
    UIEdgeInsets in = UIEdgeInsetsMake(0, 0, bottom + 24, 0);
    _scroll.contentInset = in;
    _scroll.scrollIndicatorInsets = in;

    // 安全区是布局之后才准的：第一次排版用了保守值，这里发现真实值不同就重排一次
    if (top > 0 && fabs(top - _usedTop) > 1 && !_rebuildPending) {
        _usedTop = top;
        _rebuildPending = YES;
        __weak typeof(self) wself = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(wself) self = wself;
            if (!self) return;
            self->_rebuildPending = NO;
            [self buildContent];
        });
    }
}

- (UILabel *)label:(NSString *)text frame:(CGRect)f font:(UIFont *)font color:(UIColor *)color {
    UILabel *l = [[UILabel alloc] initWithFrame:f];
    l.text = text; l.font = font; l.textColor = color;
    [_scroll addSubview:l];
    return l;
}

- (void)sectionTitle:(NSString *)text y:(CGFloat)y {
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(22, y + 4, 3.5, 13)];
    bar.backgroundColor = QKMAccent();
    bar.layer.cornerRadius = 1.75;
    [_scroll addSubview:bar];
    [self label:text frame:CGRectMake(33, y, 300, 20)
           font:[UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]
          color:[UIColor colorWithRed:0.29 green:0.36 blue:0.35 alpha:1.0]];
}

/// 品牌渐变封面（液态风格开启时改成染色玻璃）
- (UIView *)coverCard:(CGRect)f color:(UIColor *)color {
    UIView *v = [[UIView alloc] initWithFrame:f];
    v.layer.cornerRadius = 20;
    v.clipsToBounds = YES;
    if ([QKMGlass onForTarget:1]) {
        // 3.5.6：App 端走可读玻璃（垫深色底），白字在低模糊量下也看得清
        [QKMGlass applyToView:v corner:20 tint:color readable:YES];
        return v;
    }
    v.backgroundColor = color;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.frame = CGRectMake(0, 0, f.size.width, f.size.height);
    g.colors = @[(id)[QKMTheme lighter:color amount:0.12].CGColor,
                 (id)[QKMTheme darker:color amount:0.28].CGColor];
    g.startPoint = CGPointMake(0, 0);
    g.endPoint = CGPointMake(1, 1);
    [v.layer insertSublayer:g atIndex:0];
    return v;
}

- (UIView *)whiteCard:(CGRect)f {
    UIView *v = [[UIView alloc] initWithFrame:f];
    if ([QKMGlass onForTarget:1]) {
        // 3.5.6：可读玻璃（垫白底），ink 深色字不再糊在背景里
        [QKMGlass applyToView:v corner:20 tint:nil readable:YES];
        return v;
    }
    v.backgroundColor = [UIColor whiteColor];
    v.layer.cornerRadius = 20;
    v.layer.shadowColor = [UIColor colorWithRed:0.20 green:0.35 blue:0.33 alpha:1.0].CGColor;
    v.layer.shadowOpacity = 0.07;
    v.layer.shadowRadius = 10;
    v.layer.shadowOffset = CGSizeMake(0, 3);
    return v;
}

- (void)attachTap:(UIView *)v entry:(QKMEntry *)e {
    v.userInteractionEnabled = YES;
    [v addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cardTapped:)]];
    objc_setAssociatedObject(v, "qkm_entry", e, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

/// 入口卡：style 0 = 品牌渐变（身份码 / 扫码），1 = 白卡（查件）
- (UIView *)addEntryCard:(QKMEntry *)e frame:(CGRect)f style:(NSInteger)style {
    UIColor *tint = e.badgeColor;
    BOOL glass = [QKMGlass onForTarget:1];
    UIView *v = nil;
    if (glass) {
        v = [[UIView alloc] initWithFrame:f];
        v.layer.cornerRadius = 20;
        v.clipsToBounds = YES;
        // 3.5.6：App 端可读玻璃
        [QKMGlass applyToView:v corner:20 tint:(style == 1 ? nil : tint) readable:YES];
    } else {
        v = (style == 1) ? [self whiteCard:f] : [self coverCard:f color:tint];
    }
    [_scroll addSubview:v];

    CGFloat w = f.size.width, h = f.size.height;
    UIColor *main = (style == 1) ? QKMInk() : [UIColor whiteColor];
    UIColor *sub = (style == 1) ? QKMGray() : [[UIColor whiteColor] colorWithAlphaComponent:0.78];

    // 品牌名文字底纹
    UILabel *wm = [[UILabel alloc] initWithFrame:CGRectMake(w - 92, h - 30, 84, 24)];
    wm.text = e.title;
    wm.font = [UIFont systemFontOfSize:16 weight:UIFontWeightHeavy];
    wm.textAlignment = NSTextAlignmentRight;
    wm.adjustsFontSizeToFitWidth = YES;
    wm.minimumScaleFactor = 0.5;
    // 3.5.4：水印加深一档。0.10 在白卡上几乎看不见（用户反馈「水印有点浅」）
    wm.textColor = (style == 1) ? [tint colorWithAlphaComponent:0.17]
                               : [[UIColor whiteColor] colorWithAlphaComponent:0.24];
    [v addSubview:wm];

    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(14, 14, 30, 30)];
    dot.backgroundColor = (style == 1) ? tint : [[UIColor whiteColor] colorWithAlphaComponent:0.22];
    dot.layer.cornerRadius = 15;
    [v addSubview:dot];

    UILabel *dl = [[UILabel alloc] initWithFrame:dot.bounds];
    dl.text = e.badge;
    dl.textColor = [UIColor whiteColor];
    dl.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    dl.textAlignment = NSTextAlignmentCenter;
    [dot addSubview:dl];

    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(52, 13, w - 66, 20)];
    t.text = e.title;
    t.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    t.textColor = main;
    t.adjustsFontSizeToFitWidth = YES;
    t.minimumScaleFactor = 0.72;
    [v addSubview:t];

    UILabel *s = [[UILabel alloc] initWithFrame:CGRectMake(52, 33, w - 66, 16)];
    s.text = e.subtitle;
    s.font = [UIFont systemFontOfSize:10];
    s.textColor = sub;
    s.adjustsFontSizeToFitWidth = YES;
    s.minimumScaleFactor = 0.78;
    [v addSubview:s];

    if (style == 2) {
        UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(14, h - 24, w - 28, 14)];
        hint.text = @"直达扫一扫";
        hint.font = [UIFont systemFontOfSize:9.5];
        hint.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.62];
        [v addSubview:hint];
    }

    UIImageView *ar = [[UIImageView alloc] initWithFrame:CGRectMake(w - 28, (h - 16) / 2, 16, 16)];
    UIImage *ch = nil;
    @try { ch = [UIImage systemImageNamed:(style == 2 ? @"qrcode.viewfinder" : @"chevron.right")]; }
    @catch (__unused NSException *e) {}
    ar.image = [ch imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    ar.tintColor = (style == 1) ? [QKMGray() colorWithAlphaComponent:0.7]
                                : [[UIColor whiteColor] colorWithAlphaComponent:0.72];
    [v addSubview:ar];

    [self attachTap:v entry:e];
    return v;
}

- (void)buildContent {
    [_scroll.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    CGFloat W = CGRectGetWidth(self.view.bounds);
    CGFloat pad = 18;
    CGFloat contentW = W - pad * 2;

    NSArray *records = [[QKMStore shared] records];
    NSUInteger pending = 0;
    NSDate *latest = nil;
    for (NSDictionary *r in records) {
        if (![r[QKMKeyDone] boolValue]) {
            pending++;
            if (!latest) latest = r[QKMKeyDate];
        }
    }

    // ── 顶部概览卡（渐变 + 文字遮罩）
    // 3.5.4：卡片从这里开始，必须落在状态栏下面。拿不到安全区时按 44 保守留白，
    // 真实安全区一到（刘海屏 59）applySafeInsets 会重排一次。
    CGFloat topPad = (_usedTop > 0 ? _usedTop : 44) + 12;
    CGFloat heroH = 154;
    UIView *hero = [self coverCard:CGRectMake(pad, topPad, contentW, heroH) color:QKMAccent()];
    hero.userInteractionEnabled = YES;
    [hero addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                     action:@selector(openCodesTab)]];
    [_scroll addSubview:hero];

    UILabel *wm = [[UILabel alloc] initWithFrame:CGRectMake(contentW - 168, heroH - 92, 150, 88)];
    wm.text = @"取件";
    wm.font = [UIFont systemFontOfSize:76 weight:UIFontWeightHeavy];
    wm.textAlignment = NSTextAlignmentRight;
    wm.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.14];
    [hero addSubview:wm];

    UIView *pill = [[UIView alloc] initWithFrame:CGRectMake(18, 18, 96, 22)];
    pill.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.18];
    pill.layer.cornerRadius = 11;
    [hero addSubview:pill];
    UILabel *pl = [[UILabel alloc] initWithFrame:pill.bounds];
    pl.text = @"ASSIT · 本机";
    pl.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightSemibold];
    pl.textColor = [UIColor whiteColor];
    pl.textAlignment = NSTextAlignmentCenter;
    [pill addSubview:pl];

    UILabel *big = [[UILabel alloc] initWithFrame:CGRectMake(18, 48, contentW - 36, 46)];
    big.text = [NSString stringWithFormat:@"%lu 件待取", (unsigned long)pending];
    big.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    big.textColor = [UIColor whiteColor];
    [hero addSubview:big];

    NSString *when = @"—";
    if (latest) {
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"MM-dd HH:mm";
        when = [f stringFromDate:latest];
    }
    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(18, 96, contentW - 36, 18)];
    sub.text = [NSString stringWithFormat:@"共 %lu 条记录 · 最近 %@ · 仅存本机",
                (unsigned long)records.count, when];
    sub.font = [UIFont systemFontOfSize:11.5];
    sub.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.82];
    [hero addSubview:sub];

    UIView *line = [[UIView alloc] initWithFrame:CGRectMake(18, 122, contentW - 36, 1)];
    line.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.16];
    [hero addSubview:line];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(18, 128, contentW - 140, 16)];
    hint.text = @"悬浮球角标 · 通知自动抓码";
    hint.font = [UIFont systemFontOfSize:10];
    hint.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.7];
    [hero addSubview:hint];

    // 3.5.4：整张卡可点，直达「取件」页；给个明确的入口文案，别让用户猜
    UILabel *go = [[UILabel alloc] initWithFrame:CGRectMake(contentW - 132, 127, 114, 18)];
    go.text = @"查看取件码 ›";
    go.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    go.textAlignment = NSTextAlignmentRight;
    go.textColor = [UIColor whiteColor];
    [hero addSubview:go];

    CGFloat y = CGRectGetMaxY(hero.frame) + 26;
    CGFloat gap = 10;
    CGFloat colW = (contentW - gap) / 2.0;

    // ── 排序模式提示
    if ([QKMConfig sortMode]) {
        UIView *tip = [[UIView alloc] initWithFrame:CGRectMake(pad, y, contentW, 38)];
        tip.backgroundColor = QKMAccentSoft();
        tip.layer.cornerRadius = 14;
        UILabel *tl = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, contentW - 28, 38)];
        tl.text = @"排序模式 · 长按卡片拖动，松手自动保存（重启仍生效）";
        tl.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
        tl.textColor = QKMAccent();
        [tip addSubview:tl];
        [_scroll addSubview:tip];
        y += 46;
    }

    NSMutableArray<UIView *> *cards = [NSMutableArray array];
    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    NSMutableArray<NSString *> *groups = [NSMutableArray array];

    NSArray *defs = @[@[@"identity", @"身份码 · 驿站扫码出示", @0, @84],
                      @[@"query",    @"待取 · 查件",            @1, @76],
                      @[@"scan",     @"扫码 · 本机直扫 / 直达 App", @2, @84]];

    for (NSArray *d in defs) {
        NSString *gk = d[0];
        NSArray<QKMEntry *> *es = [QKMConfig entriesForGroup:gk];
        if (!es.count) continue;
        NSInteger style = [d[2] integerValue];
        CGFloat hgt = [d[3] floatValue];

        [self sectionTitle:d[1] y:y];
        y += 28;

        for (NSUInteger i = 0; i < es.count; i++) {
            CGFloat x = pad + (i % 2) * (colW + gap);
            CGFloat cy = y + (i / 2) * (hgt + gap);
            UIView *card = [self addEntryCard:es[i] frame:CGRectMake(x, cy, colW, hgt) style:style];
            [cards addObject:card];
            [keys addObject:es[i].key];
            [groups addObject:gk];
        }
        y += ((es.count + 1) / 2) * (hgt + gap) + 10;
    }

    _reorder = nil;
    if ([QKMConfig sortMode] && cards.count > 1) {
        __weak typeof(self) wself = self;
        _reorder = [QKMReorder attachToHost:_scroll items:cards keys:keys groups:groups
                                   onCommit:^(NSArray<NSString *> *nk) {
            __strong typeof(wself) self = wself;
            if (!self) return;
            for (NSString *gk in @[@"identity", @"query", @"scan"]) {
                NSMutableArray *sub = [NSMutableArray array];
                for (NSUInteger i = 0; i < nk.count && i < groups.count; i++)
                    if ([groups[i] isEqualToString:gk]) [sub addObject:nk[i]];
                if (sub.count) [QKMConfig setOrder:sub forGroup:gk];
            }
            [QKMConfig postPrefsChanged];
        }];
    }

    // ── 在途快递（3.4.2）
    // 3.5.0：核心功能关掉后，首页这个入口也一起隐藏（与 App 在途 Tab、悬浮菜单同步）。
    if ([QKMTransit enabled]) {
        NSUInteger tn = [QKMTransit items].count;
        UIButton *tbtn = [UIButton buttonWithType:UIButtonTypeCustom];
        tbtn.frame = CGRectMake(pad, y + 6, contentW, 50);
        tbtn.backgroundColor = QKMAccentSoft();
        tbtn.layer.cornerRadius = 18;
        NSString *tt = tn ? [NSString stringWithFormat:@"在途快递 · %lu 单跟踪中", (unsigned long)tn]
                          : @"在途快递 · 运单轨迹";
        [tbtn setTitle:tt forState:UIControlStateNormal];
        [tbtn setTitleColor:QKMAccent() forState:UIControlStateNormal];
        tbtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        [tbtn addTarget:self action:@selector(openTransit) forControlEvents:UIControlEventTouchUpInside];
        [_scroll addSubview:tbtn];
        y += 50 + 10;
    }

    // ── 页脚（3.5.6：设置入口移到 TabBar，页脚直接跟在内容后面）
    y += 14;
    UILabel *foot = [[UILabel alloc] initWithFrame:CGRectMake(0, y, W, 18)];
    foot.text = [NSString stringWithFormat:@"v%@ · Author AssitDev · 本机数据，不联网", QKMVersionString];
    foot.font = [UIFont systemFontOfSize:10.5];
    foot.textColor = [UIColor colorWithRed:0.72 green:0.77 blue:0.76 alpha:1.0];
    foot.textAlignment = NSTextAlignmentCenter;
    [_scroll addSubview:foot];

    _scroll.contentSize = CGSizeMake(W, y + 56);
    [self applySafeInsets];
}

/// 3.5.4：顶部概览卡点一下 → 直接切到「取件」Tab
- (void)openCodesTab {
    UITabBarController *tb = self.tabBarController;
    if (!tb) return;
    for (UIViewController *vc in tb.viewControllers) {
        UIViewController *root = [vc isKindOfClass:[UINavigationController class]]
                                 ? [(UINavigationController *)vc viewControllers].firstObject : vc;
        if (![root isKindOfClass:[QKMCodesViewController class]]) continue;
        tb.selectedViewController = vc;
        return;
    }
}

/// 3.5.6：在途已是独立 Tab，首页这个入口直接切 Tab（不再弹没有 TabBar 的模态页，
/// 和设置入口升级是同一个道理）。找不到 Tab 时兜底弹模态。
- (void)openTransit {
    UITabBarController *tb = self.tabBarController;
    if (tb) {
        for (UIViewController *vc in tb.viewControllers) {
            UIViewController *root = [vc isKindOfClass:[UINavigationController class]]
                                     ? [(UINavigationController *)vc viewControllers].firstObject : vc;
            if (![root isKindOfClass:[QKMTransitViewController class]]) continue;
            tb.selectedViewController = vc;
            return;
        }
    }
    QKMTransitViewController *vc = [[QKMTransitViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

#pragma mark - 打开入口

- (void)cardTapped:(UITapGestureRecognizer *)g {
    QKMEntry *e = objc_getAssociatedObject(g.view, "qkm_entry");
    if (!e) return;
    // 「本机扫码」走摄像头，不跳第三方 App
    if ([e.key isEqualToString:@"s_local"]) { [self presentScanner]; return; }
    [self openEntry:e candidates:[QKMConfig candidateURLsForEntry:e] index:0];
}

#pragma mark - 本机扫码

- (void)presentScanner {
    if ([self.presentedViewController isKindOfClass:[QKMScanViewController class]]) return;
    QKMScanViewController *vc = [[QKMScanViewController alloc] init];
    __weak typeof(self) wself = self;
    vc.onFinish = ^(NSInteger added, NSString *code, NSString *raw) {
        if (added <= 0) return;
        [[QKMStore shared] reload];
        [QKMConfig postCodesChanged];
        [wself refreshData];
    };
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)refreshData {
    [[QKMStore shared] reload];
    [self buildContent];
}

- (void)openEntry:(QKMEntry *)e candidates:(NSArray<NSString *> *)cands index:(NSUInteger)i {
    if (i >= cands.count) { [self fallback:e]; return; }
    NSURL *u = [NSURL URLWithString:cands[i]];
    if (!u || !u.scheme.length) { [self openEntry:e candidates:cands index:i + 1]; return; }
    [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:^(BOOL ok) {
        if (!ok) dispatch_async(dispatch_get_main_queue(), ^{
            [self openEntry:e candidates:cands index:i + 1];
        });
    }];
}

- (void)fallback:(QKMEntry *)e {
    NSString *url = [QKMConfig urlForEntry:e];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:e.title
        message:[NSString stringWithFormat:@"无法打开：%@\n可能未安装对应 App，或该链接已失效。\n可以在「设置 → 入口链接」里改成完整深链或网页地址。", url]
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"复制链接" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [UIPasteboard generalPasteboard].string = url;
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"打开网页版" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSURL *w = [NSURL URLWithString:e.webURL];
        if (w) [[UIApplication sharedApplication] openURL:w options:@{} completionHandler:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
