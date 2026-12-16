//
//  QKMPanel.m — 取件快码 Assit / Author: AssitDev
//  SpringBoard 内置面板：取件码清单（复制 / 已取 / 删除 / 筛选 / 超 24h 高亮 /
//  剪贴板添加）+ 查件入口 + 设置。数据全部来自本机 plist。
//
//  ── 3.2.0 视觉重做 ──
//   · 取件码改成一张张「品牌卡片」：左侧品牌色边、单字徽标、等宽数字大字号，
//     卡片背景是快递 / 驿站名字的文字遮罩（浅色 8.5% / 深色 16% 透明度）。
//   · 列表不再有「待取 / 已取」分组标题，默认停在「待取」，已取只用心跳勾表示。
//   · 查件页重排：身份码两列渐变封面 → 查件两列白卡 → 扫码两列。
//   · 设置页新增「悬浮窗主题」（浅色 / 深色 / 跟随系统）与「显示悬浮菜单」开关。
//     主题只作用于悬浮窗与悬浮球，桌面 App 保持浅色。
//
//  ── 3.1.3 安全基线（务必保留）──
//  面板内不出现任何可编辑输入框（SpringBoard 里拉系统键盘会自锁），
//  剪贴板一律后台串行队列读取，解析放后台、主线程只写盘并加防重入锁。
//

#import "QKMPanel.h"
#import "QKMConfig.h"
#import "QKMStore.h"
#import "QKMParser.h"
#import "QKMOverlay.h"
#import "QKMBubble.h"
#import "QKMVisual.h"
#import "QKMTransit.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static UIColor *QKMOrange(void){ return [UIColor colorWithRed:0.94 green:0.55 blue:0.20 alpha:1.0]; }

static void QKMOpenURL(NSString *s, NSString *fallback) {
    NSURL *u = [NSURL URLWithString:s];
    if (!u) return;
    [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:^(BOOL ok) {
        if (!ok && fallback.length) {
            NSURL *w = [NSURL URLWithString:fallback];
            if (w) [[UIApplication sharedApplication] openURL:w options:@{} completionHandler:nil];
        }
    }];
}

/// 多候选深链：依次尝试，第一条真正打开成功的就停；全失败才退回网页。
static void QKMOpenAt(NSArray<NSString *> *cands, NSUInteger i, NSString *web) {
    if (i >= cands.count) {
        if (web.length) QKMOpenURL(web, nil);
        return;
    }
    NSURL *u = [NSURL URLWithString:cands[i]];
    if (!u || !u.scheme.length) { QKMOpenAt(cands, i + 1, web); return; }
    [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:^(BOOL success) {
        if (!success) QKMOpenAt(cands, i + 1, web);
    }];
}

/// 来源文案：调试通道写进来的记录不再对外显示（用户看到的应该是「这条是短信来的」这类信息）
static NSString *QKMDisplaySource(NSString *s) {
    if (!s.length) return @"";
    if ([s isEqualToString:@"USB调试"] || [s isEqualToString:@"USB 调试"] ||
        [s isEqualToString:@"电脑导入"] || [s isEqualToString:@"调试"]) return @"";
    return s;
}

static NSString *QKMWhen(NSDate *d) {
    if (![d isKindOfClass:[NSDate class]]) return @"";
    NSTimeInterval t = -[d timeIntervalSinceNow];
    if (t < 60) return @"刚刚";
    if (t < 3600) return [NSString stringWithFormat:@"%ld 分钟前", (long)(t / 60)];
    if (t < 86400) return [NSString stringWithFormat:@"%ld 小时前", (long)(t / 3600)];
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [[NSDateFormatter alloc] init]; f.dateFormat = @"MM-dd HH:mm"; });
    return [f stringFromDate:d];
}

#pragma mark - 剪贴板（后台安全读取）

/// pboard plist 里一个条目可能是 NSString，也可能是 { String = ...; Data = <...>; }
static NSString *QKMStringFromPasteboardValue(id v) {
    if ([v isKindOfClass:[NSString class]]) return (NSString *)v;
    if (![v isKindOfClass:[NSDictionary class]]) return nil;
    id s = ((NSDictionary *)v)[@"String"];
    if ([s isKindOfClass:[NSString class]] && [s length]) return s;
    id d = ((NSDictionary *)v)[@"Data"];
    if ([d isKindOfClass:[NSData class]]) {
        NSString *t = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
        if (t.length) return t;
    }
    return nil;
}

static NSString *QKMPasteboardStringAtPath(NSString *path) {
    NSData *data = [NSData dataWithContentsOfFile:path options:0 error:nil];
    if (!data.length) return nil;
    id root = nil;
    @try {
        root = [NSPropertyListSerialization propertyListWithData:data
                   options:NSPropertyListImmutable format:NULL error:NULL];
    } @catch (__unused NSException *e) { root = nil; }
    if (![root isKindOfClass:[NSDictionary class]]) return nil;

    id items = ((NSDictionary *)root)[@"Items"];
    if (![items isKindOfClass:[NSArray class]] || ![items count]) return nil;

    NSArray *preferred = @[@"public.utf8-plain-text", @"public.plain-text",
                           @"public.text", @"NSStringPboardType"];
    for (id item in (NSArray *)items) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        for (NSString *uti in preferred) {
            NSString *s = QKMStringFromPasteboardValue(((NSDictionary *)item)[uti]);
            if (s.length) return s;
        }
    }
    for (id item in (NSArray *)items) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        for (id v in [((NSDictionary *)item) allValues]) {
            NSString *s = QKMStringFromPasteboardValue(v);
            if (s.length) return s;
        }
    }
    return nil;
}

/// 直读系统剪贴板落盘文件：完全不经过 pasteboardd，没有 IPC。
static NSString *QKMPasteboardFromFile(void) {
    NSArray *dirs = @[
        @"/var/mobile/Library/Caches/com.apple.UIKit.pboard",
        @"/private/var/mobile/Library/Caches/com.apple.UIKit.pboard",
        @"/var/mobile/Library/Caches/com.apple.pasteboard",
    ];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *dir in dirs) {
        NSArray *names = [fm contentsOfDirectoryAtPath:dir error:nil];
        if (!names.count) continue;
        for (NSString *n in names) {
            if ([n rangeOfString:@"pasteboard" options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
            NSString *s = QKMPasteboardStringAtPath([dir stringByAppendingPathComponent:n]);
            if (s.length) return s;
        }
    }
    return nil;
}

static dispatch_queue_t QKMPasteboardQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = dispatch_queue_create("com.assitdev.qkm.pasteboard", DISPATCH_QUEUE_SERIAL);
        dispatch_set_target_queue(q, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
    });
    return q;
}

static void QKMLoadPasteboard(void (^completion)(NSString *text)) {
    dispatch_async(QKMPasteboardQueue(), ^{
        @autoreleasepool {
            NSString *text = QKMPasteboardFromFile();
            if (!text.length) {
                @try { text = [UIPasteboard generalPasteboard].string; }
                @catch (__unused NSException *e) { text = nil; }
            }
            NSString *out = text ?: @"";
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(out);
            });
        }
    });
}

#pragma mark - 顶部胶囊分段（取件码 / 查件 / 设置）

@interface QKMSegmentBar : UIView
@property (nonatomic, copy) void (^onChange)(NSInteger index);
@property (nonatomic, assign) NSInteger index;
- (instancetype)initWithFrame:(CGRect)f titles:(NSArray<NSString *> *)titles;
- (void)refreshColors;
@end

@implementation QKMSegmentBar {
    UIView *_pill;
    NSMutableArray<UILabel *> *_labels;
    NSArray<NSString *> *_titles;
}

- (instancetype)initWithFrame:(CGRect)f titles:(NSArray<NSString *> *)titles {
    if ((self = [super initWithFrame:f])) {
        _titles = [titles copy];
        _labels = [NSMutableArray array];
        self.backgroundColor = [QKMTheme cardSoft];
        self.layer.cornerRadius = 13;

        _pill = [[UIView alloc] init];
        _pill.backgroundColor = [QKMTheme card];
        _pill.layer.cornerRadius = 10;
        _pill.layer.shadowColor = [UIColor blackColor].CGColor;
        _pill.layer.shadowOpacity = [QKMTheme isDark] ? 0.35 : 0.08;
        _pill.layer.shadowRadius = 4;
        _pill.layer.shadowOffset = CGSizeMake(0, 1);
        [self addSubview:_pill];

        for (NSUInteger i = 0; i < titles.count; i++) {
            UILabel *l = [[UILabel alloc] init];
            l.text = titles[i];
            l.textAlignment = NSTextAlignmentCenter;
            l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
            l.userInteractionEnabled = NO;
            [self addSubview:l];
            [_labels addObject:l];
        }
        _index = 0;
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
        [self refreshColors];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds) / MAX(_titles.count, 1);
    for (NSUInteger i = 0; i < _labels.count; i++) {
        _labels[i].frame = CGRectMake(i * w, 0, w, CGRectGetHeight(self.bounds));
    }
    [UIView performWithoutAnimation:^{
        self->_pill.frame = CGRectMake(self.index * w + 3, 3, w - 6, CGRectGetHeight(self.bounds) - 6);
    }];
}

- (void)refreshColors {
    for (NSUInteger i = 0; i < _labels.count; i++) {
        BOOL on = ((NSInteger)i == _index);
        _labels[i].textColor = on ? [QKMTheme ink] : [QKMTheme sub];
        _labels[i].font = [UIFont systemFontOfSize:13 weight:on ? UIFontWeightSemibold : UIFontWeightMedium];
    }
    _pill.backgroundColor = [QKMTheme card];
}

- (void)setIndex:(NSInteger)i {
    if (i < 0 || i >= (NSInteger)_labels.count) return;
    _index = i;
    [self refreshColors];
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        [self layoutIfNeeded];
        CGFloat w = CGRectGetWidth(self.bounds) / MAX(self->_titles.count, 1);
        self->_pill.frame = CGRectMake(i * w + 3, 3, w - 6, CGRectGetHeight(self.bounds) - 6);
    } completion:nil];
}

- (void)tapped:(UITapGestureRecognizer *)g {
    CGFloat w = CGRectGetWidth(self.bounds) / MAX(_titles.count, 1);
    NSInteger i = (NSInteger)([g locationInView:self].x / MAX(w, 1));
    i = MAX(0, MIN((NSInteger)_labels.count - 1, i));
    if (i == _index) return;
    [self setIndex:i];
    if (self.onChange) self.onChange(i);
}

@end

#pragma mark - 底部悬浮胶囊条

/// 3.4.5：SF Symbol 的名字在不同 iOS 版本上并不一致（truck.box 在部分系统上
/// 取不到，结果就是「在途」那一格没图标）。依次试多个名字，最后自绘一辆小卡车
/// 兜底，保证四个胶囊一定都有图标。
static UIImage *QKMTabFallbackImage(void) {
    CGSize size = CGSizeMake(24, 24);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    [[UIColor blackColor] setFill];
    [[UIColor blackColor] setStroke];
    UIBezierPath *box = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.5, 5, 12, 11)
                                                    cornerRadius:1.5];
    box.lineWidth = 1.5;
    [box stroke];
    UIBezierPath *cab = [UIBezierPath bezierPath];
    [cab moveToPoint:CGPointMake(15, 8)];
    [cab addLineToPoint:CGPointMake(19.5, 11)];
    [cab addLineToPoint:CGPointMake(19.5, 16)];
    [cab addLineToPoint:CGPointMake(15, 16)];
    [cab closePath];
    [cab fill];
    for (NSNumber *x in @[@7, @17.5]) {
        UIBezierPath *wheel = [UIBezierPath bezierPathWithOvalInRect:
                              CGRectMake(x.doubleValue - 2, 16, 4, 4)];
        [wheel fill];
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static UIImage *QKMTabImage(NSString *symbol) {
    NSArray *names = @[symbol ?: @"shippingbox.fill", @"truck.box.fill", @"box.truck",
                       @"airplane", @"shippingbox.fill", @"arrow.2.squarepath"];
    for (NSString *n in names) {
        UIImage *img = nil;
        @try { img = [UIImage systemImageNamed:n]; } @catch (__unused NSException *e) {}
        if (img) return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    return QKMTabFallbackImage();
}

/// 白色胶囊底 + 图标在上、文字在下，选中项带淡色药丸底与染色。
@interface QKMTabItem : UIControl
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *textLabel;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, assign) BOOL on;
@end

@implementation QKMTabItem {
    UIView *_pill;
}

- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol col:(CGFloat)x width:(CGFloat)w {
    if ((self = [super initWithFrame:CGRectMake(x, 0, w, 64)])) {
        _pill = [[UIView alloc] initWithFrame:CGRectMake(8, 6, w - 16, 52)];
        _pill.backgroundColor = [QKMTheme accentSoft];
        _pill.layer.cornerRadius = 16;
        _pill.alpha = 0;
        _pill.userInteractionEnabled = NO;
        [self addSubview:_pill];

        _iconView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 10, w, 24)];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.image = QKMTabImage(symbol);
        _iconView.userInteractionEnabled = NO;
        [self addSubview:_iconView];

        _textLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 38, w, 16)];
        _textLabel.text = title;
        _textLabel.font = [UIFont systemFontOfSize:10.5];
        _textLabel.textAlignment = NSTextAlignmentCenter;
        _textLabel.userInteractionEnabled = NO;
        [self addSubview:_textLabel];

        _badgeLabel = [[UILabel alloc] initWithFrame:CGRectMake(w / 2 + 6, 6, 18, 16)];
        _badgeLabel.font = [UIFont boldSystemFontOfSize:10];
        _badgeLabel.textColor = [UIColor whiteColor];
        _badgeLabel.backgroundColor = QKMOrange();
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        _badgeLabel.layer.cornerRadius = 8;
        _badgeLabel.clipsToBounds = YES;
        _badgeLabel.userInteractionEnabled = NO;
        _badgeLabel.hidden = YES;
        [self addSubview:_badgeLabel];

        _on = NO;
        [self applyColors];
    }
    return self;
}

- (void)applyColors {
    UIColor *c = _on ? [QKMTheme accent] : [QKMTheme sub];
    _iconView.tintColor = c;
    _textLabel.textColor = c;
    _textLabel.font = _on ? [UIFont systemFontOfSize:10.5 weight:UIFontWeightSemibold]
                          : [UIFont systemFontOfSize:10.5];
    _pill.backgroundColor = [QKMTheme accentSoft];
    [UIView animateWithDuration:0.18 animations:^{ _pill.alpha = _on ? 1 : 0; }];
}

- (void)setOn:(BOOL)on {
    if (_on == on) return;
    _on = on;
    [self applyColors];
}

- (void)setBadge:(NSInteger)n {
    if (n <= 0) { _badgeLabel.hidden = YES; return; }
    NSString *s = n > 99 ? @"99+" : [NSString stringWithFormat:@"%ld", (long)n];
    CGFloat w = MAX(18, 7.0 * s.length + 8);
    _badgeLabel.hidden = NO;
    _badgeLabel.text = s;
    _badgeLabel.frame = CGRectMake(CGRectGetWidth(self.bounds) / 2 + 4, 6, w, 16);
}

@end

#pragma mark - 面板内动作弹层（3.4.5）

/// 悬浮窗口没有 rootViewController，UIAlertController 从这里 present 不出来
/// ——这就是以前点「在途」卡片没反应的根因。改成面板自己画一张动作卡，
/// 不依赖任何 UIViewController，功能和桌面 App 的弹窗一一对应。
typedef void (^QKMActionBlock)(void);

@interface QKMActionSheet : UIView
@property (nonatomic, strong) UIView *sheet;
@property (nonatomic, weak) UIView *host;
@property (nonatomic, strong) NSArray<NSDictionary *> *actions;
@end

