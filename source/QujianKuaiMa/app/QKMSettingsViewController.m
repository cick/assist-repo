//
//  QKMSettingsViewController.m — 取件快码 Assit / Author: AssitDev
//
//  3.5.0 设置页重做（只动设置页外观与交互，其它页面保持原样）：
//   · 卡片化：每个板块一张圆角卡，板块各有自己的配色与图标，标题带药丸底。
//   · 三套配色主题：翡翠（默认）/ 多巴胺 / 静夜。换主题不仅换色，
//     板块顺序、卡片描边、是否用深色底也会一起变 —— 主题才有意义。
//   · 所有开关当场生效：改完不用退出设置页，首页 / TabBar / 悬浮菜单同步刷新。
//   · 「在途快递」总开关关掉后，下面的自动拉取与每个 App 的开关整组折叠。
//
//  3.5.6 排版升级（设置入口升级为独立 Tab，本页跟随重排）：
//   · 隐藏导航栏，改为杂志式大标题头部：品牌药丸 + 32pt 特粗「设置」+
//     一行说明 + 右侧当前主题徽标，头部底下一条发丝线收边。
//   · 分区头改成「圆角图标芯片 + 标题/副标题 + 右侧条目数」，数字用等宽字体。
//   · 卡片 20pt 圆角 + 柔和投影 + 发丝描边，浅色主题不再靠重描边压阵；
//     深色主题（静夜）投影收起，靠 0.8% 提亮区分层次。
//   · 字号层级重排：分区标题 15 Bold，行标题 15 Medium，说明 11，
//     数值统一等宽数字字体，页边距统一 16pt、卡片间距 10pt。
//

#import "QKMSettingsViewController.h"
#import "QKMConfig.h"
#import "QKMTransit.h"
#import "QKMVisual.h"
#import <objc/runtime.h>

#pragma mark - 板块

typedef NS_ENUM(NSInteger, QKMSetSection) {
    QKMSetSectionLook = 0,      // 外观：配色主题 / 液态 / 悬浮窗
    QKMSetSectionSwitch,        // 功能开关
    QKMSetSectionCapture,       // 抓码与排序
    QKMSetSectionTransit,       // 在途快递
    QKMSetSectionEntries,       // 入口显示与深链
    QKMSetSectionAbout          // 关于
};

typedef NS_ENUM(NSInteger, QKMRowKind) {
    QKMRowSwitch = 0,           // 右侧开关
    QKMRowSlider,               // 右侧滑杆 + 数值
    QKMRowField,                // 右侧输入框
    QKMRowDisclosure,           // 点按进入（右侧 chevron）
    QKMRowAction,               // 整行按钮（居中强调色）
    QKMRowSegment,              // 右侧分段控件
    QKMRowEntry,                // 入口行：右侧开关 + 点按改深链
    QKMRowValue,                // 只读一行（标题 + 说明）
    QKMRowTheme                 // 配色主题三选一（整宽色卡）
};

static UIColor *QKMC(uint32_t hex, CGFloat a) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0
                           green:((hex >> 8) & 0xFF) / 255.0
                            blue:(hex & 0xFF) / 255.0
                           alpha:a];
}

#pragma mark - 配色

@interface QKMSetPalette : NSObject
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, assign) BOOL dark;
@property (nonatomic, strong) UIColor *page, *card, *ink, *sub, *line, *accent;
+ (instancetype)palette;
- (UIColor *)colorFor:(QKMSetSection)s;
- (NSString *)name;
@end

@implementation QKMSetPalette
+ (instancetype)palette {
    QKMSetPalette *p = [[QKMSetPalette alloc] init];
    p.index = [QKMConfig uiTheme];
    if (p.index == 1) {
        p.page = QKMC(0xFFF5EC, 1); p.card = QKMC(0xFFFFFF, 1);
        p.ink = QKMC(0x2A1B3D, 1);  p.sub = QKMC(0x8B7C99, 1);
        p.line = QKMC(0xFFD8C4, 1); p.accent = QKMC(0xFF3D7F, 1);
        p.dark = NO;
    } else if (p.index == 2) {
        p.page = QKMC(0x0E1318, 1); p.card = QKMC(0x1A222B, 1);
        p.ink = QKMC(0xEDF3F6, 1);  p.sub = QKMC(0x8C9AA6, 1);
        p.line = QKMC(0x2A3541, 1); p.accent = QKMC(0x35D0B0, 1);
        p.dark = YES;
    } else {
        p.page = QKMC(0xF2F7F5, 1); p.card = QKMC(0xFFFFFF, 1);
        p.ink = QKMC(0x12211E, 1);  p.sub = QKMC(0x788682, 1);
        p.line = QKMC(0xE1EBE7, 1); p.accent = QKMC(0x0E9F8E, 1);
        p.dark = NO;
    }
    return p;
}
- (NSString *)name {
    return @[@"翡翠", @"多巴胺", @"静夜"][self.index];
}
- (UIColor *)colorFor:(QKMSetSection)s {
    if (self.index == 2) {
        switch (s) {
            case QKMSetSectionLook:    return QKMC(0x35D0B0, 1);
            case QKMSetSectionSwitch:  return QKMC(0x5B9DFF, 1);
            case QKMSetSectionCapture: return QKMC(0xFFB454, 1);
            case QKMSetSectionTransit: return QKMC(0xA78BFA, 1);
            case QKMSetSectionEntries: return QKMC(0x3DD6D0, 1);
            default:                   return QKMC(0x7C8894, 1);
        }
    }
    if (self.index == 1) {
        switch (s) {
            case QKMSetSectionLook:    return QKMC(0xFF9F1C, 1);
            case QKMSetSectionSwitch:  return QKMC(0xFF3D7F, 1);
            case QKMSetSectionCapture: return QKMC(0xF5B300, 1);
            case QKMSetSectionTransit: return QKMC(0x9B5DE5, 1);
            case QKMSetSectionEntries: return QKMC(0x00A6D6, 1);
            default:                   return QKMC(0x8D99AE, 1);
        }
    }
    switch (s) {
        case QKMSetSectionLook:    return QKMC(0x0E9F8E, 1);
        case QKMSetSectionSwitch:  return QKMC(0x2E7CF6, 1);
        case QKMSetSectionCapture: return QKMC(0xE0871F, 1);
        case QKMSetSectionTransit: return QKMC(0x7A5AF8, 1);
        case QKMSetSectionEntries: return QKMC(0x0F9BB0, 1);
        default:                   return QKMC(0x8A9691, 1);
    }
}
@end

#pragma mark - 主题色卡

/// 三张并排的主题卡：一张底色 + 一个强调色圆点 + 名称。
/// 用单独的容器做等分布局，免得在 cell 里算三种宽度。
@interface QKMThemePickRow : UIView
@property (nonatomic, strong) QKMSetPalette *pal;
@property (nonatomic, assign) NSInteger selected;
@property (nonatomic, weak) id target;
- (void)bake;
@end

@implementation QKMThemePickRow

