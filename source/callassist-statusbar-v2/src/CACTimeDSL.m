//
//  CACTimeDSL.m
//  CallAssistStatusBar v2
//
//  ★ v0.9.0 —— 严格按原版反汇编重写（用户要求「1:1 复刻原版源码逻辑」）
//
//  与原版逐条对齐的证据（arm64 未重定位 VM 地址）：
//    · 原版自绘 label 类 = 一份 TTTAttributedLabel 分支（父类被改成 UILabel），
//      `-drawBackground:inRect:context:` @ 0xa8dcc，逐句复刻在 CACTimeCanvas.m。
//    · 原版「背景颜色」处理 @ 0x251140 开头：
//          fmov  s8, #1.00000000      ← 默认 alpha = 1.0
//          [背景透明 floatValue] -> s8 ← 有写才覆盖
//      即 `背景透明` 就是 **不透明度 alpha**，默认 1.0（不是「透明度」）。
//    · 原版「格式字典」构造 @ 0x250d20..0x250d80 一次性取出 7 个属性名：
//          TTTBackgroundFillColor / TTTBackgroundCornerRadius / TTTBackgroundLineWidth /
//          TTTBackgroundStrokeColor / TTTBackgroundUIRectCorner / TTTBackgroundFillPadding
//      所以背景是【挂在这一段自己的文字上】的属性，而不是「从这里开始包住后面」。
//    · 字体：`[大小 floatValue]` + `[加粗 floatValue]` -> UIFont 工厂；没写 `加粗`
//      时用 0.5（见 0x250e30 `fmov d1, #0.5`）。`加粗` 直接当字重，不再乘系数。
//    · 字距 -> NSKernAttributeName（0x250fbc 起），偏移 -> 基线偏移。
//
//  ⇒ v0.8.0 / v0.9.0 里的错误，在本轮（v0.9.1）按原版字节逐条改正：
//      ① `格式` 的值**绝不能 trim**。原版只对 `=` 左边的 key 去空格（@0x24fdd8），
//         右边的值原样进 NSDateFormatter。用户的真机格式串
//         `{格式=  周,...}` / `{格式=    MM/dd,...}` / `{格式=   HH:mm:ss,...}`
//         就是靠这些前导空格把文字往右推的；v0.9.0 的 CACTrim 把它们吃掉 → 排版全散。
//      ② 字体不是 `systemFontOfSize:weight:`，是
//         `monospacedDigitSystemFontOfSize:weight:`（@0x30d3e0 的 objc stub 解析结果）。
//      ③ `大小` 缺失 / ≤0 时原版**根本不设字体属性**（@0x250e10 `fcmp s0,#0` 分支），
//         让文字继承外层字体；v0.9.0 硬塞 baseSize 是自造行为。
//      ④ `{换行=1}` 是 `boolValue` 判真后**无条件追加一个 "\n"**（@0x252d88），
//         且这个 "\n" 算在本段 range 内、跟本段文字一起 setAttributes；
//         v0.9.0 的「本行有字才加换行」把 `{格式=A,换行=1}{换行=1}` 压成一行。
//      ⑤ 原版**不删结尾换行**（循环后直接收尾，@0x252e90），v0.9.0 会删 —— 去掉。
//
//  ⇒ v0.8.0 的两处错误在这里被改正（仍然保留）：
//      ① `背景透明` 被写成 `1 - a`，用户设 1 后背景整个消失 —— 现在直接当 alpha。
//      ② 背景被做成「胶囊起点，包住后面所有内容」—— 现在挂在段自己的 CTRun 上，
//         由 CACTimeCanvas 按 TTT 的逐段几何画（CGRectInset(UIEdgeInsetsInsetRect(...))）。
//

#import "CACTimeDSL.h"
#import "CACTimeCanvas.h"      // kCACBg* / kCACStrikeOut 属性名
#import "CALunar.h"
#import "CACBattery.h"
#import "CACPrefs.h"
#import "CAStatusBarParser.h"  // 复用 CAColorFromHex
#import "CACPresets.h"         // 14 个内置预设 DSL（与设置面板长按编辑器共用）

// ★ v0.9.113：版本号由 Makefile 从 control 里读出后注入（-DCAC_VERSION）。
//   兜底值只在脱离 Makefile 单独编译（如语法检查）时出现。
#ifndef CAC_VERSION
#define CAC_VERSION "dev"
#endif

#pragma mark - 小工具

static BOOL CACIsAsciiLetter(unichar c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
}

/// 按「整词」替换：token 前后不能紧邻英文字母。
/// 目的是让 h / a 这类单字母 token 不会误伤用户写的英文。
static void CACReplaceWord(NSMutableString *s, NSString *tok, NSString *val) {
    if (tok.length == 0 || val == nil) return;
    NSInteger i = 0;
    while (i <= (NSInteger)s.length - (NSInteger)tok.length) {
        NSRange r = [s rangeOfString:tok options:0
                               range:NSMakeRange((NSUInteger)i, s.length - (NSUInteger)i)];
        if (r.location == NSNotFound) break;

        BOOL okL = YES, okR = YES;
        if (r.location > 0) okL = !CACIsAsciiLetter([s characterAtIndex:r.location - 1]);
        NSUInteger after = r.location + r.length;
        if (after < s.length) okR = !CACIsAsciiLetter([s characterAtIndex:after]);

        if (okL && okR) {
            [s replaceCharactersInRange:r withString:val];
            i = (NSInteger)r.location + (NSInteger)val.length;
        } else {
            i = (NSInteger)r.location + (NSInteger)r.length;
        }
    }
}

/// 普通替换（token 足够独特，不需要边界判断）
static void CACReplacePlain(NSMutableString *s, NSString *tok, NSString *val) {
    if (tok.length == 0 || val == nil) return;
    [s replaceOccurrencesOfString:tok withString:val options:0
                            range:NSMakeRange(0, s.length)];
}

static NSString *CACPadded(NSInteger v) {
    return [NSString stringWithFormat:@"%02ld", (long)v];
}

/// 去两端空白（含换行）。**只用于「圆角方向 / NLJR」这类中文关键字值**，
/// 绝对不能用在 `格式` 上。
static NSString *CACTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

