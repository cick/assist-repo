//
//  DIBubbleView.m
//  由 DateInfo.dylib 反编译重建
//
//  对应原二进制 0xf5e8 ~ 0x14a20（含 4 个 C 辅助函数 / 动画 block）
//
//  结构：
//    contentView(遮罩=shapeMask)
//      └─ blurView(UIVisualEffectView)
//           contentView
//             ├─ tintView                    纯色压暗层
//             ├─ speedBand + speedLabel      底部网速条
//             ├─ weatherSeparator / forecastSeparator
//             └─ …（其余子视图都挂在 blurView.contentView 上）
//      dateLabel / timeLabel / 天气区 / 3 天预报 / holidayPill / systemToolsCard
//
//    shapeMask（CALayer，作为 contentView.layer.mask）
//      ├─ cardMask   白色圆角矩形（radius 14，continuous）
//      └─ arrowMask  白色小三角（指向时间）
//
//  关键几何（全部来自汇编，勿随意改）：
//    气泡宽 202（有工具卡或天气）或 168；高 = 内容 + 9
//    左右内缩 12；卡片圆角 14；箭头半宽 6、高 10、尖端 y=0.7
//    天气块起点 = 节假日额外高 + 61
//

#import "DIBubbleView.h"
#import "DIDailyBarView.h"
#import "DIDailyForecast.h"
#import "DIHolidayPillView.h"
#import "DISystemToolsCardView.h"
#import "DIWeatherSnapshot.h"
#import "DIPrefs.h"
#import <math.h>

#pragma mark - 常量

static const CGFloat kDIBubbleInsetX      = 12.0;   // 左右内缩
static const CGFloat kDIBubbleCardRadius  = 14.0;   // cardMask 圆角
static const CGFloat kDIBubbleSilhouetteR = 9.0;    // silhouette 圆角
static const CGFloat kDIArrowHalfWidth    = 6.0;    // 箭头半宽
static const CGFloat kDIArrowHeight       = 10.0;   // 箭头高
static const CGFloat kDIArrowTipY         = 0.7;    // 箭尖圆角处 y
static const CGFloat kDIArrowTipHalf      = 0.55;

#pragma mark - 辅助函数

/// 原 0x108ac：统一造标签（居中 / 尾部截断 / 自动缩字 0.8 / 透明底）
static UILabel *DIMakeLabel(CGFloat size, UIFontWeight weight, BOOL mono)
{
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.font = mono ? [UIFont monospacedDigitSystemFontOfSize:size weight:weight]
                      : [UIFont systemFontOfSize:size weight:weight];
    label.textAlignment = NSTextAlignmentCenter;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.8;
    label.backgroundColor = [UIColor clearColor];
    return label;
}

/// 原 0x1585c：气温 → 颜色（6 段线性插值，冷蓝 → 热红）
static UIColor *DITemperatureColor(double t)
{
    static const double stops[6]  = { 0.0, 7.2, 12.8, 18.3, 23.9, 29.4 };
    static const double reds[6]   = { 0.3529, 0.3882, 0.6510, 1.0, 1.0, 1.0 };
    static const double greens[6] = { 0.7843, 0.8235, 0.8784, 0.8392, 0.6235, 0.2706 };
    static const double blues[6]  = { 0.9804, 0.6392, 0.3529, 0.0392, 0.0392, 0.2275 };

    if (t <= 0.0) {
        return [UIColor colorWithRed:0.3529 green:0.7843 blue:0.9804 alpha:1.0];
    }
    if (t >= 29.4) {
        return [UIColor colorWithRed:1.0 green:0.2706 blue:0.2275 alpha:1.0];
    }
    for (NSUInteger i = 0; i + 1 < 6; i++) {
        if (t >= stops[i] && t < stops[i + 1]) {
            double span = stops[i + 1] - stops[i];
            double k = span > 0 ? (t - stops[i]) / span : 0.0;
            return [UIColor colorWithRed:reds[i] + (reds[i + 1] - reds[i]) * k
                                   green:greens[i] + (greens[i + 1] - greens[i]) * k
                                    blue:blues[i] + (blues[i + 1] - blues[i]) * k
                                   alpha:1.0];
        }
    }
    return [UIColor colorWithRed:1.0 green:0.2706 blue:0.2275 alpha:1.0];
}