- (void)bake {
    for (UIView *v in self.subviews.copy) [v removeFromSuperview];
    NSArray *names = @[@"翡翠", @"多巴胺", @"静夜"];
    NSArray *dots  = @[QKMC(0x0E9F8E, 1), QKMC(0xFF3D7F, 1), QKMC(0x35D0B0, 1)];
    NSArray *bgs   = @[QKMC(0xF2F7F5, 1), QKMC(0xFFF5EC, 1), QKMC(0x161C23, 1)];
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = 7300 + i;
        b.backgroundColor = bgs[i];
        b.layer.cornerRadius = 13;
        b.layer.borderWidth = (i == self.selected) ? 2.0 : 1.0;
        b.layer.borderColor = (i == self.selected)
            ? [(UIColor *)dots[i] CGColor]
            : [[self.pal line] colorWithAlphaComponent:self.pal.dark ? 0.9 : 0.7].CGColor;
        [b addTarget:self.target action:@selector(themeChipTapped:) forControlEvents:UIControlEventTouchUpInside];

        UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(9, 8, 13, 13)];
        dot.backgroundColor = dots[i];
        dot.layer.cornerRadius = 6.5;
        dot.userInteractionEnabled = NO;
        dot.tag = 7402;
        [b addSubview:dot];

        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(6, 24, 62, 14)];
        l.text = names[i];
        l.font = [UIFont systemFontOfSize:(i == self.selected ? 10.5 : 10) weight:UIFontWeightMedium];
        l.textColor = (i == 2) ? QKMC(0xE8F1F5, 0.92) : QKMC(0x2A1B3D, 0.82);
        l.textAlignment = NSTextAlignmentCenter;
        l.userInteractionEnabled = NO;
        l.tag = 7400;
        [b addSubview:l];

        if (i == self.selected) {
            UILabel *ok = [[UILabel alloc] initWithFrame:CGRectMake(34, 6, 16, 16)];
            ok.text = @"✓";
            ok.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
            ok.textColor = dots[i];
            ok.textAlignment = NSTextAlignmentCenter;
            ok.userInteractionEnabled = NO;
            ok.tag = 7401;
            [b addSubview:ok];
        }
        [self addSubview:b];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat gap = 8;
    CGFloat cw = MAX(40, (w - gap * 2) / 3.0);
    for (NSInteger i = 0; i < (NSInteger)self.subviews.count; i++) {
        UIView *b = self.subviews[i];
        b.frame = CGRectMake(i * (cw + gap), 0, cw, CGRectGetHeight(self.bounds));
        for (UIView *v in b.subviews) {
            if (v.tag == 7402)      v.frame = CGRectMake(8, 7, 12, 12);
            else if (v.tag == 7400) v.frame = CGRectMake(3, CGRectGetHeight(b.bounds) - 20,
                                                         CGRectGetWidth(b.bounds) - 6, 14);
            else if (v.tag == 7401) v.frame = CGRectMake(CGRectGetWidth(b.bounds) - 20, 5, 15, 15);
        }
    }
}

@end

#pragma mark - 卡片 cell

@interface QKMSetCell : UITableViewCell
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UILabel *cardTitle;
@property (nonatomic, strong) UILabel *cardSub;
@property (nonatomic, strong) UIView *rightBox;
@property (nonatomic, strong) UIView *blockBox;
@property (nonatomic, assign) BOOL showSub;
@property (nonatomic, assign) CGSize rightSize;
@property (nonatomic, assign) CGFloat blockHeight;
@end

@implementation QKMSetCell {
    UIView *_sep;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.backgroundColor = [UIColor clearColor];
    self.contentView.backgroundColor = [UIColor clearColor];
    self.selectionStyle = UITableViewCellSelectionStyleNone;

    // 3.5.6：20pt 圆角（与首页概览卡同族），阴影在 applyPalette 里按主题决定
    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.layer.cornerRadius = 20;
    _card.clipsToBounds = YES;
    [self.contentView addSubview:_card];

    _cardTitle = [[UILabel alloc] initWithFrame:CGRectZero];
    _cardTitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    _cardTitle.numberOfLines = 1;
    [_card addSubview:_cardTitle];

    _cardSub = [[UILabel alloc] initWithFrame:CGRectZero];
    _cardSub.font = [UIFont systemFontOfSize:11];
    // 3.5.2：一行就够，长说明自动缩字号。之前允许两行但只给 15pt 高度，
    // 第二行会画到下一张卡片上，看起来就是两段说明文字叠在一起。
    _cardSub.numberOfLines = 1;
    _cardSub.adjustsFontSizeToFitWidth = YES;
    _cardSub.minimumScaleFactor = 0.82;
    [_card addSubview:_cardSub];

    _sep = [[UIView alloc] initWithFrame:CGRectZero];
    [_card addSubview:_sep];
    return self;
}

// ★ 3.5.1 修复：rightBox / blockBox 之前只赋值没挂到层级上，
//   于是开关、滑杆、输入框、主题色卡全都不显示 —— 表现就是「设置项全没了」。
- (void)setRightBox:(UIView *)box {
    if (box == _rightBox) return;
    [_rightBox removeFromSuperview];
    _rightBox = box;
    if (box) [_card addSubview:box];
}

- (void)setBlockBox:(UIView *)box {
    if (box == _blockBox) return;
    [_blockBox removeFromSuperview];
    _blockBox = box;
    if (box) [_card addSubview:box];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.rightBox = nil;
    self.blockBox = nil;
    for (UIView *v in _card.subviews.copy) if (v.tag == 99001) [v removeFromSuperview];
    _showSub = NO; _blockHeight = 0; _rightSize = CGSizeZero;
    _cardTitle.text = nil; _cardSub.text = nil;
}

- (void)applyPalette:(QKMSetPalette *)p
             section:(QKMSetSection)sec
            position:(NSInteger)pos
              liquid:(BOOL)liquid {
    UIColor *accent = [p colorFor:sec];
    // 3.5.6：液态关掉时才拆模糊层；开着就原地复用 —— 拖强度滑杆 / 上下滚动
    // 复用 cell 时不再每次整卡重建 UIVisualEffectView
    if (!liquid) for (UIView *v in _card.subviews.copy) if (v.tag == 99001) [v removeFromSuperview];

    // 3.5.6：阴影统一在这里管理（换主题 / 复用都要先清掉旧的）
    _card.layer.shadowColor = nil;
    _card.layer.shadowOpacity = 0;
    _card.layer.shadowRadius = 0;

    if (liquid) {
        UIVisualEffectView *blur = (UIVisualEffectView *)[_card viewWithTag:99001];
        if (!blur) {
            blur = [[UIVisualEffectView alloc] init];
            blur.tag = 99001;
            blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            blur.userInteractionEnabled = NO;
            [_card insertSubview:blur atIndex:0];
        }
        blur.effect = [UIBlurEffect effectWithStyle:
            (p.dark ? UIBlurEffectStyleSystemThinMaterialDark
                    : UIBlurEffectStyleSystemThinMaterialLight)];
        blur.frame = _card.bounds;
        _card.backgroundColor = [p.card colorWithAlphaComponent:(p.dark ? 0.38 : 0.62)];
    } else {
        _card.backgroundColor = p.card;
        if (!p.dark) {
            // 浅色主题：柔和长投影替掉重描边，卡片轻轻浮在纸面上
            _card.layer.shadowColor = [UIColor colorWithRed:0.10 green:0.22 blue:0.20 alpha:1.0].CGColor;
            _card.layer.shadowOpacity = 0.07;
            _card.layer.shadowRadius = 14;
            _card.layer.shadowOffset = CGSizeMake(0, 5);
        }
    }

    // 描边只留发丝线（液态玻璃与深色主题用淡淡的色界，多巴胺保留它的撞色边）
    _card.layer.borderWidth = (p.index == 1) ? 1.4 : 0.8;
    _card.layer.borderColor = [accent colorWithAlphaComponent:
        (p.index == 1 ? 0.42 : (p.dark ? 0.30 : 0.10))].CGColor;

    if (pos == 0) {
        _card.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner |
                                    kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    } else if (pos == 1) {
        _card.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    } else if (pos == 3) {
        _card.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    } else {
        _card.layer.maskedCorners = 0;
    }

    _cardTitle.textColor = p.ink;
    _cardSub.textColor = p.sub;
    _sep.backgroundColor = [p.line colorWithAlphaComponent:p.dark ? 0.7 : 0.85];
    _sep.hidden = (pos == 3 || pos == 0);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.contentView.bounds);
    CGFloat h = CGRectGetHeight(self.contentView.bounds);
    // 3.5.6：页边距统一 16pt，卡片间隙由行高里的空隙给出
    _card.frame = CGRectMake(16, 0, w - 32, h);
    CGFloat cw = w - 32;

    CGFloat rightW = (self.rightBox && self.rightSize.width > 0) ? self.rightSize.width : 0;
    CGFloat textW = cw - 36 - (rightW > 0 ? rightW + 12 : 0);

    if (self.blockBox && self.blockHeight > 0) {
        self.blockBox.frame = CGRectMake(18, 36, cw - 36, self.blockHeight);
        _cardTitle.frame = CGRectMake(18, 12, cw - 36, 20);
        _cardSub.hidden = YES;
    } else if (self.showSub) {
        _cardTitle.frame = CGRectMake(18, 12, textW, 20);
        _cardSub.frame = CGRectMake(18, 34, textW, 15);
        _cardSub.hidden = NO;
    } else {
        _cardTitle.frame = CGRectMake(18, (h - 20) / 2.0, textW, 20);
        _cardSub.hidden = YES;
    }
    if (self.rightBox && rightW > 0) {
        CGFloat rh = self.rightSize.height;
        self.rightBox.frame = CGRectMake(cw - 18 - rightW, (h - rh) / 2.0, rightW, rh);
    }
    _sep.frame = CGRectMake(18, h - 0.5, cw - 36, 0.5);
}