/// ★★★ 原版 @0x24fdd8（`stringByReplacingOccurrencesOfString:@" " withString:@""`）：
///  `key` 是**去掉全部空格**之后的字符串 —— 用户写 `大小 = 10` 或 `{格式=x, 大小=10}`
///  都能被认出来。
///  ⚠️ 关键在「只对 `=` 左边做这件事」：`=` **右边的值一个字符都不动**。
///  用户的真机格式串里 `格式=  周` / `格式=    MM/dd` / `格式=   HH:mm:ss` 的
///  前导空格是**排版内容**（把文字往右推），`格式=E1 ` 的尾随空格也一样。
///  早先版本在这里做了 trim，把这串格式的空格全吃掉，整块排版就散了。
static NSString *CACStripSpaces(NSString *s) {
    if ([s rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet]].location == NSNotFound) {
        return s;                       // 绝大多数情况没空格，直接返回
    }
    NSMutableString *m = [s mutableCopy];
    [m replaceOccurrencesOfString:@" " withString:@"" options:0 range:NSMakeRange(0, m.length)];
    return m;
}

/// 按不透明度取色；全透明直接返回 nil（等于这段没配背景）。
/// 注意：UIColor 没有公开的 `alpha` 属性，得走 CGColor。
static UIColor *CACAlphaColor(UIColor *c, CGFloat a) {
    if (!c) return nil;
    if (a >= 0.999) return c;
    if (a <= 0.001) return nil;
    CGColorRef cg = c.CGColor;
    if (cg == NULL) return c;
    return [c colorWithAlphaComponent:CGColorGetAlpha(cg) * a];
}

/// 把「全部 / 左上 右上 左下 右下 / 上 下 左 右 / 无」解析成 UIRectCorner
static UIRectCorner CACParseCorners(NSString *v) {
    if (v == nil) return UIRectCornerAllCorners;
    NSString *t = CACTrim(v);
    if (t.length == 0) return UIRectCornerAllCorners;

    if ([t containsString:@"全"] || [t containsString:@"所有"]) return UIRectCornerAllCorners;
    if ([t containsString:@"无"] || [t containsString:@"不"] ||
        [t isEqualToString:@"0"] || [t isEqualToString:@"否"]) return (UIRectCorner)0;

    NSMutableString *s = [t mutableCopy];
    UIRectCorner c = 0;

    struct { NSString *n; UIRectCorner v; } two[] = {
        {@"左上", UIRectCornerTopLeft},
        {@"右上", UIRectCornerTopRight},
        {@"左下", UIRectCornerBottomLeft},
        {@"右下", UIRectCornerBottomRight},
    };
    for (int i = 0; i < 4; i++) {
        if ([s containsString:two[i].n]) {
            c |= two[i].v;
            [s replaceOccurrencesOfString:two[i].n withString:@""
                                  options:0 range:NSMakeRange(0, s.length)];
        }
    }
    if ([s containsString:@"上"] || [s containsString:@"顶"]) c |= (UIRectCornerTopLeft | UIRectCornerTopRight);
    if ([s containsString:@"下"] || [s containsString:@"底"]) c |= (UIRectCornerBottomLeft | UIRectCornerBottomRight);
    if ([s containsString:@"左"]) c |= (UIRectCornerTopLeft | UIRectCornerBottomLeft);
    if ([s containsString:@"右"]) c |= (UIRectCornerTopRight | UIRectCornerBottomRight);

    return c;
}

#pragma mark - 中文词表

static NSString *CACWeekdayShort(NSInteger w) {   // 1 = 周日
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ a = @[@"周日", @"周一", @"周二", @"周三", @"周四", @"周五", @"周六"]; });
    if (w < 1 || w > 7) return @"";
    return a[w - 1];
}

static NSString *CACWeekdayFull(NSInteger w) {
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ a = @[@"星期日", @"星期一", @"星期二", @"星期三", @"星期四", @"星期五", @"星期六"]; });
    if (w < 1 || w > 7) return @"";
    return a[w - 1];
}

static NSString *CACWeekdayDigit(NSInteger w) {   // 周几的「几」
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ a = @[@"日", @"一", @"二", @"三", @"四", @"五", @"六"]; });
    if (w < 1 || w > 7) return @"";
    return a[w - 1];
}

/// 时辰：子时 23-1 … 亥时 21-23
static NSString *CACShichen(NSInteger hour, BOOL firstCharOnly) {
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[@"子", @"丑", @"寅", @"卯", @"辰", @"巳", @"午", @"未", @"申", @"酉", @"戌", @"亥"];
    });
    NSInteger idx = ((hour + 1) / 2) % 12;
    if (idx < 0 || idx > 11) idx = 0;
    NSString *z = a[idx];
    return firstCharOnly ? z : [z stringByAppendingString:@"时"];
}

/// 时间状语（a）—— 原版说明：「a 为凌晨---深夜，例如 a=拂晓」
static NSString *CACDayPeriod(NSInteger h) {
    if (h < 1)  return @"深夜";
    if (h < 3)  return @"凌晨";
    if (h < 5)  return @"拂晓";
    if (h < 7)  return @"黎明";
    if (h < 8)  return @"清晨";
    if (h < 11) return @"上午";
    if (h < 13) return @"中午";
    if (h < 17) return @"下午";
    if (h < 19) return @"黄昏";
    if (h < 21) return @"傍晚";
    if (h < 23) return @"夜晚";
    return @"深夜";
}

/// ★ 英文语言开关用：周几 / 时辰 / 时间状语的英文映射。
///   这些 token 直接在 expandFormat 里按 token 翻（见下方 token 分支），
///   这样「周」(独立段) 与「E1」(另一段，甚至不同行，如格式八) 都能各自翻成英文，
///   不依赖跨元素拼接 —— 所有 13 套格式一律英文化，而不是个别格式。

