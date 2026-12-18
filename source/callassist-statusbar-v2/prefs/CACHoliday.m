//
//  CACHoliday.m
//  CallAssist 状态栏与图标 —— 纪念日 / 考试 管理（设置侧）
//
//  ★ 0.9.362 重写
//  ────────────────────────────────────────────────────────────────
//  数据域 com.zhuifeng.dateinfo：
//    CACHolidays = @[ @{ name, date:"yyyy-MM-dd", type, tag, note, yearly,
//                        remind, time:"HH:mm", alarm, rangeEnd, theme, opacity } ]
//    CACHTags    = @[ @{ name, color:"RRGGBB" } ]
//
//  type：生日 / 纪念日 / 考试 / 其他
//    · 考试 → 可设「结束日期」，区间内每天按提醒时间提醒
//    · 任何类型都能开「到点提醒」+「闹钟响铃」
//  tag：显示用的彩带标签，颜色来自 CACHTags（可在「标签管理」里增删改）
//  theme / opacity：详情面板的主题与透明度
//

#import "CACPrefsShim.h"
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <math.h>

static NSString *const kCACHoliDomain = @"com.zhuifeng.dateinfo";
static NSString *const kCACHoliKey    = @"CACHolidays";
static NSString *const kCACHTagKey    = @"CACHTags";
static NSString *const kCACHoliNotify = @"com.zhuifeng.dateinfo/Changed";

static NSString *const kCACHSTypeBirth = @"生日";
static NSString *const kCACHSTypeMemo  = @"纪念日";
static NSString *const kCACHSTypeExam  = @"考试";
static NSString *const kCACHSTypeOther = @"其他";
static NSString *const kCACHSTypes[] = { @"生日", @"纪念日", @"考试", @"其他" };

#pragma mark - 颜色 / 标签

static UIColor *CACHSColorFromHex(NSString *hex) {
    if (![hex isKindOfClass:[NSString class]]) return [UIColor systemGrayColor];
    NSString *s = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (s.length != 6) return [UIColor systemGrayColor];
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&v]) return [UIColor systemGrayColor];
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0
                           alpha:1.0];
}

static NSArray *CACHSDefaultTags(void) {
    return @[ @{ @"name": @"生日",   @"color": @"FF9F0A" },
              @{ @"name": @"纪念日", @"color": @"FF375F" },
              @{ @"name": @"考试",   @"color": @"0A84FF" },
              @{ @"name": @"旅行",   @"color": @"30D158" },
              @{ @"name": @"工作",   @"color": @"BF5AF2" },
              @{ @"name": @"其他",   @"color": @"8E8E93" },
              @{ @"name": @"家人",   @"color": @"00C7BE" },
              @{ @"name": @"宠物",   @"color": @"FF6B9D" },
              @{ @"name": @"毕业",   @"color": @"5E5CE6" },
              @{ @"name": @"购房",   @"color": @"A2845E" },
              @{ @"name": @"健康",   @"color": @"34C759" } ];
}

static void CACHSWriteArray(NSArray *arr, NSString *key) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)(arr ?: @[]),
                             (__bridge CFStringRef)kCACHoliDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCACHoliDomain);
}

static NSArray *CACHSReadArray(NSString *key) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCACHoliDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)kCACHoliDomain);
    NSArray *out = nil;
    if (v) {
        if (CFGetTypeID(v) == CFArrayGetTypeID()) out = [(__bridge NSArray *)v copy];
        CFRelease(v);
    }
    return out ?: @[];
}

static NSMutableArray *CACHSLoadTags(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (id it in CACHSReadArray(kCACHTagKey)) {
        if (![it isKindOfClass:[NSDictionary class]]) continue;
        NSString *name = [it[@"name"] isKindOfClass:[NSString class]] ? it[@"name"] : nil;
        if (name.length == 0) continue;
        NSString *color = [it[@"color"] isKindOfClass:[NSString class]] ? it[@"color"] : @"8E8E93";
        [out addObject:[@{ @"name": name, @"color": color } mutableCopy]];
    }
    if (out.count == 0) {
        out = [CACHSDefaultTags() mutableCopy];
        CACHSWriteArray(out, kCACHTagKey);
    } else {
        // ★ 0.9.363：内置模板从 6 个加到 11 个。
        //   老用户本地已存着 6 个，这里按名字补齐缺失的模板（不会覆盖自定义标签/改过的颜色）。
        NSMutableSet *have = [NSMutableSet set];
        for (NSDictionary *d in out) if (d[@"name"]) [have addObject:d[@"name"]];
        BOOL added = NO;
        for (NSDictionary *d in CACHSDefaultTags()) {
            if (![have containsObject:d[@"name"]]) { [out addObject:[d mutableCopy]]; added = YES; }
        }
        if (added) CACHSWriteArray(out, kCACHTagKey);
    }
    return out;
}

static void CACHSaveTags(NSArray *tags) {
    CACHSWriteArray(tags, kCACHTagKey);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kCACHoliNotify,
                                         NULL, NULL, true);
}

static UIColor *CACHSColorForTag(NSString *name) {
    for (NSDictionary *t in CACHSLoadTags()) {
        if ([t[@"name"] isEqualToString:name ?: @""]) return CACHSColorFromHex(t[@"color"]);
    }
    if ([name isEqualToString:kCACHSTypeExam])  return [UIColor systemBlueColor];
    if ([name isEqualToString:kCACHSTypeBirth]) return [UIColor systemOrangeColor];
    if ([name isEqualToString:kCACHSTypeMemo])  return [UIColor systemPinkColor];
    return [UIColor systemGrayColor];
}

/// 没填 tag 时按 type 兜底
static NSString *CACHSTagOf(NSDictionary *h) {
    NSString *tag = [h[@"tag"] isKindOfClass:[NSString class]] ? h[@"tag"] : nil;
    if (tag.length) return tag;
    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : kCACHSTypeMemo;
    return type.length ? type : kCACHSTypeMemo;
}

#pragma mark - 主题

static NSArray<NSString *> *CACHSThemeNames(void) {
    return @[ @"深色玻璃", @"浅色玻璃", @"午夜蓝", @"霓虹",
              @"纸质", @"森林绿", @"樱花粉", @"液态玻璃" ];
}

static UIColor *CACHSThemeSwatch(NSInteger i) {
    switch (i) {
        case 1:  return [UIColor colorWithWhite:0.93 alpha:1.0];
        case 2:  return [UIColor colorWithRed:0.06 green:0.12 blue:0.24 alpha:1.0];
        case 3:  return [UIColor colorWithRed:0.0  green:0.85 blue:1.0  alpha:1.0];
        case 4:  return [UIColor colorWithRed:0.96 green:0.94 blue:0.90 alpha:1.0];
        case 5:  return [UIColor colorWithRed:0.10 green:0.32 blue:0.22 alpha:1.0];
        case 6:  return [UIColor colorWithRed:1.0  green:0.75 blue:0.84 alpha:1.0];
        case 7:  return [UIColor colorWithRed:0.72 green:0.85 blue:1.0  alpha:1.0];
        default: return [UIColor colorWithWhite:0.16 alpha:1.0];
    }
}

#pragma mark - 0.9.384 卡片背景预设（渐变图片，不依赖外部素材）

static NSArray<NSString *> *CACHSBGNames(void) {
    return @[ @"默认色", @"晚霞", @"海湾", @"森林", @"樱粉", @"星河", @"日落", @"极光", @"奶油" ];
}

static NSArray<NSArray<NSString *> *> *CACHSBGHexes(void) {
    return @[ @[],
              @[ @"FF6B6B", @"FF9E7A", @"FFC371" ],
              @[ @"2E3192", @"1BFFFF", @"4FACFE" ],
              @[ @"0F2027", @"2C5364", @"34A853" ],
              @[ @"FF5F8F", @"FF99AC", @"FFC2D1" ],
              @[ @"1A1B4B", @"5B2E91", @"C33764" ],
              @[ @"FF512F", @"DD2476", @"FF8A00" ],
              @[ @"00C9A7", @"4B6CB7", @"182848" ],
              @[ @"F6D365", @"FDA085", @"F8B195" ] ];
}

static UIImage *CACHSBGImage(NSInteger idx) {
    NSArray *hex = (idx >= 1 && idx < (NSInteger)CACHSBGHexes().count) ? CACHSBGHexes()[idx] : nil;
    if (!hex.count) return nil;
    static NSCache *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [[NSCache alloc] init]; });
    NSString *key = [NSString stringWithFormat:@"hsbg-%ld", (long)idx];
    UIImage *cached = [cache objectForKey:key];
    if (cached) return cached;

    CGSize sz = CGSizeMake(480, 260);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 2.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        NSArray *colors = @[ CACHSColorFromHex(hex[0]), CACHSColorFromHex(hex[1]),
                             CACHSColorFromHex(hex.count > 2 ? hex[2] : hex[1]) ];
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        NSArray *cf = @[ (__bridge id)[colors[0] CGColor],
                         (__bridge id)[colors[1] CGColor],
                         (__bridge id)[colors[2] CGColor] ];
        CGGradientRef grad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cf, NULL);
        CGContextDrawLinearGradient(c, grad, CGPointMake(0, 0), CGPointMake(sz.width, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(space);
        // 柔和光斑，让纯渐变更有「图片」质感
        CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:1.0 alpha:0.16].CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(sz.width * 0.56, -40, 220, 220));
        CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:1.0 alpha:0.09].CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(-50, sz.height * 0.50, 190, 190));
        CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:0.0 alpha:0.12].CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(sz.width * 0.35, sz.height * 0.55, 160, 160));
        // 底部轻微压暗，保证白字可读
        CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:0.0 alpha:0.18].CGColor);
        CGContextFillRect(c, CGRectMake(0, sz.height * 0.62, sz.width, sz.height * 0.38));
    }];
    if (img) [cache setObject:img forKey:key];
    return img;
}

/// 详情 / 预览用：把卡片底色或预设背景图应用到容器
static void CACHSApplyCardBG(UIView *container, NSDictionary *h, UIColor *fallback) {
    NSInteger preset = [h[@"bgPreset"] integerValue];
    UIImage *img = preset > 0 ? CACHSBGImage(preset) : nil;
    if (img) {
        container.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1.0];
        UIImageView *iv = [container viewWithTag:8931];
        if (!iv) {
            iv = [[UIImageView alloc] initWithFrame:container.bounds];
            iv.tag = 8931;
            iv.contentMode = UIViewContentModeScaleAspectFill;
            iv.clipsToBounds = YES;
            iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [container insertSubview:iv atIndex:0];
        }
        iv.image = img;
        iv.hidden = NO;
    } else {
        UIImageView *iv = [container viewWithTag:8931];
        iv.hidden = YES;
        container.backgroundColor = fallback ?: [UIColor colorWithWhite:0.16 alpha:1.0];
    }
}

#pragma mark - 0.9.384 地图导航（高德 / 百度 / 苹果地图 / 其他）

static void CACHSOpenMap(NSString *address, NSString *title, UIViewController *host) {
    NSString *addr = [address stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (addr.length == 0) return;
    NSString *q = [addr stringByAddingPercentEncodingWithAllowedCharacters:
                   [NSCharacterSet URLQueryAllowedCharacterSet]] ?: addr;
    NSString *dest = title.length ? [title stringByAppendingFormat:@" %@", addr] : addr;
    NSString *dq = [dest stringByAddingPercentEncodingWithAllowedCharacters:
                    [NSCharacterSet URLQueryAllowedCharacterSet]] ?: q;

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"选择导航地图"
                                                                   message:addr
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *rows = @[
        @[ @"高德地图", [NSString stringWithFormat:@"iosamap://path?sourceApplication=Assit&dname=%@&dev=0&t=0", dq], @"com.autonavi.amap" ],
        @[ @"百度地图", [NSString stringWithFormat:@"baidumap://map/geocoder?address=%@&src=ios.assit", q], @"com.baidu.BaiduMap" ],
        @[ @"苹果地图", [NSString stringWithFormat:@"http://maps.apple.com/?q=%@", q], @"com.apple.Maps" ],
        @[ @"其他地图（复制地址）", @"", @"" ],
    ];
    for (NSArray *row in rows) {
        [sheet addAction:[UIAlertAction actionWithTitle:row[0] style:UIAlertActionStyleDefault
                                               handler:^(UIAlertAction *act) {
            (void)act;
            NSString *urlStr = row[1];
            if (urlStr.length == 0) {
                UIPasteboard.generalPasteboard.string = addr;
                return;
            }
            NSURL *u = [NSURL URLWithString:urlStr];
            if (!u) return;
            [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:^(BOOL ok) {
                if (ok) return;
                UIPasteboard.generalPasteboard.string = addr;
                dispatch_async(dispatch_get_main_queue(), ^{
                    UIAlertController *a = [UIAlertController
                        alertControllerWithTitle:@"未安装对应地图"
                                         message:[NSString stringWithFormat:@"已复制地址：%@", addr]
                                  preferredStyle:UIAlertControllerStyleAlert];
                    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
                    [host presentViewController:a animated:YES completion:nil];
                });
            }];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = host.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(host.view.bounds),
                                                                 CGRectGetMidY(host.view.bounds), 1, 1);
    [host presentViewController:sheet animated:YES completion:nil];
}

#pragma mark - 数据

static NSMutableArray *CACHSLoad(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (id it in CACHSReadArray(kCACHoliKey)) {
        if ([it isKindOfClass:[NSDictionary class]]) [out addObject:[it mutableCopy]];
    }
    return out;
}

static void CACHSave(NSArray *arr) {
    CACHSWriteArray(arr, kCACHoliKey);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kCACHoliNotify,
                                         NULL, NULL, true);
}

static NSDateFormatter *CACHSDayFmt(void) {
    static NSDateFormatter *f = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"yyyy-MM-dd";
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        f.timeZone = [NSTimeZone localTimeZone];
    });
    return f;
}

/// 考试区间滚动：每年重复时把起止日期一起滚到今年/明年，避免只滚开始日。
static void CACHSRollExamRange(NSDate *d, NSDate *rangeEnd, BOOL yearly,
                               NSDate **outS, NSDate **outE) {
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *today = [cal startOfDayForDate:[NSDate date]];
    NSDate *s0 = [cal startOfDayForDate:d];
    NSDate *e0 = [cal startOfDayForDate:rangeEnd];
    if (yearly && s0 && e0) {
        NSDateComponents *sc = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:s0];
        NSDateComponents *ec = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:e0];
        NSInteger baseY = sc.year;
        for (NSInteger add = 0; add < 100; add++) {
            sc.year = baseY + add;
            ec.year = baseY + add;
            NSDate *ss = [cal dateFromComponents:sc];
            NSDate *ee = [cal dateFromComponents:ec];
            if (ss && ee && [ee compare:today] != NSOrderedAscending) { s0 = ss; e0 = ee; break; }
        }
    }
    if (outS) *outS = s0;
    if (outE) *outE = e0;
}

static NSInteger CACHSDays(NSDictionary *h) {
    NSDate *d = [CACHSDayFmt() dateFromString:h[@"date"] ?: @""];
    if (!d) return NSIntegerMax;
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *today = [cal startOfDayForDate:[NSDate date]];
    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @"";
    NSString *re = [h[@"rangeEnd"] isKindOfClass:[NSString class]] ? h[@"rangeEnd"] : nil;
    NSDate *rangeEnd = re.length ? [CACHSDayFmt() dateFromString:re] : nil;
    BOOL yearly = [h[@"yearly"] boolValue];

    if ([type isEqualToString:kCACHSTypeExam] && rangeEnd) {
        NSDate *s0 = nil, *e0 = nil;
        CACHSRollExamRange(d, rangeEnd, yearly, &s0, &e0);
        if (s0 && [today compare:s0] == NSOrderedAscending) {
            return (NSInteger)([s0 timeIntervalSinceDate:today] / 86400.0 + 0.5);
        }
        if (e0 && [today compare:e0] != NSOrderedDescending) {
            return 0;                       // 考试进行中（含开始/结束当天）
        }
        if (e0) {
            NSInteger passed = (NSInteger)([today timeIntervalSinceDate:e0] / 86400.0 + 0.5);
            return -(passed > 0 ? passed : 1);
        }
    }

    NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                 fromDate:d];
    if (yearly) {
        NSInteger y = [cal component:NSCalendarUnitYear fromDate:today];
        c.year = y;
        NSDate *cand = [cal dateFromComponents:c];
        if ([cand compare:today] == NSOrderedAscending) {
            c.year = y + 1;
            cand = [cal dateFromComponents:c];
        }
        d = cand;
    }
    NSDate *dd = [cal startOfDayForDate:d];
    if ([dd compare:today] == NSOrderedAscending) {
        NSInteger passed = (NSInteger)([today timeIntervalSinceDate:dd] / 86400.0 + 0.5);
        return -(passed > 0 ? passed : 1);
    }
    return (NSInteger)([dd timeIntervalSinceDate:today] / 86400.0 + 0.5);
}

static NSString *CACHSSubtitle(NSDictionary *h) {
    NSDate *d = [CACHSDayFmt() dateFromString:h[@"date"] ?: @""];
    NSDateFormatter *show = [[NSDateFormatter alloc] init];
    show.dateFormat = @"yyyy年M月d日";
    NSString *ds = d ? [show stringFromDate:d] : @"—";

    NSString *re = [h[@"rangeEnd"] isKindOfClass:[NSString class]] ? h[@"rangeEnd"] : nil;
    NSDate *ed = re.length ? [CACHSDayFmt() dateFromString:re] : nil;
    if (ed) {
        NSDateFormatter *md = [[NSDateFormatter alloc] init];
        md.dateFormat = @"M月d日";
        ds = [NSString stringWithFormat:@"%@ - %@", ds, [md stringFromDate:ed]];
    }

    NSInteger days = CACHSDays(h);
    NSString *tail = nil;
    BOOL exam = [h[@"type"] isKindOfClass:[NSString class]] &&
                [h[@"type"] isEqualToString:kCACHSTypeExam];
    if (days == NSIntegerMax) tail = @"日期无效";
    else if (days == 0) tail = @"就是今天";
    else if (days < 0) {
        tail = exam ? [NSString stringWithFormat:@"已结束 %ld 天", (long)-days]
                    : [NSString stringWithFormat:@"已过去 %ld 天", (long)-days];
    } else tail = [NSString stringWithFormat:@"%ld 天后", (long)days];

    NSString *note = [h[@"note"] isKindOfClass:[NSString class]] ? h[@"note"] : @"";
    if (note.length) return [NSString stringWithFormat:@"%@ · %@ · %@", ds, tail, note];
    return [NSString stringWithFormat:@"%@ · %@", ds, tail];
}

#pragma mark - 彩带标签

/// 列表 / 表单里用的彩带标签：左端内凹、右端尖角，白字。
@interface CACHSRibbonView : UIView
@property (nonatomic, copy)   NSString *text;
@property (nonatomic, strong) UIColor  *fill;
@end

@implementation CACHSRibbonView

- (void)setText:(NSString *)text {
    _text = [text copy];
    [self setNeedsDisplay];
}

- (void)setFill:(UIColor *)fill {
    _fill = fill;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGFloat w = CGRectGetWidth(rect), h = CGRectGetHeight(rect);
    if (w < 4 || h < 4) return;

    CGFloat tip  = MIN(6.0, w * 0.22);      // 右端尖角
    CGFloat notch = MIN(4.0, w * 0.14);     // 左端内凹

    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(notch, 0)];
    [p addLineToPoint:CGPointMake(w - tip, 0)];
    [p addLineToPoint:CGPointMake(w, h / 2.0)];
    [p addLineToPoint:CGPointMake(w - tip, h)];
    [p addLineToPoint:CGPointMake(notch, h)];
    [p addLineToPoint:CGPointMake(0, h / 2.0)];
    [p closePath];

    [(self.fill ?: [UIColor systemGrayColor]) setFill];
    [p fill];

    NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
    ps.alignment = NSTextAlignmentCenter;
    NSDictionary *attrs = @{
        NSFontAttributeName: [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold],
        NSForegroundColorAttributeName: [UIColor whiteColor],
        NSParagraphStyleAttributeName: ps,
    };
    CGRect tr = CGRectMake(notch + 1.0, (h - 13.0) / 2.0 + 0.5, w - tip - notch - 2.0, 13.0);
    [self.text ?: @"" drawInRect:tr withAttributes:attrs];
}

@end

/// 按文字宽度算彩带尺寸
static CGSize CACHSRibbonSize(NSString *text) {
    NSDictionary *attrs = @{ NSFontAttributeName: [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold] };
    CGSize ts = [(text ?: @"") sizeWithAttributes:attrs];
    return CGSizeMake(ceil(ts.width) + 16.0, 18.0);
}

