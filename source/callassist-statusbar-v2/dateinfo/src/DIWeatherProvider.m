//
//  DIWeatherProvider.m
//  由 DateInfo.dylib 反编译重建
//
//  对应原二进制 0x1a93c ~ 0x21a5c（含各 completion block）
//
//  两条取数链路：
//    · 彩云天气 —— api.caiyunapp.com/v2.6/<token>/<lat>,<lon>/weather
//    · 系统天气 —— Weather.framework 的 WATodayModel（私有，KVC 取）
//
//  刷新策略：
//    · mode = 0 定时刷新：到间隔自动拉，气泡打开不额外触发
//    · mode = 1 打开刷新：只在气泡打开时拉，定时器常停
//    · 失败重试 3 次，延迟 5 / 20 / 60 秒，之后等下个触发点
//

#import "DIWeatherProvider.h"
#import "DIWeatherSnapshot.h"
#import "DIDailyForecast.h"
#import "DICityTable.h"
#import "DIPrefs.h"
#import <SystemConfiguration/SystemConfiguration.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#import <math.h>
#import <CoreLocation/CoreLocation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>

static NSString *const kDICityCachePath =
    @"/var/mobile/Library/Application Support/DateInfo/city_cache.plist";

static NSString *DITrendTextFromSegments(NSArray<NSDictionary *> *segments);
static DIWeatherSnapshot *DIParseAppleForecast(id forecastModel);
NSString *DIAppleConditionText(NSInteger code);
NSString *DIAppleConditionSymbol(NSInteger code);

#pragma mark - 日志

static NSString *const kDIWeatherLogPath = @"/var/mobile/Library/Caches/com.zhuifeng.dateinfo.log";

void DIWeatherLog(NSString *format, ...)
{
    va_list ap;
    va_start(ap, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);

    NSLog(@"[DateInfo] %@", message);

    static NSDateFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    });

    NSString *line = [NSString stringWithFormat:@"%@ %@\n", [formatter stringFromDate:[NSDate date]], message];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    NSFileManager *fm = [NSFileManager defaultManager];

    // 超过 256KB 就重开一份，避免无限增长
    NSDictionary *attrs = [fm attributesOfItemAtPath:kDIWeatherLogPath error:NULL];
    if (attrs && [attrs fileSize] > 256 * 1024) {
        [fm removeItemAtPath:kDIWeatherLogPath error:NULL];
    }
    if (![fm fileExistsAtPath:kDIWeatherLogPath]) {
        [fm createFileAtPath:kDIWeatherLogPath contents:data attributes:nil];
        return;
    }
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:kDIWeatherLogPath];
    if (handle) {
        @try {
            [handle seekToEndOfFile];
            [handle writeData:data];
        } @catch (__unused NSException *e) {
        }
        [handle closeFile];
    }
}

void DIWeatherLogClear(void)
{
    [[NSFileManager defaultManager] removeItemAtPath:kDIWeatherLogPath error:NULL];
    DIWeatherLog(@"日志已清空");
}

#pragma mark - 彩云 skycon 映射

/// skycon → 中文天气
static NSString *DICaiyunConditionText(NSString *skycon)
{
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            @"CLEAR_DAY":            @"晴",
            @"CLEAR_NIGHT":          @"晴",
            @"PARTLY_CLOUDY_DAY":    @"多云",
            @"PARTLY_CLOUDY_NIGHT":  @"多云",
            @"CLOUDY":               @"阴",
            @"LIGHT_HAZE":           @"轻度雾霾",
            @"MODERATE_HAZE":        @"中度雾霾",
            @"HEAVY_HAZE":           @"重度雾霾",
            @"LIGHT_RAIN":           @"小雨",
            @"MODERATE_RAIN":        @"中雨",
            @"HEAVY_RAIN":           @"大雨",
            @"STORM_RAIN":           @"暴雨",
            @"LIGHT_SNOW":           @"小雪",
            @"MODERATE_SNOW":        @"中雪",
            @"HEAVY_SNOW":           @"大雪",
            @"STORM_SNOW":           @"暴雪",
            @"DUST":                 @"浮尘",
            @"SAND":                 @"沙尘",
            @"WIND":                 @"大风",
            @"FOG":                  @"雾",
            @"SLEET":                @"雨夹雪",
            @"HAIL":                 @"冰雹",
            @"THUNDER":              @"雷阵雨",
            @"SMOKE":                @"烟霾",
        };
    });
    if (![skycon isKindOfClass:[NSString class]] || skycon.length == 0) {
        return nil;
    }
    return map[skycon];
}

/// skycon → SF Symbol（图标名取自二进制里内置的名单）
static NSString *DICaiyunConditionSymbol(NSString *skycon)
{
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            @"CLEAR_DAY":            @"sun.max.fill",
            @"CLEAR_NIGHT":          @"moon.stars.fill",
            @"PARTLY_CLOUDY_DAY":    @"cloud.sun.fill",
            @"PARTLY_CLOUDY_NIGHT":  @"cloud.moon.fill",
            @"CLOUDY":               @"cloud.fill",
            @"LIGHT_HAZE":           @"sun.haze.fill",
            @"MODERATE_HAZE":        @"sun.haze.fill",
            @"HEAVY_HAZE":           @"cloud.fog.fill",
            @"LIGHT_RAIN":           @"cloud.drizzle.fill",
            @"MODERATE_RAIN":        @"cloud.rain.fill",
            @"HEAVY_RAIN":           @"cloud.heavyrain.fill",
            @"STORM_RAIN":           @"cloud.bolt.rain.fill",
            @"LIGHT_SNOW":           @"cloud.snow.fill",
            @"MODERATE_SNOW":        @"cloud.snow.fill",
            @"HEAVY_SNOW":           @"cloud.snow.fill",
            @"STORM_SNOW":           @"wind.snow",
            @"DUST":                 @"sun.dust.fill",
            @"SAND":                 @"sun.dust.fill",
            @"WIND":                 @"wind",
            @"FOG":                  @"cloud.fog.fill",
            @"SLEET":                @"cloud.sleet.fill",
            @"HAIL":                 @"cloud.hail.fill",
            @"THUNDER":              @"cloud.bolt.rain.fill",
            @"SMOKE":                @"smoke.fill",
        };
    });
    if (![skycon isKindOfClass:[NSString class]]) {
        return nil;
    }
    return map[skycon];
}

static UIImage *DIConditionImage(NSString *symbolName, CGFloat pointSize)
{
    if (symbolName.length == 0) {
        return nil;
    }
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:pointSize
                                                        weight:UIImageSymbolWeightRegular
                                                         scale:UIImageSymbolScaleMedium];
    if ([UIImageSymbolConfiguration respondsToSelector:@selector(configurationPreferringMulticolor)]) {
        cfg = [cfg configurationByApplyingConfiguration:
               [UIImageSymbolConfiguration configurationPreferringMulticolor]];
    }
    return [UIImage systemImageNamed:symbolName withConfiguration:cfg];
}

#pragma mark - 数值格式化

static NSString *DITemperatureText(double celsius)
{
    if (isnan(celsius) || isinf(celsius) || celsius < -150.0 || celsius > 250.0) {
        return nil;
    }
    return [NSString stringWithFormat:@"%ld°", (long)lround(celsius)];
}

static UIColor *DIAQIColor(long long aqi)
{
    if (aqi <= 0) {
        return [UIColor systemGreenColor];
    }
    if (aqi < 51) {
        return [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:1.0];
    }
    if (aqi < 101) {
        return [UIColor colorWithRed:0.95 green:0.77 blue:0.06 alpha:1.0];
    }
    if (aqi < 151) {
        return [UIColor colorWithRed:1.00 green:0.58 blue:0.00 alpha:1.0];
    }
    if (aqi < 201) {
        return [UIColor colorWithRed:1.00 green:0.23 blue:0.19 alpha:1.0];
    }
    if (aqi < 301) {
        return [UIColor colorWithRed:0.69 green:0.32 blue:0.87 alpha:1.0];
    }
    return [UIColor colorWithRed:0.55 green:0.10 blue:0.20 alpha:1.0];
}

static NSString *DIWeekdayTextForDate(NSDate *date)
{
    static NSArray<NSString *> *names = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        names = @[ @"周日", @"周一", @"周二", @"周三", @"周四", @"周五", @"周六" ];
    });
    if (!date) {
        return @"";
    }
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    NSInteger weekday = [calendar component:NSCalendarUnitWeekday fromDate:date];
    if (weekday < 1 || weekday > 7) {
        return @"";
    }
    return names[weekday - 1];
}