@implementation QKMActionSheet

+ (void)showInView:(UIView *)host title:(NSString *)title message:(NSString *)message
           actions:(NSArray<NSDictionary *> *)actions {
    if (!host) return;
    for (UIView *v in host.subviews) {
        if ([v isKindOfClass:[QKMActionSheet class]]) [v removeFromSuperview];
    }
    QKMActionSheet *s = [[QKMActionSheet alloc] initWithFrame:host.bounds];
    s.host = host;
    s.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [s buildTitle:title message:message actions:actions];
    [host addSubview:s];
}

- (void)buildTitle:(NSString *)title message:(NSString *)message
           actions:(NSArray<NSDictionary *> *)actions {
    self.actions = actions;
    BOOL dark = [QKMTheme isDark];
    self.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:dark ? 0.5 : 0.3];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(dismiss)];
    [self addGestureRecognizer:tap];

    CGFloat W = CGRectGetWidth(self.bounds);
    CGFloat H = CGRectGetHeight(self.bounds);
    CGFloat w = MIN(W - 24, 360);
    UIFont *msgFont = [UIFont systemFontOfSize:12.5];
    CGFloat msgH = [message boundingRectWithSize:CGSizeMake(w - 36, 500)
        options:NSStringDrawingUsesLineFragmentOrigin
        attributes:@{NSFontAttributeName: msgFont} context:nil].size.height + 12;
    msgH = MIN(210, MAX(40, msgH));
    CGFloat rowH = 44;
    CGFloat h = 14 + 22 + 8 + msgH + 10 + rowH * (CGFloat)actions.count + 12;

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake((W - w) / 2, H - h - 12, w, h)];
    card.backgroundColor = [QKMTheme card];
    card.layer.cornerRadius = 22;
    card.layer.borderWidth = dark ? 0.5 : 1.0 / [UIScreen mainScreen].scale;
    card.layer.borderColor = [QKMTheme line].CGColor;
    card.layer.shadowColor = [UIColor blackColor].CGColor;
    card.layer.shadowOpacity = 0.18;
    card.layer.shadowRadius = 18;
    card.layer.shadowOffset = CGSizeMake(0, 6);
    self.sheet = card;
    [self addSubview:card];

    UILabel *tl = [[UILabel alloc] initWithFrame:CGRectMake(18, 14, w - 36, 22)];
    tl.text = title;
    tl.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    tl.textColor = [QKMTheme ink];
    tl.textAlignment = NSTextAlignmentCenter;
    [card addSubview:tl];

    UITextView *tv = [[UITextView alloc] initWithFrame:CGRectMake(14, 44, w - 28, msgH)];
    tv.text = message;
    tv.font = msgFont;
    tv.textColor = [QKMTheme sub];
    tv.backgroundColor = [UIColor clearColor];
    tv.editable = NO;
    tv.selectable = YES;
    tv.scrollEnabled = YES;
    tv.textContainerInset = UIEdgeInsetsMake(2, 4, 2, 4);
    [card addSubview:tv];

    CGFloat y = 44 + msgH + 10;
    for (NSUInteger i = 0; i < actions.count; i++) {
        NSDictionary *a = actions[i];
        BOOL destructive = [a[@"destructive"] boolValue];
        BOOL cancel = [a[@"cancel"] boolValue];
        UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(0, y, w, 0.5)];
        sep.backgroundColor = [QKMTheme line];
        [card addSubview:sep];

        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(0, y + 0.5, w, rowH - 0.5);
        b.tag = (NSInteger)i;
        [b setTitle:a[@"title"] forState:UIControlStateNormal];
        [b setTitleColor:destructive ? [UIColor systemRedColor]
                         : [QKMTheme ink] forState:UIControlStateNormal];
        b.titleLabel.font = cancel ? [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold]
                                  : [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
        [b addTarget:self action:@selector(actionTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:b];
        y += rowH;
    }

    self.alpha = 0;
    CGRect f = card.frame;
    card.frame = CGRectOffset(f, 0, 60);
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut
        animations:^{ self.alpha = 1; card.frame = f; } completion:nil];
}

- (void)actionTapped:(UIButton *)b {
    NSArray<NSDictionary *> *actions = self.actions;
    NSInteger i = b.tag;
    if (i >= 0 && i < (NSInteger)actions.count) {
        QKMActionBlock block = actions[i][@"block"];
        [self dismiss];
        if (block) block();
    } else {
        [self dismiss];
    }
}

- (void)dismiss {
    UIView *card = self.sheet;
    [UIView animateWithDuration:0.18 animations:^{
        self.alpha = 0;
        if (card) card.frame = CGRectOffset(card.frame, 0, 60);
    } completion:^(__unused BOOL done) { [self removeFromSuperview]; }];
}

@end

#pragma mark - 取件码卡片

@interface QKMCodeCell : UITableViewCell
- (void)configureWithRecord:(NSDictionary *)r;
@end

@implementation QKMCodeCell {
    UIView *_bg;
    UIView *_strip;
    UIView *_chip;
    UILabel *_chipText;
    UIImageView *_chipIcon;
    UILabel *_watermark;
    UILabel *_title;
    UILabel *_time;
    UILabel *_deadline;
    UILabel *_code;
    UILabel *_meta;
    UIImageView *_action;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _bg = [[UIView alloc] init];
        _bg.layer.cornerRadius = 20;
        _bg.clipsToBounds = YES;
        [self.contentView addSubview:_bg];

        _strip = [[UIView alloc] init];
        [_bg addSubview:_strip];

        // 背景文字遮罩：哪家快递 / 哪个驿站
        _watermark = [[UILabel alloc] init];
        _watermark.textAlignment = NSTextAlignmentRight;
        _watermark.font = [UIFont systemFontOfSize:31 weight:UIFontWeightHeavy];
        _watermark.adjustsFontSizeToFitWidth = YES;
        _watermark.minimumScaleFactor = 0.6;
        _watermark.userInteractionEnabled = NO;
        [_bg addSubview:_watermark];

        _chip = [[UIView alloc] init];
        _chip.layer.cornerRadius = 17;
        [_bg addSubview:_chip];
        _chipText = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 34, 34)];
        _chipText.textAlignment = NSTextAlignmentCenter;
        _chipText.textColor = [UIColor whiteColor];
        _chipText.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        [_chip addSubview:_chipText];

        // 认不出具体快递时（短信 / 通知 / 扫码 这类），左边画一个来源图标而不是「码」字
        _chipIcon = [[UIImageView alloc] initWithFrame:CGRectMake(8, 8, 18, 18)];
        _chipIcon.contentMode = UIViewContentModeScaleAspectFit;
        _chipIcon.tintColor = [UIColor whiteColor];
        _chipIcon.hidden = YES;
        [_chip addSubview:_chipIcon];

        _title = [[UILabel alloc] init];
        _title.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
        [_bg addSubview:_title];

        _time = [[UILabel alloc] init];
        _time.font = [UIFont systemFontOfSize:10.5];
        [_bg addSubview:_time];

        // 右侧剩余时间：还剩 5 小时 / 今天 21 点前 / 已超 2 小时
        _deadline = [[UILabel alloc] init];
        _deadline.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        _deadline.textAlignment = NSTextAlignmentRight;
        _deadline.adjustsFontSizeToFitWidth = YES;
        _deadline.minimumScaleFactor = 0.8;
        [_bg addSubview:_deadline];

        _code = [[UILabel alloc] init];
        _code.font = [UIFont monospacedDigitSystemFontOfSize:27 weight:UIFontWeightBold];
        _code.adjustsFontSizeToFitWidth = YES;
        _code.minimumScaleFactor = 0.7;
        [_bg addSubview:_code];

        _meta = [[UILabel alloc] init];
        _meta.font = [UIFont systemFontOfSize:10.5];
        _meta.lineBreakMode = NSLineBreakByTruncatingTail;
        [_bg addSubview:_meta];

        _action = [[UIImageView alloc] init];
        _action.contentMode = UIViewContentModeScaleAspectFit;
        [_bg addSubview:_action];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = CGRectGetWidth(self.contentView.bounds);
    CGFloat w = W - 28, h = 116;
    _bg.frame = CGRectMake(14, 5, w, h);

    _strip.frame = CGRectMake(0, 0, 4, h);
    _watermark.frame = CGRectMake(w * 0.28, 34, w * 0.72 - 14, 48);
    _chip.frame = CGRectMake(16, 16, 34, 34);
    // 到期时间按实际文字宽度右对齐；时间/来源行只用到它的左边，
    // 两段文字永远不重叠（3.4.2 修：以前固定 168pt 宽，会互相盖住）。
    NSString *dl = _deadline.hidden ? @"" : (_deadline.text ?: @"");
    CGFloat dlW = 0;
    if (dl.length) {
        dlW = ceil([dl sizeWithAttributes:@{NSFontAttributeName: _deadline.font}].width) + 2;
        dlW = MIN(dlW, floor(w * 0.46));
    }
    _title.frame = CGRectMake(60, 15, w - 60 - 22, 20);
    _deadline.frame = CGRectMake(w - 16 - dlW, 32, dlW, 17);
    CGFloat timeRight = dlW > 0 ? (w - 16 - dlW - 10) : (w - 16);
    _time.frame = CGRectMake(60, 35, MAX(80, timeRight - 60), 15);
    _code.frame = CGRectMake(60, 56, w - 60 - 62, 36);
    _meta.frame = CGRectMake(60, 95, w - 60 - 30, 13);
    _action.frame = CGRectMake(w - 38, 62, 22, 22);
}

- (void)configureWithRecord:(NSDictionary *)r {
    QKMBrand *brand = [QKMBrand brandForRecord:r];
    BOOL done = [r[QKMKeyDone] boolValue];
    NSDate *date = r[QKMKeyDate];
    BOOL dark = [QKMTheme isDark];

    _bg.backgroundColor = done ? [QKMTheme cardSoft] : [QKMTheme card];
    _bg.layer.borderWidth = dark ? 0.5 : 1.0 / [UIScreen mainScreen].scale;
    _bg.layer.borderColor = [QKMTheme line].CGColor;

    _strip.backgroundColor = done ? [QKMTheme line] : brand.color;

    _chip.backgroundColor = done ? [QKMTheme line] : brand.color;
    if (brand.generic) {
        // 认不出具体快递：画来源图标（短信气泡 / 铃铛 / 取景框），不再显示一个「码」字
        _chipText.hidden = YES;
        _chipIcon.hidden = NO;
        _chipIcon.image = QKMSourceSymbol(r[QKMKeySource] ?: @"");
        _chipIcon.tintColor = done ? [QKMTheme sub] : [UIColor whiteColor];
    } else {
        _chipIcon.hidden = YES;
        _chipText.hidden = NO;
        _chipText.text = brand.shortName;
        _chipText.textColor = done ? [QKMTheme sub] : [UIColor whiteColor];
    }

    // 标题：驿站名优先（去哪儿取），没有驿站就写品牌
    NSString *station = r[QKMKeyStation] ?: @"";
    NSString *title = station.length ? station : brand.name;
    if ([title isEqualToString:@"其它"] || !title.length) title = brand.name;
    _title.text = title;
    _title.textColor = done ? [QKMTheme sub] : [QKMTheme ink];

    NSString *src = QKMDisplaySource(r[QKMKeySource] ?: @"");
    if ([src isEqualToString:title]) src = @"";   // 标题已经是「短信」了，别再说一遍
    _time.text = [NSString stringWithFormat:@"%@%@%@", QKMWhen(date),
                  src.length ? @" · " : @"", src];
    _time.textColor = [QKMTheme sub];

    // 剩余时间：已取的不显示；2 小时内 / 已超时用橙色强调
    NSString *dl = done ? @"" : [QKMParser deadlineTextForRecord:r];
    _deadline.hidden = !dl.length;
    _deadline.text = dl;
    if ([dl hasPrefix:@"已超"]) {
        _deadline.textColor = [UIColor colorWithRed:0.87 green:0.28 blue:0.25 alpha:1.0];
    } else if ([QKMParser isRecordUrgent:r]) {
        _deadline.textColor = QKMOrange();
    } else {
        _deadline.textColor = [QKMTheme sub];
    }

    // 3.5.1：无码提醒用「待取件」占位，颜色用强调色，和真码区分开
    BOOL reminder = [QKMStore isReminder:r];
    _code.text = [QKMStore displayCodeForRecord:r];
    NSMutableAttributedString *as = [[NSMutableAttributedString alloc]
        initWithString:_code.text attributes:@{
            NSFontAttributeName: reminder
                ? [UIFont systemFontOfSize:23 weight:UIFontWeightBold]
                : [UIFont monospacedDigitSystemFontOfSize:27 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: done ? [QKMTheme sub]
                                                : (reminder ? [QKMTheme accent] : [QKMTheme ink]),
            NSKernAttributeName: @(reminder ? 0.6 : 1.2)
        }];
    if (done) {
        [as addAttribute:NSStrikethroughStyleAttributeName value:@(NSUnderlineStyleSingle)
                   range:NSMakeRange(0, as.length)];
        [as addAttribute:NSStrikethroughColorAttributeName value:[QKMTheme sub]
                   range:NSMakeRange(0, as.length)];
    }
    _code.attributedText = as;

    NSString *addr = r[QKMKeyAddress] ?: @"";
    NSString *cat = r[QKMKeyCategory] ?: brand.category;
    if (reminder) {
        NSInteger hits = [r[QKMKeyHits] integerValue];
        _meta.text = [NSString stringWithFormat:@"%@%@ · 点一下打开",
                      r[QKMKeyHint] ?: @"通知提醒",
                      hits > 1 ? [NSString stringWithFormat:@"（%ld 条）", (long)hits] : @""];
    } else if (addr.length) {
        _meta.text = [NSString stringWithFormat:@"%@ · %@", cat.length ? cat : @"包裹", addr];
    } else {
        _meta.text = cat.length ? cat : @"本机记录";
    }
    // 3.5.2：丰巢订单详情捞回来的格口 / 运单号也摊在这一行（信息不够再补一行没必要）
    if (!reminder && ([r[QKMKeySlot] length] || [r[QKMKeyWaybill] length])) {
        NSMutableArray *parts = [NSMutableArray array];
        if (cat.length) [parts addObject:cat];
        if ([r[QKMKeySlot] length]) [parts addObject:r[QKMKeySlot]];
        _meta.text = [parts componentsJoinedByString:@" · "];
    }
    _meta.textColor = [QKMTheme sub];

    // 背景文字遮罩：品牌名（韵达快递 / 菜鸟驿站 …）
    _watermark.text = brand.name;
    _watermark.textColor = [brand.color colorWithAlphaComponent:
        done ? [QKMTheme watermarkAlpha] * 0.5 : [QKMTheme watermarkAlpha]];

    NSString *icon = done ? @"checkmark.circle.fill" : @"doc.on.doc";
    UIImage *img = nil;
    @try { img = [UIImage systemImageNamed:icon]; } @catch (__unused NSException *e) { img = nil; }
    _action.image = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    _action.tintColor = done ? [QKMTheme accent] : [[QKMTheme sub] colorWithAlphaComponent:0.75];

    // 到期文字在 layout 之后才确定，重排一次，让右侧标签不吃掉时间行
    [self setNeedsLayout];
}

@end

#pragma mark - 分组标题行（同一家驿站 / 柜机有几件）

@interface QKMGroupCell : UITableViewCell
- (void)configureWithTitle:(NSString *)title count:(NSUInteger)count collapsed:(BOOL)collapsed;
@end

@implementation QKMGroupCell {
    UIImageView *_chevron;
    UILabel *_title;
    UILabel *_count;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _chevron = [[UIImageView alloc] init];
        _chevron.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_chevron];

        _title = [[UILabel alloc] init];
        _title.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        _title.textColor = [QKMTheme ink];
        _title.adjustsFontSizeToFitWidth = YES;
        _title.minimumScaleFactor = 0.8;
        [self.contentView addSubview:_title];

        _count = [[UILabel alloc] init];
        _count.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightSemibold];
        _count.textColor = [QKMTheme accent];
        _count.backgroundColor = [QKMTheme accentSoft];
        _count.textAlignment = NSTextAlignmentCenter;
        _count.layer.cornerRadius = 9;
        _count.clipsToBounds = YES;
        [self.contentView addSubview:_count];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = CGRectGetWidth(self.contentView.bounds);
    _chevron.frame = CGRectMake(16, 12, 13, 13);
    _title.frame = CGRectMake(35, 8, W - 120, 20);
    NSString *s = _count.text ?: @"";
    CGFloat cw = MAX(24, 7.0 * s.length + 14);
    _count.frame = CGRectMake(W - 16 - cw, 9, cw, 18);
}

