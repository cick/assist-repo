//
//  CALunar.m
//  CallAssistStatusBar (学习/研究用克隆)
//

#import "CALunar.h"
#import "CACPrefs.h"

@implementation CALunar

+ (NSCalendar *)chineseCalendar {
    static NSCalendar *c;
    static dispatch_once_t t;
    dispatch_once(&t, ^{
        c = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierChinese];
    });
    return c;
}

+ (NSInteger)lunarMonth:(NSDate *)date {
    NSDateComponents *c = [[self chineseCalendar] components:NSCalendarUnitMonth fromDate:date];
    return c.month;
}
+ (NSInteger)lunarDay:(NSDate *)date {
    NSDateComponents *c = [[self chineseCalendar] components:NSCalendarUnitDay fromDate:date];
    return c.day;
}
+ (BOOL)lunarLeap:(NSDate *)date {
    NSDateComponents *c = [[self chineseCalendar] components:NSCalendarUnitMonth fromDate:date];
    if ([c respondsToSelector:@selector(isLeapMonth)]) return [c isLeapMonth];
    return NO;
}

+ (NSString *)lunarMonthName:(NSInteger)month leap:(BOOL)leap {
    NSArray *names = @[@"正月",@"二月",@"三月",@"四月",@"五月",@"六月",
                       @"七月",@"八月",@"九月",@"十月",@"冬月",@"腊月"];
    if (month < 1 || month > 12) return @"";
    NSString *n = names[month - 1];
    return leap ? [@"闰" stringByAppendingString:n] : n;
}

+ (NSString *)lunarDayName:(NSInteger)day {
    if (day < 1 || day > 30) return @"";
    if (day <= 10) return @[@"初一",@"初二",@"初三",@"初四",@"初五",@"初六",@"初七",@"初八",@"初九",@"初十"][day-1];
    // ★ 11~19 直接用「十+数字」，不能再拼 lunarDayName(day-10)（那会返回「初一..初九」→「十初七」）
    if (day < 20) return [@"十" stringByAppendingString:@[@"一",@"二",@"三",@"四",@"五",@"六",@"七",@"八",@"九"][day-11]];
    if (day == 20) return @"二十";
    // ★ 21~29 同理，拼「廿+数字」，不能拼「初一..初九」
    if (day < 30) return [@"廿" stringByAppendingString:@[@"一",@"二",@"三",@"四",@"五",@"六",@"七",@"八",@"九"][day-21]];
    return @"三十";
}

+ (NSString *)lunarMonthDayString:(NSDate *)date {
    NSInteger m = [self lunarMonth:date];
    NSInteger d = [self lunarDay:date];
    BOOL leap = [self lunarLeap:date];
    return [NSString stringWithFormat:@"%@%@", [self lunarMonthName:m leap:leap], [self lunarDayName:d]];
}

+ (NSString *)zodiac:(NSDate *)date {
    NSDateComponents *c = [[NSCalendar currentCalendar] components:NSCalendarUnitYear fromDate:date];
    NSArray *a = @[@"鼠",@"牛",@"虎",@"兔",@"龙",@"蛇",@"马",@"羊",@"猴",@"鸡",@"狗",@"猪"];
    NSInteger idx = (c.year - 4) % 12;
    if (idx < 0) idx += 12;
    return a[idx];
}

#pragma mark - 节气 (E1)

+ (NSArray<NSString *> *)solarTermNames {
    return @[@"小寒",@"大寒",@"立春",@"雨水",@"惊蛰",@"春分",@"清明",@"谷雨",
             @"立夏",@"小满",@"芒种",@"夏至",@"小暑",@"大暑",@"立秋",@"处暑",
             @"白露",@"秋分",@"寒露",@"霜降",@"立冬",@"小雪",@"大雪",@"冬至"];
}
+ (NSArray<NSNumber *> *)solarTermC { // 21 世纪 C 值
    return @[@5.4055,@20.12,@3.87,@18.73,@5.63,@20.646,@4.81,@20.1,
             @5.52,@21.04,@5.678,@21.37,@7.108,@22.83,@7.5,@23.13,
             @7.646,@23.042,@8.318,@23.438,@7.438,@22.36,@7.18,@21.94];
}

+ (NSString *)solarTerm:(NSDate *)date {
    NSCalendar *g = [NSCalendar currentCalendar];
    NSDateComponents *c = [g components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay fromDate:date];
    NSInteger y = c.year % 100;
    NSArray *names = [self solarTermNames];
    NSArray *C = [self solarTermC];
    for (NSInteger i = 0; i < 24; i++) {
        NSInteger month = i / 2 + 1;
        double Ci = [C[i] doubleValue];
        NSInteger D = (NSInteger)(y * 0.2422 + Ci) - (NSInteger)(y / 4);
        if (month == c.month && D == c.day) return names[i];
    }
    return @"";
}

