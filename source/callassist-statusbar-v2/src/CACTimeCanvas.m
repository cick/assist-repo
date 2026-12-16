//
//  CACTimeCanvas.m
//  CallAssistStatusBar v2
//
//  逐行照搬原版（TTTAttributedLabel 分支）的绘制管线。
//  下面三处 `// ── TTT 原样 ──` 的代码是**按原版反汇编确认过的公式**逐句复刻的，
//  不要「顺手优化」成 boundingRectForGlyphRange: —— 那是另一套几何，画出来不一样：
//    · TTT 用的是 **CTRun 的排版宽度 + ascent + descent**（含字距/边距的整块行高），
//      不是字形的墨迹包围盒。所以胶囊会比肉眼看到的字**更满**（上下留出字体自然行高）。
//

#import "CACTimeCanvas.h"
#import <CoreText/CoreText.h>

NSString * const kCACBgFillColor    = @"TTTBackgroundFillColor";
NSString * const kCACBgFillPadding  = @"TTTBackgroundFillPadding";
NSString * const kCACBgStrokeColor  = @"TTTBackgroundStrokeColor";
NSString * const kCACBgLineWidth    = @"TTTBackgroundLineWidth";
NSString * const kCACBgCornerRadius = @"TTTBackgroundCornerRadius";
NSString * const kCACBgUIRectCorner = @"TTTBackgroundUIRectCorner";
NSString * const kCACStrikeOut      = @"TTTStrikeOutAttribute";

/// TTT 的 `CGColorRefFromColor:`：UIColor / CGColor 都收
static CGColorRef CACCGColorFrom(id color) {
    if (color == nil) return NULL;
    if ([color isKindOfClass:[UIColor class]]) return (CGColorRef)[(UIColor *)color CGColor];
    if (CFGetTypeID((__bridge CFTypeRef)color) == CGColorGetTypeID()) return (__bridge CGColorRef)color;
    return NULL;
}

/// TTT 的 `TTTFlushFactorForTextAlignment:`
static CGFloat CACFlushFactor(NSTextAlignment a) {
    switch (a) {
        case NSTextAlignmentCenter: return 0.5f;
        case NSTextAlignmentRight:  return 1.0f;
        default:                    return 0.0f;
    }
}

@interface CACTimeCanvas ()
@property (nonatomic, assign) UIEdgeInsets linkBackgroundEdgeInset;   // 与 TTT 同名，默认全 0
@property (nonatomic, assign) NSTextAlignment cacAlignment;
@end

@implementation CACTimeCanvas

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor   = [UIColor clearColor];
        self.opaque            = NO;
        self.userInteractionEnabled = NO;
        self.clipsToBounds     = NO;
        self.contentMode       = UIViewContentModeRedraw;
        _cacAlignment          = NSTextAlignmentLeft;
        _linkBackgroundEdgeInset = UIEdgeInsetsZero;
    }
    return self;
}

#pragma mark - 盲文占位符（v0.9.8）

// 几何调参（对照用户提供的原版截图校准；都在以「标记字符自己的 字号/颜色」为基准）
#define CAC_BLOCK_TOP     0.95   // 块顶   = baseline + size * CAC_BLOCK_TOP
#define CAC_BLOCK_BOT     0.32   // 块底   = baseline - size * CAC_BLOCK_BOT
#define CAC_CAP_MINW      1.00   // ⢯/⢱ 最小宽 = size * CAC_CAP_MINW
#define CAC_SMALL_MINW    0.55   // ⢟/⢠ 最小宽 = size * CAC_SMALL_MINW
#define CAC_MID_RADIUS    3.0    // ⢰ 矩形块的圆角
#define CAC_VERT_SCALE    0.42   // 竖排文字字号 = size * CAC_VERT_SCALE
#define CAC_VERT_TIME_CY  0.27   // 「时间」竖排中心 y = baseline + size * CAC_VERT_TIME_CY
#define CAC_VERT_ZHOU_CY  0.45   // 「周」竖排中心 y   = baseline + size * CAC_VERT_ZHOU_CY

