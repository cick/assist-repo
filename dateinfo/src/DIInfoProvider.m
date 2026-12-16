//
//  DIInfoProvider.m
//  由 DateInfo.dylib 反编译重建
//
//  负责气泡顶部两行：日期行（公历 + 农历）和 时间行；
//  顺便按秒采样网速（读 getifaddrs 的收发字节数差值）。
//

#import "DIInfoProvider.h"
#import <ifaddrs.h>
#import <net/if.h>
#import <sys/socket.h>

#pragma mark - 工具函数

// 把字节数格式化成 "123B" / "1.2KB" / "3.45MB"
static NSString *DIFormatByteCount(uint64_t bytes)
{
    if (bytes < 1024ULL) {
        return [NSString stringWithFormat:@"%.0fB", (double)bytes];
    }
    if ((bytes >> 20) == 0) {
        return [NSString stringWithFormat:@"%.1fKB", (double)bytes / 1024.0];
    }
    return [NSString stringWithFormat:@"%.2fMB", (double)bytes / (1024.0 * 1024.0)];
}

// 累计所有有效网卡的收/发字节（跳过 lo / utun / awdl / llw / bridge）
static DIAnonStruct0 DICurrentNetworkBytes(void)
{
    DIAnonStruct0 out = (DIAnonStruct0){0, 0};
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0 || list == NULL) {
        return out;
    }
    uint64_t rx = 0, tx = 0;
    for (struct ifaddrs *p = list; p != NULL; p = p->ifa_next) {
        if (!p->ifa_addr || p->ifa_addr->sa_family != AF_LINK || !p->ifa_data || !p->ifa_name) {
            continue;
        }
        const char *name = p->ifa_name;
        if (strncmp(name, "lo", 2) == 0 || strncmp(name, "utun", 4) == 0 ||
            strncmp(name, "awdl", 4) == 0 || strncmp(name, "llw", 3) == 0 ||
            strncmp(name, "bridge", 6) == 0) {
            continue;
        }
        struct if_data *d = (struct if_data *)p->ifa_data;
        rx += d->ifi_ibytes;
        tx += d->ifi_obytes;
    }
    freeifaddrs(list);
    out.rx = rx;
    out.tx = tx;
    return out;
}

// 农历：全局一个中国日历，复用
static NSCalendar *DILunarCalendar(void)
{
    static NSCalendar *cal = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierChinese];
    });
    cal.timeZone = [NSTimeZone localTimeZone];
    return cal;
}

static NSString *DILunarTextForDate(NSDate *date)
{
    if (!date) {
        return nil;
    }
    static NSString *const kMonths[12] = {
        @"正月", @"二月", @"三月", @"四月", @"五月", @"六月",
        @"七月", @"八月", @"九月", @"十月", @"十一月", @"十二月"
    };
    static NSString *const kDigits[10] = {
        @"一", @"二", @"三", @"四", @"五", @"六", @"七", @"八", @"九", @"十"
    };
    static NSString *const kDayNames[10] = {
        @"初一", @"初二", @"初三", @"初四", @"初五", @"初六", @"初七", @"初八", @"初九", @"初十"
    };

    NSCalendar *cal = DILunarCalendar();
    NSDateComponents *c = [cal components:(NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:date];
    NSInteger month = c.month;
    NSInteger day = c.day;
    if (month < 1 || month > 12) {
        return nil;
    }
    NSString *monthName = kMonths[month - 1];

    NSString *dayName = nil;
    if (day >= 1 && day <= 30) {
        if (day < 11) {
            dayName = kDayNames[day - 1];
        } else if (day < 20) {
            dayName = [NSString stringWithFormat:@"十%@", kDigits[day - 11]];
        } else if (day == 20) {
            dayName = @"二十";
        } else if (day < 30) {
            dayName = [NSString stringWithFormat:@"廿%@", kDigits[day - 21]];
        } else {
            dayName = @"三十";
        }
    }
    if (!monthName || !dayName) {
        return nil;
    }
    if (c.isLeapMonth) {
        return [NSString stringWithFormat:@"闰%@%@", monthName, dayName];
    }
    return [NSString stringWithFormat:@"%@%@", monthName, dayName];
}

static void DIWeatherLog(NSString *fmt, ...)
{
    // 原实现写 /var/mobile/Library/Preferences/com.zhuifeng.dateinfo.weatherlog
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[DateInfo] %@", msg);
}

@implementation DIInfoProvider

@synthesize updateBlock = _updateBlock;
@synthesize timer = _timer;
@synthesize dateFormatter = _dateFormatter;
@synthesize timeFormatter = _timeFormatter;
@synthesize cachedDateLine = _cachedDateLine;
@synthesize cachedDateLineDay = _cachedDateLineDay;
@synthesize baseline = _baseline;
@synthesize generation = _generation;
@synthesize networkSpeedEnabled = _networkSpeedEnabled;

#pragma mark - initWithUpdateBlock:
- (instancetype)initWithUpdateBlock:(void (^)(NSString *, NSString *, NSString *, NSString *))block
{
    self = [super init];
    if (self) {
        _updateBlock = [block copy];
        _networkSpeedEnabled = YES;
        [self rebuildFormatters];
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(handleTimeOrLocaleChange)
                   name:NSCurrentLocaleDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(handleTimeOrLocaleChange)
                   name:NSSystemTimeZoneDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(handleTimeOrLocaleChange)
                   name:UIApplicationSignificantTimeChangeNotification object:nil];
    }
    return self;
}

