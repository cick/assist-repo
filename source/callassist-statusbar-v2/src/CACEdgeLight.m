//
//  CACEdgeLight.m
//  上岛来电 —— 来电流光 / 边缘灯效（0.9.373 / 0.9.374 / 0.9.375）
//
//  0.9.375：修复真机上边缘光效把整张卡片冲成一片纯色的问题 ——
//    CA 的 shadowPath 会把整条描边路径「填实」后再模糊；之前把圆角矩形中心线设为
//    shadowPath，在真机上等于在整张卡片内部盖了一层灯光色（呼吸 / 扩散 / 彩虹都会中招），
//    而离屏 renderInContext 截图不走这套逻辑，所以看不出来。
//    现在所有「柔光 / 外晕 / 外溢光环」都改为 CoreGraphics 预渲染位图，并用奇偶裁剪
//    只保留卡片圆角矩形之外的区域；卡片内部永远干净（文字 / 按钮不受影响），
//    真机与离屏截图表现一致。核心描边仍用普通 CAShapeLayer（无阴影）。
//

#import "CACEdgeLight.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

NSString *const CACEdgeDefaultColorHex = @"#33C6FF";

static NSString *CACEdgeHex6(NSString *_Nullable hex, NSString *_Nullable fallback) {
    if (![hex isKindOfClass:[NSString class]]) return fallback;
    NSString *s = [hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (s.length == 8) s = [s substringFromIndex:2];   // AARRGGBB → RRGGBB
    if (s.length != 6) return fallback;
    NSCharacterSet *bad = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    if ([s rangeOfCharacterFromSet:bad].location != NSNotFound) return fallback;
    return [@"#" stringByAppendingString:s.uppercaseString];
}

NSString *CACEdgeModeTitle(NSInteger mode, BOOL english) {
    switch (mode) {
        case CACEdgeModeComet:   return english ? @"Comet"   : @"跑马";
        case CACEdgeModeBreath:  return english ? @"Breath"  : @"呼吸";
        case CACEdgeModeSpread:  return english ? @"Spread"  : @"扩散";
        case CACEdgeModeDouble:  return english ? @"Double"  : @"双向流光";
        case CACEdgeModeRainbow: return english ? @"Rainbow" : @"彩虹";
        default:                 return english ? @"Off"     : @"关闭";
    }
}

UIColor *CACEdgeColorFromHex(NSString *_Nullable hex, UIColor *_Nullable fallback) {
    NSString *s = CACEdgeHex6(hex, nil);
    if (!s.length) return fallback ?: [UIColor colorWithRed:0.20 green:0.78 blue:1.0 alpha:1.0];
    unsigned int v = 0;
    [[NSScanner scannerWithString:[s substringFromIndex:1]] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >>  8) & 0xFF) / 255.0
                            blue:( v        & 0xFF) / 255.0
                           alpha:1.0];
}

NSString *CACEdgeHexFromColor(UIColor *color) {
    if (!color) return CACEdgeDefaultColorHex;
    CGFloat r = 0.33, g = 0.78, b = 1.0, a = 1.0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return CACEdgeDefaultColorHex;
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (unsigned)lround(MAX(0.0, MIN(1.0, r)) * 255.0),
            (unsigned)lround(MAX(0.0, MIN(1.0, g)) * 255.0),
            (unsigned)lround(MAX(0.0, MIN(1.0, b)) * 255.0)];
}

static UIColor *CACEdgeMixWhite(UIColor *c, CGFloat t) {
    CGFloat r = 0.2, g = 0.78, b = 1.0, a = 1.0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) return c ?: [UIColor whiteColor];
    return [UIColor colorWithRed:r + (1.0 - r) * t
                           green:g + (1.0 - g) * t
                            blue:b + (1.0 - b) * t
                           alpha:a];
}

static const CGFloat kCACEdgeImageScale = 2.0;

@implementation CACEdgeLightView {
    CGSize _builtSize;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        _mode = CACEdgeModeOff;
        _color = CACEdgeColorFromHex(CACEdgeDefaultColorHex, nil);
        _speed = 1.0;
        _lineWidth = 3.0;
        _intensity = 0.85;
        _cornerRadius = 28.0;
    }
    return self;
}