/// 原 0x13db0：给天气图标套一层投影（画布比图标大 8pt，四周各留 4pt）
static UIImage *DIWeatherIconWithShadow(UIImage *icon, BOOL strong, BOOL dark,
                                        CGFloat boxW, CGFloat boxH)
{
    if (!icon) return nil;

    CGSize iconSize = icon.size;
    if (iconSize.width <= 0 || iconSize.height <= 0) return icon;

    CGFloat canvasW = boxW + 8.0;
    CGFloat canvasH = boxH + 8.0;
    CGFloat k = MIN(boxW / iconSize.width, boxH / iconSize.height);
    CGFloat drawW = iconSize.width * k;
    CGFloat drawH = iconSize.height * k;
    CGRect rect = CGRectMake((boxW - drawW) * 0.5 + 4.0,
                             (boxH - drawH) * 0.5 + 4.0,
                             drawW, drawH);

    CGFloat alpha = dark ? (strong ? 0.16 : 0.14) : (strong ? 0.09 : 0.08);
    CGSize offset = CGSizeMake(strong ? 1.2 : 1.0, strong ? 1.8 : 1.4);

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = NO;
    format.scale = [UIScreen mainScreen].scale;

    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(canvasW, canvasH) format:format];

    UIImage *out = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextSaveGState(c);
        UIColor *shadowColor = [UIColor colorWithWhite:0.0 alpha:alpha];
        CGContextSetShadowWithColor(c, offset, 0.0, shadowColor.CGColor);
        [icon drawInRect:rect];
        CGContextRestoreGState(c);
    }];
    return [out imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

#pragma mark - DIBubbleView

@implementation DIBubbleView {
    CAShapeLayer *_themeBorderLayer;   // ★ 0.9.351+：液态/霓虹/午夜主题的高光描边
}

@synthesize arrowX = _arrowX, cityLabel = _cityLabel, dayBars = _dayBars, systemToolsMask = _systemToolsMask, weatherHasData = _weatherHasData, weatherVisible = _weatherVisible, blurView = _blurView, rawWeatherIcon = _rawWeatherIcon, weatherAQILabel = _weatherAQILabel, speedBand = _speedBand, holidayPill = _holidayPill, speedLabel = _speedLabel, weatherMainLabel = _weatherMainLabel, lastTimeLine = _lastTimeLine, aqiDotView = _aqiDotView, onPreferredSizeChanged = _onPreferredSizeChanged, forecastSeparator = _forecastSeparator, weatherIconView = _weatherIconView, contentView = _contentView, weatherDescLabel = _weatherDescLabel, onSwipeUpDismiss = _onSwipeUpDismiss, headerStyle = _headerStyle, tintView = _tintView, weatherTrendLabel = _weatherTrendLabel, timeLabel = _timeLabel, dayLabels = _dayLabels, dayLowLabels = _dayLowLabels, lastDateLine = _lastDateLine, swipeUpGesture = _swipeUpGesture, shapeMask = _shapeMask, dateLabel = _dateLabel, weatherUpdateLabel = _weatherUpdateLabel, holidayCountdowns = _holidayCountdowns, arrowMask = _arrowMask, holidayLoading = _holidayLoading, lastLunar = _lastLunar, tapGesture = _tapGesture, dailyForecasts = _dailyForecasts, weatherRangeLabel = _weatherRangeLabel, systemToolsCard = _systemToolsCard, cardMask = _cardMask, dayHighLabels = _dayHighLabels, holidayRowCount = _holidayRowCount, networkSpeedVisible = _networkSpeedVisible, locationPinView = _locationPinView, aqiBadgeView = _aqiBadgeView, weatherSeparator = _weatherSeparator, dayIcons = _dayIcons;

#pragma mark - initWithFrame:

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.backgroundColor = [UIColor clearColor];
    self.opaque = NO;
    self.userInteractionEnabled = YES;
    self.layer.anchorPoint = CGPointMake(0.5, 0.0);
    self.arrowX = 84.0;

    // ---- 内容层 ----
    _contentView = [[UIView alloc] initWithFrame:CGRectZero];
    _contentView.userInteractionEnabled = NO;
    _contentView.backgroundColor = [UIColor clearColor];
    [self addSubview:_contentView];

    // ---- 毛玻璃 ----
    _blurView = [[UIVisualEffectView alloc] initWithEffect:nil];
    _blurView.userInteractionEnabled = NO;
    [_contentView addSubview:_blurView];

    UIView *blurContent = _blurView.contentView;

    _tintView = [[UIView alloc] initWithFrame:CGRectZero];
    _tintView.userInteractionEnabled = NO;
    [blurContent addSubview:_tintView];

    _speedBand = [[UIView alloc] initWithFrame:CGRectZero];
    _speedBand.userInteractionEnabled = NO;
    [blurContent addSubview:_speedBand];

    _weatherSeparator = [[UIView alloc] initWithFrame:CGRectZero];
    _weatherSeparator.userInteractionEnabled = NO;
    _weatherSeparator.hidden = YES;
    [blurContent addSubview:_weatherSeparator];

    _forecastSeparator = [[UIView alloc] initWithFrame:CGRectZero];
    _forecastSeparator.userInteractionEnabled = NO;
    _forecastSeparator.hidden = YES;
    [blurContent addSubview:_forecastSeparator];

    // ---- 头部两行 ----
    _dateLabel = DIMakeLabel(15.5, UIFontWeightBold, NO);
    _dateLabel.textAlignment = NSTextAlignmentCenter;

    _timeLabel = DIMakeLabel(13.0, UIFontWeightRegular, YES);
    _timeLabel.textAlignment = NSTextAlignmentCenter;

    // ---- 天气区 ----
    _weatherIconView = [[UIImageView alloc] initWithFrame:CGRectZero];
    _weatherIconView.contentMode = UIViewContentModeScaleAspectFit;
    _weatherIconView.userInteractionEnabled = NO;
    _weatherIconView.hidden = YES;

    _weatherMainLabel = DIMakeLabel(20.0, UIFontWeightMedium, NO);
    _weatherMainLabel.textAlignment = NSTextAlignmentLeft;
    _weatherMainLabel.hidden = YES;

    _weatherDescLabel = DIMakeLabel(13.5, UIFontWeightSemibold, NO);
    _weatherDescLabel.textAlignment = NSTextAlignmentRight;
    _weatherDescLabel.hidden = YES;

    _weatherUpdateLabel = DIMakeLabel(9.0, UIFontWeightRegular, NO);
    _weatherUpdateLabel.textAlignment = NSTextAlignmentRight;
    _weatherUpdateLabel.hidden = YES;

    _weatherRangeLabel = DIMakeLabel(12.0, UIFontWeightMedium, YES);
    _weatherRangeLabel.textAlignment = NSTextAlignmentRight;
    _weatherRangeLabel.hidden = YES;

    _locationPinView = [[UIImageView alloc] initWithFrame:CGRectZero];
    _locationPinView.contentMode = UIViewContentModeScaleAspectFit;
    _locationPinView.userInteractionEnabled = NO;
    _locationPinView.hidden = YES;
    _locationPinView.image =
        [UIImage systemImageNamed:@"location.fill"
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11.0
                                                                                 weight:UIImageSymbolWeightRegular
                                                                                  scale:UIImageSymbolScaleSmall]];

    _cityLabel = DIMakeLabel(12.0, UIFontWeightMedium, NO);
    _cityLabel.textAlignment = NSTextAlignmentLeft;
    _cityLabel.adjustsFontSizeToFitWidth = NO;
    _cityLabel.minimumScaleFactor = 1.0;
    _cityLabel.hidden = YES;

    _aqiBadgeView = [[UIView alloc] initWithFrame:CGRectZero];
    _aqiBadgeView.userInteractionEnabled = NO;
    _aqiBadgeView.hidden = YES;

    _aqiDotView = [[UIView alloc] initWithFrame:CGRectZero];
    _aqiDotView.userInteractionEnabled = NO;
    _aqiDotView.layer.cornerRadius = 3.0;
    _aqiDotView.clipsToBounds = NO;
    _aqiDotView.layer.shadowColor = [UIColor blackColor].CGColor;
    _aqiDotView.layer.shadowOffset = CGSizeMake(0.0, 0.8);
    _aqiDotView.layer.shadowRadius = 1.2;
    _aqiDotView.layer.shadowOpacity = 0.08;
    _aqiDotView.hidden = YES;

    _weatherAQILabel = DIMakeLabel(11.0, UIFontWeightMedium, YES);
    _weatherAQILabel.textAlignment = NSTextAlignmentLeft;
    _weatherAQILabel.adjustsFontSizeToFitWidth = NO;
    _weatherAQILabel.minimumScaleFactor = 1.0;
    _weatherAQILabel.hidden = YES;

    _weatherTrendLabel = DIMakeLabel(10.0, UIFontWeightRegular, NO);
    _weatherTrendLabel.textAlignment = NSTextAlignmentLeft;
    _weatherTrendLabel.adjustsFontSizeToFitWidth = YES;
    _weatherTrendLabel.minimumScaleFactor = 0.85;
    _weatherTrendLabel.hidden = YES;

    _speedLabel = DIMakeLabel(11.0, UIFontWeightSemibold, YES);

    _networkSpeedVisible = YES;

    // ---- 节假日胶囊 / 系统工具卡 ----
    _holidayPill = [[DIHolidayPillView alloc] initWithFrame:CGRectZero];
    _holidayPill.hidden = YES;

    _systemToolsCard = [[DISystemToolsCardView alloc] initWithFrame:CGRectZero];
    _systemToolsCard.hidden = YES;

    // ---- 3 天预报 ----
    _dayLabels     = [[NSMutableArray alloc] initWithCapacity:3];
    _dayIcons      = [[NSMutableArray alloc] initWithCapacity:3];
    _dayLowLabels  = [[NSMutableArray alloc] initWithCapacity:3];
    _dayHighLabels = [[NSMutableArray alloc] initWithCapacity:3];
    _dayBars       = [[NSMutableArray alloc] initWithCapacity:3];

    for (NSInteger i = 0; i < 3; i++) {
        UILabel *dayLabel = DIMakeLabel(12.0, UIFontWeightMedium, NO);
        dayLabel.textAlignment = NSTextAlignmentLeft;
        dayLabel.adjustsFontSizeToFitWidth = NO;
        dayLabel.minimumScaleFactor = 1.0;

        UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectZero];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.userInteractionEnabled = NO;

        UILabel *lowLabel = DIMakeLabel(12.0, UIFontWeightRegular, YES);
        lowLabel.textAlignment = NSTextAlignmentRight;
        lowLabel.adjustsFontSizeToFitWidth = NO;
        lowLabel.minimumScaleFactor = 1.0;

        DIDailyBarView *bar = [[DIDailyBarView alloc] initWithFrame:CGRectZero];

        UILabel *highLabel = DIMakeLabel(12.0, UIFontWeightMedium, YES);
        highLabel.textAlignment = NSTextAlignmentRight;
        highLabel.adjustsFontSizeToFitWidth = NO;
        highLabel.minimumScaleFactor = 1.0;

        [_dayLabels addObject:dayLabel];
        [_dayIcons addObject:icon];
        [_dayLowLabels addObject:lowLabel];
        [_dayBars addObject:bar];
        [_dayHighLabels addObject:highLabel];

        [blurContent addSubview:dayLabel];
        [blurContent addSubview:icon];
        [blurContent addSubview:lowLabel];
        [blurContent addSubview:bar];
        [blurContent addSubview:highLabel];
    }

    // ---- 挂载顺序即 z 序 ----
    [blurContent addSubview:_dateLabel];
    [blurContent addSubview:_timeLabel];
    [blurContent addSubview:_weatherIconView];
    [blurContent addSubview:_weatherMainLabel];
    [blurContent addSubview:_weatherDescLabel];
    [blurContent addSubview:_weatherRangeLabel];
    [blurContent addSubview:_locationPinView];
    [blurContent addSubview:_cityLabel];
    [blurContent addSubview:_aqiBadgeView];
    [_aqiBadgeView addSubview:_aqiDotView];
    [_aqiBadgeView addSubview:_weatherAQILabel];
    [blurContent addSubview:_weatherTrendLabel];
    [blurContent addSubview:_weatherUpdateLabel];
    [blurContent addSubview:_holidayPill];
    [blurContent addSubview:_systemToolsCard];
    [blurContent addSubview:_speedLabel];

    // ---- 遮罩层 ----
    CGFloat scale = [UIScreen mainScreen].scale;

    _shapeMask = [CALayer layer];
    _shapeMask.contentsScale = scale;

    _cardMask = [CALayer layer];
    _cardMask.backgroundColor = [UIColor whiteColor].CGColor;
    _cardMask.cornerRadius = kDIBubbleCardRadius;
    _cardMask.cornerCurve = kCACornerCurveContinuous;
    _cardMask.masksToBounds = YES;
    _cardMask.contentsScale = scale;

    _arrowMask = [CAShapeLayer layer];
    _arrowMask.fillColor = [UIColor whiteColor].CGColor;
    _arrowMask.contentsScale = scale;

    [_shapeMask addSublayer:_cardMask];
    [_shapeMask addSublayer:_arrowMask];
    _contentView.layer.mask = _shapeMask;

    // ---- 外投影 ----
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowRadius = 8.0;
    self.layer.shadowOffset = CGSizeMake(0.0, 2.0);
    self.layer.shadowOpacity = 0.18;

    // ---- 手势 ----
    _swipeUpGesture = [[UISwipeGestureRecognizer alloc] initWithTarget:self
                                                               action:@selector(handleSwipeUp:)];
    _swipeUpGesture.direction = UISwipeGestureRecognizerDirectionUp;
    _swipeUpGesture.numberOfTouchesRequired = 1;
    [self addGestureRecognizer:_swipeUpGesture];

    _tapGesture = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                          action:@selector(handleBubbleTap:)];
    _tapGesture.cancelsTouchesInView = NO;
    [self addGestureRecognizer:_tapGesture];

    [self applyStyleForTraitCollection:self.traitCollection];

    return self;
}