#pragma mark - 节日倒计时

+ (NSDictionary<NSString *, NSArray<NSNumber *> *> *)lunarFestivalTable {
    // 名称 -> @[农历月, 农历日]
    return @{
        @"春节":   @[@1,@1],
        @"元宵":   @[@1,@15],
        @"龙抬头": @[@2,@2],
        @"端午":   @[@5,@5],
        @"七夕":   @[@7,@7],
        @"中元":   @[@7,@15],
        @"中秋":   @[@8,@15],
        @"重阳":   @[@9,@9],
        @"腊八":   @[@12,@8],
        @"除夕":   @[@12,@30],
    };
}
+ (NSDictionary<NSString *, NSArray<NSNumber *> *> *)gregorianFestivalTable {
    return @{
        @"元旦":   @[@1,@1],
        @"情人节": @[@2,@14],
        @"妇女节": @[@3,@8],
        @"植树节": @[@3,@12],
        @"愚人节": @[@4,@1],
        @"劳动节": @[@5,@1],
        @"青年节": @[@5,@4],
        @"儿童节": @[@6,@1],
        @"建党节": @[@7,@1],
        @"建军节": @[@8,@1],
        @"教师节": @[@9,@10],
        @"万圣夜": @[@10,@31],
        @"记者节": @[@11,@8],
        @"宪法日": @[@12,@4],
        @"平安夜": @[@12,@24],
        @"圣诞":   @[@12,@25],
    };
}

+ (NSInteger)daysToNextLunarFestival:(NSString *)name fromDate:(NSDate *)date {
    NSDictionary *tbl = [self lunarFestivalTable];
    NSArray *md = tbl[name];
    if (!md) md = tbl[@"春节"];
    NSInteger targetM = [md[0] integerValue];
    NSInteger targetD = [md[1] integerValue];
    NSCalendar *ch = [self chineseCalendar];
    for (NSInteger off = 0; off <= 730; off++) {
        NSDate *d = [date dateByAddingTimeInterval:off * 86400];
        NSDateComponents *c = [ch components:NSCalendarUnitMonth|NSCalendarUnitDay fromDate:d];
        if (c.month == targetM && c.day == targetD) return off;
    }
    return 999;
}

+ (NSInteger)daysToNextGregorianFestival:(NSString *)name fromDate:(NSDate *)date {
    NSDictionary *tbl = [self gregorianFestivalTable];
    NSArray *md = tbl[name];
    if (!md) md = tbl[@"情人节"];
    NSInteger targetM = [md[0] integerValue];
    NSInteger targetD = [md[1] integerValue];
    NSCalendar *g = [NSCalendar currentCalendar];
    for (NSInteger off = 0; off <= 730; off++) {
        NSDate *d = [date dateByAddingTimeInterval:off * 86400];
        NSDateComponents *c = [g components:NSCalendarUnitMonth|NSCalendarUnitDay fromDate:d];
        if (c.month == targetM && c.day == targetD) return off;
    }
    return 999;
}

#pragma mark - 法定节假日（最近 N 个，v0.9.12）

+ (NSInteger)qingmingDay:(NSInteger)year {
    // 清明 = 节气，日期浮动（4/4~4/6）。寿星公式 21 世纪 C=4.81，
    // 与上面 solarTerm 用的是同一套算法，保证两处结果一致。
    NSInteger y = year % 100;
    return (NSInteger)(y * 0.2422 + 4.81) - (NSInteger)(y / 4);
}