@end

#pragma mark - 设置页

@interface QKMSettingsViewController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) QKMSetPalette *pal;
@property (nonatomic, strong) NSArray<NSDictionary *> *models;   // {sec, rows, footer}
@property (nonatomic, strong) UIView *hero;
@end

@implementation QKMSettingsViewController {
    BOOL _reloadScheduled;
    CGFloat _usedTop;      // 头部排版用的安全区顶部（首帧保守 44，真实值到了再刷新一次）
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"设置";
    self.table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    self.table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.table.showsVerticalScrollIndicator = NO;
    self.table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    if (@available(iOS 11.0, *)) {
        // 3.5.6：头部自己按安全区留白，不让系统再垫一层（和查件首页同一套做法）
        self.table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    }
    self.table.contentInset = UIEdgeInsetsMake(0, 0, 34, 0);
    [self.view addSubview:self.table];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(endEditingNow)];
    tap.cancelsTouchesInView = NO;
    [self.table addGestureRecognizer:tap];

    // 3.5.6：本页平时作为 Tab 常驻，不放「完成」；万一将来被模态弹出
    // （presentingViewController 非空）才补一个 Done，避免关不掉。
    if (self.navigationController.presentingViewController) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
    }

    // 本页自己改的开关也要立刻反映（同一进程内同步广播）
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(prefsDidChange)
                                                 name:QKMPrefsLocalNotification object:nil];
    [self reloadAll];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // 3.5.6：Tab 里常驻 → 自绘大标题头部，导航栏隐藏；模态场景（若有）保留系统栏
    if (!self.navigationController.presentingViewController) {
        [self.navigationController setNavigationBarHidden:YES animated:animated];
    }
    [QKMConfig reloadFromDisk];
    [self reloadAll];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self syncSafeTop];
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self syncSafeTop];
}

/// 安全区是布局之后才准的：第一次按 44 保守留白，真实值（刘海屏 59）一到就刷新头部
- (void)syncSafeTop {
    CGFloat top = 0;
    if (@available(iOS 11.0, *)) top = self.view.safeAreaInsets.top;
    if (top > 0 && fabs(top - _usedTop) > 1) {
        _usedTop = top;
        if (self.table && [self isViewLoaded]) self.table.tableHeaderView = [self tableHeaderView];
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self snapshotIfRequested];
}

#pragma mark 自检截图（只在 USB 目录里放了 shot.flag 时执行，正常使用不会触发）

- (NSString *)shotDir { return @"/var/mobile/Media/Downloads/QujianKuaiMa"; }

- (void)snapshotIfRequested {
    NSString *flag = [[self shotDir] stringByAppendingPathComponent:@"shot.flag"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:flag]) return;
    [[NSFileManager defaultManager] removeItemAtPath:flag error:nil];
    __weak typeof(self) wself = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(wself) self = wself;
        if (!self) return;
        [self writeShot:@"settings_top.png"];
        CGFloat maxY = MAX(0, self.table.contentSize.height - self.table.bounds.size.height
                              + self.table.contentInset.bottom);
        [self.table setContentOffset:CGPointMake(0, maxY) animated:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [self writeShot:@"settings_bottom.png"];
            NSInteger switches = 0, sliders = 0;
            for (UITableViewCell *c in self.table.visibleCells) {
                for (UIView *s in c.contentView.subviews) {
                    if ([s isKindOfClass:[UISwitch class]]) switches++;
                    if ([s isKindOfClass:[UISlider class]]) sliders++;
                    for (UIView *g in s.subviews) {
                        if ([g isKindOfClass:[UISwitch class]]) switches++;
                        if ([g isKindOfClass:[UISlider class]]) sliders++;
                    }
                }
            }
            NSString *info = [NSString stringWithFormat:
                @"设置页自检：板块=%lu 开关控件=%ld 滑杆=%ld 表格高度=%.0f\n",
                (unsigned long)self.models.count, (long)switches, (long)sliders,
                self.table.contentSize.height];
            [info writeToFile:[[self shotDir] stringByAppendingPathComponent:@"settings_check.txt"]
                   atomically:YES encoding:NSUTF8StringEncoding error:nil];
            [self dumpLayout];
        });
    });
}

- (void)writeShot:(NSString *)name {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:self.view.bounds.size];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [self.view drawViewHierarchyInRect:self.view.bounds afterScreenUpdates:YES];
    }];
    NSData *d = UIImagePNGRepresentation(img);
    [d writeToFile:[[self shotDir] stringByAppendingPathComponent:name] atomically:YES];
}

#pragma mark 版式自检（纯文本 dump，锁屏也能拿到真实 frame）