#pragma mark - 尺寸

- (double)weatherTrendExtraHeight
{
    if (!self.weatherVisible || !self.weatherHasData) return 0.0;
    return self.weatherTrendLabel.text.length ? 16.5 : 0.0;
}

- (CGSize)preferredSize
{
    double holidayExtra = [self holidayExtraHeight];
    double trendExtra   = [self weatherTrendExtraHeight];
    double toolsHeight  = [self.systemToolsCard preferredHeight];

    double height = holidayExtra;
    height += self.weatherVisible ? (trendExtra + 200.5) : 54.0;

    if (toolsHeight > 0.0) {
        height += self.weatherVisible ? 0.0 : 2.0;
        height += toolsHeight + 6.0;
        if (self.networkSpeedVisible) height += 23.0;
    } else {
        if (self.networkSpeedVisible) {
            height += 23.0;
        } else if (self.weatherVisible) {
            height += 3.0;
        }
    }

    CGFloat width = (toolsHeight > 0.0 || self.weatherVisible) ? 202.0 : 168.0;
    return CGSizeMake(width, height + 9.0);
}

- (CGSize)activeSize
{
    return [self preferredSize];
}

- (double)holidayExtraHeight
{
    BOOL compact = (self.headerStyle == 1);
    NSUInteger rows = self.holidayRowCount;

    if (rows >= 2) {
        return compact ? 37.5 : 33.0;
    }
    if (rows == 1) {
        return compact ? 15.5 : 20.0;
    }
    return 0.0;
}

- (double)activeCardHeight
{
    return [self preferredSize].height - 9.0;
}

#pragma mark - 形状

- (UIBezierPath *)arrowPath
{
    CGFloat x = self.arrowX;
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(x - kDIArrowHalfWidth, kDIArrowHeight)];
    [path addLineToPoint:CGPointMake(x - kDIArrowTipHalf, kDIArrowTipY)];
    [path addQuadCurveToPoint:CGPointMake(x + kDIArrowTipHalf, kDIArrowTipY)
                 controlPoint:CGPointMake(x, 0.0)];
    [path addLineToPoint:CGPointMake(x + kDIArrowHalfWidth, kDIArrowHeight)];
    [path closePath];
    return path;
}

- (UIBezierPath *)silhouettePath
{
    CGSize size = [self activeSize];
    UIBezierPath *path =
        [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0, 0.0, size.width, [self activeCardHeight])
                                   cornerRadius:kDIBubbleSilhouetteR];
    [path appendPath:[self arrowPath]];
    return path;
}

#pragma mark - 定位

