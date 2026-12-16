//
//  CAStatusBarParser.m
//  CallAssistStatusBar (学习/研究用克隆)
//

#import "CAStatusBarParser.h"
#import "CALunar.h"

UIColor *CAColorFromHex(NSString *hex) {
    if (!hex) return nil;
    NSString *s = [hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (s.length != 6) return nil;
    unsigned int v = 0;
    if ([[NSScanner scannerWithString:s] scanHexInt:&v]) {
        return [UIColor colorWithRed:((v>>16)&0xFF)/255.0
                               green:((v>>8)&0xFF)/255.0
                                blue:(v&0xFF)/255.0 alpha:1.0];
    }
    return nil;
}

// 把 "系统" 解析为系统 tint 色
static UIColor *CASystemTint(void) {
    if (@available(iOS 13.0, *)) {
        return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t){
            return t.userInterfaceStyle == UIUserInterfaceStyleDark
                ? [UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:1.0]
                : [UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:1.0];
        }];
    }
    return [UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:1.0];
}

@implementation CASegment
@end

@implementation CAStatusBarModel

+ (instancetype)modelFromDSL:(NSString *)dsl {
    CAStatusBarModel *m = [CAStatusBarModel new];
    m.align = 1; m.width = 110; m.height = 40; m.lineSpacing = 0;
    m.lunarFestival = @"春节"; m.gregorianFestival = @"情人节";
    NSMutableArray<CASegment *> *segs = [NSMutableArray array];

    if (!dsl || dsl.length == 0) return m;

    // 归一化：换行与 ';' 都作为条目分隔符
    NSString *norm = [[dsl stringByReplacingOccurrencesOfString:@"\n" withString:@";"]
                      stringByReplacingOccurrencesOfString:@"\r" withString:@";"];
    NSArray<NSString *> *items = [norm componentsSeparatedByString:@";"];

    for (NSString *raw in items) {
        NSString *item = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (item.length == 0) continue;

        if ([item hasPrefix:@"{"] && [item hasSuffix:@"}"]) {
            NSString *inner = [item substringWithRange:NSMakeRange(1, item.length - 2)];
            [segs addObject:[self parseSegment:inner]];
        } else if ([item hasPrefix:@"时间整体"] || [item hasPrefix:@"NLJR"] || [item hasPrefix:@"GLJR"]) {
            [self applyGlobal:item toModel:m];
        }
    }
    m.segments = segs;
    return m;
}