#pragma mark - dealloc
- (void)dealloc
{
    [self stop];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - handleTimeOrLocaleChange
- (void)handleTimeOrLocaleChange
{
    if ([NSThread isMainThread]) {
        [NSTimeZone resetSystemTimeZone];
        [self rebuildFormatters];
        DIWeatherLog(@"时间/时区变更 | 时区=%@，已重建日期格式器",
                     [NSTimeZone localTimeZone].name);
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf handleTimeOrLocaleChange];
    });
}

#pragma mark - rebuildFormatters
- (void)rebuildFormatters
{
    NSLocale *current = [NSLocale currentLocale];
    NSTimeZone *tz = [NSTimeZone localTimeZone];
    NSLocale *zhCN = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];

    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = tz;

    NSDateFormatter *df = [NSDateFormatter new];
    df.locale = zhCN;
    df.calendar = cal;
    df.timeZone = tz;
    df.dateFormat = @"M月d日 EEE";

    NSDateFormatter *tf = [NSDateFormatter new];
    tf.locale = current;
    tf.calendar = [NSCalendar currentCalendar];
    tf.timeZone = tz;
    tf.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"jms" options:0 locale:current];

    self.dateFormatter = df;
    self.timeFormatter = tf;
    self.cachedDateLine = nil;
    self.cachedDateLineDay = LLONG_MIN;
}

#pragma mark - dateLineForDate:
- (NSString *)dateLineForDate:(NSDate *)date
{
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = [NSTimeZone localTimeZone];
    NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                 fromDate:date];
    NSInteger dayKey = c.year * 10000 + c.month * 100 + c.day;

    if (self.cachedDateLineDay == dayKey && self.cachedDateLine.length) {
        return self.cachedDateLine;
    }

    NSInteger previousKey = self.cachedDateLineDay;
    NSString *dateText = [self.dateFormatter stringFromDate:date];
    NSString *result = nil;
    if (dateText.length) {
        NSString *lunar = DILunarTextForDate(date);
        result = lunar.length ? [NSString stringWithFormat:@"%@ · %@", dateText, lunar] : dateText;
        self.cachedDateLineDay = dayKey;
        self.cachedDateLine = result;
        if (previousKey != LLONG_MIN && previousKey != dayKey) {
            DIWeatherLog(@"跨日刷新 | %ld -> %ld | %@", (long)previousKey, (long)dayKey, result);
        }
    }
    return result;
}

#pragma mark - emitWithUpload:download:
- (void)emitWithUpload:(unsigned long long)upload download:(unsigned long long)download
{
    NSDate *now = [NSDate date];
    NSString *dateLine = [self dateLineForDate:now];
    NSString *timeLine = [self.timeFormatter stringFromDate:now];
    NSString *up = [NSString stringWithFormat:@"↑ %@", DIFormatByteCount(upload)];
    NSString *down = [NSString stringWithFormat:@"↓ %@", DIFormatByteCount(download)];
    void (^block)(NSString *, NSString *, NSString *, NSString *) = self.updateBlock;
    if (block) {
        block(dateLine, timeLine, up, down);
    }
}

#pragma mark - start
- (void)start
{
    [self stop];

    if (self.networkSpeedEnabled) {
        self.baseline = DICurrentNetworkBytes();
    } else {
        self.baseline = (DIAnonStruct0){0, 0};
    }
    [self emitWithUpload:0 download:0];

    self.generation = self.generation + 1;
    unsigned long long generation = self.generation;

    __weak typeof(self) weakSelf = self;
    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                                     dispatch_get_main_queue());
    dispatch_source_set_event_handler(timer, ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.generation != generation) {
            return;
        }
        uint64_t up = 0, down = 0;
        if (self.networkSpeedEnabled) {
            DIAnonStruct0 now = DICurrentNetworkBytes();
            DIAnonStruct0 base = self.baseline;
            if (!(base.rx == 0 && base.tx == 0)) {
                down = (now.rx >= base.rx) ? (now.rx - base.rx) : (now.rx + 0x100000000ULL - base.rx);
                up = (now.tx >= base.tx) ? (now.tx - base.tx) : (now.tx + 0x100000000ULL - base.tx);
            }
            self.baseline = now;
        }
        [self emitWithUpload:up download:down];
    });
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC),
                              NSEC_PER_SEC, 150 * NSEC_PER_MSEC);
    self.timer = timer;
    dispatch_resume(timer);
}

#pragma mark - stop
- (void)stop
{
    self.generation = self.generation + 1;
    if (self.timer) {
        dispatch_source_cancel((dispatch_source_t)self.timer);
        self.timer = nil;
    }
}

@end