- (void)setArrowCenterX:(double)centerX
{
    CGFloat width = [self activeSize].width;
    CGFloat x = MAX(centerX, 22.0);
    x = MIN(x, width - 22.0);

    if (fabs(x - self.arrowX) < 0.25) return;

    self.arrowX = x;
    self.layer.anchorPoint = CGPointMake(x / width, 0.0);
    [self setNeedsLayout];
}

- (void)placeWithLeft:(double)left top:(double)top arrowCenterX:(double)centerX
{
    [self setArrowCenterX:centerX];

    CGSize size = [self activeSize];
    self.bounds = CGRectMake(0.0, 0.0, size.width, size.height);

    CGPoint anchor = self.layer.anchorPoint;
    self.layer.position = CGPointMake(left + anchor.x * size.width,
                                      top + anchor.y * size.height);
}

#pragma mark - 属性 setter

- (void)setHeaderStyle:(long long)headerStyle
{
    if (_headerStyle == headerStyle) return;
    _headerStyle = headerStyle;

    if (self.lastDateLine || self.lastTimeLine) {
        [self updateDateLine:self.lastDateLine ?: @""
                    timeLine:self.lastTimeLine ?: @""
                  uploadLine:@""
                downloadLine:@""];
    }
    [self setNeedsLayout];
}

- (void)setWeatherVisible:(BOOL)visible
{
    if (_weatherVisible == visible) return;
    _weatherVisible = visible;

    BOOL hidden = !visible;
    _weatherSeparator.hidden   = hidden;
    _forecastSeparator.hidden  = hidden;
    _weatherIconView.hidden    = hidden;
    _weatherMainLabel.hidden   = hidden;
    _weatherDescLabel.hidden   = hidden;
    _weatherRangeLabel.hidden  = hidden;
    _locationPinView.hidden    = hidden;
    _cityLabel.hidden          = hidden;
    _weatherUpdateLabel.hidden = hidden;

    [self refreshAQIBadgeVisibility];
    [self setForecastStripVisible:visible];
    [self setNeedsLayout];
}

- (void)setNetworkSpeedVisible:(BOOL)visible
{
    if (_networkSpeedVisible == visible) return;
    _networkSpeedVisible = visible;
    _speedBand.hidden = !visible;
    _speedLabel.hidden = !visible;
    [self setNeedsLayout];
}

- (void)setSystemToolsMask:(unsigned long long)mask
{
    unsigned long long masked = mask & 0xffcULL;
    if (_systemToolsMask == masked) return;
    _systemToolsMask = masked;
    [_systemToolsCard applyMask:masked];
    [self setNeedsLayout];
}

#pragma mark - 数据刷新

- (void)updateSystemSnapshot:(id)snapshot
{
    if (![_systemToolsCard updateSnapshot:snapshot]) return;

    [self setNeedsLayout];
    void (^handler)(void) = self.onPreferredSizeChanged;
    if (handler) handler();
}

- (unsigned long long)holidayRowsForCountdowns:(id)countdowns loading:(BOOL)loading
{
    NSUInteger count = [(NSArray *)countdowns count];
    if (count == 0) return loading ? 1 : 0;
    return MIN(count, (NSUInteger)2);
}

- (void)refreshHolidayRows
{
    unsigned long long rows = [self holidayRowsForCountdowns:self.holidayCountdowns
                                                     loading:self.holidayLoading];
    if (rows == self.holidayRowCount) return;
    self.holidayRowCount = rows;
    [self setNeedsLayout];
}

- (void)updateHolidayCountdowns:(id)countdowns
{
    self.holidayCountdowns = countdowns;
    [self.holidayPill setCountdowns:countdowns loading:self.holidayLoading];
    [self refreshHolidayRows];
}

- (void)setHolidayLoading:(BOOL)loading
{
    if (_holidayLoading == loading) return;
    _holidayLoading = loading;
    [self.holidayPill setCountdowns:self.holidayCountdowns loading:loading];
    [self refreshHolidayRows];
}

- (void)refreshAQIBadgeVisibility
{
    BOOL hidden = YES;
    if (self.weatherVisible) {
        hidden = (self.weatherAQILabel.text.length == 0);
    }
    _aqiBadgeView.hidden = hidden;
    _aqiDotView.hidden = hidden;
    _weatherAQILabel.hidden = hidden;
}

- (void)setForecastStripVisible:(BOOL)visible
{
    for (UIView *v in _dayLabels)     v.hidden = !visible;
    for (UIView *v in _dayIcons)      v.hidden = !visible;
    for (UIView *v in _dayLowLabels)  v.hidden = !visible;
    for (UIView *v in _dayHighLabels) v.hidden = !visible;
    for (UIView *v in _dayBars)       v.hidden = !visible;
}

- (void)updateWeatherSnapshot:(id)snapshot
{
    DIWeatherSnapshot *snap = snapshot;

    if (!snap || !snap.hasData) {
        NSString *status = snap.statusText ?: @"天气加载中…";

        _weatherMainLabel.textAlignment = NSTextAlignmentCenter;
        _weatherMainLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
        _weatherMainLabel.textColor = [UIColor secondaryLabelColor];
        _weatherMainLabel.text = status;

        _weatherDescLabel.text = nil;
        _weatherRangeLabel.text = nil;
        self.rawWeatherIcon = nil;
        _weatherIconView.image = nil;
        _weatherUpdateLabel.text = nil;
        _weatherAQILabel.text = nil;
        _weatherTrendLabel.text = nil;
        _cityLabel.text = nil;

        [self refreshAQIBadgeVisibility];
        self.dailyForecasts = nil;

        for (NSUInteger i = 0; i < 3; i++) {
            ((UILabel *)_dayLabels[i]).text = nil;
            ((UIImageView *)_dayIcons[i]).image = nil;
            ((UILabel *)_dayLowLabels[i]).text = nil;
            ((UILabel *)_dayHighLabels[i]).text = nil;
        }
        self.weatherHasData = NO;
    } else {
        _weatherMainLabel.textAlignment = NSTextAlignmentLeft;
        _weatherMainLabel.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightMedium];
        _weatherMainLabel.textColor = [UIColor labelColor];
        _weatherMainLabel.text = snap.currentTempText;

        _weatherDescLabel.text = snap.conditionText;
        self.rawWeatherIcon = snap.conditionIcon;
        _cityLabel.text = DIWeatherCity();
        _weatherRangeLabel.text = snap.highLowText;
        _weatherUpdateLabel.text = nil;

        if (snap.updatedAt) {
            static NSDateFormatter *formatter = nil;
            static dispatch_once_t onceToken;
            dispatch_once(&onceToken, ^{
                formatter = [[NSDateFormatter alloc] init];
                formatter.dateFormat = @"HH:mm";
            });
            _weatherUpdateLabel.text =
                [NSString stringWithFormat:@"%@ 更新", [formatter stringFromDate:snap.updatedAt]];
        }

        _weatherAQILabel.text = snap.aqiText;
        _aqiDotView.backgroundColor = snap.aqiColor ?: [UIColor systemGreenColor];
        _weatherTrendLabel.text = snap.trendText;

        [self refreshAQIBadgeVisibility];

        self.dailyForecasts = snap.dailyForecasts;
        for (NSUInteger i = 0; i < 3; i++) {
            DIDailyForecast *forecast = (i < self.dailyForecasts.count) ? self.dailyForecasts[i] : nil;
            ((UILabel *)_dayLabels[i]).text = forecast.weekday;
            ((UILabel *)_dayLowLabels[i]).text = forecast.lowText;
            ((UILabel *)_dayHighLabels[i]).text = forecast.highText;
        }
        self.weatherHasData = YES;

        [self refreshWeatherIconShadowsForDark:
            (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark)];
    }

    [self setNeedsLayout];
}