#pragma mark - 编辑表单

@interface CACHTagManager : UITableViewController
@property (nonatomic, copy) void (^onChange)(void);
@end

/// 0.9.384：自定义「常用」（在管理页「常用」里新增的类型/模板）
static NSArray<NSDictionary *> *CACHSCommonCustom(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (id it in CACHSReadArray(@"CACHSCommon")) {
        if (![it isKindOfClass:[NSDictionary class]]) continue;
        NSString *name = [it[@"name"] isKindOfClass:[NSString class]] ? it[@"name"] : nil;
        if (name.length == 0) continue;
        NSInteger idx = 1;
        id tv = it[@"type"];
        if ([tv isKindOfClass:[NSNumber class]]) {
            idx = [tv integerValue];
        } else {
            NSString *type = [tv isKindOfClass:[NSString class]] ? tv : kCACHSTypeMemo;
            for (NSInteger i = 0; i < 4; i++) if ([type isEqualToString:kCACHSTypes[i]]) { idx = i; break; }
        }
        if (idx < 0 || idx >= 4) idx = 1;
        NSString *type = kCACHSTypes[idx];
        NSString *tag = [it[@"tag"] isKindOfClass:[NSString class]] && [it[@"tag"] length]
                      ? it[@"tag"] : type;
        [out addObject:@{ @"name": name, @"tag": tag, @"type": @(idx), @"custom": @YES }];
    }
    return out;
}

static void CACHSaveCommonCustom(NSArray *items) {
    CACHSWriteArray(items ?: @[], @"CACHSCommon");
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kCACHoliNotify, NULL, NULL, true);
}

/// 0.9.380：参考「纪念日」App 的「期待，从今天开始！」常用模板
static NSArray<NSDictionary *> *CACHSQuickTemplates(void) {
    NSArray *builtin = @[
        @{ @"name": @"我的生日",   @"tag": @"生日",   @"type": @0 },
        @{ @"name": @"妈妈生日",   @"tag": @"生日",   @"type": @0 },
        @{ @"name": @"爸爸生日",   @"tag": @"生日",   @"type": @0 },
        @{ @"name": @"宝宝生日",   @"tag": @"生日",   @"type": @0 },
        @{ @"name": @"恋爱",       @"tag": @"纪念日", @"type": @1 },
        @{ @"name": @"毕业",       @"tag": @"毕业",   @"type": @1 },
        @{ @"name": @"考研",       @"tag": @"考试",   @"type": @2 },
        @{ @"name": @"考公",       @"tag": @"考试",   @"type": @2 },
        @{ @"name": @"去旅游",     @"tag": @"旅行",   @"type": @1 },
        @{ @"name": @"六级考试",   @"tag": @"考试",   @"type": @2 },
        @{ @"name": @"四级考试",   @"tag": @"考试",   @"type": @2 },
        @{ @"name": @"第一次见面", @"tag": @"纪念日", @"type": @1 },
        @{ @"name": @"第一次牵手", @"tag": @"纪念日", @"type": @1 },
        @{ @"name": @"高考",       @"tag": @"考试",   @"type": @2 },
        @{ @"name": @"开学",       @"tag": @"纪念日", @"type": @1 },
    ];
    NSArray *custom = CACHSCommonCustom();
    if (custom.count == 0) return builtin;
    return [custom arrayByAddingObjectsFromArray:builtin];
}

static NSString *CACHSTypeIcon(NSInteger idx);

static NSString *CACHSTemplateSymbol(NSDictionary *tpl) {
    NSString *tag = tpl[@"tag"] ?: @"";
    if ([tag isEqualToString:@"旅行"]) return @"tram.fill";
    if ([tag isEqualToString:@"毕业"]) return @"graduationcap.fill";
    if ([tag isEqualToString:@"生日"]) return @"gift.fill";
    if ([tag isEqualToString:@"考试"]) return @"pencil.and.ruler.fill";
    return CACHSTypeIcon([tpl[@"type"] integerValue]);
}

#pragma mark - 常用模板底部弹层

@interface CACHSTemplateSheet : UIView
@property (nonatomic, copy) void (^onPick)(NSDictionary *tpl);
@property (nonatomic, copy) void (^onClose)(void);
- (instancetype)initWithSelectedIndex:(NSInteger)idx
                                 pick:(void (^)(NSDictionary *tpl))pick
                                close:(void (^)(void))close;
- (void)showInView:(UIView *)host;
- (void)dismissAnimated;
@end

@implementation CACHSTemplateSheet {
    UIView *_dim;
    UIView *_sheet;
    UIScrollView *_scroll;
    NSMutableArray<UIButton *> *_chips;
    NSInteger _selectedIndex;
    CGFloat _sheetH;
    BOOL _dismissing;
}

- (instancetype)initWithSelectedIndex:(NSInteger)idx
                                 pick:(void (^)(NSDictionary *tpl))pick
                                close:(void (^)(void))close {
    if ((self = [super initWithFrame:CGRectZero])) {
        _selectedIndex = idx;
        self.onPick = pick;
        self.onClose = close;
        self.backgroundColor = [UIColor clearColor];

        _dim = [[UIView alloc] initWithFrame:CGRectZero];
        _dim.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.42];
        _dim.alpha = 0;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                              action:@selector(dismissAnimated)];
        [_dim addGestureRecognizer:tap];
        [self addSubview:_dim];

        _sheet = [[UIView alloc] initWithFrame:CGRectZero];
        _sheet.backgroundColor = [UIColor systemBackgroundColor];
        _sheet.layer.cornerRadius = 22;
        _sheet.layer.cornerCurve = kCACornerCurveContinuous;
        _sheet.layer.shadowColor = [UIColor blackColor].CGColor;
        _sheet.layer.shadowOpacity = 0.18;
        _sheet.layer.shadowRadius = 14;
        _sheet.layer.shadowOffset = CGSizeMake(0, -4);
        [self addSubview:_sheet];

        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(20, 18, 260, 30)];
        title.text = @"期待，从今天开始！";
        title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
        title.textColor = [UIColor labelColor];
        [_sheet addSubview:title];

        UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(20, 50, 300, 20)];
        subtitle.text = @"选一个常用模板，日期与提醒仍可继续修改";
        subtitle.font = [UIFont systemFontOfSize:12.5];
        subtitle.textColor = [UIColor secondaryLabelColor];
        [_sheet addSubview:subtitle];

        UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
        close.frame = CGRectMake(CGRectGetWidth([UIScreen mainScreen].bounds) - 58, 18, 36, 36);
        [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
        close.tintColor = [UIColor secondaryLabelColor];
        close.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        close.layer.cornerRadius = 18;
        close.layer.cornerCurve = kCACornerCurveContinuous;
        [close addTarget:self action:@selector(dismissAnimated) forControlEvents:UIControlEventTouchUpInside];
        close.accessibilityIdentifier = @"templateClose";
        [_sheet addSubview:close];

        _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
        _scroll.showsVerticalScrollIndicator = NO;
        _scroll.alwaysBounceVertical = YES;
        [_sheet addSubview:_scroll];

        _chips = [NSMutableArray array];
    }
    return self;
}

- (void)showInView:(UIView *)host {
    if (!host) return;
    CGFloat W = CGRectGetWidth(host.bounds);
    CGFloat H = CGRectGetHeight(host.bounds);
    self.frame = host.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dim.frame = self.bounds;
    _sheetH = MIN(540.0, MAX(360.0, H - 90.0));
    _sheet.frame = CGRectMake(0, H, W, _sheetH);
    _scroll.frame = CGRectMake(0, 86, W, _sheetH - 102);

    [self buildChipsWithWidth:W];
    [host addSubview:self];
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self->_dim.alpha = 1;
        self->_sheet.frame = CGRectMake(0, H - self->_sheetH, W, self->_sheetH);
    } completion:nil];
}

- (void)buildChipsWithWidth:(CGFloat)W {
    for (UIButton *b in _chips) [b removeFromSuperview];
    [_chips removeAllObjects];

    CGFloat gap = 10.0;
    CGFloat chipW = (W - 32.0 - gap * 2.0) / 3.0;
    CGFloat chipH = 76.0;
    NSArray *tpls = CACHSQuickTemplates();
    for (NSInteger i = 0; i < (NSInteger)tpls.count; i++) {
        NSInteger row = i / 3;
        NSInteger col = i % 3;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(16 + col * (chipW + gap), 8 + row * (chipH + gap), chipW, chipH);
        b.tag = i;
        b.layer.cornerRadius = 16;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.layer.borderWidth = 1.0;
        [b addTarget:self action:@selector(pickTapped:) forControlEvents:UIControlEventTouchUpInside];

        UIImageView *icon = [[UIImageView alloc] init];
        icon.tag = 2000;
        icon.image = [UIImage systemImageNamed:CACHSTemplateSymbol(tpls[i])];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.tintColor = [UIColor systemIndigoColor];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:icon];

        UILabel *name = [[UILabel alloc] init];
        name.tag = 2001;
        name.text = tpls[i][@"name"];
        name.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
        name.textColor = [UIColor labelColor];
        name.textAlignment = NSTextAlignmentCenter;
        name.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:name];

        UILabel *type = [[UILabel alloc] init];
        type.tag = 2002;
        type.text = kCACHSTypes[[tpls[i][@"type"] integerValue]];
        type.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium];
        type.textColor = [UIColor secondaryLabelColor];
        type.textAlignment = NSTextAlignmentCenter;
        type.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:type];

        UILabel *check = [[UILabel alloc] init];
        check.tag = 2003;
        check.text = @"✓";
        check.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
        check.textColor = [UIColor blackColor];
        check.textAlignment = NSTextAlignmentCenter;
        check.backgroundColor = [UIColor whiteColor];
        check.layer.cornerRadius = 9;
        check.layer.cornerCurve = kCACornerCurveContinuous;
        check.translatesAutoresizingMaskIntoConstraints = NO;
        check.hidden = YES;
        [b addSubview:check];

        [NSLayoutConstraint activateConstraints:@[
            [icon.topAnchor constraintEqualToAnchor:b.topAnchor constant:10],
            [icon.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
            [icon.widthAnchor constraintEqualToConstant:22],
            [icon.heightAnchor constraintEqualToConstant:22],
            [name.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:5],
            [name.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:4],
            [name.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-4],
            [type.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:1],
            [type.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:4],
            [type.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-4],
            [check.topAnchor constraintEqualToAnchor:b.topAnchor constant:6],
            [check.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-6],
            [check.widthAnchor constraintEqualToConstant:18],
            [check.heightAnchor constraintEqualToConstant:18],
        ]];
        [_scroll addSubview:b];
        [_chips addObject:b];
    }
    NSInteger rows = (tpls.count + 2) / 3;
    _scroll.contentSize = CGSizeMake(W, rows * (chipH + gap) + 16);
    [self refreshChipStates];
}

- (void)refreshChipStates {
    for (UIButton *b in _chips) {
        BOOL on = (b.tag == _selectedIndex);
        b.backgroundColor = on ? [UIColor systemYellowColor]
                               : [[UIColor systemIndigoColor] colorWithAlphaComponent:0.08];
        b.layer.borderWidth = on ? 2.0 : 0.5;
        b.layer.borderColor = on ? [UIColor labelColor].CGColor : [UIColor separatorColor].CGColor;
        b.transform = on ? CGAffineTransformMakeScale(1.03, 1.03) : CGAffineTransformIdentity;
        b.accessibilityIdentifier = on ? @"selected" : @"";
        b.layer.shadowColor = on ? [UIColor blackColor].CGColor : [UIColor clearColor].CGColor;
        b.layer.shadowOpacity = on ? 0.14 : 0.0;
        b.layer.shadowRadius = on ? 6.0 : 0.0;
        b.layer.shadowOffset = CGSizeMake(0, 3);
        UIImageView *icon = (UIImageView *)[b viewWithTag:2000];
        UILabel *name = (UILabel *)[b viewWithTag:2001];
        UILabel *type = (UILabel *)[b viewWithTag:2002];
        UILabel *check = (UILabel *)[b viewWithTag:2003];
        icon.tintColor = on ? [UIColor blackColor] : [UIColor systemIndigoColor];
        name.textColor = on ? [UIColor blackColor] : [UIColor labelColor];
        name.font = on ? [UIFont systemFontOfSize:13.5 weight:UIFontWeightBold]
                       : [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
        type.textColor = on ? [[UIColor blackColor] colorWithAlphaComponent:0.62] : [UIColor secondaryLabelColor];
        check.hidden = !on;
    }
}

- (void)pickTapped:(UIButton *)b {
    _selectedIndex = b.tag;
    [self refreshChipStates];
    NSDictionary *tpl = CACHSQuickTemplates()[b.tag];
    void (^pick)(NSDictionary *) = self.onPick;
    [self dismissAnimated];
    if (pick) pick(tpl);
}

- (void)dismissAnimated {
    if (_dismissing) return;
    _dismissing = YES;
    CGFloat H = CGRectGetHeight(self.bounds);
    void (^close)(void) = self.onClose;
    [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self->_dim.alpha = 0;
        CGRect f = self->_sheet.frame;
        f.origin.y = H;
        self->_sheet.frame = f;
    } completion:^(BOOL finished) {
        (void)finished;
        [self removeFromSuperview];
        if (close) close();
    }];
}

@end

#pragma mark - 0.9.386 时间选择弹层（替代会错位的 UIAlertController contentViewController）

@interface CACHSDatePickVC : UIViewController
@property (nonatomic) UIDatePickerMode mode;
@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, strong) NSDate *initialDate;
@property (nonatomic, copy) void (^onPick)(NSDate *date);
@end

@implementation CACHSDatePickVC {
    UIView *_sheet;
    UIDatePicker *_picker;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    UIView *dim = [[UIView alloc] initWithFrame:self.view.bounds];
    dim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.38];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:dim];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cancel)];
    [dim addGestureRecognizer:tap];

    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;
    CGFloat sheetH = 336.0;
    _sheet = [[UIView alloc] initWithFrame:CGRectMake(0, H - sheetH, W, sheetH)];
    _sheet.backgroundColor = [UIColor systemGroupedBackgroundColor];
    _sheet.layer.cornerRadius = 22.0;
    _sheet.layer.cornerCurve = kCACornerCurveContinuous;
    _sheet.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    _sheet.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    [self.view addSubview:_sheet];

    UIView *grab = [[UIView alloc] initWithFrame:CGRectMake((W - 38.0) / 2.0, 8, 38, 5)];
    grab.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.38];
    grab.layer.cornerRadius = 2.5;
    [_sheet addSubview:grab];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(70, 20, W - 140, 24)];
    title.text = self.titleText ?: @"选择时间";
    title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    title.textColor = [UIColor labelColor];
    title.textAlignment = NSTextAlignmentCenter;
    title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_sheet addSubview:title];

    UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    cancel.frame = CGRectMake(10, 16, 60, 32);
    [cancel setTitle:@"取消" forState:UIControlStateNormal];
    cancel.titleLabel.font = [UIFont systemFontOfSize:15];
    [cancel setTitleColor:[UIColor secondaryLabelColor] forState:UIControlStateNormal];
    [cancel addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
    [_sheet addSubview:cancel];

    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    done.frame = CGRectMake(W - 76, 16, 66, 32);
    done.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [done setTitle:@"完成" forState:UIControlStateNormal];
    done.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [done setTitleColor:[UIColor systemIndigoColor] forState:UIControlStateNormal];
    [done addTarget:self action:@selector(done) forControlEvents:UIControlEventTouchUpInside];
    [_sheet addSubview:done];

    _picker = [[UIDatePicker alloc] initWithFrame:CGRectMake(0, 54, W, 216)];
    _picker.datePickerMode = self.mode;
    _picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
    _picker.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    _picker.timeZone = [NSTimeZone localTimeZone];
    _picker.date = self.initialDate ?: [NSDate date];
    _picker.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_sheet addSubview:_picker];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(16, 278, W - 32, 18)];
    hint.text = @"上下滑动选择，点「完成」确认";
    hint.font = [UIFont systemFontOfSize:12];
    hint.textColor = [UIColor tertiaryLabelColor];
    hint.textAlignment = NSTextAlignmentCenter;
    hint.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_sheet addSubview:hint];
}