static NSDictionary *CACRunMarker(NSDictionary *attrs) {
    id m = attrs[kCACGlyphMarker];
    return [m isKindOfClass:[NSDictionary class]] ? m : nil;
}

static NSInteger CACMarkerRole(NSDictionary *m) {
    return [m[@"role"] isKindOfClass:[NSNumber class]] ? [m[@"role"] integerValue] : -1;
}

/// 画一个色块（role 决定圆角方向）
static void CACDrawBlockShape(CGContextRef c, CGRect r, NSInteger role, CGColorRef fill) {
    if (r.size.width < 0.5 || r.size.height < 0.5) return;
    if (fill == NULL) return;
    CGFloat rad = r.size.height * 0.5;
    UIBezierPath *bezier;
    switch (role) {
        case 0:                                    // ⢯ 左圆角帽
        case 3:                                    // ⢟ 小左帽
            bezier = [UIBezierPath bezierPathWithRoundedRect:r
                                           byRoundingCorners:(UIRectCornerTopLeft | UIRectCornerBottomLeft)
                                                 cornerRadii:CGSizeMake(rad, rad)];
            break;
        case 2:                                    // ⢱ 右圆角帽
        case 4:                                    // ⢠ 小右帽
            bezier = [UIBezierPath bezierPathWithRoundedRect:r
                                           byRoundingCorners:(UIRectCornerTopRight | UIRectCornerBottomRight)
                                                 cornerRadii:CGSizeMake(rad, rad)];
            break;
        default:                                   // ⢰ 矩形块
            bezier = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:CAC_MID_RADIUS];
            break;
    }
    CGContextSetFillColorWithColor(c, fill);
    CGContextAddPath(c, bezier.CGPath);
    CGContextFillPath(c);
}

/// 竖排画一个字（把 CJK 字形中心对到 center）
static void CACDrawVertChar(CGContextRef c, NSString *ch, UIFont *font,
                            UIColor *color, CGPoint center) {
    if (ch.length != 1 || font == nil || color == nil) return;
    NSDictionary *attrs = @{ NSFontAttributeName: font,
                             NSForegroundColorAttributeName: color };
    CTLineRef ln = CTLineCreateWithAttributedString(
        (__bridge CFAttributedStringRef)[[NSAttributedString alloc] initWithString:ch
                                                                        attributes:attrs]);
    if (!ln) return;
    CGFloat f = font.pointSize;
    // CJK 字形在 em box 里大致 [−0.12f, +0.88f]：把基线放在 center.y − 0.38f 即视觉居中
    CGContextSetTextPosition(c, center.x - f * 0.5, center.y - 0.38f * f);
    CTLineDraw(ln, c);
    CFRelease(ln);
}

/// 一个 run 里是不是有「可见文字」（非空白）。盲文标记 run 之间的空格 run 不能当锚点。
- (BOOL)cacRunHasVisibleText:(CTRunRef)run {
    CFRange gr = CTRunGetStringRange(run);
    if (gr.location == kCFNotFound || gr.length == 0) return NO;
    if (gr.location + gr.length > self.attributedText.length) return NO;
    NSString *sub = [self.attributedText.string substringWithRange:
                     NSMakeRange(gr.location, gr.length)];
    return [sub rangeOfCharacterFromSet:
            [[NSCharacterSet whitespaceAndNewlineCharacterSet] invertedSet]].location != NSNotFound;
}