static NSString *CACWeekdayShortEN(NSInteger w) {
    static NSArray *a; static dispatch_once_t once;
    dispatch_once(&once, ^{ a = @[@"Sun",@"Mon",@"Tue",@"Wed",@"Thu",@"Fri",@"Sat"]; });
    if (w < 1 || w > 7) return @"";
    return a[w - 1];
}
static NSString *CACWeekdayFullEN(NSInteger w) {
    static NSArray *a; static dispatch_once_t once;
    dispatch_once(&once, ^{ a = @[@"Sunday",@"Monday",@"Tuesday",@"Wednesday",@"Thursday",@"Friday",@"Saturday"]; });
    if (w < 1 || w > 7) return @"";
    return a[w - 1];
}
/// 时辰英文（SC / SC1）
static NSString *CACShichenEN(NSInteger hour) {
    static NSArray *a; static dispatch_once_t once;
    dispatch_once(&once, ^{ a = @[@"Zi",@"Chou",@"Yin",@"Mao",@"Chen",@"Si",
                                  @"Wu",@"Wei",@"Shen",@"You",@"Xu",@"Hai"]; });
    NSInteger idx = ((hour + 1) / 2) % 12;
    if (idx < 0 || idx > 11) idx = 0;
    return a[idx];
}
/// 时间状语英文（a）—— 与 CACDayPeriod 同分桶，避免数组越界
static NSString *CACDayPeriodEN(NSInteger h) {
    if (h < 1)  return @"midnight";
    if (h < 3)  return @"pre-dawn";
    if (h < 5)  return @"dawn";
    if (h < 7)  return @"sunrise";
    if (h < 8)  return @"morning";
    if (h < 11) return @"morning";
    if (h < 13) return @"noon";
    if (h < 17) return @"afternoon";
    if (h < 19) return @"dusk";
    if (h < 21) return @"evening";
    if (h < 23) return @"night";
    return @"midnight";
}

#pragma mark - 元素

NSString * const kCACGlyphMarker = @"CACGlyphMarker";

/// 盲文占位符 → role
///   0=⢯左圆角帽 1=⢰矩形块 2=⢱右圆角帽 3=⢟小左帽 4=⢠小右帽 5=⣮竖排「时间」 6=⣯竖排「周」
static NSInteger CACGlyphRole(unichar c) {
    switch (c) {
        case 0x28AF: return 0;   // ⢯
        case 0x28B0: return 1;   // ⢰
        case 0x28B1: return 2;   // ⢱
        case 0x289F: return 3;   // ⢟
        case 0x28A0: return 4;   // ⢠
        case 0x28EE: return 5;   // ⣮
        case 0x28EF: return 6;   // ⣯
        default:     return -1;
    }
}

/// 把本段的盲文占位符挂上 kCACGlyphMarker 标记（payload：role/颜色/字号）。
/// 颜色/字号取本段自己的 文字颜色 / 大小（没写就用兜底色 / 兜底字号）——
/// 与原版预设里「⢯,颜色=#ff6666,大小=20」的语义一致：颜色就是色块的颜色。
/// ★ 同时把盲文字符自己的前景色改成 clearColor：这些字形只是排版占位，
///   墨迹（盲文点）绝不能露出来，图形由 CACTimeCanvas 按标记另画。
static void CACAttachGlyphMarkers(NSMutableAttributedString *m,
                                  NSRange range,
                                  UIColor *color,
                                  CGFloat fallbackSize) {
    if (color == nil) color = [UIColor labelColor];
    NSString *s = m.string;
    for (NSUInteger i = range.location; i < range.location + range.length && i < s.length; i++) {
        NSInteger role = CACGlyphRole([s characterAtIndex:i]);
        if (role < 0) continue;
        NSDictionary *payload = @{
            @"role":  @(role),
            @"color": color,
            @"size":  @(fallbackSize > 0 ? fallbackSize : 14.0),
        };
        NSRange r = NSMakeRange(i, 1);
        [m addAttribute:kCACGlyphMarker value:payload range:r];
        [m addAttribute:NSForegroundColorAttributeName value:[UIColor clearColor] range:r];
    }
}

/// ★ role 7（竖排跟随者）：⣯ 之后的第一个词（通常是 E1 的「一」）改成由画布
///   竖排重画、透明掉原字形 —— 这样「周/一」才能整组居中在色块里（原版截图的样子）。
///   payload 记下原色/原字体，画布用它重画。
static void CACAttachVertFollowers(NSMutableAttributedString *m) {
    NSString *s = m.string;
    NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (NSUInteger i = 0; i < s.length; i++) {
        NSDictionary *mk = [m attribute:kCACGlyphMarker atIndex:i effectiveRange:NULL];
        if (![mk isKindOfClass:[NSDictionary class]] || [mk[@"role"] integerValue] != 6) continue;

        NSUInteger j = i + 1;
        while (j < s.length && [ws characterIsMember:[s characterAtIndex:j]]) j++;
        NSRange fr = NSMakeRange(j, 0);
        while (j + fr.length < s.length) {
            unichar ch = [s characterAtIndex:j + fr.length];
            if ([ws characterIsMember:ch]) break;
            // 别吃掉别的标记（⢟⢠⣯……）
            NSDictionary *ex = [m attribute:kCACGlyphMarker atIndex:j + fr.length effectiveRange:NULL];
            if ([ex isKindOfClass:[NSDictionary class]]) break;
            fr.length++;
        }
        if (fr.length == 0) continue;

        id col = [m attribute:NSForegroundColorAttributeName atIndex:j effectiveRange:NULL];
        id fnt = [m attribute:NSFontAttributeName atIndex:j effectiveRange:NULL];
        NSDictionary *payload = @{
            @"role":  @(7),
            @"color": [col isKindOfClass:[UIColor class]] ? col : [UIColor labelColor],
            @"font":  [fnt isKindOfClass:[UIFont class]] ? fnt : [UIFont systemFontOfSize:9.0],
        };
        [m addAttribute:kCACGlyphMarker value:payload range:fr];
        [m addAttribute:NSForegroundColorAttributeName value:[UIColor clearColor] range:fr];
    }
}