- (void)dumpLayout {
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"view=%@ table=%@ offset=%.1f size=%.0f\n",
        NSStringFromCGRect(self.view.bounds), NSStringFromCGRect(self.table.frame),
        self.table.contentOffset.y, self.table.contentSize.height];
    [out appendFormat:@"导航栏=%@\n", NSStringFromCGRect(self.navigationController.navigationBar.frame)];

    for (NSInteger s = 0; s < (NSInteger)self.models.count; s++) {
        QKMSetSection sec = (QKMSetSection)[self.models[s][@"sec"] integerValue];
        CGRect hr = [self.table rectForHeaderInSection:s];
        [out appendFormat:@"\n[S%ld %@] 头 y=%.1f h=%.1f 副=%@\n", (long)s,
            [self titleForSection:sec], hr.origin.y, hr.size.height,
            [self subtitleForSection:sec]];
        NSArray *rows = self.models[s][@"rows"];
        for (NSInteger r = 0; r < (NSInteger)rows.count; r++) {
            NSDictionary *m = rows[r];
            CGRect rr = [self.table rectForRowAtIndexPath:
                [NSIndexPath indexPathForRow:r inSection:s]];
            [out appendFormat:@"  R%ld y=%.1f..%.1f  %@ | %@\n", (long)r,
                rr.origin.y, CGRectGetMaxY(rr), m[@"title"] ?: @"", m[@"sub"] ?: @""];
        }
    }

    for (UITableViewCell *c in self.table.visibleCells) {
        NSIndexPath *ip = [self.table indexPathForCell:c];
        [out appendFormat:@"\nCELL s%ld r%ld frame=%@\n", (long)ip.section, (long)ip.row,
            NSStringFromCGRect(c.frame)];
        [self dumpViews:c.contentView depth:1 into:out];
    }

    [out writeToFile:[[self shotDir] stringByAppendingPathComponent:@"settings_tree.txt"]
           atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

- (void)dumpViews:(UIView *)v depth:(NSInteger)d into:(NSMutableString *)out {
    if (d > 6) return;
    NSString *pad = [@"" stringByPaddingToLength:(NSUInteger)(d * 2)
                                     withString:@" " startingAtIndex:0];
    for (UIView *s in v.subviews) {
        NSString *txt = nil;
        if ([s isKindOfClass:[UILabel class]]) txt = [(UILabel *)s text];
        else if ([s isKindOfClass:[UIButton class]])
            txt = [(UIButton *)s titleForState:UIControlStateNormal];
        else if ([s isKindOfClass:[UISwitch class]])
            txt = [(UISwitch *)s isOn] ? @"[switch on]" : @"[switch off]";
        [out appendFormat:@"%@%@ %@%@\n", pad, NSStringFromClass([s class]),
            NSStringFromCGRect(s.frame), txt.length ? [@" " stringByAppendingString:txt] : @""];
        [self dumpViews:s depth:d + 1 into:out];
    }
}

- (void)prefsDidChange {
    [QKMConfig reloadFromDisk];
    // 通知可能是在某个 UISwitch / UISlider 的 action 里同步发出的，
    // 此刻直接把表格拆掉重建容易踩到「控件正在派发事件」。
    // 挪到下一个 runloop 再刷，视觉上仍然是「点完立刻变」。
    if (_reloadScheduled) return;
    _reloadScheduled = YES;
    __weak typeof(self) wself = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(wself) self = wself;
        if (!self) return;
        self->_reloadScheduled = NO;
        [self reloadAll];
    });
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return (self.pal && self.pal.dark) ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent;
}

- (void)done {
    [self.view endEditing:YES];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)endEditingNow { [self.view endEditing:YES]; }

#pragma mark 板块顺序（主题不同，顺序不同）

- (NSArray<NSNumber *> *)sectionOrder {
    NSInteger t = self.pal.index;
    if (t == 1) {
        // 多巴胺：常用功能优先，外观往后
        return @[@(QKMSetSectionSwitch), @(QKMSetSectionTransit), @(QKMSetSectionLook),
                 @(QKMSetSectionCapture), @(QKMSetSectionEntries), @(QKMSetSectionAbout)];
    }
    if (t == 2) {
        // 静夜：先看外观，在途紧跟着
        return @[@(QKMSetSectionLook), @(QKMSetSectionTransit), @(QKMSetSectionSwitch),
                 @(QKMSetSectionEntries), @(QKMSetSectionCapture), @(QKMSetSectionAbout)];
    }
    return @[@(QKMSetSectionLook), @(QKMSetSectionSwitch), @(QKMSetSectionCapture),
             @(QKMSetSectionTransit), @(QKMSetSectionEntries), @(QKMSetSectionAbout)];
}

- (NSString *)titleForSection:(QKMSetSection)s {
    switch (s) {
        case QKMSetSectionLook:    return @"外观 · 主题";
        case QKMSetSectionSwitch:  return @"功能开关";
        case QKMSetSectionCapture: return @"抓码与排序";
        case QKMSetSectionTransit: return @"在途快递";
        case QKMSetSectionEntries: return @"入口显示与深链";
        default:                   return @"关于";
    }
}

- (NSString *)subtitleForSection:(QKMSetSection)s {
    switch (s) {
        case QKMSetSectionLook:    return @"配色 / 液态 / 悬浮窗";
        case QKMSetSectionSwitch:  return @"总开关与悬浮显示";
        case QKMSetSectionCapture: return @"关键词 · 保留天数 · 顺序";
        case QKMSetSectionTransit: return @"运单号与最新轨迹";
        case QKMSetSectionEntries: return @"开关控制显示，点按改链接";
        default:                   return @"作者与版本";
    }
}

- (NSString *)symbolForSection:(QKMSetSection)s {
    switch (s) {
        case QKMSetSectionLook:    return @"paintpalette.fill";
        case QKMSetSectionSwitch:  return @"switch.2";
        case QKMSetSectionCapture: return @"text.viewfinder";
        case QKMSetSectionTransit: return @"shippingbox.fill";
        case QKMSetSectionEntries: return @"link";
        default:                   return @"info.circle.fill";
    }
}

- (NSString *)footerForSection:(QKMSetSection)s {
    switch (s) {
        case QKMSetSectionLook:
            return @"配色主题只改这个设置页的配色与板块顺序。液态风格 = 系统模糊 + 高光 + 细描边，三个开关互不影响。";
        case QKMSetSectionSwitch:
            return @"「竖条霓虹悬浮」打开后圆形悬浮球隐藏，换成吸附边栏的霓虹灯条；「排序模式」打开后长按查件卡片即可拖动。";
        case QKMSetSectionCapture:
            return @"排序与入口显示都存在本机，重启 App / 注销都保持；新版本新增的入口会自动补在每组末尾。";
        case QKMSetSectionTransit:
            return @"关掉后：App 的在途 Tab、悬浮菜单的在途胶囊、首页在途入口会同时隐藏，下面的自动拉取也一起折叠。";
        case QKMSetSectionEntries:
            return @"深链逐条尝试 → 拉起目标 App → 网页兜底。多个候选可用 || 分隔。关掉的入口在查件页、悬浮窗、App 里都不再显示。";
        default:
            return @"取件快码 Assit · Author AssitDev · 数据只写本机，不上传。";
    }
}

#pragma mark 行模型

- (NSDictionary *)switchRow:(NSString *)title sub:(NSString *)sub key:(NSString *)key on:(BOOL)on {
    return @{ @"kind": @(QKMRowSwitch), @"title": title, @"sub": sub ?: @"",
              @"key": key, @"on": @(on), @"h": @(sub.length ? 64 : 56) };
}

- (NSDictionary *)actionRow:(NSString *)title ident:(NSString *)ident {
    return @{ @"kind": @(QKMRowAction), @"title": title, @"ident": ident, @"h": @52 };
}

- (NSDictionary *)sliderRow:(NSString *)title key:(NSString *)key
                        min:(CGFloat)mn max:(CGFloat)mx value:(CGFloat)v decimals:(NSInteger)dec {
    return @{ @"kind": @(QKMRowSlider), @"title": title, @"key": key,
              @"min": @(mn), @"max": @(mx), @"value": @(v), @"dec": @(dec), @"h": @56 };
}