- (void)configureMode:(NSInteger)mode
                 color:(UIColor *)color
                 speed:(CGFloat)speed
             lineWidth:(CGFloat)lineWidth
             intensity:(CGFloat)intensity
          cornerRadius:(CGFloat)cornerRadius {
    if (mode < CACEdgeModeOff) mode = CACEdgeModeOff;
    if (mode > CACEdgeModeRainbow) mode = CACEdgeModeRainbow;
    self.mode = mode;
    self.color = color ?: CACEdgeColorFromHex(CACEdgeDefaultColorHex, nil);
    self.speed = MAX(0.3, MIN(3.0, speed));
    self.lineWidth = MAX(1.0, MIN(10.0, lineWidth));
    self.intensity = MAX(0.05, MIN(1.0, intensity));
    self.cornerRadius = MAX(4.0, cornerRadius);
    [self rebuild];
}

- (void)stopLight {
    for (CALayer *l in [self.layer.sublayers copy]) [l removeFromSuperlayer];
    self.mode = CACEdgeModeOff;
    _builtSize = CGSizeZero;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGSizeEqualToSize(_builtSize, self.bounds.size)) [self rebuild];
}

#pragma mark - 路径与描边

/// 以卡片边框为基准外扩/内缩的同心圆角矩形（outset>0 向外扩，<0 向内缩）
- (UIBezierPath *)roundedPathWithOutset:(CGFloat)outset {
    CGRect r = CGRectInset(self.bounds, -outset, -outset);
    CGFloat rad = MAX(2.0, self.cornerRadius + outset);
    return [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:rad];
}

/// 普通描边层（绝不使用 CALayer 阴影：shadowPath 会在真机上填实整条路径，把卡片内部染成一片）
- (CAShapeLayer *)strokeLayer:(CGPathRef)path
                        color:(UIColor *)color
                        width:(CGFloat)width
                        alpha:(CGFloat)alpha {
    CAShapeLayer *l = [CAShapeLayer layer];
    l.frame = self.bounds;
    l.path = path;
    l.fillColor = [UIColor clearColor].CGColor;
    l.strokeColor = [color colorWithAlphaComponent:alpha].CGColor;
    l.lineWidth = width;
    l.lineCap = kCALineCapRound;
    l.lineJoin = kCALineJoinRound;
    l.masksToBounds = NO;
    return l;
}

#pragma mark - 预渲染外溢位图（只画在卡片圆角矩形之外）

- (CGFloat)outerImageMarginForWidth:(CGFloat)width blur:(CGFloat)blur {
    return blur * 2.0 + width + 10.0;
}

/// 预渲染一张「只保留卡片外轮廓之外」的柔光/光环位图。
/// 用 CoreGraphics 的阴影模糊绘制描边，并在绘制前用奇偶裁剪挖掉整张卡片内部 ——
/// 这样无论真机合成还是离屏 renderInContext，卡片内部都不会被染到任何光色。
- (UIImage *)outerImageForPath:(UIBezierPath *)path
                         width:(CGFloat)width
                         color:(UIColor *)color
                         alpha:(CGFloat)alpha
                          blur:(CGFloat)blur
                        margin:(CGFloat *)outMargin {
    CGSize bsz = self.bounds.size;
    if (bsz.width < 8.0 || bsz.height < 8.0) return nil;
    CGFloat margin = [self outerImageMarginForWidth:width blur:blur];
    if (outMargin) *outMargin = margin;
    CGSize sz = CGSizeMake(bsz.width + margin * 2.0, bsz.height + margin * 2.0);

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    fmt.scale = kCACEdgeImageScale;
    UIGraphicsImageRenderer *ren = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];
    return [ren imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextSaveGState(c);
        CGContextTranslateCTM(c, margin, margin);

        // 奇偶裁剪：大矩形 − 卡片圆角矩形 = 只留下卡片外侧
        CGRect big = CGRectInset(self.bounds, -(margin + 80.0), -(margin + 80.0));
        UIBezierPath *cardShape = [UIBezierPath bezierPathWithRoundedRect:self.bounds
                                                             cornerRadius:self.cornerRadius];
        CGContextAddRect(c, big);
        CGContextAddPath(c, cardShape.CGPath);
        CGContextEOClip(c);

        if (blur > 0.2) {
            CGContextSetShadowWithColor(c, CGSizeZero, blur, color.CGColor);
        }
        CGContextSetStrokeColorWithColor(c, [color colorWithAlphaComponent:alpha].CGColor);
        CGContextSetLineWidth(c, width);
        CGContextSetLineCap(c, kCGLineCapRound);
        CGContextSetLineJoin(c, kCGLineJoinRound);
        CGContextAddPath(c, path.CGPath);
        CGContextStrokePath(c);

        CGContextRestoreGState(c);
    }];
}