/// "2026-01-05T18:00+08:00" / "18:00" / "1800" / "18" → "18:00"
static NSString *DIHourText(NSString *raw)
{
    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) {
        return nil;
    }
    NSRange tRange = [raw rangeOfString:@"T"];
    if (tRange.location != NSNotFound && tRange.location + 6 <= raw.length) {
        NSString *piece = [raw substringWithRange:NSMakeRange(tRange.location + 1, 5)];
        if (piece.length == 5 && [piece characterAtIndex:2] == ':') {
            return piece;
        }
    }
    NSRange colon = [raw rangeOfString:@":"];
    if (colon.location != NSNotFound && colon.location > 0) {
        NSInteger hour = [[raw substringToIndex:colon.location] integerValue];
        if (hour >= 0 && hour < 24) {
            return [NSString stringWithFormat:@"%02ld:00", (long)hour];
        }
    }
    if (raw.length == 4) {
        unichar c0 = [raw characterAtIndex:0];
        unichar c1 = [raw characterAtIndex:1];
        if (c0 >= '0' && c0 <= '9' && c1 >= '0' && c1 <= '9') {
            NSInteger hour = [[raw substringToIndex:2] integerValue];
            if (hour < 24) {
                return [NSString stringWithFormat:@"%02ld:00", (long)hour];
            }
        }
    }
    if (raw.length < 3) {
        unichar c0 = [raw characterAtIndex:0];
        if (c0 >= '0' && c0 <= '9') {
            NSInteger hour = [raw integerValue];
            if (hour < 24) {
                return [NSString stringWithFormat:@"%02ld:00", (long)hour];
            }
        }
    }
    return nil;
}

#pragma mark - JSON 取值小工具

static BOOL DIIsDictionary(id value) { return [value isKindOfClass:[NSDictionary class]]; }
static BOOL DIIsArray(id value)      { return [value isKindOfClass:[NSArray class]]; }
static BOOL DIIsString(id value)     { return [value isKindOfClass:[NSString class]]; }
static BOOL DIIsNumber(id value)     { return [value isKindOfClass:[NSNumber class]]; }

static id DIDictGet(NSDictionary *dict, NSString *key)
{
    if (!DIIsDictionary(dict)) {
        return nil;
    }
    id value = dict[key];
    return (value == [NSNull null]) ? nil : value;
}

#pragma mark - 私有 API 数值取值

// ★ 0.9.361：Weather.framework 的 temperature / high / low 在不同系统上
//   有的返回 double（标量）、有的返回包装对象。旧代码一律按「返回 id」调用，
//   对返回标量的方法会把 double 的位当指针再 isKindOfClass: → 永远取不到值，
//   表现为温度/高低温全空白（日志里「温度=- 高低温=-」）。
//   这里按方法签名的真实返回类型取值，并允许往下钻一层包装对象。
static BOOL DINumericProperty(id target, NSString *name, double *out, NSInteger depth);

static BOOL DINumericProperty(id target, NSString *name, double *out, NSInteger depth)
{
    if (!target || !name.length || !out || depth > 3) {
        return NO;
    }
    SEL sel = NSSelectorFromString(name);
    if (![target respondsToSelector:sel]) {
        return NO;
    }
    NSMethodSignature *sig = [target methodSignatureForSelector:sel];
    if (!sig) {
        return NO;
    }
    const char *returnType = sig.methodReturnType;
    char code = (returnType && returnType[0]) ? returnType[0] : '\0';
    switch (code) {
        case 'd':
            *out = ((double (*)(id, SEL))objc_msgSend)(target, sel);
            return YES;
        case 'f':
            *out = (double)((float (*)(id, SEL))objc_msgSend)(target, sel);
            return YES;
        case 'q':
            *out = (double)((long long (*)(id, SEL))objc_msgSend)(target, sel);
            return YES;
        case 'i':
            *out = (double)((int (*)(id, SEL))objc_msgSend)(target, sel);
            return YES;
        case 'Q':
            *out = (double)((unsigned long long (*)(id, SEL))objc_msgSend)(target, sel);
            return YES;
        case 'I':
            *out = (double)((unsigned int (*)(id, SEL))objc_msgSend)(target, sel);
            return YES;
        case '@': {
            id value = ((id (*)(id, SEL))objc_msgSend)(target, sel);
            if ([value isKindOfClass:[NSNumber class]]) {
                *out = [value doubleValue];
                return YES;
            }
            if ([value isKindOfClass:[NSString class]]) {
                NSScanner *scanner = [NSScanner scannerWithString:value];
                double parsed = 0.0;
                if ([scanner scanDouble:&parsed]) {
                    *out = parsed;
                    return YES;
                }
                return NO;
            }
            for (NSString *inner in @[ @"temperature", @"value", @"degrees",
                                       @"celsius", @"kelvin", @"temperatureValue" ]) {
                if ([inner isEqualToString:name]) {
                    continue;
                }
                if (DINumericProperty(value, inner, out, depth + 1)) {
                    return YES;
                }
            }
            return NO;
        }
        default:
            return NO;
    }
}

// 把原始值归一到摄氏度：苹果内部常用开尔文，落在 150~400 之间就按开尔文折算
static BOOL DIDegreesCelsius(double raw, double *out)
{
    if (!isfinite(raw) || !out) {
        return NO;
    }
    if (raw >= 150.0 && raw <= 400.0) {
        raw -= 273.15;
    }
    if (raw < -150.0 || raw > 250.0) {
        return NO;
    }
    *out = raw;
    return YES;
}

#pragma mark - 彩云 JSON 解析