- (void)configureWithTitle:(NSString *)title count:(NSUInteger)count collapsed:(BOOL)collapsed {
    _title.text = title;
    _count.text = count > 99 ? @"99+" : [NSString stringWithFormat:@"%lu", (unsigned long)count];
    _count.hidden = (count == 0);
    NSString *sym = collapsed ? @"chevron.right" : @"chevron.down";
    UIImage *img = nil;
    @try { img = [UIImage systemImageNamed:sym]; } @catch (__unused NSException *e) {}
    _chevron.image = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    _chevron.tintColor = [QKMTheme sub];
    [self setNeedsLayout];
}

@end

#pragma mark - 在途卡片

@interface QKMTransitCell : UITableViewCell
- (void)configureWithTransit:(NSDictionary *)t;
@end

@implementation QKMTransitCell {
    UIView *_bg;
    UIView *_strip;
    UIView *_chip;
    UILabel *_chipText;
    UIImageView *_chipIcon;
    UILabel *_com;
    UILabel *_state;
    UILabel *_updated;
    UILabel *_num;
    UILabel *_latest;
    UIImageView *_arrow;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _bg = [[UIView alloc] init];
        _bg.layer.cornerRadius = 18;
        _bg.clipsToBounds = YES;
        [self.contentView addSubview:_bg];

        _strip = [[UIView alloc] init];
        [_bg addSubview:_strip];

        // 3.4.4：左边补一个公司图标（品牌色小块 + 单字 / 包裹图标），跟取件码卡片一致
        _chip = [[UIView alloc] init];
        _chip.layer.cornerRadius = 12;
        [_bg addSubview:_chip];

        _chipText = [[UILabel alloc] init];
        _chipText.textAlignment = NSTextAlignmentCenter;
        _chipText.textColor = [UIColor whiteColor];
        _chipText.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        [_chip addSubview:_chipText];

        _chipIcon = [[UIImageView alloc] init];
        _chipIcon.contentMode = UIViewContentModeScaleAspectFit;
        _chipIcon.tintColor = [UIColor whiteColor];
        _chipIcon.hidden = YES;
        [_chip addSubview:_chipIcon];

        _com = [[UILabel alloc] init];
        _com.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
        _com.lineBreakMode = NSLineBreakByTruncatingTail;
        [_bg addSubview:_com];

        _state = [[UILabel alloc] init];
        _state.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold];
        _state.textAlignment = NSTextAlignmentCenter;
        _state.layer.cornerRadius = 8;
        _state.clipsToBounds = YES;
        [_bg addSubview:_state];

        _updated = [[UILabel alloc] init];
        _updated.font = [UIFont systemFontOfSize:10.5];
        _updated.textAlignment = NSTextAlignmentRight;
        [_bg addSubview:_updated];

        _num = [[UILabel alloc] init];
        _num.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
        _num.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [_bg addSubview:_num];

        _latest = [[UILabel alloc] init];
        _latest.font = [UIFont systemFontOfSize:11.5];
        _latest.lineBreakMode = NSLineBreakByTruncatingTail;
        [_bg addSubview:_latest];

        _arrow = [[UIImageView alloc] init];
        _arrow.contentMode = UIViewContentModeScaleAspectFit;
        [_bg addSubview:_arrow];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = CGRectGetWidth(self.contentView.bounds);
    CGFloat w = W - 28, h = 84;
    _bg.frame = CGRectMake(14, 5, w, h);
    _strip.frame = CGRectMake(0, 0, 4, h);
    _chip.frame = CGRectMake(14, 14, 34, 34);
    _chipText.frame = CGRectMake(0, 0, 34, 34);
    _chipIcon.frame = CGRectMake(8, 8, 18, 18);
    _com.frame = CGRectMake(58, 11, w - 58 - 16 - 68, 20);
    _state.frame = CGRectMake(w - 16 - 62, 12, 62, 18);
    _num.frame = CGRectMake(58, 33, w - 58 - 16 - 80, 16);
    _updated.frame = CGRectMake(w - 16 - 78, 33, 78, 15);
    _latest.frame = CGRectMake(58, 56, w - 58 - 40, 16);
    _arrow.frame = CGRectMake(w - 30, 56, 14, 14);
}

- (void)configureWithTransit:(NSDictionary *)t {
    BOOL dark = [QKMTheme isDark];
    _bg.backgroundColor = [QKMTheme card];
    _bg.layer.borderWidth = dark ? 0.5 : 1.0 / [UIScreen mainScreen].scale;
    _bg.layer.borderColor = [QKMTheme line].CGColor;

    NSString *comName = t[QKMTransitKeyComName] ?: @"快递";
    NSString *com = t[QKMTransitKeyCom] ?: @"";
    QKMBrand *brand = [QKMBrand brandForCompany:com name:comName];
    _strip.backgroundColor = brand.color;

    _chip.backgroundColor = brand.color;
    if (brand.generic || ![brand.shortName length]) {
        _chipText.hidden = YES;
        _chipIcon.hidden = NO;
        _chipIcon.image = QKMSourceSymbol(@"在途");
        _chipIcon.tintColor = [UIColor whiteColor];
    } else {
        _chipIcon.hidden = YES;
        _chipText.hidden = NO;
        _chipText.text = brand.shortName;
    }

    _com.text = comName;
    _com.textColor = [QKMTheme ink];

    NSString *st = t[QKMTransitKeyStateText] ?: @"在途";
    _state.text = st;
    UIColor *tone = brand.color;
    if ([t[QKMTransitKeyState] isEqualToString:@"3"])
        tone = [UIColor colorWithRed:0.227 green:0.655 blue:0.427 alpha:1.0];
    else if ([t[QKMTransitKeyState] isEqualToString:@"5"]) tone = QKMOrange();
    else if ([t[QKMTransitKeyState] isEqualToString:@"2"] ||
             [t[QKMTransitKeyState] isEqualToString:@"4"])
        tone = [UIColor colorWithRed:0.839 green:0.271 blue:0.271 alpha:1.0];
    _state.backgroundColor = [tone colorWithAlphaComponent:dark ? 0.22 : 0.13];
    _state.textColor = tone;

    NSDate *up = t[QKMTransitKeyUpdated];
    _updated.text = [up isKindOfClass:[NSDate class]] ? QKMWhen(up) : @"";
    _updated.textColor = [QKMTheme sub];

    _num.text = t[QKMTransitKeyNum] ?: @"";
    _num.textColor = [QKMTheme sub];

    NSString *latest = t[QKMTransitKeyLatest] ?: @"";
    NSString *lt = t[QKMTransitKeyLatestTime] ?: @"";
    if (!latest.length) latest = @"还没取到轨迹，点一下刷新";
    _latest.text = lt.length > 5
        ? [NSString stringWithFormat:@"%@ · %@", [lt substringFromIndex:5], latest]
        : latest;
    _latest.textColor = [QKMTheme ink];

    UIImage *img = nil;
    @try { img = [UIImage systemImageNamed:@"chevron.right"]; } @catch (__unused NSException *e) {}
    _arrow.image = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    _arrow.tintColor = [[QKMTheme sub] colorWithAlphaComponent:0.7];

    [self setNeedsLayout];
}

@end

#pragma mark - 面板视图

@interface QKMPanelView : UIView <UITableViewDataSource, UITableViewDelegate>
@end

@interface QKMPanelView ()
- (void)reloadCodes:(BOOL)fromDisk;
- (void)showBannerForCode:(NSString *)code station:(NSString *)station;
- (void)switchTo:(NSInteger)i;
- (NSInteger)currentTab;
@end

@implementation QKMPanelView {
    UIView *_shadow;
    UIView *_card;
    UIView *_content;
    QKMSegmentBar *_seg;
    UILabel *_countLabel;
    UIView *_bottomBar;
    UIButton *_transitRefresh;   // 3.4.5：在途页顶部「立即刷新轨迹」
    QKMTabItem *_tabs[4];
    UITableView *_table;
    UIScrollView *_grid;
    UIScrollView *_settings;
    NSArray<NSDictionary *> *_pending;
    NSArray<NSDictionary *> *_done;
    /// 表格行模型：{kind: header/record, title, count, collapsed, record}
    /// 分组标题做成普通行，滚动时不会像 section header 那样黏在顶部。
    NSArray<NSDictionary *> *_items;
    NSMutableSet<NSString *> *_collapsedGroups;
    UIView *_addSheet;
    UITextView *_addText;
    UILabel *_addPreview;
    UIView *_banner;
    UIView *_toast;
    CGFloat _cw, _ch;
    NSInteger _filterMode;      // 0 全部 / 1 待取 / 2 已取
    NSInteger _tab;
    BOOL _busy;
    QKMReorder *_reorder;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _pending = @[];
        _done = @[];
        _items = @[];
        _collapsedGroups = [NSMutableSet set];
        _filterMode = 1;        // 默认停在「待取」：打开就看见要取什么
        _tab = 0;
    }
    return self;
}

- (NSInteger)currentTab { return _tab; }

- (void)build {
    CGFloat W = CGRectGetWidth(self.bounds), H = CGRectGetHeight(self.bounds);
    UIView *dim = [[UIView alloc] initWithFrame:self.bounds];
    dim.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.42];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [dim addGestureRecognizer:[[UITapGestureRecognizer alloc]
        initWithTarget:[QKMPanel shared] action:@selector(dismiss)]];
    [self addSubview:dim];

    _cw = MIN(W - 20, 392);
    _ch = MIN(H - 92, 668);

    _shadow = [[UIView alloc] initWithFrame:CGRectMake((W - _cw) / 2, (H - _ch) / 2, _cw, _ch)];
    _shadow.backgroundColor = [UIColor clearColor];
    _shadow.layer.shadowColor = [UIColor blackColor].CGColor;
    _shadow.layer.shadowOpacity = 0.28;
    _shadow.layer.shadowRadius = 26;
    _shadow.layer.shadowOffset = CGSizeMake(0, 12);
    [self addSubview:_shadow];

    _card = [[UIView alloc] initWithFrame:_shadow.bounds];
    _card.layer.cornerRadius = 26;
    _card.clipsToBounds = YES;
    if ([QKMGlass onForTarget:0]) {
        [QKMGlass applyToView:_card corner:26];
    } else {
        _card.backgroundColor = [QKMTheme page];
    }
    [_shadow addSubview:_card];

    // ── 头部：品牌块 + 标题 + 待取统计 + 关闭
    UIView *logo = [[UIView alloc] initWithFrame:CGRectMake(18, 20, 34, 34)];
    logo.layer.cornerRadius = 11;
    CAGradientLayer *lg = [CAGradientLayer layer];
    lg.frame = logo.bounds;
    lg.colors = @[(id)[QKMTheme accent].CGColor,
                  (id)[[QKMTheme darker:[QKMTheme accent] amount:0.22] CGColor]];
    lg.startPoint = CGPointMake(0, 0);
    lg.endPoint = CGPointMake(1, 1);
    lg.cornerRadius = 11;
    [logo.layer addSublayer:lg];
    UILabel *lgT = [[UILabel alloc] initWithFrame:logo.bounds];
    lgT.text = @"码";
    lgT.textColor = [UIColor whiteColor];
    lgT.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    lgT.textAlignment = NSTextAlignmentCenter;
    [logo addSubview:lgT];
    [_card addSubview:logo];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(60, 18, _cw - 120, 24)];
    title.text = @"取件快码";
    title.font = [UIFont systemFontOfSize:19 weight:UIFontWeightBold];
    title.textColor = [QKMTheme ink];
    [_card addSubview:title];

    _countLabel = [[UILabel alloc] initWithFrame:CGRectMake(60, 40, _cw - 120, 16)];
    _countLabel.font = [UIFont systemFontOfSize:11.5];
    _countLabel.textColor = [QKMTheme sub];
    [_card addSubview:_countLabel];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
    close.frame = CGRectMake(_cw - 46, 24, 30, 30);
    close.backgroundColor = [QKMTheme cardSoft];
    close.layer.cornerRadius = 15;
    UIImage *x = nil;
    @try { x = [UIImage systemImageNamed:@"xmark"]; } @catch (__unused NSException *e) {}
    [close setImage:[x imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]
           forState:UIControlStateNormal];
    close.tintColor = [QKMTheme sub];
    [close addTarget:[QKMPanel shared] action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:close];

    _seg = [[QKMSegmentBar alloc] initWithFrame:CGRectMake(14, 68, _cw - 28, 36)
                                        titles:@[@"取件码", @"查件", @"设置"]];
    __weak typeof(self) weakSelf = self;
    _seg.onChange = ^(NSInteger i) { [weakSelf switchTo:i]; };
    [_card addSubview:_seg];

    _content = [[UIView alloc] initWithFrame:CGRectMake(0, 112, _cw, _ch - 112)];
    _content.clipsToBounds = YES;
    [_card addSubview:_content];

    [self buildCodes];
    [self buildGrid];
    [self buildSettings];
    [self switchTo:0];
}

#pragma mark 取件码清单

