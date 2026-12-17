//
//  CACHolidayAlarm.m
//  顶栏时间Assit —— 纪念日 / 考试 到点提醒（含闹钟响铃）
//
//  ★ 为什么放在 SpringBoard 进程里：
//    ① 只有它一直在跑（锁屏、全屏 App 里也不会被挂起）；
//    ② 提醒要能盖在锁屏上面 —— 自己开一个 UIWindowLevelAlert 级别的窗口最稳；
//    ③ 不依赖通知权限（tweak 进程申请 UNUserNotificationCenter 授权拿不到弹窗）。
//
//  数据：com.zhuifeng.dateinfo / CACHolidays
//    @{ name, date:"yyyy-MM-dd", note, yearly, type, rangeEnd, remind, time:"HH:mm", alarm }
//  类型「考试」且有 rangeEnd 时：date ~ rangeEnd 之间**每天**都按 time 提醒。
//
//  已提醒过的记录写在同域的 CACAlarmFired（name|yyyy-MM-dd|HH:mm → 时间戳），
//  这样 respring / 重启 SpringBoard 不会重复响。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>

static NSString *const kCACAHAlarmDomain = @"com.zhuifeng.dateinfo";
static NSString *const kCACAHAlarmKey    = @"CACHolidays";
static NSString *const kCACAHFiredKey    = @"CACAlarmFired";

static UIWindow        *gCACAHWindow = nil;
static UIView            *gCACAHCard  = nil;
static NSTimer         *gCACAHBellTimer = nil;
static NSInteger        gCACAHBellTicks = 0;
static NSMutableDictionary *gCACAHFired = nil;
static NSTimer         *gCACAHSnoozeTimer = nil; // 稍后提醒：独立定时器，不靠 15s 轮询
static NSString        *gCACAHSnoozedKey = nil;  // 正在稍后的条目，防止轮询重复弹
static BOOL             gCACAHBellOn = NO;
static AVAudioPlayer   *gCACAHPlayer = nil;
static BOOL             gCACAHInstalled = NO;

#pragma mark - 日志

static void CACAHLog(NSString *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);

    NSString *path = @"/var/mobile/Library/Preferences/cac_alarm.log";
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:path]) [fm createFileAtPath:path contents:nil attributes:nil];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!fh) return;
    [fh seekToEndOfFile];
    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [NSDate date], msg];
    [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    [fh closeFile];
}

#pragma mark - 数据

static NSArray *CACAHLoadHolidays(void) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCACAHAlarmDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kCACAHAlarmKey,
                                                    (__bridge CFStringRef)kCACAHAlarmDomain);
    NSArray *out = nil;
    if (v) {
        if (CFGetTypeID(v) == CFArrayGetTypeID()) out = [(__bridge NSArray *)v copy];
        CFRelease(v);
    }
    return out ?: @[];
}

static NSMutableDictionary *CACAHFiredMap(void) {
    if (gCACAHFired) return gCACAHFired;
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kCACAHFiredKey,
                                                    (__bridge CFStringRef)kCACAHAlarmDomain);
    NSDictionary *d = nil;
    if (v) {
        if (CFGetTypeID(v) == CFDictionaryGetTypeID()) d = (__bridge NSDictionary *)v;
        CFRelease(v);
    }
    gCACAHFired = [d isKindOfClass:[NSDictionary class]] ? [d mutableCopy] : [NSMutableDictionary dictionary];
    return gCACAHFired;
}

static void CACAHFiredSave(void) {
    CFPreferencesSetAppValue((__bridge CFStringRef)kCACAHFiredKey,
                             (__bridge CFPropertyListRef)CACAHFiredMap(),
                             (__bridge CFStringRef)kCACAHAlarmDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCACAHAlarmDomain);
}

static NSDateFormatter *CACAHDayFmt(void) {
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

/// 0.9.377：考试精确到分钟 "yyyy-MM-dd HH:mm"
static NSDateFormatter *CACAHFullFmt(void) {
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

/// 考试多场次：exams = @[ @{ @"name":..., @"at": @"yyyy-MM-dd HH:mm" } ]
static NSArray<NSDictionary *> *CACAHExams(NSDictionary *h) {
    id arr = h[@"exams"];
    if (![arr isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (id e in (NSArray *)arr) {
        if (![e isKindOfClass:[NSDictionary class]]) continue;
        NSString *at = [e[@"at"] isKindOfClass:[NSString class]] ? e[@"at"] : nil;
        if (at.length < 16 || ![CACAHFullFmt() dateFromString:at]) continue;
        [out addObject:e];
    }
    return out;
}

#pragma mark - 判定

/// 今天是不是这个条目的提醒日（考试区间内每天都算）
static BOOL CACAHIsReminderDay(NSDictionary *h, NSDate *today) {
    NSDate *sd = [CACAHDayFmt() dateFromString:h[@"date"] ?: @""];
    if (!sd) return NO;

    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @"";
    NSString *re   = [h[@"rangeEnd"] isKindOfClass:[NSString class]] ? h[@"rangeEnd"] : nil;
    NSDate *ed     = re.length ? [CACAHDayFmt() dateFromString:re] : nil;

    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *t0 = [cal startOfDayForDate:today];

    // ★ 0.9.377：多场考试，任意一场的日期命中今天就算提醒日
    if ([type isEqualToString:@"考试"]) {
        for (NSDictionary *e in CACAHExams(h)) {
            NSDate *edate = [CACAHFullFmt() dateFromString:e[@"at"]];
            if (edate && [cal isDate:[cal startOfDayForDate:edate] inSameDayAsDate:t0]) return YES;
        }
        NSString *dt = [h[@"dateTime"] isKindOfClass:[NSString class]] ? h[@"dateTime"] : nil;
        NSDate *mainDT = dt.length ? [CACAHFullFmt() dateFromString:dt] : nil;
        if (mainDT && [cal isDate:[cal startOfDayForDate:mainDT] inSameDayAsDate:t0]) return YES;
    }

    if ([type isEqualToString:@"考试"] && ed) {
        NSDate *s0 = [cal startOfDayForDate:sd];
        NSDate *e0 = [cal startOfDayForDate:ed];
        // ★ 0.9.362：「区间内每天提醒」关掉时，只在开始日提醒一次
        BOOL everyDay = h[@"rangeEveryDay"] ? [h[@"rangeEveryDay"] boolValue] : YES;
        if (!everyDay) return [cal isDate:s0 inSameDayAsDate:t0];
        return ([t0 compare:s0] != NSOrderedAscending && [t0 compare:e0] != NSOrderedDescending);
    }

    if ([h[@"yearly"] boolValue]) {
        NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                     fromDate:sd];
        c.year = [cal component:NSCalendarUnitYear fromDate:t0];
        NSDate *cand = [cal dateFromComponents:c];
        return cand && [cal isDate:cand inSameDayAsDate:t0];
    }
    return [cal isDate:sd inSameDayAsDate:t0];
}

static NSInteger CACAHMinutes(NSDate *d) {
    NSDateComponents *c = [[NSCalendar currentCalendar] components:(NSCalendarUnitHour | NSCalendarUnitMinute)
                                                          fromDate:d];
    return c.hour * 60 + c.minute;
}

/// 一个条目可以有多个提醒时间点：优先 times 数组，兼容旧的单个 time。
static NSArray<NSString *> *CACAHTimeList(NSDictionary *h) {
    NSMutableArray *out = [NSMutableArray array];
    id arr = h[@"times"];
    if ([arr isKindOfClass:[NSArray class]]) {
        for (id v in (NSArray *)arr) {
            if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) [out addObject:v];
        }
    }
    if (out.count == 0) {
        NSString *tm = [h[@"time"] isKindOfClass:[NSString class]] ? h[@"time"] : @"09:00";
        [out addObject:tm];
    }
    return out;
}

static NSInteger CACAHTimeMinutes(NSString *tm) {
    NSArray *p = [(tm ?: @"09:00") componentsSeparatedByString:@":"];
    NSInteger hh = p.count > 0 ? [p[0] integerValue] : 9;
    NSInteger mm = p.count > 1 ? [p[1] integerValue] : 0;
    if (hh < 0 || hh > 23) hh = 9;
    if (mm < 0 || mm > 59) mm = 0;
    return hh * 60 + mm;
}

#pragma mark - 响铃

/// 只停铃，不动界面。★ 必须和「收卡片」分开：
/// CACAHStartBell() 内部第一件事就是 CACAHStopBell()，如果这里顺手把卡片移除了，
/// 刚挂上窗口的弹窗会立刻被自己删掉 —— 表现为「整屏挡住触摸但一片空白」。
static void CACAHStopBell(void) {
    gCACAHBellOn = NO;                 // ★ 先置标志，已排队的回调也不会再响
    [gCACAHPlayer stop];               // ★ 系统音无可暂停 API，改用 AVAudioPlayer 才能立刻停
    gCACAHPlayer.currentTime = 0;
    [gCACAHBellTimer invalidate];
    gCACAHBellTimer = nil;
    gCACAHBellTicks = 0;
}

/// 收掉弹窗 + 停铃 + 隐藏窗口
static void CACAHCloseCard(void) {
    CACAHStopBell();
    if (gCACAHCard) {
        [gCACAHCard removeFromSuperview];
        gCACAHCard = nil;
    }
    if (gCACAHWindow) gCACAHWindow.hidden = YES;
}

static AVAudioPlayer *CACAHPlayer(void) {
    if (gCACAHPlayer) return gCACAHPlayer;
    NSString *path = @"/System/Library/Audio/UISounds/alarm.caf";
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        path = @"/System/Library/Audio/UISounds/Received5.caf";
    }
    if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
        gCACAHPlayer = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]
                                                             error:nil];
        gCACAHPlayer.numberOfLoops = 0;
        [gCACAHPlayer prepareToPlay];
    }
    return gCACAHPlayer;
}

