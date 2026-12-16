//
//  QKMVisual.m — 取件快码 Assit / Author: AssitDev
//

#import "QKMVisual.h"
#import "QKMConfig.h"

#pragma mark - 工具

static UIColor *QKMHex(NSUInteger rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0 alpha:1.0];
}

static QKMBrand *QKMMakeBrand(NSString *name, NSString *shortName, NSUInteger rgb, NSString *cat) {
    QKMBrand *b = [[QKMBrand alloc] init];
    b.name = name;
    b.shortName = shortName.length ? shortName : [name substringToIndex:1];
    b.color = QKMHex(rgb);
    b.category = cat;
    return b;
}

#pragma mark - 词表

/// 快递公司（raw 全文里出现即认）
static NSArray<NSArray *> *QKMCourierRules(void) {
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[
            @[@"顺丰",   @"顺丰速运", @"顺", @0xC8102E],
            @[@"京东物流", @"京东物流", @"京", @0xE1251B],
            @[@"中通",   @"中通快递", @"中", @0x0B57B8],
            @[@"圆通",   @"圆通速递", @"圆", @0x7B2FBE],
            @[@"申通",   @"申通快递", @"申", @0xE60012],
            @[@"韵达",   @"韵达快递", @"韵", @0xD7192D],
            @[@"极兔",   @"极兔速递", @"极", @0xFF5A00],
            @[@"德邦",   @"德邦快递", @"德", @0x005BAC],
            @[@"百世",   @"百世快递", @"百", @0xFF6A13],
            @[@"邮政",   @"中国邮政", @"邮", @0x007A33],
            @[@"EMS",   @"EMS",     @"E", @0x009944],
            @[@"宅急送", @"宅急送",   @"宅", @0xE60012],
            // 3.2.1 补齐：这 8 家的取件短信每天都可能出现，之前会全部落到「其它」
            @[@"天天快递", @"天天快递", @"天", @0xFF6600],
            @[@"优速",   @"优速快递", @"优", @0x005BAC],
            @[@"跨越",   @"跨越速运", @"跨", @0xE60012],
            @[@"安能",   @"安能物流", @"安", @0x003C88],
            @[@"丰网",   @"丰网速运", @"网", @0xC8102E],
            @[@"菜鸟速递", @"菜鸟速递", @"递", @0x00A0E9],
            @[@"丹鸟",   @"丹鸟",     @"丹", @0xFF6A00],
            @[@"苏宁",   @"苏宁物流", @"苏", @0xFFAA00],
        ];
    });
    return a;
}

/// 驿站 / 柜机 / 自提点
static NSArray<NSArray *> *QKMStationRules(void) {
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[
            @[@"菜鸟驿站",   @"菜鸟驿站",   @"菜", @0x00A0E9, @"驿站"],
            @[@"菜鸟",      @"菜鸟驿站",   @"菜", @0x00A0E9, @"驿站"],
            @[@"欢猫",      @"欢猫驿站",   @"欢", @0xFF7A00, @"驿站"],
            @[@"妈妈驿站",   @"妈妈驿站",   @"妈", @0xFF6B00, @"驿站"],
            @[@"兔喜",      @"兔喜快递超市", @"兔", @0xE1251B, @"驿站"],
            @[@"快宝",      @"快宝驿站",   @"快", @0xFF8A00, @"驿站"],
            @[@"多多驿站",   @"多多驿站",   @"多", @0xE22E1F, @"驿站"],
            @[@"熊猫快收",   @"熊猫快收",   @"熊", @0x2B2B2B, @"驿站"],
            @[@"小麦公社",   @"小麦公社",   @"麦", @0xF5A623, @"驿站"],
            @[@"丰巢",      @"丰巢快递柜", @"丰", @0x00B26A, @"快递柜"],
            @[@"近邻宝",    @"近邻宝",     @"近", @0xFF6A00, @"快递柜"],
            @[@"速递易",    @"速递易",     @"速", @0x00A0E9, @"快递柜"],
            @[@"蜜罐",      @"蜜罐快递柜", @"蜜", @0xFFB400, @"快递柜"],
            @[@"云柜",      @"云柜",       @"云", @0x1F8CEB, @"快递柜"],
            // 3.2.1 补齐（必须排在下面「智能柜 / 快递柜 / 驿站」通用词之前，否则会被通用词吃掉）
            @[@"驿收发",    @"驿收发",     @"收", @0xFF6A00, @"驿站"],
            @[@"邻里驿站",   @"邻里驿站",   @"邻", @0x0E9F8E, @"驿站"],
            @[@"小兵驿站",   @"小兵驿站",   @"兵", @0x2B6CB0, @"驿站"],
            @[@"格格货栈",   @"格格货栈",   @"格", @0x7B2FBE, @"快递柜"],
            @[@"日日顺",    @"日日顺",     @"日", @0xE1251B, @"驿站"],
            @[@"京东快递柜", @"京东快递柜", @"京", @0xE1251B, @"快递柜"],
            @[@"智能柜",    @"智能柜",     @"柜", @0x5B6B7A, @"快递柜"],
            @[@"快递柜",    @"快递柜",     @"柜", @0x5B6B7A, @"快递柜"],
            @[@"快递超市",   @"快递超市",   @"超", @0x0E9F8E, @"驿站"],
            @[@"驿站",      @"驿站",       @"站", @0x0E9F8E, @"驿站"],
            @[@"自提点",    @"自提点",     @"自", @0x0E9F8E, @"驿站"],
        ];
    });
    return a;
}

