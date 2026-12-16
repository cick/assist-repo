//
//  DIOverlayWindow.m
//  由 DateInfo.dylib 反编译重建
//
//  这是一个铺满全屏的透明 UIWindow，挂一个 DIOverlayRootView 作为根视图，
//  再把气泡（DIBubbleView）塞进根视图里，用来在 SpringBoard 上悬浮显示。
//

#import "DIOverlayWindow.h"
#import "DIOverlayRootView.h"
#import "DIBubbleView.h"
#import "DIGeometry.h"

// 方向换算在 DIGeometry.m（DIOverlayWindow 与 DIClockTapTarget 共用）

@implementation DIOverlayWindow

@synthesize onLayout = _onLayout;
@synthesize passThroughOutsideBubble = _passThroughOutsideBubble;
@synthesize onTapOutside = _onTapOutside;
@synthesize bubbleView = _bubbleView;
@synthesize targetOrientation = _targetOrientation;

#pragma mark - di_commonInit
- (void)di_commonInit
{
    if (_rootView) {
        return;
    }
    self.targetOrientation = 1;
    self.backgroundColor = [UIColor clearColor];
    self.opaque = NO;
    self.hidden = NO;
    self.userInteractionEnabled = YES;

    _rootView = [[DIOverlayRootView alloc] initWithFrame:self.bounds];
    _rootView.autoresizingMask = UIViewAutoresizingNone;
    _rootView.backgroundColor = [UIColor clearColor];
    _rootView.opaque = NO;
    _rootView.overlay = self;
    [self addSubview:_rootView];
}

#pragma mark - initWithFrame:
- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        [self di_commonInit];
    }
    return self;
}

#pragma mark - initWithWindowScene:
- (instancetype)initWithWindowScene:(UIWindowScene *)scene
{
    self = [super initWithWindowScene:scene];
    if (self) {
        CGRect r = scene.coordinateSpace.bounds;
        if (CGRectIsEmpty(r)) {
            r = [UIScreen mainScreen].bounds;
        }
        if (!CGRectEqualToRect(self.frame, r)) {
            self.frame = r;
        }
        [self di_commonInit];
    }
    return self;
}

#pragma mark - screenBounds
- (CGRect)screenBounds
{
    CGRect r = self.windowScene.coordinateSpace.bounds;
    if (CGRectIsEmpty(r)) {
        r = [UIScreen mainScreen].bounds;
    }
    return r;
}

#pragma mark - configureForTargetOrientation:orientedFrame:
- (void)configureForTargetOrientation:(long long)orientation orientedFrame:(CGRect)frame
{
    self.targetOrientation = orientation;

    UIScreen *screen = self.screen ?: [UIScreen mainScreen];
    CGSize screenSize = screen.fixedCoordinateSpace.bounds.size;
    if (frame.size.width <= 0.0 || frame.size.height <= 0.0) {
        screenSize = self.screenBounds.size;
    }

    NSInteger current = DIOrientationOfView(self);
    // 先把「目标方向的 rect」折算到屏幕固定坐标系，再折算回「当前方向的坐标」
    CGRect fixed = DIRectFromOrientedToFixed(frame, screenSize.width, screenSize.height, orientation);
    CGRect target = DIRectFromFixedToOriented(fixed, screenSize.width, screenSize.height, current);

    if (!CGRectIsEmpty(target) && !CGRectEqualToRect(self.frame, target)) {
        self.frame = target;
    }

    // 目标方向与当前方向不一致时，给根视图加一个旋转
    CGFloat targetAngle = DIRotationAngleForOrientation(orientation);
    CGFloat currentAngle = DIRotationAngleForOrientation(current);
    CGAffineTransform t = CGAffineTransformIdentity;
    if (fabs(targetAngle - currentAngle) >= 0.01) {
        t = CGAffineTransformMakeRotation(targetAngle - currentAngle);
    }
    if (!CGAffineTransformEqualToTransform(_rootView.transform, t)) {
        _rootView.transform = t;
    }
    CGRect bounds = CGRectMake(0, 0, frame.size.width, frame.size.height);
    if (!CGRectEqualToRect(_rootView.bounds, bounds)) {
        _rootView.bounds = bounds;
    }
    CGPoint center = CGPointMake(CGRectGetWidth(self.bounds) * 0.5,
                                 CGRectGetHeight(self.bounds) * 0.5);
    if (!CGPointEqualToPoint(_rootView.center, center)) {
        _rootView.center = center;
    }
}

#pragma mark - pointInside:withEvent:
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event
{
    if (!self.passThroughOutsideBubble) {
        return [super pointInside:point withEvent:event];
    }
    DIBubbleView *bubble = (DIBubbleView *)self.bubbleView;
    if (!bubble || bubble.hidden || bubble.alpha <= 0.01) {
        return NO;
    }
    CGPoint p = [self convertPoint:point toView:bubble];
    return [bubble pointInside:p withEvent:event];
}

#pragma mark - presentBubble:
- (void)presentBubble:(UIView *)bubble
{
    self.bubbleView = bubble;
    [_rootView addSubview:bubble];
}

@end