- (void)buildCodes {
    // 唯一的添加入口 —— 从剪贴板读取。面板里没有输入框，所以永远不会拉起系统键盘。
    UIButton *paste = [UIButton buttonWithType:UIButtonTypeCustom];
    paste.frame = CGRectMake(14, 4, _cw - 28, 42);
    paste.tag = 9002;
    paste.backgroundColor = [QKMTheme card];
    paste.layer.cornerRadius = 14;
    paste.layer.borderColor = [QKMTheme line].CGColor;
    paste.layer.borderWidth = 1;
    [paste addTarget:self action:@selector(pasteAndAdd) forControlEvents:UIControlEventTouchUpInside];
    [_content addSubview:paste];

    UIView *plus = [[UIView alloc] initWithFrame:CGRectMake(12, 11, 20, 20)];
    plus.backgroundColor = [QKMTheme accentSoft];
    plus.layer.cornerRadius = 10;
    plus.userInteractionEnabled = NO;
    UILabel *pl = [[UILabel alloc] initWithFrame:plus.bounds];
    pl.text = @"＋";
    pl.textColor = [QKMTheme accent];
    pl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    pl.textAlignment = NSTextAlignmentCenter;
    [plus addSubview:pl];
    [paste addSubview:plus];

    UILabel *pt = [[UILabel alloc] initWithFrame:CGRectMake(40, 11, _cw - 28 - 60, 20)];
    pt.text = @"从剪贴板收录短信 / 通知";
    pt.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    pt.textColor = [QKMTheme ink];
    pt.userInteractionEnabled = NO;
    [paste addSubview:pt];

    UIImageView *arrow = [[UIImageView alloc] initWithFrame:CGRectMake(_cw - 28 - 30, 15, 14, 14)];
    UIImage *ch = nil;
    @try { ch = [UIImage systemImageNamed:@"chevron.right"]; } @catch (__unused NSException *e) {}
    arrow.image = [ch imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    arrow.tintColor = [QKMTheme sub];
    [paste addSubview:arrow];

    // 3.4.5：在途胶囊下，「从剪贴板收录」正下方多一个「立即刷新轨迹」
    _transitRefresh = [UIButton buttonWithType:UIButtonTypeCustom];
    _transitRefresh.frame = CGRectMake(14, 50, _cw - 28, 34);
    _transitRefresh.tag = 9003;
    _transitRefresh.backgroundColor = [QKMTheme accentSoft];
    _transitRefresh.layer.cornerRadius = 12;
    [_transitRefresh setTitleColor:[QKMTheme accent] forState:UIControlStateNormal];
    _transitRefresh.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    [_transitRefresh addTarget:self action:@selector(transitQuickRefreshTapped:)
              forControlEvents:UIControlEventTouchUpInside];
    _transitRefresh.hidden = YES;
    [_content addSubview:_transitRefresh];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.dataSource = self;
    _table.delegate = self;
    _table.backgroundColor = [UIColor clearColor];
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.rowHeight = 126;
    _table.tableFooterView = [UIView new];
    _table.showsVerticalScrollIndicator = NO;
    _table.contentInset = UIEdgeInsetsMake(2, 0, 6, 0);
    _table.sectionHeaderHeight = 0;
    _table.sectionFooterHeight = 0;
    [_content addSubview:_table];

    [self buildBottomBar];
    [self layoutCodeArea];
    [self updateTabSelection];
}

- (void)layoutCodeArea {
    BOOL menu = [QKMConfig floatMenuEnabled];
    CGFloat h = CGRectGetHeight(_content.bounds);
    CGFloat bottom = menu ? 84 : 10;
    // 3.4.6：原来这里多加了一个 `menu &&` 条件 —— 用户把「悬浮菜单」关掉后，
    // 底部胶囊虽然还能切到在途，但「立即刷新轨迹」永远不显示。按钮只跟
    // 「当前在取件码页 + 在途胶囊」有关，跟悬浮菜单开关无关。
    BOOL transit = (_tab == 0 && _filterMode == 3);
    if (_transitRefresh) {
        _transitRefresh.hidden = !transit;
        _transitRefresh.frame = CGRectMake(14, 50, _cw - 28, 34);
        if (transit && _transitRefresh.enabled) {
            [_transitRefresh setTitle:[NSString stringWithFormat:@"立即刷新轨迹 · 已跟踪 %lu 单",
                                       (unsigned long)[QKMTransit items].count]
                             forState:UIControlStateNormal];
        }
        [_content bringSubviewToFront:_transitRefresh];
    }
    UIView *paste = [_content viewWithTag:9002];
    if (paste) [_content bringSubviewToFront:paste];
    CGFloat top = transit ? 90 : 48;
    _table.frame = CGRectMake(0, top, _cw, MAX(h - top - bottom, 80));
    _bottomBar.hidden = !menu || _tab != 0;
}

/// 底部悬浮胶囊：全部 / 待取 / 已取
- (void)buildBottomBar {
    CGFloat h = 64;
    _bottomBar = [[UIView alloc] initWithFrame:CGRectMake(12, _ch - h - 12, _cw - 24, h)];
    _bottomBar.backgroundColor = [QKMTheme card];
    _bottomBar.layer.cornerRadius = 22;
    _bottomBar.layer.borderWidth = 1;
    _bottomBar.layer.borderColor = [QKMTheme line].CGColor;
    _bottomBar.layer.shadowColor = [UIColor blackColor].CGColor;
    _bottomBar.layer.shadowOpacity = [QKMTheme isDark] ? 0.4 : 0.10;
    _bottomBar.layer.shadowRadius = 12;
    _bottomBar.layer.shadowOffset = CGSizeMake(0, 4);
    _bottomBar.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleWidth;

    NSMutableArray *defs = [NSMutableArray arrayWithArray:@[@[@"全部", @"square.grid.2x2"],
                                                            @[@"待取", @"shippingbox"],
                                                            @[@"已取", @"checkmark.circle"]]];
    // 3.5.0：在途核心功能关掉后，悬浮菜单里的「在途」胶囊一起消失（与 App 的 Tab 同步）。
    if ([QKMTransit enabled]) [defs addObject:@[@"在途", @"truck.box.fill"]];
    NSInteger n = (NSInteger)defs.count;
    CGFloat w = CGRectGetWidth(_bottomBar.bounds) / (CGFloat)MAX(n, 1);
    for (NSInteger i = 0; i < n; i++) {
        QKMTabItem *it = [[QKMTabItem alloc] initWithTitle:defs[i][0] symbol:defs[i][1]
                                                       col:i * w width:w];
        it.tag = 9100 + i;
        [it addTarget:self action:@selector(tabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_bottomBar addSubview:it];
        _tabs[i] = it;
    }
    for (NSInteger i = n; i < 4; i++) _tabs[i] = nil;
    [_card addSubview:_bottomBar];
}

- (void)tabTapped:(QKMTabItem *)it {
    _filterMode = it.tag - 9100;
    [self updateTabSelection];
    [self reloadCodes:NO];
    if (_filterMode == 3) {
        // 切到「在途」时顺手刷新一次（内部有 30 分钟节流，不会刷爆接口）
        __weak typeof(self) weakSelf = self;
        [QKMTransit refreshIfNeeded:^(BOOL changed) {
            if (changed) [weakSelf reloadCodes:NO];
        }];
    }
}

- (void)updateTabSelection {
    if (_filterMode == 3 && ![QKMTransit enabled]) _filterMode = 0;   // 胶囊没了，别停在空页
    for (NSInteger i = 0; i < 4; i++) _tabs[i].on = (_filterMode == i);
    [_tabs[1] setBadge:(NSInteger)_pending.count];
    // 在途胶囊只有开着时才存在（3.5.0）；关掉后 badge 也不该再出现
    if ([QKMTransit enabled]) [_tabs[3] setBadge:(NSInteger)[QKMTransit items].count];
}

- (void)reloadCodes:(BOOL)fromDisk {
    if (fromDisk) [[QKMStore shared] reload];
    NSMutableArray *p = [NSMutableArray array], *d = [NSMutableArray array];
    for (NSDictionary *r in [[QKMStore shared] records]) {
        if ([r[QKMKeyDone] boolValue]) [d addObject:r]; else [p addObject:r];
    }
    _pending = p;
    _done = d;
    [self rebuildItems];
    [_table reloadData];

    // 顶部统计：未取几件 + 已超期 / 今天之内到期几件（只统计原文写明到期时间的）
    NSUInteger due = 0, overdue = 0;
    NSDate *now = [NSDate date];
    NSDate *tomorrow = [[NSCalendar currentCalendar]
        startOfDayForDate:[NSDate dateWithTimeIntervalSinceNow:86400]];
    for (NSDictionary *r in p) {
        NSDate *e = [QKMParser deadlineForRecord:r];
        if (![e isKindOfClass:[NSDate class]]) continue;
        if ([e timeIntervalSinceDate:now] <= 0) overdue++;
        else if ([e compare:tomorrow] == NSOrderedAscending) due++;
    }
    if (_filterMode == 3) {
        NSArray *ts = [QKMTransit items];
        NSDate *up = [QKMTransit lastUpdated];
        _countLabel.text = [NSString stringWithFormat:@"在途 %lu 单 · %@",
                            (unsigned long)ts.count,
                            up ? [NSString stringWithFormat:@"%@更新", QKMWhen(up)] : @"待刷新"];
    } else if (overdue > 0) {
        _countLabel.text = [NSString stringWithFormat:@"未取 %lu 件 · 已超期 %lu 件",
                            (unsigned long)p.count, (unsigned long)overdue];
    } else if (due > 0) {
        _countLabel.text = [NSString stringWithFormat:@"未取 %lu 件 · 今日到期 %lu 件",
                            (unsigned long)p.count, (unsigned long)due];
    } else {
        _countLabel.text = [NSString stringWithFormat:@"未取 %lu 件 · 本机记录",
                            (unsigned long)p.count];
    }
    [self updateTabSelection];
    [self layoutCodeArea];
}

- (NSArray<NSDictionary *> *)rowsForTable {
    if (_filterMode == 1) return _pending;
    if (_filterMode == 2) return _done;
    if (_filterMode == 3) return @[];      // 在途卡片在 rebuildItems 里单独生成
    return [_pending arrayByAddingObjectsFromArray:_done];
}

/// 同一家（驿站 / 柜机 / 门店）归到一组；标题优先带上门店名
- (NSString *)groupTitleForRecord:(NSDictionary *)r {
    NSString *station = r[QKMKeyStation] ?: @"";
    if (!station.length || [station isEqualToString:@"其它"] || [station isEqualToString:@"手动添加"]) {
        QKMBrand *b = [QKMBrand brandForRecord:r];
        if (b.name.length) station = b.name;
    }
    if (!station.length) station = @"其它";

    // 原文里如果写了「菜鸟驿站(阳光花园店)」，标题就带上括号里的门店名
    NSString *raw = r[QKMKeyRaw] ?: @"";
    if (raw.length && station.length) {
        NSString *pat = [NSString stringWithFormat:@"%@\\s*[（(]([^）)]{2,14})[）)]",
                         [NSRegularExpression escapedPatternForString:station]];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:0 error:nil];
        NSTextCheckingResult *m = [re firstMatchInString:raw options:0 range:NSMakeRange(0, raw.length)];
        if (m && m.numberOfRanges > 1) {
            NSString *branch = [raw substringWithRange:[m rangeAtIndex:1]];
            if (branch.length) return [NSString stringWithFormat:@"%@(%@)", station, branch];
        }
    }
    return station;
}

/// 重算表格行（分组标题 + 组内记录），已被折叠的组只留标题
- (void)rebuildItems {
    // 在途不分组：一条运单一张卡，已签收排最后
    if (_filterMode == 3) {
        NSMutableArray *items = [NSMutableArray array];
        for (NSDictionary *t in [QKMTransit items]) [items addObject:@{@"kind": @2, @"transit": t}];
        _items = items;
        return;
    }
    NSArray *rows = [self rowsForTable];
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray *> *map = [NSMutableDictionary dictionary];
    for (NSDictionary *r in rows) {
        NSString *t = [self groupTitleForRecord:r];
        if (!map[t]) { map[t] = [NSMutableArray array]; [order addObject:t]; }
        [map[t] addObject:r];
    }

    // 待取的组按「最早到期」排前面，只剩已取的组沉到最后
    NSArray *sorted = [order sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSDate *da = [self earliestPendingDeadline:map[a]];
        NSDate *db = [self earliestPendingDeadline:map[b]];
        return [da compare:db];
    }];

    NSMutableArray *items = [NSMutableArray array];
    for (NSString *t in sorted) {
        NSArray *grp = map[t];
        BOOL collapsed = [_collapsedGroups containsObject:t];
        [items addObject:@{@"kind": @0, @"title": t, @"count": @(grp.count),
                           @"collapsed": @(collapsed)}];
        if (!collapsed) {
            for (NSDictionary *r in grp) [items addObject:@{@"kind": @1, @"record": r}];
        }
    }
    _items = items;
}

- (NSDate *)earliestPendingDeadline:(NSArray *)group {
    NSDate *best = [NSDate distantFuture];
    for (NSDictionary *r in group) {
        if ([r[QKMKeyDone] boolValue]) continue;
        NSDate *d = [QKMParser deadlineForRecord:r];
        if ([d compare:best] == NSOrderedAscending) best = d;
    }
    return best;
}

- (NSDictionary *)recordAtIndexPath:(NSIndexPath *)ip {
    if (ip.row < 0 || ip.row >= (NSInteger)_items.count) return nil;
    NSDictionary *it = _items[ip.row];
    return [it[@"kind"] integerValue] == 1 ? it[@"record"] : nil;
}

- (void)toggleGroupAtRow:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)_items.count) return;
    NSDictionary *it = _items[row];
    if ([it[@"kind"] integerValue] != 0) return;
    NSString *t = it[@"title"];
    if ([_collapsedGroups containsObject:t]) [_collapsedGroups removeObject:t];
    else [_collapsedGroups addObject:t];
    [self rebuildItems];
    [_table reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 1; }

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)_items.count;
}

- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row >= (NSInteger)_items.count) return 126;
    NSInteger kind = [_items[ip.row][@"kind"] integerValue];
    if (kind == 0) return 38;
    if (kind == 2) return 94;
    return 126;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row >= (NSInteger)_items.count) return [[UITableViewCell alloc] init];
    NSDictionary *it = _items[ip.row];
    if ([it[@"kind"] integerValue] == 0) {
        QKMGroupCell *c = [t dequeueReusableCellWithIdentifier:@"qkmgroup"];
        if (!c) c = [[QKMGroupCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"qkmgroup"];
        [c configureWithTitle:it[@"title"] count:[it[@"count"] unsignedIntegerValue]
                    collapsed:[it[@"collapsed"] boolValue]];
        return c;
    }
    if ([it[@"kind"] integerValue] == 2) {
        QKMTransitCell *c = [t dequeueReusableCellWithIdentifier:@"qkmtransit"];
        if (!c) c = [[QKMTransitCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"qkmtransit"];
        [c configureWithTransit:it[@"transit"]];
        return c;
    }
    QKMCodeCell *c = [t dequeueReusableCellWithIdentifier:@"qkmcode"];
    if (!c) c = [[QKMCodeCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"qkmcode"];
    [c configureWithRecord:it[@"record"]];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row >= 0 && ip.row < (NSInteger)_items.count) {
        NSDictionary *it = _items[ip.row];
        NSInteger kind = [it[@"kind"] integerValue];
        if (kind == 2) { [self showTracesForTransit:it[@"transit"]]; return; }
        if (kind == 0) { [self toggleGroupAtRow:ip.row]; return; }
    }
    NSDictionary *r = [self recordAtIndexPath:ip];
    if (!r) return;
    // 3.5.1：提醒卡没有码，点一下直接跳去对应 App 看码
    if ([QKMStore isReminder:r]) {
        NSArray *cands = [QKMConfig openCandidatesForStation:r[QKMKeyStation]
                                                     source:r[QKMKeySource]];
        if (cands.count) QKMOpenAt(cands, 0, nil);
        else [self toast:@"没有可跳转的 App"];
        return;
    }
    NSString *code = r[QKMKeyCode] ?: @"";
    dispatch_async(QKMPasteboardQueue(), ^{
        @try { [UIPasteboard generalPasteboard].string = code; } @catch (__unused NSException *e) {}
    });
    [self toast:[NSString stringWithFormat:@"已复制 %@", code]];
}

/// 3.4.5：点卡片 → 面板自绘动作弹层（SpringBoard 里没有 rootViewController，
/// 以前用 UIAlertController present 会静默失败，表现为「点了没反应」）。
/// 功能与桌面 App 完全对齐：看轨迹、单号刷新、重认公司、复制、浏览器、移除。
- (void)showTracesForTransit:(NSDictionary *)t {
    if (![t isKindOfClass:[NSDictionary class]]) return;
    NSString *num = t[QKMTransitKeyNum] ?: @"";
    NSString *comName = t[QKMTransitKeyComName] ?: @"快递";
    NSString *state = t[QKMTransitKeyStateText] ?: @"在途";
    NSArray *traces = t[QKMTransitKeyTraces];
    NSMutableString *body = [NSMutableString string];
    if ([traces isKindOfClass:[NSArray class]]) {
        NSInteger n = 0;
        for (NSDictionary *tr in traces) {
            if (n >= 8) break;
            NSString *tm = tr[@"time"] ?: @"";
            NSString *ctx = tr[@"context"] ?: @"";
            [body appendFormat:@"%@  %@\n", tm.length > 5 ? [tm substringFromIndex:5] : tm, ctx];
            n++;
        }
    }
    if (!body.length) body = [NSMutableString stringWithString:@"暂无轨迹，点「刷新这一单轨迹」试试"];

    NSString *from = t[QKMTransitKeyFrom] ?: @"";
    if (from.length) [body appendFormat:@"\n来源：%@", from];

    NSString *msg = [NSString stringWithFormat:@"%@\n\n%@", num, body];
    NSString *title = [NSString stringWithFormat:@"%@ · %@", comName, state];
    __weak typeof(self) wself = self;

    NSArray<NSDictionary *> *actions = @[
        @{ @"title": @"刷新这一单轨迹", @"block": [^{
            __strong typeof(wself) self = wself;
            if (self) [self refreshOneWaybill:num];
        } copy] },
        @{ @"title": @"重新识别快递公司", @"block": [^{
            __strong typeof(wself) self = wself;
            if (!self) return;
            [self toast:@"正在重新识别…"];
            [QKMTransit reverifyWaybill:num completion:^(NSString *name) {
                __strong typeof(wself) strongSelf = wself;
                if (!strongSelf) return;
                [strongSelf reloadCodes:NO];
                [strongSelf toast:name.length
                    ? [NSString stringWithFormat:@"已识别为 %@", name]
                    : @"这次没认出来，稍后再试"];
            }];
        } copy] },
        @{ @"title": @"复制运单号", @"block": [^{
            __strong typeof(wself) self = wself;
            dispatch_async(QKMPasteboardQueue(), ^{
                @try { [UIPasteboard generalPasteboard].string = num; } @catch (__unused NSException *e) {}
            });
            [self toast:[NSString stringWithFormat:@"已复制 %@", num]];
        } copy] },
        @{ @"title": @"浏览器看完整轨迹", @"block": [^{
            NSURL *url = [NSURL URLWithString:
                [NSString stringWithFormat:@"https://m.kuaidi100.com/result.jsp?nu=%@", num]];
            if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        } copy] },
        @{ @"title": @"移除这个单号", @"destructive": @YES, @"block": [^{
            __strong typeof(wself) self = wself;
            if (!self) return;
            [QKMTransit removeWaybill:num];
            [self reloadCodes:NO];
            [[QKMBubble shared] refresh];
            [self toast:@"已移除"];
        } copy] },
        @{ @"title": @"取消", @"cancel": @YES, @"block": [^{} copy] },
    ];

    UIWindow *w = [[QKMOverlay shared] window];
    UIView *host = w ?: (self.superview ?: self);
    [QKMActionSheet showInView:host title:title message:msg actions:actions];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)t
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    // 3.4.5：在途卡片左滑 → 删除 / 刷新轨迹。对列表里每一单都生效，
    // 不论来自淘宝、短信、通知还是手动添加。
    if (ip.row >= 0 && ip.row < (NSInteger)_items.count &&
        [_items[ip.row][@"kind"] integerValue] == 2) {
        NSDictionary *tr = _items[ip.row][@"transit"];
        NSString *num = tr[QKMTransitKeyNum] ?: @"";
        if (!num.length) return nil;
        __weak typeof(self) wself = self;
        UIContextualAction *del = [UIContextualAction
            contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除"
            handler:^(__unused UIContextualAction *a, __unused UIView *v, void (^ok)(BOOL)) {
                [QKMTransit removeWaybill:num];
                __strong typeof(wself) self = wself;
                if (self) { [self reloadCodes:NO]; [[QKMBubble shared] refresh]; }
                ok(YES);
            }];
        del.backgroundColor = [UIColor systemRedColor];
        UIContextualAction *ref = [UIContextualAction
            contextualActionWithStyle:UIContextualActionStyleNormal title:@"刷新轨迹"
            handler:^(__unused UIContextualAction *a, __unused UIView *v, void (^ok)(BOOL)) {
                ok(YES);
                __strong typeof(wself) self = wself;
                if (self) [self refreshOneWaybill:num];
            }];
        ref.backgroundColor = [QKMTheme accent];
        UISwipeActionsConfiguration *cfg =
            [UISwipeActionsConfiguration configurationWithActions:@[del, ref]];
        cfg.performsFirstActionWithFullSwipe = NO;
        return cfg;
    }
    NSDictionary *r = [self recordAtIndexPath:ip];
    if (!r) return nil;
    NSString *rid = r[QKMKeyID] ?: @"";
    BOOL done = [r[QKMKeyDone] boolValue];
    UIContextualAction *toggle = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleNormal
        title:done ? @"恢复" : @"已取"
        handler:^(UIContextualAction *a, UIView *v, void (^ok)(BOOL)) {
            [[QKMStore shared] setDone:!done forID:rid];
            [self reloadCodes:NO]; [[QKMBubble shared] refresh]; ok(YES);
        }];
    toggle.backgroundColor = [QKMTheme accent];
    UIContextualAction *del = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除"
        handler:^(UIContextualAction *a, UIView *v, void (^ok)(BOOL)) {
            [[QKMStore shared] removeID:rid];
            [self reloadCodes:NO]; [[QKMBubble shared] refresh]; ok(YES);
        }];
    UISwipeActionsConfiguration *cfg = [UISwipeActionsConfiguration configurationWithActions:@[del, toggle]];
    cfg.performsFirstActionWithFullSwipe = NO;
    return cfg;
}

#pragma mark 剪贴板添加

- (void)pasteAndAdd {
    if (_busy) { [self toast:@"正在处理，稍等一下"]; return; }
    _busy = YES;
    [self toast:@"正在读取剪贴板…"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        if (self->_busy) {
            self->_busy = NO;
            [self toast:@"读取剪贴板超时，再点一次试试"];
        }
    });
    __weak typeof(self) weakSelf = self;
    QKMLoadPasteboard(^(NSString *text) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self->_busy = NO;
        if (!text.length) {
            [self toast:@"剪贴板是空的，先在短信里复制全文"];
            return;
        }
        [self showAddSheetWithText:text];
    });
}

- (void)showAddSheetWithText:(NSString *)text {
    if (_addSheet) { [_addSheet removeFromSuperview]; _addSheet = nil; }
    UIView *sheet = [[UIView alloc] initWithFrame:self.bounds];
    sheet.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.45];
    sheet.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    CGFloat sw = MIN(_cw - 20, 352), sh = MIN(CGRectGetHeight(self.bounds) - 150, 396);
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake((CGRectGetWidth(self.bounds) - sw) / 2,
        (CGRectGetHeight(self.bounds) - sh) / 2, sw, sh)];
    box.backgroundColor = [QKMTheme card];
    box.layer.cornerRadius = 18;
    box.clipsToBounds = YES;
    [sheet addSubview:box];

    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, sw - 32, 22)];
    t.text = @"剪贴板内容 · 只读预览";
    t.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    t.textColor = [QKMTheme ink];
    [box addSubview:t];

    // 只读 UITextView：editable=NO + selectable=NO → 不会成为第一响应者，永不拉键盘
    _addText = [[UITextView alloc] initWithFrame:CGRectMake(12, 42, sw - 24, sh - 200)];
    _addText.font = [UIFont systemFontOfSize:13];
    _addText.textColor = [QKMTheme ink];
    _addText.editable = NO;
    _addText.selectable = NO;
    _addText.dataDetectorTypes = UIDataDetectorTypeNone;
    _addText.text = text;
    _addText.layer.cornerRadius = 10;
    _addText.layer.borderColor = [QKMTheme line].CGColor;
    _addText.layer.borderWidth = 1;
    _addText.backgroundColor = [QKMTheme cardSoft];
    [box addSubview:_addText];

    _addPreview = [[UILabel alloc] initWithFrame:CGRectMake(16, sh - 150, sw - 32, 40)];
    _addPreview.font = [UIFont systemFontOfSize:12];
    _addPreview.textColor = [QKMTheme accent];
    _addPreview.numberOfLines = 2;
    [box addSubview:_addPreview];
    [self updateAddPreviewForText:text];

    UIButton *refill = [UIButton buttonWithType:UIButtonTypeSystem];
    refill.frame = CGRectMake(12, sh - 104, 132, 34);
    [refill setTitle:@"重新读取剪贴板" forState:UIControlStateNormal];
    refill.titleLabel.font = [UIFont systemFontOfSize:12.5];
    [refill addTarget:self action:@selector(refillPasteboard) forControlEvents:UIControlEventTouchUpInside];
    [box addSubview:refill];

    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    copy.frame = CGRectMake(146, sh - 104, 110, 34);
    [copy setTitle:@"复制识别码" forState:UIControlStateNormal];
    copy.titleLabel.font = [UIFont systemFontOfSize:12.5];
    [copy addTarget:self action:@selector(copyFirstCode) forControlEvents:UIControlEventTouchUpInside];
    [box addSubview:copy];

    UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    cancel.frame = CGRectMake(12, sh - 62, 76, 40);
    [cancel setTitle:@"取消" forState:UIControlStateNormal];
    cancel.titleLabel.font = [UIFont systemFontOfSize:13];
    [cancel addTarget:self action:@selector(closeAddSheet) forControlEvents:UIControlEventTouchUpInside];
    [box addSubview:cancel];

    UIButton *ok = [UIButton buttonWithType:UIButtonTypeCustom];
    ok.frame = CGRectMake(sw - 100, sh - 62, 88, 40);
    ok.backgroundColor = [QKMTheme accent];
    ok.layer.cornerRadius = 12;
    [ok setTitle:@"收录" forState:UIControlStateNormal];
    [ok setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    ok.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [ok addTarget:self action:@selector(commitAdd) forControlEvents:UIControlEventTouchUpInside];
    [box addSubview:ok];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(96, sh - 58, sw - 200, 30)];
    hint.text = @"悬浮窗内已禁用系统键盘\n需要手敲请用桌面 App";
    hint.font = [UIFont systemFontOfSize:9];
    hint.textColor = [QKMTheme sub];
    hint.numberOfLines = 2;
    hint.textAlignment = NSTextAlignmentCenter;
    [box addSubview:hint];

    [self addSubview:sheet];
    _addSheet = sheet;
}

- (void)refillPasteboard {
    if (_busy) return;
    _busy = YES;
    __weak typeof(self) weakSelf = self;
    QKMLoadPasteboard(^(NSString *text) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self->_busy = NO;
        if (!text.length) { [self toast:@"剪贴板是空的"]; return; }
        self->_addText.text = text;
        [self updateAddPreviewForText:text];
    });
}

- (void)copyFirstCode {
    NSString *text = _addText.text ?: @"";
    NSArray *codes = [QKMParser codesFromText:text];
    if (!codes.count) { [self toast:@"这段里没识别到码"]; return; }
    NSString *code = codes.firstObject;
    dispatch_async(QKMPasteboardQueue(), ^{
        @try { [UIPasteboard generalPasteboard].string = code; } @catch (__unused NSException *e) {}
    });
    [self toast:[NSString stringWithFormat:@"已复制 %@", code]];
}

- (void)updateAddPreviewForText:(NSString *)text {
    if (!text.length) {
        _addPreview.text = @"剪贴板是空的，先在短信里复制全文";
        return;
    }
    _addPreview.text = @"正在识别…";
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSArray *codes = [QKMParser codesFromText:text];
            NSString *st = [QKMParser stationFromText:text section:@""];
            NSString *line = codes.count
                ? [NSString stringWithFormat:@"识别到 %lu 个码：%@ · 归类 %@",
                    (unsigned long)codes.count, [codes componentsJoinedByString:@" / "], st]
                : @"未识别到取件码 · 仍可点「收录」按整段保存";
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                if (![self->_addText.text isEqualToString:text]) return;
                self->_addPreview.text = line;
            });
        }
    });
}

- (void)closeAddSheet {
    [_addSheet removeFromSuperview];
    _addSheet = nil;
    _addText = nil;
    _addPreview = nil;
}

- (void)commitAdd {
    NSString *text = _addText.text ?: @"";
    if (!text.length) { [self toast:@"内容为空"]; return; }
    if (_busy) { [self toast:@"正在收录，稍等一下"]; return; }
    _busy = YES;

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSArray *codes = [QKMParser codesFromText:text];
            NSString *station = [QKMParser stationFromText:text section:@""];
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                NSInteger n = 0;
                @try {
                    if (codes.count) {
                        n = [[QKMStore shared] ingestText:text section:@"" source:@"悬浮窗" force:YES];
                    } else {
                        NSString *raw = [text stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                        if (raw.length <= 20 &&
                            [[QKMStore shared] addManualCode:raw station:@"手动添加" raw:text source:@"悬浮窗"]) n = 1;
                    }
                } @catch (NSException *e) {
                    [QKMConfig writeStatus:[NSString stringWithFormat:@"★ 悬浮窗收录异常: %@", e.reason]];
                }
                self->_busy = NO;
                [self closeAddSheet];
                if (n > 0) {
                    [self showBannerForCode:(codes.firstObject ?: @"已添加") station:station.length ? station : @"悬浮窗"];
                    [self toast:[NSString stringWithFormat:@"已收录 %ld 条", (long)n]];
                    [self reloadCodes:NO];
                    [[QKMBubble shared] refresh];
                } else {
                    [self toast:@"没识别到取件码（或已存在）"];
                }
            });
        }
    });
}

#pragma mark 查件入口

- (UIView *)gradientCard:(CGRect)f color:(UIColor *)color {
    UIView *v = [[UIView alloc] initWithFrame:f];
    v.layer.cornerRadius = 18;
    v.clipsToBounds = YES;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.frame = CGRectMake(0, 0, CGRectGetWidth(f), CGRectGetHeight(f));
    g.colors = @[(id)[QKMTheme lighter:color amount:0.10].CGColor,
                 (id)[QKMTheme darker:color amount:0.26].CGColor];
    g.startPoint = CGPointMake(0, 0);
    g.endPoint = CGPointMake(1, 1);
    [v.layer insertSublayer:g atIndex:0];
    return v;
}

