//
//  DIHolidayProvider.m
//  由 DateInfo.dylib 反编译重建
//
//  节假日数据的三层来源，按优先级：
//    1. 本地缓存 plist（/var/mobile/Library/Application Support/DateInfo/holidays.plist）
//    2. Apple 日历 ICS（calendars.icloud.com/holidays/cn/zh.ics），带 ETag
//    3. 国内备源 JSON（jiejiariapi.com / timor.tech），逐年补
//  都拿不到时用内置的 2026/2027 基线表，保证气泡永远有内容可显示。
//

#import "DIHolidayProvider.h"
#import "DIHolidayPeriod.h"
#import "DIHolidayCountdown.h"
#import "DIPrefs.h"

static void DIHolidayLog(NSString *format, ...)
{
    va_list ap;
    va_start(ap, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);
    NSLog(@"[DateInfo] %@", msg);
}

static NSString *const kDIHolidayStatePath =
    @"/var/mobile/Library/Application Support/DateInfo/holidays.plist";

// 失败重试间隔：前两次 6 小时，之后 24 小时（原二进制 0x33700 的两个 double）
static const double kDIRetryDelays[] = { 21600.0, 86400.0 };

// 内置基线（2026 / 2027），原二进制里是 14 组 {名字索引, 起始日, 结束日}
static const struct { const char *name; const char *start; const char *end; } kDIBaseline[] = {
    { "元旦", "2026-01-01", "2026-01-03" },
    { "春节", "2026-02-15", "2026-02-23" },
    { "清明", "2026-04-04", "2026-04-06" },
    { "劳动", "2026-05-01", "2026-05-05" },
    { "端午", "2026-06-19", "2026-06-21" },
    { "中秋", "2026-09-25", "2026-09-27" },
    { "国庆", "2026-10-01", "2026-10-07" },
    { "元旦", "2027-01-01", "2027-01-03" },
    { "春节", "2027-02-05", "2027-02-13" },
    { "清明", "2027-04-03", "2027-04-05" },
    { "劳动", "2027-05-01", "2027-05-05" },
    { "端午", "2027-06-09", "2027-06-09" },
    { "中秋", "2027-09-15", "2027-09-15" },
    { "国庆", "2027-10-01", "2027-10-07" },
};

#pragma mark - 日期工具

static NSDateFormatter *DIDateFormatter(void)
{
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        fmt.dateFormat = @"yyyy-MM-dd";
        fmt.timeZone = [NSTimeZone localTimeZone];
    });
    return fmt;
}

static NSCalendar *DICalendar(void)
{
    return [NSCalendar currentCalendar];
}

// 按 start 升序排序，并去掉「同名且起始日相同」的重复项
static NSArray<DIHolidayPeriod *> *DISortPeriods(NSArray<DIHolidayPeriod *> *periods)
{
    NSArray *sorted = [periods sortedArrayUsingComparator:^NSComparisonResult(DIHolidayPeriod *a,
                                                                             DIHolidayPeriod *b) {
        return [a.start compare:b.start];
    }];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:sorted.count];
    NSMutableSet *seen = [NSMutableSet set];
    for (DIHolidayPeriod *p in sorted) {
        NSString *key = [NSString stringWithFormat:@"%@|%.0f", p.name, [p.start timeIntervalSince1970]];
        if ([seen containsObject:key]) {
            continue;
        }
        [seen addObject:key];
        [out addObject:p];
    }
    return out;
}