- (void)updateDateLine:(id)dateLine timeLine:(id)timeLine
            uploadLine:(id)uploadLine downloadLine:(id)downloadLine
{
    NSString *dateText = dateLine;
    NSString *timeText = timeLine;
    NSString *uploadText = uploadLine;
    NSString *downloadText = downloadLine;

    self.lastTimeLine = [timeText copy];

    BOOL compact = (self.headerStyle == 1);

    if (![self.lastDateLine isEqualToString:dateText]) {
        self.lastDateLine = [dateText copy];

        NSString *source = dateText ?: @"";

        // 第一次切分：日期段 · 农历段
        NSRange firstSep = [source rangeOfString:@" · " options:NSBackwardsSearch];
        NSString *head;
        if (firstSep.location == NSNotFound) {
            head = source;
            self.lastLunar = @"";
        } else {
            head = [source substringToIndex:firstSep.location];
            self.lastLunar = [source substringFromIndex:NSMaxRange(firstSep)];
        }

        // 第二次切分：日期 · 星期
        NSRange secondSep = [head rangeOfString:@" · " options:NSBackwardsSearch];
        NSString *datePart;
        NSString *weekdayPart;
        if (secondSep.location == NSNotFound) {
            datePart = head;
            weekdayPart = @"";
        } else {
            datePart = [head substringToIndex:secondSep.location];
            weekdayPart = [head substringFromIndex:NSMaxRange(secondSep)];
        }

        if (datePart.length == 0) {
            _dateLabel.attributedText = nil;
        } else if (compact) {
            UIFont *font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
            NSDictionary *base = @{ NSFontAttributeName: font,
                                    NSForegroundColorAttributeName: [UIColor secondaryLabelColor] };
            NSMutableAttributedString *text =
                [[NSMutableAttributedString alloc] initWithString:datePart attributes:base];

            if (weekdayPart.length) {
                NSString *joined = [NSString stringWithFormat:@" %@", weekdayPart];
                [text appendAttributedString:
                    [[NSAttributedString alloc] initWithString:joined attributes:base]];
            }
            if (self.lastLunar.length) {
                [text appendAttributedString:
                    [[NSAttributedString alloc]
                        initWithString:@" · "
                            attributes:@{ NSFontAttributeName: font,
                                          NSForegroundColorAttributeName: [UIColor tertiaryLabelColor] }]];
                [text appendAttributedString:
                    [[NSAttributedString alloc] initWithString:self.lastLunar attributes:base]];
            }
            _dateLabel.attributedText = text;
        } else {
            UIFont *font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
            NSDictionary *base = @{ NSFontAttributeName: font,
                                    NSForegroundColorAttributeName: [UIColor labelColor] };
            NSMutableAttributedString *text =
                [[NSMutableAttributedString alloc] initWithString:datePart attributes:base];

            if (weekdayPart.length) {
                NSString *joined = [NSString stringWithFormat:@" %@", weekdayPart];
                [text appendAttributedString:
                    [[NSAttributedString alloc]
                        initWithString:joined
                            attributes:@{ NSFontAttributeName:
                                              [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium],
                                          NSForegroundColorAttributeName: [UIColor labelColor] }]];
            }
            _dateLabel.attributedText = text;
        }
    }

    // ---- 时间行 ----
    NSString *timeSource = timeText ?: @"";

    if (compact) {
        _timeLabel.attributedText =
            [[NSAttributedString alloc]
                initWithString:timeSource
                    attributes:@{ NSFontAttributeName:
                                      [UIFont monospacedDigitSystemFontOfSize:16.0
                                                                       weight:UIFontWeightSemibold],
                                  NSForegroundColorAttributeName: [UIColor labelColor] }];
    } else {
        UIFont *font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightSemibold];
        NSMutableAttributedString *text =
            [[NSMutableAttributedString alloc]
                initWithString:timeSource
                    attributes:@{ NSFontAttributeName: font,
                                  NSForegroundColorAttributeName: [UIColor secondaryLabelColor],
                                  NSBaselineOffsetAttributeName: @(-0.9) }];

        if (self.lastLunar.length) {
            UIFont *small = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
            [text appendAttributedString:
                [[NSAttributedString alloc]
                    initWithString:@" · "
                        attributes:@{ NSFontAttributeName: small,
                                      NSForegroundColorAttributeName: [UIColor tertiaryLabelColor],
                                      NSBaselineOffsetAttributeName: @(-0.4) }]];
            [text appendAttributedString:
                [[NSAttributedString alloc]
                    initWithString:self.lastLunar
                        attributes:@{ NSFontAttributeName: small,
                                      NSForegroundColorAttributeName: [UIColor secondaryLabelColor] }]];
        }
        _timeLabel.attributedText = text;
    }

    // ---- 网速行 ----
    if (uploadText.length || downloadText.length) {
        _speedLabel.text = [NSString stringWithFormat:@"%@  %@", uploadText, downloadText];
    }
}

#pragma mark - 动画

- (void)presentAnimated
{
    self.alpha = 0.0;
    self.transform = CGAffineTransformMakeScale(0.86, 0.86);

    __weak typeof(self) weakSelf = self;
    void (^animations)(void) = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.alpha = 1.0;
        strongSelf.transform = CGAffineTransformIdentity;
    };

    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.14 delay:0.0 options:0x20006
                         animations:animations completion:nil];
    } else {
        [UIView animateWithDuration:0.32 delay:0.0
             usingSpringWithDamping:0.86 initialSpringVelocity:0.6
                            options:6 animations:animations completion:nil];
    }
}

- (void)dismissAnimatedWithCompletion:(id /*block*/)completion
{
    void (^done)(BOOL) = completion;

    self.swipeUpGesture.enabled = NO;

    NSTimeInterval duration = UIAccessibilityIsReduceMotionEnabled() ? 0.10 : 0.16;

    __weak typeof(self) weakSelf = self;
    [UIView animateWithDuration:duration delay:0.0 options:0x10004 animations:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.alpha = 0.0;
        strongSelf.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(BOOL finished) {
        if (done) done(finished);
    }];
}

#pragma mark - 手势

- (void)handleSwipeUp:(id)gesture
{
    if ([gesture state] != UIGestureRecognizerStateEnded) return;

    void (^handler)(void) = self.onSwipeUpDismiss;
    if (!handler) return;

    [(UIGestureRecognizer *)gesture setEnabled:NO];
    self.onSwipeUpDismiss = nil;
    handler();
}