/// 查件页里的一张入口卡（身份码 / 查件 / 扫码三种排版）
- (UIView *)entryCard:(QKMEntry *)e frame:(CGRect)f style:(NSInteger)style {
    BOOL tinted = (style != 1);            // 身份码 / 扫码：品牌色封面；查件：白卡
    BOOL glass = [QKMGlass onForTarget:0];
    UIView *v = nil;
    if (glass) {
        v = [[UIView alloc] initWithFrame:f];
        v.layer.cornerRadius = 18;
        v.clipsToBounds = YES;
        [QKMGlass applyToView:v corner:18 tint:(tinted ? e.badgeColor : nil)];
    } else if (tinted) {
        v = [self gradientCard:f color:e.badgeColor];
    } else {
        v = [[UIView alloc] initWithFrame:f];
        v.backgroundColor = [QKMTheme card];
        v.layer.cornerRadius = 18;
        v.layer.borderColor = [QKMTheme line].CGColor;
        v.layer.borderWidth = 1;
        v.clipsToBounds = YES;
    }
    CGFloat w = CGRectGetWidth(f), h = CGRectGetHeight(f);

    // 品牌字底纹
    UILabel *wm = [[UILabel alloc] initWithFrame:CGRectMake(w - 78, h - 34, 70, 26)];
    wm.text = e.title;
    wm.font = [UIFont systemFontOfSize:17 weight:UIFontWeightHeavy];
    wm.textAlignment = NSTextAlignmentRight;
    wm.adjustsFontSizeToFitWidth = YES;
    wm.minimumScaleFactor = 0.5;
    wm.textColor = tinted
        ? [[UIColor whiteColor] colorWithAlphaComponent:0.13]
        : [e.badgeColor colorWithAlphaComponent:0.09];
    [v addSubview:wm];

    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(14, 14, 30, 30)];
    dot.backgroundColor = tinted ? [[UIColor whiteColor] colorWithAlphaComponent:0.22] : e.badgeColor;
    dot.layer.cornerRadius = 15;
    [v addSubview:dot];

    UILabel *dl = [[UILabel alloc] initWithFrame:dot.bounds];
    dl.text = e.badge;
    dl.textColor = [UIColor whiteColor];
    dl.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    dl.textAlignment = NSTextAlignmentCenter;
    [dot addSubview:dl];

    UIColor *main = tinted ? [UIColor whiteColor] : [QKMTheme ink];
    UIColor *sub = tinted ? [[UIColor whiteColor] colorWithAlphaComponent:0.78] : [QKMTheme sub];

    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(52, 14, w - 66, 20)];
    t.text = e.title;
    t.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    t.textColor = main;
    t.adjustsFontSizeToFitWidth = YES;
    t.minimumScaleFactor = 0.75;
    [v addSubview:t];

    UILabel *s = [[UILabel alloc] initWithFrame:CGRectMake(52, 34, w - 66, 15)];
    s.text = e.subtitle;
    s.font = [UIFont systemFontOfSize:9.5];
    s.textColor = sub;
    s.adjustsFontSizeToFitWidth = YES;
    s.minimumScaleFactor = 0.8;
    [v addSubview:s];

    // 扫码卡片多一行提示
    if (style == 2) {
        UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(14, h - 26, w - 28, 14)];
        hint.text = @"点击直达扫一扫";
        hint.font = [UIFont systemFontOfSize:9.5];
        hint.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.62];
        [v addSubview:hint];
    }

    UIImageView *arrow = [[UIImageView alloc] initWithFrame:CGRectMake(w - 26, (h - 16) / 2, 16, 16)];
    UIImage *ch = nil;
    @try { ch = [UIImage systemImageNamed:(style == 2 ? @"qrcode.viewfinder" : @"chevron.right")]; }
    @catch (__unused NSException *e) {}
    arrow.image = [ch imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    arrow.tintColor = tinted ? [[UIColor whiteColor] colorWithAlphaComponent:0.7] : [QKMTheme sub];
    [v addSubview:arrow];

    v.userInteractionEnabled = YES;
    [v addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(entryTapped:)]];
    objc_setAssociatedObject(v, "qkm_entry", e, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return v;
}

- (UILabel *)groupHeader:(NSString *)text y:(CGFloat)y {
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(16, y + 3, 3, 13)];
    bar.backgroundColor = [QKMTheme accent];
    bar.layer.cornerRadius = 1.5;
    [_grid addSubview:bar];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(25, y, _cw - 40, 18)];
    l.text = text;
    l.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    l.textColor = [QKMTheme sub];
    [_grid addSubview:l];
    return l;
}

- (void)buildGrid {
    [_grid removeFromSuperview];
    _grid = [[UIScrollView alloc] initWithFrame:_content.bounds];
    _grid.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _grid.showsVerticalScrollIndicator = NO;
    _grid.contentInset = UIEdgeInsetsMake(0, 0, 20, 0);
    _reorder = nil;

    CGFloat gap = 10;
    CGFloat colW = (_cw - 28 - gap) / 2.0;
    CGFloat y = 8;
    BOOL sorting = [QKMConfig sortMode];

    // 排序模式提示条：长按卡片即可拖动，松手自动存本机
    if (sorting) {
        UIView *tip = [[UIView alloc] initWithFrame:CGRectMake(14, y, _cw - 28, 38)];
        tip.backgroundColor = [QKMTheme accentSoft];
        tip.layer.cornerRadius = 12;
        UILabel *tl = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, _cw - 56, 38)];
        tl.text = @"排序模式 · 长按卡片拖动，松手自动保存";
        tl.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
        tl.textColor = [QKMTheme accent];
        [tip addSubview:tl];
        [_grid addSubview:tip];
        y += 46;
    }

    NSArray *groups = @[@[@"identity", @"身份码 · 驿站扫码出示", @0],
                        @[@"query",    @"待取 · 查件",            @1],
                        @[@"scan",     @"扫码 · 直达扫一扫",       @2]];

    NSMutableArray<UIView *> *allCards = [NSMutableArray array];
    NSMutableArray<NSString *> *allKeys = [NSMutableArray array];
    NSMutableArray<NSString *> *allGroups = [NSMutableArray array];

    for (NSArray *g in groups) {
        NSString *gk = g[0];
        NSArray<QKMEntry *> *entries = [QKMConfig entriesForGroup:gk];
        if (!entries.count) continue;
        NSInteger style = [g[2] integerValue];
        CGFloat hgt = (style == 1) ? 72 : 82;

        [self groupHeader:g[1] y:y];
        y += 26;

        for (NSUInteger i = 0; i < entries.count; i++) {
            CGFloat x = 14 + (i % 2) * (colW + gap);
            CGFloat cy = y + (i / 2) * (hgt + gap);
            UIView *card = [self entryCard:entries[i] frame:CGRectMake(x, cy, colW, hgt) style:style];
            [_grid addSubview:card];
            [allCards addObject:card];
            [allKeys addObject:entries[i].key];
            [allGroups addObject:gk];
        }
        y += ((entries.count + 1) / 2) * (hgt + gap) + 6;
    }

    if (sorting && allCards.count > 1) {
        __weak typeof(self) weakSelf = self;
        _reorder = [QKMReorder attachToHost:_grid items:allCards keys:allKeys groups:allGroups
                                   onCommit:^(NSArray<NSString *> *keys) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            // 按组拆分回写：同组内换位不会串到别的分组
            for (NSString *gk in @[@"identity", @"query", @"scan"]) {
                NSMutableArray *sub = [NSMutableArray array];
                for (NSUInteger i = 0; i < keys.count && i < allGroups.count; i++)
                    if ([allGroups[i] isEqualToString:gk]) [sub addObject:keys[i]];
                if (sub.count) [QKMConfig setOrder:sub forGroup:gk];
            }
            [QKMConfig postPrefsChanged];
            [self toast:@"顺序已保存 · 重启也保持"];
        }];
    }

    UIButton *app = [UIButton buttonWithType:UIButtonTypeCustom];
    app.frame = CGRectMake(14, y + 4, _cw - 28, 42);
    app.backgroundColor = [QKMTheme cardSoft];
    app.layer.cornerRadius = 14;
    [app setTitle:@"打开桌面「取件快码」App" forState:UIControlStateNormal];
    [app setTitleColor:[QKMTheme accent] forState:UIControlStateNormal];
    app.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [app addTarget:self action:@selector(openApp) forControlEvents:UIControlEventTouchUpInside];
    [_grid addSubview:app];

    _grid.contentSize = CGSizeMake(_cw, y + 62);
    [_content addSubview:_grid];
}

- (void)entryTapped:(UITapGestureRecognizer *)g {
    QKMEntry *e = objc_getAssociatedObject(g.view, "qkm_entry");
    if (!e) return;
    // 「本机扫码」要在桌面 App 里用摄像头，SpringBoard 没有相机 UI 承载
    if ([e.key isEqualToString:@"s_local"]) {
        QKMOpenURL([NSString stringWithFormat:@"%@://scan", QKMAppScheme], nil);
        [[QKMPanel shared] dismiss];
        return;
    }
    // 3.4.9：丰巢已抓到真深链，直达扫码页；菜鸟仍无公开扫码路由，
    // 只能拉起 App，如实提示改用「本机扫码」。留 1.8 秒让用户看到提示再收起面板。
    if ([e.key isEqualToString:@"s_cainiao"] || [e.key isEqualToString:@"s_fcbox"]) {
        BOOL fcbox = [e.key isEqualToString:@"s_fcbox"];
        QKMOpenAt([QKMConfig candidateURLsForEntry:e], 0, e.webURL);
        [self toast:fcbox ? @"已直达丰巢扫码页"
                          : @"已唤起菜鸟 · 若停在首页请改用「本机扫码」"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [[QKMPanel shared] dismiss]; });
        return;
    }
    QKMOpenAt([QKMConfig candidateURLsForEntry:e], 0, e.webURL);
    [[QKMPanel shared] dismiss];
}
- (void)openApp { QKMOpenURL(QKMAppScheme, nil); [[QKMPanel shared] dismiss]; }

#pragma mark 设置（同样零键盘）

- (UIView *)settingsCard:(CGRect)f {
    UIView *v = [[UIView alloc] initWithFrame:f];
    v.backgroundColor = [QKMTheme card];
    v.layer.cornerRadius = 16;
    v.layer.borderColor = [QKMTheme line].CGColor;
    v.layer.borderWidth = 1;
    [_settings addSubview:v];
    return v;
}