- (NSArray<NSDictionary *> *)rowsForSection:(QKMSetSection)s {
    NSMutableArray *rows = [NSMutableArray array];

    if (s == QKMSetSectionLook) {
        [rows addObject:@{ @"kind": @(QKMRowTheme), @"title": @"配色主题",
                           @"key": @"uiTheme", @"h": @96 }];
        [rows addObject:[self switchRow:@"启用液态风格" sub:@"模糊 + 高光 + 描边"
                                    key:@"liquid" on:[QKMConfig liquidEnabled]]];
        [rows addObject:[self switchRow:@"悬浮窗液态" sub:@"悬浮球 / 悬浮窗 / 面板"
                                    key:@"liquidFloat" on:[QKMConfig liquidFloat]]];
        [rows addObject:[self switchRow:@"App 液态" sub:@"桌面 App 的卡片与背景（设置页也会跟着变）"
                                    key:@"liquidApp" on:[QKMConfig liquidApp]]];
        [rows addObject:[self sliderRow:@"玻璃强度" key:@"liquidStrength" min:0.15 max:1.0
                                  value:[QKMConfig liquidStrength] decimals:2]];
        [rows addObject:[self sliderRow:@"模糊量" key:@"liquidBlur" min:0.15 max:1.0
                                  value:[QKMConfig liquidBlur] decimals:2]];
        [rows addObject:[self sliderRow:@"圆角" key:@"liquidCorner" min:8 max:34
                                  value:[QKMConfig liquidCorner] decimals:0]];
        [rows addObject:@{ @"kind": @(QKMRowSegment), @"title": @"悬浮窗主题",
                           @"key": @"themeMode",
                           @"items": @[@"浅色", @"深色", @"跟随"], @"sel": @([QKMConfig themeMode]),
                           @"h": @56 }];
        [rows addObject:[self sliderRow:@"悬浮球透明度" key:@"bubbleOpacity" min:0.35 max:1.0
                                  value:[QKMConfig bubbleOpacity] decimals:2]];
        // 3.5.6：竖条和悬浮球是两种形态，透明度分开调
        [rows addObject:[self sliderRow:@"竖条透明度" key:@"dockOpacity" min:0.35 max:1.0
                                  value:[QKMConfig dockOpacity] decimals:2]];
        return rows;
    }

    if (s == QKMSetSectionSwitch) {
        [rows addObject:[self switchRow:@"总开关" sub:@"一键停用所有插件功能"
                                    key:@"master" on:[QKMConfig masterEnabled]]];
        [rows addObject:[self switchRow:@"桌面悬浮球" sub:@"SpringBoard 上带待取角标"
                                    key:@"bubble" on:[QKMConfig bubbleEnabled]]];
        [rows addObject:[self switchRow:@"竖条霓虹悬浮" sub:@"关掉悬浮球，换成吸附边栏的霓虹竖条"
                                    key:@"dock" on:[QKMConfig dockEnabled]]];
        [rows addObject:[self switchRow:@"显示悬浮菜单" sub:@"悬浮窗底部的 全部 / 待取 / 已取 胶囊条"
                                    key:@"menu" on:[QKMConfig floatMenuEnabled]]];
        [rows addObject:[self switchRow:@"通知自动抓码" sub:@"短信 / 配送通知自动收进取件码"
                                    key:@"capture" on:[QKMConfig autoCapture]]];
        [rows addObject:[self switchRow:@"新码顶部横幅" sub:@"收到新码时顶部弹出提示"
                                    key:@"banner" on:[QKMConfig bannerEnabled]]];
        [rows addObject:[self switchRow:@"排序模式" sub:@"打开后长按卡片拖动排序"
                                    key:@"sort" on:[QKMConfig sortMode]]];
        // 3.5.2：待取提醒（正文无码）→ 自动进丰巢把订单详情里的真码取回来
        [rows addObject:[self switchRow:@"待取自动取详情"
                                    sub:@"推送没带码时，自动进丰巢 / 菜鸟读订单详情补齐取件码与柜机格口"
                                    key:@"hiveAuto" on:[QKMConfig hiveAuto]]];
        return rows;
    }

    if (s == QKMSetSectionCapture) {
        [rows addObject:@{ @"kind": @(QKMRowField), @"title": @"保留天数",
                           @"sub": @"超期记录自动清理", @"key": @"keepDays",
                           @"value": [NSString stringWithFormat:@"%ld", (long)[QKMConfig keepDays]],
                           @"h": @64 }];
        NSString *kw = [QKMConfig customKeywords];
        [rows addObject:@{ @"kind": @(QKMRowDisclosure), @"title": @"自定义关键词",
                           @"sub": @"命中这些词后面跟的码也会被抓进来",
                           @"detail": kw.length ? kw : @"未设置 · 点按添加",
                           @"ident": @"keywords", @"h": @64 }];
        [rows addObject:[self actionRow:@"恢复默认排序" ident:@"resetOrder"]];
        [rows addObject:[self actionRow:@"恢复全部入口显示" ident:@"resetVisibility"]];
        return rows;
    }

    if (s == QKMSetSectionTransit) {
        BOOL on = [QKMTransit enabled];
        [rows addObject:[self switchRow:@"在途快递"
                                    sub:(on ? @"已开启 · 短信 / 通知 / App 里的运单号都会跟踪"
                                            : @"已关闭 · 在途 Tab、悬浮菜单胶囊、首页入口一并隐藏")
                                    key:@"transit" on:on]];
        if (!on) return rows;      // 关掉 = 下面整组折叠

        [rows addObject:[self switchRow:@"自动拉取 App 单号" sub:@"总开关：关掉后所有 App 都不再自动找单号"
                                    key:@"autoPull" on:[QKMTransit autoPullEnabled]]];
        NSArray<NSDictionary *> *srcs = [QKMTransit pullSources];
        for (NSDictionary *d in srcs) {
            BOOL srcOn = [d[@"on"] boolValue];
            [rows addObject:[self switchRow:d[@"name"]
                                        sub:(srcOn ? @"正在读这个 App 的物流缓存" : @"不读这个 App 的任何数据")
                                        key:[@"pull." stringByAppendingString:d[@"bundle"] ?: @""]
                                         on:srcOn]];
        }
        BOOL allOn = YES;
        for (NSDictionary *d in srcs) if (![d[@"on"] boolValue]) allOn = NO;
        [rows addObject:[self actionRow:allOn ? @"全部关闭（一个 App 都不拉）"
                                             : @"全部开启（覆盖所有快递 App）"
                                    ident:@"pullAll"]];
        [rows addObject:[self actionRow:[NSString stringWithFormat:@"立即刷新轨迹 · 已跟踪 %lu 单",
                                         (unsigned long)[QKMTransit items].count]
                                    ident:@"refreshTransit"]];
        return rows;
    }

    if (s == QKMSetSectionEntries) {
        NSArray<QKMEntry *> *all = [QKMConfig allEntries];
        for (QKMEntry *e in all) {
            BOOL hidden = [QKMConfig entryHidden:e.key];
            [rows addObject:@{ @"kind": @(QKMRowEntry), @"title": e.title,
                               @"sub": hidden ? @"已关闭 · 查件页与悬浮窗都不再显示"
                                              : [QKMConfig urlForEntry:e],
                               @"key": [@"entry." stringByAppendingString:e.key],
                               @"ident": e.key, @"on": @(!hidden), @"h": @64 }];
        }
        [rows addObject:[self actionRow:@"恢复默认链接" ident:@"resetURLs"]];
        return rows;
    }

    [rows addObject:@{ @"kind": @(QKMRowValue), @"title": @"取件快码 Assit",
                       @"sub": [NSString stringWithFormat:@"v%@ · 本地测试版 · Author AssitDev",
                                QKMVersionString], @"h": @64 }];
    return rows;
}

#pragma mark 重载

- (void)reloadAll {
    self.pal = [QKMSetPalette palette];
    NSMutableArray *arr = [NSMutableArray array];
    for (NSNumber *n in [self sectionOrder]) {
        QKMSetSection s = (QKMSetSection)n.integerValue;
        [arr addObject:@{ @"sec": @(s),
                          @"rows": [self rowsForSection:s],
                          @"footer": [self footerForSection:s] }];
    }
    self.models = arr;
    [self applyChrome];
    self.table.tableHeaderView = [self tableHeaderView];
    [self.table reloadData];
}