/// 解析彩云 /weather 返回体；解析不出有效数据返回 nil
static DIWeatherSnapshot *DIParseCaiyunResponse(NSData *data)
{
    if (data.length == 0) {
        return nil;
    }
    NSError *jsonError = nil;
    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
    if (!DIIsDictionary(root)) {
        return nil;
    }
    if (![DIDictGet(root, @"status") isEqualToString:@"ok"]) {
        return nil;
    }
    NSDictionary *result = DIDictGet(root, @"result");
    NSDictionary *realtime = DIDictGet(result, @"realtime");
    if (!DIIsDictionary(realtime)) {
        return nil;
    }

    DIWeatherSnapshot *snapshot = [[DIWeatherSnapshot alloc] init];

    // —— 实况温度 / 天气
    id temperature = DIDictGet(realtime, @"temperature");
    if (DIIsNumber(temperature)) {
        snapshot.currentTempText = DITemperatureText([temperature doubleValue]);
    }

    NSString *skycon = DIDictGet(realtime, @"skycon");
    if (!DIIsString(skycon)) {
        skycon = nil;
    }
    snapshot.conditionText = DICaiyunConditionText(skycon);
    snapshot.conditionIcon = DIConditionImage(DICaiyunConditionSymbol(skycon), 20.0);

    // —— 空气质量
    NSDictionary *airQuality = DIDictGet(realtime, @"air_quality");
    if (DIIsDictionary(airQuality)) {
        NSDictionary *aqiDict = DIDictGet(airQuality, @"aqi");
        NSDictionary *descDict = DIDictGet(airQuality, @"description");

        long long aqiValue = 0;
        id chn = DIDictGet(aqiDict, @"chn");
        if (DIIsNumber(chn)) {
            double raw = [chn doubleValue];
            if (isfinite(raw) && raw >= 0 && raw <= 1000) {
                aqiValue = (long long)raw;
            }
        }
        if (aqiValue == 0) {
            id usa = DIDictGet(aqiDict, @"usa");
            if (DIIsNumber(usa)) {
                double raw = [usa doubleValue];
                if (isfinite(raw) && raw >= 0 && raw <= 1000) {
                    aqiValue = (long long)raw;
                }
            }
        }

        NSString *category = nil;
        id chnDesc = DIDictGet(descDict, @"chn");
        if (DIIsString(chnDesc)) {
            category = chnDesc;
        }
        if ([category hasPrefix:@"zzl"]) {
            category = [category substringFromIndex:2];
        }

        if (aqiValue != 0 && category.length != 0) {
            snapshot.aqiText = [NSString stringWithFormat:@"%@ %lld", category, aqiValue];
        } else if (category.length != 0) {
            snapshot.aqiText = category;
        } else if (aqiValue != 0) {
            snapshot.aqiText = [NSString stringWithFormat:@"AQI %lld", aqiValue];
        }
        if (snapshot.aqiText.length != 0) {
            snapshot.aqiColor = DIAQIColor(aqiValue);
        }
    }

    NSDictionary *daily = DIDictGet(result, @"daily");

    // —— 今日高低温
    NSArray *dailyTemp = DIDictGet(daily, @"temperature");
    if (DIIsArray(dailyTemp) && dailyTemp.count > 0 && DIIsDictionary(dailyTemp[0])) {
        NSDictionary *today = dailyTemp[0];
        id minValue = DIDictGet(today, @"min");
        id maxValue = DIDictGet(today, @"max");
        NSString *lowText = DIIsNumber(minValue) ? DITemperatureText([minValue doubleValue]) : nil;
        NSString *highText = DIIsNumber(maxValue) ? DITemperatureText([maxValue doubleValue]) : nil;

        if (highText.length != 0 && lowText.length != 0) {
            snapshot.highLowText = [NSString stringWithFormat:@"%@-%@", highText, lowText];
        } else if (highText.length != 0) {
            snapshot.highLowText = highText;
        } else if (lowText.length != 0) {
            snapshot.highLowText = lowText;
        }
    }

    // —— 未来几天
    NSArray *skyconDaily = DIDictGet(daily, @"skycon_08h_20h");
    if (!DIIsArray(skyconDaily) || skyconDaily.count == 0) {
        skyconDaily = DIDictGet(daily, @"skycon");
    }
    if (DIIsArray(dailyTemp) && dailyTemp.count > 1) {
        NSMutableArray<DIDailyForecast *> *forecasts = [NSMutableArray arrayWithCapacity:3];
        NSUInteger upper = MIN(dailyTemp.count, (NSUInteger)4);
        for (NSUInteger i = 1; i < upper; i++) {
            NSDictionary *day = dailyTemp[i];
            if (!DIIsDictionary(day)) {
                continue;
            }
            id minValue = DIDictGet(day, @"min");
            id maxValue = DIDictGet(day, @"max");
            if (!DIIsNumber(minValue) || !DIIsNumber(maxValue)) {
                continue;
            }
            double low = [minValue doubleValue];
            double high = [maxValue doubleValue];
            if (!isfinite(low) || !isfinite(high)) {
                continue;
            }

            DIDailyForecast *forecast = [[DIDailyForecast alloc] init];

            NSDate *date = nil;
            id dateText = DIDictGet(day, @"date");
            if (DIIsString(dateText) && [dateText length] > 9) {
                static NSDateFormatter *dateFormatter = nil;
                static dispatch_once_t dateOnce;
                dispatch_once(&dateOnce, ^{
                    dateFormatter = [[NSDateFormatter alloc] init];
                    dateFormatter.dateFormat = @"yyyy-MM-dd";
                });
                date = [dateFormatter dateFromString:[dateText substringToIndex:10]];
            }
            forecast.weekday = DIWeekdayTextForDate(date);

            forecast.lowText = DITemperatureText(low) ?: @"--";
            forecast.highText = DITemperatureText(high) ?: @"--";
            forecast.lowValue = low;
            forecast.highValue = high;

            NSString *daySkycon = nil;
            if (DIIsArray(skyconDaily) && i < skyconDaily.count) {
                id item = skyconDaily[i];
                if (DIIsDictionary(item)) {
                    id value = DIDictGet(item, @"value");
                    if (DIIsString(value)) {
                        daySkycon = value;
                    }
                }
            }
            forecast.icon = DIConditionImage(DICaiyunConditionSymbol(daySkycon), 16.0);
            [forecasts addObject:forecast];
        }
        if (forecasts.count > 0) {
            snapshot.dailyForecasts = [forecasts copy];
        }
    }

    // —— 逐小时趋势：相邻同天气合并成一段
    NSDictionary *hourly = DIDictGet(result, @"hourly");
    NSArray *hourlySkycon = DIDictGet(hourly, @"skycon");
    if (DIIsArray(hourlySkycon) && hourlySkycon.count > 1) {
        NSMutableArray<NSDictionary *> *segments = [NSMutableArray arrayWithCapacity:12];
        NSUInteger limit = MIN(hourlySkycon.count, (NSUInteger)12);
        for (NSUInteger i = 1; i < limit; i++) {
            id item = hourlySkycon[i];
            if (!DIIsDictionary(item)) {
                continue;
            }
            NSString *time = DIHourText(DIDictGet(item, @"datetime"));
            NSString *condition = DICaiyunConditionText(DIDictGet(item, @"value"));
            if (time.length == 0 || condition.length == 0) {
                continue;
            }
            [segments addObject:@{ @"time": time, @"cond": condition }];
        }
        snapshot.trendText = DITrendTextFromSegments(segments);
    }

    if (snapshot.trendText.length == 0) {
        NSString *description = DIDictGet(hourly, @"description");
        if (!DIIsString(description) || description.length == 0) {
            description = DIDictGet(result, @"forecast_keypoint");
        }
        if (DIIsString(description) && description.length != 0) {
            snapshot.trendText = [description stringByTrimmingCharactersInSet:
                                  [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        }
    }

    // —— 是否有数据
    if (snapshot.currentTempText.length != 0) {
        snapshot.hasData = YES;
    } else if (snapshot.conditionText.length != 0) {
        snapshot.hasData = YES;
    } else {
        snapshot.hasData = (snapshot.highLowText.length != 0);
    }

    if (!snapshot.hasData) {
        return nil;
    }
    snapshot.updatedAt = [NSDate date];
    return snapshot;
}

/// 把「时刻 + 天气」序列压缩成一句人话
static NSString *DITrendTextFromSegments(NSArray<NSDictionary *> *segments)
{
    if (segments.count == 0) {
        return nil;
    }

    // 先合并成 run：{start, end, cond}
    NSMutableArray<NSMutableDictionary *> *runs = [NSMutableArray array];
    for (NSDictionary *segment in segments) {
        NSString *time = segment[@"time"];
        NSString *cond = segment[@"cond"];
        if (time.length == 0 || cond.length == 0) {
            continue;
        }
        NSMutableDictionary *last = runs.lastObject;
        if (last && [last[@"cond"] isEqualToString:cond]) {
            last[@"end"] = time;
        } else {
            [runs addObject:[@{ @"start": time, @"end": time, @"cond": cond } mutableCopy]];
        }
    }
    if (runs.count == 0) {
        return nil;
    }

    if (runs.count == 1) {
        return [NSString stringWithFormat:@"未来%lu小时持续%@",
                (unsigned long)segments.count, runs[0][@"cond"]];
    }

    NSMutableString *result = [NSMutableString string];
    NSMutableDictionary *first = runs[0];
    [result appendFormat:@"%@-%@%@", first[@"start"], first[@"end"], first[@"cond"]];

    for (NSUInteger i = 1; i < runs.count; i++) {
        NSMutableDictionary *run = runs[i];
        if (i == runs.count - 1 && runs.count == 2) {
            [result appendFormat:@"，%@预计有%@", run[@"start"], run[@"cond"]];
        } else {
            [result appendFormat:@"，%@转%@", run[@"start"], run[@"cond"]];
        }
    }
    return result;
}

#pragma mark - 系统天气解析

/// WATodayModel.forecastModel → 快照
static DIWeatherSnapshot *DIParseAppleForecast(id forecastModel)
{
    if (!forecastModel) {
        return nil;
    }
    id current = nil;
    if ([forecastModel respondsToSelector:NSSelectorFromString(@"currentConditions")]) {
        current = ((id (*)(id, SEL))objc_msgSend)(forecastModel,
                                                  NSSelectorFromString(@"currentConditions"));
    }

    DIWeatherSnapshot *snapshot = [[DIWeatherSnapshot alloc] init];

    if (current) {
        double rawTemp = NAN;
        BOOL hasTemp = DINumericProperty(current, @"temperature", &rawTemp, 0);
        if (hasTemp) {
            double celsius = 0.0;
            if (DIDegreesCelsius(rawTemp, &celsius)) {
                snapshot.currentTempText = DITemperatureText(celsius);
            }
        }
        if ([current respondsToSelector:NSSelectorFromString(@"conditionCode")]) {
            NSInteger code = ((NSInteger (*)(id, SEL))objc_msgSend)(current,
                                                                   NSSelectorFromString(@"conditionCode"));
            snapshot.conditionText = DIAppleConditionText(code);
            snapshot.conditionIcon = DIConditionImage(DIAppleConditionSymbol(code), 20.0);
        }
        DIWeatherLog(@"系统天气 | current=%@ 原始温度=%.2f 结果=%@ 天气=%@",
                     NSStringFromClass([current class]), rawTemp,
                     snapshot.currentTempText ?: @"(空)",
                     snapshot.conditionText ?: @"(空)");
    }

    // —— 未来几天
    id daily = nil;
    for (NSString *name in @[ @"dailyForecasts", @"dailyForecast", @"forecasts", @"daily" ]) {
        if ([forecastModel respondsToSelector:NSSelectorFromString(name)]) {
            daily = ((id (*)(id, SEL))objc_msgSend)(forecastModel, NSSelectorFromString(name));
            if (daily) {
                break;
            }
        }
    }
    id days = nil;
    if (DIIsArray(daily)) {
        // 有的系统版本 dailyForecasts 本身就是数组，没有再包一层 dayForecasts
        days = daily;
    } else {
        for (NSString *name in @[ @"dayForecasts", @"forecasts", @"days", @"dailyForecasts" ]) {
            if ([daily respondsToSelector:NSSelectorFromString(name)]) {
                days = ((id (*)(id, SEL))objc_msgSend)(daily, NSSelectorFromString(name));
                if (days) {
                    break;
                }
            }
        }
    }
    DIWeatherLog(@"系统天气 | forecast=%@ daily=%@ days=%@ 条数=%lu",
                 NSStringFromClass([forecastModel class]),
                 daily ? NSStringFromClass([daily class]) : @"nil",
                 days ? NSStringFromClass([days class]) : @"nil",
                 (unsigned long)(DIIsArray(days) ? [(NSArray *)days count] : 0));
    static BOOL dumpedDayMethods = NO;
    if (!dumpedDayMethods && DIIsArray(days) && [(NSArray *)days count] > 0) {
        dumpedDayMethods = YES;
        id firstDay = [(NSArray *)days firstObject];
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList([firstDay class], &methodCount);
        NSMutableString *signature = [NSMutableString string];
        for (unsigned int i = 0; i < methodCount && i < 150; i++) {
            [signature appendFormat:@"%s ", sel_getName(method_getName(methods[i]))];
        }
        free(methods);
        DIWeatherLog(@"系统天气 | 每日条目=%@ 方法=[%@]",
                     NSStringFromClass([firstDay class]), signature);
    }
    if (DIIsArray(days)) {
        NSMutableArray<DIDailyForecast *> *forecasts = [NSMutableArray arrayWithCapacity:3];
        for (id day in days) {
            if (forecasts.count >= 3) {
                break;
            }
            if ([day respondsToSelector:NSSelectorFromString(@"isYesterday")]) {
                BOOL yesterday = ((BOOL (*)(id, SEL))objc_msgSend)(day,
                                                                   NSSelectorFromString(@"isYesterday"));
                if (yesterday) {
                    continue;
                }
            }
            DIDailyForecast *forecast = [[DIDailyForecast alloc] init];
            if ([day respondsToSelector:NSSelectorFromString(@"dayOfWeek")]) {
                id weekday = ((id (*)(id, SEL))objc_msgSend)(day,
                                                             NSSelectorFromString(@"dayOfWeek"));
                if (DIIsString(weekday)) {
                    forecast.weekday = weekday;
                }
            }
            double high = 0.0;
            double low = 0.0;
            double rawHigh = NAN;
            double rawLow = NAN;
            BOOL hasHigh = NO;
            BOOL hasLow = NO;
            for (NSString *name in @[ @"high", @"highTemperature", @"maxTemperature",
                                       @"temperatureHigh", @"highDegrees" ]) {
                if (DINumericProperty(day, name, &rawHigh, 0)) {
                    hasHigh = YES;
                    break;
                }
            }
            for (NSString *name in @[ @"low", @"lowTemperature", @"minTemperature",
                                       @"temperatureLow", @"lowDegrees" ]) {
                if (DINumericProperty(day, name, &rawLow, 0)) {
                    hasLow = YES;
                    break;
                }
            }
            double celsius = 0.0;
            if (hasHigh && DIDegreesCelsius(rawHigh, &celsius)) {
                high = celsius;
            } else {
                hasHigh = NO;
            }
            if (hasLow && DIDegreesCelsius(rawLow, &celsius)) {
                low = celsius;
            } else {
                hasLow = NO;
            }
            forecast.highValue = high;
            forecast.lowValue = low;
            forecast.highText = hasHigh ? (DITemperatureText(high) ?: @"--") : @"--";
            forecast.lowText = hasLow ? (DITemperatureText(low) ?: @"--") : @"--";
            if (hasHigh && hasLow && forecasts.count == 0) {
                snapshot.highLowText = [NSString stringWithFormat:@"%@-%@",
                                        forecast.highText, forecast.lowText];
            }
            if ([day respondsToSelector:NSSelectorFromString(@"icon")]) {
                id icon = ((id (*)(id, SEL))objc_msgSend)(day, NSSelectorFromString(@"icon"));
                if ([icon isKindOfClass:[UIImage class]]) {
                    forecast.icon = icon;
                }
            }
            [forecasts addObject:forecast];
        }
        if (forecasts.count > 0) {
            snapshot.dailyForecasts = [forecasts copy];
        }
    }

    // —— 空气质量
    if ([forecastModel respondsToSelector:NSSelectorFromString(@"airQualityConditions")]) {
        id air = ((id (*)(id, SEL))objc_msgSend)(forecastModel,
                                                 NSSelectorFromString(@"airQualityConditions"));
        if (air) {
            long long index = 0;
            NSString *category = nil;
            if ([air respondsToSelector:NSSelectorFromString(@"localizedAirQualityIndex")]) {
                index = ((long long (*)(id, SEL))objc_msgSend)(air,
                                                               NSSelectorFromString(@"localizedAirQualityIndex"));
            }
            if (index == 0 && [air respondsToSelector:NSSelectorFromString(@"airQualityIndex")]) {
                index = ((long long (*)(id, SEL))objc_msgSend)(air,
                                                               NSSelectorFromString(@"airQualityIndex"));
            }
            if ([air respondsToSelector:NSSelectorFromString(@"localizedAirQualityCategory")]) {
                id value = ((id (*)(id, SEL))objc_msgSend)(air,
                                                           NSSelectorFromString(@"localizedAirQualityCategory"));
                if (DIIsString(value)) {
                    category = value;
                }
            }
            if (index > 0) {
                snapshot.aqiText = category.length != 0
                    ? [NSString stringWithFormat:@"%@ %lld", category, index]
                    : [NSString stringWithFormat:@"AQI %lld", index];
                snapshot.aqiColor = DIAQIColor(index);
            } else if (category.length != 0) {
                snapshot.aqiText = category;
            }
        }
    }

    if (snapshot.currentTempText.length != 0
        || snapshot.conditionText.length != 0
        || snapshot.highLowText.length != 0) {
        snapshot.hasData = YES;
    }
    if (!snapshot.hasData) {
        return nil;
    }
    snapshot.updatedAt = [NSDate date];
    return snapshot;
}

/// Apple 天气 conditionCode → 文案（Weather.framework 的编号约定）
NSString *DIAppleConditionText(NSInteger code)
{
    switch (code) {
        case 0: case 1:  return @"龙卷风";
        case 2:          return @"热带风暴";
        case 3:          return @"飓风";
        case 4: case 5:  return @"雷阵雨";
        case 6: case 7:  return @"雨夹雪";
        case 8: case 9:  return @"冻雨";
        case 10: case 11: return @"小雨";
        case 12: case 13: return @"中雨";
        case 14:         return @"大雨";
        case 15:         return @"雪";
        case 16:         return @"雪";
        case 17:         return @"冰雹";
        case 18:         return @"雨夹雪";
        case 19:         return @"浮尘";
        case 20:         return @"雾";
        case 21:         return @"霾";
        case 22:         return @"烟";
        case 23:         return @"大风";
        case 24:         return @"大风";
        case 25:         return @"严寒";
        case 26:         return @"多云";
        case 27:         return @"多云";
        case 28:         return @"多云";
        case 29:         return @"多云";
        case 30:         return @"多云";
        case 31:         return @"晴";
        case 32:         return @"晴";
        case 33:         return @"晴";
        case 34:         return @"晴";
        case 35:         return @"晴";
        case 36:         return @"炎热";
        case 37:         return @"雷阵雨";
        case 38:         return @"雷阵雨";
        case 39:         return @"雷阵雨";
        case 40:         return @"雨";
        case 41:         return @"雪";
        case 42:         return @"雪";
        case 43:         return @"雪";
        case 44:         return @"多云";
        case 45:         return @"雨";
        case 46:         return @"雪";
        case 47:         return @"雨";
        default:         return nil;
    }
}

/// Apple 天气 conditionCode → SF Symbol
NSString *DIAppleConditionSymbol(NSInteger code)
{
    switch (code) {
        case 0: case 1: case 2: case 3:
            return @"tornado";
        case 4: case 37: case 38: case 39:
            return @"cloud.sun.bolt.fill";
        case 5: case 14: case 40:
            return @"cloud.heavyrain.fill";
        case 6: case 18:
            return @"cloud.sleet.fill";
        case 7: case 8: case 9:
            return @"cloud.sleet.fill";
        case 10: case 11:
            return @"cloud.drizzle.fill";
        case 12: case 13:
            return @"cloud.rain.fill";
        case 15: case 16: case 41: case 42: case 43: case 46:
            return @"cloud.snow.fill";
        case 17:
            return @"cloud.hail.fill";
        case 19:
            return @"sun.dust.fill";
        case 20: case 21:
            return @"cloud.fog.fill";
        case 22:
            return @"smoke.fill";
        case 23: case 24:
            return @"wind";
        case 25:
            return @"thermometer.snowflake";
        case 26: case 27: case 28: case 29: case 30:
            return @"cloud.fill";
        case 31: case 32: case 33: case 34: case 35:
            return @"sun.max.fill";
        case 36:
            return @"sun.max.fill";
        case 44:
            return @"cloud.sun.fill";
        case 45: case 47:
            return @"cloud.rain.fill";
        default:
            return nil;
    }
}

#pragma mark -

@implementation DIWeatherProvider

@synthesize networkReachable = _networkReachable, refreshTimer = _refreshTimer, cityCoordCache = _cityCoordCache, weatherSource = _weatherSource, currentCityID = _currentCityID, fetchGeneration = _fetchGeneration, latestSnapshot = _latestSnapshot, lockedOrBlanked = _lockedOrBlanked, activeCaiyunTask = _activeCaiyunTask, lastConfiguredCityKey = _lastConfiguredCityKey, refreshMode = _refreshMode, cityModel = _cityModel, retryAttempt = _retryAttempt, geocoder = _geocoder, deferredGeneration = _deferredGeneration, caiyunSession = _caiyunSession, geocodeInFlight = _geocodeInFlight, lastConfiguredToken = _lastConfiguredToken, fetchInFlight = _fetchInFlight, enabled = _enabled, onUpdate = _onUpdate, lastAttemptDate = _lastAttemptDate, cityCoordCacheLoaded = _cityCoordCacheLoaded, bubbleVisible = _bubbleVisible, lastSuccessDate = _lastSuccessDate, lastStatusText = _lastStatusText, refreshInterval = _refreshInterval;

#pragma mark - 单例 / 生命周期

+ (id)sharedProvider
{
    static DIWeatherProvider *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[DIWeatherProvider alloc] init];
    });
    return shared;
}