/// 用预渲染位图建一层（frame 比卡片四周各大 margin，图片是 2x 位图）
- (CALayer *)layerWithOuterImage:(UIImage *)img margin:(CGFloat)margin initialAlpha:(CGFloat)alpha {
    if (!img || margin <= 0.0) return nil;
    CALayer *l = [CALayer layer];
    l.frame = CGRectInset(self.bounds, -margin, -margin);
    l.contents = (__bridge id)img.CGImage;
    l.contentsScale = kCACEdgeImageScale;
    l.contentsGravity = kCAGravityResize;
    l.masksToBounds = NO;
    l.opacity = (float)alpha;
    [self.layer addSublayer:l];
    return l;
}

/// 便捷方法：直接加一层「只在外侧」的柔光/光环
- (CALayer *)addOuterLayerForPath:(UIBezierPath *)path
                            width:(CGFloat)width
                            color:(UIColor *)color
                            alpha:(CGFloat)alpha
                             blur:(CGFloat)blur
                     initialAlpha:(CGFloat)initialAlpha {
    CGFloat margin = 0;
    UIImage *img = [self outerImageForPath:path width:width color:color alpha:alpha blur:blur margin:&margin];
    return [self layerWithOuterImage:img margin:margin initialAlpha:initialAlpha];
}

#pragma mark - 流光（跑马 / 双向）

/// 单条虚线光带（无 CALayer 阴影，靠同相位的宽淡层伪造柔和光晕）
- (void)addDashOnPath:(CGPathRef)path
            perimeter:(CGFloat)per
                color:(UIColor *)color
                width:(CGFloat)width
                alpha:(CGFloat)alpha
                 dash:(CGFloat)dashLen
                phase:(CGFloat)phase
                  dir:(CGFloat)dir
             duration:(NSTimeInterval)dur {
    if (per < 30.0) return;
    if (dashLen < 6.0) dashLen = 6.0;
    if (dashLen > per * 0.9) dashLen = per * 0.9;
    CAShapeLayer *l = [self strokeLayer:path color:color width:width alpha:alpha];
    l.lineDashPattern = @[ @(dashLen), @(MAX(1.0, per - dashLen)) ];
    l.lineDashPhase = phase;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"lineDashPhase"];
    a.fromValue = @(phase);
    a.toValue   = @(phase - dir * per);
    a.duration  = dur;
    a.repeatCount = HUGE_VALF;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    [l addAnimation:a forKey:@"edge.flow"];
    [self.layer addSublayer:l];
}

/// 加一条沿轮廓流动的虚线光带（头 + 尾，各带一层宽而淡的光晕层）
- (void)addFlowOnPath:(CGPathRef)path
            perimeter:(CGFloat)per
                color:(UIColor *)color
                width:(CGFloat)lw
            intensity:(CGFloat)intensity
               phase0:(CGFloat)phase0
                  dir:(CGFloat)dir
             headFrac:(CGFloat)hf
             tailFrac:(CGFloat)tf
             duration:(NSTimeInterval)dur {
    if (per < 30.0) return;
    CGFloat headLen = MAX(10.0, per * hf);
    CGFloat tailLen = MAX(12.0, per * tf);
    if (headLen + tailLen > per * 0.9) tailLen = MAX(10.0, per * 0.9 - headLen);
    CGFloat glowA = MAX(0.08, MIN(1.0, intensity));

    // 尾：宽光晕层（很淡）+ 核心层
    [self addDashOnPath:path perimeter:per color:color width:lw * 3.4 alpha:0.15 * glowA
                   dash:tailLen phase:phase0 + dir * tailLen dir:dir duration:dur];
    [self addDashOnPath:path perimeter:per color:color width:lw * 1.55 alpha:0.40
                   dash:tailLen phase:phase0 + dir * tailLen dir:dir duration:dur];

    // 头：宽光晕层 + 亮核心
    UIColor *headColor = CACEdgeMixWhite(color, 0.28);
    [self addDashOnPath:path perimeter:per color:headColor width:lw * 2.8 alpha:0.22 * glowA
                   dash:headLen phase:phase0 dir:dir duration:dur];
    [self addDashOnPath:path perimeter:per color:headColor width:lw alpha:1.0
                   dash:headLen phase:phase0 dir:dir duration:dur];
}