@implementation CACTimeElement
- (instancetype)init {
    if ((self = [super init])) {
        _fontSize    = 0.0;      // 0 = 用兜底字号
        _weight      = 0.0;
        _hasWeight   = NO;
        _kern        = 0.0;
        _offset      = 0.0;
        _breaks      = NO;
        _lines       = 0;
        _borderWidth = 0.0;
        _bgAlpha     = 1.0;      // ★ 原版默认 alpha = 1.0（实心）
        _borderAlpha = 1.0;
        _cornerRadius = 0.0;
        _corners     = UIRectCornerAllCorners;
        _hasCorners  = NO;
        _bgPadding   = UIEdgeInsetsZero;
    }
    return self;
}
@end

#pragma mark - 引擎

@implementation CACTimeDSL

+ (NSArray<NSString *> *)presetTitles {
    // ⚠️ 本数组按**取值索引顺序**：idx 0~12 = 格式一~十三，13 = 格式十四，14 = 无格式，15 = 格式十五，16 = 格式十六
    //    —— 与 kCACPresetDSL / presetDSLAtIndex: 的索引严格一一对应。
    //    ★ v0.9.52 起设置面板的**显示顺序与之不同**：UI 里「格式十五 / 格式十六」排在「无格式」前面
    //      （由 plist CACStatusBarTimers 的 validTitles/validValues 决定），
    //      但取值仍是 格式十五=15 / 格式十六=16 / 无格式=14，用户已存的 timeFormat 语义不变。
    return @[@"格式一", @"格式二", @"格式三", @"格式四", @"格式五",
             @"格式六", @"格式七", @"格式八", @"格式九", @"格式十",
             @"格式十一", @"格式十二", @"格式十三", @"格式十四", @"无格式", @"格式十五", @"格式十六"];
}

+ (NSString *)presetDSLAtIndex:(NSInteger)idx {
    // 原版设置面板里 timeFormatParma 的默认值就是 `{格式=HH:mm,大小=16,加粗=1}`
    // ★ 预设 DSL 统一放在 CACPresets.h（kCACPresetDSL[17]），与设置面板
    //   长按编辑弹窗共用同一份，避免两处各写一份、改一处漏一处。
    if (idx < 0 || idx > 16) return @"";
    return kCACPresetDSL[idx];
}

/// 日历英文：把节日 / 法定节假日中文名换成英文。
/// 与「时间英文」（周几/时辰/状语，已在 expandFormat 内按 token 翻）分开，
/// 受独立的「日历英文语言」开关控制。
/// ⚠️ 长名必须写在短名前面（国庆节 ⊂ 国庆、中秋节 ⊂ 中秋、清明节 ⊂ 清明、
///    圣诞节 ⊂ 圣诞），否则先替换短名会把长名截坏。
static void CACApplyCalendarEnglish(NSMutableString *m) {
    if (m.length == 0) return;
    static NSArray<NSString *> *zh, *en;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        zh = @[@"国庆节",   @"中秋节",     @"清明节",   @"圣诞节",     @"情人节",
               @"春节",     @"元旦",       @"劳动节",   @"端午节",
               @"国庆",     @"中秋",       @"清明",     @"圣诞"];
        en = @[@"National Day", @"Mid-Autumn", @"Qingming", @"Christmas", @"Valentine's Day",
               @"Spring Festival", @"New Year's Day", @"Labour Day", @"Dragon Boat",
               @"National Day", @"Mid-Autumn", @"Qingming", @"Christmas"];
    });
    for (NSUInteger i = 0; i < zh.count; i++) CACReplacePlain(m, zh[i], en[i]);
}

+ (NSArray<CACTimeElement *> *)elementsFromDSL:(NSString *)dsl {
    NSMutableArray<CACTimeElement *> *out = [NSMutableArray array];
    if (![dsl isKindOfClass:[NSString class]] || dsl.length == 0) return out;

    NSUInteger i = 0, n = dsl.length;
    while (i < n) {
        NSRange open = [dsl rangeOfString:@"{" options:0 range:NSMakeRange(i, n - i)];
        if (open.location == NSNotFound) break;
        NSRange close = [dsl rangeOfString:@"}" options:0
                                     range:NSMakeRange(open.location + 1, n - open.location - 1)];
        if (close.location == NSNotFound) break;

        NSString *inner = [dsl substringWithRange:
                           NSMakeRange(open.location + 1, close.location - open.location - 1)];
        CACTimeElement *e = [self elementFromInner:inner];
        if (e) [out addObject:e];
        i = close.location + 1;
    }
    return out;
}