// 把 periods 转成「还有几天」的倒计时列表（最多 4 条）
static NSArray<DIHolidayCountdown *> *DIBuildCountdowns(NSArray<DIHolidayPeriod *> *periods,
                                                        NSDate *now)
{
    if (periods.count == 0) {
        return @[];
    }
    NSCalendar *cal = DICalendar();
    NSDate *today = [cal startOfDayForDate:now];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:4];

    for (DIHolidayPeriod *p in periods) {
        NSDate *start = [cal startOfDayForDate:p.start];
        NSDate *end = [cal startOfDayForDate:p.end];
        // 已经结束的跳过
        if ([end compare:today] == NSOrderedAscending) {
            continue;
        }
        NSString *detail = nil;
        if ([start compare:today] == NSOrderedSame) {
            detail = @"今天";
        } else if ([end compare:today] != NSOrderedAscending &&
                   [start compare:today] == NSOrderedDescending &&
                   [cal components:NSCalendarUnitDay fromDate:today toDate:start options:0].day == 1) {
            detail = @"明天";
        } else if ([start compare:today] == NSOrderedAscending) {
            detail = @"假期中";          // 今天落在区间内
        } else {
            NSInteger days = [cal components:NSCalendarUnitDay fromDate:today toDate:start options:0].day;
            detail = [NSString stringWithFormat:@"%ld天后", (long)days];
        }

        DIHolidayCountdown *item = [[DIHolidayCountdown alloc] init];
        item.name = p.name;
        item.detail = detail;
        [out addObject:item];
        if (out.count == 4) {
            break;
        }
    }
    return out;
}

#pragma mark - 解析

// 解析 Apple 日历 ICS：只取 VEVENT 里的 DTSTART / DTEND / SUMMARY
static NSArray<DIHolidayPeriod *> *DIParseICS(NSString *text)
{
    if (text.length == 0) {
        return @[];
    }
    NSMutableArray *out = [NSMutableArray array];
    NSArray *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSDateFormatter *fmt = DIDateFormatter();
    NSString *name = nil;
    NSDate *start = nil;
    NSDate *end = nil;

    for (NSString *raw in lines) {
        NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([line hasPrefix:@"BEGIN:VEVENT"]) {
            name = nil; start = nil; end = nil;
            continue;
        }
        if ([line hasPrefix:@"SUMMARY"]) {
            NSRange colon = [line rangeOfString:@":"];
            if (colon.location != NSNotFound) {
                name = [line substringFromIndex:colon.location + 1];
            }
            continue;
        }
        if ([line hasPrefix:@"DTSTART"] || [line hasPrefix:@"DTEND"]) {
            NSRange colon = [line rangeOfString:@":"];
            if (colon.location == NSNotFound) {
                continue;
            }
            NSString *value = [line substringFromIndex:colon.location + 1];
            value = [value stringByReplacingOccurrencesOfString:@"-" withString:@""];
            if (value.length >= 8) {
                value = [NSString stringWithFormat:@"%@-%@-%@",
                         [value substringWithRange:NSMakeRange(0, 4)],
                         [value substringWithRange:NSMakeRange(4, 2)],
                         [value substringWithRange:NSMakeRange(6, 2)]];
            }
            NSDate *d = [fmt dateFromString:value];
            if ([line hasPrefix:@"DTSTART"]) {
                start = d;
            } else {
                end = d;
            }
            continue;
        }
        if ([line hasPrefix:@"END:VEVENT"]) {
            if (name.length && start && end) {
                DIHolidayPeriod *p = [[DIHolidayPeriod alloc] init];
                p.name = name;
                p.start = start;
                p.end = end;
                [out addObject:p];
            }
            name = nil; start = nil; end = nil;
        }
    }
    return out;
}

// 解析国内备源 JSON（两种格式都兼容）
static NSArray<DIHolidayPeriod *> *DIParseFallbackJSON(id json)
{
    NSMutableArray *out = [NSMutableArray array];
    NSDateFormatter *fmt = DIDateFormatter();

    void (^append)(NSString *, NSString *, NSString *) = ^(NSString *n, NSString *s, NSString *e) {
        if (n.length == 0 || s.length < 8) {
            return;
        }
        NSDate *start = [fmt dateFromString:s];
        NSDate *end = [fmt dateFromString:e.length >= 8 ? e : s];
        if (!start || !end) {
            return;
        }
        DIHolidayPeriod *p = [[DIHolidayPeriod alloc] init];
        p.name = n;
        p.start = start;
        p.end = end;
        [out addObject:p];
    };

    NSArray *list = nil;
    if ([json isKindOfClass:[NSDictionary class]]) {
        id holidays = json[@"holidays"] ?: json[@"data"];
        if ([holidays isKindOfClass:[NSArray class]]) {
            list = holidays;
        }
    } else if ([json isKindOfClass:[NSArray class]]) {
        list = json;
    }
    for (id item in list) {
        if (![item isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSString *n = item[@"name"] ?: item[@"holiday"];
        NSString *s = item[@"start"] ?: item[@"date"];
        NSString *e = item[@"end"] ?: item[@"date"];
        append(n, s, e);
    }
    return out;
}

#pragma mark - DIHolidayProvider

@implementation DIHolidayProvider

@synthesize session = _session;
@synthesize tasks = _tasks;
@synthesize fetching = _fetching;
@synthesize lockedOrBlanked = _lockedOrBlanked;
@synthesize nextRetryAt = _nextRetryAt;
@synthesize failureCount = _failureCount;
@synthesize generation = _generation;
@synthesize cachedPeriods = _cachedPeriods;
@synthesize cacheLoaded = _cacheLoaded;
@synthesize state = _state;
@synthesize stateLoaded = _stateLoaded;
@synthesize loggedBaselineOnce = _loggedBaselineOnce;
@synthesize onUpdate = _onUpdate;
@synthesize onLoadingChanged = _onLoadingChanged;

#pragma mark - sharedProvider
+ (id)sharedProvider
{
    static DIHolidayProvider *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[DIHolidayProvider alloc] init];
    });
    return shared;
}