static void CACAHPlayOnce(void) {
    AVAudioPlayer *p = CACAHPlayer();
    if (p) {
        [p stop];
        p.currentTime = 0.0;
        [p play];
    } else {
        AudioServicesPlaySystemSound(1005);   // 老系统兜底
    }
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
}

static void CACAHStartBell(BOOL loop) {
    CACAHStopBell();
    gCACAHBellOn = YES;
    CACAHPlayOnce();
    if (!loop) return;
    gCACAHBellTicks = 0;
    gCACAHBellTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *t) {
        (void)t;
        if (!gCACAHBellOn) return;     // 「停止响铃」后不再补一声
        gCACAHBellTicks++;
        CACAHPlayOnce();
        // 最多响 3 分钟，避免无人处理时一直吵
        if (gCACAHBellTicks > 100) CACAHStopBell();
    }];
}

#pragma mark - 弹窗（0.9.364：全屏闹钟 / 正数日 / 考试区间）

typedef NS_ENUM(NSInteger, CACAHState) {
    CACAHStateFuture = 0,
    CACAHStateToday  = 1,
    CACAHStatePast   = 2,
};

typedef struct {
    UIColor *top;
    UIColor *bottom;
    UIImage *bgImage;
    UIColor *text;
    UIColor *sub;
    UIColor *accent;
    BOOL     light;
} CACAHLook;

static UIColor *CACAHColor(uint32_t rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}

static id CACAHAlarmPref(NSString *key);
static NSInteger CACAHIntPref(NSString *key, NSInteger fallback);

static UIColor *CACAHHexColor(NSString *hex) {
    if (![hex isKindOfClass:[NSString class]]) return nil;
    NSString *s = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (s.length != 6) return nil;
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&v]) return nil;
    return CACAHColor(v);
}

static BOOL CACAHColorIsLight(UIColor *c) {
    if (!c) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) return NO;
    return (0.299 * r + 0.587 * g + 0.114 * b) > 0.60;
}

/// 自定义背景：0=主题默认 / 1=默认底色（十六进制） / 2=背景图（文件路径）
static CACAHLook CACAHApplyCustomLook(CACAHLook l, CACAHState state) {
    NSInteger mode = CACAHIntPref(@"CACPopupBgMode", 0);
    if (mode == 1) {
        UIColor *c = CACAHHexColor(CACAHAlarmPref(@"CACPopupBgColor"));
        if (c) {
            BOOL light = CACAHColorIsLight(c);
            l.top = c; l.bottom = c; l.bgImage = nil; l.light = light;
            l.text = light ? CACAHColor(0x14161C) : [UIColor whiteColor];
            l.sub  = light ? CACAHColor(0x4A5260) : CACAHColor(0xCDD6E4);
            l.accent = light ? CACAHColor(0x2F6FED) : CACAHColor(0x8FA8FF);
        }
    } else if (mode == 2) {
        NSString *path = CACAHAlarmPref(@"CACPopupBgImage");
        UIImage *img = [path isKindOfClass:[NSString class]] && path.length
                     ? [UIImage imageWithContentsOfFile:path] : nil;
        if (img) {
            l.bgImage = img; l.top = [UIColor blackColor]; l.bottom = [UIColor blackColor];
            l.light = NO;
            l.text = [UIColor whiteColor];
            l.sub  = CACAHColor(0xD8E1EE);
            l.accent = CACAHColor(0x9FC0FF);
        }
    }
    if (state == CACAHStateToday)
        l.accent = l.light ? CACAHColor(0xB32017) : CACAHColor(0xFF6B60);
    else if (state == CACAHStatePast)
        l.accent = l.light ? CACAHColor(0xB3174F) : CACAHColor(0xFF7DAE);
    return l;
}

static CACAHLook CACAHLookMake(uint32_t top, uint32_t bottom,
                               uint32_t text, uint32_t sub,
                               uint32_t accent, BOOL light) {
    CACAHLook l;
    l.top     = CACAHColor(top);
    l.bottom  = CACAHColor(bottom);
    l.text    = CACAHColor(text);
    l.sub     = CACAHColor(sub);
    l.accent  = CACAHColor(accent);
    l.light   = light;
    return l;
}