- (void)done {
    NSDate *d = _picker.date;
    void (^cb)(NSDate *) = self.onPick;
    [self dismissViewControllerAnimated:YES completion:^{
        if (cb) cb(d);
    }];
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

@interface CACHolidayForm : UIViewController <UITextViewDelegate, UITextFieldDelegate>
@property (nonatomic) NSInteger index;          // -1 = 新建
@property (nonatomic, copy) void (^onDone)(void);
@property (nonatomic, strong) CACHSTemplateSheet *templateSheet;
@end

@implementation CACHolidayForm {
    UITextField *_nameField;
    UISegmentedControl *_typeSeg;
    UIDatePicker *_picker;
    UIView *_rangeRow;
    UISwitch *_rangeSwitch;
    UIView *_remindRow;
    UISwitch *_remindSwitch;
    UIView *_timeRow;
    UIDatePicker *_timePicker;
    UIView *_alarmRow;
    NSMutableArray<NSString *> *_times;      // ★ 0.9.363：多个提醒时间点
    UIStackView *_timesStack;
    UISwitch *_alarmSwitch;
    UIScrollView *_tagScroll;
    NSMutableArray<UIButton *> *_tagButtons;
    NSArray *_tagNames;
    NSString *_selectedTag;
    NSMutableArray<UIButton *> *_themeButtons;
    NSInteger _selectedTheme;
    UISlider *_opacitySlider;
    UILabel *_opacityValue;
    UITextView *_noteView;
    UISwitch *_yearlySwitch;
    UIScrollView *_scroll;
    UILabel *_notePlaceholder;
    // 0.9.386：场次内联编辑（每场 = 名称 + 开始日期时间 + 结束日期 + 结束时间）
    UIView *_dateRow;                  // 普通类型的日期行容器
    UIButton *_dateButton;             // 点击弹出日期选择
    UIView *_examSection;              // 多场考试管理区
    UIStackView *_examStack;
    NSMutableArray<NSMutableDictionary *> *_exams;
    UIView *_timesWrap;                // 多提醒时间胶囊容器
    UIView *_yearlyRow;                // 每年重复整行（便于显隐）
    // 0.9.380：仿纪念日 App 的常用模板入口
    UIButton *_templateButton;
    CACHSTemplateSheet *_templateSheet;
    NSInteger _selectedTemplateIndex;
    // 0.9.381：改版表单（实时预览 + 分区标题 + 胶囊类型选择）
    NSMutableArray<UIButton *> *_typeButtons;
    UIView *_previewCard;
    UIImageView *_previewIcon;
    UILabel *_previewTag;
    UILabel *_previewName;
    UILabel *_previewDate;
    UILabel *_previewDays;
    UIButton *_bottomSave;
    // 0.9.384：预设背景图片 + 导航地址
    NSMutableArray<UIButton *> *_bgButtons;
    NSInteger _selectedBG;
    UITextField *_addressField;
}

static CGFloat CACHSColorLuminance(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return 0.5;
    return 0.299 * r + 0.587 * g + 0.114 * b;
}

static NSString *CACHSTypeIcon(NSInteger idx) {
    switch (idx) {
        case 0: return @"gift.fill";
        case 1: return @"heart.fill";
        case 2: return @"graduationcap.fill";
        default: return @"sparkles";
    }
}

static UIColor *CACHSPreviewTextColor(UIColor *background) {
    return CACHSColorLuminance(background) > 0.62 ? [UIColor colorWithWhite:0.10 alpha:1.0]
                                                   : [UIColor whiteColor];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.title = self.index >= 0 ? @"编辑纪念日" : @"新建纪念日";

    NSMutableArray *list = CACHSLoad();
    NSDictionary *cur = (self.index >= 0 && self.index < (NSInteger)list.count) ? list[self.index] : nil;

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave
                                                      target:self
                                                      action:@selector(save)];
    // 0.9.385：编辑页左上角统一为「取消」；删除只走列表左滑，避免误删。
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                      target:self
                                                      action:@selector(cancel)];

    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scroll = sv;
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    sv.alwaysBounceVertical = YES;
    sv.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:sv];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    stack.alignment = UIStackViewAlignmentFill;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [sv addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:sv.contentLayoutGuide.leadingAnchor constant:18],
        [stack.trailingAnchor constraintEqualToAnchor:sv.contentLayoutGuide.trailingAnchor constant:-18],
        [stack.topAnchor constraintEqualToAnchor:sv.contentLayoutGuide.topAnchor constant:16],
        [stack.bottomAnchor constraintEqualToAnchor:sv.contentLayoutGuide.bottomAnchor constant:-36],
        [stack.widthAnchor constraintEqualToAnchor:sv.frameLayoutGuide.widthAnchor constant:-36],
    ]];

    // ---- 实时预览：让添加过程直接看到卡片最终气质
    [stack addArrangedSubview:[self previewCard]];

    // ================= 0.9.386 重新排版 =================
    // 顺序：标题名称 → 标签类型 → 标题正文 → 导航地址备注 → 场次（开始日期时间 / 结束日期 / 结束时间 / 添加一场考试）
    //       → 区间内每天提醒 → 到点提醒 → 提醒时间（多个） → 闹钟持续响铃 → 卡片外观 → 卡片透明度 → 顶部背景 → 保存修改

    // ---- 类型（0.9.377：放到最前面）
    [stack addArrangedSubview:[self sectionHeader:@"基本信息" subtitle:@"标题名称、标签类型、正文与导航地址"]];
    [stack addArrangedSubview:[self label:@"类型"]];
    _typeSeg = [[UISegmentedControl alloc] initWithItems:@[@"生日", @"纪念日", @"考试", @"其他"]];
    _typeSeg.selectedSegmentIndex = 1;
    if (cur) {
        NSString *t = [cur[@"type"] isKindOfClass:[NSString class]] ? cur[@"type"] : kCACHSTypeMemo;
        for (NSInteger i = 0; i < 4; i++) {
            if ([t isEqualToString:kCACHSTypes[i]]) { _typeSeg.selectedSegmentIndex = i; break; }
        }
    }
    _typeSeg.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    [_typeSeg addTarget:self action:@selector(typeChanged) forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:[self typeSelector]];

    // ---- 1. 标题名称 + 常用模板
    [stack addArrangedSubview:[self label:@"标题名称"]];
    NSString *initialName = cur[@"name"] ?: @"";
    _nameField = [self field:initialName placeholder:@"例如：妈妈生日、考研初试"];
    _nameField.delegate = self;
    [_nameField addTarget:self action:@selector(nameChanged) forControlEvents:UIControlEventEditingChanged];

    _selectedTemplateIndex = -1;
    NSArray *templates = CACHSQuickTemplates();
    for (NSInteger i = 0; i < (NSInteger)templates.count; i++) {
        if ([templates[i][@"name"] isEqualToString:initialName]) {
            _selectedTemplateIndex = i;
            break;
        }
    }

    _templateButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_templateButton setTitle:@"常用" forState:UIControlStateNormal];
    [_templateButton setImage:[UIImage systemImageNamed:@"sparkles"] forState:UIControlStateNormal];
    [_templateButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _templateButton.tintColor = [UIColor whiteColor];
    _templateButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    _templateButton.backgroundColor = [UIColor systemIndigoColor];
    _templateButton.layer.cornerRadius = 14.0;
    _templateButton.layer.cornerCurve = kCACornerCurveContinuous;
    _templateButton.layer.shadowColor = [UIColor systemIndigoColor].CGColor;
    _templateButton.layer.shadowOpacity = 0.22;
    _templateButton.layer.shadowRadius = 8;
    _templateButton.layer.shadowOffset = CGSizeMake(0, 4);
    _templateButton.contentEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 8);
    _templateButton.imageEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 0);
    [_templateButton addTarget:self action:@selector(openTemplateSheet) forControlEvents:UIControlEventTouchUpInside];
    [_templateButton.widthAnchor constraintEqualToConstant:78].active = YES;
    [_templateButton.heightAnchor constraintEqualToConstant:50].active = YES;

    UIStackView *nameRow = [[UIStackView alloc] init];
    nameRow.axis = UILayoutConstraintAxisHorizontal;
    nameRow.alignment = UIStackViewAlignmentFill;
    nameRow.spacing = 8;
    [nameRow addArrangedSubview:_nameField];
    [nameRow addArrangedSubview:_templateButton];
    [stack addArrangedSubview:nameRow];

    // ---- 2. 标签类型（彩带）
    [stack addArrangedSubview:[self inlineHeader:@"标签类型"
                                      actionTitle:@"管理标签"
                                            action:@selector(openTagManager)]];
    _tagScroll = [[UIScrollView alloc] init];
    _tagScroll.showsHorizontalScrollIndicator = NO;
    _tagScroll.alwaysBounceHorizontal = YES;
    _tagScroll.contentInset = UIEdgeInsetsMake(4, 2, 4, 2);
    [_tagScroll.heightAnchor constraintEqualToConstant:46].active = YES;
    [stack addArrangedSubview:_tagScroll];

    // ---- 3. 标题正文
    [stack addArrangedSubview:[self label:@"标题正文（详情里完整显示）"]];
    _noteView = [[UITextView alloc] init];
    _noteView.text = [cur[@"note"] isKindOfClass:[NSString class]] ? cur[@"note"] : @"";
    _noteView.font = [UIFont systemFontOfSize:15];
    _noteView.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    _noteView.layer.cornerRadius = 12.0;
    _noteView.layer.cornerCurve = kCACornerCurveContinuous;
    _noteView.textContainerInset = UIEdgeInsetsMake(10, 10, 10, 10);
    _noteView.layer.borderWidth = 0.5;
    _noteView.layer.borderColor = [UIColor separatorColor].CGColor;
    _noteView.delegate = self;
    _noteView.inputAccessoryView = [self keyboardBar];
    _nameField.inputAccessoryView = [self keyboardBar];
    [_noteView.heightAnchor constraintEqualToConstant:96].active = YES;
    [stack addArrangedSubview:_noteView];

    // 正文为空时给个浅色占位（UITextView 没有 placeholder）
    _notePlaceholder = [[UILabel alloc] initWithFrame:CGRectMake(15, 12, 220, 18)];
    _notePlaceholder.text = @"写点正文内容，详情卡片里会完整显示…";
    _notePlaceholder.font = [UIFont systemFontOfSize:15];
    _notePlaceholder.textColor = [UIColor tertiaryLabelColor];
    _notePlaceholder.userInteractionEnabled = NO;
    _notePlaceholder.hidden = _noteView.text.length > 0;
    [_noteView addSubview:_notePlaceholder];

    // ---- 4. 导航地址备注
    [stack addArrangedSubview:[self label:@"导航地址备注（填写后详情卡显示「导航」按钮）"]];
    _addressField = [self field:(cur[@"address"] ?: @"") placeholder:@"输入地址，例如：南京市玄武区中山陵"];
    _addressField.delegate = self;
    [stack addArrangedSubview:_addressField];

    // ---- 5. 场次（考试：多场次内联编辑；其他类型：日期）
    [stack addArrangedSubview:[self sectionHeader:@"场次与提醒" subtitle:@"每场可设开始日期时间与结束日期时间，点时间即可修改"]];

    // 5a. 普通类型日期行（点一下弹日期控件）
    _dateButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _dateButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
    _dateButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [_dateButton setTitleColor:[UIColor systemIndigoColor] forState:UIControlStateNormal];
    [_dateButton addTarget:self action:@selector(dateButtonTapped) forControlEvents:UIControlEventTouchUpInside];
    _dateRow = [self rowWithTitle:@"日期" control:_dateButton];
    [stack addArrangedSubview:_dateRow];

    // 5b. 考试场次（列表 + 内联添加，不再弹错位的 Alert）
    _examSection = [[UIView alloc] init];
    UILabel *examHead = [self label:@"考试场次"];
    examHead.translatesAutoresizingMaskIntoConstraints = NO;
    [_examSection addSubview:examHead];
    _examStack = [[UIStackView alloc] init];
    _examStack.axis = UILayoutConstraintAxisVertical;
    _examStack.spacing = 10;
    _examStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_examSection addSubview:_examStack];

    UIButton *addExam = [UIButton buttonWithType:UIButtonTypeCustom];
    [addExam setTitle:@"＋ 添加一场考试" forState:UIControlStateNormal];
    [addExam setTitleColor:[UIColor systemIndigoColor] forState:UIControlStateNormal];
    addExam.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    addExam.backgroundColor = [[UIColor systemIndigoColor] colorWithAlphaComponent:0.09];
    addExam.layer.cornerRadius = 12.0;
    addExam.layer.cornerCurve = kCACornerCurveContinuous;
    addExam.layer.borderWidth = 1.0;
    addExam.layer.borderColor = [[UIColor systemIndigoColor] colorWithAlphaComponent:0.35].CGColor;
    addExam.translatesAutoresizingMaskIntoConstraints = NO;
    [addExam addTarget:self action:@selector(addExamTapped) forControlEvents:UIControlEventTouchUpInside];
    [_examSection addSubview:addExam];

    [NSLayoutConstraint activateConstraints:@[
        [examHead.topAnchor constraintEqualToAnchor:_examSection.topAnchor],
        [examHead.leadingAnchor constraintEqualToAnchor:_examSection.leadingAnchor],
        [_examStack.topAnchor constraintEqualToAnchor:examHead.bottomAnchor constant:8],
        [_examStack.leadingAnchor constraintEqualToAnchor:_examSection.leadingAnchor],
        [_examStack.trailingAnchor constraintEqualToAnchor:_examSection.trailingAnchor],
        [addExam.topAnchor constraintEqualToAnchor:_examStack.bottomAnchor constant:10],
        [addExam.leadingAnchor constraintEqualToAnchor:_examSection.leadingAnchor],
        [addExam.trailingAnchor constraintEqualToAnchor:_examSection.trailingAnchor],
        [addExam.heightAnchor constraintEqualToConstant:44],
        [_examSection.bottomAnchor constraintEqualToAnchor:addExam.bottomAnchor],
    ]];
    [stack addArrangedSubview:_examSection];
    _exams = [self loadExamsFrom:cur ?: @{}];
    [self rebuildExamRows];

    // ---- 5c. 区间内每天提醒（仅考试）
    _rangeSwitch = [[UISwitch alloc] init];
    _rangeSwitch.on = cur ? (cur[@"rangeEveryDay"] ? [cur[@"rangeEveryDay"] boolValue] : YES) : YES;
    _rangeRow = [self rowWithTitle:@"区间内每天提醒" control:_rangeSwitch];
    [stack addArrangedSubview:_rangeRow];

    // ---- 6. 到点提醒
    _remindSwitch = [[UISwitch alloc] init];
    _remindSwitch.on = cur ? [cur[@"remind"] boolValue] : NO;
    [_remindSwitch addTarget:self action:@selector(remindChanged) forControlEvents:UIControlEventValueChanged];
    _remindRow = [self rowWithTitle:@"到点提醒" control:_remindSwitch];
    [stack addArrangedSubview:_remindRow];

    // ---- 7. 提醒时间（可添加多个时间）
    _timePicker = [[UIDatePicker alloc] init];
    _timePicker.datePickerMode = UIDatePickerModeTime;
    _timePicker.preferredDatePickerStyle = UIDatePickerStyleCompact;
    _timePicker.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    NSString *tm = [cur[@"time"] isKindOfClass:[NSString class]] ? cur[@"time"] : @"09:00";
    _timePicker.date = [self dateFromTime:tm];
    [_timePicker addTarget:self action:@selector(timePickerChanged)
         forControlEvents:UIControlEventValueChanged];
    _timeRow = [self rowWithTitle:@"提醒时间" control:_timePicker];
    [stack addArrangedSubview:_timeRow];

    // ★ 0.9.363：多个提醒时间点（第一个跟上面的选择器联动，其余用胶囊管理）
    NSArray *saved = [cur[@"times"] isKindOfClass:[NSArray class]] ? cur[@"times"] : nil;
    _times = [NSMutableArray array];
    for (id v in saved) {
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) [_times addObject:v];
    }
    if (_times.count == 0) [_times addObject:tm];

    _timesWrap = [[UIView alloc] init];
    _timesStack = [[UIStackView alloc] init];
    _timesStack.axis = UILayoutConstraintAxisHorizontal;
    _timesStack.spacing = 8;
    _timesStack.alignment = UIStackViewAlignmentCenter;
    _timesStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_timesWrap addSubview:_timesStack];
    [NSLayoutConstraint activateConstraints:@[
        [_timesStack.leadingAnchor constraintEqualToAnchor:_timesWrap.leadingAnchor constant:16],
        [_timesStack.trailingAnchor constraintLessThanOrEqualToAnchor:_timesWrap.trailingAnchor constant:-16],
        [_timesStack.topAnchor constraintEqualToAnchor:_timesWrap.topAnchor constant:2],
        [_timesStack.bottomAnchor constraintEqualToAnchor:_timesWrap.bottomAnchor constant:-2],
        [_timesWrap.heightAnchor constraintEqualToConstant:38],
    ]];
    [stack addArrangedSubview:_timesWrap];
    [self rebuildTimeChips];

    // ---- 8. 闹钟持续响铃
    _alarmSwitch = [[UISwitch alloc] init];
    _alarmSwitch.on = cur ? (cur[@"alarm"] ? [cur[@"alarm"] boolValue] : YES) : YES;
    _alarmRow = [self rowWithTitle:@"闹钟持续响铃" control:_alarmSwitch];
    [stack addArrangedSubview:_alarmRow];

    [stack addArrangedSubview:[self tip:@"「区间内每天提醒」适用于考试：从第一天到结束日期，每天按上面的提醒时间提醒。\n到点提醒 + 闹钟会持续响铃，直到点「停止响铃」。"]];

    // ---- 每年重复
    _yearlySwitch = [[UISwitch alloc] init];
    _yearlySwitch.on = cur ? [cur[@"yearly"] boolValue] : YES;
    [_yearlySwitch addTarget:self action:@selector(dateChanged) forControlEvents:UIControlEventValueChanged];
    _yearlyRow = [self rowWithTitle:@"每年重复" control:_yearlySwitch];
    [stack addArrangedSubview:_yearlyRow];
    [stack addArrangedSubview:[self tip:@"关掉「每年重复」后，到期就不会再倒数。"]];

    // ---- 9. 卡片外观（主题）
    [stack addArrangedSubview:[self sectionHeader:@"卡片外观" subtitle:@"主题与标签会同步到详情卡片"]];
    [stack addArrangedSubview:[self label:@"主题外观"]];
    UIScrollView *themeScroll = [[UIScrollView alloc] init];
    themeScroll.showsHorizontalScrollIndicator = NO;
    themeScroll.contentInset = UIEdgeInsetsMake(4, 2, 4, 2);
    [themeScroll.heightAnchor constraintEqualToConstant:70].active = YES;
    [stack addArrangedSubview:themeScroll];

    _themeButtons = [NSMutableArray array];
    _selectedTheme = cur && cur[@"theme"] ? [cur[@"theme"] integerValue] : 0;
    if (_selectedTheme < 0 || _selectedTheme > 7) _selectedTheme = 0;
    UIStackView *themeStack = [[UIStackView alloc] init];
    themeStack.axis = UILayoutConstraintAxisHorizontal;
    themeStack.spacing = 10;
    themeStack.translatesAutoresizingMaskIntoConstraints = NO;
    [themeScroll addSubview:themeStack];
    [NSLayoutConstraint activateConstraints:@[
        [themeStack.leadingAnchor constraintEqualToAnchor:themeScroll.contentLayoutGuide.leadingAnchor],
        [themeStack.trailingAnchor constraintEqualToAnchor:themeScroll.contentLayoutGuide.trailingAnchor],
        [themeStack.topAnchor constraintEqualToAnchor:themeScroll.contentLayoutGuide.topAnchor],
        [themeStack.bottomAnchor constraintEqualToAnchor:themeScroll.contentLayoutGuide.bottomAnchor],
        [themeStack.heightAnchor constraintEqualToAnchor:themeScroll.frameLayoutGuide.heightAnchor],
    ]];

    for (NSInteger i = 0; i < 8; i++) {
        UIView *wrap = [[UIView alloc] init];
        [wrap.widthAnchor constraintEqualToConstant:52].active = YES;

        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = i;
        b.backgroundColor = CACHSThemeSwatch(i);
        b.layer.cornerRadius = 12.0;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.layer.borderWidth = 1.0;
        b.layer.borderColor = [UIColor separatorColor].CGColor;
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [b addTarget:self action:@selector(themeTapped:) forControlEvents:UIControlEventTouchUpInside];
        [wrap addSubview:b];

        UILabel *check = [[UILabel alloc] init];
        check.tag = 1000;
        check.text = @"✓";
        check.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        check.textAlignment = NSTextAlignmentCenter;
        check.textColor = CACHSColorLuminance(CACHSThemeSwatch(i)) > 0.62 ? [UIColor blackColor] : [UIColor whiteColor];
        check.userInteractionEnabled = NO;
        check.hidden = YES;
        check.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:check];
        [NSLayoutConstraint activateConstraints:@[
            [check.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
            [check.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        ]];

        UILabel *l = [[UILabel alloc] init];
        l.text = CACHSThemeNames()[i];
        l.font = [UIFont systemFontOfSize:9.5];
        l.textColor = [UIColor secondaryLabelColor];
        l.textAlignment = NSTextAlignmentCenter;
        l.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap addSubview:l];

        [NSLayoutConstraint activateConstraints:@[
            [b.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:2],
            [b.centerXAnchor constraintEqualToAnchor:wrap.centerXAnchor],
            [b.widthAnchor constraintEqualToConstant:44],
            [b.heightAnchor constraintEqualToConstant:44],
            [l.topAnchor constraintEqualToAnchor:b.bottomAnchor constant:1],
            [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
            [l.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        ]];
        [themeStack addArrangedSubview:wrap];
        [_themeButtons addObject:b];
    }

    // ---- 10. 卡片透明度
    UIView *opHead = [[UIView alloc] init];
    UILabel *opLab = [self label:@"卡片透明度"];
    opLab.translatesAutoresizingMaskIntoConstraints = NO;
    _opacityValue = [[UILabel alloc] init];
    _opacityValue.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
    _opacityValue.textColor = [UIColor systemIndigoColor];
    _opacityValue.textAlignment = NSTextAlignmentCenter;
    _opacityValue.backgroundColor = [[UIColor systemIndigoColor] colorWithAlphaComponent:0.12];
    _opacityValue.layer.cornerRadius = 10;
    _opacityValue.layer.cornerCurve = kCACornerCurveContinuous;
    _opacityValue.translatesAutoresizingMaskIntoConstraints = NO;
    [opHead addSubview:opLab];
    [opHead addSubview:_opacityValue];
    [NSLayoutConstraint activateConstraints:@[
        [opLab.leadingAnchor constraintEqualToAnchor:opHead.leadingAnchor],
        [opLab.centerYAnchor constraintEqualToAnchor:opHead.centerYAnchor],
        [_opacityValue.trailingAnchor constraintEqualToAnchor:opHead.trailingAnchor],
        [_opacityValue.centerYAnchor constraintEqualToAnchor:opHead.centerYAnchor],
        [_opacityValue.widthAnchor constraintEqualToConstant:52],
        [_opacityValue.heightAnchor constraintEqualToConstant:24],
        [opHead.heightAnchor constraintEqualToConstant:24],
    ]];
    [stack addArrangedSubview:opHead];

    _opacitySlider = [[UISlider alloc] init];
    _opacitySlider.minimumValue = 0.35;
    _opacitySlider.maximumValue = 1.0;
    _opacitySlider.value = cur && cur[@"opacity"] ? [cur[@"opacity"] floatValue] : 0.92;
    [_opacitySlider addTarget:self action:@selector(opacityChanged) forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:_opacitySlider];

    // ---- 11. 顶部背景
    [stack addArrangedSubview:[self sectionHeader:@"顶部背景" subtitle:@"选一张预设背景图，或保留默认主题色"]];
    UIScrollView *bgScroll = [[UIScrollView alloc] init];
    bgScroll.showsHorizontalScrollIndicator = NO;
    bgScroll.contentInset = UIEdgeInsetsMake(4, 2, 6, 2);
    [bgScroll.heightAnchor constraintEqualToConstant:86].active = YES;
    [stack addArrangedSubview:bgScroll];
    UIStackView *bgStack = [[UIStackView alloc] init];
    bgStack.axis = UILayoutConstraintAxisHorizontal;
    bgStack.spacing = 10;
    bgStack.translatesAutoresizingMaskIntoConstraints = NO;
    [bgScroll addSubview:bgStack];
    [NSLayoutConstraint activateConstraints:@[
        [bgStack.leadingAnchor constraintEqualToAnchor:bgScroll.contentLayoutGuide.leadingAnchor],
        [bgStack.trailingAnchor constraintEqualToAnchor:bgScroll.contentLayoutGuide.trailingAnchor],
        [bgStack.topAnchor constraintEqualToAnchor:bgScroll.contentLayoutGuide.topAnchor],
        [bgStack.bottomAnchor constraintEqualToAnchor:bgScroll.contentLayoutGuide.bottomAnchor],
        [bgStack.heightAnchor constraintEqualToAnchor:bgScroll.frameLayoutGuide.heightAnchor],
    ]];
    _bgButtons = [NSMutableArray array];
    _selectedBG = cur && cur[@"bgPreset"] ? [cur[@"bgPreset"] integerValue] : 0;
    if (_selectedBG < 0 || _selectedBG >= (NSInteger)CACHSBGNames().count) _selectedBG = 0;
    for (NSInteger i = 0; i < (NSInteger)CACHSBGNames().count; i++) {
        UIView *wrap = [[UIView alloc] init];
        [wrap.widthAnchor constraintEqualToConstant:62].active = YES;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = i;
        b.layer.cornerRadius = 12.0;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.clipsToBounds = YES;
        b.translatesAutoresizingMaskIntoConstraints = NO;
        UIImage *bgImg = CACHSBGImage(i);
        if (bgImg) {
            [b setBackgroundImage:bgImg forState:UIControlStateNormal];
        } else {
            b.backgroundColor = CACHSThemeSwatch(_selectedTheme);
        }
        b.layer.borderWidth = 1.0;
        b.layer.borderColor = [UIColor separatorColor].CGColor;
        [b addTarget:self action:@selector(bgTapped:) forControlEvents:UIControlEventTouchUpInside];
        [wrap addSubview:b];
        UILabel *l = [[UILabel alloc] init];
        l.text = CACHSBGNames()[i];
        l.font = [UIFont systemFontOfSize:9.5];
        l.textColor = [UIColor secondaryLabelColor];
        l.textAlignment = NSTextAlignmentCenter;
        l.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap addSubview:l];
        UILabel *check = [[UILabel alloc] init];
        check.tag = 1001;
        check.text = @"✓";
        check.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
        check.textColor = [UIColor whiteColor];
        check.textAlignment = NSTextAlignmentCenter;
        check.translatesAutoresizingMaskIntoConstraints = NO;
        check.hidden = YES;
        [b addSubview:check];
        [NSLayoutConstraint activateConstraints:@[
            [b.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:2],
            [b.centerXAnchor constraintEqualToAnchor:wrap.centerXAnchor],
            [b.widthAnchor constraintEqualToConstant:58],
            [b.heightAnchor constraintEqualToConstant:50],
            [l.topAnchor constraintEqualToAnchor:b.bottomAnchor constant:2],
            [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
            [l.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
            [check.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
            [check.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        ]];
        [bgStack addArrangedSubview:wrap];
        [_bgButtons addObject:b];
    }

    // ---- 12. 保存修改
    _bottomSave = [UIButton buttonWithType:UIButtonTypeCustom];
    [_bottomSave setTitle:(cur ? @"保存修改" : @"保存纪念日") forState:UIControlStateNormal];
    [_bottomSave setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _bottomSave.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _bottomSave.backgroundColor = [UIColor systemIndigoColor];
    _bottomSave.layer.cornerRadius = 16.0;
    _bottomSave.layer.cornerCurve = kCACornerCurveContinuous;
    _bottomSave.layer.shadowColor = [UIColor systemIndigoColor].CGColor;
    _bottomSave.layer.shadowOpacity = 0.22;
    _bottomSave.layer.shadowRadius = 10;
    _bottomSave.layer.shadowOffset = CGSizeMake(0, 5);
    [_bottomSave addTarget:self action:@selector(save) forControlEvents:UIControlEventTouchUpInside];
    [_bottomSave.heightAnchor constraintEqualToConstant:52].active = YES;
    [stack addArrangedSubview:_bottomSave];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(endEdit)];
    tap.cancelsTouchesInView = NO;
    [sv addGestureRecognizer:tap];

    // 日期状态（普通类型日期控件后台保存，界面用按钮展示）
    _picker = [[UIDatePicker alloc] init];
    _picker.datePickerMode = UIDatePickerModeDate;
    _picker.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    NSDate *initD = [CACHSDayFmt() dateFromString:cur[@"date"] ?: @""];
    _picker.date = initD ?: [NSDate date];

    // 标签初始值：没存过就按类型
    _selectedTag = CACHSTagOf(cur ?: @{ @"type": kCACHSTypes[_typeSeg.selectedSegmentIndex] });
    [self rebuildTagChips];
    [self refreshDateButton];
    [self typeChanged];
    [self remindChanged];
    [self opacityChanged];
    [self refreshThemeSelection];
    [self refreshTypePills];
    [self refreshBGSelection];
    [self updatePreview];
}

#pragma mark - 0.9.381 改版表单组件

- (UIView *)previewCard {
    UIView *card = [[UIView alloc] init];
    _previewCard = card;
    card.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1.0];
    card.layer.cornerRadius = 22.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    card.layer.shadowColor = [UIColor blackColor].CGColor;
    card.layer.shadowOpacity = 0.12;
    card.layer.shadowRadius = 14;
    card.layer.shadowOffset = CGSizeMake(0, 7);
    [card.heightAnchor constraintEqualToConstant:164].active = YES;

    UIView *orb = [[UIView alloc] init];
    orb.backgroundColor = [UIColor whiteColor];
    orb.alpha = 0.10;
    orb.layer.cornerRadius = 58;
    orb.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:orb];

    _previewIcon = [[UIImageView alloc] init];
    _previewIcon.contentMode = UIViewContentModeScaleAspectFit;
    _previewIcon.tintColor = [UIColor whiteColor];
    _previewIcon.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:_previewIcon];

    _previewTag = [[UILabel alloc] init];
    _previewTag.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
    _previewTag.textAlignment = NSTextAlignmentCenter;
    _previewTag.layer.cornerRadius = 10;
    _previewTag.layer.cornerCurve = kCACornerCurveContinuous;
    _previewTag.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:_previewTag];

    _previewName = [[UILabel alloc] init];
    _previewName.font = [UIFont systemFontOfSize:23 weight:UIFontWeightBold];
    _previewName.textColor = [UIColor whiteColor];
    _previewName.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:_previewName];

    _previewDate = [[UILabel alloc] init];
    _previewDate.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    _previewDate.textColor = [UIColor whiteColor];
    _previewDate.alpha = 0.78;
    _previewDate.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:_previewDate];

    _previewDays = [[UILabel alloc] init];
    _previewDays.font = [UIFont systemFontOfSize:25 weight:UIFontWeightHeavy];
    _previewDays.textAlignment = NSTextAlignmentRight;
    _previewDays.textColor = [UIColor whiteColor];
    _previewDays.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:_previewDays];

    [NSLayoutConstraint activateConstraints:@[
        [orb.topAnchor constraintEqualToAnchor:card.topAnchor constant:-34],
        [orb.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [orb.widthAnchor constraintEqualToConstant:150],
        [orb.heightAnchor constraintEqualToConstant:150],
        [_previewIcon.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [_previewIcon.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [_previewIcon.widthAnchor constraintEqualToConstant:32],
        [_previewIcon.heightAnchor constraintEqualToConstant:32],
        [_previewTag.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [_previewTag.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [_previewTag.heightAnchor constraintEqualToConstant:24],
        [_previewTag.widthAnchor constraintGreaterThanOrEqualToConstant:48],
        [_previewName.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [_previewName.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [_previewName.topAnchor constraintEqualToAnchor:card.topAnchor constant:62],
        [_previewDate.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [_previewDate.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-112],
        [_previewDate.topAnchor constraintEqualToAnchor:card.topAnchor constant:100],
        [_previewDays.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [_previewDays.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-20],
        [_previewDays.widthAnchor constraintEqualToConstant:96],
        [_previewDays.heightAnchor constraintEqualToConstant:34],
    ]];
    return card;
}

- (UIView *)sectionHeader:(NSString *)title subtitle:(NSString *)subtitle {
    UIView *v = [[UIView alloc] init];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [v.heightAnchor constraintEqualToConstant:52].active = YES;

    UIView *bar = [[UIView alloc] init];
    bar.backgroundColor = [UIColor systemIndigoColor];
    bar.layer.cornerRadius = 2.5;
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [v addSubview:bar];

    UILabel *t = [[UILabel alloc] init];
    t.text = title;
    t.font = [UIFont systemFontOfSize:19 weight:UIFontWeightBold];
    t.textColor = [UIColor labelColor];
    t.translatesAutoresizingMaskIntoConstraints = NO;
    [v addSubview:t];

    UILabel *s = [[UILabel alloc] init];
    s.text = subtitle;
    s.font = [UIFont systemFontOfSize:12];
    s.textColor = [UIColor secondaryLabelColor];
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [v addSubview:s];

    [NSLayoutConstraint activateConstraints:@[
        [bar.leadingAnchor constraintEqualToAnchor:v.leadingAnchor],
        [bar.topAnchor constraintEqualToAnchor:v.topAnchor constant:5],
        [bar.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:-5],
        [bar.widthAnchor constraintEqualToConstant:5],
        [t.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:14],
        [t.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [t.topAnchor constraintEqualToAnchor:v.topAnchor constant:2],
        [s.leadingAnchor constraintEqualToAnchor:t.leadingAnchor],
        [s.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [s.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:2],
    ]];
    return v;
}

- (UIView *)inlineHeader:(NSString *)title actionTitle:(NSString *)actionTitle action:(SEL)action {
    UIView *v = [[UIView alloc] init];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [v.heightAnchor constraintEqualToConstant:34].active = YES;

    UILabel *l = [[UILabel alloc] init];
    l.text = title;
    l.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    l.textColor = [UIColor secondaryLabelColor];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [v addSubview:l];

    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:actionTitle forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    b.tintColor = [UIColor systemIndigoColor];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [v addSubview:b];

    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:2],
        [l.centerYAnchor constraintEqualToAnchor:v.centerYAnchor],
        [b.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [b.centerYAnchor constraintEqualToAnchor:v.centerYAnchor],
        [b.leadingAnchor constraintGreaterThanOrEqualToAnchor:l.trailingAnchor constant:8],
    ]];
    return v;
}

- (UIView *)typeSelector {
    UIView *wrap = [[UIView alloc] init];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap.heightAnchor constraintEqualToConstant:72].active = YES;

    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.distribution = UIStackViewDistributionFillEqually;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        [row.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
    ]];

    _typeButtons = [NSMutableArray array];
    for (NSInteger i = 0; i < 4; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = i;
        b.layer.cornerRadius = 16;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.layer.borderWidth = 1;
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [b addTarget:self action:@selector(typePillTapped:) forControlEvents:UIControlEventTouchUpInside];

        UIImageView *icon = [[UIImageView alloc] init];
        icon.image = [UIImage systemImageNamed:CACHSTypeIcon(i)];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.tintColor = [UIColor systemIndigoColor];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:icon];

        UILabel *lab = [[UILabel alloc] init];
        lab.text = kCACHSTypes[i];
        lab.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        lab.textColor = [UIColor labelColor];
        lab.textAlignment = NSTextAlignmentCenter;
        lab.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:lab];

        [NSLayoutConstraint activateConstraints:@[
            [icon.topAnchor constraintEqualToAnchor:b.topAnchor constant:12],
            [icon.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
            [icon.widthAnchor constraintEqualToConstant:22],
            [icon.heightAnchor constraintEqualToConstant:22],
            [lab.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:5],
            [lab.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:2],
            [lab.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-2],
        ]];
        [row addArrangedSubview:b];
        [_typeButtons addObject:b];
    }
    return wrap;
}

- (void)refreshTypePills {
    for (UIButton *b in _typeButtons) {
        BOOL on = (b.tag == _typeSeg.selectedSegmentIndex);
        b.backgroundColor = on ? [UIColor systemIndigoColor] : [UIColor secondarySystemGroupedBackgroundColor];
        b.layer.borderColor = (on ? [UIColor systemIndigoColor].CGColor : [UIColor separatorColor].CGColor);
        b.layer.shadowColor = on ? [UIColor systemIndigoColor].CGColor : [UIColor clearColor].CGColor;
        b.layer.shadowOpacity = on ? 0.18 : 0.0;
        b.layer.shadowRadius = on ? 7.0 : 0.0;
        b.layer.shadowOffset = CGSizeMake(0, 3);
        b.transform = on ? CGAffineTransformMakeScale(1.03, 1.03) : CGAffineTransformIdentity;
        for (UIView *v in b.subviews) {
            if ([v isKindOfClass:[UIImageView class]]) ((UIImageView *)v).tintColor = on ? [UIColor whiteColor] : [UIColor systemIndigoColor];
            if ([v isKindOfClass:[UILabel class]]) ((UILabel *)v).textColor = on ? [UIColor whiteColor] : [UIColor labelColor];
        }
    }
}

- (void)typePillTapped:(UIButton *)b {
    _typeSeg.selectedSegmentIndex = b.tag;
    [self typeChanged];
}

- (void)nameChanged { [self updatePreview]; }

- (void)refreshDateButton {
    if (!_dateButton || !_picker) return;
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    f.dateFormat = @"yyyy年M月d日";
    NSString *t = [NSString stringWithFormat:@"%@  ›", [f stringFromDate:_picker.date]];
    [_dateButton setTitle:t forState:UIControlStateNormal];
}

- (void)dateChanged {
    [self refreshDateButton];
    [self updatePreview];
}

/// 普通类型：点「日期」弹出日期选择控件，选好直接显示并刷新预览
- (void)dateButtonTapped {
    __weak typeof(self) ws = self;
    [self presentPicker:UIDatePickerModeDate
                  title:@"选择日期"
                initial:_picker.date
                 onPick:^(NSDate *d) {
        CACHolidayForm *ss = ws;
        if (!ss) return;
        ss->_picker.date = d;
        [ss dateChanged];
    }];
}

- (void)bgTapped:(UIButton *)b {
    _selectedBG = b.tag;
    [self refreshBGSelection];
    [self updatePreview];
}

- (void)refreshBGSelection {
    for (UIButton *b in _bgButtons) {
        BOOL on = (b.tag == _selectedBG);
        b.layer.borderWidth = on ? 3.0 : 1.0;
        b.layer.borderColor = (on ? [UIColor systemIndigoColor] : [UIColor separatorColor]).CGColor;
        b.transform = on ? CGAffineTransformMakeScale(1.05, 1.05) : CGAffineTransformIdentity;
        UILabel *check = (UILabel *)[b viewWithTag:1001];
        check.hidden = !on;
        if (b.tag == 0) b.backgroundColor = CACHSThemeSwatch(_selectedTheme);
    }
}

- (void)updatePreview {
    if (!_previewCard || !_typeSeg) return;
    NSInteger typeIdx = _typeSeg.selectedSegmentIndex;
    BOOL exam = (typeIdx == 2);
    UIColor *bg = CACHSThemeSwatch(_selectedTheme);
    UIImage *presetImg = _selectedBG > 0 ? CACHSBGImage(_selectedBG) : nil;
    if (presetImg) {
        CACHSApplyCardBG(_previewCard, @{ @"bgPreset": @(_selectedBG) }, bg);
    } else {
        CACHSApplyCardBG(_previewCard, @{}, bg);
        _previewCard.backgroundColor = bg;
    }
    UIColor *text = presetImg ? [UIColor whiteColor] : CACHSPreviewTextColor(bg);
    _previewName.textColor = text;
    _previewDate.textColor = [text colorWithAlphaComponent:0.78];
    _previewDays.textColor = text;
    _previewIcon.tintColor = text;
    _previewIcon.image = [UIImage systemImageNamed:CACHSTypeIcon(typeIdx)];

    NSString *tag = _selectedTag.length ? _selectedTag : kCACHSTypes[typeIdx];
    UIColor *tagColor = CACHSColorForTag(tag);
    _previewTag.text = tag;
    _previewTag.backgroundColor = tagColor;
    _previewTag.textColor = CACHSColorLuminance(tagColor) > 0.62 ? [UIColor blackColor] : [UIColor whiteColor];

    NSString *name = [_nameField.text stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    _previewName.text = name.length ? name : @"新的纪念日";

    NSDate *pd = exam ? [self examEarliestStart] : _picker.date;
    NSDateFormatter *show = [[NSDateFormatter alloc] init];
    show.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    show.dateFormat = exam ? @"yyyy年M月d日 HH:mm" : @"yyyy年M月d日";
    _previewDate.text = pd ? [show stringFromDate:pd] : @"选择日期";

    NSMutableDictionary *tmp = [@{ @"name": _previewName.text,
                                   @"type": kCACHSTypes[typeIdx],
                                   @"tag": tag,
                                   @"date": pd ? [CACHSDayFmt() stringFromDate:pd] : @"",
                                   @"yearly": @(_yearlySwitch.isOn) } mutableCopy];
    if (exam) {
        NSDate *ee = [self examLatestEnd];
        if (ee) tmp[@"rangeEnd"] = [CACHSDayFmt() stringFromDate:ee];
    }
    NSInteger days = CACHSDays(tmp);
    if (days == NSIntegerMax) _previewDays.text = @"—";
    else if (days == 0) _previewDays.text = @"就是今天";
    else if (days < 0) _previewDays.text = [NSString stringWithFormat:@"已过 %ld 天", (long)-days];
    else _previewDays.text = [NSString stringWithFormat:@"%ld 天", (long)days];
}

#pragma mark - 0.9.377 考试精确时间 / 多场次

/// "yyyy-MM-dd HH:mm"（24 小时制，内部存储统一）
static NSDateFormatter *CACHSFullFmt(void) {
    static NSDateFormatter *f = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"yyyy-MM-dd HH:mm";
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        f.timeZone = [NSTimeZone localTimeZone];
    });
    return f;
}

- (NSDate *)dateFromFull:(NSString *)s {
    NSDate *d = [CACHSFullFmt() dateFromString:s ?: @""];
    return d ?: [NSDate date];
}

/// 0.9.386：考试场次内联编辑辅助
/// 默认结束时间 = 开始时间 + 2 小时（例如 09:00 → 11:00）
- (NSDate *)examStartDate:(NSDictionary *)e {
    NSString *at = [e[@"at"] isKindOfClass:[NSString class]] ? e[@"at"] : @"";
    NSDate *d = [CACHSFullFmt() dateFromString:at];
    return d ?: [NSDate date];
}

- (NSDate *)examEndDate:(NSDictionary *)e {
    NSDate *st = [self examStartDate:e];
    NSString *es = [e[@"end"] isKindOfClass:[NSString class]] ? e[@"end"] : @"";
    NSDate *en = es.length ? [CACHSFullFmt() dateFromString:es] : nil;
    if (!en || [en compare:st] != NSOrderedDescending) en = [st dateByAddingTimeInterval:2 * 3600];
    return en;
}

- (NSDate *)examEarliestStart {
    NSDate *best = nil;
    for (NSDictionary *e in _exams) {
        NSDate *d = [self examStartDate:e];
        if (!best || [d compare:best] == NSOrderedAscending) best = d;
    }
    return best ?: [_picker.date ?: [NSDate date] copy];
}

- (NSDate *)examLatestEnd {
    NSDate *best = nil;
    for (NSDictionary *e in _exams) {
        NSDate *d = [self examEndDate:e];
        if (!best || [d compare:best] == NSOrderedDescending) best = d;
    }
    return best;
}

- (NSString *)examStartDisplay:(NSDate *)d {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    f.dateFormat = @"yyyy年M月d日 HH:mm";
    return d ? [f stringFromDate:d] : @"选择时间";
}

- (NSString *)examDayDisplay:(NSDate *)d {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    f.dateFormat = @"yyyy年M月d日";
    return d ? [f stringFromDate:d] : @"选择日期";
}

- (NSString *)examTimeDisplay:(NSDate *)d {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.dateFormat = @"HH:mm";
    return d ? [f stringFromDate:d] : @"11:00";
}

/// 弹出底部时间选择控件（共用一个干净的自绘弹层，替代之前错位的 Alert）
- (void)presentPicker:(UIDatePickerMode)mode
                title:(NSString *)title
              initial:(NSDate *)initial
               onPick:(void (^)(NSDate *date))onPick {
    [self.view endEditing:YES];
    CACHSDatePickVC *vc = [[CACHSDatePickVC alloc] init];
    vc.mode = mode;
    vc.titleText = title;
    vc.initialDate = initial ?: [NSDate date];
    vc.onPick = onPick;
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [self presentViewController:vc animated:YES completion:nil];
}

/// 从旧数据兼容读入考试场次：优先 exams（含 end），其次把 date+time 当作唯一一场
- (NSMutableArray *)loadExamsFrom:(NSDictionary *)cur {
    NSMutableArray *out = [NSMutableArray array];
    NSArray *saved = [cur[@"exams"] isKindOfClass:[NSArray class]] ? cur[@"exams"] : nil;
    for (id it in saved ?: @[]) {
        if (![it isKindOfClass:[NSDictionary class]]) continue;
        NSString *at = [it[@"at"] isKindOfClass:[NSString class]] ? it[@"at"] : nil;
        NSDate *st = at.length ? [CACHSFullFmt() dateFromString:at] : nil;
        if (!st) continue;
        NSString *es = [it[@"end"] isKindOfClass:[NSString class]] ? it[@"end"] : nil;
        NSDate *en = es.length ? [CACHSFullFmt() dateFromString:es] : nil;
        if (!en || [en compare:st] != NSOrderedDescending) en = [st dateByAddingTimeInterval:2 * 3600];
        NSString *nm = [it[@"name"] isKindOfClass:[NSString class]] ? it[@"name"] : @"";
        [out addObject:[@{ @"name": nm,
                           @"at": [CACHSFullFmt() stringFromDate:st],
                           @"end": [CACHSFullFmt() stringFromDate:en] } mutableCopy]];
    }
    if (out.count == 0) {
        NSString *at = [cur[@"dateTime"] isKindOfClass:[NSString class]] ? cur[@"dateTime"] : nil;
        if (!at.length && [cur[@"date"] isKindOfClass:[NSString class]] && [cur[@"date"] length]) {
            NSString *tm = [cur[@"time"] isKindOfClass:[NSString class]] ? cur[@"time"] : @"09:00";
            at = [NSString stringWithFormat:@"%@ %@", cur[@"date"], tm];
        }
        if (!at.length) {
            NSDateFormatter *df = [[NSDateFormatter alloc] init];
            df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            df.dateFormat = @"yyyy-MM-dd";
            at = [NSString stringWithFormat:@"%@ 09:00", [df stringFromDate:[NSDate date]]];
        }
        NSDate *st = [CACHSFullFmt() dateFromString:at] ?: [NSDate date];
        NSDate *en = [st dateByAddingTimeInterval:2 * 3600];
        [out addObject:[@{ @"name": @"",
                           @"at": [CACHSFullFmt() stringFromDate:st],
                           @"end": [CACHSFullFmt() stringFromDate:en] } mutableCopy]];
    }
    return out;
}

- (UIButton *)examValueButton:(NSString *)title tag:(NSInteger)tag action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:[title stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    b.tintColor = [UIColor systemIndigoColor];
    b.backgroundColor = [[UIColor systemIndigoColor] colorWithAlphaComponent:0.09];
    b.layer.cornerRadius = 9.0;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.contentEdgeInsets = UIEdgeInsetsMake(6, 10, 6, 10);
    b.tag = tag;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [b setContentCompressionResistancePriority:UILayoutPriorityRequired
                                       forAxis:UILayoutConstraintAxisHorizontal];
    return b;
}

- (UIView *)sessionRowWithTitle:(NSString *)title control:(UIView *)control {
    UIStackView *r = [[UIStackView alloc] init];
    r.axis = UILayoutConstraintAxisHorizontal;
    r.alignment = UIStackViewAlignmentCenter;
    r.spacing = 8;
    UILabel *l = [[UILabel alloc] init];
    l.text = title;
    l.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    l.textColor = [UIColor secondaryLabelColor];
    l.numberOfLines = 1;
    [l setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [r addArrangedSubview:l];
    [r addArrangedSubview:control];
    return r;
}

/// 重建「考试场次」列表：每场一个内联卡片 = 名称 + 开始日期时间 + 结束日期 + 结束时间
- (void)rebuildExamRows {
    if (!_examStack) return;
    for (UIView *v in [_examStack.arrangedSubviews copy]) {
        [_examStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    for (NSUInteger i = 0; i < _exams.count; i++) {
        NSMutableDictionary *e = _exams[i];
        NSDate *start = [self examStartDate:e];
        NSDate *end = [self examEndDate:e];

        UIView *card = [[UIView alloc] init];
        card.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        card.layer.cornerRadius = 14.0;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        card.layer.borderWidth = 0.5;
        card.layer.borderColor = [UIColor separatorColor].CGColor;
        card.translatesAutoresizingMaskIntoConstraints = NO;

        UIStackView *body = [[UIStackView alloc] init];
        body.axis = UILayoutConstraintAxisVertical;
        body.spacing = 8;
        body.alignment = UIStackViewAlignmentFill;
        body.translatesAutoresizingMaskIntoConstraints = NO;
        [card addSubview:body];
        [NSLayoutConstraint activateConstraints:@[
            [body.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:12],
            [body.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12],
            [body.topAnchor constraintEqualToAnchor:card.topAnchor constant:10],
            [body.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10],
        ]];

        // 标题行：第 N 场 + 场次名称 + 删除按钮
        UIStackView *head = [[UIStackView alloc] init];
        head.axis = UILayoutConstraintAxisHorizontal;
        head.alignment = UIStackViewAlignmentCenter;
        head.spacing = 8;

        UILabel *idxLab = [[UILabel alloc] init];
        idxLab.text = [NSString stringWithFormat:@"第 %lu 场", (unsigned long)(i + 1)];
        idxLab.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
        idxLab.textColor = [UIColor labelColor];
        [idxLab setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [idxLab setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [head addArrangedSubview:idxLab];

        UITextField *nf = [[UITextField alloc] init];
        nf.text = [e[@"name"] isKindOfClass:[NSString class]] ? e[@"name"] : @"";
        nf.placeholder = @"场次名称（可选）";
        nf.font = [UIFont systemFontOfSize:13.5];
        nf.textColor = [UIColor labelColor];
        nf.backgroundColor = [UIColor tertiarySystemGroupedBackgroundColor];
        nf.layer.cornerRadius = 8.0;
        nf.layer.cornerCurve = kCACornerCurveContinuous;
        nf.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 30)];
        nf.leftViewMode = UITextFieldViewModeAlways;
        nf.clearButtonMode = UITextFieldViewModeWhileEditing;
        nf.returnKeyType = UIReturnKeyDone;
        nf.delegate = self;
        nf.inputAccessoryView = [self keyboardBar];
        nf.tag = 2000 + (NSInteger)i;
        [nf addTarget:self action:@selector(examNameChanged:) forControlEvents:UIControlEventEditingChanged];
        [nf.heightAnchor constraintEqualToConstant:32].active = YES;
        [head addArrangedSubview:nf];

        UIButton *del = [UIButton buttonWithType:UIButtonTypeSystem];
        [del setImage:[UIImage systemImageNamed:@"trash"] forState:UIControlStateNormal];
        del.tintColor = [UIColor systemRedColor];
        del.tag = 3000 + (NSInteger)i;
        [del addTarget:self action:@selector(deleteExamTapped:) forControlEvents:UIControlEventTouchUpInside];
        [NSLayoutConstraint activateConstraints:@[
            [del.widthAnchor constraintEqualToConstant:30],
            [del.heightAnchor constraintEqualToConstant:30],
        ]];
        [head addArrangedSubview:del];
        [body addArrangedSubview:head];

        // 开始日期时间（点按钮弹时间控件）
        UIButton *startBtn = [self examValueButton:[self examStartDisplay:start]
                                               tag:1000 + (NSInteger)i
                                            action:@selector(examStartTapped:)];
        [body addArrangedSubview:[self sessionRowWithTitle:@"开始日期时间" control:startBtn]];

        // 结束日期（默认跟随开始日期）
        UIButton *endDBtn = [self examValueButton:[self examDayDisplay:end]
                                              tag:1100 + (NSInteger)i
                                           action:@selector(examEndDateTapped:)];
        [body addArrangedSubview:[self sessionRowWithTitle:@"结束日期" control:endDBtn]];

        // 结束时间（默认 = 开始 + 2 小时）
        UIButton *endTBtn = [self examValueButton:[self examTimeDisplay:end]
                                              tag:1200 + (NSInteger)i
                                           action:@selector(examEndTimeTapped:)];
        [body addArrangedSubview:[self sessionRowWithTitle:@"结束时间" control:endTBtn]];

        [_examStack addArrangedSubview:card];
    }
}

- (void)examNameChanged:(UITextField *)tf {
    NSInteger i = tf.tag - 2000;
    if (i < 0 || i >= (NSInteger)_exams.count) return;
    _exams[(NSUInteger)i][@"name"] = tf.text ?: @"";
}

- (void)examStartTapped:(UIButton *)b {
    NSInteger i = b.tag - 1000;
    if (i < 0 || i >= (NSInteger)_exams.count) return;
    NSMutableDictionary *e = _exams[(NSUInteger)i];
    __weak typeof(self) ws = self;
    [self presentPicker:UIDatePickerModeDateAndTime
                  title:@"选择开始日期时间"
                initial:[self examStartDate:e]
                 onPick:^(NSDate *d) {
        CACHolidayForm *ss = ws;
        if (!ss || i < 0 || i >= (NSInteger)ss->_exams.count) return;
        NSMutableDictionary *ee = ss->_exams[(NSUInteger)i];
        NSDate *oldS = [ss examStartDate:ee];
        NSDate *oldE = [ss examEndDate:ee];
        // 结束时间保持默认（开始 + 2h）或已早于新开始时间时，跟随新开始时间重置
        NSDate *ne = oldE;
        if ([oldE timeIntervalSinceDate:oldS] == 2 * 3600 || [oldE compare:d] != NSOrderedDescending) {
            ne = [d dateByAddingTimeInterval:2 * 3600];
        }
        ee[@"at"] = [CACHSFullFmt() stringFromDate:d];
        ee[@"end"] = [CACHSFullFmt() stringFromDate:ne];
        [ss rebuildExamRows];
        [ss dateChanged];
    }];
}

- (void)examEndDateTapped:(UIButton *)b {
    NSInteger i = b.tag - 1100;
    if (i < 0 || i >= (NSInteger)_exams.count) return;
    NSMutableDictionary *e = _exams[(NSUInteger)i];
    __weak typeof(self) ws = self;
    [self presentPicker:UIDatePickerModeDate
                  title:@"选择结束日期"
                initial:[self examEndDate:e]
                 onPick:^(NSDate *d) {
        CACHolidayForm *ss = ws;
        if (!ss || i < 0 || i >= (NSInteger)ss->_exams.count) return;
        NSMutableDictionary *ee = ss->_exams[(NSUInteger)i];
        NSDate *st = [ss examStartDate:ee];
        NSDate *oldE = [ss examEndDate:ee];
        NSCalendar *cal = [NSCalendar currentCalendar];
        NSDateComponents *dc = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:d];
        NSDateComponents *tc = [cal components:(NSCalendarUnitHour | NSCalendarUnitMinute) fromDate:oldE];
        dc.hour = tc.hour;
        dc.minute = tc.minute;
        dc.second = 0;
        NSDate *ne = [cal dateFromComponents:dc] ?: d;
        if ([ne compare:st] != NSOrderedDescending) ne = [st dateByAddingTimeInterval:2 * 3600];
        ee[@"end"] = [CACHSFullFmt() stringFromDate:ne];
        [ss rebuildExamRows];
        [ss dateChanged];
    }];
}

- (void)examEndTimeTapped:(UIButton *)b {
    NSInteger i = b.tag - 1200;
    if (i < 0 || i >= (NSInteger)_exams.count) return;
    NSMutableDictionary *e = _exams[(NSUInteger)i];
    __weak typeof(self) ws = self;
    [self presentPicker:UIDatePickerModeTime
                  title:@"选择结束时间"
                initial:[self examEndDate:e]
                 onPick:^(NSDate *d) {
        CACHolidayForm *ss = ws;
        if (!ss || i < 0 || i >= (NSInteger)ss->_exams.count) return;
        NSMutableDictionary *ee = ss->_exams[(NSUInteger)i];
        NSDate *st = [ss examStartDate:ee];
        NSDate *oldE = [ss examEndDate:ee];
        NSCalendar *cal = [NSCalendar currentCalendar];
        NSDateComponents *dc = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:oldE];
        NSDateComponents *tc = [cal components:(NSCalendarUnitHour | NSCalendarUnitMinute) fromDate:d];
        dc.hour = tc.hour;
        dc.minute = tc.minute;
        dc.second = 0;
        NSDate *ne = [cal dateFromComponents:dc] ?: oldE;
        if ([ne compare:st] != NSOrderedDescending) {
            // 结束时间不晚于开始时间：结束日期顺延到开始当天之后或至少 +1 小时
            NSDateComponents *sd = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute) fromDate:st];
            sd.hour += 1;
            ne = [cal dateFromComponents:sd];
        }
        ee[@"end"] = [CACHSFullFmt() stringFromDate:ne];
        [ss rebuildExamRows];
        [ss dateChanged];
    }];
}

- (void)deleteExamTapped:(UIButton *)b {
    NSInteger i = b.tag - 3000;
    if (i < 0 || i >= (NSInteger)_exams.count) return;
    [_exams removeObjectAtIndex:(NSUInteger)i];
    if (_exams.count == 0) {
        NSDateComponents *c = [[NSCalendar currentCalendar] components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                                               fromDate:[NSDate date]];
        c.hour = 9; c.minute = 0; c.second = 0;
        NSDate *st = [[NSCalendar currentCalendar] dateFromComponents:c] ?: [NSDate date];
        NSDate *en = [st dateByAddingTimeInterval:2 * 3600];
        [_exams addObject:[@{ @"name": @"",
                              @"at": [CACHSFullFmt() stringFromDate:st],
                              @"end": [CACHSFullFmt() stringFromDate:en] } mutableCopy]];
    }
    [self rebuildExamRows];
    [self dateChanged];
}

/// 添加一场考试：直接在当前场次下方内联展示新卡片（默认次日 09:00–11:00）
- (void)addExamTapped {
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *base = [self examLatestEnd];
    NSDateComponents *c = nil;
    if (base) {
        c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:base];
        c.day += 1;
    } else {
        c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:[NSDate date]];
    }
    c.hour = 9;
    c.minute = 0;
    c.second = 0;
    NSDate *st = [cal dateFromComponents:c] ?: [NSDate date];
    NSDate *en = [st dateByAddingTimeInterval:2 * 3600];
    [_exams addObject:[@{ @"name": @"",
                          @"at": [CACHSFullFmt() stringFromDate:st],
                          @"end": [CACHSFullFmt() stringFromDate:en] } mutableCopy]];
    [self rebuildExamRows];
    [self dateChanged];
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        CACHolidayForm *ss = ws;
        if (!ss) return;
        [ss.view layoutIfNeeded];
        CGRect r = [ss->_examSection convertRect:ss->_examSection.bounds toView:ss->_scroll];
        [ss->_scroll scrollRectToVisible:CGRectInset(r, 0, -16) animated:YES];
    });
}

