//
//  CACFormatEditor.m
//  CallAssistStatusBar 设置面板 —— 长按格式按钮弹出的 DSL 编辑弹窗
//

#import "CACFormatEditor.h"
#import "../src/CACPresets.h"
#import "../src/CACLayoutPresets.h"   // ★ v0.9.16：恢复预设时一并还原推荐布局

/// 把 idx 翻译成「格式X / 无格式」标题
static NSString *CACFormatTitle(NSInteger idx) {
    if (idx == 14) return @"无格式";
    if (idx == 15) return @"格式十五";
    if (idx == 16) return @"格式十六";
    if (idx >= 0 && idx <= 13) {
        static NSArray *t;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            t = @[@"格式一", @"格式二", @"格式三", @"格式四", @"格式五",
                  @"格式六", @"格式七", @"格式八", @"格式九", @"格式十",
                  @"格式十一", @"格式十二", @"格式十三", @"格式十四"];
        });
        return t[(NSUInteger)idx];
    }
    return [NSString stringWithFormat:@"格式%ld", (long)idx + 1];
}

/// 当前生效的 DSL：已保存的覆盖优先，否则用内置预设
static NSString *CACCurrentDSLForFormat(NSInteger idx) {
    NSString *key = [NSString stringWithFormat:@"timeFormatDSL_%ld", (long)idx];
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)CACPrefsDomain);
    NSString *ov = nil;
    if (v) { ov = (__bridge_transfer NSString *)v; }
    if (ov.length > 0) return ov;
    if (idx >= 0 && idx < 17) return kCACPresetDSL[idx];
    return @"";
}

@interface CACFormatEditorController ()
@property (nonatomic, assign) NSInteger formatIndex;
@property (nonatomic, strong) UIView      *dim;
@property (nonatomic, strong) UIView      *card;
@property (nonatomic, strong) UITextView  *tv;
@end

@implementation CACFormatEditorController

- (instancetype)initWithFormatIndex:(NSInteger)idx {
    if (self = [super init]) {
        _formatIndex = idx;
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle   = UIModalTransitionStyleCoverVertical;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    // ── 半透明遮罩（点它 = 关闭，不保存）──
    _dim = [[UIView alloc] initWithFrame:self.view.bounds];
    _dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dim.backgroundColor = [UIColor blackColor];
    _dim.alpha = 0.0;
    [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                        action:@selector(closeTapped)]];
    [self.view addSubview:_dim];

    // ── 卡片 ──
    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.backgroundColor = [UIColor secondarySystemBackgroundColor];
    _card.layer.cornerRadius = 16.0;
    _card.layer.shadowColor = [UIColor blackColor].CGColor;
    _card.layer.shadowOpacity = 0.35;
    _card.layer.shadowRadius = 24.0;
    _card.layer.shadowOffset = CGSizeZero;
    _card.clipsToBounds = YES;
    [self.view addSubview:_card];

    // 标题
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectZero];
    title.font = [UIFont boldSystemFontOfSize:17.0];
    title.textColor = [UIColor labelColor];
    title.text = [NSString stringWithFormat:@"%@ · 编辑", CACFormatTitle(_formatIndex)];
    title.textAlignment = NSTextAlignmentCenter;
    [_card addSubview:title];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectZero];
    hint.font = [UIFont systemFontOfSize:11.0];
    hint.textColor = [UIColor secondaryLabelColor];
    hint.text = @"直接改 DSL：大小/偏移(上下)/背景上下左右(胶囊)…保存即生效";
    hint.textAlignment = NSTextAlignmentCenter;
    hint.numberOfLines = 0;
    [_card addSubview:hint];

    // 文本编辑框（深色多行，和自定义格式编辑框同款观感）
    _tv = [[UITextView alloc] initWithFrame:CGRectZero];
    _tv.font = [UIFont monospacedSystemFontOfSize:13.0 weight:UIFontWeightRegular];
    _tv.textColor = [UIColor colorWithWhite:0.95 alpha:1.0];
    _tv.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1.0];
    _tv.layer.cornerRadius = 10.0;
    _tv.textContainerInset = UIEdgeInsetsMake(10.0, 10.0, 10.0, 10.0);
    _tv.autocorrectionType = UITextAutocorrectionTypeNo;
    _tv.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _tv.spellCheckingType = UITextSpellCheckingTypeNo;
    _tv.text = CACCurrentDSLForFormat(_formatIndex);
    [_card addSubview:_tv];

    // 按钮行：恢复预设 | 关闭 | 保存
    UIButton *reset = [self makeButton:@"恢复预设" primary:NO];
    [reset addTarget:self action:@selector(resetTapped) forControlEvents:UIControlEventTouchUpInside];
    UIButton *close = [self makeButton:@"关闭" primary:NO];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    UIButton *save = [self makeButton:@"保存" primary:YES];
    [save addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:reset];
    [_card addSubview:close];
    [_card addSubview:save];

    // 用 tag 记住哪些 subview 是按钮，layout 时好定位
    reset.tag = 1; close.tag = 2; save.tag = 3; title.tag = 11; hint.tag = 12;

    // 监听键盘，收起键盘时也能点按钮
    [_tv resignFirstResponder];
}