- (id)init
{
    self = [super init];
    if (self) {
        _refreshInterval = 900.0;
        _networkReachable = NO;
        _refreshMode = 0;
        _weatherSource = 0;
    }
    return self;
}

- (void)dealloc
{
    [self stopTimer];
    [self cancelActiveHTTPFetch];
    [_caiyunSession invalidateAndCancel];
}

#pragma mark - 会话

- (id)ensureCaiyunSession
{
    if (!_caiyunSession) {
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 12.0;
        config.timeoutIntervalForResource = 15.0;
        config.waitsForConnectivity = NO;
        config.HTTPMaximumConnectionsPerHost = 1;
        config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        config.URLCache = nil;
        _caiyunSession = [NSURLSession sessionWithConfiguration:config];
    }
    return _caiyunSession;
}

- (void)cancelActiveHTTPFetch
{
    if (_activeCaiyunTask) {
        [_activeCaiyunTask cancel];
        _activeCaiyunTask = nil;
    }
}

#pragma mark - 网络

static SCNetworkReachabilityRef gDIReachability = NULL;

- (BOOL)networkUsableNow
{
    if (!gDIReachability) {
        return YES;
    }
    SCNetworkReachabilityFlags flags = 0;
    if (!SCNetworkReachabilityGetFlags(gDIReachability, &flags)) {
        return NO;
    }
    return (flags & kSCNetworkReachabilityFlagsReachable) == kSCNetworkReachabilityFlagsReachable
        && (flags & kSCNetworkReachabilityFlagsConnectionRequired) == 0;
}