#pragma mark - init
- (id)init
{
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 6.0;
        cfg.timeoutIntervalForResource = 15.0;
        cfg.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        cfg.URLCache = nil;
        cfg.HTTPCookieStorage = nil;
        _session = [NSURLSession sessionWithConfiguration:cfg];
        _tasks = [NSMutableArray arrayWithCapacity:3];
    }
    return self;
}

#pragma mark - dealloc
- (void)dealloc
{
    [_session invalidateAndCancel];
}

#pragma mark - start
- (void)start
{
    // 启动后等 8 秒再同步，避免和 SpringBoard 启动抢资源
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf refreshIfNeededWithReason:@"启动"];
    });
}

#pragma mark - loadStateIfNeeded
- (void)loadStateIfNeeded
{
    if (self.stateLoaded) {
        return;
    }
    self.stateLoaded = YES;

    // 1) 先读新格式 plist
    NSData *data = [NSData dataWithContentsOfFile:kDIHolidayStatePath];
    if (data.length > 0) {
        id plist = [NSPropertyListSerialization propertyListWithData:data
                                                             options:0
                                                              format:NULL
                                                               error:NULL];
        if ([plist isKindOfClass:[NSDictionary class]]) {
            self.state = [plist mutableCopy];
        }
    }

    if (self.state) {
        return;
    }

    // 2) 从旧的 CFPreferences 键迁移
    NSMutableDictionary *migrated = [NSMutableDictionary dictionary];
    CFStringRef appID = CFSTR("com.zhuifeng.dateinfo");

    CFPropertyListRef rawCache = CFPreferencesCopyAppValue(CFSTR("HolidayCache"), appID);
    if (rawCache) {
        NSData *cacheData = (__bridge_transfer NSData *)rawCache;
        if ([cacheData isKindOfClass:[NSData class]]) {
            id plist = [NSPropertyListSerialization propertyListWithData:cacheData
                                                                 options:0 format:NULL error:NULL];
            if ([plist isKindOfClass:[NSArray class]]) {
                migrated[@"periods"] = plist;
            }
        }
    }
    CFPropertyListRef rawSuccess = CFPreferencesCopyAppValue(CFSTR("HolidayLastSuccess"), appID);
    if (rawSuccess) {
        NSNumber *n = (__bridge_transfer NSNumber *)rawSuccess;
        if ([n respondsToSelector:@selector(doubleValue)]) {
            migrated[@"fetchedAt"] = n;
        }
    }
    CFPropertyListRef rawAttempt = CFPreferencesCopyAppValue(CFSTR("HolidayLastAttempt"), appID);
    if (rawAttempt) {
        NSNumber *n = (__bridge_transfer NSNumber *)rawAttempt;
        if ([n respondsToSelector:@selector(doubleValue)]) {
            migrated[@"lastAttemptAt"] = n;
        }
    }

    // 3) 逐年迁移 ETag
    NSDateComponents *comp = [DICalendar() components:NSCalendarUnitYear fromDate:[NSDate date]];
    long long year = comp.year;
    NSMutableDictionary *etags = [NSMutableDictionary dictionary];
    for (long long y = year; y <= year + 1; y++) {
        NSString *key = [@"HolidayETag" stringByAppendingFormat:@"%lld", y];
        CFPropertyListRef raw = CFPreferencesCopyAppValue((__bridge CFStringRef)key, appID);
        if (raw) {
            NSString *tag = (__bridge_transfer NSString *)raw;
            if ([tag isKindOfClass:[NSString class]] && tag.length > 0) {
                etags[[NSString stringWithFormat:@"%lld", y]] = tag;
            }
        }
    }
    if (etags.count > 0) {
        migrated[@"etags"] = etags;
    }

    if (migrated.count > 0) {
        migrated[@"version"] = @1;
        self.state = migrated;
        if ([self writeState]) {
            // 迁移成功就把旧键清掉
            CFPreferencesSetAppValue(CFSTR("HolidayCache"), NULL, appID);
            CFPreferencesAppSynchronize(appID);
            CFPreferencesSetAppValue(CFSTR("HolidayLastSuccess"), NULL, appID);
            CFPreferencesAppSynchronize(appID);
            CFPreferencesSetAppValue(CFSTR("HolidayLastAttempt"), NULL, appID);
            CFPreferencesAppSynchronize(appID);
            for (long long y = year; y <= year + 1; y++) {
                NSString *key = [@"HolidayETag" stringByAppendingFormat:@"%lld", y];
                CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, appID);
                CFPreferencesAppSynchronize(appID);
            }
        }
    }

    if (!self.state) {
        self.state = [NSMutableDictionary dictionaryWithObject:@1 forKey:@"version"];
    }
}