#pragma mark - 虹彩层（彩虹模式）

/// 由「锥形七色渐变 + 轮廓描边蒙版」组成的一层虹彩环；coverage 为环向外超出卡片 bounds 的最大距离
- (CALayer *)rainbowWrapOnPath:(CGPathRef)path
                         width:(CGFloat)width
                         alpha:(CGFloat)alpha
                         speed:(CGFloat)speed
                      coverage:(CGFloat)coverage {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (w < 10.0 || h < 10.0 || width < 0.5) return nil;

    CALayer *wrap = [CALayer layer];
    wrap.frame = self.bounds;
    wrap.backgroundColor = [UIColor clearColor].CGColor;
    wrap.masksToBounds = NO;

    CAGradientLayer *grad = [CAGradientLayer layer];
    if (@available(iOS 12.0, *)) grad.type = kCAGradientLayerConic;
    else grad.type = @"conic";
    grad.startPoint = CGPointMake(0.5, 0.5);
    grad.endPoint = CGPointMake(0.5, 0.0);
    NSArray<NSString *> *hex = @[ @"#FF3B30", @"#FF9500", @"#FFCC00", @"#34C759",
                                  @"#00C7BE", @"#007AFF", @"#AF52DE", @"#FF3B30" ];
    NSMutableArray *cs = [NSMutableArray array];
    for (NSString *hh in hex) {
        UIColor *cc = CACEdgeColorFromHex(hh, [UIColor whiteColor]);
        [cs addObject:(id)cc.CGColor];
    }
    grad.colors = cs;
    CGFloat cov = MAX(0.0, coverage);
    CGFloat diag = hypot(w + 2.0 * cov, h + 2.0 * cov) + 8.0;
    grad.frame = CGRectMake((w - diag) / 2.0, (h - diag) / 2.0, diag, diag);

    CAShapeLayer *ring = [self strokeLayer:path color:[UIColor whiteColor]
                                     width:width alpha:1.0];
    ring.frame = wrap.bounds;
    ring.opacity = (float)MAX(0.0, MIN(1.0, alpha));
    wrap.mask = ring;
    [wrap addSublayer:grad];

    CABasicAnimation *rot = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    rot.fromValue = @(0.0);
    rot.toValue   = @((CGFloat)M_PI * 2.0);
    rot.duration  = 3.2 / speed;
    rot.repeatCount = HUGE_VALF;
    rot.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    [grad addAnimation:rot forKey:@"edge.rainbow.spin"];

    return wrap;
}

#pragma mark - 构建