/// 画本行的色块。块 = 从 opener 起到下一个 opener / 行尾，罩住中间所有 run。
- (void)cac_drawGlyphBlocks:(CTLineRef)line
                  lineIndex:(CFIndex)lineIndex
                    origins:(CGPoint *)origins
                  inRect:(CGRect)rect
                    context:(CGContextRef)c {
    NSArray *runs = (__bridge NSArray *)CTLineGetGlyphRuns(line);
    if (runs.count == 0) return;

    // 收集本行 run 的几何 + 标记
    NSMutableArray *info = [NSMutableArray arrayWithCapacity:runs.count];
    NSInteger openerCount = 0;
    for (id runObj in runs) {
        CTRunRef run = (__bridge CTRunRef)runObj;
        NSDictionary *attrs = (__bridge NSDictionary *)CTRunGetAttributes(run);
        NSDictionary *marker = CACRunMarker(attrs);
        CGFloat a = 0, d = 0;
        CGFloat w = (CGFloat)CTRunGetTypographicBounds(run, CFRangeMake(0, 0), &a, &d, NULL);
        CFRange gr = CTRunGetStringRange(run);
        CGFloat xo = (CTRunGetStatus(run) == kCTRunStatusRightToLeft)
            ? CTLineGetOffsetForStringIndex(line, gr.location + gr.length, NULL)
            : CTLineGetOffsetForStringIndex(line, gr.location, NULL);
        [info addObject:@[ @(origins[lineIndex].x + xo), @(w), @(a), @(d), marker ?: (id)kCFNull ]];
        if (marker && CACMarkerRole(marker) >= 0 && CACMarkerRole(marker) <= 4) openerCount++;
    }
    if (openerCount == 0) return;

    CGFloat ascent = 0, descent = 0, leading = 0;
    CGFloat lineW = (CGFloat)CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
    CGFloat lineEndX = origins[lineIndex].x + lineW;

    // 逐 opener 画块
    for (NSUInteger i = 0; i < info.count; i++) {
        NSArray *ri = info[i];
        NSDictionary *marker = (ri[4] == (id)kCFNull) ? nil : ri[4];
        if (!marker) continue;
        NSInteger role = CACMarkerRole(marker);
        if (role < 0 || role > 4) continue;

        CGFloat size  = [marker[@"size"] doubleValue];
        UIColor *col  = marker[@"color"];
        if (size <= 0) size = 14.0;
        CGFloat x0 = [ri[0] doubleValue];

        // 终点 = 下一个 opener 的起点 / 行尾
        CGFloat x1 = lineEndX;
        for (NSUInteger j = i + 1; j < info.count; j++) {
            NSArray *rj = info[j];
            NSDictionary *mj = (rj[4] == (id)kCFNull) ? nil : rj[4];
            if (mj && CACMarkerRole(mj) >= 0 && CACMarkerRole(mj) <= 4) { x1 = [rj[0] doubleValue]; break; }
        }

        // 罩住的 run 的最大 ascent / descent（块至少包住里面的字）
        CGFloat maxA = 0, maxD = 0;
        for (NSUInteger j = i; j < info.count; j++) {
            NSArray *rj = info[j];
            if ([rj[0] doubleValue] >= x1 - 0.01 && j > i) break;
            maxA = MAX(maxA, [rj[2] doubleValue]);
            maxD = MAX(maxD, [rj[3] doubleValue]);
        }

        CGFloat minW = (role == 1) ? 0.0
                     : (role >= 3) ? size * CAC_SMALL_MINW
                                   : size * CAC_CAP_MINW;
        CGFloat w = MAX(x1 - x0, minW);

        CGFloat top    = MAX(origins[lineIndex].y + size * CAC_BLOCK_TOP,
                             origins[lineIndex].y + maxA + 1.0);
        CGFloat bottom = MIN(origins[lineIndex].y - size * CAC_BLOCK_BOT,
                             origins[lineIndex].y - maxD - 1.0);

        CGRect r = CGRectMake(x0, bottom, w, top - bottom);
        CACDrawBlockShape(c, r, role, col.CGColor);
    }
}