+ (NSArray<NSArray<NSString *> *> *)nextLegalHolidays:(NSInteger)count fromDate:(NSDate *)date {
    if (count < 1) count = 1;

    // 时间条目每秒都会跑一遍 token 展开，逐日扫 730 天扛不住 —— 按「天」缓存结果。
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"%lld",
                     (long long)(date.timeIntervalSince1970 / 86400.0)];
    NSArray *cached = [cache objectForKey:key];
    if (cached) {
        return [cached subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)count, cached.count))];
    }

    NSCalendar *g = [NSCalendar currentCalendar];
    NSCalendar *ch = [self chineseCalendar];
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];   // 向前扫，同名节日只取最近一次
    for (NSInteger off = 0; off <= 730 && (NSInteger)out.count < count; off++) {
        NSDate *d = [date dateByAddingTimeInterval:off * 86400];
        NSDateComponents *gc = [g components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay
                                    fromDate:d];
        NSDateComponents *lc = [ch components:NSCalendarUnitMonth|NSCalendarUnitDay fromDate:d];
        BOOL leap = NO;
        NSDateComponents *mc = [ch components:NSCalendarUnitMonth fromDate:d];
        if ([mc respondsToSelector:@selector(isLeapMonth)]) leap = [mc isLeapMonth];

        NSString *name = nil;
        if (gc.month == 1 && gc.day == 1) name = @"元旦";
        else if (gc.month == 5 && gc.day == 1) name = @"劳动节";
        else if (gc.month == 10 && gc.day == 1) name = @"国庆节";
        else if (!leap && lc.month == 1 && lc.day == 1) name = @"春节";
        else if (!leap && lc.month == 5 && lc.day == 5) name = @"端午";
        else if (!leap && lc.month == 8 && lc.day == 15) name = @"中秋节";
        else if (gc.month == 4 && gc.day == [self qingmingDay:gc.year]) name = @"清明";

        if (!name || [seen containsObject:name]) continue;
        [seen addObject:name];
        [out addObject:@[name, [NSString stringWithFormat:@"%ld", (long)off]]];
    }
    [cache setObject:out forKey:key];
    return out;
}

#pragma mark - 日历事件（v0.9.50）

// 年检休/班表：key = @"MM-dd"，@1=休 @2=班。仅收录已公布的年份（2026 已核实）。
// 其它年份返回 nil → 回落「动态算法定节假日（按 2025 新法）+ 无补班」。
// ⚠️ 国务院每年底才公布下一年安排，跨年需补表，否则补班日不显示。
+ (NSDictionary<NSString *, NSNumber *> *)cacScheduleTableForYear:(NSInteger)year {
    if (year == 2026) {
        // 国务院办公厅 2025-11-04《关于 2026 年部分节假日安排的通知》
        return @{
            @"01-01":@1,@"01-02":@1,@"01-03":@1, @"01-04":@2,
            @"02-14":@2,
            @"02-15":@1,@"02-16":@1,@"02-17":@1,@"02-18":@1,@"02-19":@1,
            @"02-20":@1,@"02-21":@1,@"02-22":@1,@"02-23":@1, @"02-28":@2,
            @"04-04":@1,@"04-05":@1,@"04-06":@1,
            @"05-01":@1,@"05-02":@1,@"05-03":@1,@"05-04":@1,@"05-05":@1, @"05-09":@2,
            @"06-19":@1,@"06-20":@1,@"06-21":@1,
            @"09-20":@2, @"09-25":@1,@"09-26":@1,@"09-27":@1,
            @"10-01":@1,@"10-02":@1,@"10-03":@1,@"10-04":@1,@"10-05":@1,@"10-06":@1,@"10-07":@1,
            @"10-10":@2,
        };
    }
    return nil;
}

// 事件当天排班标记：班日→班，休日→休，其余（含未公布年）→休
// ⚠️ v0.9.52 起**暂无调用者**：节气 / 农历节日已改为不带休/班标记
//    （它们不是假日，系统日历里也不带标记），只有法定节假日与补班日才有标记。
//    保留此方法备用（若将来想把「假期中的每一天」也标成休+节假日名，会用到它）。
+ (NSString *)cacScheduleTagForDate:(NSDate *)date table:(NSDictionary<NSString *,NSNumber *> *)tbl {
    if (tbl) {
        NSDateComponents *c = [[NSCalendar currentCalendar] components:NSCalendarUnitMonth|NSCalendarUnitDay fromDate:date];
        NSString *key = [NSString stringWithFormat:@"%02ld-%02ld", (long)c.month, (long)c.day];
        NSNumber *v = tbl[key];
        if (v.integerValue == 2) return @"班";
        if (v.integerValue == 1) return @"休";
    }
    return @"休";
}