#pragma mark - mutableETags
- (id)mutableETags
{
    [self loadStateIfNeeded];
    id etags = self.state[@"etags"];
    if ([etags isKindOfClass:[NSMutableDictionary class]]) {
        return etags;
    }
    NSMutableDictionary *mutable = [etags isKindOfClass:[NSDictionary class]]
                                 ? [etags mutableCopy]
                                 : [NSMutableDictionary dictionary];
    self.state[@"etags"] = mutable;
    return mutable;
}

#pragma mark - writeState
- (BOOL)writeState
{
    [self loadStateIfNeeded];
    if (!self.state) {
        return NO;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [kDIHolidayStatePath stringByDeletingLastPathComponent];
    [fm createDirectoryAtPath:dir
  withIntermediateDirectories:YES
                   attributes:@{ NSFileProtectionKey: NSFileProtectionCompleteUntilFirstUserAuthentication }
                        error:NULL];

    NSData *data = [NSPropertyListSerialization dataWithPropertyList:self.state
                                                             format:NSPropertyListBinaryFormat_v1_0
                                                            options:0
                                                              error:NULL];
    if (!data) {
        return NO;
    }
    if (![data writeToFile:kDIHolidayStatePath
                   options:(NSDataWritingAtomic | NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication)
                     error:NULL]) {
        DIHolidayLog(@"节假日：缓存文件写入失败");
        return NO;
    }
    return YES;
}

#pragma mark - periods
- (id)periods
{
    if (!self.cacheLoaded) {
        self.cacheLoaded = YES;
        [self loadStateIfNeeded];
        id raw = self.state[@"periods"];
        if ([raw isKindOfClass:[NSArray class]]) {
            NSMutableArray *list = [NSMutableArray array];
            for (id item in (NSArray *)raw) {
                if (![item isKindOfClass:[NSDictionary class]]) {
                    continue;
                }
                id name = item[@"name"];
                id start = item[@"start"];
                id end = item[@"end"];
                if (![name isKindOfClass:[NSString class]] ||
                    ![start isKindOfClass:[NSDate class]] ||
                    ![end isKindOfClass:[NSDate class]]) {
                    continue;
                }
                DIHolidayPeriod *p = [[DIHolidayPeriod alloc] init];
                p.name = name;
                p.start = start;
                p.end = end;
                [list addObject:p];
            }
            self.cachedPeriods = DISortPeriods(list);
        }
    }
    return self.cachedPeriods;
}

#pragma mark - storePeriods:
- (void)storePeriods:(id)arg1
{
    NSArray<DIHolidayPeriod *> *periods = (NSArray *)arg1;
    self.cachedPeriods = periods;
    self.cacheLoaded = YES;
    [self loadStateIfNeeded];

    NSMutableArray *raw = [NSMutableArray arrayWithCapacity:periods.count];
    for (DIHolidayPeriod *p in periods) {
        [raw addObject:@{ @"name": p.name ?: @"",
                          @"start": p.start ?: [NSDate date],
                          @"end": p.end ?: [NSDate date] }];
    }
    self.state[@"periods"] = raw;
    self.state[@"fetchedAt"] = @([[NSDate date] timeIntervalSince1970]);
    [self writeState];
}

#pragma mark - periods:containYear:
- (BOOL)periods:(id)arg1 containYear:(long long)arg2
{
    for (DIHolidayPeriod *p in (NSArray *)arg1) {
        if ([self period:p isInYear:arg2]) {
            return YES;
        }
    }
    return NO;
}

#pragma mark - period:isInYear:
- (BOOL)period:(id)arg1 isInYear:(long long)arg2
{
    DIHolidayPeriod *p = (DIHolidayPeriod *)arg1;
    NSDateComponents *c = [DICalendar() components:NSCalendarUnitYear fromDate:p.start];
    return c.year == arg2;
}

#pragma mark - currentCountdowns
- (id)currentCountdowns
{
    NSArray *periods = [self periods];
    if (periods.count == 0) {
        if (!self.loggedBaselineOnce) {
            self.loggedBaselineOnce = YES;
            DIHolidayLog(@"节假日：尚无本地缓存，先使用内置基线显示");
        }
        // 内置基线
        NSDateFormatter *fmt = DIDateFormatter();
        NSMutableArray *baseline = [NSMutableArray arrayWithCapacity:14];
        for (size_t i = 0; i < sizeof(kDIBaseline) / sizeof(kDIBaseline[0]); i++) {
            NSDate *start = [fmt dateFromString:@(kDIBaseline[i].start)];
            NSDate *end = [fmt dateFromString:@(kDIBaseline[i].end)];
            if (!start || !end) {
                continue;
            }
            DIHolidayPeriod *p = [[DIHolidayPeriod alloc] init];
            p.name = @(kDIBaseline[i].name);
            p.start = start;
            p.end = end;
            [baseline addObject:p];
        }
        periods = baseline;
    }
    return DIBuildCountdowns(periods, [NSDate date]);
}

#pragma mark - setLockedOrBlanked:
- (void)setLockedOrBlanked:(BOOL)arg1
{
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf setLockedOrBlanked:arg1];
        });
        return;
    }
    _lockedOrBlanked = arg1;
    if (arg1 && self.isFetching) {
        // 锁屏就取消本次同步
        self.generation = self.generation + 1;
        self.fetching = NO;
        for (NSURLSessionTask *task in self.tasks) {
            [task cancel];
        }
        [self.tasks removeAllObjects];
        if (self.onLoadingChanged) {
            self.onLoadingChanged(NO);
        }
        DIHolidayLog(@"节假日：锁屏，取消本次同步");
    }
}