/// 外卖 / 到店取餐
static NSArray<NSArray *> *QKMFoodRules(void) {
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[
            @[@"美团",  @"美团外卖", @"美", @0xF5A623],
            @[@"饿了么", @"饿了么",   @"饿", @0x0095FF],
            @[@"肯德基", @"肯德基",   @"肯", @0xE4002B],
            @[@"麦当劳", @"麦当劳",   @"麦", @0xFFC300],
            @[@"瑞幸",  @"瑞幸咖啡", @"瑞", @0x0B4DA2],
            @[@"星巴克", @"星巴克",   @"星", @0x00704A],
        ];
    });
    return a;
}

@implementation QKMBrand

+ (instancetype)genericBrand:(NSString *)category {
    NSString *cat = category.length ? category : @"取件码";
    NSString *name = [cat isEqualToString:@"其它"] ? @"取件码" : cat;
    QKMBrand *b = QKMMakeBrand(name, @"码", 0x0E9F8E, cat);
    b.generic = YES;
    return b;
}

static QKMBrand *QKMMatch(NSString *text, NSArray<NSArray *> *rules, BOOL withCategory) {
    if (!text.length) return nil;
    for (NSArray *r in rules) {
        NSString *kw = r[0];
        if ([text rangeOfString:kw options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
        QKMBrand *b = QKMMakeBrand(r[1], r[2], [r[3] unsignedIntegerValue],
                                   withCategory ? r[4] : @"快递");
        return b;
    }
    return nil;
}

+ (instancetype)brandForText:(NSString *)text {
    QKMBrand *b = QKMMatch(text, QKMCourierRules(), NO);
    if (b) return b;
    b = QKMMatch(text, QKMStationRules(), YES);
    if (b) return b;
    return QKMMatch(text, QKMFoodRules(), YES);
}

+ (instancetype)brandForCompany:(NSString *)com name:(NSString *)comName {
    NSString *probe = comName.length ? comName : (com ?: @"");
    QKMBrand *b = [self brandForText:probe];
    if (b) return b;
    // 公司代码是英文（yuantong / jtexpress），换成中文再试一次
    static NSDictionary *alias = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        alias = @{ @"shunfeng": @"顺丰", @"yuantong": @"圆通", @"zhongtong": @"中通",
                   @"shentong": @"申通", @"yunda": @"韵达", @"jtexpress": @"极兔",
                   @"jd": @"京东", @"ems": @"EMS", @"youzhengguonei": @"邮政",
                   @"debangwuliu": @"德邦", @"huitongkuaidi": @"百世",
                   @"tiantian": @"天天", @"upsen": @"UPS", @"zhaijisong": @"宅急送",
                   @"kuayue": @"跨越", @"ane": @"安能" };
    });
    NSString *cn = alias[[(com ?: @"") lowercaseString]];
    if (cn) {
        b = [self brandForText:cn];
        if (b) return b;
    }
    return [self genericBrand:@"快递"];
}