- (void)handleBubbleTap:(id)gesture
{
    if ([gesture state] != UIGestureRecognizerStateEnded) return;
    if (_systemToolsCard.hidden) return;

    CGPoint point = [(UIGestureRecognizer *)gesture locationInView:_systemToolsCard];
    [_systemToolsCard handleTapAtLocalPoint:point];
}

#pragma mark - 外观

- (void)applyStyleForTraitCollection:(id)traitCollection
{
    BOOL dark = ([(UITraitCollection *)traitCollection userInterfaceStyle] == UIUserInterfaceStyleDark);
    NSInteger theme = DICardThemeValue();   // 0默认 1深色 2浅色 3午夜 4霓虹 5液态

    // ★ 0.9.351+：6 套卡片主题。液态主题用超薄材质 + 高亮描边，其余按配色走。
    UIBlurEffectStyle blurStyle;
    UIColor *tint = nil, *band = nil, *separator = nil, *border = nil;
    CGFloat shadowOp = dark ? 0.28f : 0.18f;
    CGFloat borderW = 0.0f;
    BOOL forceDarkText = NO;
    switch (theme) {
        case 1: // 深色玻璃
            blurStyle = UIBlurEffectStyleDark;
            tint = [UIColor colorWithWhite:0.10 alpha:0.34];
            band = [UIColor colorWithWhite:1.0 alpha:0.07];
            separator = [UIColor colorWithWhite:1.0 alpha:0.16];
            shadowOp = 0.32f; forceDarkText = YES; break;
        case 2: // 浅色
            blurStyle = UIBlurEffectStyleLight;
            tint = [UIColor colorWithWhite:1.0 alpha:0.16];
            band = [UIColor colorWithWhite:0.0 alpha:0.05];
            separator = [UIColor colorWithWhite:0.0 alpha:0.12];
            shadowOp = 0.16f; forceDarkText = NO; break;
        case 3: // 午夜蓝
            blurStyle = UIBlurEffectStyleDark;
            tint = [UIColor colorWithRed:0.04 green:0.07 blue:0.14 alpha:0.42];
            band = [UIColor colorWithRed:0.35 green:0.55 blue:0.95 alpha:0.10];
            separator = [UIColor colorWithRed:0.40 green:0.58 blue:0.95 alpha:0.22];
            border = [UIColor colorWithRed:0.35 green:0.55 blue:0.95 alpha:0.45];
            borderW = 1.0f; shadowOp = 0.34f; forceDarkText = YES; break;
        case 4: // 霓虹
            blurStyle = UIBlurEffectStyleDark;
            tint = [UIColor colorWithWhite:0.03 alpha:0.48];
            band = [UIColor colorWithRed:0.0 green:0.85 blue:1.0 alpha:0.12];
            separator = [UIColor colorWithRed:0.0 green:0.85 blue:1.0 alpha:0.28];
            border = [UIColor colorWithRed:0.0 green:0.85 blue:1.0 alpha:0.85];
            borderW = 1.5f; shadowOp = 0.38f; forceDarkText = YES; break;
        case 5: // 液态玻璃
            if (@available(iOS 15.0, *)) blurStyle = UIBlurEffectStyleSystemUltraThinMaterial;
            else blurStyle = UIBlurEffectStyleRegular;
            tint = [UIColor colorWithWhite:1.0 alpha:0.10];
            band = [UIColor colorWithWhite:1.0 alpha:0.12];
            separator = [UIColor colorWithWhite:(dark ? 1.0 : 0.0) alpha:(dark ? 0.22 : 0.10)];
            border = [UIColor colorWithWhite:1.0 alpha:(dark ? 0.35 : 0.55)];
            borderW = 1.0f; shadowOp = 0.30f; forceDarkText = NO; break;
        default: // 0 默认玻璃（原版行为）
            blurStyle = (UIBlurEffectStyle)(dark ? 18 : 13);
            tint = dark ? [UIColor colorWithWhite:0.12 alpha:0.30] : [UIColor colorWithWhite:1.00 alpha:0.05];
            band = dark ? [UIColor colorWithWhite:1.0 alpha:0.07] : [UIColor colorWithWhite:0.0 alpha:0.045];
            separator = dark ? [UIColor colorWithWhite:1.0 alpha:0.16] : [UIColor colorWithWhite:0.0 alpha:0.12];
            break;
    }

    _blurView.effect = [UIBlurEffect effectWithStyle:blurStyle];
    _tintView.backgroundColor = tint;
    _speedBand.backgroundColor = band;
    _weatherSeparator.backgroundColor = separator;
    _forecastSeparator.backgroundColor = separator;

    // 液态/霓虹/午夜：给气泡描一条高光边（画在 shapeMask 之外的独立 layer）
    if (borderW > 0.0 && border) {
        if (!_themeBorderLayer) {
            _themeBorderLayer = [CAShapeLayer layer];
            _themeBorderLayer.fillColor = [UIColor clearColor].CGColor;
            [self.layer addSublayer:_themeBorderLayer];
        }
        _themeBorderLayer.strokeColor = border.CGColor;
        _themeBorderLayer.lineWidth = borderW;
    } else if (_themeBorderLayer) {
        [_themeBorderLayer removeFromSuperlayer];
        _themeBorderLayer = nil;
    }
    self.layer.shadowOpacity = shadowOp;
    (void)forceDarkText;

    _dateLabel.textColor = [UIColor labelColor];
    _timeLabel.textColor = [UIColor secondaryLabelColor];

    [_holidayPill applyStyleForDark:dark];
    [_systemToolsCard applyStyleForDark:dark];

    _weatherMainLabel.textColor = self.weatherHasData ? [UIColor labelColor]
                                                      : [UIColor secondaryLabelColor];
    _weatherDescLabel.textColor = [UIColor labelColor];
    _weatherRangeLabel.textColor = [UIColor secondaryLabelColor];
    _locationPinView.tintColor = [UIColor secondaryLabelColor];
    _cityLabel.textColor = [UIColor secondaryLabelColor];
    _weatherAQILabel.textColor = [UIColor secondaryLabelColor];
    _weatherTrendLabel.textColor = [UIColor secondaryLabelColor];
    _aqiDotView.layer.shadowOpacity = dark ? 0.14f : 0.08f;
    _weatherUpdateLabel.textColor = [UIColor tertiaryLabelColor];
    _speedLabel.textColor = [UIColor secondaryLabelColor];

    UIColor *barColor = dark ? [UIColor colorWithWhite:1.0 alpha:0.10]
                             : [UIColor colorWithWhite:0.0 alpha:0.04];

    for (UILabel *label in _dayLabels)     label.textColor = [UIColor secondaryLabelColor];
    for (UILabel *label in _dayLowLabels)  label.textColor = [UIColor secondaryLabelColor];
    for (UILabel *label in _dayHighLabels) label.textColor = [UIColor labelColor];
    for (DIDailyBarView *bar in _dayBars) {
        bar.backgroundColor = barColor;
        [bar updateShadowForDark:dark];
    }

    if (self.weatherHasData) {
        [self refreshWeatherIconShadowsForDark:dark];
    }
}