/// 弹窗主题：-1 = 跟随类型（倒数→午夜蓝 / 当天→深色 / 已过→樱粉）。
/// 语义优先：当天强制红、已过强制粉，主题只决定底色。
static CACAHLook CACAHLookFor(NSInteger theme, CACAHState state) {
    if (theme < 0 || theme > 7) {
        if (state == CACAHStatePast)       theme = 6;
        else if (state == CACAHStateToday) theme = 0;
        else                               theme = 2;
    }

    CACAHLook l;
    switch (theme) {
        case 1:  l = CACAHLookMake(0xF7F8FB, 0xE7ECF6, 0x14161C, 0x6A7280, 0x2F6FED, YES); break;
        case 2:  l = CACAHLookMake(0x1B2F52, 0x070C16, 0xFFFFFF, 0x9DB0CC, 0x6EA8FE, NO);  break;
        case 3:  l = CACAHLookMake(0x0E1319, 0x04060A, 0xFFFFFF, 0x9AA6B4, 0x22E0FF, NO);  break;
        case 4:  l = CACAHLookMake(0xFBF7EF, 0xEFE7D8, 0x2B2118, 0x7A6A55, 0x8B6B3E, YES); break;
        case 5:  l = CACAHLookMake(0x14342A, 0x061410, 0xE9FFF1, 0x9CCFB2, 0x55D98B, NO);  break;
        case 6:  l = CACAHLookMake(0xFFF4F7, 0xFFD9E5, 0x4E1730, 0x8E5570, 0xD64D7C, YES); break;
        case 7:  l = CACAHLookMake(0x2A3346, 0x10141F, 0xFFFFFF, 0xA9B6D0, 0x9FC0FF, NO);  break;
        default: l = CACAHLookMake(0x1A2233, 0x070A12, 0xFFFFFF, 0x9AA3B2, 0x8FA8FF, NO);  break;
    }

    if (state == CACAHStateToday) l.accent = l.light ? CACAHColor(0xB32017) : CACAHColor(0xFF6B60);
    if (state == CACAHStatePast)  l.accent = l.light ? CACAHColor(0xB3174F) : CACAHColor(0xFF7DAE);
    return CACAHApplyCustomLook(l, state);
}

static id CACAHAlarmPref(NSString *key) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCACAHAlarmDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)kCACAHAlarmDomain);
    if (!v) return nil;
    id obj = (__bridge id)v;
    return [obj copy];
}

static NSInteger CACAHIntPref(NSString *key, NSInteger fallback) {
    id v = CACAHAlarmPref(key);
    if (![v respondsToSelector:@selector(integerValue)]) return fallback;
    return [v integerValue];
}

static BOOL CACAHBoolPref(NSString *key, BOOL fallback) {
    id v = CACAHAlarmPref(key);
    if (![v respondsToSelector:@selector(boolValue)]) return fallback;
    return [v boolValue];
}

static NSDateFormatter *CACAHMetaFmt(void) {
    static NSDateFormatter *f = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [[NSDateFormatter alloc] init];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"zh_Hans_CN"];
        f.dateFormat = @"yyyy 年 M 月 d 日";
    });
    return f;
}

static NSString *CACAHShortDate(NSDate *d) {
    if (!d) return @"-";
    NSDateComponents *c = [[NSCalendar currentCalendar]
                           components:(NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:d];
    return [NSString stringWithFormat:@"%ld 月 %ld 日", (long)c.month, (long)c.day];
}

static NSString *CACAHWeekday(NSDate *d) {
    static NSArray *names = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[ @"周日", @"周一", @"周二", @"周三", @"周四", @"周五", @"周六" ];
    });
    NSInteger w = [[NSCalendar currentCalendar] component:NSCalendarUnitWeekday fromDate:d];
    if (w < 1 || w > 7) return @"";
    return names[(NSUInteger)(w - 1)];
}

static NSDate *CACAHStartOfDay(NSDate *d) {
    return [[NSCalendar currentCalendar] startOfDayForDate:d];
}

/// 天数语义（与气泡里 CACBXHolidayDays 一致）
/// 考试区间内 → 返回 YES，outRangeDay 从 1 起，outRangeTotal 共几天
static BOOL CACAHDaysInfo(NSDictionary *h, NSInteger *outDays, NSDate **outDate,
                          NSInteger *outRangeDay, NSInteger *outRangeTotal) {
    NSString *s = [h[@"date"] isKindOfClass:[NSString class]] ? h[@"date"] : nil;
    NSDate *d = [CACAHDayFmt() dateFromString:s ?: @""];
    if (!d) {
        if (outDays) *outDays = NSIntegerMax;
        if (outDate) *outDate = nil;
        if (outRangeDay) *outRangeDay = 0;
        if (outRangeTotal) *outRangeTotal = 0;
        return NO;
    }

    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *today = CACAHStartOfDay([NSDate date]);

    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @"";
    NSString *re   = [h[@"rangeEnd"] isKindOfClass:[NSString class]] ? h[@"rangeEnd"] : nil;
    NSDate *rangeEnd = re.length ? [CACAHDayFmt() dateFromString:re] : nil;

    if ([type isEqualToString:@"考试"] && rangeEnd) {
        NSDate *s0 = CACAHStartOfDay(d);
        NSDate *e0 = CACAHStartOfDay(rangeEnd);
        if ([today compare:s0] != NSOrderedAscending && [today compare:e0] != NSOrderedDescending) {
            NSInteger total = (NSInteger)([e0 timeIntervalSinceDate:s0] / 86400.0 + 0.5) + 1;
            NSInteger dayNo = (NSInteger)([today timeIntervalSinceDate:s0] / 86400.0 + 0.5) + 1;
            if (outDays) *outDays = 0;
            if (outDate) *outDate = today;
            if (outRangeDay) *outRangeDay = (dayNo > 0 ? dayNo : 1);
            if (outRangeTotal) *outRangeTotal = (total > 0 ? total : 1);
            return YES;
        }
    }

    if (outRangeDay) *outRangeDay = 0;
    if (outRangeTotal) *outRangeTotal = 0;

    if ([h[@"yearly"] boolValue]) {
        NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                     fromDate:d];
        NSDateComponents *ty = [cal components:NSCalendarUnitYear fromDate:today];
        c.year = ty.year;
        NSDate *cand = [cal dateFromComponents:c];
        if (cand && [cand compare:today] == NSOrderedAscending) {
            c.year = ty.year + 1;
            cand = [cal dateFromComponents:c];
        }
        if (cand) d = cand;
    }

    NSDate *dd = CACAHStartOfDay(d);
    // ★ 负数不能 +0.5 再截断：恰好 -36 天会算成 -35。用四舍五入。
    NSInteger days = (NSInteger)llround([dd timeIntervalSinceDate:today] / 86400.0);
    if (outDays) *outDays = days;
    if (outDate) *outDate = dd;
    return NO;
}

#pragma mark 小件