/// 把 `格式=HH:mm,大小=16,加粗=1` 这种内容解析成一个元素
+ (CACTimeElement *)elementFromInner:(NSString *)inner {
    if (inner.length == 0) return nil;
    CACTimeElement *e = [CACTimeElement new];

    // 原版 @0x24fb1c：`stringByReplacingOccurrencesOfString:@"，" withString:@","`
    // 中文逗号当英文逗号用（设置面板里两种都可能出现）
    NSString *norm = [inner stringByReplacingOccurrencesOfString:@"，" withString:@","];
    // 原版 @0x24fc94：`componentsSeparatedByString:@","`
    NSArray<NSString *> *parts = [norm componentsSeparatedByString:@","];

    BOOL hasFormat = NO;
    BOOL hasAnyAttr = NO;
    for (NSString *raw in parts) {
        // 原版 @0x24fd38：分片里没有 `=` 就直接丢 —— 所以 `{周}` 什么也画不出来，
        // 必须写 `{格式=周}`。
        if (![raw containsString:@"="]) continue;
        // 原版 @0x24fd5c：`componentsSeparatedByString:@"="`，并且**只取 index 0 / 1**
        // （多出来的 `=` 及其后面的内容被丢掉，跟原版一致）
        NSArray<NSString *> *kv = [raw componentsSeparatedByString:@"="];
        if (kv.count <= 1) continue;

        NSString *key = CACStripSpaces(kv[0]);   // ★ 只对 key 去空格（原版 @0x24fdd8）
        NSString *val = kv[1];                   // ★ 值原样：前导/尾随空格都是排版内容
        if (key.length == 0) continue;
        hasAnyAttr = YES;

        if ([key isEqualToString:@"格式"]) {
            e.format = val;                 // ★ 一个字符都不动
            hasFormat = YES;
        } else if ([key isEqualToString:@"大小"]) {
            e.fontSize = (CGFloat)[val doubleValue];
        } else if ([key isEqualToString:@"加粗"]) {
            e.weight    = (CGFloat)[val doubleValue];
            e.hasWeight = YES;
        } else if ([key isEqualToString:@"文字颜色"] || [key isEqualToString:@"颜色"]) {
            // 原版文档只写「文字颜色」，但流传的格式串普遍写「颜色」，两个都认
            e.textColor = CAColorFromHex(val);
        } else if ([key isEqualToString:@"文字颜色二"] || [key isEqualToString:@"颜色二"]) {
            e.textColor2 = CAColorFromHex(val);
        } else if ([key isEqualToString:@"背景颜色"] || [key isEqualToString:@"背景色"]) {
            e.bgColor = CAColorFromHex(val);
        } else if ([key isEqualToString:@"背景颜色二"]) {
            e.bgColor2 = CAColorFromHex(val);
        } else if ([key isEqualToString:@"边框颜色"]) {
            e.borderColor = CAColorFromHex(val);
        } else if ([key isEqualToString:@"边框颜色二"]) {
            e.borderColor2 = CAColorFromHex(val);
        } else if ([key isEqualToString:@"边框粗细"] || [key isEqualToString:@"边框大小"]) {
            e.borderWidth = (CGFloat)[val doubleValue];
        } else if ([key isEqualToString:@"背景透明"]) {
            // ★★ 原版 @ 0x251140：`fmov s8,#1.0` 是默认值，`[背景透明 floatValue]` 覆盖它，
            //    它是 **alpha（不透明度）**：1 = 完全不透明、0 = 全透明。
            //    v0.8.0 写成 `1 - a` 是错的 —— 用户设 1 之后背景就消失了。
            CGFloat a = (CGFloat)[val doubleValue];
            if (a < 0) a = 0;
            if (a > 1) a = 1;
            e.bgAlpha = a;
        } else if ([key isEqualToString:@"边框透明"]) {
            CGFloat a = (CGFloat)[val doubleValue];
            if (a < 0) a = 0;
            if (a > 1) a = 1;
            e.borderAlpha = a;
        } else if ([key isEqualToString:@"背景左"]) {
            UIEdgeInsets p = e.bgPadding; p.left  = (CGFloat)[val doubleValue]; e.bgPadding = p;
        } else if ([key isEqualToString:@"背景右"]) {
            UIEdgeInsets p = e.bgPadding; p.right = (CGFloat)[val doubleValue]; e.bgPadding = p;
        } else if ([key isEqualToString:@"背景上"]) {
            UIEdgeInsets p = e.bgPadding; p.top   = (CGFloat)[val doubleValue]; e.bgPadding = p;
        } else if ([key isEqualToString:@"背景下"]) {
            UIEdgeInsets p = e.bgPadding; p.bottom = (CGFloat)[val doubleValue]; e.bgPadding = p;
        } else if ([key isEqualToString:@"圆角方向"]) {
            e.corners = CACParseCorners(val);
            e.hasCorners = YES;
        } else if ([key isEqualToString:@"圆角弧度"]) {
            e.cornerRadius = (CGFloat)[val doubleValue];
        } else if ([key isEqualToString:@"字距"]) {
            e.kern = (CGFloat)[val doubleValue];
        } else if ([key isEqualToString:@"偏移"]) {
            e.offset = (CGFloat)[val doubleValue];
        } else if ([key isEqualToString:@"换行"]) {
            e.breaks = ([val integerValue] >= 1);
        } else if ([key isEqualToString:@"NLJR"]) {
            e.lunarFestival = CACTrim([[val componentsSeparatedByString:@":"] firstObject]);
        } else if ([key isEqualToString:@"GLJR"]) {
            e.gregorianFestival = CACTrim([[val componentsSeparatedByString:@":"] firstObject]);
        }
    }

    if (!hasAnyAttr) return nil;        // 一个 `key=value` 都没有 → 原版字典是空的

    // ── 没写 `格式` 的段 ──
    //    只有 `{换行=1}` 有意义（它自己就是一段「纯换行」）；
    //    其余（如 `{大小=10}`）在原版里就是 format="" → 什么都不画。
    if (!hasFormat) return e.breaks ? e : nil;

    // 原版对 `格式` 的取值等价于 `dict[@"格式"] ?: @""`：空串自然没有字形。
    // ⚠️ `"   "` 这种「只有空格」的格式**不丢弃** —— 原版会老实渲染成一个空格 run。
    if (e.format.length == 0) return nil;
    return e;
}

