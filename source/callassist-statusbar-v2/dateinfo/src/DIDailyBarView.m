//
//  DIDailyBarView.m
//  由 DateInfo.dylib 反编译重建
//
//  预报里那根温度条：底下一层阴影图，上面一层左右渐变的色条。
//

#import "DIDailyBarView.h"

// 生成一条圆角胶囊的阴影图（浅色/深色两套）
static UIImage *DIMakeShadowImage(CGFloat w, CGFloat h, BOOL dark)
{
    if (w <= 0.0 || h <= 0.0) {
        return nil;
    }
    CGFloat radius = h * 0.5;
    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, w, h)
                                                       cornerRadius:radius];
        UIColor *fill = dark ? [UIColor colorWithWhite:1.0 alpha:0.12]
                             : [UIColor colorWithWhite:0.0 alpha:0.08];
        [fill setFill];
        [path fill];
    }];
}

@implementation DIDailyBarView

@synthesize shadowView = _shadowView;
@synthesize gradient = _gradient;
@synthesize shadowDark = _shadowDark;

#pragma mark - initWithFrame:
- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.clipsToBounds = NO;
        self.layer.cornerRadius = 2.0;

        _shadowView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _shadowView.userInteractionEnabled = NO;
        [self addSubview:_shadowView];

        _gradient = [CAGradientLayer layer];
        _gradient.contentsScale = [UIScreen mainScreen].scale;
        _gradient.cornerRadius = 2.0;
        _gradient.startPoint = CGPointMake(0.0, 0.5);
        _gradient.endPoint = CGPointMake(1.0, 0.5);
        [self.layer addSublayer:_gradient];
    }
    return self;
}

#pragma mark - layoutSubviews
- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    if (CGRectGetWidth(bounds) <= 0.0 || CGRectGetHeight(bounds) <= 0.0) {
        self.shadowView.image = nil;
        return;
    }
    self.shadowView.frame = CGRectInset(bounds, -4.0, -4.0);
    self.shadowView.image = DIMakeShadowImage(CGRectGetWidth(bounds),
                                              CGRectGetHeight(bounds),
                                              self.shadowDark);
}

#pragma mark - updateShadowForDark:
- (void)updateShadowForDark:(BOOL)dark
{
    self.shadowDark = dark;
    CGRect bounds = self.bounds;
    if (CGRectGetWidth(bounds) <= 0.0 || CGRectGetHeight(bounds) <= 0.0) {
        return;
    }
    self.shadowView.image = DIMakeShadowImage(CGRectGetWidth(bounds),
                                              CGRectGetHeight(bounds), dark);
}

#pragma mark - applyLow:high:rangeMin:rangeMax:lowColor:highColor:
- (void)applyLow:(double)low high:(double)high rangeMin:(double)rangeMin rangeMax:(double)rangeMax
        lowColor:(UIColor *)lowColor highColor:(UIColor *)highColor
{
    self.gradient.colors = @[(id)lowColor.CGColor, (id)highColor.CGColor];

    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    if (w <= 0.0 || h <= 0.0) {
        return;
    }
    CGFloat span = rangeMax - rangeMin;
    if (span <= 0.0) {
        self.gradient.frame = self.bounds;
        return;
    }
    CGFloat ratioLow = (low - rangeMin) / span;
    CGFloat ratioHigh = (high - rangeMin) / span;
    ratioLow = fmax(0.0, fmin(ratioLow, 1.0));
    ratioHigh = fmax(0.0, fmin(ratioHigh, 1.0));
    CGFloat end = fmax(ratioLow, ratioHigh);
    self.gradient.frame = CGRectMake(ratioLow * w, 0.0, (end - ratioLow) * w, h);
}

@end