/// 带内边距的胶囊标签（不用 UIButtonConfiguration：低部署目标下会 -Werror）
@interface CACAlarmChip : UILabel
@property (nonatomic, assign) UIEdgeInsets insets;
@end

@implementation CACAlarmChip
- (void)drawTextInRect:(CGRect)rect {
    [super drawTextInRect:UIEdgeInsetsInsetRect(rect, self.insets)];
}
- (CGSize)intrinsicContentSize {
    CGSize s = [super intrinsicContentSize];
    return CGSizeMake(s.width + self.insets.left + self.insets.right,
                      s.height + self.insets.top + self.insets.bottom);
}
@end

@interface CACAlarmView : UIView
@property (nonatomic, copy) void (^onDismiss)(void);
@property (nonatomic, copy) void (^onSnooze)(void);
- (instancetype)initWithFrame:(CGRect)frame entry:(NSDictionary *)h time:(NSString *)tm;
- (void)animateIn;
@end

@implementation CACAlarmView {
    CALayer          *_bg;
    CGFloat          _w;
    CACAHLook        _look;
}

static UILabel *CACAHMakeLabel(UIFont *font, UIColor *color, NSTextAlignment align) {
    UILabel *l = [[UILabel alloc] init];
    l.font = font;
    l.textColor = color;
    l.textAlignment = align;
    l.numberOfLines = 0;
    return l;
}