- (void)applyChrome {
    QKMSetPalette *p = self.pal;
    self.view.backgroundColor = p.page;
    self.table.backgroundColor = p.page;
    self.table.separatorColor = [UIColor clearColor];
    // 3.5.6：导航栏平时隐藏（自绘头部），只留模态兜底场景的着色
    self.navigationController.navigationBar.translucent = YES;
    self.navigationController.navigationBar.barTintColor = p.page;
    self.navigationController.navigationBar.tintColor = p.accent;
    [self.navigationController.navigationBar setTitleTextAttributes:
        @{ NSForegroundColorAttributeName: p.ink }];
    if (@available(iOS 13.0, *)) {
        UINavigationBarAppearance *ap = [[UINavigationBarAppearance alloc] init];
        [ap configureWithTransparentBackground];
        ap.backgroundColor = [p.page colorWithAlphaComponent:0.94];
        ap.titleTextAttributes = @{ NSForegroundColorAttributeName: p.ink };
        self.navigationController.navigationBar.standardAppearance = ap;
        self.navigationController.navigationBar.scrollEdgeAppearance = ap;
    }
    [self setNeedsStatusBarAppearanceUpdate];
}

#pragma mark 顶部大标题（3.5.6 杂志式头部）

/// 品牌药丸：ASSIT · 偏好中心（带字距，压在强调色淡底上）
- (UIView *)brandPillWithAccent:(UIColor *)accent {
    UIView *pill = [[UIView alloc] initWithFrame:CGRectMake(20, 0, 148, 24)];
    pill.backgroundColor = [accent colorWithAlphaComponent:0.12];
    pill.layer.cornerRadius = 12;
    UILabel *pl = [[UILabel alloc] initWithFrame:pill.bounds];
    pl.text = @"ASSIT · 偏好中心";
    pl.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightSemibold];
    pl.textColor = accent;
    pl.textAlignment = NSTextAlignmentCenter;
    pl.layer.masksToBounds = YES;
    [pill addSubview:pl];
    return pill;
}

- (UIView *)tableHeaderView {
    CGFloat W = CGRectGetWidth(self.table.bounds);
    if (W < 1) W = CGRectGetWidth(self.view.bounds);
    CGFloat topPad = (_usedTop > 0 ? _usedTop : 44) + 18;
    CGFloat heroH = topPad + 128;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, heroH)];

    QKMSetPalette *p = self.pal;
    CGFloat x = 20;

    // 品牌药丸
    UIView *pill = [self brandPillWithAccent:p.accent];
    pill.frame = CGRectMake(x, topPad, 148, 24);
    [v addSubview:pill];

    // 特粗大标题（一行大字压住整个头部）
    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(x, topPad + 30, W - x - 132, 44)];
    t.text = @"设置";
    t.font = [UIFont systemFontOfSize:32 weight:UIFontWeightHeavy];
    t.textColor = p.ink;
    [v addSubview:t];

    // 右上：当前主题徽标（圆点 + 主题名），点了跳到「外观」分区
    UIButton *theme = [UIButton buttonWithType:UIButtonTypeCustom];
    theme.frame = CGRectMake(W - 132, topPad + 40, 112, 28);
    theme.backgroundColor = [p.accent colorWithAlphaComponent:(p.dark ? 0.16 : 0.10)];
    theme.layer.cornerRadius = 14;
    NSString *tn = [NSString stringWithFormat:@"● %@", [p name]];
    [theme setTitle:tn forState:UIControlStateNormal];
    [theme setTitleColor:p.accent forState:UIControlStateNormal];
    theme.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    [theme addTarget:self action:@selector(scrollToLookSection) forControlEvents:UIControlEventTouchUpInside];
    [v addSubview:theme];

    // 一行说明
    UILabel *s = [[UILabel alloc] initWithFrame:CGRectMake(x, topPad + 80, W - x - 20, 18)];
    s.text = @"所有开关点完即生效 · 数据仅存本机";
    s.font = [UIFont systemFontOfSize:12];
    s.textColor = p.sub;
    [v addSubview:s];

    // 底部发丝线收边
    UIView *rule = [[UIView alloc] initWithFrame:CGRectMake(x, heroH - 14, W - x - 20, 0.5)];
    rule.backgroundColor = [p.line colorWithAlphaComponent:(p.dark ? 0.8 : 1.0)];
    [v addSubview:rule];
    return v;
}

/// 点主题徽标 → 滚到「外观 · 主题」分区
- (void)scrollToLookSection {
    for (NSInteger s = 0; s < (NSInteger)self.models.count; s++) {
        if ((QKMSetSection)[self.models[s][@"sec"] integerValue] == QKMSetSectionLook) {
            [self.table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:s]
                              atScrollPosition:UITableViewScrollPositionTop animated:YES];
            return;
        }
    }
}

#pragma mark 表格

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return (NSInteger)self.models.count; }

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)[self.models[s][@"rows"] count];
}

- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = self.models[ip.section][@"rows"][ip.row];
    return [row[@"h"] doubleValue];
}

- (UIView *)tableView:(UITableView *)t viewForHeaderInSection:(NSInteger)s {
    QKMSetSection sec = (QKMSetSection)[self.models[s][@"sec"] integerValue];
    UIColor *accent = [self.pal colorFor:sec];
    CGFloat H = [self tableView:t heightForHeaderInSection:s];
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(t.bounds), H)];

    // 3.5.6 排版：圆角图标芯片 + 标题/副标题 + 右侧等宽条目数。
    // 竖直方向：芯片 28pt 居中；标题 8..28、副标题 30..46。
    UIView *chip = [[UIView alloc] initWithFrame:CGRectMake(20, (H - 28) / 2.0, 28, 28)];
    chip.backgroundColor = [accent colorWithAlphaComponent:(self.pal.dark ? 0.22 : 0.13)];
    chip.layer.cornerRadius = 9;
    [v addSubview:chip];

    UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake(6.5, 6.5, 15, 15)];
    UIImage *img = nil;
    @try { img = [UIImage systemImageNamed:[self symbolForSection:sec]]; } @catch (__unused NSException *e) {}
    icon.image = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    icon.tintColor = accent;
    [chip addSubview:icon];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(60, 8, 210, 20)];
    title.text = [self titleForSection:sec];
    title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    title.textColor = self.pal.ink;
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.85;
    [v addSubview:title];

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(60, 30, 210, 15)];
    sub.text = [self subtitleForSection:sec];
    sub.font = [UIFont systemFontOfSize:10.5];
    sub.textColor = self.pal.sub;
    [v addSubview:sub];

    // 右侧条目数：等宽数字，一眼能看出这组有几个开关
    UILabel *count = [[UILabel alloc] initWithFrame:CGRectMake(CGRectGetWidth(v.bounds) - 96, (H - 18) / 2.0, 76, 18)];
    count.text = [NSString stringWithFormat:@"%lu 项", (unsigned long)[self.models[s][@"rows"] count]];
    count.font = [UIFont monospacedDigitSystemFontOfSize:10.5 weight:UIFontWeightMedium];
    count.textColor = [self.pal.sub colorWithAlphaComponent:0.9];
    count.textAlignment = NSTextAlignmentRight;
    count.adjustsFontSizeToFitWidth = YES;
    [v addSubview:count];
    return v;
}

- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { return 64; }

- (UIView *)tableView:(UITableView *)t viewForFooterInSection:(NSInteger)s {
    CGFloat W = CGRectGetWidth(t.bounds);
    CGFloat H = [self tableView:t heightForFooterInSection:s];
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, H)];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(20, 6, W - 40, MAX(12, H - 10))];
    l.text = self.models[s][@"footer"];
    l.font = [UIFont systemFontOfSize:10.5];
    l.textColor = [self.pal.sub colorWithAlphaComponent:0.92];
    l.numberOfLines = 0;
    l.tag = 8800;
    [v addSubview:l];
    return v;
}