- (void)handleNetworkReachable:(BOOL)reachable
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleNetworkReachable:reachable];
        });
        return;
    }
    if (self.networkReachable == reachable) {
        return;
    }

    self.networkReachable = reachable;
    [self cancelPendingRefresh];
    self.retryAttempt = 0;

    if (!reachable) {
        if (_activeCaiyunTask) {
            self.fetchGeneration = self.fetchGeneration + 1;
            self.fetchInFlight = NO;
            [self cancelActiveHTTPFetch];
        }
        [self stopTimer];
        DIWeatherLog(@"网络不可用 | 已停止定时器与重试");
        if (!self.lockedOrBlanked && !self.latestSnapshot) {
            [self publishStatusText:(self.refreshMode == 1
                ? @"当前无网络，联网后请重新打开气泡刷新"
                : @"等待网络，联网后自动刷新")];
        }
        return;
    }

    [self updateTimerLifecycle];
    if (self.refreshMode == 1) {
        DIWeatherLog(@"网络已恢复 | 打开刷新模式，等待下次打开气泡");
        return;
    }
    if (self.lockedOrBlanked) {
        return;
    }
    DIWeatherLog(@"网络已恢复 | 3 秒后刷新");
    [self scheduleRefreshAfter:3.0 reason:@"网络恢复"];
}

static void DIReachabilityCallback(SCNetworkReachabilityRef target, SCNetworkReachabilityFlags flags, void *info)
{
    BOOL reachable = (flags & kSCNetworkReachabilityFlagsReachable) == kSCNetworkReachabilityFlagsReachable
                  && (flags & kSCNetworkReachabilityFlagsConnectionRequired) == 0;
    [[DIWeatherProvider sharedProvider] handleNetworkReachable:reachable];
}

- (void)startNetworkMonitoring
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        struct sockaddr_in address;
        memset(&address, 0, sizeof(address));
        address.sin_len = sizeof(address);
        address.sin_family = AF_INET;
        address.sin_addr.s_addr = htonl(INADDR_ANY);

        gDIReachability = SCNetworkReachabilityCreateWithAddress(kCFAllocatorDefault,
                                                                 (const struct sockaddr *)&address);
        if (!gDIReachability) {
            return;
        }
        SCNetworkReachabilityFlags flags = 0;
        if (SCNetworkReachabilityGetFlags(gDIReachability, &flags)) {
            self.networkReachable = (flags & kSCNetworkReachabilityFlagsReachable) == kSCNetworkReachabilityFlagsReachable
                                 && (flags & kSCNetworkReachabilityFlagsConnectionRequired) == 0;
        }
        SCNetworkReachabilitySetCallback(gDIReachability, DIReachabilityCallback, NULL);
        SCNetworkReachabilitySetDispatchQueue(gDIReachability,
                                              dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0));
    });
}

#pragma mark - 发布

- (void)publishStatusText:(NSString *)text
{
    if ([self.lastStatusText isEqualToString:text]) {
        return;
    }
    self.lastStatusText = text;

    DIWeatherSnapshot *snapshot = [[DIWeatherSnapshot alloc] init];
    snapshot.hasData = NO;
    snapshot.statusText = text;

    void (^callback)(DIWeatherSnapshot *) = self.onUpdate;
    if (callback) {
        callback(snapshot);
    }
}

- (void)publishSnapshot:(DIWeatherSnapshot *)snapshot markSuccess:(BOOL)success
{
    if (!snapshot) {
        return;
    }
    self.latestSnapshot = snapshot;
    self.lastStatusText = nil;
    if (success) {
        self.lastSuccessDate = [NSDate date];
    }
    void (^callback)(DIWeatherSnapshot *) = self.onUpdate;
    if (callback) {
        callback(snapshot);
    }
}

#pragma mark - 延时刷新

- (void)cancelPendingRefresh
{
    self.deferredGeneration = self.deferredGeneration + 1;
}

- (void)scheduleRefreshAfter:(double)delay reason:(NSString *)reason
{
    [self cancelPendingRefresh];
    unsigned long long generation = self.deferredGeneration;
    __weak typeof(self) weakSelf = self;

    int64_t nanoseconds = (int64_t)((delay > 0.0 ? delay : 0.0) * NSEC_PER_SEC);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, nanoseconds), dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (strongSelf.deferredGeneration != generation) {
            return;
        }
        [strongSelf refreshIfNeededWithReason:reason force:YES];
    });
}

#pragma mark - 失败处理

- (void)handleRefreshFailure
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleRefreshFailure];
        });
        return;
    }

    static const double kRetryDelays[] = { 5.0, 20.0, 60.0 };

    BOOL reachable = [self networkUsableNow];
    self.networkReachable = reachable;

    if (!reachable) {
        self.retryAttempt = 0;
        [self cancelPendingRefresh];
        [self stopTimer];
        DIWeatherLog(@"重试取消 | 网络不可用");
        if (!self.lockedOrBlanked && !self.latestSnapshot) {
            [self publishStatusText:(self.refreshMode == 1
                ? @"当前无网络，联网后请重新打开气泡刷新"
                : @"等待网络，联网后自动刷新")];
        }
        return;
    }

    if (!self.enabled || self.lockedOrBlanked) {
        self.retryAttempt = 0;
        return;
    }
    if (self.refreshMode == 1 && !self.bubbleVisible) {
        self.retryAttempt = 0;
        [self cancelPendingRefresh];
        return;
    }

    if (self.retryAttempt < 3) {
        double delay = kRetryDelays[self.retryAttempt];
        self.retryAttempt = self.retryAttempt + 1;
        DIWeatherLog(@"计划重试 | 第%lu次 | 延迟=%.0f 秒",
                     (unsigned long)self.retryAttempt, delay);
        [self scheduleRefreshAfter:delay reason:@"失败重试"];
        return;
    }

    DIWeatherLog(@"重试结束 | 等待下次触发");
    if (!self.latestSnapshot) {
        [self publishStatusText:(self.refreshMode == 1
            ? @"天气更新失败，下次打开气泡将重试"
            : @"天气更新失败，下次刷新将重试")];
    }
}

#pragma mark - 定时器

- (void)updateTimerLifecycle
{
    if (self.enabled
        && self.refreshMode == 0
        && !self.lockedOrBlanked
        && [self networkUsableNow]) {
        if (self.refreshTimer) {
            return;
        }
        [self startTimerWithInterval:self.refreshInterval];
        return;
    }
    [self stopTimer];
}

- (void)restartTimerIfAllowed
{
    if (self.enabled
        && self.refreshMode == 0
        && !self.lockedOrBlanked
        && [self networkUsableNow]) {
        [self startTimerWithInterval:self.refreshInterval];
        return;
    }
    [self stopTimer];
}

- (void)stopTimer
{
    if (_refreshTimer) {
        dispatch_source_cancel(_refreshTimer);
        _refreshTimer = nil;
        DIWeatherLog(@"定时器已停止");
    }
}

