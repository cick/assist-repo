//
//  QKMBubble.m — 取件快码 Assit / Author: AssitDev
//  SpringBoard 悬浮入口，两种形态二选一：
//   ① 悬浮球：58×58 圆形，带待取角标、可拖动、点一下展开面板。
//   ② 侧栏小蓝条（3.4.0）：9×132 的渐变竖线，贴边吸附，不显示件数、不写字；
//      点一下展开面板，上下拖动改位置、左右拖过中线自动换边，位置与配色都存本机。
//

#import "QKMBubble.h"
#import "QKMConfig.h"
#import "QKMOverlay.h"
#import "QKMPanel.h"
#import "QKMStore.h"
#import "QKMVisual.h"

#pragma mark - 悬浮球

@interface QKMBubbleView : UIView
@property (nonatomic, strong) UILabel *badge;
@end

@implementation QKMBubbleView {
    CGPoint _dragStart;
    CGPoint _centerStart;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.28;
        self.layer.shadowRadius = 10;
        self.layer.shadowOffset = CGSizeMake(0, 3);

        UIView *bg = [[UIView alloc] initWithFrame:self.bounds];
        bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        CAGradientLayer *g = [CAGradientLayer layer];
        g.frame = bg.bounds;
        g.colors = @[(id)[UIColor colorWithRed:0.36 green:0.80 blue:0.70 alpha:1.0].CGColor,
                     (id)[UIColor colorWithRed:0.16 green:0.60 blue:0.54 alpha:1.0].CGColor];
        g.cornerRadius = self.bounds.size.width / 2.0;
        [bg.layer addSublayer:g];
        [self addSubview:bg];

        UILabel *glyph = [[UILabel alloc] initWithFrame:CGRectMake(0, 7, self.bounds.size.width, 26)];
        glyph.text = @"码";
        glyph.textColor = [UIColor whiteColor];
        glyph.font = [UIFont boldSystemFontOfSize:21];
        glyph.textAlignment = NSTextAlignmentCenter;
        [self addSubview:glyph];
        UILabel *cap = [[UILabel alloc] initWithFrame:CGRectMake(0, 31, self.bounds.size.width, 13)];
        cap.text = @"取件";
        cap.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.9];
        cap.font = [UIFont systemFontOfSize:10];
        cap.textAlignment = NSTextAlignmentCenter;
        [self addSubview:cap];

        _badge = [[UILabel alloc] initWithFrame:CGRectMake(self.bounds.size.width - 22, -3, 24, 24)];
        _badge.backgroundColor = [UIColor colorWithRed:0.91 green:0.27 blue:0.24 alpha:1.0];
        _badge.textColor = [UIColor whiteColor];
        _badge.font = [UIFont boldSystemFontOfSize:12];
        _badge.textAlignment = NSTextAlignmentCenter;
        _badge.layer.cornerRadius = 12;
        _badge.clipsToBounds = YES;
        _badge.layer.borderColor = [UIColor whiteColor].CGColor;
        _badge.layer.borderWidth = 1.5;
        _badge.hidden = YES;
        [self addSubview:_badge];

        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)]];
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)]];
    }
    return self;
}

- (void)tapped { [[QKMPanel shared] toggle]; }

- (void)panned:(UIPanGestureRecognizer *)g {
    UIWindow *w = self.window;
    if (!w) return;
    if (g.state == UIGestureRecognizerStateBegan) {
        _dragStart = [g locationInView:w];
        _centerStart = self.center;
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGPoint p = [g locationInView:w];
        self.center = CGPointMake(_centerStart.x + p.x - _dragStart.x,
                                  _centerStart.y + p.y - _dragStart.y);
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        CGFloat W = CGRectGetWidth(w.bounds), H = CGRectGetHeight(w.bounds);
        CGFloat r = CGRectGetWidth(self.bounds) / 2.0;
        CGFloat x = (self.center.x < W / 2.0) ? r + 6 : W - r - 6;
        CGFloat y = MIN(MAX(self.center.y, r + 60), H - r - 60);
        [UIView animateWithDuration:0.25 animations:^{ self.center = CGPointMake(x, y); }];
    }
}

@end

#pragma mark - 侧栏小蓝条

// 一根 9×132 的小渐变竖线。默认贴边吸附；按住可以拖到屏幕任意位置，
// 松手时离边栏足够近就自动吸附回去，停在中间就留在原地（位置存本机）。
// 双击可以一键归位到边栏。
static const CGFloat kQKMDockW = 9;
static const CGFloat kQKMDockH = 132;
static const CGFloat kQKMDockInset = 2;
static const CGFloat kQKMDockSnap = 52;   // 松手时离边不到这个距离就吸附

@interface QKMDockView : UIView
- (void)applyNeon;
- (void)layoutDock;
@end