- (instancetype)initWithFrame:(CGRect)frame entry:(NSDictionary *)h time:(NSString *)tm {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.backgroundColor = [UIColor clearColor];
    _w = frame.size.width;
    CGFloat hgt = frame.size.height;
    CGFloat scale = MIN(1.0, _w / 390.0);
    if (scale < 0.82) scale = 0.82;

    NSInteger days = 0, rangeDay = 0, rangeTotal = 0;
    NSDate *target = nil;
    BOOL examRange = CACAHDaysInfo(h, &days, &target, &rangeDay, &rangeTotal);

    CACAHState state = CACAHStateFuture;
    if (!examRange) {
        if (days == 0) state = CACAHStateToday;
        else if (days < 0) state = CACAHStatePast;
    }
    _look = CACAHLookFor(CACAHIntPref(@"CACPopupTheme", -1), state);

    if (_look.bgImage) {
        CALayer *imgLayer = [CALayer layer];
        imgLayer.frame = self.bounds;
        imgLayer.contents = (__bridge id)_look.bgImage.CGImage;
        imgLayer.contentsGravity = kCAGravityResizeAspectFill;
        _bg = imgLayer;
        [self.layer addSublayer:_bg];
        UIView *scrim = [[UIView alloc] initWithFrame:self.bounds];
        scrim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.46];
        scrim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        scrim.userInteractionEnabled = NO;
        [self addSubview:scrim];
    } else {
        CAGradientLayer *g = [CAGradientLayer layer];
        g.frame = self.bounds;
        g.colors = @[ (id)_look.top.CGColor, (id)_look.bottom.CGColor ];
        g.startPoint = CGPointMake(0.5, 0.0);
        g.endPoint   = CGPointMake(0.5, 1.0);
        _bg = g;
        [self.layer addSublayer:_bg];
    }

    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @"纪念日";
    NSString *tag  = [h[@"tag"] isKindOfClass:[NSString class]] ? h[@"tag"] : nil;
    NSString *name = [h[@"name"] isKindOfClass:[NSString class]] ? h[@"name"] : @"纪念日";

    CGFloat topSafe = 54.0;
    if (@available(iOS 11.0, *)) topSafe = MAX(44.0, self.safeAreaInsets.top);
    CGFloat bottomSafe = 26.0;
    if (@available(iOS 11.0, *)) bottomSafe = MAX(20.0, self.safeAreaInsets.bottom);

    // 顶部：类型彩带 + 关闭
    NSString *badgeText = (tag.length && ![tag isEqualToString:type])
                        ? [NSString stringWithFormat:@"%@ · %@", type, tag] : type;
    UIFont *badgeFont = [UIFont systemFontOfSize:12.0 * scale weight:UIFontWeightSemibold];
    CGSize badgeSize = [badgeText sizeWithAttributes:@{ NSFontAttributeName: badgeFont }];
    CACAlarmChip *badge = [[CACAlarmChip alloc] initWithFrame:
                           CGRectMake(22.0, topSafe + 4.0, ceil(badgeSize.width) + 20.0, 26.0)];
    badge.insets = UIEdgeInsetsMake(4, 10, 4, 10);
    badge.font = badgeFont;
    badge.text = badgeText;
    badge.textAlignment = NSTextAlignmentCenter;
    badge.textColor = _look.accent;
    badge.backgroundColor = [_look.accent colorWithAlphaComponent:0.16];
    badge.layer.cornerRadius = 8.0;
    badge.layer.cornerCurve = kCACornerCurveContinuous;
    badge.clipsToBounds = YES;
    [self addSubview:badge];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(_w - 44.0, topSafe + 2.0, 30.0, 30.0);
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.tintColor = [_look.text colorWithAlphaComponent:0.65];
    close.backgroundColor = [_look.text colorWithAlphaComponent:0.10];
    close.layer.cornerRadius = 15.0;
    [close addTarget:self action:@selector(dismissTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:close];

    // 文案
    NSString *kicker = @"距离";
    NSString *bigText = @"0";
    NSString *unitText = @"天";
    NSString *pillText = @"";
    BOOL bigIsWord = NO;

    if (examRange) {
        kicker   = @"今天是第";
        bigText  = [NSString stringWithFormat:@"%ld", (long)rangeDay];
        unitText = [NSString stringWithFormat:@" / %ld 天", (long)rangeTotal];
        NSInteger left = rangeTotal - rangeDay;
        pillText = (left > 0) ? [NSString stringWithFormat:@"还剩 %ld 天考完", (long)left]
                              : @"今天考完";
    } else if (state == CACAHStateFuture) {
        kicker   = @"距离";
        bigText  = [NSString stringWithFormat:@"%ld", (long)days];
        unitText = @"天";
        pillText = [NSString stringWithFormat:@"还有 %ld 天", (long)days];
    } else if (state == CACAHStateToday) {
        kicker    = @"就是";
        bigText   = @"今天";
        bigIsWord = YES;

        NSInteger years = 0;
        NSString *ds = [h[@"date"] isKindOfClass:[NSString class]] ? h[@"date"] : nil;
        NSDate *orig = ds.length ? [CACAHDayFmt() dateFromString:ds] : nil;
        if (orig && target) {
            NSInteger y0 = [[NSCalendar currentCalendar] component:NSCalendarUnitYear fromDate:orig];
            NSInteger y1 = [[NSCalendar currentCalendar] component:NSCalendarUnitYear fromDate:target];
            years = y1 - y0;
        }
        pillText = (years > 0) ? [NSString stringWithFormat:@"第 %ld 周年", (long)years] : @"就是今天";
    } else {
        kicker   = @"已经";
        bigText  = [NSString stringWithFormat:@"%ld", (long)(-days)];
        unitText = @"天";
        pillText = [NSString stringWithFormat:@"DAY +%ld · 已 %ld 天", (long)(-days), (long)(-days)];
    }

    UIFont *kickerFont = [UIFont systemFontOfSize:13.5 * scale weight:UIFontWeightMedium];
    UIFont *bigFont    = bigIsWord
                       ? [UIFont systemFontOfSize:66.0 * scale weight:UIFontWeightBold]
                       : [UIFont monospacedDigitSystemFontOfSize:96.0 * scale weight:UIFontWeightBold];
    UIFont *unitFont   = [UIFont systemFontOfSize:25.0 * scale weight:UIFontWeightMedium];
    UIFont *pillFont   = [UIFont systemFontOfSize:12.5 * scale weight:UIFontWeightSemibold];
    UIFont *nameFont   = [UIFont systemFontOfSize:27.0 * scale weight:UIFontWeightSemibold];
    UIFont *metaFont   = [UIFont systemFontOfSize:13.5 * scale weight:UIFontWeightRegular];
    UIFont *noteFont   = [UIFont systemFontOfSize:14.5 * scale weight:UIFontWeightRegular];

    NSString *note = [h[@"note"] isKindOfClass:[NSString class]] ? h[@"note"] : nil;
    if (!CACAHBoolPref(@"CACPopupShowNote", YES)) note = nil;
    note = [note stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    NSArray<NSString *> *times = CACAHTimeList(h);
    BOOL showTimes = (state != CACAHStatePast) && times.count > 0;

    // 逐块累加，最后整体垂直居中
    NSMutableArray<UIView *> *blocks = [NSMutableArray array];
    NSMutableArray<NSNumber *> *gaps = [NSMutableArray array];
    void (^add)(UIView *, CGFloat) = ^(UIView *v, CGFloat gap) {
        [blocks addObject:v];
        [gaps addObject:@(gap)];
    };

    CGFloat w;

    UILabel *kickerL = CACAHMakeLabel(kickerFont, [_look.text colorWithAlphaComponent:0.62], NSTextAlignmentCenter);
    kickerL.text = kicker;
    kickerL.frame = CGRectMake(0, 0, _w, 18.0 * scale);
    add(kickerL, 8.0 * scale);

    UIView *bigRow = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _w, bigIsWord ? 72.0 * scale : 100.0 * scale)];
    CGSize bigSize  = [bigText sizeWithAttributes:@{ NSFontAttributeName: bigFont }];
    CGSize unitSize = [unitText sizeWithAttributes:@{ NSFontAttributeName: unitFont }];
    CGFloat rowW = bigSize.width + (bigIsWord ? 0.0 : 8.0 * scale) + unitSize.width;
    w = (bigRow.frame.size.width - rowW) / 2.0;
    UILabel *bigL = CACAHMakeLabel(bigFont, _look.accent, NSTextAlignmentLeft);
    bigL.text = bigText;
    bigL.frame = CGRectMake(w, 0, ceil(bigSize.width) + 2.0, bigRow.frame.size.height);
    [bigRow addSubview:bigL];
    if (!bigIsWord) {
        UILabel *unitL = CACAHMakeLabel(unitFont, [_look.text colorWithAlphaComponent:0.72], NSTextAlignmentLeft);
        unitL.text = unitText;
        unitL.frame = CGRectMake(w + ceil(bigSize.width) + 8.0 * scale,
                                 bigRow.frame.size.height - ceil(unitSize.height) - 10.0 * scale,
                                 ceil(unitSize.width) + 2.0,
                                 ceil(unitSize.height));
        [bigRow addSubview:unitL];
    }
    add(bigRow, 6.0 * scale);

    if (pillText.length) {
        CGSize pillSize = [pillText sizeWithAttributes:@{ NSFontAttributeName: pillFont }];
        CGFloat pw = ceil(pillSize.width) + 20.0;
        CACAlarmChip *pill = [[CACAlarmChip alloc] initWithFrame:
                              CGRectMake((_w - pw) / 2.0, 0, pw, 26.0 * scale)];
        pill.insets = UIEdgeInsetsMake(4, 10, 4, 10);
        pill.font = pillFont;
        pill.text = pillText;
        pill.textAlignment = NSTextAlignmentCenter;
        pill.textColor = _look.accent;
        pill.backgroundColor = [_look.accent colorWithAlphaComponent:0.14];
        pill.layer.cornerRadius = 7.0;
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        pill.clipsToBounds = YES;
        add(pill, 12.0 * scale);
    }

    UILabel *nameL = CACAHMakeLabel(nameFont, _look.text, NSTextAlignmentCenter);
    nameL.text = name;
    CGSize nameSize = [name sizeWithAttributes:@{ NSFontAttributeName: nameFont }];
    nameL.frame = CGRectMake(16.0, 0, _w - 32.0, ceil(nameSize.height) + 2.0);
    add(nameL, 4.0 * scale);

    if (target) {
        NSString *meta = nil;
        if (examRange) {
            NSDate *sd = [CACAHDayFmt() dateFromString:h[@"date"] ?: @""];
            NSDate *ed = [CACAHDayFmt() dateFromString:h[@"rangeEnd"] ?: @""];
            meta = [NSString stringWithFormat:@"%@ — %@", CACAHShortDate(sd), CACAHShortDate(ed)];
        } else {
            meta = [NSString stringWithFormat:@"%@ · %@",
                    [CACAHMetaFmt() stringFromDate:target], CACAHWeekday(target)];
        }
        UILabel *metaL = CACAHMakeLabel(metaFont, [_look.text colorWithAlphaComponent:0.62], NSTextAlignmentCenter);
        metaL.text = meta;
        metaL.frame = CGRectMake(16.0, 0, _w - 32.0, 18.0);
        add(metaL, 12.0 * scale);
    }

    CGFloat buttonH = 50.0;
    CGFloat bottomH = buttonH + bottomSafe + 30.0;

    if (note.length) {
        CGFloat noteW = MIN(_w - 56.0, 360.0);
        CGRect nr = [note boundingRectWithSize:CGSizeMake(noteW - 24.0, CGFLOAT_MAX)
                                       options:(NSStringDrawingUsesLineFragmentOrigin |
                                                NSStringDrawingUsesFontLeading)
                                    attributes:@{ NSFontAttributeName: noteFont }
                                       context:nil];
        CGFloat usedH = 0.0;
        for (UIView *b in blocks) usedH += b.frame.size.height;
        CGFloat maxNoteH = MAX(90.0, hgt - topSafe - bottomH - usedH - 70.0);
        CGFloat nh = MIN(ceil(nr.size.height), maxNoteH);
        UIView *box = [[UIView alloc] initWithFrame:CGRectMake((_w - noteW) / 2.0, 0, noteW, nh + 22.0)];
        box.backgroundColor = [_look.text colorWithAlphaComponent:0.12];
        box.layer.cornerRadius = 12.0;
        box.layer.cornerCurve = kCACornerCurveContinuous;

        UILabel *noteL = CACAHMakeLabel(noteFont, [_look.text colorWithAlphaComponent:0.94], NSTextAlignmentLeft);
        noteL.text = note;
        noteL.numberOfLines = 0;                  // ★ 按内容自适应展开，不再截 3 行
        noteL.lineBreakMode = NSLineBreakByWordWrapping;
        noteL.frame = CGRectMake(12.0, 11.0, noteW - 24.0, nh);
        [box addSubview:noteL];
        add(box, 10.0 * scale);
    }

    if (showTimes) {
        CGFloat chipH = 24.0 * scale;
        UIFont *chipFont = [UIFont monospacedDigitSystemFontOfSize:11.5 * scale weight:UIFontWeightMedium];
        NSMutableArray *widths = [NSMutableArray array];
        CGFloat totalW = 0.0;
        for (NSString *t in times) {
            CGSize s = [t sizeWithAttributes:@{ NSFontAttributeName: chipFont }];
            CGFloat cw = ceil(s.width) + 16.0;
            [widths addObject:@(cw)];
            totalW += cw;
        }
        totalW += 6.0 * ((CGFloat)times.count - 1.0);

        UIView *chipRow = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _w, chipH)];
        CGFloat cx = (_w - totalW) / 2.0;
        for (NSUInteger i = 0; i < times.count; i++) {
            NSString *t = times[i];
            CGFloat cw = [widths[i] doubleValue];
            BOOL fired = (tm.length > 0 && [t isEqualToString:tm]);
            CACAlarmChip *chip = [[CACAlarmChip alloc] initWithFrame:CGRectMake(cx, 0, cw, chipH)];
            chip.insets = UIEdgeInsetsMake(3, 8, 3, 8);
            chip.font = chipFont;
            chip.text = t;
            chip.textAlignment = NSTextAlignmentCenter;
            chip.layer.cornerRadius = 7.0;
            chip.layer.cornerCurve = kCACornerCurveContinuous;
            chip.clipsToBounds = YES;
            if (fired) {
                chip.textColor = _look.light ? [UIColor whiteColor] : CACAHColor(0x101828);
                chip.backgroundColor = _look.light ? _look.accent : [UIColor whiteColor];
            } else {
                chip.textColor = [_look.text colorWithAlphaComponent:0.72];
                chip.backgroundColor = [_look.text colorWithAlphaComponent:0.08];
            }
            [chipRow addSubview:chip];
            cx += cw + 6.0;
        }
        add(chipRow, 8.0 * scale);
    }

    if (examRange) {
        CGFloat pw = MIN(_w - 72.0, 260.0);
        UIView *prog = [[UIView alloc] initWithFrame:CGRectMake((_w - pw) / 2.0, 0, pw, 26.0)];
        UIView *track = [[UIView alloc] initWithFrame:CGRectMake(0, 2.0, pw, 4.0)];
        track.backgroundColor = [_look.text colorWithAlphaComponent:0.18];
        track.layer.cornerRadius = 2.0;
        [prog addSubview:track];

        CGFloat ratio = (rangeTotal > 0) ? ((CGFloat)rangeDay / (CGFloat)rangeTotal) : 0.0;
        if (ratio < 0.04) ratio = 0.04;
        if (ratio > 1.0) ratio = 1.0;
        UIView *fill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, pw * ratio, 4.0)];
        fill.backgroundColor = _look.accent;
        fill.layer.cornerRadius = 2.0;
        [track addSubview:fill];

        UILabel *l = CACAHMakeLabel([UIFont systemFontOfSize:10.5 * scale],
                                    [_look.text colorWithAlphaComponent:0.55], NSTextAlignmentLeft);
        l.text = @"开始";
        l.frame = CGRectMake(0, 12.0, 60.0, 14.0);
        [prog addSubview:l];

        UILabel *r = CACAHMakeLabel([UIFont systemFontOfSize:10.5 * scale],
                                    [_look.text colorWithAlphaComponent:0.55], NSTextAlignmentRight);
        r.text = @"结束";
        r.frame = CGRectMake(pw - 60.0, 12.0, 60.0, 14.0);
        [prog addSubview:r];

        add(prog, 10.0 * scale);
    }

    CGFloat contentH = 0.0;
    for (NSUInteger i = 0; i < blocks.count; i++) {
        contentH += blocks[i].frame.size.height + [gaps[i] doubleValue];
    }

    CGFloat startY = (hgt - contentH - bottomH) / 2.0 + 26.0;
    CGFloat minY = topSafe + 44.0;
    CGFloat maxY = hgt - bottomH - contentH;
    if (startY < minY) startY = minY;
    if (maxY > minY && startY > maxY) startY = maxY;

    CGFloat cy = startY;
    for (NSUInteger i = 0; i < blocks.count; i++) {
        UIView *v = blocks[i];
        CGRect f = v.frame;
        f.origin.y = cy;
        v.frame = f;
        [self addSubview:v];
        cy += f.size.height + [gaps[i] doubleValue];
    }

    // 底部按钮
    NSInteger snooze = CACAHIntPref(@"CACSnoozeMinutes", 10);
    if (snooze < 1) snooze = 10;
    if (snooze > 60) snooze = 60;
    BOOL alarm = [h[@"alarm"] boolValue];

    UIButton *later = [UIButton buttonWithType:UIButtonTypeSystem];
    later.frame = CGRectMake(22.0, hgt - bottomSafe - 22.0 - buttonH, (_w - 54.0) / 2.0, buttonH);
    [later setTitle:[NSString stringWithFormat:@"稍后 %ld 分钟", (long)snooze]
           forState:UIControlStateNormal];
    [later setTitleColor:_look.text forState:UIControlStateNormal];
    later.titleLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightMedium];
    later.backgroundColor = [_look.text colorWithAlphaComponent:0.12];
    later.layer.cornerRadius = buttonH / 2.0;
    [later addTarget:self action:@selector(snoozeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:later];

    UIButton *ok = [UIButton buttonWithType:UIButtonTypeSystem];
    ok.frame = CGRectMake(_w / 2.0 + 6.0, hgt - bottomSafe - 22.0 - buttonH, (_w - 54.0) / 2.0, buttonH);
    [ok setTitle:(alarm ? @"停止响铃" : @"知道了") forState:UIControlStateNormal];
    [ok setTitleColor:(_look.light ? [UIColor whiteColor] : CACAHColor(0x101828))
             forState:UIControlStateNormal];
    ok.titleLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
    ok.backgroundColor = _look.accent;
    ok.layer.cornerRadius = buttonH / 2.0;
    [ok addTarget:self action:@selector(dismissTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:ok];

    UILabel *foot = CACAHMakeLabel([UIFont systemFontOfSize:10.5],
                                   [_look.text colorWithAlphaComponent:0.38], NSTextAlignmentCenter);
    foot.text = @"纪念日 · 顶栏时间 Assit";
    foot.frame = CGRectMake(0, hgt - bottomSafe - 16.0, _w, 12.0);
    [self addSubview:foot];

    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _bg.frame = self.bounds;
}

- (void)animateIn {
    self.alpha = 0.0;
    self.transform = CGAffineTransformMakeScale(1.04, 1.04);
    [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.alpha = 1.0;
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)dismissTapped {
    if (self.onDismiss) self.onDismiss();
}

- (void)snoozeTapped {
    if (self.onSnooze) self.onSnooze();
}

@end

static UIWindow *CACAHHostWindow(void) {
    if (gCACAHWindow && gCACAHWindow.windowScene) {
        // ★ 关掉弹窗时窗口是 hidden 的，复用必须重新显示，否则第二条弹窗永远不出现
        gCACAHWindow.hidden = NO;
        return gCACAHWindow;
    }

    UIWindowScene *scene = nil;
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if ([sc isKindOfClass:[UIWindowScene class]] &&
            sc.activationState == UISceneActivationStateForegroundActive) {
            scene = (UIWindowScene *)sc;
            break;
        }
    }
    if (!scene) {
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]]) { scene = (UIWindowScene *)sc; break; }
        }
    }
    if (gCACAHWindow) {
        gCACAHWindow.windowScene = scene;
        gCACAHWindow.hidden = NO;
        return gCACAHWindow;
    }

    UIWindow *w = nil;
    if (scene) {
        w = [[UIWindow alloc] initWithWindowScene:scene];
        w.frame = scene.coordinateSpace.bounds;
    } else {
        w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    }
    w.windowLevel = 1000000.0;   // 与纪念日面板同层：更低层级在 SpringBoard 里可能不挂屏
    w.backgroundColor = [UIColor clearColor];
    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor clearColor];
    w.rootViewController = vc;
    w.hidden = NO;
    gCACAHWindow = w;
    return w;
}