- (void)startTimerWithInterval:(double)interval
{
    [self stopTimer];

    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                                     dispatch_get_main_queue());
    if (!timer) {
        return;
    }
    uint64_t intervalNanos = (uint64_t)(interval * (double)NSEC_PER_SEC);
    double leewaySeconds = interval * 0.1;
    if (leewaySeconds > 60.0) {
        leewaySeconds = 60.0;
    }
    dispatch_source_set_timer(timer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)intervalNanos),
                              intervalNanos,
                              (uint64_t)(leewaySeconds * (double)NSEC_PER_SEC));

    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(timer, ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf refreshIfNeededWithReason:@"定时器"];
    });

    _refreshTimer = timer;
    dispatch_resume(timer);

    DIWeatherLog(@"定时器启动 | 间隔=%.0f 秒", interval);
}

#pragma mark - 取数入口

- (void)refreshWithLocation:(CLLocation *)location
               locationName:(NSString *)locationName
                     cityID:(NSString *)cityID
{
    if (self.weatherSource == 1) {
        [self refreshCaiyunWithLocation:location locationName:locationName cityID:cityID];
    } else {
        [self refreshAppleWithLocation:location locationName:locationName cityID:cityID];
    }
}

#pragma mark - 彩云

- (void)refreshCaiyunWithLocation:(CLLocation *)location
                     locationName:(NSString *)locationName
                           cityID:(NSString *)cityID
{
    self.lastAttemptDate = [NSDate date];

    if (!location || !CLLocationCoordinate2DIsValid(location.coordinate)) {
        DIWeatherLog(@"[彩云] 请求未发出 | 坐标无效");
        [self handleRefreshFailure];
        return;
    }

    NSString *token = DICaiyunToken();
    NSMutableCharacterSet *allowed = [[NSCharacterSet URLPathAllowedCharacterSet] mutableCopy];
    [allowed removeCharactersInString:@"/?#"];
    NSString *encodedToken = [token stringByAddingPercentEncodingWithAllowedCharacters:allowed];
    if (encodedToken.length == 0) {
        DIWeatherLog(@"[彩云] 请求未发出 | 未配置 Token");
        self.retryAttempt = 0;
        [self cancelPendingRefresh];
        [self publishStatusText:@"请在设置中填写彩云天气 Token"];
        return;
    }

    NSString *urlText = [NSString stringWithFormat:
        @"https://api.caiyunapp.com/v2.6/%@/%.6f,%.6f/weather?dailysteps=4&hourlysteps=24&unit=metric:v2",
        encodedToken, location.coordinate.latitude, location.coordinate.longitude];
    NSURL *url = [NSURL URLWithString:urlText];
    if (!url) {
        DIWeatherLog(@"[彩云] 请求未发出 | URL 构造失败");
        [self handleRefreshFailure];
        return;
    }

    [self cancelActiveHTTPFetch];
    self.fetchGeneration = self.fetchGeneration + 1;
    unsigned long long generation = self.fetchGeneration;
    self.fetchInFlight = YES;

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
                                                          cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                      timeoutInterval:12.0];
    request.HTTPMethod = @"GET";
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[self ensureCaiyunSession] dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf handleCaiyunResponse:response
                                          data:data
                                         error:error
                                    generation:generation
                                        cityID:cityID];
            });
        }];
    _activeCaiyunTask = task;
    [task resume];
}

- (void)handleCaiyunResponse:(NSURLResponse *)response
                        data:(NSData *)data
                       error:(NSError *)error
                  generation:(unsigned long long)generation
                      cityID:(NSString *)cityID
{
    if (self.fetchGeneration != generation) {
        return;
    }
    self.fetchInFlight = NO;
    _activeCaiyunTask = nil;

    NSInteger statusCode = 0;
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        statusCode = [(NSHTTPURLResponse *)response statusCode];
    }

    if (error) {
        if (error.code == NSURLErrorCancelled) {
            return;
        }
        DIWeatherLog(@"[彩云] 返回失败 | HTTP=%ld error=%@", (long)statusCode,
                     error.localizedDescription);
        [self handleRefreshFailure];
        return;
    }

    NSError *jsonError = nil;
    id root = data.length > 0
        ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError]
        : nil;
    NSString *apiError = nil;
    if (DIIsDictionary(root)) {
        id value = DIDictGet(root, @"error");
        if (DIIsString(value)) {
            apiError = value;
        }
    }
    NSString *lowerError = apiError.lowercaseString ?: @"";

    // Token 无效 / 未授权 / 过期
    if (statusCode == 401 || statusCode == 403
        || [lowerError containsString:@"token"]
        || [lowerError containsString:@"unauthorized"]
        || [lowerError containsString:@"invalid"]
        || [lowerError containsString:@"expired"]) {
        DIWeatherLog(@"[彩云] Token 异常 | HTTP=%ld error=%@", (long)statusCode, apiError ?: @"");
        self.retryAttempt = 0;
        [self cancelPendingRefresh];
        [self publishStatusText:@"彩云天气 Token 无效，请在设置中检查"];
        return;
    }

    // 频率受限
    if (statusCode == 429
        || [lowerError containsString:@"rate limit"]
        || [lowerError containsString:@"rate_limit"]
        || [lowerError containsString:@"quota"]
        || [lowerError containsString:@"limit"]) {
        DIWeatherLog(@"[彩云] 频率受限 | HTTP=%ld error=%@", (long)statusCode, apiError ?: @"");
        self.retryAttempt = 0;
        [self cancelPendingRefresh];
        if (!self.latestSnapshot) {
            [self publishStatusText:@"彩云天气请求过于频繁，请稍后再试"];
        }
        return;
    }

    DIWeatherSnapshot *snapshot = nil;
    if (statusCode >= 200 && statusCode < 300) {
        snapshot = DIParseCaiyunResponse(data);
    }

    if (!snapshot) {
        DIWeatherLog(@"[彩云] 解析失败 | HTTP=%ld apiError=%@ jsonErr=%@",
                     (long)statusCode, apiError ?: @"", jsonError.localizedDescription ?: @"");
        [self handleRefreshFailure];
        return;
    }

    self.currentCityID = cityID;
    self.retryAttempt = 0;
    [self cancelPendingRefresh];
    [self publishSnapshot:snapshot markSuccess:YES];

    DIWeatherLog(@"[彩云] 返回成功 | 温度=%@ 天气=%@ 高低温=%@ 空气=%@ 预报=%lu天",
                 snapshot.currentTempText ?: @"-",
                 snapshot.conditionText ?: @"-",
                 snapshot.highLowText ?: @"-",
                 snapshot.aqiText ?: @"-",
                 (unsigned long)snapshot.dailyForecasts.count);

    [self restartTimerIfAllowed];
}

#pragma mark - 系统天气

- (void)refreshAppleWithLocation:(CLLocation *)location
                    locationName:(NSString *)locationName
                          cityID:(NSString *)cityID
{
    self.lastAttemptDate = [NSDate date];

    Class locationClass = NSClassFromString(@"WFLocation");
    Class modelClass = NSClassFromString(@"WATodayModel");
    if (!location || !locationClass || !modelClass) {
        DIWeatherLog(@"请求未发出 | 天气框架不可用");
        [self handleRefreshFailure];
        return;
    }

    id weatherLocation = [[locationClass alloc] init];
    SEL setGeo = NSSelectorFromString(@"setGeoLocation:");
    if (![weatherLocation respondsToSelector:setGeo]) {
        DIWeatherLog(@"请求未发出 | WFLocation 接口不可用");
        [self handleRefreshFailure];
        return;
    }
    ((void (*)(id, SEL, id))objc_msgSend)(weatherLocation, setGeo, location);

    SEL setCityName = NSSelectorFromString(@"setWeatherLocationName:");
    if (DIIsString(locationName) && locationName.length != 0
        && [weatherLocation respondsToSelector:setCityName]) {
        ((void (*)(id, SEL, id))objc_msgSend)(weatherLocation, setCityName, locationName);
    }

    SEL modelWithLocation = NSSelectorFromString(@"modelWithLocation:");
    SEL executeUpdate = NSSelectorFromString(@"executeModelUpdateWithCompletion:");
    if (![modelClass respondsToSelector:modelWithLocation]
        || ![modelClass instancesRespondToSelector:executeUpdate]) {
        DIWeatherLog(@"请求未发出 | WATodayModel 接口不可用");
        [self handleRefreshFailure];
        return;
    }

    id model = ((id (*)(id, SEL, id))objc_msgSend)(modelClass, modelWithLocation, weatherLocation);
    if (!model) {
        DIWeatherLog(@"请求未发出 | 模型创建失败");
        [self handleRefreshFailure];
        return;
    }

    self.cityModel = model;
    self.fetchGeneration = self.fetchGeneration + 1;
    unsigned long long generation = self.fetchGeneration;
    self.fetchInFlight = YES;

    __weak typeof(self) weakSelf = self;
    void (^completion)(BOOL, NSError *) = ^(BOOL success, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf handleAppleModel:model
                               success:success
                                 error:error
                            generation:generation
                                cityID:cityID];
        });
    };
    void (^copied)(BOOL, NSError *) = [completion copy];
    ((void (*)(id, SEL, id))objc_msgSend)(model, executeUpdate, copied);
}