+ (CASegment *)parseSegment:(NSString *)inner {
    CASegment *s = [CASegment new];
    s.bgAlpha = 1.0;
    s.cornerDir = CACornerAll;
    s.fontSize = 10;
    s.textColor = [UIColor whiteColor];

    // 统一分隔符：先把中文逗号 ， 规范成英文逗号 ,，再按 , 切分
    NSString *normInner = [inner stringByReplacingOccurrencesOfString:@"，" withString:@","];
    NSArray *parts = [normInner componentsSeparatedByString:@","];

    for (NSString *kv in parts) {
        NSString *t = [kv stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (t.length == 0) continue;
        NSRange eq = [t rangeOfString:@"="];
        if (eq.location == NSNotFound) continue;
        NSString *key = [[t substringToIndex:eq.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSString *val = [[t substringFromIndex:eq.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        [self applyKey:key value:val toSegment:s];
    }
    return s;
}

+ (void)applyKey:(NSString *)key value:(NSString *)val toSegment:(CASegment *)s {
    if ([key isEqualToString:@"格式"]) {
        s.format = val;
    } else if ([key isEqualToString:@"大小"]) {
        s.fontSize = [val doubleValue] ?: 10;
    } else if ([key isEqualToString:@"文字颜色"]) {
        s.textColor = CAColorFromHex(val) ?: s.textColor;
    } else if ([key isEqualToString:@"文字颜色二"]) {
        s.textColor2 = CAColorFromHex(val);
    } else if ([key isEqualToString:@"加粗"]) {
        s.bold = [val doubleValue];
    } else if ([key isEqualToString:@"偏移"]) {
        s.offset = [val doubleValue];
    } else if ([key isEqualToString:@"字距"]) {
        s.kern = [val doubleValue];
    } else if ([key isEqualToString:@"换行"]) {
        s.newline = [val containsString:@"1"];
    } else if ([key isEqualToString:@"背景颜色"]) {
        s.bgColor = CAColorFromHex(val);
    } else if ([key isEqualToString:@"背景颜色二"]) {
        s.bgColor2 = CAColorFromHex(val);
    } else if ([key isEqualToString:@"背景透明"]) {
        s.bgAlpha = [val doubleValue];
        if (s.bgAlpha < 0) s.bgAlpha = 0; if (s.bgAlpha > 1) s.bgAlpha = 1;
    } else if ([key isEqualToString:@"背景左"]) {
        s.bgLeft = [val doubleValue];
    } else if ([key isEqualToString:@"背景右"]) {
        s.bgRight = [val doubleValue];
    } else if ([key isEqualToString:@"背景上"]) {
        s.bgTop = [val doubleValue];
    } else if ([key isEqualToString:@"背景下"]) {
        s.bgBottom = [val doubleValue];
    } else if ([key isEqualToString:@"圆角弧度"]) {
        s.radius = [val doubleValue];
    } else if ([key isEqualToString:@"圆角方向"]) {
        s.cornerDir = [self cornerDirFor:val];
    } else if ([key isEqualToString:@"边框颜色"]) {
        if ([val isEqualToString:@"系统"]) { s.borderColor = CASystemTint(); s.borderSystem = YES; }
        else s.borderColor = CAColorFromHex(val);
    } else if ([key isEqualToString:@"边框大小"]) {
        s.borderSize = [val doubleValue];
    } else if ([key isEqualToString:@"边框透明"]) {
        s.borderAlpha = [val doubleValue];
    }
    // 边框背景 / 其他未知字段忽略
}

+ (CACornerDir)cornerDirFor:(NSString *)val {
    if ([val isEqualToString:@"全部"]) return CACornerAll;
    if ([val isEqualToString:@"左上左下"]) return CACornerTL | CACornerBL;
    if ([val isEqualToString:@"右上右下"]) return CACornerTR | CACornerBR;
    if ([val isEqualToString:@"左上"]) return CACornerTL;
    if ([val isEqualToString:@"右上"]) return CACornerTR;
    if ([val isEqualToString:@"左下"]) return CACornerBL;
    if ([val isEqualToString:@"右下"]) return CACornerBR;
    return CACornerAll;
}

+ (void)applyGlobal:(NSString *)item toModel:(CAStatusBarModel *)m {
    NSRange eq = [item rangeOfString:@"="];
    if (eq.location == NSNotFound) return;
    NSString *key = [[item substringToIndex:eq.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSString *val = [[item substringFromIndex:eq.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

    if ([key isEqualToString:@"时间整体行距"]) m.lineSpacing = [val doubleValue];
    else if ([key isEqualToString:@"时间位置上下"]) m.posY = [val doubleValue];
    else if ([key isEqualToString:@"时间位置左右"]) m.posX = [val doubleValue];
    else if ([key isEqualToString:@"时间整体宽度"]) m.width = [val doubleValue];
    else if ([key isEqualToString:@"时间整体高度"]) m.height = [val doubleValue];
    else if ([key isEqualToString:@"时间对齐方式"]) m.align = [val integerValue];
    else if ([key isEqualToString:@"NLJR"]) {
        // NLJR=春节 或 NLJR=春节:30天（天数部分忽略，动态计算）
        NSArray *sp = [val componentsSeparatedByString:@":"];
        m.lunarFestival = [sp.firstObject stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    } else if ([key isEqualToString:@"GLJR"]) {
        NSArray *sp = [val componentsSeparatedByString:@":"];
        m.gregorianFestival = [sp.firstObject stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    }
}

@end

#pragma mark - 展开器

@implementation CAStatusBarParser

+ (NSString *)weekdayFull:(NSInteger)w { // 1=周日
    NSArray *a = @[@"星期日",@"星期一",@"星期二",@"星期三",@"星期四",@"星期五",@"星期六"];
    if (w < 1 || w > 7) return @"";
    return a[w-1];
}
+ (NSString *)weekdayShort:(NSInteger)w {
    NSArray *a = @[@"周日",@"周一",@"周二",@"周三",@"周四",@"周五",@"周六"];
    if (w < 1 || w > 7) return @"";
    return a[w-1];
}

+ (NSString *)expandFormat:(NSString *)fmt date:(NSDate *)date config:(NSDictionary *)cfg {
    if (!fmt) return @"";
    NSCalendar *g = [NSCalendar currentCalendar];
    NSDateComponents *c = [g components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|
                                      NSCalendarUnitHour|NSCalendarUnitMinute|NSCalendarUnitSecond|
                                      NSCalendarUnitWeekday fromDate:date];
    NSString *(^pad)(NSInteger) = ^(NSInteger v){ return [NSString stringWithFormat:@"%02ld",(long)v]; };
    NSMutableString *s = [fmt mutableCopy];
    void (^rep)(NSString *, NSString *) = ^(NSString *k, NSString *v){
        if (v) [s replaceOccurrencesOfString:k withString:v options:0 range:NSMakeRange(0, s.length)];
    };

    // 替换顺序：长的先替换，避免子串误伤
    rep(@"EEEE", [self weekdayFull:c.weekday]);
    rep(@"E1",   [CALunar solarTerm:date]);
    rep(@"HH",   pad(c.hour));
    rep(@"hh",   pad((c.hour % 12 == 0) ? 12 : c.hour % 12));
    rep(@"mm",   pad(c.minute));
    rep(@"ss",   pad(c.second));
    rep(@"MM",   pad(c.month));
    rep(@"dd",   pad(c.day));
    rep(@"yyyy", [NSString stringWithFormat:@"%04ld",(long)c.year]);
    rep(@"N4",   [NSString stringWithFormat:@"%04ld",(long)c.year]);
    rep(@"N1N2", [CALunar lunarMonthDayString:date]);
    rep(@"N1",   [CALunar lunarMonthName:[CALunar lunarMonth:date] leap:[CALunar lunarLeap:date]]);
    rep(@"N2",   [CALunar lunarDayName:[CALunar lunarDay:date]]);
    rep(@"E",    [self weekdayShort:c.weekday]);
    rep(@"a",    (c.hour < 12 ? @"上午" : @"下午"));
    rep(@"SC",   [CALunar zodiac:date]);

    NSString *nlName = cfg[@"NLJR"] ?: @"春节";
    NSString *glName = cfg[@"GLJR"] ?: @"情人节";
    rep(@"NLJR", [NSString stringWithFormat:@"%ld",(long)[CALunar daysToNextLunarFestival:nlName fromDate:date]]);
    rep(@"GLJR", [NSString stringWithFormat:@"%ld",(long)[CALunar daysToNextGregorianFestival:glName fromDate:date]]);

    return [s copy];
}

@end