#pragma mark - refreshIfNeededWithReason:
- (void)refreshIfNeededWithReason:(id)arg1
{
    NSString *reason = (NSString *)arg1;
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf refreshIfNeededWithReason:reason];
        });
        return;
    }
    if (!DIEnabled() || !DIHolidayCountdownEnabled() || self.lockedOrBlanked || self.isFetching) {
        return;
    }

    double now = [[NSDate date] timeIntervalSince1970];
    BOOL forced = [reason isEqualToString:@"打开气泡"];
    if (self.nextRetryAt > now && !forced) {
        return;
    }

    NSDateComponents *c = [DICalendar() components:(NSCalendarUnitYear | NSCalendarUnitMonth)
                                           fromDate:[NSDate date]];
    long long year = c.year;
    long long month = c.month;
    NSArray *periods = [self periods];

    [self loadStateIfNeeded];
    double fetchedAt = [self.state[@"fetchedAt"] doubleValue];
    double lastAttempt = [self.state[@"lastAttemptAt"] doubleValue];

    BOOL hasNextYear = [self periods:periods containYear:year + 1];
    BOOL stale = (fetchedAt > 0.0 && periods != nil && (now - fetchedAt) >= 2592000.0);   // 30 天
    BOOL needNextYear = (month > 10) && !hasNextYear;
    BOOL noData = (fetchedAt <= 0.0 || periods == nil);

    if (!(noData || stale || needNextYear)) {
        return;
    }
    // 上次尝试不到 24 小时就再等等（除非是强制刷新且确实需要补下一年）
    if (needNextYear && !(forced || noData || stale)) {
        if (lastAttempt <= 0.0 || (now - lastAttempt) < 86400.0) {
            return;
        }
    }

    if (!DIEnabled()) {
        DIHolidayLog(@"节假日：总开关关闭，跳过");
        return;
    }
    if ([NSProcessInfo processInfo].isLowPowerModeEnabled) {
        DIHolidayLog([NSString stringWithFormat:@"节假日：低电量模式，跳过（%@）", reason]);
        return;
    }
    [self beginFetchWithReason:reason];
}