@implementation QKMDockView {
    CAGradientLayer *_core;
    CAGradientLayer *_shine;
    CGPoint _dragStart;
    CGPoint _centerStart;
    BOOL _dragging;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];

        UIView *bar = [[UIView alloc] initWithFrame:self.bounds];
        bar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        bar.layer.cornerRadius = kQKMDockW / 2.0;
        bar.clipsToBounds = YES;
        bar.userInteractionEnabled = NO;
        [self addSubview:bar];

        _core = [CAGradientLayer layer];
        _core.frame = bar.bounds;
        _core.startPoint = CGPointMake(0.5, 0);
        _core.endPoint = CGPointMake(0.5, 1);
        _core.cornerRadius = kQKMDockW / 2.0;
        [bar.layer addSublayer:_core];

        // 靠边一条 1.5pt 竖高光：像灯管表面的一道反光
        _shine = [CAGradientLayer layer];
        _shine.frame = CGRectMake(1.6, 7, 1.5, kQKMDockH - 14);
        _shine.startPoint = CGPointMake(0.5, 0);
        _shine.endPoint = CGPointMake(0.5, 1);
        _shine.cornerRadius = 0.75;
        [bar.layer addSublayer:_shine];

        self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds
            cornerRadius:kQKMDockW / 2.0].CGPath;

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)];
        [self addGestureRecognizer:tap];

        UITapGestureRecognizer *dbl = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTapped)];
        dbl.numberOfTapsRequired = 2;
        [tap requireGestureRecognizerToFail:dbl];
        [self addGestureRecognizer:dbl];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
        pan.minimumNumberOfTouches = 1;
        [self addGestureRecognizer:pan];

        [self applyNeon];
    }
    return self;
}

/// 视觉只有 9pt 宽，触摸范围左右各放宽 11pt，贴边也能点中
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -11, -6), point);
}

- (void)applyNeon {
    UIColor *neon = [QKMGlass neonAt:[QKMConfig dockNeon]];
    _core.colors = @[(id)[QKMTheme lighter:neon amount:0.58].CGColor,
                     (id)[QKMTheme lighter:neon amount:0.20].CGColor,
                     (id)neon.CGColor,
                     (id)[QKMTheme darker:neon amount:0.32].CGColor];
    _core.locations = @[@0.0, @0.34, @0.74, @1.0];
    _shine.colors = @[(id)[[UIColor whiteColor] colorWithAlphaComponent:0.85].CGColor,
                      (id)[[UIColor whiteColor] colorWithAlphaComponent:0.08].CGColor];
    self.layer.shadowColor = neon.CGColor;
    self.layer.shadowOpacity = 0.70;
    self.layer.shadowRadius = 9;
    self.layer.shadowOffset = CGSizeZero;
}

- (void)tapped { [[QKMPanel shared] toggle]; }

/// 双击：回到边栏（自由摆放后想归位，双击一下就行）
- (void)doubleTapped {
    UIWindow *w = self.window;
    if (!w) return;
    [QKMConfig setDockFree:NO];
    [self layoutDock];
    [QKMConfig postPrefsChanged];
}

/// 捏住时把竖条横向放宽一点，给手指一点反馈，松手缩回去
- (void)setGrabbed:(BOOL)on {
    [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.transform = on ? CGAffineTransformMakeScale(2.6, 1.0) : CGAffineTransformIdentity;
        self.layer.shadowOpacity = on ? 0.95 : 0.70;
        self.layer.shadowRadius = on ? 16 : 9;
    } completion:nil];
}

- (void)panned:(UIPanGestureRecognizer *)g {
    UIWindow *w = self.window;
    if (!w) return;
    CGFloat W = CGRectGetWidth(w.bounds), H = CGRectGetHeight(w.bounds);
    CGFloat halfW = kQKMDockW / 2.0, halfH = kQKMDockH / 2.0;
    CGFloat minY = halfH + 24, maxY = H - halfH - 24;

    if (g.state == UIGestureRecognizerStateBegan) {
        _dragStart = [g locationInView:w];
        _centerStart = self.center;
        _dragging = YES;
        [self setGrabbed:YES];
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGPoint p = [g locationInView:w];
        CGFloat cx = _centerStart.x + p.x - _dragStart.x;
        CGFloat cy = _centerStart.y + p.y - _dragStart.y;
        cx = MIN(MAX(cx, halfW), W - halfW);
        cy = MIN(MAX(cy, minY), maxY);
        self.center = CGPointMake(cx, cy);
    } else if (g.state == UIGestureRecognizerStateEnded ||
               g.state == UIGestureRecognizerStateCancelled) {
        if (!_dragging) return;
        _dragging = NO;
        [self setGrabbed:NO];

        CGFloat x = self.center.x, y = self.center.y;
        NSInteger side = (x < W / 2.0) ? 0 : 1;
        CGFloat edgeDist = (side == 0) ? x : (W - x);
        BOOL snap = (edgeDist <= kQKMDockSnap);

        CGFloat tx = snap ? [self xForSide:side width:W] : x;
        CGFloat ty = MIN(MAX(y, minY), maxY);

        [QKMConfig setDockFree:!snap];
        [QKMConfig setDockSide:side];
        [QKMConfig setDockX:tx / MAX(W, 1)];
        [QKMConfig setDockY:ty / MAX(H, 1)];

        [UIView animateWithDuration:0.26 delay:0 usingSpringWithDamping:0.78
             initialSpringVelocity:0.3 options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ self.center = CGPointMake(tx, ty); } completion:nil];
        [QKMConfig postPrefsChanged];
    }
}