+ (instancetype)brandForRecord:(NSDictionary *)r {
    NSString *station = r[QKMKeyStation] ?: @"";
    NSString *raw = r[QKMKeyRaw] ?: @"";
    NSString *cat = r[QKMKeyCategory] ?: @"";

    QKMBrand *stationBrand = QKMMatch(station, QKMStationRules(), YES);
    if (!stationBrand) stationBrand = QKMMatch(station, QKMFoodRules(), YES);

    // 快递公司优先做封面：驿站只说明「去哪儿取」，快递公司才说明「哪个包裹」
    QKMBrand *courier = QKMMatch(raw, QKMCourierRules(), NO);
    if (courier) {
        if (stationBrand) courier.stationName = stationBrand.name;
        courier.category = stationBrand.category ?: (cat.length ? cat : @"快递");
        return courier;
    }
    if (stationBrand) return stationBrand;

    // 驿站名没命中时，再回原文里找一次
    QKMBrand *fromRaw = QKMMatch(raw, QKMStationRules(), YES);
    if (fromRaw) return fromRaw;
    QKMBrand *food = QKMMatch(raw, QKMFoodRules(), YES);
    if (food) return food;
    return [self genericBrand:cat];
}

@end

#pragma mark - 来源图标

/// 3.4.3：来源 → SF Symbol。只用来画小图标，取不到就退成包裹盒子。
UIImage *QKMSourceSymbol(NSString *source) {
    NSString *s = source ?: @"";
    NSString *name = @"shippingbox.fill";
    if ([s containsString:@"短信"]) name = @"message.fill";
    else if ([s containsString:@"通知"] || [s containsString:@"推送"]) name = @"bell.fill";
    else if ([s containsString:@"扫码"] || [s containsString:@"扫一扫"]) name = @"qrcode.viewfinder";
    else if ([s containsString:@"粘贴"] || [s containsString:@"剪贴"] || [s containsString:@"手动"]) name = @"doc.on.clipboard";
    else if ([s containsString:@"相册"] || [s containsString:@"截图"]) name = @"photo.fill";
    else if ([s containsString:@"USB"] || [s containsString:@"电脑"]) name = @"desktopcomputer";
    else if ([s containsString:@"在途"]) name = @"airplane";

    UIImage *img = nil;
    @try { img = [UIImage systemImageNamed:name]; } @catch (__unused NSException *e) { img = nil; }
    if (!img) {
        @try { img = [UIImage systemImageNamed:@"shippingbox.fill"]; } @catch (__unused NSException *e) { img = nil; }
    }
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

#pragma mark - 主题

@implementation QKMTheme

+ (NSInteger)mode {
    NSInteger m = [QKMConfig themeMode];
    return (m == 0 || m == 1 || m == 2) ? m : 2;
}

+ (void)setMode:(NSInteger)m { [QKMConfig setThemeMode:m]; }

+ (BOOL)isDark {
    NSInteger m = [self mode];
    if (m == 0) return NO;
    if (m == 1) return YES;
    @try {
        if (@available(iOS 12.0, *)) {
            return UITraitCollection.currentTraitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
        }
    } @catch (__unused NSException *e) {}
    return NO;
}

+ (UIColor *)page      { return [self isDark] ? QKMHex(0x0E1413) : QKMHex(0xF4F6F5); }
+ (UIColor *)card      { return [self isDark] ? QKMHex(0x1A2321) : [UIColor whiteColor]; }
+ (UIColor *)cardSoft  { return [self isDark] ? QKMHex(0x232E2C) : QKMHex(0xEDF2F0); }
+ (UIColor *)ink       { return [self isDark] ? QKMHex(0xECF3F1) : QKMHex(0x12201F); }
+ (UIColor *)sub       { return [self isDark] ? QKMHex(0x8B9C99) : QKMHex(0x7A8785); }
+ (UIColor *)line      { return [self isDark] ? QKMHex(0x2C3A37) : QKMHex(0xE3EAE7); }
+ (UIColor *)accent    { return [self isDark] ? QKMHex(0x35C7B0) : QKMHex(0x0E9F8E); }
+ (UIColor *)accentSoft{ return [self isDark] ? QKMHex(0x1C3B36) : QKMHex(0xDCF1EC); }

+ (CGFloat)watermarkAlpha { return [self isDark] ? 0.16 : 0.085; }

+ (UIColor *)lighter:(UIColor *)c amount:(CGFloat)a {
    CGFloat r = 0, g = 0, b = 0, al = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&al]) return c;
    return [UIColor colorWithRed:r + (1 - r) * a green:g + (1 - g) * a
                            blue:b + (1 - b) * a alpha:al];
}

+ (UIColor *)darker:(UIColor *)c amount:(CGFloat)a {
    CGFloat r = 0, g = 0, b = 0, al = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&al]) return c;
    return [UIColor colorWithRed:r * (1 - a) green:g * (1 - a) blue:b * (1 - a) alpha:al];
}