#pragma mark - requestWithURL:accept:etag:
- (id)requestWithURL:(id)arg1 accept:(id)arg2 etag:(id)arg3
{
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:(NSURL *)arg1
                                                      cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                  timeoutInterval:6.0];
    NSString *accept = (NSString *)arg2;
    NSString *etag = (NSString *)arg3;
    if (accept.length > 0) {
        [req setValue:accept forHTTPHeaderField:@"Accept"];
    }
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 16_5 like Mac OS X) "
                   @"AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"
        forHTTPHeaderField:@"User-Agent"];
    if (etag.length > 0) {
        [req setValue:etag forHTTPHeaderField:@"If-None-Match"];
    }
    return req;
}

#pragma mark - beginFetchWithReason:
- (void)beginFetchWithReason:(id)arg1
{
    NSString *reason = (NSString *)arg1;
    NSDateComponents *c = [DICalendar() components:NSCalendarUnitYear fromDate:[NSDate date]];
    long long year = c.year;
    NSArray *years = @[ @(year), @(year + 1) ];

    NSArray *existing = [self periods];
    self.fetching = YES;
    unsigned long long gen = self.generation + 1;
    self.generation = gen;
    double startedAt = CFAbsoluteTimeGetCurrent();

    [self loadStateIfNeeded];
    if (self.onLoadingChanged) {
        self.onLoadingChanged(YES);
    }
    DIHolidayLog([NSString stringWithFormat:@"节假日：开始同步 %lld / %lld 年（%@）", year, year + 1, reason]);

    NSString *etag = nil;
    if (existing.count > 0) {
        id tag = self.state[@"etags"][@"ics"];
        if ([tag isKindOfClass:[NSString class]] && [(NSString *)tag length] > 0) {
            etag = tag;
        }
    }

    NSURL *url = [NSURL URLWithString:@"https://calendars.icloud.com/holidays/cn/zh.ics"];
    NSMutableURLRequest *req = [self requestWithURL:url accept:@"text/calendar; charset=utf-8" etag:etag];

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task =
        [self.session dataTaskWithRequest:req
                       completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            typeof(self) self_ = weakSelf;
            if (!self_) {
                return;
            }
            NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
            NSInteger status = http.statusCode;

            if (status == 304) {
                // 没变，直接当作成功
                [self_ completeSuccessWithPeriods:existing sourceName:@"Apple" startedAt:startedAt generation:gen];
                return;
            }
            if (error || status != 200 || data.length == 0) {
                NSString *why = error ? @"网络错误" : [NSString stringWithFormat:@"HTTP %ld / 解析为空", (long)status];
                DIHolidayLog([NSString stringWithFormat:@"节假日：Apple ICS 失败（%@，%.0f ms），切换国内备源",
                              why, (CFAbsoluteTimeGetCurrent() - startedAt) * 1000.0]);
                [self_ beginFallbackJSONFetchForYears:years generation:gen startedAt:startedAt];
                return;
            }
            NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            NSArray *parsed = DIParseICS(text);
            if (parsed.count == 0) {
                [self_ beginFallbackJSONFetchForYears:years generation:gen startedAt:startedAt];
                return;
            }
            NSString *newTag = http.allHeaderFields[@"Etag"] ?: http.allHeaderFields[@"ETag"];
            if ([newTag isKindOfClass:[NSString class]] && newTag.length > 0) {
                [self_ mutableETags][@"ics"] = newTag;
            }
            [self_ completeSuccessWithPeriods:parsed sourceName:@"Apple" startedAt:startedAt generation:gen];
        }];

    if (!task) {
        [self beginFallbackJSONFetchForYears:years generation:gen startedAt:startedAt];
        return;
    }
    [self.tasks addObject:task];
    [task resume];
}