+ (NSString *)formatDescriptionText {
    // ★ 原版原文（zh_CN.lproj/CallAssistStatusBarTimers.strings 的
    //   TIME_FORMAT_DESCRIPTION_TEXT），逐字照抄，只把开头补一句各 token 的当前取值说明。
    return @"重要说明(自定义时间格式)\n"
            "/*********** 自定义格式关键字 ***********/\n"
            "HH = 24小时    h = 12小时    mm = 分钟\n"
            "MM = 月份                               dd = 日\n"
            "E  = 周几  E1 = 周几的几  EEEE = 星期几\n"
            "N1 = 农历月                       N2 = 农历日\n"
            "a  = 时间状语(如:凌晨 佛晓 黎明 黄昏 正午等)\n"
            "DW = 电池温度    DL = 电池当前电流\n\n"
            "/*********** 格式参数设置***********/\n"
            "{}里面为要显示的内容，可以无限制设置\n"
            "NLJR 为农历节日倒计时天数 例如:NLJR=春节:30天\n"
            "GLJR 为公历节日倒计时天数 例如:GLJR=情人节:30天\n"
            "a 为凌晨---深夜  例如:a=拂晓\n"
            "N 为农历时间  例如:N=冬月初八\n"
            "N1 为农历的月份  例如:N1=冬月\n"
            "N2 为农历的天数  例如:N2=初八\n"
            "N4 为农历的年份  例如:N4=牛\n"
            "SC 为时辰 例如:SC=酉时\n"
            "SC1 为时辰首字 例如:SC1=酉\n\n"
            "大小 = 显示内容的字体大小  例如:大小=12\n\n"
            "文字颜色 = 显示内容的颜色  例如:文字颜色=#ffff00\n\n"
            "支持自适应颜色自定义, 参数为:文字颜色二\n\n"
            "支持自适应背景颜色自定义, 参数为:背景颜色二\n\n"
            "加粗 = 显示内容的粗细，-1至1可调  例如:加粗=0.5\n\n"
            "E1 = 取星期的天数  例如:礼拜E1=礼拜一 周E1=周日\n\n"
            "格式 = 显示的具体内容  例如:格式=MM/dd显示为12/20\n\n"
            "换行 = 增加显示行数  例如:{换行=1}显示1行\n"
            "例如:{换行=1}{换行=1}显示2行\n\n"
            "偏移 = 显示内容的上下距离,正整向上移动，负数向下移动      例如:偏移=8.5\n\n"
            "字距 = 显示内容之间的距离,正负可以调  例如:字距=-0.8\n\n"
            "/*********** 背景与圆角 ***********/\n"
            "背景颜色 = 这一段的底色  例如:背景颜色=#d71345\n"
            "背景左/背景上/背景右/背景下 = 底色相对这一段自己的文字向外扩出的距离\n"
            "      正数=向外扩、负数=向内收  例如:背景右=10\n"
            "圆角方向 = 全部 / 左上 右上 左下 右下 / 上 下 左 右 / 无\n"
            "圆角弧度 = 圆角大小  例如:圆角弧度=3\n"
            "边框颜色 = 描边色  边框粗细 = 描边线宽\n"
            "背景透明 / 边框透明 = 不透明度，0~1，1 = 完全不透明（默认）\n\n"
            "设置样式,多个参数用英文逗号“,”隔开\n"
            "{格式=MM月dd日,大小=12}\n\n"
            "色块与竖排标记(格式十三/自定义盲文在用)：\n"
            "⢯ = 左圆角色块  ⢰ = 矩形色块  ⢱ = 右圆角色块\n"
            "⢟ = 小左色块    ⢠ = 小右色块\n"
            "  色块颜色/大小取本段的 颜色/大小；色块包住自己到下一个色块标记之间的内容\n"
            "⣮ = 竖排「时间」  ⣯ = 竖排「周」(叠在后面 E1 的上方)\n\n"
            "提供一个格式参考：\n"
            "{格式=MM/dd N1N2,大小=9,换行=1}{换行=1}"
            "{格式=HH:mm ,大小=22,加粗=0.5,字距=-0.8}"
            "{格式=E,大小=9,加粗=1,换行=1,偏移=9}"
            "{格式=a,大小=9,加粗=1,偏移=13}";
}

#pragma mark - 渲染