- (UIButton *)makeButton:(NSString *)title primary:(BOOL)primary {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
    [b setTitle:title forState:UIControlStateNormal];
    if (primary) {
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        b.backgroundColor = [UIColor systemBlueColor];
    } else {
        [b setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
        b.backgroundColor = [UIColor tertiarySystemFillColor];
    }
    b.layer.cornerRadius = 10.0;
    return b;
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;

    CGFloat cardW = MIN(W - 32.0, 540.0);
    CGFloat cardH = MIN(H - 80.0, H * 0.72);
    CGFloat cardX = (W - cardW) / 2.0;
    CGFloat cardY = (H - cardH) / 2.0;
    _card.frame = CGRectMake(cardX, cardY, cardW, cardH);

    CGFloat pad = 16.0;
    CGFloat titleH = 22.0, hintH = 28.0, btnH = 44.0;
    CGFloat innerW = cardW - pad * 2.0;

    UILabel *title = [_card viewWithTag:11];
    UILabel *hint  = [_card viewWithTag:12];
    UIButton *reset = [_card viewWithTag:1];
    UIButton *close = [_card viewWithTag:2];
    UIButton *save  = [_card viewWithTag:3];

    title.frame = CGRectMake(pad, pad, innerW, titleH);
    hint.frame  = CGRectMake(pad, pad + titleH, innerW, hintH);

    CGFloat tvY = pad + titleH + hintH + 8.0;
    CGFloat tvH = cardH - tvY - btnH - pad * 2.0 - 8.0;
    if (tvH < 60.0) tvH = 60.0;
    _tv.frame = CGRectMake(pad, tvY, innerW, tvH);

    CGFloat by = tvY + tvH + 8.0;
    CGFloat gap = 8.0;
    CGFloat bw = (innerW - gap * 2.0) / 3.0;
    reset.frame = CGRectMake(pad,            by, bw, btnH);
    close.frame = CGRectMake(pad + bw + gap, by, bw, btnH);
    save.frame  = CGRectMake(pad + (bw + gap) * 2.0, by, bw, btnH);
}

#pragma mark - 动画

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _card.transform = CGAffineTransformMakeScale(0.8, 0.8);
    _card.alpha = 0.0;
    _dim.alpha  = 0.0;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [UIView animateWithDuration:0.32 delay:0.0
           usingSpringWithDamping:0.8 initialSpringVelocity:0.7
                         options:UIViewAnimationOptionCurveEaseOut
                      animations:^{
        _card.transform = CGAffineTransformIdentity;
        _card.alpha = 1.0;
        _dim.alpha  = 0.5;
    } completion:nil];
}

- (void)dismissAnimated {
    [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseIn
                     animations:^{
        _card.transform = CGAffineTransformMakeScale(0.85, 0.85);
        _card.alpha = 0.0;
        _dim.alpha  = 0.0;
    } completion:^(BOOL fin) {
        [self dismissViewControllerAnimated:NO completion:nil];
    }];
}

#pragma mark - 动作

- (void)saveTapped {
    NSString *key = [NSString stringWithFormat:@"timeFormatDSL_%ld", (long)_formatIndex];
    NSString *text = _tv.text ?: @"";
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)text,
                             (__bridge CFStringRef)CACPrefsDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)CACPrefsNotify,
                                         NULL, NULL, true);
    [self dismissAnimated];
}

- (void)resetTapped {
    NSString *key = [NSString stringWithFormat:@"timeFormatDSL_%ld", (long)_formatIndex];
    CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL,
                             (__bridge CFStringRef)CACPrefsDomain);

    // ★ v0.9.16：「恢复预设」连带把该格式的**布局记忆**清掉，
    //   并把推荐布局写回去 —— 否则用户手调过的 行距/位置上下左右 会一直生效，
    //   按了「恢复预设」看起来还是「没回到出厂样子」。
    CFPreferencesSetAppValue((__bridge CFStringRef)CACLayoutMemoryKey(_formatIndex), NULL,
                             (__bridge CFStringRef)CACPrefsDomain);
    CACPresetLayout pl = CACPresetLayoutForIndex(_formatIndex);
    if (pl.hasLayout) {
        NSDictionary<NSString *, id> *vals = CACLayoutDictionary(pl);
        for (NSString *k in vals) {
            CFPreferencesSetAppValue((__bridge CFStringRef)k,
                                     (__bridge CFPropertyListRef)vals[k],
                                     (__bridge CFStringRef)CACPrefsDomain);
        }
    }
    CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)CACPrefsNotify,
                                         NULL, NULL, true);
    _tv.text = CACCurrentDSLForFormat(_formatIndex);
}

- (void)closeTapped {
    // 关闭 = 什么都不做
    [self dismissAnimated];
}

@end