#pragma mark - beginFallbackJSONFetchForYears:generation:startedAt:
- (void)beginFallbackJSONFetchForYears:(id)arg1 generation:(unsigned long long)arg2 startedAt:(double)arg3
{
    NSArray *years = (NSArray *)arg1;
    if (self.generation != arg2) {
        return;
    }
    NSMutableDictionary *collected = [NSMutableDictionary dictionary];
    NSMutableSet *pending = [NSMutableSet set];
    NSMutableSet *sources = [NSMutableSet set];
    __block NSUInteger remaining = years.count;
    __block BOOL finished = NO;

    __weak typeof(self) weakSelf = self;
    for (NSNumber *y in years) {
        [pending addObject:y];
        [self fetchFallbackYear:y.integerValue
                     generation:arg2
                    sourceIndex:0
                     completion:^(NSArray *periods, NSString *sourceName, BOOL ok) {
            typeof(self) self_ = weakSelf;
            if (!self_) {
                return;
            }
            @synchronized (collected) {
                if (periods.count > 0) {
                    collected[y] = periods;
                }
                if (sourceName.length > 0) {
                    [sources addObject:sourceName];
                }
                [pending removeObject:y];
                remaining = pending.count;
                if (remaining > 0 || finished) {
                    return;
                }
                finished = YES;
            }
            // 所有年份都回来了，合并后收尾
            NSMutableArray *all = [NSMutableArray array];
            for (NSNumber *key in [collected.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
                [all addObjectsFromArray:collected[key]];
            }
            if (all.count > 0) {
                NSString *name = [[sources allObjects] componentsJoinedByString:@"+"];
                [self_ completeSuccessWithPeriods:all
                                       sourceName:name.length ? name : @"国内备源"
                                        startedAt:arg3
                                       generation:arg2];
            } else {
                [self_ completeFailureWithGeneration:arg2];
            }
        }];
    }
}

#pragma mark - fetchFallbackYear:generation:sourceIndex:completion:
- (void)fetchFallbackYear:(long long)arg1
               generation:(unsigned long long)arg2
              sourceIndex:(unsigned long long)arg3
               completion:(void (^)(NSArray *periods, NSString *sourceName, BOOL ok))arg4
{
    void (^completion)(NSArray *, NSString *, BOOL) = arg4;
    if (arg3 >= 2) {
        if (completion) {
            completion(nil, nil, NO);
        }
        return;
    }

    NSString *urlFormat = (arg3 == 0)
        ? @"https://api.jiejiariapi.com/v1/holidays/%lld"
        : @"https://timor.tech/api/holiday/year/%lld/";
    NSString *sourceName = (arg3 == 0) ? @"jiejiariapi" : @"timor.tech";
    NSString *urlString = [NSString stringWithFormat:urlFormat, arg1];
    NSString *etagKey = [NSString stringWithFormat:@"%lld", arg1];

    NSString *etag = nil;
    if ([self periods:self.periods containYear:arg1]) {
        id tag = self.state[@"etags"][etagKey];
        if ([tag isKindOfClass:[NSString class]] && [(NSString *)tag length] > 0) {
            etag = tag;
        }
    }

    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        [self fetchFallbackYear:arg1 generation:arg2 sourceIndex:arg3 + 1 completion:completion];
        return;
    }
    NSMutableURLRequest *req = [self requestWithURL:url accept:@"application/json" etag:etag];

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task =
        [self.session dataTaskWithRequest:req
                       completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            typeof(self) self_ = weakSelf;
            if (!self_) {
                return;
            }
            if (self_.generation != arg2) {
                return;
            }
            NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
            NSInteger status = http.statusCode;
            if (status == 304 && etag) {
                if (completion) {
                    completion(nil, sourceName, YES);
                }
                return;
            }
            id json = nil;
            if (data.length > 0 && !error) {
                json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            }
            NSArray *parsed = DIParseFallbackJSON(json);
            if (parsed.count == 0) {
                NSString *why = error ? @"网络错误" : [NSString stringWithFormat:@"HTTP %ld / 无数据", (long)status];
                DIHolidayLog([NSString stringWithFormat:@"节假日：%@ %lld 年失败（%@）", sourceName, arg1, why]);
                [self_ fetchFallbackYear:arg1 generation:arg2 sourceIndex:arg3 + 1 completion:completion];
                return;
            }
            NSString *newTag = http.allHeaderFields[@"Etag"] ?: http.allHeaderFields[@"ETag"];
            if ([newTag isKindOfClass:[NSString class]] && newTag.length > 0) {
                [self_ mutableETags][etagKey] = newTag;
            }
            if (completion) {
                completion(parsed, sourceName, YES);
            }
        }];

    if (!task) {
        [self fetchFallbackYear:arg1 generation:arg2 sourceIndex:arg3 + 1 completion:completion];
        return;
    }
    [self.tasks addObject:task];
    [task resume];
}