- (void)buildSettings {
    [_settings removeFromSuperview];
    _settings = [[UIScrollView alloc] initWithFrame:_content.bounds];
    _settings.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _settings.showsVerticalScrollIndicator = NO;
    _settings.contentInset = UIEdgeInsetsMake(8, 0, 24, 0);
    CGFloat cw = _cw - 28;
    CGFloat y = 8;

    // ① 功能开关
    NSArray *items = @[
        @[@"总开关",       @"master"],
        @[@"桌面悬浮球",   @"bubble"],
        @[@"显示悬浮菜单", @"menu"],
        @[@"通知自动抓码", @"capture"],
        @[@"新码顶部横幅", @"banner"]
    ];
    UIView *g1 = [self settingsCard:CGRectMake(14, y, cw, items.count * 50)];
    for (NSUInteger i = 0; i < items.count; i++) {
        NSArray *it = items[i];
        NSString *key = it[1];
        if (i) {
            UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(16, i * 50, cw - 32, 0.5)];
            sep.backgroundColor = [QKMTheme line];
            [g1 addSubview:sep];
        }
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(16, i * 50 + 8, cw - 90, 18)];
        l.text = it[0];
        l.font = [UIFont systemFontOfSize:14];
        l.textColor = [QKMTheme ink];
        [g1 addSubview:l];

        UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(16, i * 50 + 26, cw - 90, 14)];
        sub.text = [key isEqualToString:@"master"] ? @"一键停用悬浮球与抓码"
                  : [key isEqualToString:@"bubble"] ? @"桌面上带待取角标"
                  : [key isEqualToString:@"menu"]   ? @"悬浮窗底部全部 / 待取 / 已取胶囊条"
                  : [key isEqualToString:@"capture"] ? @"短信与配送通知自动收录"
                  : @"收到新码时在顶部提示";
        sub.font = [UIFont systemFontOfSize:10.5];
        sub.textColor = [QKMTheme sub];
        [g1 addSubview:sub];

        UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(cw - 62, i * 50 + 10, 51, 31)];
        sw.transform = CGAffineTransformMakeScale(0.86, 0.86);
        sw.onTintColor = [QKMTheme accent];
        sw.on = [key isEqualToString:@"master"]  ? [QKMConfig masterEnabled]
              : [key isEqualToString:@"bubble"]  ? [QKMConfig bubbleEnabled]
              : [key isEqualToString:@"menu"]    ? [QKMConfig floatMenuEnabled]
              : [key isEqualToString:@"capture"] ? [QKMConfig autoCapture]
              : [QKMConfig bannerEnabled];
        objc_setAssociatedObject(sw, "qkm_key", key, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [sw addTarget:self action:@selector(settingSwitch:) forControlEvents:UIControlEventValueChanged];
        [g1 addSubview:sw];
    }
    y += items.count * 50 + 12;

    // ② 悬浮窗主题
    UIView *g2 = [self settingsCard:CGRectMake(14, y, cw, 92)];
    UILabel *tl = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, cw - 32, 18)];
    tl.text = @"悬浮窗主题";
    tl.font = [UIFont systemFontOfSize:14];
    tl.textColor = [QKMTheme ink];
    [g2 addSubview:tl];

    UISegmentedControl *themes = [[UISegmentedControl alloc] initWithItems:@[@"浅色", @"深色", @"跟随系统"]];
    themes.frame = CGRectMake(14, 36, cw - 28, 32);
    themes.selectedSegmentIndex = [QKMTheme mode];
    if (@available(iOS 13.0, *)) {
        themes.selectedSegmentTintColor = [QKMTheme accent];
        [themes setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor whiteColor]}
                              forState:UIControlStateSelected];
        [themes setTitleTextAttributes:@{NSForegroundColorAttributeName: [QKMTheme ink]}
                              forState:UIControlStateNormal];
    }
    themes.backgroundColor = [QKMTheme cardSoft];
    [themes addTarget:self action:@selector(themeChanged:) forControlEvents:UIControlEventValueChanged];
    [g2 addSubview:themes];

    UILabel *tf = [[UILabel alloc] initWithFrame:CGRectMake(16, 72, cw - 32, 14)];
    tf.text = @"主题只作用于悬浮窗与悬浮球，桌面 App 保持浅色。";
    tf.font = [UIFont systemFontOfSize:9.5];
    tf.textColor = [QKMTheme sub];
    [g2 addSubview:tf];
    y += 92 + 12;

    // ②.5 排序与入口（长按拖动 / 恢复默认 / 隐藏入口恢复）
    UIView *gs = [self settingsCard:CGRectMake(14, y, cw, 148)];
    [self switchRow:@"排序模式" sub:@"打开后长按查件卡片可拖动排序"
                key:@"sort" value:[QKMConfig sortMode] y:0 width:cw in:gs];

    UIButton *rst = [UIButton buttonWithType:UIButtonTypeCustom];
    rst.frame = CGRectMake(12, 54, cw - 24, 40);
    rst.backgroundColor = [QKMTheme cardSoft];
    rst.layer.cornerRadius = 12;
    [rst setTitle:@"恢复默认排序" forState:UIControlStateNormal];
    [rst setTitleColor:[QKMTheme accent] forState:UIControlStateNormal];
    rst.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    [rst addTarget:self action:@selector(resetOrderTapped) forControlEvents:UIControlEventTouchUpInside];
    [gs addSubview:rst];

    UIButton *rsv = [UIButton buttonWithType:UIButtonTypeCustom];
    rsv.frame = CGRectMake(12, 100, cw - 24, 40);
    rsv.backgroundColor = [QKMTheme cardSoft];
    rsv.layer.cornerRadius = 12;
    [rsv setTitle:@"恢复全部入口显示" forState:UIControlStateNormal];
    [rsv setTitleColor:[QKMTheme accent] forState:UIControlStateNormal];
    rsv.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    [rsv addTarget:self action:@selector(resetVisibilityTapped) forControlEvents:UIControlEventTouchUpInside];
    [gs addSubview:rsv];
    y += 148 + 12;

    // ②.6 液态风格
    UIView *gl = [self settingsCard:CGRectMake(14, y, cw, 306)];
    [self switchRow:@"启用液态风格" sub:@"模糊 + 高光 + 描边，两处可分开控制"
                key:@"liquid" value:[QKMConfig liquidEnabled] y:0 width:cw in:gl];
    [self switchRow:@"悬浮窗液态" sub:@"悬浮球 / 悬浮窗 / 面板"
                key:@"liquidFloat" value:[QKMConfig liquidFloat] y:50 width:cw in:gl];
    [self switchRow:@"App 液态" sub:@"桌面 App 的卡片与背景"
                key:@"liquidApp" value:[QKMConfig liquidApp] y:100 width:cw in:gl];
    [self liquidSlider:@"玻璃强度" tag:996 value:[QKMConfig liquidStrength] y:152 width:cw in:gl];
    [self liquidSlider:@"模糊量"   tag:997 value:[QKMConfig liquidBlur]     y:200 width:cw in:gl];
    [self liquidSlider:@"圆角"     tag:998 value:[QKMConfig liquidCorner]   y:248 width:cw in:gl];
    y += 306 + 12;

    // ②.7 悬浮图标形态
    UIView *dk = [self settingsCard:CGRectMake(14, y, cw, 150)];
    [self switchRow:@"侧栏小蓝条" sub:@"关掉悬浮球，换成可拖动的小渐变竖线（靠近边栏自动吸附）"
                key:@"dock" value:[QKMConfig dockEnabled] y:0 width:cw in:dk];

    UISegmentedControl *side = [[UISegmentedControl alloc] initWithItems:@[@"左边", @"右边", @"自由摆放"]];
    side.frame = CGRectMake(14, 54, cw - 28, 32);
    side.selectedSegmentIndex = [QKMConfig dockFree] ? 2 : [QKMConfig dockSide];
    side.backgroundColor = [QKMTheme cardSoft];
    if (@available(iOS 13.0, *)) {
        side.selectedSegmentTintColor = [QKMTheme accent];
        [side setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor whiteColor]}
                            forState:UIControlStateSelected];
        [side setTitleTextAttributes:@{NSForegroundColorAttributeName: [QKMTheme ink]}
                            forState:UIControlStateNormal];
    }
    [side addTarget:self action:@selector(dockSideChanged:) forControlEvents:UIControlEventValueChanged];
    [dk addSubview:side];

    UIButton *neon = [UIButton buttonWithType:UIButtonTypeCustom];
    neon.frame = CGRectMake(12, 96, cw - 24, 40);
    neon.backgroundColor = [QKMTheme cardSoft];
    neon.layer.cornerRadius = 12;
    NSArray *neonNames = @[@"天空蓝", @"品红", @"电蓝", @"紫罗兰", @"熔橙"];
    [neon setTitle:[NSString stringWithFormat:@"竖线配色 · %@（点按切换）",
                     neonNames[[QKMConfig dockNeon]]]
          forState:UIControlStateNormal];
    [neon setTitleColor:[QKMTheme accent] forState:UIControlStateNormal];
    neon.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    [neon addTarget:self action:@selector(dockNeonTapped) forControlEvents:UIControlEventTouchUpInside];
    [dk addSubview:neon];
    y += 150 + 12;

    // ②.8 在途快递（3.4.2）
    // 3.5.0：总开关关掉时，卡片只留开关本身 + 下面的自动拉取整组折叠。
    BOOL transitOn = [QKMTransit enabled];
    CGFloat transitH = transitOn ? 100 : 52;
    UIView *transitCard = [self settingsCard:CGRectMake(14, y, cw, transitH)];
    [self switchRow:@"在途快递"
                sub:(transitOn ? @"从短信 / 通知 / App 里认运单号，取最新轨迹"
                               : @"已关闭 · Tab 与悬浮菜单胶囊一并隐藏")
                key:@"transit" value:transitOn y:0 width:cw in:transitCard];

    if (transitOn) {
        UIButton *transitBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        transitBtn.frame = CGRectMake(12, 54, cw - 24, 36);
        transitBtn.backgroundColor = [QKMTheme cardSoft];
        transitBtn.layer.cornerRadius = 12;
        [transitBtn setTitle:[NSString stringWithFormat:@"立即刷新轨迹（已跟踪 %lu 单）",
                      (unsigned long)[QKMTransit items].count]
            forState:UIControlStateNormal];
        [transitBtn setTitleColor:[QKMTheme accent] forState:UIControlStateNormal];
        transitBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
        [transitBtn addTarget:self action:@selector(transitRefreshTapped:) forControlEvents:UIControlEventTouchUpInside];
        [transitCard addSubview:transitBtn];
    }
    y += transitH + 12;

    // ②.9 自动从 App 拉单号（3.4.4）
    //   分组开关 → 再按 App 单独开关；只读 App 自己的缓存，确认过公司才入库。
    //   3.5.0：在途关掉时这一整块不构建（折叠）。
    NSArray<NSDictionary *> *srcs = transitOn ? [QKMTransit pullSources] : @[];
    if (transitOn) {
    CGFloat pullH = 50 * (1 + srcs.count) + 52;
    UIView *pullCard = [self settingsCard:CGRectMake(14, y, cw, pullH)];
    [self switchRow:@"自动拉取 App 单号" sub:@"关闭后所有 App 都不再自动找单号"
                key:@"autoPull" value:[QKMTransit autoPullEnabled] y:0 width:cw in:pullCard];
    for (NSUInteger i = 0; i < srcs.count; i++) {
        NSDictionary *d = srcs[i];
        CGFloat ry = 50 * (i + 1);
        UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(16, ry, cw - 32, 0.5)];
        sep.backgroundColor = [QKMTheme line];
        [pullCard addSubview:sep];
        [self switchRow:d[@"name"]
                    sub:@"从该 App 的物流缓存里找单号"
                    key:[@"pull." stringByAppendingString:d[@"bundle"] ?: @""]
                  value:[d[@"on"] boolValue] y:ry width:cw in:pullCard];
    }
    // 3.4.5：一键全开 / 全关（所有快递 App，不只是淘宝）
    BOOL allOn = YES;
    for (NSDictionary *d in srcs) if (![d[@"on"] boolValue]) allOn = NO;
    UIButton *pullAll = [UIButton buttonWithType:UIButtonTypeCustom];
    pullAll.frame = CGRectMake(12, 50 * (1 + srcs.count) + 6, cw - 24, 36);
    pullAll.backgroundColor = [QKMTheme accentSoft];
    pullAll.layer.cornerRadius = 12;
    [pullAll setTitle:allOn ? @"全部关闭（一个 App 都不拉）" : @"全部开启（覆盖所有快递 App）"
             forState:UIControlStateNormal];
    [pullAll setTitleColor:[QKMTheme accent] forState:UIControlStateNormal];
    pullAll.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    [pullAll addTarget:self action:@selector(pullAllTapped:) forControlEvents:UIControlEventTouchUpInside];
    [pullCard addSubview:pullAll];
    y += pullH + 12;
    }   // ← 3.5.0 在途关闭时的折叠块结束

    // ③ 悬浮球透明度 + 保留天数
    UIView *g3 = [self settingsCard:CGRectMake(14, y, cw, 100)];
    UILabel *ol = [[UILabel alloc] initWithFrame:CGRectMake(16, 10, 96, 20)];
    ol.text = @"悬浮球透明度";
    ol.font = [UIFont systemFontOfSize:13];
    ol.textColor = [QKMTheme ink];
    [g3 addSubview:ol];

    UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(116, 8, cw - 184, 24)];
    sl.minimumValue = 0.35; sl.maximumValue = 1.0; sl.value = [QKMConfig bubbleOpacity];
    sl.minimumTrackTintColor = [QKMTheme accent];
    [sl addTarget:self action:@selector(opacityChanged:) forControlEvents:UIControlEventValueChanged];
    [g3 addSubview:sl];

    UILabel *ov = [[UILabel alloc] initWithFrame:CGRectMake(cw - 62, 10, 48, 20)];
    ov.tag = 991;
    ov.text = [NSString stringWithFormat:@"%.2f", [QKMConfig bubbleOpacity]];
    ov.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightMedium];
    ov.textColor = [QKMTheme sub];
    ov.textAlignment = NSTextAlignmentRight;
    [g3 addSubview:ov];

    UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(16, 44, cw - 32, 0.5)];
    sep.backgroundColor = [QKMTheme line];
    [g3 addSubview:sep];

    UILabel *kl = [[UILabel alloc] initWithFrame:CGRectMake(16, 56, 110, 22)];
    kl.text = @"记录保留天数";
    kl.font = [UIFont systemFontOfSize:13];
    kl.textColor = [QKMTheme ink];
    [g3 addSubview:kl];

    UILabel *kv = [[UILabel alloc] initWithFrame:CGRectMake(cw - 152, 56, 52, 22)];
    kv.tag = 992;
    kv.text = [NSString stringWithFormat:@"%ld 天", (long)[QKMConfig keepDays]];
    kv.font = [UIFont systemFontOfSize:12];
    kv.textColor = [QKMTheme accent];
    kv.textAlignment = NSTextAlignmentRight;
    [g3 addSubview:kv];

    UIStepper *st = [[UIStepper alloc] initWithFrame:CGRectMake(cw - 94, 54, 84, 26)];
    st.minimumValue = 1; st.maximumValue = 30; st.stepValue = 1;
    st.value = [QKMConfig keepDays];
    st.tintColor = [QKMTheme accent];
    [st addTarget:self action:@selector(keepDaysStepped:) forControlEvents:UIControlEventValueChanged];
    [g3 addSubview:st];
    y += 100 + 12;

    // ④ 关键词
    UILabel *cl = [[UILabel alloc] initWithFrame:CGRectMake(20, y, cw, 18)];
    cl.text = @"自定义抓码关键词";
    cl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    cl.textColor = [QKMTheme ink];
    [_settings addSubview:cl];
    y += 24;

    NSArray<NSString *> *words = [self currentKeywords];
    if (!words.count) {
        UILabel *empty = [[UILabel alloc] initWithFrame:CGRectMake(20, y, cw, 18)];
        empty.text = @"暂无 · 可从剪贴板添加";
        empty.font = [UIFont systemFontOfSize:10.5];
        empty.textColor = [QKMTheme sub];
        [_settings addSubview:empty];
        y += 26;
    } else {
        CGFloat x = 16;
        for (NSString *w in words) {
            CGFloat ww = MIN(16 + w.length * 12.5, cw);
            if (x + ww > cw + 2) { x = 16; y += 34; }
            UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
            chip.frame = CGRectMake(x, y, ww, 28);
            chip.backgroundColor = [QKMTheme accentSoft];
            chip.layer.cornerRadius = 14;
            [chip setTitle:[NSString stringWithFormat:@"%@  ×", w] forState:UIControlStateNormal];
            [chip setTitleColor:[QKMTheme accent] forState:UIControlStateNormal];
            chip.titleLabel.font = [UIFont systemFontOfSize:11.5];
            [chip addTarget:self action:@selector(keywordChipTapped:) forControlEvents:UIControlEventTouchUpInside];
            objc_setAssociatedObject(chip, "qkm_kw", w, OBJC_ASSOCIATION_COPY_NONATOMIC);
            [_settings addSubview:chip];
            x += ww + 8;
        }
        y += 34;
    }

    UIButton *addKw = [UIButton buttonWithType:UIButtonTypeCustom];
    addKw.frame = CGRectMake(14, y, cw, 38);
    addKw.backgroundColor = [QKMTheme card];
    addKw.layer.cornerRadius = 13;
    addKw.layer.borderColor = [QKMTheme line].CGColor;
    addKw.layer.borderWidth = 1;
    [addKw setTitle:@"＋ 用剪贴板内容添加关键词" forState:UIControlStateNormal];
    [addKw setTitleColor:[QKMTheme accent] forState:UIControlStateNormal];
    addKw.titleLabel.font = [UIFont systemFontOfSize:12.5];
    [addKw addTarget:self action:@selector(addKeywordFromPasteboard) forControlEvents:UIControlEventTouchUpInside];
    [_settings addSubview:addKw];
    y += 50;

    UILabel *foot = [[UILabel alloc] initWithFrame:CGRectMake(20, y, cw - 8, 62)];
    foot.text = @"改动即时生效，无需注销。\n数据只写本机 plist，不联网、不上传。\n悬浮窗内已禁用系统键盘（避免 SpringBoard 卡死）。";
    foot.font = [UIFont systemFontOfSize:9.5];
    foot.textColor = [QKMTheme sub];
    foot.numberOfLines = 3;
    [_settings addSubview:foot];
    y += 72;

    _settings.contentSize = CGSizeMake(_cw, y);
    [_content addSubview:_settings];
}

- (UIView *)switchRow:(NSString *)title sub:(NSString *)sub key:(NSString *)key
                value:(BOOL)on y:(CGFloat)y width:(CGFloat)cw in:(UIView *)card {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(16, y + 8, cw - 90, 18)];
    l.text = title;
    l.font = [UIFont systemFontOfSize:14];
    l.textColor = [QKMTheme ink];
    [card addSubview:l];

    UILabel *s = [[UILabel alloc] initWithFrame:CGRectMake(16, y + 26, cw - 90, 14)];
    s.text = sub;
    s.font = [UIFont systemFontOfSize:10.5];
    s.textColor = [QKMTheme sub];
    [card addSubview:s];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(cw - 62, y + 10, 51, 31)];
    sw.transform = CGAffineTransformMakeScale(0.86, 0.86);
    sw.onTintColor = [QKMTheme accent];
    sw.on = on;
    objc_setAssociatedObject(sw, "qkm_key", key, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [sw addTarget:self action:@selector(settingSwitch:) forControlEvents:UIControlEventValueChanged];
    [card addSubview:sw];
    return sw;
}

- (void)liquidSlider:(NSString *)title tag:(NSInteger)tag value:(CGFloat)value
                   y:(CGFloat)y width:(CGFloat)cw in:(UIView *)card {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(16, y + 8, 96, 20)];
    l.text = title;
    l.font = [UIFont systemFontOfSize:13];
    l.textColor = [QKMTheme ink];
    [card addSubview:l];

    UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(112, y + 6, cw - 186, 24)];
    if (tag == 998) { sl.minimumValue = 8; sl.maximumValue = 34; }
    else { sl.minimumValue = 0.15; sl.maximumValue = 1.0; }
    sl.value = value;
    sl.minimumTrackTintColor = [QKMTheme accent];
    sl.tag = tag;
    [sl addTarget:self action:@selector(liquidSliderChanged:) forControlEvents:UIControlEventValueChanged];
    [sl addTarget:self action:@selector(liquidSliderDone:) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:sl];

    UILabel *v = [[UILabel alloc] initWithFrame:CGRectMake(cw - 66, y + 8, 52, 20)];
    v.tag = tag + 20;
    v.text = (tag == 998) ? [NSString stringWithFormat:@"%.0f", value]
                          : [NSString stringWithFormat:@"%.2f", value];
    v.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightMedium];
    v.textColor = [QKMTheme sub];
    v.textAlignment = NSTextAlignmentRight;
    [card addSubview:v];
}

- (void)liquidSliderChanged:(UISlider *)s {
    CGFloat v = s.value;
    UILabel *lab = (UILabel *)[_settings viewWithTag:s.tag + 20];
    lab.text = (s.tag == 998) ? [NSString stringWithFormat:@"%.0f", v]
                              : [NSString stringWithFormat:@"%.2f", v];
    if (s.tag == 996) [QKMConfig setLiquidStrength:v];
    else if (s.tag == 997) [QKMConfig setLiquidBlur:v];
    else [QKMConfig setLiquidCorner:v];
}

- (void)liquidSliderDone:(UISlider *)s {
    [QKMConfig postPrefsChanged];
    [[QKMBubble shared] refresh];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [[QKMPanel shared] rebuildWithTab:2];
    });
}

- (void)resetOrderTapped {
    [QKMConfig resetOrder];
    [QKMConfig postPrefsChanged];
    [self toast:@"已恢复默认顺序"];
    [[QKMPanel shared] rebuildWithTab:2];
}

- (void)resetVisibilityTapped {
    [QKMConfig resetAllVisibility];
    [QKMConfig postPrefsChanged];
    [self toast:@"全部入口已恢复显示"];
    [[QKMPanel shared] rebuildWithTab:2];
}

- (void)dockSideChanged:(UISegmentedControl *)s {
    NSInteger idx = s.selectedSegmentIndex;
    if (idx == 2) {
        // 自由摆放：保留当前横坐标，取消吸附
        [QKMConfig setDockFree:YES];
        [self toast:@"自由摆放：直接拖动小蓝条到任意位置，靠边会自动吸附"];
    } else {
        [QKMConfig setDockFree:NO];
        [QKMConfig setDockSide:idx];
    }
    [QKMConfig postPrefsChanged];
    [[QKMBubble shared] refresh];
}