#pragma mark 键盘

- (void)textViewDidChange:(UITextView *)tv {
    if (tv == _noteView) _notePlaceholder.hidden = tv.text.length > 0;
}

/// 键盘顶部的「完成」条：备注是多行输入，没有 return 能收键盘
- (UIView *)keyboardBar {
    UIToolbar *bar = [[UIToolbar alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 44)];
    bar.items = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace
                                                      target:nil action:nil],
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self
                                                      action:@selector(endEdit)],
    ];
    [bar sizeToFit];
    return bar;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(kbWillChange:)
               name:UIKeyboardWillChangeFrameNotification object:nil];
    [nc addObserver:self selector:@selector(kbWillHide:)
               name:UIKeyboardWillHideNotification object:nil];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/// 正在编辑的控件（输入框 / 备注），用来把滚动位置挪到它身上
- (UIView *)firstResponderIn:(UIView *)v {
    if (v.isFirstResponder) return v;
    for (UIView *sub in v.subviews) {
        UIView *r = [self firstResponderIn:sub];
        if (r) return r;
    }
    return nil;
}

/// ★ 0.9.365：备注在表单最下面，键盘一弹就把整块盖住（之前完全没有避让）。
///   这里按键盘实际遮挡高度改 contentInset，并把当前编辑的控件滚到可见区域。
- (void)kbWillChange:(NSNotification *)n {
    if (!_scroll) return;
    CGRect end = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat dur = [n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    CGRect kb = [self.view convertRect:end fromView:nil];
    CGFloat overlap = MAX(0.0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(kb));
    UIEdgeInsets in = UIEdgeInsetsMake(0, 0, overlap, 0);
    [UIView animateWithDuration:dur animations:^{
        self->_scroll.contentInset = in;
        self->_scroll.verticalScrollIndicatorInsets = in;
    }];

    UIView *fr = [self firstResponderIn:self.view];
    if (!fr) return;
    CGRect r = [fr convertRect:fr.bounds toView:_scroll];
    r = CGRectInset(r, 0, -26);
    [_scroll scrollRectToVisible:r animated:YES];
    if (fr == _noteView) _notePlaceholder.hidden = _noteView.text.length > 0;
}

- (void)kbWillHide:(NSNotification *)n {
    if (!_scroll) return;
    CGFloat dur = [n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    [UIView animateWithDuration:dur animations:^{
        self->_scroll.contentInset = UIEdgeInsetsZero;
        self->_scroll.verticalScrollIndicatorInsets = UIEdgeInsetsZero;
    }];
    _notePlaceholder.hidden = _noteView.text.length > 0;
}

#pragma mark 标签

- (void)rebuildTagChips {
    for (UIView *v in _tagScroll.subviews) [v removeFromSuperview];

    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *t in CACHSLoadTags()) [names addObject:t[@"name"]];
    if (_selectedTag.length && ![names containsObject:_selectedTag]) [names insertObject:_selectedTag atIndex:0];
    _tagNames = [names copy];

    _tagButtons = [NSMutableArray array];
    CGFloat x = 0;
    for (NSString *name in _tagNames) {
        CGSize sz = CACHSRibbonSize(name);
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(x, 7, sz.width + 8, sz.height + 8);
        b.tag = [_tagNames indexOfObject:name];
        b.accessibilityIdentifier = name;
        b.layer.cornerRadius = 7.0;
        b.layer.cornerCurve = kCACornerCurveContinuous;

        CACHSRibbonView *rib = [[CACHSRibbonView alloc] initWithFrame:CGRectMake(0, 3, sz.width, sz.height)];
        rib.userInteractionEnabled = NO;
        rib.text = name;
        rib.fill = CACHSColorForTag(name);
        rib.backgroundColor = [UIColor clearColor];
        [b addSubview:rib];

        UILabel *check = [[UILabel alloc] initWithFrame:CGRectMake(sz.width - 15, 0, 14, 14)];
        check.tag = 999;
        check.text = @"✓";
        check.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
        // 对浅色标签用深色勾，深色标签用白色勾，保证选中态一眼可见。
        UIColor *fill = CACHSColorForTag(name);
        CGFloat r = 0, g = 0, b_ = 0, a = 0;
        if ([fill getRed:&r green:&g blue:&b_ alpha:&a]) {
            CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b_;
            check.textColor = lum > 0.62 ? [UIColor blackColor] : [UIColor whiteColor];
        } else {
            check.textColor = [UIColor whiteColor];
        }
        check.textAlignment = NSTextAlignmentCenter;
        check.hidden = YES;
        check.userInteractionEnabled = NO;
        [b addSubview:check];

        [b addTarget:self action:@selector(tagTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_tagScroll addSubview:b];
        [_tagButtons addObject:b];
        x += sz.width + 16.0;
    }
    _tagScroll.contentSize = CGSizeMake(x, 46);
    [self refreshTagSelection];
}

- (void)refreshTagSelection {
    for (UIButton *b in _tagButtons) {
        BOOL on = [b.accessibilityIdentifier isEqualToString:_selectedTag ?: @""];
        b.alpha = 1.0;
        b.backgroundColor = on ? [[UIColor systemYellowColor] colorWithAlphaComponent:0.20]
                               : [UIColor clearColor];
        b.layer.borderWidth = on ? 2.0 : 0.0;
        b.layer.borderColor = on ? [UIColor labelColor].CGColor : [UIColor clearColor].CGColor;
        b.transform = on ? CGAffineTransformMakeScale(1.08, 1.08) : CGAffineTransformIdentity;
        b.layer.shadowColor = on ? [UIColor blackColor].CGColor : [UIColor clearColor].CGColor;
        b.layer.shadowOpacity = on ? 0.18 : 0.0;
        b.layer.shadowRadius = on ? 5.0 : 0.0;
        b.layer.shadowOffset = CGSizeMake(0, 2);
        UILabel *check = (UILabel *)[b viewWithTag:999];
        check.hidden = !on;
    }
    [self updatePreview];
}

- (void)tagTapped:(UIButton *)b {
    _selectedTag = b.accessibilityIdentifier;
    _selectedTemplateIndex = -1;   // 手动改标签后不再认为沿用某个常用模板
    [self refreshTagSelection];
}

#pragma mark 0.9.380 常用模板

- (void)openTemplateSheet {
    [self endEdit];
    __weak typeof(self) weakSelf = self;
    _templateSheet = [[CACHSTemplateSheet alloc] initWithSelectedIndex:_selectedTemplateIndex
        pick:^(NSDictionary *tpl) {
            [weakSelf applyTemplate:tpl];
        }
        close:^{
            weakSelf.templateSheet = nil;
        }];
    UIView *host = self.navigationController.view ?: self.view;
    [_templateSheet showInView:host];
}

- (void)applyTemplate:(NSDictionary *)tpl {
    NSString *name = tpl[@"name"];
    NSInteger typeIdx = [tpl[@"type"] integerValue];
    if (typeIdx < 0 || typeIdx >= 4) typeIdx = 1;
    _nameField.text = name;
    _typeSeg.selectedSegmentIndex = typeIdx;
    [self typeChanged];
    NSString *tag = tpl[@"tag"];
    _selectedTag = tag.length ? tag : kCACHSTypes[typeIdx];
    [self rebuildTagChips];

    NSArray *tpls = CACHSQuickTemplates();
    _selectedTemplateIndex = (NSInteger)[tpls indexOfObjectPassingTest:^BOOL(NSDictionary *obj, NSUInteger idx, BOOL *stop) {
        (void)idx; (void)stop;
        return [obj[@"name"] isEqualToString:name];
    }];
    if (_selectedTemplateIndex == NSNotFound) _selectedTemplateIndex = -1;
}

- (void)openTagManager {
    CACHTagManager *m = [[CACHTagManager alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak typeof(self) weakSelf = self;
    m.onChange = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf rebuildTagChips];
        });
    };
    [self.navigationController pushViewController:m animated:YES];
}