- (void)handleAppleModel:(id)model
                 success:(BOOL)success
                   error:(NSError *)error
              generation:(unsigned long long)generation
                  cityID:(NSString *)cityID
{
    if (self.fetchGeneration != generation) {
        return;
    }
    self.fetchInFlight = NO;

    id forecastModel = nil;
    if (model && [model respondsToSelector:NSSelectorFromString(@"forecastModel")]) {
        forecastModel = ((id (*)(id, SEL))objc_msgSend)(model,
                                                        NSSelectorFromString(@"forecastModel"));
    }

    DIWeatherSnapshot *snapshot = DIParseAppleForecast(forecastModel);
    if (!snapshot) {
        DIWeatherLog(@"返回失败 | success=%d error=%@", success ? 1 : 0,
                     error.localizedDescription ?: @"");
        [self handleRefreshFailure];
        return;
    }

    self.currentCityID = cityID;
    self.retryAttempt = 0;
    [self cancelPendingRefresh];
    [self publishSnapshot:snapshot markSuccess:YES];

    DIWeatherLog(@"返回成功 | 温度=%@ 天气=%@ 高低温=%@ 空气=%@",
                 snapshot.currentTempText ?: @"-",
                 snapshot.conditionText ?: @"-",
                 snapshot.highLowText ?: @"-",
                 snapshot.aqiText ?: @"-");

    [self restartTimerIfAllowed];
}

#pragma mark - 城市坐标缓存

- (void)loadCityCoordCacheIfNeeded
{
    if (self.cityCoordCacheLoaded) {
        return;
    }
    self.cityCoordCacheLoaded = YES;

    NSData *data = [NSData dataWithContentsOfFile:kDICityCachePath];
    if (data.length != 0) {
        id plist = [NSPropertyListSerialization propertyListWithData:data
                                                            options:NSPropertyListImmutable
                                                             format:NULL
                                                              error:NULL];
        if (DIIsDictionary(plist)) {
            self.cityCoordCache = [plist mutableCopy];
            return;
        }
    }
    self.cityCoordCache = [NSMutableDictionary dictionary];
}

- (BOOL)cachedCoordinateForCity:(NSString *)city latitude:(double *)latitude longitude:(double *)longitude
{
    if (city.length == 0) {
        return NO;
    }
    [self loadCityCoordCacheIfNeeded];

    id entry = self.cityCoordCache[city];
    if (!DIIsDictionary(entry)) {
        return NO;
    }
    id latValue = DIDictGet(entry, @"lat");
    id lonValue = DIDictGet(entry, @"lon");
    if (![latValue respondsToSelector:@selector(doubleValue)]
        || ![lonValue respondsToSelector:@selector(doubleValue)]) {
        return NO;
    }
    double lat = [latValue doubleValue];
    double lon = [lonValue doubleValue];
    if (!isfinite(lat) || !isfinite(lon)) {
        return NO;
    }
    if (lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) {
        return NO;
    }
    if (lat == 0.0 && lon == 0.0) {
        return NO;
    }
    if (latitude)  *latitude = lat;
    if (longitude) *longitude = lon;
    return YES;
}

- (void)storeCachedCoordinateForCity:(NSString *)city latitude:(double)latitude longitude:(double)longitude
{
    if (city.length == 0) {
        return;
    }
    [self loadCityCoordCacheIfNeeded];

    self.cityCoordCache[city] = @{ @"lat": @(latitude), @"lon": @(longitude) };

    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:[kDICityCachePath stringByDeletingLastPathComponent]
  withIntermediateDirectories:YES
                   attributes:@{ NSFileProtectionKey: NSFileProtectionCompleteUntilFirstUserAuthentication }
                        error:NULL];

    NSData *data = [NSPropertyListSerialization dataWithPropertyList:self.cityCoordCache
                                                             format:NSPropertyListBinaryFormat_v1_0
                                                            options:0
                                                              error:NULL];
    if (data) {
        [data writeToFile:kDICityCachePath options:NSDataWritingAtomic error:NULL];
    }
}

#pragma mark - 地理编码

- (void)geocodeAndRefreshCity:(NSString *)city reason:(NSString *)reason
{
    if (!_geocoder) {
        _geocoder = [[CLGeocoder alloc] init];
    } else if (_geocoder.isGeocoding) {
        [_geocoder cancelGeocode];
    }

    self.fetchGeneration = self.fetchGeneration + 1;
    unsigned long long generation = self.fetchGeneration;
    self.geocodeInFlight = YES;
    self.lastAttemptDate = [NSDate date];

    DIWeatherLog(@"地理编码 | 城市=%@ | 原因=%@", city, reason);

    __weak typeof(self) weakSelf = self;
    [_geocoder geocodeAddressString:city
                             inRegion:nil
                     preferredLocale:[NSLocale localeWithLocaleIdentifier:@"zh_CN"]
                  completionHandler:^(NSArray<CLPlacemark *> *placemarks, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf handleGeocodeResult:placemarks
                                    error:error
                                     city:city
                               generation:generation];
        });
    }];
}

- (void)handleGeocodeResult:(NSArray<CLPlacemark *> *)placemarks
                      error:(NSError *)error
                       city:(NSString *)city
                 generation:(unsigned long long)generation
{
    if (self.fetchGeneration != generation) {
        return;
    }
    self.geocodeInFlight = NO;

    CLLocation *location = placemarks.firstObject.location;
    if (!location || !CLLocationCoordinate2DIsValid(location.coordinate)) {
        DIWeatherLog(@"地理编码失败 | 城市=%@ | error=%@", city, error.localizedDescription ?: @"");
        [self publishStatusText:@"未找到该城市，请在设置中搜索选择或输入 纬度,经度"];
        return;
    }

    CLLocationCoordinate2D coordinate = location.coordinate;
    [self storeCachedCoordinateForCity:city
                              latitude:coordinate.latitude
                             longitude:coordinate.longitude];

    NSString *sourceName = (self.weatherSource == 1) ? @"caiyun" : @"apple";
    NSString *cityID = [NSString stringWithFormat:@"%@:%@@%.4f,%.4f",
                        sourceName, city, coordinate.latitude, coordinate.longitude];

    DIWeatherLog(@"地理编码成功 | 城市=%@ | 坐标=%.4f,%.4f",
                 city, coordinate.latitude, coordinate.longitude);

    [self refreshWithLocation:location locationName:city cityID:cityID];
}

#pragma mark - 刷新判定

- (void)refreshIfNeededWithReason:(NSString *)reason
{
    [self refreshIfNeededWithReason:reason force:NO];
}