@end

#pragma mark - 液态玻璃

#define QKM_GLASS_TAG 26476

/// 3.5.6：玻璃容器。以前 applyToView 每次都把整叠玻璃拆掉重建（模糊视图 + 染色层 +
/// 高光渐变），拖「玻璃强度 / 模糊量」滑杆时每个刻度都全量重建，卡顿明显；而且
/// 高光渐变是 layer，view 变尺寸（旋转 / 面板变形 / 复用）时不会跟着走，高光会错位。
/// 现在玻璃层挂在专用容器里：applyToView 发现已存在就原地更新参数，layoutSubviews
/// 统一同步三层的 frame —— 重建只在第一次发生。
/// 层次：模糊 → 可读底色（App 端）→ 品牌染色 → 斜向高光。
@interface QKMGlassContainer : UIView
@property (nonatomic, strong) UIVisualEffectView *fx;
@property (nonatomic, strong) UIView *backing;
@property (nonatomic, strong) UIView *tint;
@property (nonatomic, strong) CAGradientLayer *spec;
@property (nonatomic, assign) BOOL dark;
@end

@implementation QKMGlassContainer

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = YES;

        _fx = [[UIVisualEffectView alloc] init];
        _fx.userInteractionEnabled = NO;
        _fx.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_fx];

        _backing = [[UIView alloc] init];
        _backing.userInteractionEnabled = NO;
        _backing.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_backing];

        _tint = [[UIView alloc] init];
        _tint.userInteractionEnabled = NO;
        _tint.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_tint];

        _spec = [CAGradientLayer layer];
        _spec.startPoint = CGPointMake(0.0, 0.0);
        _spec.endPoint = CGPointMake(0.85, 1.0);
        [self.layer addSublayer:_spec];   // 加在最后 = 压在模糊与染色之上
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _fx.frame = b;
    _backing.frame = b;
    _tint.frame = b;
    _spec.frame = b;      // 高光渐变必须手动跟手，layer 不吃 autoresizing
}

@end

@implementation QKMGlass

+ (BOOL)onForTarget:(NSInteger)target {
    if (![QKMConfig liquidEnabled]) return NO;
    return target == 0 ? [QKMConfig liquidFloat] : [QKMConfig liquidApp];
}
+ (CGFloat)strength { return [QKMConfig liquidStrength]; }
+ (CGFloat)blur     { return [QKMConfig liquidBlur]; }
+ (CGFloat)corner   { return [QKMConfig liquidCorner]; }

+ (UIColor *)neonAt:(NSInteger)idx {
    switch (idx) {
        case 1:  return QKMHex(0xFF2ED1);   // 品红
        case 2:  return QKMHex(0x3D8BFF);   // 电蓝
        case 3:  return QKMHex(0x9B5CFF);   // 紫罗兰
        case 4:  return QKMHex(0xFF5A3C);   // 熔橙
        default: return QKMHex(0x4C8DFF);   // 天空蓝（默认：小蓝条）
    }
}

+ (void)stripGlass:(UIView *)v {
    for (UIView *s in [v subviews]) if (s.tag == QKM_GLASS_TAG) [s removeFromSuperview];
    v.backgroundColor = [UIColor clearColor];
}

+ (void)applyToView:(UIView *)v corner:(CGFloat)r {
    [self applyToView:v corner:r tint:nil readable:NO];
}

+ (void)applyToView:(UIView *)v corner:(CGFloat)r tint:(UIColor *)tint {
    [self applyToView:v corner:r tint:tint readable:NO];
}

