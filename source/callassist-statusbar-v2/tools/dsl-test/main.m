//
//  main.m —— 时间格式 DSL 的「真行为」测试
//
//  为什么要有这个：DSL 的语义（背景画在谁的头上、NLJR 展开成什么、换行在哪切）
//  光看代码很容易看走眼 —— 前几轮就是这么把「格式留空 + 背景颜色」当成
//  「胶囊起点」的，结果用户屏幕上出现一堆孤立方块 / 背景整个消失。
//  这里直接调真实的 CACTimeDSL / CACTimeCanvas，在 iOS 模拟器里跑一遍，
//  把【解析结果 / 展开文本 / 每个 CTRun 的背景矩形】全部打出来，并渲染成 PNG。
//
//  ★ 背景矩形是用 **和 CACTimeCanvas 完全相同的公式** 现算的：
//      w = CTRunGetTypographicBounds + padLeft + padRight
//      h = runAscent + runDescent + padTop + padBottom
//      x = lineOrigin.x + xOffset - padLeft     y = lineOrigin.y - runDescent - padBottom
//    这样打印出来的数字就是屏幕上真正的几何，便于和原版预览逐像素核对。
//
//  用法：tools/dsl-test/run.sh [输出目录]
//

#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import "CACTimeDSL.h"
#import "CACTimeCanvas.h"

#pragma mark - 工具

static NSString *CornersDesc(UIRectCorner c) {
    if (c == UIRectCornerAllCorners) return @"全部";
    if (c == 0) return @"无";
    NSMutableArray *a = [NSMutableArray array];
    if (c & UIRectCornerTopLeft)     [a addObject:@"左上"];
    if (c & UIRectCornerTopRight)    [a addObject:@"右上"];
    if (c & UIRectCornerBottomLeft)  [a addObject:@"左下"];
    if (c & UIRectCornerBottomRight) [a addObject:@"右下"];
    return [a componentsJoinedByString:@"+|"];
}

static NSString *ColorDesc(UIColor *c) {
    if (!c) return @"nil";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) return [c description];
    return [NSString stringWithFormat:@"#%02X%02X%02X a=%.2f",
            (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255), a];
}

static CGColorRef CGColorFrom(id color) {
    if (color == nil) return NULL;
    if ([color isKindOfClass:[UIColor class]]) return (CGColorRef)[(UIColor *)color CGColor];
    if (CFGetTypeID((__bridge CFTypeRef)color) == CGColorGetTypeID()) return (__bridge CGColorRef)color;
    return NULL;
}

typedef struct { CGRect rect; CGColorRef fill; CGColorRef stroke; CGFloat radius; NSString *text; } CacRunBox;

/// 与 CACTimeCanvas 同一套 TTT 公式，把每一段带背景的 run 的矩形算出来
static NSArray<NSValue *> *RunBackgroundBoxes(NSAttributedString *as, NSArray<NSString *> **outText) {
    NSMutableArray *boxes = [NSMutableArray array];
    NSMutableArray *texts = [NSMutableArray array];
    if (as.length == 0) { if (outText) *outText = texts; return boxes; }

    CGSize nat = [CACTimeCanvas sizeForAttributed:as width:4096.0];
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddRect(path, NULL, CGRectMake(0, 0, MAX(nat.width, 1.0) + 400.0, MAX(nat.height, 1.0) + 400.0));
    CTFramesetterRef fs = CTFramesetterCreateWithAttributedString((__bridge CFAttributedStringRef)as);
    CTFrameRef frame = CTFramesetterCreateFrame(fs, CFRangeMake(0, 0), path, NULL);

    NSArray *lines = (__bridge NSArray *)CTFrameGetLines(frame);
    NSUInteger n = lines.count;
    CGPoint origins[n ? n : 1];
    CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);

    NSUInteger li = 0;
    for (id lo in lines) {
        CTLineRef line = (__bridge CTLineRef)lo;
        for (id ro in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
            CTRunRef run = (__bridge CTRunRef)ro;
            NSDictionary *at = (__bridge NSDictionary *)CTRunGetAttributes(run);
            CGColorRef fill = CGColorFrom(at[kCACBgFillColor]);
            CGColorRef stroke = CGColorFrom(at[kCACBgStrokeColor]);
            if (!fill && !stroke) continue;

            UIEdgeInsets pad = UIEdgeInsetsZero;
            NSValue *pv = at[kCACBgFillPadding];
            if ([pv isKindOfClass:[NSValue class]]) pad = pv.UIEdgeInsetsValue;
            CGFloat radius = [at[kCACBgCornerRadius] floatValue];

            CGRect r = CGRectZero;
            CGFloat ra = 0, rd = 0;
            r.size.width  = (CGFloat)CTRunGetTypographicBounds(run, CFRangeMake(0, 0), &ra, &rd, NULL)
                            + pad.left + pad.right;
            r.size.height = ra + rd + pad.top + pad.bottom;

            CFRange gr = CTRunGetStringRange(run);
            CGFloat xo = (CTRunGetStatus(run) == kCTRunStatusRightToLeft)
                ? CTLineGetOffsetForStringIndex(line, gr.location + gr.length, NULL)
                : CTLineGetOffsetForStringIndex(line, gr.location, NULL);
            r.origin.x = origins[li].x + xo - pad.left;
            r.origin.y = origins[li].y - rd - pad.bottom;

            NSString *t = [as.string substringWithRange:NSMakeRange((NSUInteger)gr.location,
                                                                    (NSUInteger)gr.length)];
            [boxes addObject:[NSValue valueWithCGRect:r]];
            [texts addObject:(t ?: @"")];
            (void)stroke;
        }
        li++;
    }
    if (frame) CFRelease(frame);
    if (fs) CFRelease(fs);
    CGPathRelease(path);
    if (outText) *outText = texts;
    return boxes;
}