- (void)rebuild {
    for (CALayer *l in [self.layer.sublayers copy]) [l removeFromSuperlayer];
    _builtSize = self.bounds.size;

    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (w < 20.0 || h < 20.0) return;
    if (self.mode == CACEdgeModeOff) return;

    CGFloat lw = MAX(1.0, self.lineWidth);
    CGFloat inset = lw / 2.0 + 1.0;
    UIBezierPath *bp = [self roundedPathWithOutset:-inset];
    CGPathRef path = bp.CGPath;
    // 卡片实际外轮廓（预渲染外溢位图时描边画在这条线上：外半侧保留 + 阴影向外，内半侧被裁掉）
    UIBezierPath *edgePath = [self roundedPathWithOutset:0.0];

    CGFloat radius = MAX(2.0, self.cornerRadius - inset);
    CGFloat rrW = w - 2.0 * inset, rrH = h - 2.0 * inset;
    if (rrW < 8.0 || rrH < 8.0) return;
    CGFloat pw = rrW - 2.0 * radius;
    CGFloat ph = rrH - 2.0 * radius;
    if (pw < 0.0) pw = 0.0;
    if (ph < 0.0) ph = 0.0;
    CGFloat per = 2.0 * (pw + ph) + 2.0 * (CGFloat)M_PI * radius;
    if (per < 40.0) per = 40.0;

    UIColor *color = self.color ?: CACEdgeColorFromHex(CACEdgeDefaultColorHex, nil);
    CGFloat speed = MAX(0.3, self.speed);
    CGFloat glow = MAX(0.05, self.intensity);

    switch (self.mode) {
        case CACEdgeModeComet: {
            // 跑马 / 彗星：外侧淡淡底光 + 底圈 + 一条头亮尾淡的流光绕圈
            (void)[self addOuterLayerForPath:edgePath width:lw * 1.4 color:color
                                       alpha:0.30 * glow blur:9.0 initialAlpha:1.0];
            CAShapeLayer *base = [self strokeLayer:path color:color width:lw * 0.55 alpha:0.20];
            [self.layer addSublayer:base];
            [self addFlowOnPath:path perimeter:per color:color width:lw intensity:glow
                         phase0:0.0 dir:1.0 headFrac:0.10 tailFrac:0.26
                       duration:2.8 / speed];
            break;
        }
        case CACEdgeModeBreath: {
            // 呼吸：整圈描边明暗/粗细呼吸 + 两层只在外侧的光晕圈一起鼓出，卡片内部不受影响
            NSTimeInterval dur = 1.9 / speed;

            // 外层大光晕（模糊半径 20，只出现在卡片外侧）
            {
                CALayer *far = [self addOuterLayerForPath:edgePath width:lw * 1.8
                                                    color:color alpha:0.95 * glow
                                                     blur:20.0 initialAlpha:0.10];
                if (far) {
                    CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
                    op.fromValue = @(0.10); op.toValue = @(0.95);
                    CABasicAnimation *sc = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
                    sc.fromValue = @(1.0); sc.toValue = @(1.045);
                    CAAnimationGroup *g = [CAAnimationGroup animation];
                    g.animations = @[ op, sc ];
                    g.duration = dur;
                    g.autoreverses = YES;
                    g.repeatCount = HUGE_VALF;
                    g.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
                    [far addAnimation:g forKey:@"edge.breath.far"];
                }
            }
            // 近层光晕（贴着边框外侧的一圈亮晕）
            {
                CALayer *nearL = [self addOuterLayerForPath:edgePath width:lw * 1.1
                                                      color:color alpha:glow
                                                       blur:10.0 initialAlpha:0.22];
                if (nearL) {
                    CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
                    op.fromValue = @(0.22); op.toValue = @(1.0);
                    CABasicAnimation *sc = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
                    sc.fromValue = @(1.0); sc.toValue = @(1.015);
                    CAAnimationGroup *g = [CAAnimationGroup animation];
                    g.animations = @[ op, sc ];
                    g.duration = dur;
                    g.autoreverses = YES;
                    g.repeatCount = HUGE_VALF;
                    g.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
                    [nearL addAnimation:g forKey:@"edge.breath.near"];
                }
            }
            // 主描边：粗细 + 明暗同步呼吸
            {
                CAShapeLayer *line = [self strokeLayer:path color:color width:lw alpha:1.0];
                [self.layer addSublayer:line];
                CABasicAnimation *lwa = [CABasicAnimation animationWithKeyPath:@"lineWidth"];
                lwa.fromValue = @(lw * 0.60); lwa.toValue = @(lw * 1.20);
                CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
                op.fromValue = @(0.50); op.toValue = @(1.0);
                CAAnimationGroup *g = [CAAnimationGroup animation];
                g.animations = @[ lwa, op ];
                g.duration = dur;
                g.autoreverses = YES;
                g.repeatCount = HUGE_VALF;
                g.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
                [line addAnimation:g forKey:@"edge.breath"];
            }
            break;
        }
        case CACEdgeModeSpread: {
            // 扩散：4 圈光环从边框外侧出发，放大到屏幕边缘并淡出（卡片内部不染光）
            CAShapeLayer *base = [self strokeLayer:path color:color width:lw * 0.65 alpha:0.28];
            [self.layer addSublayer:base];
            NSTimeInterval dur = 2.0 / speed;
            NSInteger n = 4;
            CGFloat maxScale = 1.22;
            UIView *host = self.superview;
            if (host && w > 10.0 && host.bounds.size.width > 10.0) {
                CGFloat ratio = host.bounds.size.width / w + 0.04;
                maxScale = MAX(1.16, MIN(1.34, ratio));
            }
            CGFloat margin = 0;
            UIImage *ringImg = [self outerImageForPath:edgePath width:lw * 1.25 color:color
                                                 alpha:0.95 * glow blur:7.0 margin:&margin];
            CFTimeInterval now = CACurrentMediaTime();
            for (NSInteger i = 0; i < n; i++) {
                CALayer *ring = [self layerWithOuterImage:ringImg margin:margin initialAlpha:0.0];
                if (!ring) continue;
                CABasicAnimation *sc = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
                sc.fromValue = @(1.0); sc.toValue = @(maxScale);
                CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
                op.fromValue = @(0.92); op.toValue = @(0.0);
                CAAnimationGroup *g = [CAAnimationGroup animation];
                g.animations = @[ sc, op ];
                g.duration = dur;
                g.repeatCount = HUGE_VALF;
                g.beginTime = now + (CFTimeInterval)i * dur / (CFTimeInterval)n;
                g.fillMode = kCAFillModeBackwards;
                g.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
                [ring addAnimation:g forKey:@"edge.spread"];
            }
            break;
        }
        case CACEdgeModeDouble: {
            // 双向流光：外侧淡淡底光 + 两组头尾反向绕行（相位错开半圈）
            (void)[self addOuterLayerForPath:edgePath width:lw * 1.4 color:color
                                       alpha:0.30 * glow blur:9.0 initialAlpha:1.0];
            CAShapeLayer *base = [self strokeLayer:path color:color width:lw * 0.55 alpha:0.20];
            [self.layer addSublayer:base];
            NSTimeInterval dur = 2.4 / speed;
            [self addFlowOnPath:path perimeter:per color:color width:lw intensity:glow
                         phase0:0.0 dir:1.0 headFrac:0.09 tailFrac:0.22 duration:dur];
            [self addFlowOnPath:path perimeter:per color:color width:lw intensity:glow
                         phase0:per * 0.5 dir:-1.0 headFrac:0.09 tailFrac:0.22 duration:dur];
            break;
        }
        case CACEdgeModeRainbow: {
            // 彩虹：外侧白色柔光底 + 由浓到淡的七色光环（全部在边框外侧）+ 核心彩线
            (void)[self addOuterLayerForPath:edgePath width:lw * 0.9
                                       color:[UIColor colorWithWhite:1.0 alpha:1.0]
                                       alpha:0.28 * glow blur:9.0 initialAlpha:1.0];

            // 外溢七色光环：每一层都从边框外侧起、宽度递增、浓度递减，绝不在卡片内部染色
            NSArray<NSNumber *> *bandWidths = @[ @(lw * 5.2), @(lw * 3.8), @(lw * 2.8), @(lw * 2.0),
                                                 @(lw * 1.4), @(lw * 0.8) ];
            NSArray<NSNumber *> *bandAlphas = @[ @(0.055), @(0.085), @(0.13), @(0.20),
                                                 @(0.30), @(0.46) ];
            for (NSUInteger i = 0; i < bandWidths.count; i++) {
                CGFloat bw = bandWidths[i].doubleValue;
                // 描边中心放在「边框线向外 bw/2」处 → 光带正好覆盖 [边框线, 边框线外 bw]，完全位于卡片外侧
                // （roundedPathWithOutset 正值 = 矩形向外扩大；中心线在 bounds 外 (bw/2 - inset) 处）
                UIBezierPath *hp = [self roundedPathWithOutset:bw / 2.0 - inset];
                CALayer *wrap = [self rainbowWrapOnPath:hp.CGPath width:bw
                                                  alpha:bandAlphas[i].doubleValue
                                                  speed:speed coverage:bw];
                if (wrap) [self.layer addSublayer:wrap];
            }
            // 核心彩线（不透明七色渐变，沿边框旋转）
            CALayer *core = [self rainbowWrapOnPath:path width:lw alpha:1.0 speed:speed coverage:0.0];
            if (core) [self.layer addSublayer:core];
            break;
        }
        default:
            break;
    }
}

@end