// 农历(m,d) → 当年公历日期（跳过闰月）；找不到返回 nil
+ (NSDate *)cacGregorianOfLunarMonth:(NSInteger)lm day:(NSInteger)ld year:(NSInteger)gy {
    NSCalendar *ch = [self chineseCalendar];
    NSCalendar *g = [NSCalendar currentCalendar];
    NSDateComponents *c0 = [NSDateComponents new]; c0.year = gy; c0.month = 1; c0.day = 1;
    NSDate *start = [g dateFromComponents:c0];
    NSDateComponents *c1 = [NSDateComponents new]; c1.year = gy; c1.month = 12; c1.day = 31;
    NSDate *end = [g dateFromComponents:c1];
    NSInteger days = (NSInteger)(([end timeIntervalSinceDate:start])/86400.0) + 1;
    for (NSInteger off = 0; off < days; off++) {
        NSDate *d = [start dateByAddingTimeInterval:off * 86400];
        NSDateComponents *lc = [ch components:NSCalendarUnitMonth|NSCalendarUnitDay fromDate:d];
        NSDateComponents *mc = [ch components:NSCalendarUnitMonth fromDate:d];
        BOOL leap = NO;
        if ([mc respondsToSelector:@selector(isLeapMonth)]) leap = [mc isLeapMonth];
        if (!leap && lc.month == lm && lc.day == ld) return d;
    }
    return nil;
}