- (CGFloat)tableView:(UITableView *)t heightForFooterInSection:(NSInteger)s {
    NSString *txt = self.models[s][@"footer"];
    CGFloat W = CGRectGetWidth(t.bounds) - 40;
    CGRect r = [txt boundingRectWithSize:CGSizeMake(W, 200)
                                 options:NSStringDrawingUsesLineFragmentOrigin
                              attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:10.5] }
                                 context:nil];
    return MAX(18, ceil(r.size.height) + 14);
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *m = self.models[ip.section];
    QKMSetSection sec = (QKMSetSection)[m[@"sec"] integerValue];
    NSArray *rows = m[@"rows"];
    NSDictionary *row = rows[ip.row];
    QKMRowKind kind = (QKMRowKind)[row[@"kind"] integerValue];

    QKMSetCell *c = [t dequeueReusableCellWithIdentifier:@"qkm-set-cell"];
    if (!c) c = [[QKMSetCell alloc] initWithStyle:UITableViewCellStyleDefault
                                   reuseIdentifier:@"qkm-set-cell"];

    NSInteger pos = 0;
    if (rows.count == 1) pos = 0;
    else if (ip.row == 0) pos = 1;
    else if (ip.row == (NSInteger)rows.count - 1) pos = 3;
    else pos = 2;

    BOOL liquid = [QKMConfig liquidEnabled] && [QKMConfig liquidApp];
    [c applyPalette:self.pal section:sec position:pos liquid:liquid];
    UIColor *accent = [self.pal colorFor:sec];
    c.cardTitle.text = row[@"title"];
    c.showSub = [(NSString *)row[@"sub"] length] > 0;
    c.cardSub.text = row[@"sub"];

    switch (kind) {
        case QKMRowSwitch: {
            UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(0, 0, 51, 31)];
            sw.transform = CGAffineTransformMakeScale(0.88, 0.88);
            sw.onTintColor = accent;
            sw.on = [row[@"on"] boolValue];
            objc_setAssociatedObject(sw, "qkm_key", row[@"key"], OBJC_ASSOCIATION_COPY_NONATOMIC);
            [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
            c.rightBox = sw;
            c.rightSize = CGSizeMake(46, 30);
            break;
        }
        case QKMRowEntry: {
            UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 120, 30)];
            UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(0, 0, 51, 31)];
            sw.transform = CGAffineTransformMakeScale(0.86, 0.86);
            sw.onTintColor = accent;
            sw.on = [row[@"on"] boolValue];
            objc_setAssociatedObject(sw, "qkm_key", row[@"key"], OBJC_ASSOCIATION_COPY_NONATOMIC);
            [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
            [box addSubview:sw];

            UIImageView *chev = [[UIImageView alloc] initWithFrame:CGRectMake(64, 7, 16, 16)];
            UIImage *img = nil;
            @try { img = [UIImage systemImageNamed:@"chevron.right"]; } @catch (__unused NSException *e) {}
            chev.image = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            chev.tintColor = [self.pal.sub colorWithAlphaComponent:0.6];
            [box addSubview:chev];
            c.rightBox = box;
            c.rightSize = CGSizeMake(80, 30);
            break;
        }
        case QKMRowSlider: {
            UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 154, 30)];
            UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 110, 30)];
            sl.minimumValue = [row[@"min"] doubleValue];
            sl.maximumValue = [row[@"max"] doubleValue];
            sl.value = [row[@"value"] doubleValue];
            sl.minimumTrackTintColor = accent;
            sl.maximumTrackTintColor = [self.pal.line colorWithAlphaComponent:0.8];
            objc_setAssociatedObject(sl, "qkm_key", row[@"key"], OBJC_ASSOCIATION_COPY_NONATOMIC);
            objc_setAssociatedObject(sl, "qkm_dec", row[@"dec"], OBJC_ASSOCIATION_COPY_NONATOMIC);
            [sl addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
            [sl addTarget:self action:@selector(sliderDone:) forControlEvents:
                UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
            [box addSubview:sl];

            UILabel *v = [[UILabel alloc] initWithFrame:CGRectMake(114, 5, 40, 20)];
            v.tag = 7700;
            NSInteger dec = [row[@"dec"] integerValue];
            v.text = [NSString stringWithFormat:(dec == 0 ? @"%.0f" : @"%.2f"), [row[@"value"] doubleValue]];
            v.font = [UIFont monospacedDigitSystemFontOfSize:10.5 weight:UIFontWeightMedium];
            v.textColor = self.pal.sub;
            v.textAlignment = NSTextAlignmentRight;
            [box addSubview:v];
            c.rightBox = box;
            c.rightSize = CGSizeMake(154, 30);
            break;
        }
        case QKMRowField: {
            UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 74, 30)];
            tf.borderStyle = UITextBorderStyleNone;
            tf.backgroundColor = [accent colorWithAlphaComponent:(self.pal.dark ? 0.22 : 0.10)];
            tf.layer.cornerRadius = 10;
            tf.keyboardType = UIKeyboardTypeNumberPad;
            tf.textAlignment = NSTextAlignmentCenter;
            tf.textColor = self.pal.ink;
            tf.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
            tf.text = row[@"value"];
            tf.delegate = self;
            [tf addTarget:self action:@selector(keepDaysChanged:) forControlEvents:UIControlEventEditingChanged];
            [tf addTarget:self action:@selector(keepDaysDone:) forControlEvents:UIControlEventEditingDidEnd];
            c.rightBox = tf;
            c.rightSize = CGSizeMake(74, 30);
            break;
        }
        case QKMRowDisclosure: {
            UILabel *d = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 150, 20)];
            d.text = row[@"detail"];
            d.font = [UIFont systemFontOfSize:11.5];
            d.textColor = accent;
            d.textAlignment = NSTextAlignmentRight;
            d.adjustsFontSizeToFitWidth = YES;
            d.minimumScaleFactor = 0.7;
            c.rightBox = d;
            c.rightSize = CGSizeMake(150, 20);
            break;
        }
        case QKMRowSegment: {
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:row[@"items"]];
            seg.frame = CGRectMake(0, 0, 168, 30);
            seg.selectedSegmentIndex = [row[@"sel"] integerValue];
            if (@available(iOS 13.0, *)) seg.selectedSegmentTintColor = accent;
            [seg setTitleTextAttributes:@{ NSForegroundColorAttributeName: self.pal.ink }
                               forState:UIControlStateNormal];
            [seg setTitleTextAttributes:@{ NSForegroundColorAttributeName: [UIColor whiteColor] }
                               forState:UIControlStateSelected];
            objc_setAssociatedObject(seg, "qkm_key", row[@"key"], OBJC_ASSOCIATION_COPY_NONATOMIC);
            [seg addTarget:self action:@selector(segmentChanged:) forControlEvents:UIControlEventValueChanged];
            c.rightBox = seg;
            c.rightSize = CGSizeMake(168, 30);
            break;
        }
        case QKMRowTheme: {
            QKMThemePickRow *pick = [[QKMThemePickRow alloc] initWithFrame:CGRectZero];
            pick.pal = self.pal;
            pick.selected = [QKMConfig uiTheme];
            pick.target = self;
            [pick bake];
            c.blockBox = pick;
            c.blockHeight = 54;
            break;
        }
        case QKMRowAction: {
            c.cardTitle.text = row[@"title"];
            c.cardTitle.textColor = accent;
            c.cardTitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
            c.cardTitle.textAlignment = NSTextAlignmentCenter;
            c.showSub = NO;
            break;
        }
        case QKMRowValue:
        default:
            break;
    }
    if (kind != QKMRowAction) {
        c.cardTitle.textColor = self.pal.ink;
        c.cardTitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        c.cardTitle.textAlignment = NSTextAlignmentLeft;
    }
    return c;
}

#pragma mark 交互

- (void)themeChipTapped:(UIButton *)b {
    NSInteger idx = b.tag - 7300;
    if (idx == [QKMConfig uiTheme]) return;
    [QKMConfig setUITheme:idx];
    [QKMConfig postPrefsChanged];       // 本页立刻换色换顺序
    [self refreshHost];
}