- (void)refreshIfNeededWithReason:(NSString *)reason force:(BOOL)force
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshIfNeededWithReason:reason force:force];
        });
        return;
    }

    if (!self.enabled) {
        return;
    }

    long long mode = self.refreshMode;
    BOOL reasonIsOpen = [reason isEqualToString:@"打开气泡"];

    if (mode == 1) {
        // 打开刷新：只认气泡打开 / 失败重试
        if ([reason isEqualToString:@"定时器"]) return;
        if ([reason isEqualToString:@"解锁亮屏"]) return;
        if ([reason isEqualToString:@"网络恢复"]) return;
        if ([reason isEqualToString:@"配置变更"]) return;
        if ([reason isEqualToString:@"失败重试"] && !self.bubbleVisible) {
            [self cancelPendingRefresh];
            return;
        }
    } else if (reasonIsOpen) {
        // 定时刷新：气泡打开不额外拉
        return;
    }

    // —— 解析城市
    double latitude = 0.0;
    double longitude = 0.0;
    NSString *city = DIWeatherCity();
    NSString *sourceLabel = nil;
    BOOL hasCoordinate = NO;

    if (DIWeatherCityCoordinate(city, &latitude, &longitude)) {
        sourceLabel = @"设置选城";
        hasCoordinate = YES;
    } else {
        NSString *ambiguous = nil;
        int lookup = DILookupCity(city, &latitude, &longitude, &ambiguous);
        if (lookup == 2) {
            DIWeatherLog(@"城市解析 | 城市=%@ | 不唯一：%@", city, ambiguous ?: @"未知");
            [self publishStatusText:ambiguous ?: @"城市名不唯一，请在设置中搜索选择"];
            return;
        }
        if (lookup == 0) {
            if ([city containsString:@","] || [city containsString:@"，"]) {
                sourceLabel = @"手动坐标";
            } else {
                sourceLabel = @"静态城市表";
            }
            hasCoordinate = YES;
        } else {
            hasCoordinate = [self cachedCoordinateForCity:city
                                                 latitude:&latitude
                                                longitude:&longitude];
            if (hasCoordinate) {
                sourceLabel = @"本地缓存";
            }
        }
    }

    // —— 城市标识（源 + 城市 + 坐标），用于判断是否换城
    NSString *sourceName = (self.weatherSource == 1) ? @"caiyun" : @"apple";
    NSString *cityID = hasCoordinate
        ? [NSString stringWithFormat:@"%@:%@@%.4f,%.4f", sourceName, city, latitude, longitude]
        : [NSString stringWithFormat:@"%@:%@", sourceName, city];

    BOOL cityChanged = (self.currentCityID == nil)
                    || ![cityID isEqualToString:self.currentCityID];

    self.networkReachable = [self networkUsableNow];

    // —— 无网络
    if (!self.networkReachable) {
        self.retryAttempt = 0;
        [self cancelPendingRefresh];
        [self stopTimer];
        if (self.lockedOrBlanked) {
            return;
        }
        if (!cityChanged && self.latestSnapshot) {
            return;
        }
        NSString *openText;
        NSString *timerText;
        if (cityChanged && self.latestSnapshot) {
            openText = @"已切换城市，联网后重新打开气泡刷新";
            timerText = @"已切换城市，联网后刷新";
        } else {
            openText = @"当前无网络，联网后请重新打开气泡刷新";
            timerText = @"等待网络，联网后自动刷新";
        }
        [self publishStatusText:(mode == 1 ? openText : timerText)];
        return;
    }

    if (self.lockedOrBlanked) {
        [self cancelPendingRefresh];
        return;
    }

    // —— 距上次成功 / 失败的间隔
    NSDate *now = [NSDate date];
    BOOL failedSinceSuccess = NO;
    if (self.lastAttemptDate) {
        if (!self.lastSuccessDate) {
            failedSinceSuccess = YES;
        } else {
            failedSinceSuccess = ([self.lastAttemptDate timeIntervalSinceDate:self.lastSuccessDate] > 0.0);
        }
    }

    if (!reasonIsOpen) {
        if (mode != 1) {
            if (!cityChanged && self.lastSuccessDate) {
                NSTimeInterval age = [now timeIntervalSinceDate:self.lastSuccessDate];
                if (age < self.refreshInterval) {
                    [self cancelPendingRefresh];
                    return;
                }
            }
            if (!force && failedSinceSuccess && self.lastAttemptDate) {
                NSTimeInterval sinceFailure = [now timeIntervalSinceDate:self.lastAttemptDate];
                if (sinceFailure < 60.0) {
                    return;
                }
            }
        }
    } else {
        if (!cityChanged && self.lastSuccessDate) {
            NSTimeInterval age = [now timeIntervalSinceDate:self.lastSuccessDate];
            if (age < 300.0) {
                DIWeatherLog(@"打开气泡 | 缓存命中 | 数据已 %.0f 秒", age);
                [self cancelPendingRefresh];
                return;
            }
        }
        if (failedSinceSuccess && self.lastAttemptDate && !force) {
            NSTimeInterval sinceFailure = [now timeIntervalSinceDate:self.lastAttemptDate];
            if (sinceFailure < 10.0) {
                DIWeatherLog(@"打开气泡 | 距上次失败不足 10 秒，跳过");
                return;
            }
        }
    }

    // —— 正在请求中
    if (self.fetchInFlight || self.geocodeInFlight) {
        if (!force) {
            return;
        }
        self.fetchGeneration = self.fetchGeneration + 1;
        self.fetchInFlight = NO;
        self.geocodeInFlight = NO;
        [self cancelActiveHTTPFetch];
        if (_geocoder.isGeocoding) {
            [_geocoder cancelGeocode];
        }
    }

    [self cancelPendingRefresh];

    if (!hasCoordinate) {
        [self geocodeAndRefreshCity:city reason:reason];
        return;
    }

    CLLocation *location = [[CLLocation alloc] initWithLatitude:latitude longitude:longitude];
    DIWeatherLog(@"请求 | 源=%@ | 城市=%@ (%.4f,%.4f, %@) | 原因=%@",
                 (self.weatherSource == 1 ? @"彩云天气" : @"系统天气"),
                 city, latitude, longitude, sourceLabel ?: @"自动解析", reason);
    [self refreshWithLocation:location locationName:city cityID:cityID];
}

#pragma mark - 气泡可见性

- (void)bubbleDidShow
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self bubbleDidShow];
        });
        return;
    }
    self.bubbleVisible = YES;
    if (self.refreshMode == 1) {
        [self refreshIfNeededWithReason:@"打开气泡" force:NO];
    }
}

- (void)bubbleDidHide
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self bubbleDidHide];
        });
        return;
    }
    self.bubbleVisible = NO;
    if (self.refreshMode == 1) {
        unsigned long long previous = self.retryAttempt;
        self.retryAttempt = 0;
        [self cancelPendingRefresh];
        if (previous != 0) {
            DIWeatherLog(@"重试取消 | 气泡已关闭");
        }
    }
}

#pragma mark - 锁屏 / 息屏

- (void)setLockedOrBlanked:(BOOL)lockedOrBlanked
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setLockedOrBlanked:lockedOrBlanked];
        });
        return;
    }
    if (_lockedOrBlanked == lockedOrBlanked) {
        return;
    }
    _lockedOrBlanked = lockedOrBlanked;

    if (lockedOrBlanked) {
        self.retryAttempt = 0;
        if (_activeCaiyunTask) {
            self.fetchGeneration = self.fetchGeneration + 1;
            self.fetchInFlight = NO;
            [self cancelActiveHTTPFetch];
        }
        [self cancelPendingRefresh];
        [self stopTimer];
        return;
    }
    [self updateTimerLifecycle];
}

#pragma mark - 配置

- (void)configureWithEnabled:(BOOL)enabled
                        mode:(long long)mode
             refreshInterval:(double)refreshInterval
{
    double interval = refreshInterval;
    if (interval < 300.0) interval = 300.0;
    if (interval > 86400.0) interval = 86400.0;

    dispatch_async(dispatch_get_main_queue(), ^{
        long long newMode = (mode == 1) ? 1 : 0;
        BOOL modeChanged = (self.refreshMode != newMode);
        long long newSource = DIWeatherSourceValue() ? 1 : 0;
        BOOL sourceChanged = (self.weatherSource != newSource);
        NSString *token = DICaiyunToken();
        BOOL tokenChanged = ![self.lastConfiguredToken isEqualToString:token];

        double previousInterval = self.refreshInterval;
        BOOL wasEnabled = self.enabled;

        self.enabled = enabled;
        self.refreshMode = newMode;
        self.refreshInterval = interval;
        self.weatherSource = newSource;
        self.lastConfiguredToken = token;

        if (sourceChanged || tokenChanged) {
            self.currentCityID = nil;
            self.retryAttempt = 0;
        }

        // 城市键：设置选城时带坐标
        NSString *city = DIWeatherCity();
        double latitude = 0.0;
        double longitude = 0.0;
        NSString *cityKey;
        if (DIWeatherCityCoordinate(city, &latitude, &longitude)) {
            cityKey = [NSString stringWithFormat:@"%@ (%.4f,%.4f)", city, latitude, longitude];
        } else {
            cityKey = city;
        }
        if (self.lastConfiguredCityKey && ![self.lastConfiguredCityKey isEqualToString:cityKey]) {
            DIWeatherLog(@"切换城市 | %@ -> %@（%@）", self.lastConfiguredCityKey, cityKey,
                         (newSource == 1 ? @"彩云天气" : @"系统天气"));
        }
        self.lastConfiguredCityKey = cityKey;

        DIWeatherLog(@"配置 | enabled=%d source=%@ mode=%@ interval=%.0f city=%@",
                     enabled ? 1 : 0,
                     (newSource == 1 ? @"彩云天气" : @"系统天气"),
                     (newMode == 1 ? @"打开刷新" : @"定时刷新"),
                     interval, cityKey);

        if (!enabled) {
            self.retryAttempt = 0;
            if (_activeCaiyunTask) {
                self.fetchGeneration = self.fetchGeneration + 1;
                self.fetchInFlight = NO;
                [self cancelActiveHTTPFetch];
            }
            [self cancelPendingRefresh];
            [self stopTimer];
            return;
        }

        if (modeChanged) {
            self.retryAttempt = 0;
            self.bubbleVisible = NO;
            [self cancelPendingRefresh];
        }

        if (self.lockedOrBlanked) {
            [self cancelPendingRefresh];
            [self stopTimer];
            return;
        }

        if (self.refreshMode == 1) {
            [self stopTimer];
            if (modeChanged) {
                DIWeatherLog(@"刷新模式 | 打开气泡时刷新，定时器已停止");
            }
            [self refreshIfNeededWithReason:@"配置变更" force:YES];
            return;
        }

        BOOL intervalUnchanged = !modeChanged && wasEnabled && fabs(previousInterval - interval) <= 1.0;
        if (!intervalUnchanged) {
            [self restartTimerIfAllowed];
        } else if (self.refreshTimer) {
            [self updateTimerLifecycle];
        } else {
            [self restartTimerIfAllowed];
        }
        [self refreshIfNeededWithReason:@"配置变更" force:YES];
    });
}

@end