- (void)refreshWeatherIconShadowsForDark:(BOOL)dark
{
    _weatherIconView.image = DIWeatherIconWithShadow(self.rawWeatherIcon, YES, dark, 20.0, 20.0);

    for (NSUInteger i = 0; i < 3; i++) {
        DIDailyForecast *forecast = (i < self.dailyForecasts.count) ? self.dailyForecasts[i] : nil;
        ((UIImageView *)_dayIcons[i]).image =
            DIWeatherIconWithShadow(forecast.icon, NO, dark, 18.0, 18.0);
    }
}

- (void)traitCollectionDidChange:(id)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];

    if ([(UITraitCollection *)previousTraitCollection userInterfaceStyle] !=
        self.traitCollection.userInterfaceStyle) {
        [self applyStyleForTraitCollection:self.traitCollection];
    }
}

#pragma mark - 布局

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGRect bounds = self.bounds;
    CGFloat width = CGRectGetWidth(bounds);
    if (width <= 0.0) return;

    CGFloat contentWidth = width - 24.0;
    CGFloat cardHeight = [self activeCardHeight];
    CGFloat holidayExtra = [self holidayExtraHeight];

    _contentView.frame = bounds;
    _blurView.frame = bounds;
    _tintView.frame = bounds;

    // ---- 头部 ----
    BOOL compact = (self.headerStyle == 1);

    _dateLabel.frame = CGRectMake(kDIBubbleInsetX,
                                  compact ? 17.5 : 18.0,
                                  contentWidth,
                                  compact ? 15.5 : 18.5);
    _timeLabel.frame = CGRectMake(kDIBubbleInsetX,
                                  compact ? 37.0 : 34.5,
                                  contentWidth,
                                  compact ? 16.5 : 19.5);

    _holidayPill.frame = CGRectMake(kDIBubbleInsetX,
                                    compact ? 53.5 : 58.0,
                                    contentWidth,
                                    self.holidayRowCount > 1 ? 35.0 : 17.5);

    // ---- 天气 ----
    CGFloat toolsHeight = [_systemToolsCard preferredHeight];

    if (self.weatherVisible) {
        CGFloat separatorY = holidayExtra + 61.0;
        _weatherSeparator.frame = CGRectMake(kDIBubbleInsetX, separatorY, contentWidth, 0.5);

        if (!self.weatherHasData) {
            _weatherIconView.hidden = YES;
            _weatherDescLabel.hidden = YES;
            _weatherRangeLabel.hidden = YES;
            _locationPinView.hidden = YES;
            _cityLabel.hidden = YES;
            _aqiBadgeView.hidden = YES;
            _weatherTrendLabel.hidden = YES;
            _forecastSeparator.hidden = YES;
            _weatherUpdateLabel.hidden = YES;
            [self setForecastStripVisible:NO];

            _weatherMainLabel.frame = CGRectMake(kDIBubbleInsetX, separatorY + 18.0 + 18.0,
                                                 contentWidth, 22.0);
        } else {
            _weatherIconView.hidden = NO;
            _weatherDescLabel.hidden = NO;
            _weatherRangeLabel.hidden = NO;
            _locationPinView.hidden = NO;
            _cityLabel.hidden = NO;
            _forecastSeparator.hidden = NO;
            _weatherUpdateLabel.hidden = NO;
            [self refreshAQIBadgeVisibility];
            [self setForecastStripVisible:YES];

            [self layoutWeatherContentWithTop:separatorY contentWidth:contentWidth];
        }
    }

    CGFloat y = holidayExtra + (self.weatherVisible
                                ? ([self weatherTrendExtraHeight] + 209.5)
                                : 63.0);

    // ---- 系统工具卡 ----
    if (toolsHeight <= 0.0) {
        _systemToolsCard.hidden = YES;
        _systemToolsCard.frame = CGRectZero;
    } else {
        CGFloat gap = self.weatherVisible ? 0.0 : 2.0;
        _systemToolsCard.hidden = NO;
        _systemToolsCard.frame = CGRectMake(kDIBubbleInsetX, y + gap, contentWidth, toolsHeight);
        y = y + gap + toolsHeight + 6.0;
    }

    // ---- 网速条 ----
    if (!self.networkSpeedVisible) {
        _speedBand.hidden = YES;
        _speedLabel.hidden = YES;
        _speedBand.frame = CGRectZero;
        _speedLabel.frame = CGRectZero;
    } else {
        _speedBand.hidden = NO;
        _speedLabel.hidden = NO;

        CGFloat bandHeight = MAX((cardHeight + 9.0) - y, 0.0);
        _speedBand.frame = CGRectMake(0.0, y, width, bandHeight);
        _speedLabel.frame = CGRectMake(kDIBubbleInsetX,
                                       y + (bandHeight - 15.0) * 0.5,
                                       contentWidth, 15.0);
    }

    // ---- 遮罩 ----
    _shapeMask.frame = bounds;
    _cardMask.frame = CGRectMake(0.0, 9.0, width, cardHeight);
    _arrowMask.frame = bounds;
    _arrowMask.path = [self arrowPath].CGPath;
    self.layer.shadowPath = [self silhouettePath].CGPath;

    // ★ 0.9.351+：主题描边跟随卡片轮廓（沿 cardMask 的圆角矩形内缩半线宽）
    if (_themeBorderLayer) {
        CGFloat lw = _themeBorderLayer.lineWidth;
        CGRect br = CGRectMake(lw/2.0, 9.0 + lw/2.0, width - lw, cardHeight - lw);
        UIBezierPath *bp = [UIBezierPath bezierPathWithRoundedRect:br
                                                      cornerRadius:MAX(1.0, kDIBubbleCardRadius - lw/2.0)];
        _themeBorderLayer.frame = bounds;
        _themeBorderLayer.path = bp.CGPath;
        // ★ 假死修复：描边在 applyStyleForTraitCollection 创建时已经 add 过一次，
        //   这里绝不能再 remove+add —— 每次 layoutSubviews 动 layer 树会触发
        //   新的布局/渲染，切到液态/霓虹主题后能卡死 SpringBoard。
        //   只在确实不在树上时补加（正常永不会走到）。
        if (_themeBorderLayer.superlayer != self.layer) {
            [self.layer addSublayer:_themeBorderLayer];
        }
    }
}