#pragma mark - completeSuccessWithPeriods:sourceName:startedAt:generation:
- (void)completeSuccessWithPeriods:(id)arg1
                        sourceName:(id)arg2
                         startedAt:(double)arg3
                        generation:(unsigned long long)arg4
{
    if (self.generation != arg4) {
        return;
    }
    NSArray *periods = (NSArray *)arg1;
    NSString *sourceName = (NSString *)arg2;

    [self.tasks removeAllObjects];
    self.fetching = NO;
    [self loadStateIfNeeded];
    self.state[@"lastAttemptAt"] = @([[NSDate date] timeIntervalSince1970]);
    [self storePeriods:periods];
    self.failureCount = 0;
    self.nextRetryAt = 0.0;

    NSArray *countdowns = DIBuildCountdowns(DISortPeriods(periods), [NSDate date]);
    NSMutableArray *names = [NSMutableArray array];
    for (DIHolidayCountdown *c in countdowns) {
        [names addObject:[NSString stringWithFormat:@"%@ %@", c.name, c.detail]];
    }
    DIHolidayLog([NSString stringWithFormat:@"节假日：同步成功（%@，%.0f ms），%lu 个假期，显示：%@",
                  sourceName ?: @"?",
                  (CFAbsoluteTimeGetCurrent() - arg3) * 1000.0,
                  (unsigned long)periods.count,
                  names.count ? [names componentsJoinedByString:@", "] : @"无"]);

    if (self.onUpdate) {
        self.onUpdate(periods);
    }
    if (self.onLoadingChanged) {
        self.onLoadingChanged(NO);
    }
}

#pragma mark - completeFailureWithGeneration:
- (void)completeFailureWithGeneration:(unsigned long long)arg1
{
    if (self.generation != arg1) {
        return;
    }
    [self.tasks removeAllObjects];
    self.fetching = NO;
    self.failureCount = self.failureCount + 1;

    double delay = kDIRetryDelays[self.failureCount > 2 ? 1 : 0];
    if (self.failureCount > 2) {
        self.failureCount = 0;
    }
    self.nextRetryAt = [[NSDate date] timeIntervalSince1970] + delay;

    [self loadStateIfNeeded];
    self.state[@"lastAttemptAt"] = @([[NSDate date] timeIntervalSince1970]);
    if ([[NSFileManager defaultManager] fileExistsAtPath:kDIHolidayStatePath]) {
        [self writeState];
    }

    DIHolidayLog([NSString stringWithFormat:@"节假日：同步失败，自动重试 %.0f 小时后（打开气泡会立即重试）",
                  delay / 3600.0]);
    if (self.onLoadingChanged) {
        self.onLoadingChanged(NO);
    }
}

#pragma mark - isFetching
- (BOOL)isFetching
{
    return _fetching;
}

@end