- (void)switchChanged:(UISwitch *)sw {
    NSString *key = objc_getAssociatedObject(sw, "qkm_key");
    if (!key.length) return;

    if ([key hasPrefix:@"entry."]) {
        [QKMConfig setEntryHidden:!sw.on forKey:[key substringFromIndex:6]];
    } else if ([key hasPrefix:@"pull."]) {
        [QKMTransit setPullEnabled:sw.on forBundle:[key substringFromIndex:5]];
        if (sw.on) [self pullNow:NO];
    } else if ([key isEqualToString:@"master"])        { [QKMConfig setMasterEnabled:sw.on];
    } else if ([key isEqualToString:@"bubble"])        { [QKMConfig setBubbleEnabled:sw.on];
    } else if ([key isEqualToString:@"dock"])          { [QKMConfig setDockEnabled:sw.on];
    } else if ([key isEqualToString:@"menu"])          { [QKMConfig setFloatMenuEnabled:sw.on];
    } else if ([key isEqualToString:@"capture"])       { [QKMConfig setAutoCapture:sw.on];
    } else if ([key isEqualToString:@"banner"])        { [QKMConfig setBannerEnabled:sw.on];
    } else if ([key isEqualToString:@"sort"])          { [QKMConfig setSortMode:sw.on];
    } else if ([key isEqualToString:@"hiveAuto"])      { [QKMConfig setHiveAuto:sw.on];
    } else if ([key isEqualToString:@"liquid"])        { [QKMConfig setLiquidEnabled:sw.on];
    } else if ([key isEqualToString:@"liquidFloat"])   { [QKMConfig setLiquidFloat:sw.on];
    } else if ([key isEqualToString:@"liquidApp"])     { [QKMConfig setLiquidApp:sw.on];
    } else if ([key isEqualToString:@"transit"]) {
        [QKMTransit setEnabled:sw.on];
        if (sw.on) [self pullNow:NO];
    } else if ([key isEqualToString:@"autoPull"]) {
        [QKMTransit setAutoPullEnabled:sw.on];
        if (sw.on) [self pullNow:NO];
    }
    [QKMConfig postPrefsChanged];
    [self refreshHost];
}

- (void)sliderChanged:(UISlider *)sl {
    NSString *key = objc_getAssociatedObject(sl, "qkm_key");
    NSInteger dec = [objc_getAssociatedObject(sl, "qkm_dec") integerValue];
    UIView *box = sl.superview;
    UILabel *v = (UILabel *)[box viewWithTag:7700];
    if (v) v.text = [NSString stringWithFormat:(dec == 0 ? @"%.0f" : @"%.2f"), sl.value];
    if ([key isEqualToString:@"liquidStrength"])     [QKMConfig setLiquidStrength:sl.value];
    else if ([key isEqualToString:@"liquidBlur"])    [QKMConfig setLiquidBlur:sl.value];
    else if ([key isEqualToString:@"liquidCorner"])  [QKMConfig setLiquidCorner:sl.value];
    else if ([key isEqualToString:@"bubbleOpacity"]) [QKMConfig setBubbleOpacity:sl.value];
    else if ([key isEqualToString:@"dockOpacity"])   [QKMConfig setDockOpacity:sl.value];
}

- (void)sliderDone:(UISlider *)sl {
    [QKMConfig postPrefsChanged];
    [self refreshHost];
}

- (void)segmentChanged:(UISegmentedControl *)seg {
    NSString *key = objc_getAssociatedObject(seg, "qkm_key");
    if ([key isEqualToString:@"themeMode"]) {
        [QKMTheme setMode:seg.selectedSegmentIndex];
        [QKMConfig postPrefsChanged];
        [self refreshHost];
    }
}

- (void)keepDaysChanged:(UITextField *)tf {
    // 只存值：每敲一个字符就广播会把这个输入框重建掉，键盘会断。
    [QKMConfig setKeepDays:[tf.text integerValue]];
}

- (void)keepDaysDone:(UITextField *)tf {
    [QKMConfig setKeepDays:[tf.text integerValue]];
    [QKMConfig postPrefsChanged];
    [self refreshHost];
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    [self.view endEditing:YES];
    NSDictionary *m = self.models[ip.section];
    NSDictionary *row = m[@"rows"][ip.row];
    QKMRowKind kind = (QKMRowKind)[row[@"kind"] integerValue];

    if (kind == QKMRowEntry) {
        [self editURLForKey:row[@"ident"] title:row[@"title"]];
        return;
    }
    if (kind != QKMRowDisclosure && kind != QKMRowAction) return;

    NSString *ident = row[@"ident"];
    if ([ident isEqualToString:@"keywords"]) {
        [self editKeywords];
    } else if ([ident isEqualToString:@"resetOrder"]) {
        [QKMConfig resetOrder];
        [QKMConfig postPrefsChanged];
        [self refreshHost];
    } else if ([ident isEqualToString:@"resetVisibility"]) {
        [QKMConfig resetAllVisibility];
        [QKMConfig postPrefsChanged];
        [self refreshHost];
    } else if ([ident isEqualToString:@"resetURLs"]) {
        [QKMConfig resetAllCustomURLs];
        [QKMConfig postPrefsChanged];
        [self refreshHost];
    } else if ([ident isEqualToString:@"pullAll"]) {
        BOOL allOn = YES;
        for (NSDictionary *d in [QKMTransit pullSources]) if (![d[@"on"] boolValue]) allOn = NO;
        [QKMTransit setAllPullEnabled:!allOn];
        [QKMConfig postPrefsChanged];
        [self pullNow:YES];
        [self refreshHost];
    } else if ([ident isEqualToString:@"refreshTransit"]) {
        [self pullNow:YES];
    }
}

#pragma mark 弹窗

- (void)editKeywords {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"自定义抓码关键词"
        message:@"用逗号分隔。除内置的取件码 / 取餐码 / 货架号外，命中这些词后面跟的码也会被抓进来。"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [QKMConfig customKeywords];
        tf.placeholder = @"例：柜号, 货架编号";
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) wself = self;
    [a addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [QKMConfig setCustomKeywords:a.textFields.firstObject.text];
        [QKMConfig postPrefsChanged];
        [wself refreshHost];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)editURLForKey:(NSString *)key title:(NSString *)title {
    QKMEntry *e = [QKMConfig entryForKey:key];
    if (!e) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
        message:@"填入完整 URL（URL Scheme 或 https 链接）\n多个候选可用 || 分隔，前一条打不开会自动试下一条，最后才退网页\n留空则恢复该入口的默认值"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [QKMConfig urlForEntry:e];
        tf.keyboardType = UIKeyboardTypeURL;
        tf.clearButtonMode = UITextFieldViewModeAlways;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) wself = self;
    [a addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [QKMConfig setCustomURL:a.textFields.firstObject.text forEntry:e];
        [QKMConfig postPrefsChanged];
        [wself refreshHost];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)pullNow:(BOOL)toast {
    __weak typeof(self) wself = self;
    [QKMTransit pullNow:^(NSInteger added) {
        __strong typeof(wself) self = wself;
        if (!self) return;
        [self reloadAll];
        if (!toast || added <= 0) return;
        UIAlertController *a = [UIAlertController alertControllerWithTitle:
            [NSString stringWithFormat:@"拉到 %ld 个运单号", (long)added]
            message:@"已确认快递公司并加入「在途快递」，回首页点进在途就能看轨迹。"
            preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
    }];
}

/// 设置页改完状态，让宿主首页立刻重建（不必等关掉这一页）
- (void)refreshHost {
    UIViewController *host = self.navigationController.presentingViewController ?: self.presentingViewController;
    if ([host respondsToSelector:@selector(refreshData)]) {
        [host performSelector:@selector(refreshData)];
    }
}

@end