+ (NSArray<NSString *> *)nearestCalendarEvents:(NSInteger)count fromDate:(NSDate *)date {
    if (count < 1) count = 1;
    if (count > 3) count = 3;

    NSCalendar *g = [NSCalendar currentCalendar];
    NSDate *nowStart = [g dateFromComponents:[g components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay fromDate:date]];
    NSInteger y = [[g components:NSCalendarUnitYear fromDate:date] year];
    NSDictionary *tbl = [self cacScheduleTableForYear:y];

    // ★ v0.9.159「详细日历」：打开后把上巳节/寒衣节/下元节也纳入事件池。
    //   必须参与缓存键 —— 否则当天切换开关，屏幕上还是旧结果。
    BOOL detail = [CACPrefs boolForKey:@"isCalendarDetail" def:NO];

    // 缓存：按「自纪元天数 + count + 详细标记」键（同一天只算一次）
    static NSCache *evCache; static dispatch_once_t once;
    dispatch_once(&once, ^{ evCache = [NSCache new]; });
    NSString *ck = [NSString stringWithFormat:@"%lld_%ld_%d",
                    (long long)(nowStart.timeIntervalSince1970/86400.0),
                    (long)count, detail ? 1 : 0];
    NSArray *cached = [evCache objectForKey:ck];
    if (cached) return cached;

    NSMutableDictionary<NSDate *, NSArray<NSString *> *> *ev = [NSMutableDictionary dictionary];
    NSDate *(^mk)(NSInteger,NSInteger,NSInteger) = ^NSDate*(NSInteger yy,NSInteger mo,NSInteger da){
        NSDateComponents *c = [NSDateComponents new]; c.year=yy; c.month=mo; c.day=da;
        return [g dateFromComponents:c];
    };
    void (^putHoliday)(NSDate*,NSString*) = ^(NSDate *d, NSString *name){
        if (d && !ev[d]) ev[d] = @[@"休", name];
    };

    // 1) 法定节假日（2025 新法：13 天，含除夕、5/2），取起始日
    for (NSInteger yy = y; yy <= y+1; yy++) {
        putHoliday(mk(yy,1,1),            @"元旦");
        putHoliday(mk(yy,5,1),            @"劳动节");
        putHoliday(mk(yy,5,2),            @"劳动节"); // 5/2 新增加班
        putHoliday(mk(yy,10,1),           @"国庆节");
        putHoliday(mk(yy,4,[self qingmingDay:yy]), @"清明");
        putHoliday([self cacGregorianOfLunarMonth:1  day:1  year:yy], @"春节");
        putHoliday([self cacGregorianOfLunarMonth:12 day:30 year:yy], @"除夕");
        putHoliday([self cacGregorianOfLunarMonth:5  day:5  year:yy], @"端午");
        putHoliday([self cacGregorianOfLunarMonth:8  day:15 year:yy], @"中秋");
    }

    // 2) 补班日（班），仅已公布年份
    if (tbl) {
        [tbl enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSNumber *v, BOOL *stop){
            if (v.integerValue != 2) return;
            NSArray *parts = [k componentsSeparatedByString:@"-"];
            if (parts.count != 2) return;
            NSDate *d = mk(y, [parts[0] integerValue], [parts[1] integerValue]);
            if (d && !ev[d]) ev[d] = @[@"班", @""];
        }];
    }

    // 3) 节气 + 4) 农历节日：向前扫 ~200 天（日期归一为当日 0 点）
    NSMutableArray *fesNames = [@[@"元宵",@"龙抬头",@"七夕",@"中元",@"重阳",@"腊八"] mutableCopy];
    NSMutableArray *fesMD = [@[@[@1,@15],@[@2,@2],@[@7,@7],@[@7,@15],@[@9,@9],@[@12,@8]] mutableCopy];
    // ★ v0.9.159：这三个节日（上巳/寒衣/下元）只在「详细日历」开启时参与倒计时
    if (detail) {
        [fesNames addObjectsFromArray:@[@"上巳节", @"寒衣节", @"下元节"]];
        [fesMD addObjectsFromArray:@[@[@3,@3], @[@10,@1], @[@10,@15]]];
    }
    // ★ v0.9.218：公历节日纳入事件池（百度日历「有节日就显示」）。
    //   这些是固定/浮动公历节日，不依赖「详细日历」开关 —— 开关只管那三个传统节日。
    NSDictionary<NSString *, NSArray<NSNumber *> *> *gftbl = [self gregorianFestivalTable];
    for (NSInteger off = 0; off <= 200; off++) {
        NSDate *d = [g dateFromComponents:[g components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay
                                              fromDate:[date dateByAddingTimeInterval:off * 86400]]];
        NSDateComponents *gc = [g components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitWeekday
                                    fromDate:d];
        NSString *gfest = nil;
        for (NSString *nm in gftbl) {
            NSArray *md = gftbl[nm];
            if (gc.month == [md[0] integerValue] && gc.day == [md[1] integerValue]) { gfest = nm; break; }
        }
        // 感恩节 = 11 月第 4 个周四（周四 weekday=5，必落在 22~28 日）
        if (!gfest && gc.month == 11 && gc.weekday == 5 && gc.day >= 22 && gc.day <= 28)
            gfest = @"感恩节";
        // 节日先占位，节气后写 —— 同一天既有节日又有节气时显示节日（百度行为）
        if (gfest.length && !ev[d]) ev[d] = @[@"", gfest];

        NSString *st = [self solarTerm:d];
        // ★ v0.9.52：节气**不带休/班标记**（节气不是假日，百度/系统日历里 10/8 寒露就是无标记的）。
        //   法定节假日的「休」与补班日的「班」才带标记 —— 见上面 1)/2)。
        if (st.length && !ev[d]) ev[d] = @[@"", st];
        NSDateComponents *lc = [[self chineseCalendar] components:NSCalendarUnitMonth|NSCalendarUnitDay fromDate:d];
        NSDateComponents *mc = [[self chineseCalendar] components:NSCalendarUnitMonth fromDate:d];
        BOOL leap = NO; if ([mc respondsToSelector:@selector(isLeapMonth)]) leap = [mc isLeapMonth];
        if (!leap) {
            for (NSInteger i = 0; i < (NSInteger)fesNames.count; i++) {
                NSInteger fm = [fesMD[i][0] integerValue], fd = [fesMD[i][1] integerValue];
                if (lc.month == fm && lc.day == fd && !ev[d])
                    ev[d] = @[@"", fesNames[i]];   // ★ v0.9.52：农历节日同样不带休/班标记
            }
        }
    }

    // 过滤未来（含今天）、按日期升序、取前 count 渲染
    NSMutableArray *future = [NSMutableArray array];
    [ev enumerateKeysAndObjectsUsingBlock:^(NSDate *d, id _Nonnull obj, BOOL *stop){
        if ([d compare:nowStart] != NSOrderedAscending) [future addObject:d]; // d >= 今天
    }];
    [future sortUsingComparator:^NSComparisonResult(NSDate *a, NSDate *b){ return [a compare:b]; }];

    NSMutableArray *out = [NSMutableArray array];
    for (NSInteger i = 0; i < (NSInteger)future.count && (NSInteger)out.count < count; i++) {
        NSDate *d = future[i];
        NSArray *pair = ev[d];
        NSInteger day = [[g components:NSCalendarUnitDay fromDate:d] day];
        NSInteger offN = (NSInteger)(([d timeIntervalSinceDate:nowStart])/86400.0);
        // ★ v0.9.159：0 天 / 1 天不再写成「7日小雪0天」「7日小雪1天」，
        //   改用「今日小雪」「明日小雪」—— 日期前缀在天数说话时是废话。
        if (offN == 0) {
            [out addObject:[NSString stringWithFormat:@"今日%@%@", pair[0], pair[1]]];
        } else if (offN == 1) {
            [out addObject:[NSString stringWithFormat:@"明日%@%@", pair[0], pair[1]]];
        } else {
            [out addObject:[NSString stringWithFormat:@"%ld日%@%@%ld天",
                            (long)day, pair[0], pair[1], (long)offN]];
        }
    }
    [evCache setObject:out forKey:ck];
    return out;
}

@end