/// 结构：[玻璃容器（模糊 + 可读底色 + 染色 + 斜向高光 + 内描边）] 插在最底层，
/// 上层卡片自己的图标 / 文字照旧，因此不会挡交互，也不会改变原有排版。
+ (void)applyToView:(UIView *)v corner:(CGFloat)r tint:(UIColor *)tint readable:(BOOL)readable {
    if (!v) return;
    BOOL dark = [QKMTheme isDark];
    CGFloat corner = (r > 0 ? r : [self corner]);
    CGFloat strength = [self strength];

    v.layer.cornerRadius = corner;
    v.clipsToBounds = YES;

    // 3.5.6：已有玻璃就原地更新，不拆不建 —— 拖强度 / 模糊滑杆时每个刻度
    // 只改几个属性，不再触发 UIVisualEffectView 的整卡重建
    QKMGlassContainer *glass = (QKMGlassContainer *)[v viewWithTag:QKM_GLASS_TAG];
    if (!glass || ![glass isKindOfClass:[QKMGlassContainer class]]) {
        [self stripGlass:v];
        glass = [[QKMGlassContainer alloc] initWithFrame:v.bounds];
        glass.tag = QKM_GLASS_TAG;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [v insertSubview:glass atIndex:0];
    }
    glass.layer.cornerRadius = corner;

    // 模糊材质随明暗换档；透明度直接给模糊视图 —— 滑杆拖动时实时反映
    if (glass.dark != dark || !glass.fx.effect) {
        glass.fx.effect = [UIBlurEffect effectWithStyle:
            (dark ? UIBlurEffectStyleSystemThinMaterialDark
                  : UIBlurEffectStyleSystemThinMaterialLight)];
        glass.dark = dark;
    }
    glass.fx.alpha = [self blur];

    // 3.5.6 可读底色：玻璃再透，文字底下也有一层实色兜着 ——
    //  · 品牌封面卡（白字）→ 垫深色底，白字更跳；
    //  · 常规卡（深色字）→ 浅色主题垫白、深色主题垫淡白。
    //  悬浮窗走 readable:NO，观感保持原样。
    if (readable && tint) {
        glass.backing.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.30];
    } else if (readable) {
        glass.backing.backgroundColor = dark
            ? [[UIColor whiteColor] colorWithAlphaComponent:0.10]
            : [[UIColor whiteColor] colorWithAlphaComponent:0.58];
    } else {
        glass.backing.backgroundColor = [UIColor clearColor];
    }

    // 品牌染色的情况下把颜色压进玻璃内部，保留「液态里透出品牌色」的感觉
    glass.tint.backgroundColor = tint
        ? [tint colorWithAlphaComponent:0.52 * strength]
        : [UIColor clearColor];

    // 斜向高光：左上亮 → 右下透明，模拟光在玻璃边缘的折射
    glass.spec.colors = @[(id)[[UIColor whiteColor] colorWithAlphaComponent:0.34 * strength].CGColor,
                          (id)[[UIColor whiteColor] colorWithAlphaComponent:0.05].CGColor,
                          (id)[[UIColor whiteColor] colorWithAlphaComponent:0.0].CGColor];
    glass.spec.locations = @[@0.0, @0.42, @1.0];
    [glass setNeedsLayout];

    v.layer.borderWidth = 0.8;
    v.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:(dark ? 0.16 : 0.42) * strength].CGColor;
    v.backgroundColor = [UIColor clearColor];
}

@end

#pragma mark - 拖动排序

@interface QKMReorder () <UIGestureRecognizerDelegate>
@end

@implementation QKMReorder {
    __weak UIScrollView *_host;
    NSMutableArray<UIView *> *_items;
    NSMutableArray<NSString *> *_keys;
    NSMutableArray<NSString *> *_groups;
    NSMutableArray<NSValue *> *_slots;
    void (^_commit)(NSArray<NSString *> *);
    UIView *_drag;
    CGPoint _touchOffset;      // 手指相对卡片中心的偏移
    BOOL _enabled;
    UILongPressGestureRecognizer *_press;
}

+ (instancetype)attachToHost:(UIScrollView *)host
                       items:(NSArray<UIView *> *)items
                        keys:(NSArray<NSString *> *)keys
                    onCommit:(void (^)(NSArray<NSString *> *))commit {
    return [self attachToHost:host items:items keys:keys groups:nil onCommit:commit];
}

+ (instancetype)attachToHost:(UIScrollView *)host
                       items:(NSArray<UIView *> *)items
                        keys:(NSArray<NSString *> *)keys
                      groups:(NSArray<NSString *> *)groups
                    onCommit:(void (^)(NSArray<NSString *> *))commit {
    if (items.count < 2 || items.count != keys.count) return nil;
    QKMReorder *r = [[QKMReorder alloc] init];
    r->_host = host;
    r->_items = [items mutableCopy];
    r->_keys = [keys mutableCopy];
    r->_groups = groups.count == keys.count ? [groups mutableCopy] : nil;
    r->_commit = [commit copy];
    r->_slots = [NSMutableArray array];
    for (UIView *v in items) [r->_slots addObject:[NSValue valueWithCGRect:v.frame]];
    r->_enabled = YES;

    UILongPressGestureRecognizer *p =
        [[UILongPressGestureRecognizer alloc] initWithTarget:r action:@selector(handle:)];
    p.minimumPressDuration = 0.26;
    p.allowableMovement = 12;
    p.delegate = r;
    [host addGestureRecognizer:p];
    r->_press = p;
    return r;
}