- (CGFloat)xForSide:(NSInteger)side width:(CGFloat)W {
    return (side == 0) ? kQKMDockInset + kQKMDockW / 2.0 : W - kQKMDockInset - kQKMDockW / 2.0;
}

/// 从偏好里恢复位置：贴边 or 自由摆放
- (void)layoutDock {
    UIWindow *w = self.window;
    if (!w) return;
    CGFloat W = CGRectGetWidth(w.bounds), H = CGRectGetHeight(w.bounds);
    CGFloat halfW = kQKMDockW / 2.0, halfH = kQKMDockH / 2.0;
    CGFloat y = MIN(MAX([QKMConfig dockY] * H, halfH + 24), H - halfH - 24);
    CGFloat x;
    if ([QKMConfig dockFree]) {
        x = MIN(MAX([QKMConfig dockX] * W, halfW), W - halfW);
    } else {
        x = [self xForSide:[QKMConfig dockSide] width:W];
    }
    self.center = CGPointMake(x, y);
    [self applyNeon];
}

@end

#pragma mark - 管理器

@implementation QKMBubble {
    QKMBubbleView *_view;
    QKMDockView *_dock;
}

+ (instancetype)shared {
    static QKMBubble *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (void)mount {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[QKMOverlay shared] startMonitoring];
        [[QKMOverlay shared] mount];
        if (!self->_view) {
            self->_view = [[QKMBubbleView alloc] initWithFrame:CGRectMake(0, 0, 58, 58)];
            UIWindow *w = [[QKMOverlay shared] window];
            CGFloat W = w ? CGRectGetWidth(w.bounds) : CGRectGetWidth([UIScreen mainScreen].bounds);
            CGFloat H = w ? CGRectGetHeight(w.bounds) : CGRectGetHeight([UIScreen mainScreen].bounds);
            self->_view.center = CGPointMake(W - 38, H * 0.42);
        }
        [[QKMOverlay shared] attach:self->_view];
        [self refresh];
        [QKMConfig writeStatus:[NSString stringWithFormat:@"悬浮球已挂载 · frame=%@ · hidden=%d",
            NSStringFromCGRect(self->_view.frame), self->_view.hidden]];
    });
}

- (void)layoutDock {
    // 位置由竖条自己算（贴边吸附 or 自由摆放都在 QKMDockView 里）
    if (_dock) [_dock layoutDock];
}

- (void)refresh {
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL master = [QKMConfig masterEnabled];
        BOOL want = master && [QKMConfig bubbleEnabled];
        BOOL dockMode = [QKMConfig dockEnabled];

        NSUInteger n = [[QKMStore shared] pendingCount];

        if (!self->_view) return;
        self->_view.hidden = !(want && !dockMode);
        self->_view.alpha = [QKMConfig bubbleOpacity];
        self->_view.badge.hidden = (n == 0);
        self->_view.badge.text = n > 99 ? @"99+" : [NSString stringWithFormat:@"%lu", (unsigned long)n];

        if (want && dockMode) {
            if (!self->_dock) self->_dock = [[QKMDockView alloc] initWithFrame:CGRectMake(0, 0, kQKMDockW, kQKMDockH)];
            UIWindow *w = [[QKMOverlay shared] window];
            if (w && self->_dock.superview != w) {
                [w addSubview:self->_dock];
            }
            [self layoutDock];
            self->_dock.hidden = NO;
            // 3.5.6：竖条有自己的透明度，跟悬浮球的分开调
            self->_dock.alpha = [QKMConfig dockOpacity];
            [[QKMOverlay shared] bringToFront:self->_dock];
        } else {
            self->_dock.hidden = YES;
        }

        [[QKMOverlay shared] bringToFront:self->_view];
    });
}

- (void)setEnabled:(BOOL)on {
    [QKMConfig setBubbleEnabled:on];
    [self refresh];
}

@end