#pragma mark 主题 / 透明度

- (void)themeTapped:(UIButton *)b {
    _selectedTheme = b.tag;
    [self refreshThemeSelection];
}

- (void)refreshThemeSelection {
    for (UIButton *b in _themeButtons) {
        BOOL on = (b.tag == _selectedTheme);
        b.layer.borderWidth = on ? 3.0 : 1.0;
        b.layer.borderColor = (on ? [UIColor systemIndigoColor] : [UIColor separatorColor]).CGColor;
        b.transform = on ? CGAffineTransformMakeScale(1.06, 1.06) : CGAffineTransformIdentity;
        UILabel *check = (UILabel *)[b viewWithTag:1000];
        check.hidden = !on;
    }
    if (_bgButtons.count) [self refreshBGSelection];
    [self updatePreview];
}

- (void)opacityChanged {
    _opacityValue.text = [NSString stringWithFormat:@"%d%%", (int)lround(_opacitySlider.value * 100.0)];
}

#pragma mark 类型 / 提醒

- (UIView *)chipWithTitle:(NSString *)title tag:(NSInteger)tag {
    UIView *v = [[UIView alloc] init];
    v.backgroundColor = [UIColor secondarySystemBackgroundColor];
    v.layer.cornerRadius = 14.0;
    v.userInteractionEnabled = YES;
    v.tag = tag;

    UILabel *l = [[UILabel alloc] init];
    l.text = title;
    l.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    l.textColor = (tag == 100) ? [UIColor systemBlueColor] : [UIColor labelColor];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [v addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:12.0],
        [l.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-12.0],
        [l.centerYAnchor constraintEqualToAnchor:v.centerYAnchor],
        [v.heightAnchor constraintEqualToConstant:28.0],
    ]];

    UITapGestureRecognizer *g =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(chipTapped:)];
    [v addGestureRecognizer:g];
    return v;
}