static void CACAHFire(NSDictionary *h, NSString *firedTime) {
    if (![h isKindOfClass:[NSDictionary class]]) return;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            CACAHFire(h, firedTime);
        });
        return;
    }
    if (gCACAHCard) return;               // 已经在提醒，别叠

    NSString *tm = firedTime.length ? firedTime
                 : ([h[@"time"] isKindOfClass:[NSString class]] ? h[@"time"] : @"09:00");

    UIWindow *win = CACAHHostWindow();
    if (!win) return;
    // ★ 直接挂到窗口上（和纪念日列表面板一致）。
    //   挂 rootViewController.view 时，vc.view 还没被窗口接管，加了也不在视图树里，
    //   表现就是「窗口拦住触摸但屏幕一片空白」。
    UIView *host = win;
    CACAHLog(@"fire name=%@ win=%@ host=%@", h[@"name"], NSStringFromClass([win class]), NSStringFromCGRect(host.bounds));

    CGRect frame = host.bounds;
    if (frame.size.width < 100.0) frame = win.bounds;

    CACAlarmView *v = [[CACAlarmView alloc] initWithFrame:frame entry:h time:tm];
    gCACAHCard = v;

    v.onDismiss = ^{
        CACAHLog(@"dismiss / stop bell tapped");
        CACAHCloseCard();
    };
    v.onSnooze = ^{
        NSInteger mins = CACAHIntPref(@"CACSnoozeMinutes", 10);
        if (mins < 1) mins = 10;
        if (mins > 60) mins = 60;
        CACAHCloseCard();
        NSString *nm = [h[@"name"] isKindOfClass:[NSString class]] ? h[@"name"] : @"?";
        NSString *key = [NSString stringWithFormat:@"%@|%@|%ld", nm,
                         [CACAHDayFmt() stringFromDate:[NSDate date]],
                         (long)CACAHTimeMinutes(tm)];
        gCACAHSnoozedKey = key;
        [gCACAHSnoozeTimer invalidate];
        gCACAHSnoozeTimer = [NSTimer scheduledTimerWithTimeInterval:(NSTimeInterval)mins * 60.0
                                                           repeats:NO
                                                             block:^(NSTimer *t) {
            (void)t;
            gCACAHSnoozeTimer = nil;
            gCACAHSnoozedKey = nil;
            CACAHLog(@"snooze fired after %ld min", (long)mins);
            CACAHFire(h, tm);
        }];
        CACAHLog(@"snooze %ld min scheduled, key=%@", (long)mins, key);
    };

    [host addSubview:v];
    [host bringSubviewToFront:v];
    [v animateIn];

    BOOL alarm = [h[@"alarm"] boolValue];
    CACAHStartBell(alarm);
    CACAHLog(@"fire done frame=%@ subviews=%lu tm=%@", NSStringFromCGRect(v.frame),
             (unsigned long)v.subviews.count, tm);

    // 自检：1.5s 后把窗口状态和窗口内渲染都落盘，便于无 GUI 排查
    __weak CACAlarmView *weakV = v;
    __weak UIWindow *weakW = win;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        CACAlarmView *vv = weakV;
        UIWindow *ww = weakW;
        if (!vv || !ww) { CACAHLog(@"self-check gone"); return; }
        NSMutableString *ws = [NSMutableString string];
        for (UIWindow *x in [UIApplication sharedApplication].windows) {
            [ws appendFormat:@" %.0f:%@(%d)", x.windowLevel, NSStringFromClass([x class]), x.hidden ? 1 : 0];
        }
        CACAHLog(@"windows:%@", ws);
        CACAHLog(@"self-check super=%d hostSubs=%lu rootViewSubs=%lu alpha=%.2f inWindow=%d winHidden=%d level=%.0f scene=%ld vframe=%@",
                 vv.superview ? 1 : 0,
                 (unsigned long)ww.subviews.count,
                 (unsigned long)ww.rootViewController.view.subviews.count,
                 vv.alpha, vv.window ? 1 : 0, ww.hidden ? 1 : 0, ww.windowLevel,
                 (long)(ww.windowScene ? ww.windowScene.activationState : -1),
                 NSStringFromCGRect(vv.frame));

        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale = 1.0;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:vv.bounds.size format:fmt];
        UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [vv.layer renderInContext:ctx.CGContext];
        }];
        NSData *png = UIImagePNGRepresentation(img);
        [png writeToFile:@"/tmp/cac_alarm.png" atomically:YES];
        CACAHLog(@"self-check png=%lu", (unsigned long)png.length);
    });

    // 安全阀：没人处理时 3 分钟后自动收掉，避免整屏一直挡着
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(180.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (gCACAHCard == v) {
            CACAHLog(@"safety dismiss");
            CACAHCloseCard();
        }
    });
}