#pragma mark - 单个用例

static void RunCase(NSString *title, NSString *dsl, NSString *outDir) {
    printf("\n");
    printf("==============================================================\n");
    printf("【%s】\n", title.UTF8String);
    printf("==============================================================\n");

    NSArray<CACTimeElement *> *els = [CACTimeDSL elementsFromDSL:dsl];
    printf("-- 解析出 %lu 个元素 --\n", (unsigned long)els.count);
    NSInteger i = 0;
    for (CACTimeElement *e in els) {
        printf("  [%2ld] %-6s 格式=%-18s 大小=%-5.1f 加粗=%-4.1f 换行=%s\n",
               (long)i, e.lines > 0 ? "换行" : "文字",
               (e.format ?: @"").UTF8String, e.fontSize,
               e.hasWeight ? e.weight : 0.5,
               e.breaks ? "Y" : "-");
        if (e.bgColor || e.bgColor2 || e.borderColor || e.borderColor2) {
            printf("        底色=%s 边框=%s(线宽%.1f) 外扩 L%.1f T%.1f R%.1f B%.1f alpha=%.2f/%.2f 圆角=%.1f/%s\n",
                   ColorDesc(e.bgColor ?: e.bgColor2).UTF8String,
                   ColorDesc(e.borderColor ?: e.borderColor2).UTF8String, e.borderWidth,
                   e.bgPadding.left, e.bgPadding.top, e.bgPadding.right, e.bgPadding.bottom,
                   e.bgAlpha, e.borderAlpha,
                   e.cornerRadius, CornersDesc(e.corners).UTF8String);
        }
        if (e.textColor) printf("        文字色=%s\n", ColorDesc(e.textColor).UTF8String);
        if (fabs(e.kern) > 0.001 || fabs(e.offset) > 0.001)
            printf("        字距=%.2f 偏移=%.2f\n", e.kern, e.offset);
        i++;
    }

    NSAttributedString *as = [CACTimeDSL attributedFromDSL:dsl
                                                     date:[NSDate date]
                                              lineSpacing:0.0
                                                alignment:0
                                                 baseSize:14.0
                                             defaultColor:nil
                                                  english:NO
                                          calendarEnglish:NO];
    if (as.length == 0) {
        printf("!! 渲染结果为空\n");
        return;
    }
    printf("\n-- 展开后的文本 (\\n = 换行) --\n      %s\n", as.string.UTF8String);
    // ★ 空格可视化：`·` = 普通空格。`格式` 里的前导空格是排版内容，
    //   必须一个不少地留在这里（原版只对 `=` 左边的键名去空格）。
    {
        NSMutableString *vis = [as.string mutableCopy];
        [vis replaceOccurrencesOfString:@" " withString:@"·" options:0
                                 range:NSMakeRange(0, vis.length)];
        [vis replaceOccurrencesOfString:@"\n" withString:@"⏎" options:0
                                 range:NSMakeRange(0, vis.length)];
        printf("      空格可视化: %s\n", vis.UTF8String);
    }

    NSArray<NSString *> *texts = nil;
    NSArray<NSValue *> *boxes = RunBackgroundBoxes(as, &texts);
    printf("\n-- 逐 CTRun 背景块 %lu 个（TTT 公式现算）--\n", (unsigned long)boxes.count);
    for (NSUInteger k = 0; k < boxes.count; k++) {
        CGRect r = [boxes[k] CGRectValue];
        printf("  #%lu 覆盖=《%s》 矩形=(x %.1f, y %.1f, 宽 %.1f, 高 %.1f)\n",
               (unsigned long)k, texts[k].UTF8String,
               r.origin.x, r.origin.y, r.size.width, r.size.height);
    }

    CGSize nat = [CACTimeCanvas sizeForAttributed:as width:4096.0];
    printf("\n-- 自然尺寸 --  %.1f x %.1f\n", nat.width, nat.height);

    // ── 渲染 PNG ──
    //   图幅按「文字 + 所有背景块」的并集来算：背景靠 背景右/上/下 往外扩，
    //   经常比文字本身大一圈，只按文字尺寸出图会把背景裁掉。
    CGRect box = CGRectMake(0, 0, nat.width, nat.height);
    for (NSValue *v in boxes) {
        CGRect r = [v CGRectValue];
        if (r.size.width < 0.2 || r.size.height < 0.2) continue;
        box = CGRectUnion(box, r);
    }
    box = CGRectInset(box, -20.0, -20.0);

    CACTimeCanvas *canvas = [[CACTimeCanvas alloc] initWithFrame:CGRectMake(0, 0, nat.width, nat.height)];
    canvas.attributedText = as;

    CGSize imgSize = box.size;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 3.0;
    fmt.opaque = NO;
    UIGraphicsImageRenderer *ren = [[UIGraphicsImageRenderer alloc] initWithSize:imgSize format:fmt];
    UIImage *img = [ren imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        // 铺一块浅底，彩底和黑字都看得清（原版预览就是白底）
        [[UIColor whiteColor] setFill];
        UIRectFill(CGRectMake(0, 0, imgSize.width, imgSize.height));
        CGContextTranslateCTM(ctx.CGContext, -box.origin.x, -box.origin.y);
        [canvas drawRect:CGRectMake(0, 0, nat.width, nat.height)];
    }];

    NSString *safe = [title stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    NSString *path = [outDir stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"%@.png", safe]];
    [UIImagePNGRepresentation(img) writeToFile:path atomically:YES];
    printf("\n-- 渲染图 --  %s\n", path.UTF8String);
}