- (void)rebuildTimeChips {
    if (!_timesStack) return;
    for (UIView *v in _timesStack.arrangedSubviews) {
        [_timesStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    for (NSUInteger i = 0; i < _times.count; i++) {
        BOOL removable = (i > 0);
        NSString *title = removable ? [NSString stringWithFormat:@"%@  ×", _times[i]] : _times[i];
        [_timesStack addArrangedSubview:[self chipWithTitle:title tag:100 + (NSInteger)i]];
    }
    if (_times.count < 6) {
        [_timesStack addArrangedSubview:[self chipWithTitle:@"+ 添加" tag:99]];
    }
}

- (void)chipTapped:(UITapGestureRecognizer *)g {
    NSInteger tag = g.view.tag;
    if (tag == 99) { [self addTimePoint]; return; }
    NSInteger idx = tag - 100;
    if (idx <= 0 || idx >= (NSInteger)_times.count) return;
    [_times removeObjectAtIndex:(NSUInteger)idx];
    [self rebuildTimeChips];
}

- (void)timePickerChanged {
    if (_times.count == 0) [_times addObject:[self timeStringFromDate:_timePicker.date]];
    _times[0] = [self timeStringFromDate:_timePicker.date];
    [self rebuildTimeChips];
    [self updatePreview];
}

- (void)timeChipTapped:(UIButton *)b {
    NSInteger idx = b.tag - 100;
    if (idx <= 0 || idx >= (NSInteger)_times.count) return;
    [_times removeObjectAtIndex:(NSUInteger)idx];
    [self rebuildTimeChips];
}

- (void)addTimePoint {
    if (_times.count >= 6) return;
    NSString *last = _times.lastObject ?: @"09:00";
    NSDate *init = [[self dateFromTime:last] dateByAddingTimeInterval:2 * 3600];
    __weak typeof(self) ws = self;
    [self presentPicker:UIDatePickerModeTime
                  title:@"添加提醒时间"
                initial:init
                 onPick:^(NSDate *d) {
        CACHolidayForm *ss = ws;
        if (!ss) return;
        NSString *tm = [ss timeStringFromDate:d];
        if (![ss->_times containsObject:tm] && ss->_times.count < 6) [ss->_times addObject:tm];
        [ss rebuildTimeChips];
        [ss updatePreview];
    }];
}

- (NSDate *)dateFromTime:(NSString *)tm {
    NSArray *p = [(tm ?: @"09:00") componentsSeparatedByString:@":"];
    NSDateComponents *c = [[NSDateComponents alloc] init];
    c.hour   = p.count > 0 ? [p[0] integerValue] : 9;
    c.minute = p.count > 1 ? [p[1] integerValue] : 0;
    NSDate *d = [[NSCalendar currentCalendar] dateFromComponents:c];
    return d ?: [NSDate date];
}

- (NSString *)timeStringFromDate:(NSDate *)d {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm";
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    return [f stringFromDate:d ?: [NSDate date]];
}

- (void)typeChanged {
    BOOL exam = (_typeSeg.selectedSegmentIndex == 2);
    _dateRow.hidden = exam;
    _examSection.hidden = !exam;
    _rangeRow.hidden = !exam;
    _yearlySwitch.enabled = YES;         // 0.9.385：考试也可以设置每年重复

    // 新建时，切到考试自动把标签也切到「考试」
    if (self.index < 0) {
        NSString *want = kCACHSTypes[_typeSeg.selectedSegmentIndex];
        if ([_tagNames containsObject:want]) {
            _selectedTag = want;
            [self refreshTagSelection];
        }
    }
    [self refreshTypePills];
    [self updatePreview];
}

- (void)remindChanged {
    BOOL on = _remindSwitch.isOn;
    _timeRow.hidden = !on;
    _timesWrap.hidden = !on;
    _alarmRow.hidden = !on;
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    return YES;
}

#pragma mark 小工具

- (UILabel *)label:(NSString *)text {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 100, 22)];
    l.text = text;
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    l.textColor = [UIColor secondaryLabelColor];
    return l;
}

- (UILabel *)tip:(NSString *)text {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 100, 40)];
    l.numberOfLines = 0;
    l.font = [UIFont systemFontOfSize:12];
    l.textColor = [UIColor secondaryLabelColor];
    l.text = text;
    return l;
}

- (UITextField *)field:(NSString *)value placeholder:(NSString *)ph {
    UITextField *f = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 100, 50)];
    f.text = value;
    f.placeholder = ph;
    f.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    f.textColor = [UIColor labelColor];
    f.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    f.layer.cornerRadius = 14.0;
    f.layer.cornerCurve = kCACornerCurveContinuous;
    f.layer.borderWidth = 0.5;
    f.layer.borderColor = [UIColor separatorColor].CGColor;
    f.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14, 50)];
    f.leftViewMode = UITextFieldViewModeAlways;
    f.clearButtonMode = UITextFieldViewModeWhileEditing;
    [f.heightAnchor constraintEqualToConstant:50].active = YES;
    return f;
}

- (UIView *)rowWithTitle:(NSString *)title control:(UIView *)control {
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 100, 50)];
    row.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    row.layer.cornerRadius = 14.0;
    row.layer.cornerCurve = kCACornerCurveContinuous;
    row.layer.borderWidth = 0.5;
    row.layer.borderColor = [UIColor separatorColor].CGColor;

    UILabel *l = [[UILabel alloc] init];
    l.text = title;
    l.font = [UIFont systemFontOfSize:15];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    control.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:l];
    [row addSubview:control];

    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:14],
        [l.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [control.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-14],
        [control.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [control.leadingAnchor constraintGreaterThanOrEqualToAnchor:l.trailingAnchor constant:8],
        [row.heightAnchor constraintEqualToConstant:50],
    ]];
    return row;
}

- (void)endEdit {
    [self.view endEditing:YES];
    _notePlaceholder.hidden = _noteView.text.length > 0;
}

#pragma mark 保存

- (void)save {
    NSString *name = [_nameField.text stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];    if (name.length == 0) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"名称不能为空"
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }

    NSMutableArray *list = CACHSLoad();
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"name"]  = name;
    d[@"type"]  = kCACHSTypes[_typeSeg.selectedSegmentIndex];
    d[@"tag"]   = _selectedTag.length ? _selectedTag : kCACHSTypes[_typeSeg.selectedSegmentIndex];
    d[@"date"]  = [CACHSDayFmt() stringFromDate:_picker.date];
    d[@"yearly"] = @(_yearlySwitch.isOn);

    BOOL saveExam = (_typeSeg.selectedSegmentIndex == 2);
    if (saveExam) {
        // 0.9.386：每场考试 = 名称 + 开始日期时间 at + 结束日期时间 end
        NSMutableArray *clean = [NSMutableArray array];
        NSDate *earliest = nil, *latest = nil;
        for (NSDictionary *e in _exams) {
            NSDate *st = [self examStartDate:e];
            NSDate *en = [self examEndDate:e];
            if (!st || !en) continue;
            NSString *nm = [e[@"name"] isKindOfClass:[NSString class]] ? e[@"name"] : @"";
            [clean addObject:@{ @"name": nm,
                                @"at": [CACHSFullFmt() stringFromDate:st],
                                @"end": [CACHSFullFmt() stringFromDate:en] }];
            if (!earliest || [st compare:earliest] == NSOrderedAscending) earliest = st;
            if (!latest || [en compare:latest] == NSOrderedDescending) latest = en;
        }
        if (clean.count == 0) {
            NSDate *st = [NSDate date];
            NSDate *en = [st dateByAddingTimeInterval:2 * 3600];
            earliest = st; latest = en;
            [clean addObject:@{ @"name": @"",
                                @"at": [CACHSFullFmt() stringFromDate:st],
                                @"end": [CACHSFullFmt() stringFromDate:en] }];
        }
        d[@"exams"] = [clean copy];
        d[@"dateTime"] = [CACHSFullFmt() stringFromDate:earliest];
        d[@"date"] = [CACHSDayFmt() stringFromDate:earliest];
        d[@"rangeEnd"] = [CACHSDayFmt() stringFromDate:latest];
        d[@"rangeEveryDay"] = @(_rangeSwitch.isOn);
        NSString *firstAt = clean.firstObject[@"at"];
        NSString *hhmm = firstAt.length >= 5 ? [firstAt substringFromIndex:firstAt.length - 5] : @"09:00";
        d[@"time"] = hhmm;
        if (_times.count == 0) [_times addObject:hhmm];
    }
    d[@"remind"] = @(_remindSwitch.isOn);
    // 只有真正开启「到点提醒」且开启闹钟时才记录 alarm，避免详情卡片误显示闹钟图标
    d[@"alarm"]  = @(_remindSwitch.isOn && _alarmSwitch.isOn);
    if (!saveExam) {
        // 普通类型：第一个闹钟跟随「提醒时间」选择器
        if (_times.count == 0) [_times addObject:[self timeStringFromDate:_timePicker.date]];
        _times[0] = [self timeStringFromDate:_timePicker.date];
        d[@"time"] = _times.firstObject;
    } else if (_times.count == 0) {
        [_times addObject:[self timeStringFromDate:_timePicker.date]];
    }
    d[@"times"]  = [_times copy];
    d[@"theme"]  = @(_selectedTheme);
    d[@"opacity"] = @(_opacitySlider.value);
    d[@"bgPreset"] = @(_selectedBG);
    NSString *addr = [_addressField.text stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (addr.length) d[@"address"] = addr;

    NSString *note = [_noteView.text stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (note.length) d[@"note"] = note;

    if (self.index >= 0 && self.index < (NSInteger)list.count) list[self.index] = d;
    else [list addObject:d];

    CACHSave(list);
    if (self.onDone) self.onDone();
    [self.navigationController popViewControllerAnimated:YES];
    if (!self.navigationController) [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)remove {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"删除这条纪念日？"
                                                               message:nil
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive
                                       handler:^(UIAlertAction *act) {
        (void)act;
        NSMutableArray *list = CACHSLoad();
        if (self.index >= 0 && self.index < (NSInteger)list.count) {
            [list removeObjectAtIndex:self.index];
            CACHSave(list);
        }
        if (self.onDone) self.onDone();
        [self.navigationController popViewControllerAnimated:YES];
        if (!self.navigationController) [self dismissViewControllerAnimated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2.0, 80, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)cancel {
    [self.navigationController popViewControllerAnimated:YES];
    if (!self.navigationController) [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - 标签管理


@implementation CACHTagManager {
    NSMutableArray *_tags;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"标签管理";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self
                                                      action:@selector(addTag)];
    [self reloadTags];
}

- (void)reloadTags {
    _tags = CACHSLoadTags();
    [self.tableView reloadData];
    if (self.onChange) self.onChange();
}

- (void)addTag {
    [self editTagAt:-1];
}

- (void)editTagAt:(NSInteger)idx {
    NSDictionary *cur = (idx >= 0 && idx < (NSInteger)_tags.count) ? _tags[idx] : nil;

    UIAlertController *a = [UIAlertController alertControllerWithTitle:(cur ? @"修改标签" : @"新增标签")
                                                               message:@"输入名称并选择颜色"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = cur[@"name"] ?: @"";
        tf.placeholder = @"例如：旅行、工作、家人";
    }];

    NSArray *hexes = @[@"FF3B30", @"FF9F0A", @"FFCC00", @"34C759",
                       @"00C7BE", @"0A84FF", @"5E5CE6", @"BF5AF2",
                       @"FF375F", @"8E8E93", @"A2845E", @"30D158"];
    NSString *picked = [cur[@"color"] isKindOfClass:[NSString class]] ? cur[@"color"] : @"0A84FF";

    // UIAlertController 里用 textField 的 rightView 放一排色块
    UITextField *tf = a.textFields.firstObject;
    UIView *palette = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 210, 30)];
    NSMutableArray<UIButton *> *mini = [NSMutableArray array];
    CGFloat mx = 0;
    for (NSInteger i = 0; i < 8; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(mx, 0, 24, 24);
        b.backgroundColor = CACHSColorFromHex(hexes[i]);
        b.layer.cornerRadius = 12.0;
        b.layer.borderWidth = 0;
        b.tag = i;
        b.accessibilityIdentifier = hexes[i];
        [b addTarget:self action:@selector(pickColor:) forControlEvents:UIControlEventTouchUpInside];
        [palette addSubview:b];
        [mini addObject:b];
        mx += 26;
    }
    tf.rightView = palette;
    tf.rightViewMode = UITextFieldViewModeAlways;

    __weak typeof(self) weakSelf = self;
    objc_setAssociatedObject(a, "cacPickedColor", picked, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // 选色按钮的 target 是 self，这里用 accessibilityIdentifier 回写
    objc_setAssociatedObject(self, "cacTagDots", mini, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, "cacTagAlert", a, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
                                       handler:^(UIAlertAction *act) {
        (void)act;
        NSString *nm = [tf.text stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (nm.length == 0) return;
        NSString *color = objc_getAssociatedObject(weakSelf, "cacPickedColor") ?: @"0A84FF";
        NSMutableArray *tags = CACHSLoadTags();
        NSInteger found = -1;
        for (NSInteger i = 0; i < (NSInteger)tags.count; i++) {
            if ([tags[i][@"name"] isEqualToString:nm]) { found = i; break; }
        }
        NSDictionary *nd = @{ @"name": nm, @"color": color };
        if (idx >= 0 && idx < (NSInteger)tags.count) tags[idx] = [nd mutableCopy];
        else if (found >= 0) tags[found] = [nd mutableCopy];
        else [tags addObject:[nd mutableCopy]];
        CACHSaveTags(tags);
        [weakSelf reloadTags];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)pickColor:(UIButton *)b {
    NSString *hex = b.accessibilityIdentifier;
    NSArray *dots = objc_getAssociatedObject(self, "cacTagDots");
    UIAlertController *a = objc_getAssociatedObject(self, "cacTagAlert");
    objc_setAssociatedObject(a, "cacPickedColor", hex, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIButton *d in dots) {
        d.layer.borderWidth = [d.accessibilityIdentifier isEqualToString:hex] ? 2.0 : 0.0;
        d.layer.borderColor = [UIColor labelColor].CGColor;
    }
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    return _tags.count;
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)section {
    return @"标签会显示在气泡卡片和详情列表里。左滑可删除。";
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                                reuseIdentifier:nil];
    NSDictionary *t = _tags[ip.row];
    c.textLabel.text = t[@"name"];
    c.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];

    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 18, 18)];
    dot.backgroundColor = CACHSColorFromHex(t[@"color"]);
    dot.layer.cornerRadius = 9.0;
    c.accessoryView = dot;
    c.accessoryType = UITableViewCellAccessoryNone;
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    [self editTagAt:ip.row];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv
trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    UIContextualAction *del =
        [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                title:@"删除"
                                              handler:^(UIContextualAction *act, UIView *v, void (^done)(BOOL)) {
        (void)act; (void)v;
        NSMutableArray *tags = CACHSLoadTags();
        if (ip.row < (NSInteger)tags.count) {
            [tags removeObjectAtIndex:ip.row];
            CACHSaveTags(tags);
        }
        [self reloadTags];
        done(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[del]];
}

@end

#pragma mark - 0.9.384 纪念日详情页（只读）与常用管理

static BOOL CACHSAlarmEffective(NSDictionary *h) {
    return [h[@"remind"] boolValue] && [h[@"alarm"] boolValue];
}

/// 统一倒计时文案：返回大数字/提示语/小胶囊文案（考试按开始/结束区间算）
static void CACHSCountdown(NSDictionary *h, NSString **outKicker, NSString **outBig,
                           NSString **outUnit, BOOL *outToday) {
    NSDate *d = [CACHSDayFmt() dateFromString:h[@"date"] ?: @""];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *today = [cal startOfDayForDate:[NSDate date]];
    NSString *kicker = @"距离还有", *big = @"—", *unit = @"";
    BOOL todayFlag = NO;

    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @"";
    NSString *re = [h[@"rangeEnd"] isKindOfClass:[NSString class]] ? h[@"rangeEnd"] : nil;
    NSDate *end = re.length ? [CACHSDayFmt() dateFromString:re] : nil;

    if (d && [type isEqualToString:kCACHSTypeExam] && end) {
        NSDate *s0 = nil, *e0 = nil;
        CACHSRollExamRange(d, end, [h[@"yearly"] boolValue], &s0, &e0);
        if (!s0) s0 = [cal startOfDayForDate:d];
        if (!e0) e0 = [cal startOfDayForDate:end];
        NSInteger total = (NSInteger)llround([e0 timeIntervalSinceDate:s0] / 86400.0) + 1;
        if (total < 1) total = 1;
        if ([today compare:s0] == NSOrderedAscending) {
            NSInteger rem = (NSInteger)llround([s0 timeIntervalSinceDate:today] / 86400.0);
            kicker = @"距离开始还有";
            big = [NSString stringWithFormat:@"%ld", (long)MAX(0, rem)];
            unit = [NSString stringWithFormat:@"还有 %ld 天 · 共 %ld 天", (long)MAX(0, rem), (long)total];
        } else if ([today compare:e0] == NSOrderedDescending) {
            NSInteger past = (NSInteger)llround([today timeIntervalSinceDate:e0] / 86400.0);
            kicker = @"已经结束";
            big = [NSString stringWithFormat:@"%ld", (long)past];
            unit = [NSString stringWithFormat:@"已结束 %ld 天", (long)past];
        } else {
            NSInteger rem = (NSInteger)llround([e0 timeIntervalSinceDate:today] / 86400.0);
            todayFlag = YES;
            if (rem <= 0) {
                kicker = @"今天";
                big = @"最后一天";
                unit = [NSString stringWithFormat:@"考试进行中 · 共 %ld 天", (long)total];
            } else {
                kicker = @"距离结束还有";
                big = [NSString stringWithFormat:@"%ld", (long)rem];
                unit = [NSString stringWithFormat:@"考试进行中 · 还剩 %ld 天 · 共 %ld 天", (long)rem, (long)total];
            }
        }
    } else if (d) {
        NSInteger days = CACHSDays(h);
        if (days == NSIntegerMax) {
            kicker = @"日期"; big = @"—"; unit = @"日期无效";
        } else if (days > 0) {
            // 精确到时间：若填了时间/日期时间，额外算小时
            NSDate *target = [cal startOfDayForDate:d];
            NSString *dt = [h[@"dateTime"] isKindOfClass:[NSString class]] ? h[@"dateTime"] : nil;
            NSString *tm = [h[@"time"] isKindOfClass:[NSString class]] ? h[@"time"] : nil;
            if ([h[@"yearly"] boolValue]) {
                NSDateComponents *c = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:d];
                c.year = [cal component:NSCalendarUnitYear fromDate:today];
                NSDate *cand = [cal dateFromComponents:c];
                if ([cand compare:today] == NSOrderedAscending) { c.year += 1; cand = [cal dateFromComponents:c]; }
                target = [cal startOfDayForDate:cand];
            }
            NSDateFormatter *hf = [[NSDateFormatter alloc] init];
            hf.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            hf.dateFormat = @"HH:mm";
            NSDate *timed = nil;
            if (dt.length >= 16) {
                timed = [CACHSFullFmt() dateFromString:dt];
                if (timed && [h[@"yearly"] boolValue]) {
                    NSDateComponents *c = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitHour|NSCalendarUnitMinute) fromDate:timed];
                    c.year = [cal component:NSCalendarUnitYear fromDate:target];
                    timed = [cal dateFromComponents:c];
                    if ([timed compare:[NSDate date]] == NSOrderedAscending) { c.year += 1; timed = [cal dateFromComponents:c]; }
                }
            } else if (tm.length) {
                NSDate *t = [hf dateFromString:tm];
                if (t) {
                    NSDateComponents *tc = [cal components:(NSCalendarUnitHour|NSCalendarUnitMinute) fromDate:t];
                    NSDateComponents *dc = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:target];
                    dc.hour = tc.hour; dc.minute = tc.minute;
                    timed = [cal dateFromComponents:dc];
                }
            }
            NSTimeInterval iv = timed ? [timed timeIntervalSinceNow] : [target timeIntervalSinceNow];
            if (iv > 0) {
                NSInteger dd = (NSInteger)(iv / 86400.0);
                NSInteger hh = (NSInteger)((iv - dd * 86400.0) / 3600.0);
                if (dd <= 0 && hh <= 0) { dd = 1; hh = 0; }
                kicker = @"距离还有";
                big = [NSString stringWithFormat:@"%ld", (long)MAX(0, dd)];
                unit = hh > 0 ? [NSString stringWithFormat:@"还有 %ld 天 %ld 小时", (long)MAX(0, dd), (long)hh]
                              : [NSString stringWithFormat:@"还有 %ld 天", (long)MAX(0, dd)];
            } else {
                kicker = @"距离还有"; big = [NSString stringWithFormat:@"%ld", (long)days];
                unit = [NSString stringWithFormat:@"还有 %ld 天", (long)days];
            }
        } else if (days == 0) {
            todayFlag = YES;
            kicker = @"就是";
            big = @"今天";
            NSInteger years = [[NSCalendar currentCalendar] components:NSCalendarUnitYear
                                                              fromDate:d toDate:[NSDate date] options:0].year;
            unit = years > 0 ? [NSString stringWithFormat:@"第 %ld 周年", (long)years] : @"就是今天";
        } else {
            kicker = @"已经过去";
            big = [NSString stringWithFormat:@"%ld", (long)-days];
            unit = [NSString stringWithFormat:@"已过去 %ld 天", (long)-days];
        }
    }
    if (outKicker) *outKicker = kicker;
    if (outBig) *outBig = big;
    if (outUnit) *outUnit = unit;
    if (outToday) *outToday = todayFlag;
}