- (void)layoutWeatherContentWithTop:(double)top contentWidth:(double)contentWidth
{
    CGFloat width = contentWidth;
    CGFloat rowY = top + 7.0;

    // ---- 第一行：描述（右） / 定位 + 城市（左） ----
    CGSize descFit = [_weatherDescLabel sizeThatFits:CGSizeMake(width, 16.5)];
    CGFloat descW = ceil(descFit.width);
    CGFloat trailingX = width + kDIBubbleInsetX;   // 相对 contentView 的右边界
    _weatherDescLabel.frame = CGRectMake(trailingX - descW, rowY, descW, 16.5);

    UIFont *descFont = _weatherDescLabel.font;
    UIFont *cityFont = _cityLabel.font;

    CGFloat cityY = rowY + (16.5 - descFont.lineHeight) * 0.5
                          + descFont.ascender + descFont.pointSize * 0.08;
    cityY -= ((16.0 - cityFont.lineHeight) * 0.5
              + cityFont.ascender + cityFont.pointSize * 0.08);

    _locationPinView.frame = CGRectMake(kDIBubbleInsetX, cityY + 2.5, 11.0, 11.0);

    CGFloat cityFitW = ceil([_cityLabel sizeThatFits:CGSizeMake(width, 16.0)].width);
    CGFloat cityW = MIN(cityFitW, width - 70.0);
    _cityLabel.frame = CGRectMake(26.0, cityY, cityW, 16.0);

    // ---- 第二行：主温度 + 图标 / 区间 / AQI ----
    CGFloat rangeRowY = rowY + 16.5 + 2.5;
    CGFloat iconRowY  = rangeRowY + 14.0 + 1.0;

    UIImage *icon = _weatherIconView.image;
    CGFloat iconBoxW = icon ? 20.0 : 0.0;
    CGFloat iconGap  = icon ? 5.0 : 0.0;
    CGFloat mainX = kDIBubbleInsetX + iconBoxW + iconGap;

    CGSize mainFit = [_weatherMainLabel sizeThatFits:CGSizeMake(width - iconBoxW - iconGap, 28.0)];
    CGFloat mainW = ceil(mainFit.width);

    UIFont *mainFont = _weatherMainLabel.font;
    UIFont *aqiFont = _weatherAQILabel.font;

    CGFloat mainOffset = (28.0 - mainFont.lineHeight) * 0.5 + mainFont.ascender;
    CGFloat aqiOffset  = (14.5 - aqiFont.lineHeight) * 0.5 + aqiFont.ascender;
    CGFloat mainY = aqiFont.pointSize * 0.08 + (iconRowY + aqiOffset - mainOffset);

    _weatherMainLabel.frame = CGRectMake(mainX, mainY, mainW, 28.0);

    CGRect iconFrame = CGRectZero;
    if (icon) {
        iconFrame = CGRectInset(CGRectMake(kDIBubbleInsetX, mainY + 4.0, 20.0, 20.0), -4.0, -4.0);
    }
    _weatherIconView.frame = iconFrame;

    CGSize rangeFit = [_weatherRangeLabel sizeThatFits:CGSizeMake(width, 14.0)];
    CGFloat rangeW = ceil(rangeFit.width);
    _weatherRangeLabel.frame = CGRectMake(trailingX - rangeW, rangeRowY, rangeW, 14.0);

    CGSize aqiFit = [_weatherAQILabel sizeThatFits:CGSizeMake(width, 14.5)];
    CGFloat aqiW = ceil(aqiFit.width);
    CGFloat badgeW = aqiW + 10.0;
    _aqiBadgeView.frame = CGRectMake(trailingX - badgeW, iconRowY, badgeW, 14.5);
    _aqiDotView.frame = CGRectMake(0.0, 4.25, 6.0, 6.0);
    _aqiDotView.layer.shadowPath =
        [UIBezierPath bezierPathWithOvalInRect:_aqiDotView.bounds].CGPath;
    _weatherAQILabel.frame = CGRectMake(10.0, 0.0, aqiW, 14.5);

    // ---- 趋势行 ----
    BOOL trendHidden = (_weatherTrendLabel.text.length == 0);
    _weatherTrendLabel.hidden = trendHidden;

    CGFloat trendBase = iconRowY + iconFrame.size.width;
    CGFloat nextY;
    if (trendHidden) {
        _weatherTrendLabel.frame = CGRectZero;
        nextY = trendBase + 7.0;
    } else {
        CGFloat trendY = trendBase + 4.0;
        _weatherTrendLabel.frame = CGRectMake(kDIBubbleInsetX, trendY, width, 13.5);
        nextY = trendY + 13.5 + 6.0;
    }

    _forecastSeparator.frame = CGRectMake(kDIBubbleInsetX, nextY, width, 0.5);

    // ---- 3 天预报 ----
    NSUInteger dayCount = MIN(self.dailyForecasts.count, (NSUInteger)3);

    double rangeMin = 1000.0;
    double rangeMax = -1000.0;
    for (NSUInteger i = 0; i < dayCount; i++) {
        DIDailyForecast *forecast = self.dailyForecasts[i];
        double low = round(forecast.lowValue);
        double high = round(forecast.highValue);
        if (low < rangeMin) rangeMin = low;
        if (high > rangeMax) rangeMax = high;
    }
    if (dayCount == 0 || rangeMax <= rangeMin) {
        rangeMin = 0.0;
        rangeMax = 1.0;
    }

    CGFloat dayRowY = nextY + 8.0;
    CGFloat highX = width - 26.0;
    CGFloat barW = MAX(8.0, highX - 6.0 - 98.0);
    CGFloat updateY = dayRowY + 51.0 + 8.0 + 3.0;

    _weatherUpdateLabel.frame = CGRectMake(kDIBubbleInsetX, updateY, width, 11.0);

    CGFloat screenScale = [UIScreen mainScreen].scale;
    for (NSUInteger i = 0; i < 3; i++) {
        UILabel *dayLabel = _dayLabels[i];
        UIImageView *dayIcon = _dayIcons[i];
        UILabel *lowLabel = _dayLowLabels[i];
        UILabel *highLabel = _dayHighLabels[i];
        DIDailyBarView *bar = _dayBars[i];

        BOOL hidden = (i >= dayCount);
        dayLabel.hidden = hidden;
        dayIcon.hidden = hidden;
        lowLabel.hidden = hidden;
        highLabel.hidden = hidden;
        bar.hidden = hidden;

        if (hidden) {
            dayLabel.frame = CGRectZero;
            dayIcon.frame = CGRectZero;
            lowLabel.frame = CGRectZero;
            highLabel.frame = CGRectZero;
            bar.frame = CGRectZero;
            continue;
        }

        CGFloat rowTop = dayRowY + i * 21.0;

        dayLabel.frame = CGRectMake(kDIBubbleInsetX, rowTop, 30.0, 17.0);
        dayIcon.frame = CGRectInset(CGRectMake(47.0, rowTop - 0.5, 18.0, 18.0), -4.0, -4.0);
        lowLabel.frame = CGRectMake(70.0, rowTop, 22.0, 17.0);
        highLabel.frame = CGRectMake(highX, rowTop, 26.0, 17.0);

        CGFloat barX = round(98.0 * screenScale) / screenScale;
        CGFloat barY = round((rowTop + 6.5) * screenScale) / screenScale;
        CGFloat barWidth = round(barW * screenScale) / screenScale;
        bar.frame = CGRectMake(barX, barY, barWidth, 4.0);

        DIDailyForecast *forecast = self.dailyForecasts[i];
        double low = round(forecast.lowValue);
        double high = round(forecast.highValue);

        [bar applyLow:low high:high rangeMin:rangeMin rangeMax:rangeMax
             lowColor:DITemperatureColor(low) highColor:DITemperatureColor(high)];
    }
}

@end