- (void)setEnabled:(BOOL)on {
    _enabled = on;
    _press.enabled = on;
}

- (BOOL)enabled { return _enabled; }

- (UIView *)itemAtPoint:(CGPoint)p {
    for (UIView *v in _items) {
        if (!v.superview) continue;
        if (CGRectContainsPoint(v.frame, p)) return v;
    }
    return nil;
}

- (NSInteger)nearestSlotForCenter:(CGPoint)c group:(NSString *)group {
    NSInteger best = -1;
    CGFloat bestD = CGFLOAT_MAX;
    for (NSUInteger i = 0; i < _slots.count; i++) {
        if (group && _groups && i < _groups.count && ![_groups[i] isEqualToString:group]) continue;
        CGRect f = [_slots[i] CGRectValue];
        CGPoint center = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
        CGFloat d = (center.x - c.x) * (center.x - c.x) + (center.y - c.y) * (center.y - c.y);
        if (d < bestD) { bestD = d; best = (NSInteger)i; }
    }
    return best;
}

- (void)handle:(UILongPressGestureRecognizer *)g {
    UIScrollView *host = _host;
    if (!host) return;
    CGPoint p = [g locationInView:host];

    if (g.state == UIGestureRecognizerStateBegan) {
        UIView *v = [self itemAtPoint:p];
        if (!v) return;
        _drag = v;
        _touchOffset = CGPointMake(v.center.x - p.x, v.center.y - p.y);
        host.scrollEnabled = NO;
        [host bringSubviewToFront:v];
        [UIView animateWithDuration:0.16 animations:^{
            v.transform = CGAffineTransformMakeScale(1.045, 1.045);
            v.alpha = 0.94;
            v.layer.shadowColor = [UIColor blackColor].CGColor;
            v.layer.shadowOpacity = 0.26;
            v.layer.shadowRadius = 14;
            v.layer.shadowOffset = CGSizeMake(0, 8);
        }];
        @try {
            UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc]
                initWithStyle:UIImpactFeedbackStyleLight];
            [h impactOccurred];
        } @catch (__unused NSException *e) {}
        return;
    }

    if (!_drag) return;

    if (g.state == UIGestureRecognizerStateChanged) {
        _drag.center = CGPointMake(p.x + _touchOffset.x, p.y + _touchOffset.y);
        NSInteger cur = (NSInteger)[_items indexOfObject:_drag];
        if (cur < 0) return;
        NSString *grp = (_groups && cur < (NSInteger)_groups.count) ? _groups[cur] : nil;
        NSInteger target = [self nearestSlotForCenter:_drag.center group:grp];
        if (target < 0 || cur == target) return;

        UIView *v = _drag;
        NSString *k = _keys[cur];
        NSString *gk = (_groups && cur < (NSInteger)_groups.count) ? _groups[cur] : nil;
        [_items removeObjectAtIndex:cur];
        [_keys removeObjectAtIndex:cur];
        if (gk) [_groups removeObjectAtIndex:cur];
        [_items insertObject:v atIndex:target];
        [_keys insertObject:k atIndex:target];
        if (gk) [_groups insertObject:gk atIndex:target];

        for (NSUInteger i = 0; i < _items.count && i < _slots.count; i++) {
            UIView *it = _items[i];
            if (it == _drag) continue;
            CGRect f = [_slots[i] CGRectValue];
            [UIView animateWithDuration:0.2 delay:0
                                options:UIViewAnimationOptionBeginFromCurrentState
                             animations:^{ it.center = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f)); }
                             completion:nil];
        }
        return;
    }

    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        NSInteger idx = (NSInteger)[_items indexOfObject:_drag];
        CGRect slot = (idx >= 0 && idx < (NSInteger)_slots.count)
            ? [_slots[idx] CGRectValue] : _drag.frame;
        [UIView animateWithDuration:0.22 animations:^{
            _drag.transform = CGAffineTransformIdentity;
            _drag.alpha = 1.0;
            _drag.frame = slot;
            _drag.layer.shadowOpacity = 0;
        } completion:^(BOOL ok) {
            self->_drag = nil;
            host.scrollEnabled = YES;
        }];
        if (_commit) _commit([_keys copy]);
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
        shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}

@end