@interface CACHolidayDetailController : UIViewController
@property (nonatomic) NSInteger index;
@property (nonatomic, copy) void (^onDone)(void);
@end

@implementation CACHolidayDetailController {
    UIScrollView *_scroll;
    NSDictionary *_h;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.title = @"纪念日详情";
    UIBarButtonItem *edit =
        [[UIBarButtonItem alloc] initWithTitle:@"编辑"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(editTapped)];
    self.navigationItem.rightBarButtonItem = edit;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)editTapped {
    CACHolidayForm *f = [[CACHolidayForm alloc] init];
    f.index = self.index;
    __weak typeof(self) ws = self;
    f.onDone = ^{
        if (ws.onDone) ws.onDone();
        dispatch_async(dispatch_get_main_queue(), ^{ [ws reload]; });
    };
    [self.navigationController pushViewController:f animated:YES];
}

- (UILabel *)detailLabel:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.font = font;
    l.textColor = color;
    l.numberOfLines = 0;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    return l;
}

- (UIView *)cardView {
    UIView *v = [[UIView alloc] init];
    v.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    v.layer.cornerRadius = 18.0;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    return v;
}

- (void)reload {
    NSMutableArray *list = CACHSLoad();
    if (self.index < 0 || self.index >= (NSInteger)list.count) return;
    NSDictionary *h = list[self.index];
    _h = h;

    [_scroll removeFromSuperview];
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    sv.alwaysBounceVertical = YES;
    [self.view addSubview:sv];
    _scroll = sv;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [sv addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:sv.contentLayoutGuide.leadingAnchor constant:18],
        [stack.trailingAnchor constraintEqualToAnchor:sv.contentLayoutGuide.trailingAnchor constant:-18],
        [stack.topAnchor constraintEqualToAnchor:sv.contentLayoutGuide.topAnchor constant:16],
        [stack.bottomAnchor constraintEqualToAnchor:sv.contentLayoutGuide.bottomAnchor constant:-36],
        [stack.widthAnchor constraintEqualToAnchor:sv.frameLayoutGuide.widthAnchor constant:-36],
    ]];

    // ---- 顶部大卡片（与胶囊详情同款气质）
    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : kCACHSTypeMemo;
    NSString *tag = CACHSTagOf(h);
    UIColor *tagColor = CACHSColorForTag(tag);
    NSInteger themeIdx = h[@"theme"] ? [h[@"theme"] integerValue] : 0;
    if (themeIdx < 0 || themeIdx > 7) themeIdx = 0;
    UIColor *bg = CACHSThemeSwatch(themeIdx);
    BOOL preset = [h[@"bgPreset"] integerValue] > 0;

    UIView *hero = [[UIView alloc] init];
    hero.layer.cornerRadius = 24.0;
    hero.layer.cornerCurve = kCACornerCurveContinuous;
    hero.clipsToBounds = YES;
    CACHSApplyCardBG(hero, h, bg);
    [hero.heightAnchor constraintGreaterThanOrEqualToConstant:228].active = YES;
    [stack addArrangedSubview:hero];
    UIColor *text = preset ? [UIColor whiteColor] : CACHSPreviewTextColor(bg);
    UIColor *subText = [text colorWithAlphaComponent:0.72];

    UIStackView *heroStack = [[UIStackView alloc] init];
    heroStack.axis = UILayoutConstraintAxisVertical;
    heroStack.spacing = 8;
    heroStack.alignment = UIStackViewAlignmentLeading;
    heroStack.translatesAutoresizingMaskIntoConstraints = NO;
    [hero addSubview:heroStack];
    [NSLayoutConstraint activateConstraints:@[
        [heroStack.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor constant:18],
        [heroStack.trailingAnchor constraintEqualToAnchor:hero.trailingAnchor constant:-18],
        [heroStack.topAnchor constraintEqualToAnchor:hero.topAnchor constant:16],
        [heroStack.bottomAnchor constraintEqualToAnchor:hero.bottomAnchor constant:-16],
    ]];

    // 标签 + 类型 + 闹钟
    UIStackView *topRow = [[UIStackView alloc] init];
    topRow.axis = UILayoutConstraintAxisHorizontal;
    topRow.spacing = 8;
    topRow.alignment = UIStackViewAlignmentCenter;
    UILabel *tagLab = [self detailLabel:tag font:[UIFont systemFontOfSize:11 weight:UIFontWeightBold]
                                  color:CACHSColorLuminance(tagColor) > 0.62 ? [UIColor blackColor] : [UIColor whiteColor]];
    tagLab.backgroundColor = tagColor;
    tagLab.layer.cornerRadius = 10;
    tagLab.layer.cornerCurve = kCACornerCurveContinuous;
    tagLab.clipsToBounds = YES;
    tagLab.textAlignment = NSTextAlignmentCenter;
    [tagLab.widthAnchor constraintGreaterThanOrEqualToConstant:46].active = YES;
    [tagLab.heightAnchor constraintEqualToConstant:22].active = YES;
    [topRow addArrangedSubview:tagLab];
    UILabel *typeLab = [self detailLabel:type font:[UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium] color:subText];
    [topRow addArrangedSubview:typeLab];
    if (CACHSAlarmEffective(h)) {
        UIView *spacer = [[UIView alloc] init];
        [topRow addArrangedSubview:spacer];
        UILabel *bell = [self detailLabel:@"🔔 闹钟提醒" font:[UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold]
                                    color:[UIColor systemYellowColor]];
        bell.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.28];
        bell.layer.cornerRadius = 11;
        bell.layer.cornerCurve = kCACornerCurveContinuous;
        bell.clipsToBounds = YES;
        bell.textAlignment = NSTextAlignmentCenter;
        [bell.heightAnchor constraintEqualToConstant:22].active = YES;
        [bell.widthAnchor constraintGreaterThanOrEqualToConstant:86].active = YES;
        [topRow addArrangedSubview:bell];
    }
    [heroStack addArrangedSubview:topRow];
    [topRow.widthAnchor constraintEqualToAnchor:heroStack.widthAnchor].active = YES;

    UILabel *nameLab = [self detailLabel:(h[@"name"] ?: @"—")
                                    font:[UIFont systemFontOfSize:24 weight:UIFontWeightBold] color:text];
    [heroStack addArrangedSubview:nameLab];

    NSString *kicker = nil, *big = nil, *unit = nil; BOOL isToday = NO;
    CACHSCountdown(h, &kicker, &big, &unit, &isToday);
    UIColor *accent = isToday ? [UIColor systemRedColor] : tagColor;
    if (preset) accent = [UIColor whiteColor];

    UIStackView *countRow = [[UIStackView alloc] init];
    countRow.axis = UILayoutConstraintAxisHorizontal;
    countRow.alignment = UIStackViewAlignmentLastBaseline;
    countRow.spacing = 8;
    UILabel *bigLabel = [self detailLabel:[NSString stringWithFormat:@"%@ %@", kicker, big]
                                     font:[UIFont systemFontOfSize:34 weight:UIFontWeightHeavy] color:accent];
    bigLabel.numberOfLines = 1;
    bigLabel.adjustsFontSizeToFitWidth = YES;
    bigLabel.minimumScaleFactor = 0.55;
    [countRow addArrangedSubview:bigLabel];
    [heroStack addArrangedSubview:countRow];
    [countRow.widthAnchor constraintEqualToAnchor:heroStack.widthAnchor].active = YES;

    UILabel *unitLab = [self detailLabel:unit font:[UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold] color:text];
    unitLab.backgroundColor = [accent colorWithAlphaComponent:0.18];
    unitLab.layer.cornerRadius = 12;
    unitLab.layer.cornerCurve = kCACornerCurveContinuous;
    unitLab.clipsToBounds = YES;
    unitLab.textAlignment = NSTextAlignmentCenter;
    unitLab.text = [NSString stringWithFormat:@"  %@  ", unit];
    [heroStack addArrangedSubview:unitLab];

    // 日期 / 时间
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    NSDate *dd = [CACHSDayFmt() dateFromString:h[@"date"] ?: @""];
    df.dateFormat = @"yyyy年M月d日 EEEE";
    NSString *dateLine = dd ? [df stringFromDate:dd] : @"未设置日期";
    if ([h[@"yearly"] boolValue] && ![type isEqualToString:kCACHSTypeExam]) dateLine = [dateLine stringByAppendingString:@" · 每年"];
    if ([type isEqualToString:kCACHSTypeExam]) {
        NSDate *ed2 = [h[@"rangeEnd"] isKindOfClass:[NSString class]] ? [CACHSDayFmt() dateFromString:h[@"rangeEnd"]] : nil;
        if (ed2) {
            NSDateFormatter *mf = [[NSDateFormatter alloc] init];
            mf.dateFormat = @"M月d日";
            mf.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
            dateLine = [NSString stringWithFormat:@"%@ — %@", dateLine, [mf stringFromDate:ed2]];
        }
    }
    NSString *tm = [h[@"time"] isKindOfClass:[NSString class]] ? h[@"time"] : nil;
    if (tm.length) dateLine = [dateLine stringByAppendingFormat:@" %@", tm];
    UILabel *dateLab = [self detailLabel:dateLine font:[UIFont systemFontOfSize:12.5] color:subText];
    [heroStack addArrangedSubview:dateLab];

    // 地址 + 导航
    NSString *addr = [h[@"address"] isKindOfClass:[NSString class]] ? h[@"address"] : nil;
    if (addr.length) {
        UIButton *navBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [navBtn setTitle:@"  导航" forState:UIControlStateNormal];
        [navBtn setImage:[UIImage systemImageNamed:@"location.fill"] forState:UIControlStateNormal];
        navBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        navBtn.tintColor = [UIColor whiteColor];
        navBtn.backgroundColor = [UIColor systemBlueColor];
        navBtn.layer.cornerRadius = 14;
        navBtn.layer.cornerCurve = kCACornerCurveContinuous;
        navBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
        [navBtn.heightAnchor constraintEqualToConstant:30].active = YES;
        [navBtn addTarget:self action:@selector(navTapped) forControlEvents:UIControlEventTouchUpInside];
        [heroStack addArrangedSubview:navBtn];
        UILabel *addrLab = [self detailLabel:[NSString stringWithFormat:@"📍 %@", addr]
                                        font:[UIFont systemFontOfSize:11.5] color:subText];
        [heroStack addArrangedSubview:addrLab];
    }

    // ---- 信息卡
    UIView *info = [self cardView];
    [stack addArrangedSubview:info];
    UIStackView *infoStack = [[UIStackView alloc] init];
    infoStack.axis = UILayoutConstraintAxisVertical;
    infoStack.spacing = 10;
    infoStack.translatesAutoresizingMaskIntoConstraints = NO;
    [info addSubview:infoStack];
    [NSLayoutConstraint activateConstraints:@[
        [infoStack.leadingAnchor constraintEqualToAnchor:info.leadingAnchor constant:16],
        [infoStack.trailingAnchor constraintEqualToAnchor:info.trailingAnchor constant:-16],
        [infoStack.topAnchor constraintEqualToAnchor:info.topAnchor constant:14],
        [infoStack.bottomAnchor constraintEqualToAnchor:info.bottomAnchor constant:-14],
    ]];

    NSMutableArray *rows = [NSMutableArray array];
    [rows addObject:@[ @"类型", type]];
    [rows addObject:@[ @"标签", tag]];
    [rows addObject:@[ @"提醒", [h[@"remind"] boolValue] ? @"已开启" : @"未开启"]];
    if (CACHSAlarmEffective(h)) {
        NSArray *ts = [h[@"times"] isKindOfClass:[NSArray class]] ? h[@"times"] : nil;
        [rows addObject:@[ @"闹钟", ts.count ? [NSString stringWithFormat:@"持续响铃 · %@", [ts componentsJoinedByString:@" / "]]
                                              : @"持续响铃" ]];
    } else if ([h[@"remind"] boolValue]) {
        NSArray *ts = [h[@"times"] isKindOfClass:[NSArray class]] ? h[@"times"] : nil;
        if (ts.count) [rows addObject:@[ @"提醒时间", [ts componentsJoinedByString:@" / "]]];
    }
    NSArray *exams = [h[@"exams"] isKindOfClass:[NSArray class]] ? h[@"exams"] : nil;
    if (exams.count) {
        NSMutableArray *es = [NSMutableArray array];
        for (NSDictionary *e in exams) {
            NSString *en = [e[@"name"] isKindOfClass:[NSString class]] && [e[@"name"] length] ? e[@"name"] : @"";
            NSString *at = [e[@"at"] isKindOfClass:[NSString class]] ? e[@"at"] : @"";
            NSString *end = [e[@"end"] isKindOfClass:[NSString class]] ? e[@"end"] : @"";
            NSString *span = end.length ? [NSString stringWithFormat:@"%@ – %@", at, end] : at;
            [es addObject:en.length ? [NSString stringWithFormat:@"%@ %@", en, span] : span];
        }
        if (es.count) [rows addObject:@[ @"考试场次", [es componentsJoinedByString:@"\n"]]];
    }
    if (addr.length) [rows addObject:@[ @"导航地址", addr]];

    for (NSArray *row in rows) {
        UIStackView *r = [[UIStackView alloc] init];
        r.axis = UILayoutConstraintAxisHorizontal;
        r.alignment = UIStackViewAlignmentTop;
        r.spacing = 10;
        UILabel *k = [self detailLabel:row[0] font:[UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]
                                 color:[UIColor secondaryLabelColor]];
        [k.widthAnchor constraintEqualToConstant:74].active = YES;
        UILabel *v = [self detailLabel:row[1] font:[UIFont systemFontOfSize:14] color:[UIColor labelColor]];
        [r addArrangedSubview:k];
        [r addArrangedSubview:v];
        [infoStack addArrangedSubview:r];
    }

    // ---- 备注
    NSString *note = [h[@"note"] isKindOfClass:[NSString class]] ? h[@"note"] : @"";
    UIView *noteCard = [self cardView];
    [stack addArrangedSubview:noteCard];
    UILabel *noteTitle = [self detailLabel:@"备注" font:[UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]
                                     color:[UIColor secondaryLabelColor]];
    UILabel *noteBody = [self detailLabel:(note.length ? note : @"没有备注，点右上角「编辑」可以补充")
                                     font:[UIFont systemFontOfSize:14.5]
                                    color:note.length ? [UIColor labelColor] : [UIColor tertiaryLabelColor]];
    [noteCard addSubview:noteTitle];
    [noteCard addSubview:noteBody];
    [NSLayoutConstraint activateConstraints:@[
        [noteTitle.leadingAnchor constraintEqualToAnchor:noteCard.leadingAnchor constant:16],
        [noteTitle.trailingAnchor constraintEqualToAnchor:noteCard.trailingAnchor constant:-16],
        [noteTitle.topAnchor constraintEqualToAnchor:noteCard.topAnchor constant:14],
        [noteBody.leadingAnchor constraintEqualToAnchor:noteCard.leadingAnchor constant:16],
        [noteBody.trailingAnchor constraintEqualToAnchor:noteCard.trailingAnchor constant:-16],
        [noteBody.topAnchor constraintEqualToAnchor:noteTitle.bottomAnchor constant:8],
        [noteBody.bottomAnchor constraintEqualToAnchor:noteCard.bottomAnchor constant:-16],
    ]];
}

- (void)navTapped {
    NSString *addr = [_h[@"address"] isKindOfClass:[NSString class]] ? _h[@"address"] : nil;
    NSString *title = [_h[@"name"] isKindOfClass:[NSString class]] ? _h[@"name"] : @"";
    CACHSOpenMap(addr, title, self);
}

@end

// 0.9.384：管理页「常用」——新增 / 管理自定义常用类型
@interface CACHSCommonManager : UITableViewController
@end

@implementation CACHSCommonManager {
    NSArray *_custom;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"常用";
    self.tableView.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self
                                                      action:@selector(addCommon)];
    [self reloadCommon];
}

- (void)reloadCommon {
    _custom = CACHSCommonCustom();
    [self.tableView reloadData];
}