/// 画竖排占位文字（⣮=「时间」、⣯=「周」、role7=⣯ 后的 E1 跟随者），跳过盲文字形本身
- (void)cac_drawVertPlaceholders:(CTLineRef)line
                       lineIndex:(CFIndex)lineIndex
                         origins:(CGPoint *)origins
                        penOffset:(CGFloat)penOffset
                           context:(CGContextRef)c {
    NSArray *runs = (__bridge NSArray *)CTLineGetGlyphRuns(line);
    CGFloat baseline = origins[lineIndex].y;
    if (runs.count == 0) return;

    // 收集本行每个 run 的几何 + 标记
    NSMutableArray *ginfo = [NSMutableArray arrayWithCapacity:runs.count];
    for (NSUInteger i = 0; i < runs.count; i++) {
        CTRunRef run = (__bridge CTRunRef)runs[i];
        NSDictionary *attrs = (__bridge NSDictionary *)CTRunGetAttributes(run);
        NSDictionary *marker = CACRunMarker(attrs);
        NSInteger role = marker ? CACMarkerRole(marker) : -1;
        CFRange gr = CTRunGetStringRange(run);
        CGFloat xo = (CTRunGetStatus(run) == kCTRunStatusRightToLeft)
            ? CTLineGetOffsetForStringIndex(line, gr.location + gr.length, NULL)
            : CTLineGetOffsetForStringIndex(line, gr.location, NULL);
        CGFloat a = 0, d = 0;
        CGFloat w = (CGFloat)CTRunGetTypographicBounds(run, CFRangeMake(0, 0), &a, &d, NULL);
        [ginfo addObject:@{ @"role":@(role),
                            @"marker":marker ?: (id)[NSNull null],
                            @"x":@(xo), @"w":@(w) }];
    }

    for (NSUInteger i = 0; i < ginfo.count; i++) {
        NSDictionary *gi = ginfo[i];
        NSInteger role = [gi[@"role"] integerValue];
        if (role < 5) continue;        // 5/6/7 才是竖排处理对象
        NSDictionary *marker = (gi[@"marker"] == (id)[NSNull null]) ? nil : gi[@"marker"];
        if (!marker) continue;

        CGFloat size = [marker[@"size"] doubleValue];
        if (size <= 0) size = 14.0;
        UIColor *col = marker[@"color"];
        CGFloat fsize = size * CAC_VERT_SCALE;
        if (fsize < 6.0) fsize = 6.0;
        UIFont *font = [UIFont systemFontOfSize:fsize weight:UIFontWeightMedium];

        CGFloat runX = penOffset + [gi[@"x"] doubleValue];
        CGFloat w    = [gi[@"w"] doubleValue];

        if (role == 5) {
            // ── ⣮：竖排「时间」，两字居中堆叠 ──
            CGFloat cy = baseline + size * CAC_VERT_TIME_CY;
            CGFloat cx = runX + w * 0.5;
            CACDrawVertChar(c, @"时", font, col, CGPointMake(cx, cy + fsize * 0.52));
            CACDrawVertChar(c, @"间", font, col, CGPointMake(cx, cy - fsize * 0.52));
        } else if (role == 6) {
            // ── ⣯：竖排「周」，中心锚在自身 ──
            CGFloat cx = runX + w * 0.5;
            CACDrawVertChar(c, @"周", font, col, CGPointMake(cx, baseline + size * CAC_VERT_ZHOU_CY));
        } else {
            // ── role 7：⣯ 之后的 E1 跟随者，在最近 role6 的中心 x 处、竖直叠在「周」下方 ──
            CGFloat cx  = runX + w * 0.5;        // 兜底：自身中心
            CGFloat zcy = baseline + size * CAC_VERT_ZHOU_CY;
            // 向前找最近的 role6（⣯），沿用它的中心 x 与字号
            for (NSInteger k = (NSInteger)i - 1; k >= 0; k--) {
                NSDictionary *gk = ginfo[k];
                if ([gk[@"role"] integerValue] == 6) {
                    cx = penOffset + [gk[@"x"] doubleValue] + [gk[@"w"] doubleValue] * 0.5;
                    id zs = (gk[@"marker"] == (id)[NSNull null]) ? nil : gk[@"marker"][@"size"];
                    if ([zs isKindOfClass:[NSNumber class]] && [zs doubleValue] > 0) size = [zs doubleValue];
                    break;
                }
            }
            CGFloat ff = size * CAC_VERT_SCALE;
            if (ff < 6.0) ff = 6.0;
            UIFont *ffont = [UIFont systemFontOfSize:ff weight:UIFontWeightMedium];

            // 取本 run 的真实文字（去首尾空白），逐字竖排到「周」下方
            CTRunRef run = (__bridge CTRunRef)runs[i];
            CFRange gr = CTRunGetStringRange(run);
            if (gr.location != kCFNotFound && gr.length > 0 &&
                gr.location + gr.length <= self.attributedText.length) {
                NSString *txt = [[self.attributedText.string
                    substringWithRange:NSMakeRange(gr.location, gr.length)]
                    stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                CGFloat step = ff * 1.02;
                CGFloat y = zcy - step;          // 周在 zcy，跟随者依次向下
                for (NSUInteger t = 0; t < txt.length; t++) {
                    NSString *ch = [txt substringWithRange:NSMakeRange(t, 1)];
                    CACDrawVertChar(c, ch, ffont, col, CGPointMake(cx, y));
                    y -= step;
                }
            }
        }
    }
}

#pragma mark - 尺寸

+ (CGSize)sizeForAttributed:(NSAttributedString *)as width:(CGFloat)width {
    if (as.length == 0) return CGSizeZero;
    if (width < 1) width = 1;

    CTFramesetterRef fs = CTFramesetterCreateWithAttributedString((__bridge CFAttributedStringRef)as);
    if (fs == NULL) return CGSizeZero;

    CFRange fit = CFRangeMake(0, 0);
    CGSize s = CTFramesetterSuggestFrameSizeWithConstraints(fs, CFRangeMake(0, 0), NULL,
                                                            CGSizeMake(width, CGFLOAT_MAX), &fit);

    // ★ v0.9.204：Suggest 给的是「排版包围盒」，真实行宽往往更大 ——
    //   中英混排的字距、英文缩写（Nov / Dec）右侧的 bearing、末尾空格，
    //   都会让 CTLine 的实际 advance 超出 suggest 值。绘制时按 bounds 居中
    //   (CTLineGetPenOffsetForFlush)，超出的部分左右各被裁掉一块，用户看到的
    //   就是「Nov 只剩 ov」「十月初五缺左边」。这里按同样的约束宽度真排一遍，
    //   取所有行的 typographic 宽度最大值兜底，再留 4pt（左右各 2pt）。
    //   状态栏 / 锁屏 / 悬浮窗三条路径都走这个函数，一处修全部受益。
    CGFloat maxLineW = 0;
    CGPathRef p = CGPathCreateWithRect(CGRectMake(0, 0, width, CGFLOAT_MAX), NULL);
    CTFrameRef frame = p ? CTFramesetterCreateFrame(fs, CFRangeMake(0, 0), p, NULL) : NULL;
    if (frame) {
        CFArrayRef lines = CTFrameGetLines(frame);
        CFIndex n = lines ? CFArrayGetCount(lines) : 0;
        for (CFIndex i = 0; i < n; i++) {
            CTLineRef ln = (CTLineRef)CFArrayGetValueAtIndex(lines, i);
            if (!ln) continue;
            CGFloat w = (CGFloat)CTLineGetTypographicBounds(ln, NULL, NULL, NULL);
            if (w > maxLineW) maxLineW = w;
        }
        CFRelease(frame);
    }
    if (p) CGPathRelease(p);
    CFRelease(fs);

    if (maxLineW > s.width) s.width = maxLineW;
    s.width  = ceil(s.width)  + 4.0;
    s.height = ceil(s.height) + 1.0;
    if (s.width  < 1) s.width  = 1;
    if (s.height < 1) s.height = 1;
    return s;
}

#pragma mark - 内容

- (void)setAttributedText:(NSAttributedString *)attributedText {
    _attributedText = [attributedText copy];
    // 取第一段的段落样式作为对齐方式（构建时整串用的是同一个 style）
    _cacAlignment = NSTextAlignmentLeft;
    if (_attributedText.length > 0) {
        NSParagraphStyle *ps = [_attributedText attribute:NSParagraphStyleAttributeName
                                                 atIndex:0 effectiveRange:NULL];
        if ([ps isKindOfClass:[NSParagraphStyle class]]) _cacAlignment = ps.alignment;
    }
    [self setNeedsDisplay];
}

- (void)setDebugBorder:(BOOL)debugBorder {
    _debugBorder = debugBorder;
    self.layer.borderWidth = debugBorder ? 1.0 : 0.0;
    self.layer.borderColor = debugBorder
        ? [UIColor colorWithRed:1 green:0 blue:0 alpha:0.9].CGColor : NULL;
    [self setNeedsDisplay];
}

#pragma mark - 绘制（TTT 管线）

- (void)drawRect:(CGRect)rect {
    if (self.attributedText.length == 0) return;
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (c == NULL) return;

    CGRect textRect = self.bounds;

    // ── TTT -drawTextInRect: 的做法：翻转 CTM，让 CoreText 的 y 轴朝上 ──
    CGContextSaveGState(c);
    CGContextSetTextMatrix(c, CGAffineTransformIdentity);
    CGContextTranslateCTM(c, 0.0f, self.bounds.size.height);
    CGContextScaleCTM(c, 1.0f, -1.0f);

    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddRect(path, NULL, textRect);
    CTFramesetterRef framesetter =
        CTFramesetterCreateWithAttributedString((__bridge CFAttributedStringRef)self.attributedText);
    CTFrameRef frame = framesetter
        ? CTFramesetterCreateFrame(framesetter, CFRangeMake(0, 0), path, NULL) : NULL;

    if (frame) {
        [self cac_drawBackground:frame inRect:textRect context:c];
        [self cac_drawText:frame inRect:textRect context:c];
        [self cac_drawStrike:frame inRect:textRect context:c];
        CFRelease(frame);
    }
    if (framesetter) CFRelease(framesetter);
    CGPathRelease(path);

    CGContextRestoreGState(c);
}

#pragma mark - -drawBackground:inRect:context:  （逐句复刻）

- (void)cac_drawBackground:(CTFrameRef)frame inRect:(CGRect)rect context:(CGContextRef)c {
    NSArray *lines = (__bridge NSArray *)CTFrameGetLines(frame);
    NSUInteger lineCount = lines.count;
    if (lineCount == 0) return;

    CGPoint origins[lineCount];
    CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);

    CFIndex lineIndex = 0;
    for (id lineObj in lines) {
        CTLineRef line = (__bridge CTLineRef)lineObj;

        // ★ v0.9.8：先把盲文占位符的色块画在最底层，再走 TTT 逐段背景
        [self cac_drawGlyphBlocks:line lineIndex:lineIndex origins:origins inRect:rect context:c];

        CGFloat ascent = 0, descent = 0, leading = 0;
        // ── TTT 原样 ──
        CGFloat width = (CGFloat)CTLineGetTypographicBounds(line, &ascent, &descent, &leading);

        for (id runObj in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
            CTRunRef run = (__bridge CTRunRef)runObj;
            NSDictionary *attributes = (__bridge NSDictionary *)CTRunGetAttributes(run);

            CGColorRef strokeColor = CACCGColorFrom(attributes[kCACBgStrokeColor]);
            CGColorRef fillColor   = CACCGColorFrom(attributes[kCACBgFillColor]);
            UIEdgeInsets fillPadding = UIEdgeInsetsZero;
            NSValue *pv = attributes[kCACBgFillPadding];
            if ([pv isKindOfClass:[NSValue class]]) fillPadding = pv.UIEdgeInsetsValue;

            CGFloat cornerRadius = [attributes[kCACBgCornerRadius] floatValue];
            CGFloat lineWidth    = [attributes[kCACBgLineWidth]  floatValue];
            NSNumber *cornerNum  = attributes[kCACBgUIRectCorner];

            if (strokeColor == NULL && fillColor == NULL) continue;

            // ── TTT 原样 ──
            CGRect runBounds = CGRectZero;
            CGFloat runAscent = 0, runDescent = 0;

            runBounds.size.width  = (CGFloat)CTRunGetTypographicBounds(run, CFRangeMake(0, 0),
                                                                       &runAscent, &runDescent, NULL)
                                    + fillPadding.left + fillPadding.right;
            runBounds.size.height = runAscent + runDescent + fillPadding.top + fillPadding.bottom;

            CGFloat xOffset = 0;
            CFRange glyphRange = CTRunGetStringRange(run);
            if (CTRunGetStatus(run) == kCTRunStatusRightToLeft) {
                xOffset = CTLineGetOffsetForStringIndex(line, glyphRange.location + glyphRange.length, NULL);
            } else {
                xOffset = CTLineGetOffsetForStringIndex(line, glyphRange.location, NULL);
            }

            runBounds.origin.x = origins[lineIndex].x + rect.origin.x + xOffset
                                 - fillPadding.left - rect.origin.x;
            runBounds.origin.y = origins[lineIndex].y + rect.origin.y
                                 - fillPadding.bottom - rect.origin.y;
            runBounds.origin.y -= runDescent;

            // 别铺到右边一整行之外
            if (CGRectGetWidth(runBounds) > width) runBounds.size.width = width;

            // ── TTT 原样：先按 linkBackgroundEdgeInset 内缩，再按线宽内缩 ──
            CGRect r = UIEdgeInsetsInsetRect(runBounds, self.linkBackgroundEdgeInset);
            r = CGRectInset(r, lineWidth, lineWidth);
            if (r.size.width < 0.05 || r.size.height < 0.05) continue;

            UIBezierPath *bezier = nil;
            if (cornerNum != nil) {
                UIRectCorner corners = (UIRectCorner)[cornerNum unsignedIntegerValue];
                CGFloat rad = cornerRadius;
                CGFloat maxR = MIN(r.size.width, r.size.height) * 0.5;
                if (rad > maxR) rad = maxR;
                if (rad < 0) rad = 0;
                if (corners == 0) {
                    bezier = [UIBezierPath bezierPathWithRect:r];
                } else {
                    bezier = [UIBezierPath bezierPathWithRoundedRect:r
                                                   byRoundingCorners:corners
                                                         cornerRadii:CGSizeMake(rad, rad)];
                }
            } else {
                CGFloat rad = cornerRadius;
                CGFloat maxR = MIN(r.size.width, r.size.height) * 0.5;
                if (rad > maxR) rad = maxR;
                if (rad < 0) rad = 0;
                bezier = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:rad];
            }
            if (bezier == nil) continue;

            CGPathRef path = bezier.CGPath;
            CGContextSetLineJoin(c, kCGLineJoinRound);

            if (fillColor != NULL) {
                CGContextSetFillColorWithColor(c, fillColor);
                CGContextAddPath(c, path);
                CGContextFillPath(c);
            }
            if (strokeColor != NULL) {
                CGContextSetStrokeColorWithColor(c, strokeColor);
                CGContextSetLineWidth(c, lineWidth > 0 ? lineWidth : 1.0);
                CGContextAddPath(c, path);
                CGContextStrokePath(c);
            }
        }
        lineIndex++;
    }
}