+ (NSAttributedString *)attributedFromDSL:(NSString *)dsl
                                     date:(NSDate *)date
                              lineSpacing:(CGFloat)lineSpacing
                                alignment:(NSInteger)align
                                 baseSize:(CGFloat)baseSize
                             defaultColor:(UIColor *)defColor
                                  english:(BOOL)english
                          calendarEnglish:(BOOL)calendarEnglish {
    NSMutableArray<CACTimeElement *> *els = [[self elementsFromDSL:dsl] mutableCopy];
    if (els.count == 0) return nil;

    if (baseSize <= 0) baseSize = 14.0;

    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay |
                                           NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond |
                                           NSCalendarUnitWeekday)
                                 fromDate:date];

    NSMutableAttributedString *out = [NSMutableAttributedString new];

    for (CACTimeElement *e in els) {
        // ── 本段文字 = `格式` 展开（没写 `格式` 就是空串） ──
        NSString *txt = @"";
        if (e.format.length > 0) {
            txt = [self expandFormat:e.format
                                date:date
                          components:c
                       lunarFestival:e.lunarFestival
                   gregorianFestival:e.gregorianFestival
                            english:english
                    calendarEnglish:calendarEnglish];
        }

        // ── ★★ 原版 @0x252d88：`[换行 boolValue]` 为真就**无条件追加一个 "\n"** ──
        //    · `{换行=1}` 自己就是一段（格式为空 + 换行=1）→ 纯换行；
        //    · `{换行=1}{换行=1}` 两段 → 两个 "\n"（说明文档里写的「显示2行」）；
        //    · 这个 "\n" 算在**本段的 range 内**，会与本段文字一起被 setAttributes
        //      （@0x252dd4 `subs x21, newLen, x27` 的长度就含它）。
        //    ⚠️ v0.9.0 的「上一行有字才加换行」会让 `{格式=A,换行=1}{换行=1}`
        //       少掉一个换行 —— 那是错的。
        if (e.breaks) txt = [txt stringByAppendingString:@"\n"];
        if (txt.length == 0) continue;

        NSMutableDictionary *attrs = [NSMutableDictionary dictionary];

        // ── ★★ 字体：原版 @0x250e10 是 `fcmp s0,#0` → 只有 `大小`>0 才建字体，
        //    否则**连 NSFontAttributeName 都不设**，让文字继承外层字体。 ──
        //    · 工厂方法（@0x30d3e0 的 objc stub）= UIFont
        //      `-monospacedDigitSystemFontOfSize:weight:`（等宽数字！不是 systemFontOfSize:）
        //    · 没写 `加粗` 时字重取 0.5（@0x250e30 `fmov d1, #0.5`）
        if (e.fontSize > 0.0) {
            CGFloat size = e.fontSize;
            if (size < 6)  size = 6;
            if (size > 96) size = 96;
            CGFloat w = e.hasWeight ? e.weight : 0.5;
            if (w < -1) w = -1;
            if (w > 1)  w = 1;
            // ★ USE_NATIVE_FONTS：开 = 用系统原生字体（等宽数字）；
            //   关 = 用跟随系统替换过的常规字体（格式十/格式12 需关闭才生效）
            BOOL useNative = [CACPrefs boolForKey:@"USE_NATIVE_FONTS" def:YES];
            if (useNative) {
                attrs[NSFontAttributeName] =
                    [UIFont monospacedDigitSystemFontOfSize:size weight:w];
            } else {
                attrs[NSFontAttributeName] =
                    [UIFont systemFontOfSize:size weight:w];
            }
        }

        // ── ★★ 前景色兜底：拿不到颜色、或拿到的是「透明色」时退回 labelColor ──
        //    v0.9.1 的「时间透明了，看不到」就是这里少了这层兜底：
        //    hook 那边为了隐藏系统原字，把系统时间 label 的前景色改成了
        //    clearColor；它又把 `lb.textColor` 当默认色传进来 →
        //    第二次刷新开始整段时间被画成透明的（预设 格式一~四 都不写
        //    `文字颜色`，于是**整块时间全看不见**，只讨论视觉上「没了」）。
        UIColor *color = e.textColor ?: defColor;
        if (color == nil || CGColorGetAlpha(color.CGColor) <= 0.01) {
            color = [UIColor labelColor];
        }
        attrs[NSForegroundColorAttributeName] = color;
        if (fabs(e.kern) > 0.0001)   attrs[NSKernAttributeName] = @(e.kern);
        if (fabs(e.offset) > 0.0001) attrs[NSBaselineOffsetAttributeName] = @(e.offset);

        // ── ★ 背景/描边：以原版那 7 个 TTT 属性名挂在【这一段的字】上 ──
        //    由 CACTimeCanvas 按 TTT 的逐 CTRun 几何画出来。
        UIColor *fill   = CACAlphaColor(e.bgColor     ?: e.bgColor2,     e.bgAlpha);
        UIColor *stroke = CACAlphaColor(e.borderColor ?: e.borderColor2, e.borderAlpha);
        if (fill)   attrs[kCACBgFillColor]   = fill;
        if (stroke) attrs[kCACBgStrokeColor] = stroke;
        if (e.borderWidth > 0.0001) attrs[kCACBgLineWidth] = @(e.borderWidth);
        if (!UIEdgeInsetsEqualToEdgeInsets(e.bgPadding, UIEdgeInsetsZero)) {
            attrs[kCACBgFillPadding] = [NSValue valueWithUIEdgeInsets:e.bgPadding];
        }
        if (e.cornerRadius > 0.0001) attrs[kCACBgCornerRadius] = @(e.cornerRadius);
        if (e.hasCorners) attrs[kCACBgUIRectCorner] = @((NSUInteger)e.corners);

        [out appendAttributedString:[[NSAttributedString alloc] initWithString:txt
                                                                   attributes:attrs]];
    // ★ v0.9.8 盲文占位符（⢯⣮⢰⢱⣯⢟⢠）：挂标记，由 CACTimeCanvas 画成
    //   色块 / 竖排文字（原版新版预设的机制，deb 无字体文件可证）。
        CACAttachGlyphMarkers(out,
                              NSMakeRange(out.length - txt.length, txt.length),
                              e.textColor ?: defColor,
                              e.fontSize > 0 ? e.fontSize : baseSize);
    }

    // ★ 日历英文：整段拼好之后统一翻节日名（时间英文的周几/时辰/状语已在
    //   expandFormat 里按 token 翻好，不依赖跨元素拼接，所有格式一律生效）。
    //   节日名（NLJR/GLJR/JR）是单段内的中文，原地替换安全、且保留各段属性。
    if (calendarEnglish) CACApplyCalendarEnglish([out mutableString]);

    // ★ v0.9.8：⣯ 之后的 E1 跟随者（周/一）改成由画布竖排重画、透明原字形，
    //   让「周/一」整组居中在色块里（原版截图的样子）。必须在段落样式之前挂标记。
    CACAttachVertFollowers(out);

    // ★ 原版循环结束后**不删结尾换行**（@0x252e90 直接收尾）——
    //   所以这里也不删；`换行=1` 收尾就老老实实多一个空行。
    if (out.length == 0) return nil;

    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.lineSpacing = lineSpacing;
    // 原版 TIME_ALIGNMENT_TIPS = "0居左,1居中,2居右"
    p.alignment = (align == 0) ? NSTextAlignmentLeft
                : (align == 2) ? NSTextAlignmentRight
                               : NSTextAlignmentCenter;
    p.lineBreakMode = NSLineBreakByClipping;
    [out addAttribute:NSParagraphStyleAttributeName value:p range:NSMakeRange(0, out.length)];

    return out;
}

+ (NSAttributedString *)plain:(NSString *)s size:(CGFloat)size {
    if (size < 6) size = 6;
    return [[NSAttributedString alloc] initWithString:s
                                           attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:size],
                                                        NSForegroundColorAttributeName: [UIColor labelColor]}];
}

#pragma mark - token 展开