#pragma mark - 轮询

static void CACAHSetFired(NSString *key) {
    CACAHFiredMap()[key] = @([[NSDate date] timeIntervalSince1970]);
    // 只留最近 200 条，避免越攒越大
    if (gCACAHFired.count > 240) {
        NSArray *sorted = [gCACAHFired keysSortedByValueUsingComparator:^NSComparisonResult(id a, id b) {
            return [a compare:b];
        }];
        for (NSUInteger i = 0; i + 200 < sorted.count; i++) [gCACAHFired removeObjectForKey:sorted[i]];
    }
    CACAHFiredSave();
}

static void CACAHCheck(void) {
    if (gCACAHCard) return;               // 正在响，等用户处理

    NSDate *now = [NSDate date];
    NSInteger nowMin = CACAHMinutes(now);
    NSString *dayKey = [CACAHDayFmt() stringFromDate:now];

    for (NSDictionary *h in CACAHLoadHolidays()) {
        if (![h isKindOfClass:[NSDictionary class]]) continue;
        if (![h[@"remind"] boolValue]) continue;
        if (!CACAHIsReminderDay(h, now)) continue;

        NSString *name = [h[@"name"] isKindOfClass:[NSString class]] ? h[@"name"] : @"?";

        // ★ 0.9.363：一个条目可以有多个提醒时间点，逐个判到点、逐个记录。
        // ★ 0.9.377：考试类型的每一场按自己的 HH:mm 也各算一个到点事件。
        NSMutableArray<NSDictionary *> *events = [NSMutableArray array];
        for (NSString *tm in CACAHTimeList(h)) {
            [events addObject:@{ @"tm": tm, @"target": @(CACAHTimeMinutes(tm)),
                                 @"key": [NSString stringWithFormat:@"%@|%@|%ld",
                                          name, dayKey, (long)CACAHTimeMinutes(tm)],
                                 @"h": h }];
        }
        if ([[h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @""
             isEqualToString:@"考试"]) {
            for (NSDictionary *e in CACAHExams(h)) {
                NSDate *at = [CACAHFullFmt() dateFromString:e[@"at"]];
                if (!at || ![[CACAHDayFmt() stringFromDate:at] isEqualToString:dayKey]) continue;
                NSDateComponents *c = [[NSCalendar currentCalendar]
                    components:(NSCalendarUnitHour | NSCalendarUnitMinute) fromDate:at];
                NSInteger target = c.hour * 60 + c.minute;
                NSString *tm = [NSString stringWithFormat:@"%02ld:%02ld",
                                (long)c.hour, (long)c.minute];
                NSString *en = [e[@"name"] isKindOfClass:[NSString class]] ? e[@"name"] : @"";
                NSString *key = [NSString stringWithFormat:@"%@|%@|%@|%ld",
                                 name, dayKey, en, (long)target];
                NSMutableDictionary *eh = [h mutableCopy];
                if (en.length) eh[@"name"] = en;
                eh[@"dateTime"] = e[@"at"];
                NSString *oldNote = [h[@"note"] isKindOfClass:[NSString class]] ? h[@"note"] : @"";
                eh[@"note"] = oldNote.length
                    ? [NSString stringWithFormat:@"%@ · %@", e[@"at"], oldNote]
                    : [NSString stringWithFormat:@"考试于 %@ 开始", e[@"at"]];
                [events addObject:@{ @"tm": tm, @"target": @(target), @"key": key, @"h": eh }];
            }
        }

        [events sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [a[@"target"] compare:b[@"target"]];
        }];
        for (NSDictionary *ev in events) {
            NSInteger target = [ev[@"target"] integerValue];
            if (nowMin < target) continue;
            if (nowMin - target > 12 * 60) continue;   // 超过半天就不补了

            NSString *key = ev[@"key"];
            if (CACAHFiredMap()[key]) continue;
            if (gCACAHSnoozedKey && [key isEqualToString:gCACAHSnoozedKey]) continue;

            CACAHSetFired(key);
            CACAHFire(ev[@"h"], ev[@"tm"]);
            return;
        }
    }
}