- (void)dockNeonTapped {
    NSInteger n = ([QKMConfig dockNeon] + 1) % 5;
    [QKMConfig setDockNeon:n];
    [QKMConfig postPrefsChanged];
    [[QKMBubble shared] refresh];
    [self toast:@"霓虹配色已切换"];
    [[QKMPanel shared] rebuildWithTab:2];
}

- (NSArray<NSString *> *)currentKeywords {
    NSString *raw = [QKMConfig customKeywords] ?: @"";
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *part in [raw componentsSeparatedByCharactersInSet:
        [NSCharacterSet characterSetWithCharactersInString:@",，、;；"]]) {
        NSString *k = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (k.length) [out addObject:k];
    }
    return out;
}

- (void)applyKeywords:(NSArray<NSString *> *)words {
    [QKMConfig setCustomKeywords:[words componentsJoinedByString:@","]];
    [QKMConfig postPrefsChanged];
    [self buildSettings];
    _settings.hidden = (_tab != 2);
}

- (void)keywordChipTapped:(UIButton *)b {
    NSString *w = objc_getAssociatedObject(b, "qkm_kw");
    if (!w.length) return;
    NSMutableArray *words = [[self currentKeywords] mutableCopy];
    [words removeObject:w];
    [self applyKeywords:words];
    [self toast:[NSString stringWithFormat:@"已删除关键词 %@", w]];
}

- (void)addKeywordFromPasteboard {
    if (_busy) return;
    _busy = YES;
    __weak typeof(self) weakSelf = self;
    QKMLoadPasteboard(^(NSString *text) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self->_busy = NO;
        NSString *w = [[text stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]] copy];
        if (!w.length) { [self toast:@"剪贴板是空的"]; return; }
        if (w.length > 12) w = [w substringToIndex:12];
        NSMutableArray *words = [[self currentKeywords] mutableCopy];
        if ([words containsObject:w]) { [self toast:@"这个关键词已经有了"]; return; }
        if (words.count >= 12) { [self toast:@"关键词最多 12 个"]; return; }
        [words addObject:w];
        [self applyKeywords:words];
        [self toast:[NSString stringWithFormat:@"已添加关键词 %@", w]];
    });
}

- (void)settingSwitch:(UISwitch *)sw {
    NSString *key = objc_getAssociatedObject(sw, "qkm_key");
    BOOL rebuild = NO;
    if ([key isEqualToString:@"master"]) [QKMConfig setMasterEnabled:sw.on];
    else if ([key isEqualToString:@"bubble"]) [QKMConfig setBubbleEnabled:sw.on];
    else if ([key isEqualToString:@"menu"]) {
        [QKMConfig setFloatMenuEnabled:sw.on];
        if (!sw.on) _filterMode = 0;
        [self layoutCodeArea];
        [self reloadCodes:NO];
    }
    else if ([key isEqualToString:@"capture"]) [QKMConfig setAutoCapture:sw.on];
    else if ([key isEqualToString:@"banner"]) [QKMConfig setBannerEnabled:sw.on];
    else if ([key isEqualToString:@"sort"]) { [QKMConfig setSortMode:sw.on]; rebuild = YES; }
    else if ([key isEqualToString:@"liquid"]) { [QKMConfig setLiquidEnabled:sw.on]; rebuild = YES; }
    else if ([key isEqualToString:@"liquidFloat"]) { [QKMConfig setLiquidFloat:sw.on]; rebuild = YES; }
    else if ([key isEqualToString:@"liquidApp"]) [QKMConfig setLiquidApp:sw.on];
    else if ([key isEqualToString:@"dock"]) { [QKMConfig setDockEnabled:sw.on]; rebuild = YES; }
    else if ([key isEqualToString:@"transit"]) {
        [QKMTransit setEnabled:sw.on];
        // 3.5.0：总开关会改变底部胶囊（在途格子的有无）与整块设置结构，必须重建
        rebuild = YES;
        if (!sw.on) _filterMode = 0;
        if (sw.on) {
            __weak typeof(self) wself = self;
            [QKMTransit refreshIfNeeded:^(BOOL changed) {
                if (changed) [wself reloadCodes:NO];
            }];
        }
    }
    else if ([key isEqualToString:@"autoPull"]) {
        [QKMTransit setAutoPullEnabled:sw.on];
        rebuild = YES;
        if (sw.on) [self pullAppsAndToast];
    }
    else if ([key hasPrefix:@"pull."]) {
        NSString *bid = [key substringFromIndex:@"pull.".length];
        [QKMTransit setPullEnabled:sw.on forBundle:bid];
        rebuild = YES;
        if (sw.on) [self pullAppsAndToast];
    }
    [QKMConfig postPrefsChanged];
    [[QKMBubble shared] refresh];
    if (rebuild) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [[QKMPanel shared] rebuildWithTab:2];
        });
    }
}

/// 一键把所有快递 App 的自动拉取全开 / 全关，然后原地重建设置页
- (void)pullAllTapped:(__unused UIButton *)b {
    BOOL allOn = YES;
    for (NSDictionary *d in [QKMTransit pullSources]) if (![d[@"on"] boolValue]) allOn = NO;
    [QKMTransit setAllPullEnabled:!allOn];
    [QKMConfig postPrefsChanged];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[QKMPanel shared] rebuildWithTab:2];
    });
}

/// 打开某个 Auto 开关后立刻扫一次，让用户马上看到结果（不用等下次刷新）
- (void)pullAppsAndToast {
    __weak typeof(self) wself = self;
    [QKMTransit pullNow:^(NSInteger added) {
        __strong typeof(wself) self = wself;
        if (!self) return;
        if (added > 0) {
            [self reloadCodes:NO];
            [self toast:[NSString stringWithFormat:@"从 App 里拉到 %ld 个运单号", (long)added]];
        } else {
            [self toast:@"已开启 · 下次刷新时自动找单号"];
        }
    }];
}

/// 3.4.5：在途页顶部的「立即刷新轨迹」（与设置页那个按钮互不干扰）
- (void)transitQuickRefreshTapped:(UIButton *)b {
    if (!b.enabled) return;
    b.enabled = NO;
    [b setTitle:@"正在刷新轨迹…" forState:UIControlStateNormal];
    __weak typeof(self) wself = self;
    [QKMTransit pullNow:^(__unused NSInteger added) {
        [QKMTransit refreshNow:^(NSInteger ok, NSInteger fail) {
            __strong typeof(wself) self = wself;
            if (!self) return;
            b.enabled = YES;
            [self reloadCodes:NO];
            [self toast:ok > 0
                ? [NSString stringWithFormat:@"已更新 %ld 单轨迹", (long)ok]
                : (fail > 0 ? @"这次没查到，稍后再试" : @"还没有可查询的运单号")];
        }];
    }];
}

/// 只刷一条：弹窗与左滑共用
- (void)refreshOneWaybill:(NSString *)num {
    [self toast:@"正在刷新这一单…"];
    __weak typeof(self) wself = self;
    [QKMTransit refreshWaybill:num completion:^(BOOL ok) {
        __strong typeof(wself) self = wself;
        if (!self) return;
        [self reloadCodes:NO];
        [self toast:ok ? @"轨迹已更新" : @"这次没查到，稍后再试"];
    }];
}

- (void)transitRefreshTapped:(UIButton *)b {
    b.enabled = NO;
    [b setTitle:@"正在查单号…" forState:UIControlStateNormal];
    __weak typeof(self) wself = self;
    // 先扫 App（拿到新单号），再统一查轨迹
    [QKMTransit pullNow:^(__unused NSInteger added) {
        [QKMTransit refreshNow:^(NSInteger ok, NSInteger fail) {
            __strong typeof(wself) self = wself;
            if (!self) return;
            b.enabled = YES;
            [b setTitle:[NSString stringWithFormat:@"立即刷新轨迹（已跟踪 %lu 单）",
                          (unsigned long)[QKMTransit items].count]
                forState:UIControlStateNormal];
            [self reloadCodes:NO];
            NSString *msg = ok > 0
                ? [NSString stringWithFormat:@"已更新 %ld 单轨迹", (long)ok]
                : (fail > 0 ? @"这次没查到，稍后再试" : @"还没有可查询的运单号");
            [self toast:msg];
        }];
    }];
}

- (void)opacityChanged:(UISlider *)s {
    [QKMConfig setBubbleOpacity:s.value];
    UILabel *v = (UILabel *)[_settings viewWithTag:991];
    v.text = [NSString stringWithFormat:@"%.2f", s.value];
    [[QKMBubble shared] refresh];
}

- (void)keepDaysStepped:(UIStepper *)st {
    [QKMConfig setKeepDays:(NSInteger)st.value];
    [QKMConfig postPrefsChanged];
    UILabel *v = (UILabel *)[_settings viewWithTag:992];
    v.text = [NSString stringWithFormat:@"%ld 天", (long)st.value];
}

- (void)themeChanged:(UISegmentedControl *)s {
    NSInteger mode = s.selectedSegmentIndex;
    [QKMTheme setMode:mode];
    [QKMConfig postPrefsChanged];
    // 主题变化需要整块重建（颜色在构树时写死），重建后回到「设置」页。
    // 延后一拍：不要在分段控件自己的 action 栈里把它的父视图拆掉。
    dispatch_async(dispatch_get_main_queue(), ^{
        [[QKMPanel shared] rebuildWithTab:2];
    });
}

#pragma mark 分段 / 提示

- (void)switchTo:(NSInteger)i {
    _tab = i;
    _seg.index = i;
    _table.hidden = (i != 0);
    _grid.hidden = (i != 1);
    _settings.hidden = (i != 2);
    [_content viewWithTag:9002].hidden = (i != 0);
    _bottomBar.hidden = (i != 0) || ![QKMConfig floatMenuEnabled];
    [self layoutCodeArea];
    if (i == 0) [self reloadCodes:YES];
    [_content endEditing:YES];
}

- (void)toast:(NSString *)text {
    [_toast removeFromSuperview];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(20, 12, _cw - 40, 34)];
    l.text = text;
    l.font = [UIFont systemFontOfSize:12.5];
    l.textColor = [UIColor whiteColor];
    l.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.80];
    l.layer.cornerRadius = 10;
    l.clipsToBounds = YES;
    l.textAlignment = NSTextAlignmentCenter;
    [_card addSubview:l];
    _toast = l;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{ [l removeFromSuperview]; if (self->_toast == l) self->_toast = nil; });
}

- (void)showBannerForCode:(NSString *)code station:(NSString *)station {
    if (![QKMConfig masterEnabled] || ![QKMConfig bannerEnabled]) return;
    [_banner removeFromSuperview];
    UIView *b = [[UIView alloc] initWithFrame:CGRectMake(12, 116, _cw - 24, 60)];
    b.backgroundColor = [QKMTheme accent];
    b.layer.cornerRadius = 14;
    b.alpha = 0;
    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(14, 8, _cw - 52, 16)];
    t.text = [NSString stringWithFormat:@"新取件码 · %@", station ?: @"本机"];
    t.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.9];
    t.font = [UIFont systemFontOfSize:10.5];
    [b addSubview:t];
    UILabel *c = [[UILabel alloc] initWithFrame:CGRectMake(14, 26, _cw - 52, 28)];
    c.text = code;
    c.textColor = [UIColor whiteColor];
    c.font = [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightBold];
    [b addSubview:c];
    [_card addSubview:b];
    [_card bringSubviewToFront:b];
    _banner = b;
    [UIView animateWithDuration:0.2 animations:^{ b.alpha = 1; }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.2 * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.25 animations:^{ b.alpha = 0; }
                completion:^(BOOL ok) { [b removeFromSuperview]; if (self->_banner == b) self->_banner = nil; }];
        });
}

@end

#pragma mark - QKMPanel

@implementation QKMPanel {
    QKMPanelView *_view;
}

+ (instancetype)shared {
    static QKMPanel *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (void)toggle {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ [self toggle]; }); return; }
    if (_view.superview) { [self dismiss]; return; }
    [[QKMOverlay shared] mount];
    UIWindow *w = [[QKMOverlay shared] window];
    if (!w) { [QKMConfig writeStatus:@"★ 展开面板失败：置顶窗口不存在"]; return; }
    QKMPanelView *v = [[QKMPanelView alloc] initWithFrame:w.bounds];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [v build];
    [w addSubview:v];
    [w bringSubviewToFront:v];
    _view = v;
    [QKMConfig writeStatus:[NSString stringWithFormat:
        @"面板已展开（%@ · 品牌卡片 · 主题=%ld · 悬浮菜单=%d）", QKMVersionString,
        (long)[QKMTheme mode], [QKMConfig floatMenuEnabled]]];
}

/// 主题切换后原地重建：颜色/渐变都是构树时写死的，重建最稳。
- (void)rebuildWithTab:(NSInteger)tab {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self rebuildWithTab:tab]; });
        return;
    }
    UIWindow *w = [[QKMOverlay shared] window];
    if (!_view.superview || !w) return;
    [_view removeFromSuperview];
    QKMPanelView *v = [[QKMPanelView alloc] initWithFrame:w.bounds];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [v build];
    [v switchTo:tab];
    [w addSubview:v];
    [w bringSubviewToFront:v];
    _view = v;
    [QKMConfig writeStatus:[NSString stringWithFormat:@"面板主题已切换 → %ld", (long)tab]];
}

/// 3.5.0：App 里改了开关（液态 / 在途核心功能 / 入口显示）后，悬浮菜单要当场跟着变。
/// 面板没展开时直接返回，避免无意义的重建。
- (void)rebuildKeepingTab {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self rebuildKeepingTab]; });
        return;
    }
    if (!_view.superview) return;
    [self rebuildWithTab:[_view currentTab]];
}

- (void)dismiss {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ [self dismiss]; }); return; }
    [_view endEditing:YES];
    [_view removeFromSuperview];
    _view = nil;
}

- (void)refresh {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (_view.superview) [(QKMPanelView *)_view reloadCodes:YES];
    });
}

- (void)showBannerForCode:(NSString *)code station:(NSString *)station {
    if (![QKMConfig masterEnabled] || ![QKMConfig bannerEnabled]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_view.superview) {
            [(QKMPanelView *)self->_view showBannerForCode:code station:station];
        } else {
            UIWindow *w = [[QKMOverlay shared] window];
            if (!w) return;
            CGFloat W = CGRectGetWidth(w.bounds);
            UIView *b = [[UIView alloc] initWithFrame:CGRectMake(12, 54, W - 24, 64)];
            b.backgroundColor = [QKMTheme accent];
            b.layer.cornerRadius = 16;
            b.alpha = 0;
            UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(16, 9, W - 56, 18)];
            t.text = [NSString stringWithFormat:@"收到新的取件码 · %@", station ?: @"本机"];
            t.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.9];
            t.font = [UIFont systemFontOfSize:11];
            [b addSubview:t];
            UILabel *c = [[UILabel alloc] initWithFrame:CGRectMake(16, 28, W - 56, 28)];
            c.text = code;
            c.textColor = [UIColor whiteColor];
            c.font = [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightBold];
            [b addSubview:c];
            [w addSubview:b];
            [w bringSubviewToFront:b];
            [UIView animateWithDuration:0.25 animations:^{ b.alpha = 1; } completion:^(BOOL done) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                    dispatch_get_main_queue(), ^{
                    [UIView animateWithDuration:0.3 animations:^{ b.alpha = 0; }
                        completion:^(BOOL ok) { [b removeFromSuperview]; }];
                });
            }];
        }
    });
}

@end