+ (NSString *)expandFormat:(NSString *)fmt
                      date:(NSDate *)date
                components:(NSDateComponents *)c
              lunarFestival:(NSString *)nlName
          gregorianFestival:(NSString *)glName
                    english:(BOOL)english
            calendarEnglish:(BOOL)calEn {
    if (fmt.length == 0) return @"";

    NSMutableString *s = [fmt mutableCopy];

    // ══════════════════════════════════════════════════════════════
    // ★★ 替换顺序 = 从长到短，长的必须写在前面！
    //   血的教训：以前把 `N`（农历月日）写在 `NLJR` 前面，
    //   于是 `距离NLJR天` 先被 `N` 吃成 `距离八月初四LJR天`，
    //   用户屏幕上就看到「距离八月初四 LJR 天」这种鬼东西。
    //   凡是「短 token 是长 token 的前缀」的，长的一定要先替换。
    //   （N ⊂ NLJR；N ⊂ N1/N2/N4；E ⊂ E1/EEEE；S ⊂ SC/SC1；G ⊂ GLJR）
    // ══════════════════════════════════════════════════════════════

    // ── 4 字符 ──
    CACReplacePlain(s, @"yyyy", [NSString stringWithFormat:@"%04ld", (long)c.year]);
    CACReplacePlain(s, @"N1N2", [CALunar lunarMonthDayString:date]);
    CACReplacePlain(s, @"EEEE", english ? CACWeekdayFullEN(c.weekday) : CACWeekdayFull(c.weekday));
    if (nlName.length || [s containsString:@"NLJR"]) {
        NSString *ln = nlName.length ? nlName : @"春节";
        NSInteger ld = [CALunar daysToNextLunarFestival:ln fromDate:date];
        CACReplacePlain(s, @"NLJR", ld >= 0 ? [NSString stringWithFormat:@"%@:%ld", ln, (long)ld] : ln);
    }
    if (glName.length || [s containsString:@"GLJR"]) {
        NSString *gn = glName.length ? glName : @"情人节";
        NSInteger gd = [CALunar daysToNextGregorianFestival:gn fromDate:date];
        CACReplacePlain(s, @"GLJR", gd >= 0 ? [NSString stringWithFormat:@"%@:%ld", gn, (long)gd] : gn);
    }

    // ── v0.9.12 法定节假日倒计时（最近两个）──
    //   JR1 = 第 1 个法定节假日名（如「中秋节」）  JR1T = 距它的天数
    //   JR2 = 第 2 个法定节假日名（如「国庆节」）  JR2T = 距它的天数
    //   ⚠️ JR1T/JR2T 必须先于 JR1/JR2 替换（JR1 是 JR1T 的前缀，顺序反了会被吃掉）
    if ([s containsString:@"JR1"] || [s containsString:@"JR2"]) {
        NSArray *jrs = [CALunar nextLegalHolidays:2 fromDate:date];
        NSString *n1 = jrs.count > 0 ? jrs[0][0] : @"节假日";
        NSString *t1 = jrs.count > 0 ? jrs[0][1] : @"0";
        NSString *n2 = jrs.count > 1 ? jrs[1][0] : @"节假日";
        NSString *t2 = jrs.count > 1 ? jrs[1][1] : @"0";
        CACReplacePlain(s, @"JR1T", t1);
        CACReplacePlain(s, @"JR2T", t2);
        CACReplacePlain(s, @"JR1",  n1);
        CACReplacePlain(s, @"JR2",  n2);
    }

    // ── v0.9.50 日历事件（节假日/补班/节气/农历节日，带休/班标记）──
    //   JE1~JE3 = 最近 3 个日历事件串（如「8日休寒露5天」）
    //   ⚠️ 用 JE 前缀而非 JRE，避免与上面 JR1 子串（J-R-1）冲突被误替；
    //      三个令牌互不互为子串，长序号先替也无妨，统一从 JE3→JE1 保序。
    if ([s containsString:@"JE1"] || [s containsString:@"JE2"] || [s containsString:@"JE3"]) {
        NSArray *evs = [CALunar nearestCalendarEvents:3 fromDate:date];
        NSString *(^pick)(NSInteger) = ^NSString *(NSInteger i){
            return (i < (NSInteger)evs.count) ? evs[i] : @"";
        };
        CACReplacePlain(s, @"JE3", pick(2));
        CACReplacePlain(s, @"JE2", pick(1));
        CACReplacePlain(s, @"JE1", pick(0));
    }

    // ── 3 字符 ──
    CACReplacePlain(s, @"SC1",  english ? CACShichenEN(c.hour) : CACShichen(c.hour, YES));

    // ── 2 字符 ──
    CACReplacePlain(s, @"HH",   CACPadded(c.hour));
    CACReplacePlain(s, @"hh",   CACPadded((c.hour % 12 == 0) ? 12 : (c.hour % 12)));
    CACReplacePlain(s, @"mm",   CACPadded(c.minute));
    CACReplacePlain(s, @"ss",   CACPadded(c.second));
    // ★ v0.9.205：MM 的替换**必须放在所有单字符 token 之后**（见函数末尾）。
    //   以前放在这里，生成的 "Nov" 紧接着就被下面的 `N`（农历月日）吃掉首字母 ——
    //   用户看到的就是「ov」。改成最后再换月份，任何 token 都不会碰到它。
    CACReplacePlain(s, @"dd",   CACPadded(c.day));
    CACReplacePlain(s, @"N4",   [CALunar zodiac:date]);
    CACReplacePlain(s, @"N1",   [CALunar lunarMonthName:[CALunar lunarMonth:date]
                                                   leap:[CALunar lunarLeap:date]]);
    CACReplacePlain(s, @"N2",   [CALunar lunarDayName:[CALunar lunarDay:date]]);
    CACReplacePlain(s, @"E1",   english ? CACWeekdayShortEN(c.weekday) : CACWeekdayDigit(c.weekday));
    CACReplacePlain(s, @"SC",   english ? CACShichenEN(c.hour) : CACShichen(c.hour, NO));
    CACReplacePlain(s, @"DW",   [NSString stringWithFormat:@"%.1f", [CACBattery shared].temperature]);
    CACReplacePlain(s, @"DL",   [NSString stringWithFormat:@"%ld", (long)[CACBattery shared].current]);

    // ── 1 字符 ──
    CACReplacePlain(s, @"N",    [CALunar lunarMonthDayString:date]);
    CACReplacePlain(s, @"E",    english ? CACWeekdayShortEN(c.weekday) : CACWeekdayShort(c.weekday));

    // 单字母 token 放最后，并按整词替换（避免误伤用户写的英文）
    CACReplaceWord (s, @"h",    CACPadded((c.hour % 12 == 0) ? 12 : (c.hour % 12)));
    CACReplaceWord (s, @"a",    english ? CACDayPeriodEN(c.hour) : CACDayPeriod(c.hour));

    // ★ 英文开关：去掉中文「周」前缀（E/E1/EEEE 已给出英文周几，避免「周Wed」冗余）
    if (english) CACReplacePlain(s, @"周", @"");

    // ★ v0.9.205：月份放在最后替换。英文缩写 Jan..Dec 里含有会被单字符 token
    //   命中的字母（最典型是 "Nov" 的 N = 农历月日），先换就会变成「ov」。
    if (calEn) {
        static NSArray<NSString *> *mons;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            mons = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun",
                     @"Jul", @"Aug", @"Sep", @"Oct", @"Nov", @"Dec"];
        });
        NSString *mn = (c.month >= 1 && c.month <= 12) ? mons[c.month - 1] : CACPadded(c.month);
        CACReplacePlain(s, @"MM", mn);
    } else {
        CACReplacePlain(s, @"MM", CACPadded(c.month));
    }

    return s;
}

@end