- (void)addCommon {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"新增常用类型"
                                                               message:@"输入名称后，再选择它的类型"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"例如：体检、还房贷、家长会";
    }];
    // 先给「取消」，再放四种类型，点哪个就按哪个类型保存
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    NSArray *types = @[ @"生日", @"纪念日", @"考试", @"其他" ];
    __weak typeof(self) ws = self;
    for (NSInteger i = 0; i < types.count; i++) {
        NSString *type = types[i];
        NSInteger typeIdx = (NSInteger)i;
        [a addAction:[UIAlertAction actionWithTitle:type style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *act) {
            (void)act;
            NSString *nm = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (!nm.length) return;
            NSMutableArray *arr = [NSMutableArray arrayWithArray:CACHSReadArray(@"CACHSCommon")];
            for (NSDictionary *d in arr) {
                if ([d isKindOfClass:[NSDictionary class]] && [d[@"name"] isEqualToString:nm]) return;
            }
            NSString *tag = [type isEqualToString:@"纪念日"] ? @"纪念日" : type;
            [arr addObject:@{ @"name": nm, @"type": @(typeIdx), @"typeName": type, @"tag": tag }];
            CACHSaveCommonCustom(arr);
            [ws reloadCommon];
            // 刷新表单里的模板列表（如果表单还活着）
            [[NSNotificationCenter defaultCenter] postNotificationName:@"CACHSTemplatesChanged" object:nil];
        }]];
    }
    [self presentViewController:a animated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return MAX(1, (NSInteger)_custom.count);
    return (NSInteger)CACHSQuickTemplates().count - (NSInteger)_custom.count;
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"我的常用" : @"内置常用";
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)section {
    return section == 0 ? @"点右上角 ＋ 新增常用类型；左滑可删除。新增后会在「添加纪念日 → 常用」里出现。" : nil;
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return 54.0;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    if (ip.section == 0) {
        if (_custom.count == 0) {
            c.selectionStyle = UITableViewCellSelectionStyleNone;
            c.textLabel.text = @"还没有自定义常用";
            c.textLabel.textColor = [UIColor secondaryLabelColor];
            c.detailTextLabel.text = @"点右上角 ＋ 新增一个常用类型";
            c.detailTextLabel.textColor = [UIColor tertiaryLabelColor];
            return c;
        }
        NSDictionary *d = _custom[ip.row];
        c.textLabel.text = d[@"name"];
        c.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
        NSString *tn = [d[@"typeName"] isKindOfClass:[NSString class]] ? d[@"typeName"] : @"纪念日";
        c.detailTextLabel.text = [NSString stringWithFormat:@"%@ · 点「添加纪念日 → 常用」直接套用", tn];
        c.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        return c;
    }
    NSArray *all = CACHSQuickTemplates();
    NSUInteger start = _custom.count;
    NSUInteger idx = start + (NSUInteger)ip.row;
    if (idx >= all.count) return c;
    NSDictionary *d = all[idx];
    c.textLabel.text = d[@"name"];
    c.textLabel.textColor = [UIColor secondaryLabelColor];
    c.detailTextLabel.text = d[@"tag"];
    c.detailTextLabel.textColor = [UIColor tertiaryLabelColor];
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    return c;
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv
trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section != 0 || _custom.count == 0) return nil;
    UIContextualAction *del =
        [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除"
                                              handler:^(UIContextualAction *act, UIView *v, void (^done)(BOOL)) {
        (void)act; (void)v;
        NSMutableArray *arr = [NSMutableArray arrayWithArray:CACHSReadArray(@"CACHSCommon")];
        NSDictionary *target = self->_custom[ip.row];
        [arr removeObject:target];
        if ([arr indexOfObject:target] != NSNotFound) [arr removeObject:target];
        CACHSaveCommonCustom(arr);
        [self reloadCommon];
        done(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[del]];
}

@end

#pragma mark - 管理列表

@interface CACHSHolidayCell : UITableViewCell
@property (nonatomic, strong) CACHSRibbonView *ribbon;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *subLabel;
@property (nonatomic, strong) UILabel *daysLabel;
@end

@implementation CACHSHolidayCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        _ribbon = [[CACHSRibbonView alloc] initWithFrame:CGRectMake(16, 12, 50, 18)];
        _ribbon.backgroundColor = [UIColor clearColor];
        [self.contentView addSubview:_ribbon];

        _nameLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 34, 180, 20)];
        _nameLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
        [self.contentView addSubview:_nameLabel];

        _subLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 54, 250, 16)];
        _subLabel.font = [UIFont systemFontOfSize:11.5];
        _subLabel.textColor = [UIColor secondaryLabelColor];
        _subLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_subLabel];

        _daysLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 70, 30)];
        _daysLabel.textAlignment = NSTextAlignmentRight;
        _daysLabel.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
        [self.contentView addSubview:_daysLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    _daysLabel.frame = CGRectMake(w - 92, 22, 70, 30);
    _subLabel.frame = CGRectMake(16, 54, w - 120, 16);
    _nameLabel.frame = CGRectMake(16, 34, w - 120, 20);
}

@end

@interface CACHolidayPopupSettingsController : PSListController
@end

@interface CACHolidayManager : UITableViewController
@property (nonatomic, copy) void (^onClose)(void);
@end

@implementation CACHolidayManager {
    NSMutableArray *_items;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"纪念日 / 考试";
    UIBarButtonItem *add =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self
                                                      action:@selector(addNew)];
    UIBarButtonItem *tags =
        [[UIBarButtonItem alloc] initWithTitle:@"标签"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(openTags)];
    UIBarButtonItem *common =
        [[UIBarButtonItem alloc] initWithTitle:@"常用"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(openCommon)];
    self.navigationItem.rightBarButtonItems = @[add, tags, common];
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self
                                                      action:@selector(done)];
    [self reload];
}

- (void)reload {
    _items = CACHSLoad();
    [self.tableView reloadData];
}

- (void)done {
    if (self.onClose) self.onClose();
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)openTags {
    CACHTagManager *m = [[CACHTagManager alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [self.navigationController pushViewController:m animated:YES];
}

- (void)openCommon {
    CACHSCommonManager *m = [[CACHSCommonManager alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [self.navigationController pushViewController:m animated:YES];
}

- (void)addNew {
    CACHolidayForm *f = [[CACHolidayForm alloc] init];
    f.index = -1;
    __weak typeof(self) weakSelf = self;
    f.onDone = ^{ [weakSelf reload]; };
    [self.navigationController pushViewController:f animated:YES];
}

- (void)editRow:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)_items.count) return;
    CACHolidayForm *f = [[CACHolidayForm alloc] init];
    f.index = row;
    __weak typeof(self) weakSelf = self;
    f.onDone = ^{ [weakSelf reload]; };
    [self.navigationController pushViewController:f animated:YES];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    if (section == 1) return 1;
    return _items.count + (_items.count == 0 ? 1 : 0);
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == 1) return 58.0;
    return _items.count ? 82.0 : 60.0;
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)section {
    if (section == 1) return @"弹窗主题、背景、稍后提醒时长与备注显示设置已收纳到这里。";
    return _items.count ? @"点击条目查看详情，详情页右上角「编辑」可修改；左滑仍可快速修改或删除。" : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == 1) {
        UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                                    reuseIdentifier:nil];
        c.textLabel.text = @"纪念日弹窗";
        c.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        c.detailTextLabel.text = @"主题 · 背景 · 稍后提醒 · 备注显示";
        c.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        c.imageView.image = [UIImage systemImageNamed:@"rectangle.inset.filled.and.person.filled"];
        c.imageView.tintColor = [UIColor systemIndigoColor];
        return c;
    }
    if (_items.count == 0) {
        UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                                    reuseIdentifier:nil];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        c.textLabel.text = @"还没有纪念日";
        c.textLabel.textColor = [UIColor secondaryLabelColor];
        c.detailTextLabel.text = @"点右上角 ＋ 添加一个";
        c.detailTextLabel.textColor = [UIColor tertiaryLabelColor];
        return c;
    }

    static NSString *rid = @"CACHSHolidayCell";
    CACHSHolidayCell *c = [tv dequeueReusableCellWithIdentifier:rid];
    if (!c) c = [[CACHSHolidayCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid];

    NSDictionary *h = _items[ip.row];
    NSString *tag = CACHSTagOf(h);
    CGSize rs = CACHSRibbonSize(tag);
    c.ribbon.frame = CGRectMake(16, 12, rs.width, rs.height);
    c.ribbon.text = tag;
    c.ribbon.fill = CACHSColorForTag(tag);

    c.nameLabel.text = h[@"name"];
    c.subLabel.text = CACHSSubtitle(h);

    NSInteger days = CACHSDays(h);
    if (days == NSIntegerMax) {
        c.daysLabel.text = @"—";
        c.daysLabel.textColor = [UIColor secondaryLabelColor];
    } else if (days <= 0) {
        c.daysLabel.text = @"今天";
        c.daysLabel.textColor = [UIColor systemRedColor];
    } else {
        c.daysLabel.text = [NSString stringWithFormat:@"%ld", (long)days];
        c.daysLabel.textColor = CACHSColorForTag(tag);
    }
    c.accessoryType = UITableViewCellAccessoryNone;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 1) {
        CACHolidayPopupSettingsController *p = [[CACHolidayPopupSettingsController alloc] init];
        [self.navigationController pushViewController:p animated:YES];
        return;
    }
    if (_items.count == 0) return;
    // 0.9.384：点条目先看详情，不再直接进编辑；编辑按钮在详情页右上角，左滑仍保留修改/删除
    CACHolidayDetailController *d = [[CACHolidayDetailController alloc] init];
    d.index = ip.row;
    __weak typeof(self) weakSelf = self;
    d.onDone = ^{ [weakSelf reload]; };
    [self.navigationController pushViewController:d animated:YES];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv
trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section != 0 || _items.count == 0) return nil;

    UIContextualAction *edit =
        [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                title:@"修改"
                                              handler:^(UIContextualAction *act, UIView *v, void (^done)(BOOL)) {
        (void)act; (void)v;
        done(YES);
        [self editRow:ip.row];
    }];
    edit.backgroundColor = [UIColor systemBlueColor];

    UIContextualAction *del =
        [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                title:@"删除"
                                              handler:^(UIContextualAction *act, UIView *v, void (^done)(BOOL)) {
        (void)act; (void)v;
        NSMutableArray *list = CACHSLoad();
        if (ip.row < (NSInteger)list.count) {
            [list removeObjectAtIndex:ip.row];
            CACHSave(list);
        }
        [self reload];
        done(YES);
    }];

    UISwipeActionsConfiguration *cfg =
        [UISwipeActionsConfiguration configurationWithActions:@[del, edit]];
    cfg.performsFirstActionWithFullSwipe = NO;
    return cfg;
}

@end

#pragma mark - 0.9.383：从设置页直接弹出纪念日管理（绕开 PSListController 壳页）

void CACHolidayPresentManager(UIViewController *from) {
    if (!from) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        CACHolidayManager *m = [[CACHolidayManager alloc] initWithStyle:UITableViewStyleInsetGrouped];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:m];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [from presentViewController:nav animated:YES completion:nil];
    });
}

#pragma mark - 纪念日弹窗设置（从快捷时间胶囊收纳）

@implementation CACHolidayPopupSettingsController

static PSSpecifier *CACHSPopupList(id target, NSString *label, NSString *key,
                                   id def, NSArray *titles, NSArray *values) {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:label
                                                     target:target
                                                        set:@selector(setPreferenceValue:specifier:)
                                                        get:@selector(readPreferenceValue:)
                                                     detail:NSClassFromString(@"PSListItemsController")
                                                       cell:2
                                                        edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:kCACHoliDomain forKey:@"defaults"];
    [sp setProperty:def forKey:@"default"];
    [sp setProperty:titles forKey:@"validTitles"];
    [sp setProperty:values forKey:@"validValues"];
    [sp setProperty:titles forKey:@"Titles"];
    [sp setProperty:values forKey:@"Values"];
    [sp setProperty:kCACHoliNotify forKey:@"PostNotification"];
    return sp;
}

static PSSpecifier *CACHSPopupText(id target, NSString *label, NSString *key,
                                   NSString *def, NSString *footer) {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:label
                                                     target:target
                                                        set:@selector(setPreferenceValue:specifier:)
                                                        get:@selector(readPreferenceValue:)
                                                     detail:nil
                                                       cell:4
                                                        edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:kCACHoliDomain forKey:@"defaults"];
    [sp setProperty:def forKey:@"default"];
    [sp setProperty:kCACHoliNotify forKey:@"PostNotification"];
    [sp setProperty:footer forKey:@"footerText"];
    [sp setProperty:@"UITextAutocapitalizationTypeNone" forKey:@"AutocapitalizationType"];
    [sp setProperty:@"UITextAutocorrectionTypeNo" forKey:@"AutocorrectionType"];
    return sp;
}

static PSSpecifier *CACHSPopupSwitch(id target, NSString *label, NSString *key, BOOL def) {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:label
                                                     target:target
                                                        set:@selector(setPreferenceValue:specifier:)
                                                        get:@selector(readPreferenceValue:)
                                                     detail:nil
                                                       cell:6
                                                        edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:kCACHoliDomain forKey:@"defaults"];
    [sp setProperty:@(def) forKey:@"default"];
    [sp setProperty:kCACHoliNotify forKey:@"PostNotification"];
    return sp;
}

- (NSArray *)specifiers {
    self.title = @"纪念日弹窗";
    NSArray *items = @[
        [PSSpecifier groupSpecifierWithName:@"主题与背景"],
        CACHSPopupList(self, @"弹窗主题（独立于卡片详情）", @"CACPopupTheme", @-1,
                       @[@"跟随类型颜色", @"深色", @"浅色", @"午夜蓝", @"霓虹", @"纸质", @"森林", @"樱花", @"液态"],
                       @[@-1, @0, @1, @2, @3, @4, @5, @6, @7]),
        CACHSPopupList(self, @"弹窗背景", @"CACPopupBgMode", @0,
                       @[@"主题默认底色", @"自定义底色", @"自定义背景图"], @[@0, @1, @2]),
        CACHSPopupList(self, @"弹窗默认底色", @"CACPopupBgColor", @"#101828",
                       @[@"深空灰", @"午夜蓝", @"樱花粉", @"纸质米白", @"森林绿", @"霓虹黑", @"纯黑", @"纯白"],
                       @[@"#101828", @"#1B2F52", @"#FFF0F5", @"#FBF7EF", @"#14342A", @"#0E1319", @"#000000", @"#FFFFFF"]),
        CACHSPopupText(self, @"背景图路径", @"CACPopupBgImage", @"",
                       @"选择「自定义背景图」后填图片绝对路径，例如 /var/mobile/Media/DCIM/100APPLE/IMG_0001.JPG。留空则回退到主题底色。"),
        [PSSpecifier groupSpecifierWithName:@"提醒与展示"],
        CACHSPopupList(self, @"稍后提醒时长", @"CACSnoozeMinutes", @10,
                       @[@"5 分钟", @"10 分钟", @"30 分钟"], @[@5, @10, @30]),
        CACHSPopupSwitch(self, @"弹窗显示备注", @"CACPopupShowNote", YES),
    ];
    return items;
}

@end

#pragma mark - 入口（Preferences 里的那个壳页面）

@interface CACHolidayListController : PSListController
@end

@implementation CACHolidayListController

- (id)init {
    if ((self = [super init])) {
        self.title = @"纪念日 / 考试";
    }
    return self;
}

- (NSArray *)specifiers {
    // 壳体页面：不放任何可点 cell，但必须返回合法 PSSpecifier，
    // 返回空数组会让 PSListController 的 prepareSpecifiersMetadata 抛异常闪退。
    PSSpecifier *g = [PSSpecifier groupSpecifierWithName:@"纪念日 / 考试"];
    [g setProperty:@"管理页会自动弹出，关闭后返回设置。" forKey:@"footerText"];
    return @[g];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.presentedViewController) return;

    CACHolidayManager *m = [[CACHolidayManager alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:m];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;

    __weak typeof(self) weakSelf = self;
    m.onClose = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.navigationController &&
                weakSelf.navigationController.topViewController == weakSelf) {
                [weakSelf.navigationController popViewControllerAnimated:YES];
            }
        });
    };
    [self presentViewController:nav animated:YES completion:nil];
}

@end

#pragma mark - 油价省份选择（0.9.348：点击 → push 搜索列表，选中立即生效）

static NSString *const kCACOilNotify = @"com.dev.callassiststatusbar.RefreshOil";

static NSArray<NSString *> *CACProvinceList(void) {
    static NSArray *list = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        list = @[@"北京", @"天津", @"河北", @"山西", @"内蒙古", @"辽宁", @"吉林", @"黑龙江",
                 @"上海", @"江苏", @"浙江", @"安徽", @"福建", @"江西", @"山东", @"河南",
                 @"湖北", @"湖南", @"广东", @"广西", @"海南", @"重庆", @"四川", @"贵州",
                 @"云南", @"西藏", @"陕西", @"甘肃", @"青海", @"宁夏", @"新疆"];
    });
    return list;
}

static NSString *CACProvinceCurrent(void) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCACHoliDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("CACOilProvince"),
                                                    (__bridge CFStringRef)kCACHoliDomain);
    NSString *p = (__bridge NSString *)v;
    if (v) CFRelease(v);
    return [p isKindOfClass:[NSString class]] && p.length ? p : @"浙江";
}

static void CACProvinceSave(NSString *prov) {
    CFPreferencesSetAppValue(CFSTR("CACOilProvince"), (__bridge CFPropertyListRef)prov,
                             (__bridge CFStringRef)kCACHoliDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCACHoliDomain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kCACOilNotify, NULL, NULL, YES);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kCACHoliNotify, NULL, NULL, YES);
}

/// 省份列表：顶部独立 UISearchBar（不用 UISearchController 集成到 navigationItem，
/// ★ 那套在 Preferences 的 PSListController 导航栈里点击经常不触发）
@interface CACProvinceTable : UITableViewController <UISearchBarDelegate>
@property (nonatomic, strong) NSArray<NSString *> *shown;
@end

@implementation CACProvinceTable

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"选择油价省份";
    self.shown = CACProvinceList();

    // 表格头放一个独立搜索框
    UISearchBar *bar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 0, 44)];
    bar.placeholder = @"搜索省份";
    bar.delegate = self;
    self.tableView.tableHeaderView = bar;
    self.tableView.tableFooterView = [UIView new];
}

- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)searchText {
    NSString *q = searchText ?: @"";
    if (!q.length) {
        self.shown = CACProvinceList();
    } else {
        NSMutableArray *a = [NSMutableArray array];
        for (NSString *p in CACProvinceList()) {
            if ([p rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) [a addObject:p];
        }
        self.shown = [a copy];
    }
    [self.tableView reloadData];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)bar {
    [bar resignFirstResponder];
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.shown.count;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"prov";
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:cid];
    if (!c) c = [[ UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
    NSString *p = self.shown[ip.row];
    c.textLabel.text = p;
    c.accessoryType = [p isEqualToString:CACProvinceCurrent()]
                    ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.row >= (NSInteger)self.shown.count) return;
    NSString *p = self.shown[ip.row];
    CACProvinceSave(p);
    // 回到设置页（push 栈：pop 一层即回到壳页，壳页会 reload 显示新省份）
    if (self.navigationController.viewControllers.count > 1) {
        [self.navigationController popViewControllerAnimated:YES];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

@end

/// 壳页：显示当前省份，点击 push 列表页。选中返回后自动 reload 刷新当前值。
@interface CACProvincePicker : PSListController
@end

@implementation CACProvincePicker

- (id)init {
    if ((self = [super init])) self.title = @"油价省份";
    return self;
}

- (NSArray *)specifiers {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:@"当前省份"
                                                     target:self
                                                        set:nil
                                                        get:@selector(cacCurrentProvince)
                                                     detail:nil
                                                       cell:1
                                                       edit:nil];
    // ★ 0.9.349：必须用 PSLinkCell(1)。之前用 2(PSLinkListCell) 但没有 validValues，
    //   Preferences 会按「选项列表」渲染，点击经常不跳转 —— 这就是「选不中」的根因之一。
    PSSpecifier *link = [PSSpecifier preferenceSpecifierNamed:@"点击选择省份（可搜索）"
                                                      target:self
                                                         set:nil
                                                         get:nil
                                                      detail:nil
                                                        cell:1
                                                        edit:nil];
    [link setProperty:@"CACProvinceTable" forKey:@"detail"];
    [link setProperty:@(YES) forKey:@"isController"];
    return @[sp, link];
}

- (NSString *)cacCurrentProvince { return CACProvinceCurrent(); }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadSpecifiers];   // 选中返回后刷新「当前省份」显示
}

@end