#pragma mark - main

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSString *outDir = (argc > 1)
            ? [NSString stringWithUTF8String:argv[1]]
            : @"/tmp/cac-dsl-test";
        [[NSFileManager defaultManager] createDirectoryAtPath:outDir
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:NULL];
        printf("输出目录：%s\n", outDir.UTF8String);

        // ① ★ 用户在真机上用的那一串（原版设置页截图里的 DSL，逐字照抄）
        //    期望（v0.9.0 逐段模型）：红色圆角底**只挂在这一段自己**（也就是「周」这一个字）上，
        //    再由 背景右=10 / 背景下=16 / 背景上=-3 向外扩 —— 视觉上会盖到下一行，
        //    但那只是矩形变大，不是「包住后续所有内容」。
        //    又因为 字距=-9.9 把「周」这个 CTRun 压到 ≈0.32pt，所以底色看起来偏右偏下，属正常。
        //    第二段起（MM/dd / N1N2 / E1 / HH:mm:ss）都没有背景色 → 应当没有背景块。
        RunCase(@"用户格式_原版截图那一串",
                @"{格式=  周,大小=10,文字颜色=ffffff,偏移=-1.5,字距=-9.9,加粗=1,背景颜色=FF3D00,背景透明=1,圆角方向=全部,圆角弧度=2.5,背景右=10,背景上=-3,背景下=16}\n"
                 @"{格式=    MM/dd,大小=10,加粗=0.5}\n"
                 @"{格式= N1N2,大小=9,加粗=0.8}\n"
                 @"{换行=1}\n"
                 @"{格式=E1 ,文字颜色=ffffff,大小=10,偏移=1,字距=-9,加粗=1}\n"
                 @"{格式=   HH:mm:ss,大小=15.5,加粗=0.5,偏移=-1}",
                outDir);

        // ② 格式五（内置预设 = 原版官方参考格式）
        RunCase(@"预设_格式五", [CACTimeDSL presetDSLAtIndex:4], outDir);

        // ③ 背景跟着「有字的那一段」走 —— 背景右 把底色推到下一段文字下面
        RunCase(@"背景右外扩到相邻段",
                @"{格式=HH:mm,大小=18,加粗=1,文字颜色=#ffffff,背景颜色=#cd3333,"
                 "圆角方向=全部,圆角弧度=3,背景左=2,背景右=18,背景上=1,背景下=1}"
                 @"{格式=E,大小=10,加粗=1}",
                outDir);

        // ④ token 全量：确认 NLJR 不会被 N 吃掉
        RunCase(@"token全量",
                @"{格式=yyyy MM/dd HH:mm:ss E E1 EEEE,大小=12}"
                 @"{换行=1}"
                 @"{格式=N N1 N2 N4 SC SC1 a,大小=12}"
                 @"{换行=1}"
                 @"{格式=距离NLJR天 / 距离GLJR天,大小=12}",
                outDir);

        // ⑤ 边框（描边）+ 半透明底
        RunCase(@"边框胶囊_半透明",
                @"{格式=HH:mm,大小=15,加粗=1,文字颜色=#ffd700,背景颜色=#000000,背景透明=0.6,"
                 "边框颜色=#ffd700,边框粗细=1.5,圆角方向=全部,圆角弧度=6,"
                 "背景左=6,背景右=6,背景上=3,背景下=3}",
                outDir);

        // ⑥ 只圆左边两角 —— 验证 圆角方向
        RunCase(@"圆角方向_只圆左侧",
                @"{格式=HH:mm,大小=15,加粗=1,文字颜色=#ffffff,背景颜色=#7d26cd,"
                 "圆角方向=左上左下,圆角弧度=8,背景左=6,背景右=6,背景上=2,背景下=2}",
                outDir);

        // ⑦ 背景透明 = alpha：1 实心 / 0 消失
        RunCase(@"背景透明_1实心", @"{格式=HH:mm,大小=15,背景颜色=#008b00,背景透明=1}", outDir);
        RunCase(@"背景透明_0消失", @"{格式=HH:mm,大小=15,背景颜色=#008b00,背景透明=0}", outDir);

        // ⑧ 换行语义：必须和原版一样**无条件**追加换行。
        //    期望：`A⏎⏎`（A + 本段的 换行=1 + 独立段 {换行=1}），不是一个换行。
        RunCase(@"换行_无条件两行", @"{格式=A,大小=12,换行=1}{换行=1}{格式=B,大小=12}", outDir);

        // ⑨ `格式` 里的前导/尾随空格一个都不能少（v0.9.0 的 trim 回归）
        RunCase(@"格式_前后空格保留", @"{格式=  周,大小=10}{格式=    MM/dd,大小=10}{格式=E1 ,大小=10}", outDir);
        // ⑩ 预设十二/十三 —— 直接取 dylib 的 presetDSLAtIndex，避免硬拷贝过期不同步
        RunCase(@"预设_格式十二", [CACTimeDSL presetDSLAtIndex:11], outDir);
        RunCase(@"预设_格式十三", [CACTimeDSL presetDSLAtIndex:12], outDir);

        // ⑩ ★ 用户 v0.9.3 反馈的那一串「胶囊色卡」自定义格式（逐字照抄他给的原文）。
        //    关键点：
        //      · 盲文字符 ⢯⣮⢰⢱⣯ —— 它们是被当成**像素点**用来拼出胶囊/卡片的轮廓的，
        //        所以必须落在**字形一个点都不改**的字体上（等宽数字字体对它们没有特殊处理，
        //        会走系统 fallback），而且 `字距=-9` 这种极负值会把 run 宽度压到 ≈0，
        //        视觉上就是「几个盲文字叠在同一处」。
        //      · `{格式=       ,大小=7}` = 7 个空格，纯占位。
        //      · 整串**没有写背景颜色** —— 卡片的样子来自盲文点阵本身，不是矩形底色。
        RunCase(@"用户自定义_胶囊色卡",
                @"{格式=MM-dd,大小=9,加粗=1}\n"
                 @"{格式=┋,大小=8,字距=0}\n"
                 @"{格式=N1N2,大小=9,加粗=1}\n"
                 @"{换行=1}\n"
                 @"{格式=----------------,大小=11,偏移=-2}\n"
                 @"{换行=1}{格式=⢯,颜色=#cc33cc,大小=18}\n"
                 @"{格式=⣮,偏移=1,颜色=#ffffff,大小=21}\n"
                 @"{格式=       ,大小=7}{格式=⢰,大小=18.2,颜色=#660000,偏移=0}\n"
                 @"{格式=HH:mm,大小=20,加粗=1,颜色=#00ffff,偏移=-1,字距=0.2}"
                 @"{格式=  ,大小=2}{格式=⢱,颜色=#cc33cc,大小=18}\n"
                 @"{格式=⣯ ,大小=22,偏移=-1,字距=-9,颜色=#ffffff}\n"
                 @"{格式=E1,大小=8,加粗=1,偏移=-1,颜色=#ffffff,字距=0.2}",
                outDir);

        // ⑪ ★ 内置「彩色胶囊」样式（v0.9.3 按逐段模型重写）。
        //    期望：底色**贴在写了背景颜色的那一段自己的字上** ——
        //    SC 红底、日期蓝底、E 绿底、倒计时紫底，字号大的时间没有底色。
        //    旧版（空段当起点）在这里只会得到几个空格大小的孤立色块。
        RunCase(@"彩色胶囊_一行两格",
                @"{格式=HH:mm,大小=18,加粗=1,颜色=#ffffff,"
                 "背景颜色=#cd3333,圆角方向=全部,圆角弧度=3,背景左=4,背景右=4,背景上=1,背景下=1}"
                 "{格式= ,大小=10}"
                 "{格式=E1,大小=10,加粗=1,颜色=#ffffff,"
                 "背景颜色=#ff8c00,圆角方向=全部,圆角弧度=3,背景左=4,背景右=4,背景上=1,背景下=1}",
                outDir);

        RunCase(@"彩色胶囊_三行",
                @"{格式=SC,大小=8,颜色=#fffffb,加粗=1,偏移=1.6,"
                 "背景颜色=#d71345,圆角方向=全部,圆角弧度=3,背景左=3,背景右=3,背景上=1.5,背景下=1.5}"
                 "{格式= HH:mm ,大小=15,加粗=0.3,换行=1}"
                 "{格式=MM/dd N1N2,大小=9,加粗=0.5,字距=-0.4,颜色=#fffffb,"
                 "背景颜色=#1e90ff,圆角方向=全部,圆角弧度=3,背景左=4,背景右=4,背景上=1.5,背景下=1.5}"
                 "{格式= ,大小=9}"
                 "{格式=E,大小=8,颜色=#fffffb,偏移=1.2,"
                 "背景颜色=#1EC466,圆角方向=全部,圆角弧度=3,背景左=3,背景右=3,背景上=1.5,背景下=1.5}"
                 "{换行=1}"
                 "{格式=距离NLJR天,大小=8.5,颜色=#fffffb,加粗=0.5,"
                 "背景颜色=#7d26cd,圆角方向=全部,圆角弧度=3,背景左=4,背景右=4,背景上=1.5,背景下=1.5}",
                outDir);

        // ★ 英文语言校验：确认「时间英文」对全部 13 套格式**全局**生效
        //   （时辰 SC、周+E1 组合、周几 E/EEEE、时间状语 a 一律翻英文，不是个别格式）
        printf("\n\n########## 英文语言校验 english=YES ##########\n");
        for (NSInteger pi = 0; pi < 14; pi++) {
            NSString *dsl = [CACTimeDSL presetDSLAtIndex:pi];
            NSString *tag = (pi <= 12) ? [NSString stringWithFormat:@"格式%d", (int)(pi+1)] : @"无格式";
            if (dsl.length == 0) { printf("  [%s] (空)\n", tag.UTF8String); continue; }
            NSAttributedString *ea = [CACTimeDSL attributedFromDSL:dsl date:[NSDate date]
                                              lineSpacing:0.0 alignment:0 baseSize:14.0
                                              defaultColor:nil english:YES calendarEnglish:NO];
            printf("  [%s] %s\n", tag.UTF8String, ea.string.UTF8String);
        }
        printf("\n########## 日历英文校验 calendarEnglish=YES ##########\n");
        for (NSInteger pi = 0; pi < 14; pi++) {
            NSString *dsl = [CACTimeDSL presetDSLAtIndex:pi];
            NSString *tag = (pi <= 12) ? [NSString stringWithFormat:@"格式%d", (int)(pi+1)] : @"无格式";
            if (dsl.length == 0) continue;
            NSAttributedString *ea = [CACTimeDSL attributedFromDSL:dsl date:[NSDate date]
                                              lineSpacing:0.0 alignment:0 baseSize:14.0
                                              defaultColor:nil english:NO calendarEnglish:YES];
            printf("  [%s] %s\n", tag.UTF8String, ea.string.UTF8String);
        }

        printf("\n全部用例跑完。\n");
    }
    return 0;
}