#pragma mark - -drawFramesetter:attributedString:textRange:inRect:context: 的文字部分

- (void)cac_drawText:(CTFrameRef)frame inRect:(CGRect)rect context:(CGContextRef)c {
    NSArray *lines = (__bridge NSArray *)CTFrameGetLines(frame);
    NSInteger lineCount = (NSInteger)lines.count;
    if (lineCount == 0) return;

    CGPoint origins[lineCount];
    CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);

    CGFloat flush = CACFlushFactor(self.cacAlignment);

    for (CFIndex i = 0; i < lineCount; i++) {
        CTLineRef line = (__bridge CTLineRef)lines[(NSUInteger)i];
        CGPoint lineOrigin = origins[i];

        CGFloat penOffset = (CGFloat)CTLineGetPenOffsetForFlush(line, flush, rect.size.width);
        CGContextSetTextPosition(c, penOffset, lineOrigin.y);
        // ★ v0.9.8：盲文占位符的前景色已在 DSL 层被改成 clearColor，
        //   这里照常整行绘制即可 —— 占位不变、墨迹隐形，几何与原管线完全一致。
        CTLineDraw(line, c);

        [self cac_drawVertPlaceholders:line lineIndex:i origins:origins penOffset:penOffset context:c];
    }
}

#pragma mark - -drawStrike:inRect:context:

- (void)cac_drawStrike:(CTFrameRef)frame inRect:(CGRect)rect context:(CGContextRef)c {
    NSArray *lines = (__bridge NSArray *)CTFrameGetLines(frame);
    NSUInteger lineCount = lines.count;
    if (lineCount == 0) return;

    CGPoint origins[lineCount];
    CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);

    CFIndex lineIndex = 0;
    for (id lineObj in lines) {
        CTLineRef line = (__bridge CTLineRef)lineObj;
        CGFloat ascent = 0, descent = 0, leading = 0;
        CGFloat width = (CGFloat)CTLineGetTypographicBounds(line, &ascent, &descent, &leading);

        for (id runObj in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
            CTRunRef run = (__bridge CTRunRef)runObj;
            NSDictionary *attributes = (__bridge NSDictionary *)CTRunGetAttributes(run);
            if (![attributes[kCACStrikeOut] boolValue]) continue;

            CGRect runBounds = CGRectZero;
            CGFloat runAscent = 0, runDescent = 0;
            runBounds.size.width  = (CGFloat)CTRunGetTypographicBounds(run, CFRangeMake(0, 0),
                                                                       &runAscent, &runDescent, NULL);
            runBounds.size.height = runAscent + runDescent;

            CFRange glyphRange = CTRunGetStringRange(run);
            CGFloat xOffset = (CTRunGetStatus(run) == kCTRunStatusRightToLeft)
                ? CTLineGetOffsetForStringIndex(line, glyphRange.location + glyphRange.length, NULL)
                : CTLineGetOffsetForStringIndex(line, glyphRange.location, NULL);

            runBounds.origin.x = origins[lineIndex].x + xOffset;
            runBounds.origin.y = origins[lineIndex].y - runDescent;
            if (CGRectGetWidth(runBounds) > width) runBounds.size.width = width;

            id color = attributes[(id)kCTForegroundColorAttributeName];
            CGColorRef cc = CACCGColorFrom(color);
            if (cc) CGContextSetStrokeColorWithColor(c, cc);
            else    CGContextSetGrayStrokeColor(c, 0.0, 1.0);

            CGFloat y = round(runBounds.origin.y + runBounds.size.height / 2.0f);
            CGContextSetLineWidth(c, MAX(1.0, runAscent * 0.06));
            CGContextMoveToPoint(c, runBounds.origin.x, y);
            CGContextAddLineToPoint(c, runBounds.origin.x + runBounds.size.width, y);
            CGContextStrokePath(c);
        }
        lineIndex++;
    }
}

@end