#pragma mark - 调试入口（仅 Darwin 通知触发）

static void CACAHDebugCallback(CFNotificationCenterRef center, void *observer,
                               CFStringRef name, const void *object,
                               CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    // ★ Darwin 通知回调在后台线程，UI 必须回主线程，否则窗口能挡住触摸但什么都不画
    dispatch_async(dispatch_get_main_queue(), ^{
        NSArray *list = CACAHLoadHolidays();
        CACAHLog(@"debug alarm: list=%lu", (unsigned long)list.count);
        if (list.count == 0) return;
        CACAHFire(list[0], nil);
    });
}

static void CACAHDebugExamCallback(CFNotificationCenterRef center, void *observer,
                                   CFStringRef name, const void *object,
                                   CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDate *now = [NSDate date];
        NSString *s0 = [CACAHDayFmt() stringFromDate:[now dateByAddingTimeInterval:-86400.0]];
        NSString *s1 = [CACAHDayFmt() stringFromDate:[now dateByAddingTimeInterval:3 * 86400.0]];
        NSDictionary *h = @{ @"name": @"研究生入学考试",
                             @"type": @"考试",
                             @"tag": @"考试",
                             @"date": s0,
                             @"rangeEnd": s1,
                             @"times": @[ @"08:30", @"13:00", @"19:00" ],
                             @"note": @"08:30 进场，带身份证和准考证。",
                             @"alarm": @YES };
        CACAHFire(h, @"08:30");
    });
}

static void CACAHDebugPastCallback(CFNotificationCenterRef center, void *observer,
                                   CFStringRef name, const void *object,
                                   CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDate *now = [NSDate date];
        NSString *ds = [CACAHDayFmt() stringFromDate:[now dateByAddingTimeInterval:-36 * 86400.0]];
        NSDictionary *h = @{ @"name": @"和小林在一起",
                             @"type": @"纪念日",
                             @"tag": @"恋爱",
                             @"date": ds,
                             @"note": @"第一次一起去看海，风很大，照片全糊了。",
                             @"alarm": @NO };
        CACAHFire(h, nil);
    });
}

static void CACAHDebugCloseCallback(CFNotificationCenterRef center, void *observer,
                                    CFStringRef name, const void *object,
                                    CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        CACAHLog(@"debug close");
        CACAHCloseCard();
    });
}

#pragma mark - 安装

void CACHolidayAlarmInstall(void) {
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    CACAHLog(@"install bid=%@ installed=%d", bid, gCACAHInstalled ? 1 : 0);
    if (![bid isEqualToString:@"com.apple.springboard"]) return;
    if (gCACAHInstalled) return;
    gCACAHInstalled = YES;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [NSTimer scheduledTimerWithTimeInterval:15.0 repeats:YES block:^(NSTimer *t) {
            (void)t;
            @try { CACAHCheck(); } @catch (NSException *e) {}
        }];
        @try { CACAHCheck(); } @catch (NSException *e) {}

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        CACAHDebugCallback,
                                        CFSTR("com.dev.callassiststatusbar.DebugAlarm"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        CACAHDebugExamCallback,
                                        CFSTR("com.dev.callassiststatusbar.DebugAlarmExam"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        CACAHDebugPastCallback,
                                        CFSTR("com.dev.callassiststatusbar.DebugAlarmPast"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        CACAHDebugCloseCallback,
                                        CFSTR("com.dev.callassiststatusbar.DebugAlarmClose"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    });
}
