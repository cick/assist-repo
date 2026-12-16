//
//  DIPrefs.m
//  偏好读取层 —— 对应原二进制 0x6868 ~ 0x7dc8
//

#import "DIPrefs.h"
#import <notify.h>
#import <UIKit/UIKit.h>
#import <unistd.h>
#import <signal.h>
#import <objc/runtime.h>

static NSString *const kDIPrefsDomain = @"com.zhuifeng.dateinfo";
static NSString *const kDINotifyDisabled = @"com.zhuifeng.dateinfo.disabled";
static NSString *const kDINotifyChanged  = @"com.zhuifeng.dateinfo.Changed";
static NSString *const kDINotifyRespring = @"com.zhuifeng.dateinfo.Respring";

#pragma mark - 基础读值

static BOOL DIPrefBool(NSString *key, BOOL defaultValue)
{
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDIPrefsDomain);
    Boolean ok = false;
    Boolean value = CFPreferencesGetAppBooleanValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)kDIPrefsDomain,
                                                    &ok);
    if (!ok) {
        return defaultValue;
    }
    return value ? YES : NO;
}

/// 原实现：CFPreferencesCopyAppValue 后按 NSString 取，去空白，空串当没配
static NSString *DIPrefTrimmedString(NSString *key)
{
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDIPrefsDomain);
    CFPropertyListRef raw = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                      (__bridge CFStringRef)kDIPrefsDomain);
    if (!raw) {
        return @"";
    }
    NSString *result = @"";
    if ([(__bridge id)raw isKindOfClass:[NSString class]]) {
        NSString *trimmed = [(NSString *)(__bridge id)raw
                             stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length > 0) {
            result = trimmed;
        }
    }
    CFRelease(raw);
    return result;
}

/// 取一个「数值或字符串」型枚举键，命中 tokens 之一返回 YES
static BOOL DIPrefEnumMatches(NSString *key, NSArray<NSString *> *tokens)
{
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDIPrefsDomain);
    CFPropertyListRef raw = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                      (__bridge CFStringRef)kDIPrefsDomain);
    if (!raw) {
        return NO;
    }
    BOOL matched = NO;
    id value = (__bridge id)raw;
    if ([value isKindOfClass:[NSNumber class]]) {
        matched = ([(NSNumber *)value integerValue] == 1);
    } else if ([value isKindOfClass:[NSString class]]) {
        NSString *lower = [(NSString *)value lowercaseString];
        for (NSString *token in tokens) {
            if ([lower isEqualToString:token]) {
                matched = YES;
                break;
            }
        }
    }
    CFRelease(raw);
    return matched;
}

#pragma mark - 总开关

static BOOL gDIEnabledCached = YES;
static BOOL gDIEnabledCacheValid = NO;

BOOL DIEnabled(void)
{
    if (gDIEnabledCacheValid) {
        return gDIEnabledCached;
    }
    // 原实现：读 Darwin 通知状态，state==1 才是「已禁用」
    int token = 0;
    BOOL enabled = YES;
    if (notify_register_check(kDINotifyDisabled.UTF8String, &token) == NOTIFY_STATUS_OK) {
        uint64_t state = 0;
        int rc = notify_get_state(token, &state);
        notify_cancel(token);
        if (rc == NOTIFY_STATUS_OK && state == 1) {
            enabled = NO;
        }
    }
    gDIEnabledCached = enabled;
    gDIEnabledCacheValid = YES;
    return enabled;
}

void DIInvalidateEnabledCache(void)
{
    gDIEnabledCacheValid = NO;
}

static int gDIDisabledToken = 0;

void DIReloadEnabledState(void)
{
    BOOL enabled = DIPrefBool(@"Enabled", YES);
    gDIEnabledCached = enabled;
    gDIEnabledCacheValid = YES;

    if (gDIDisabledToken == 0) {
        if (notify_register_check(kDINotifyDisabled.UTF8String, &gDIDisabledToken) != NOTIFY_STATUS_OK) {
            gDIDisabledToken = 0;
            return;
        }
    }
    notify_set_state(gDIDisabledToken, enabled ? 0 : 1);
}

#pragma mark - 各开关

BOOL DIAvoidActivity(void)              { return DIPrefBool(@"AvoidActivity", YES); }
BOOL DIWeatherEnabled(void)             { return DIPrefBool(@"WeatherEnabled", YES); }
BOOL DINetworkSpeedEnabled(void)        { return DIPrefBool(@"NetworkSpeedEnabled", YES); }
BOOL DIHolidayCountdownEnabled(void)    { return DIPrefBool(@"HolidayCountdownEnabled", YES); }

BOOL DIChargingInfoEnabled(void)        { return DIPrefBool(@"ChargingInfoEnabled", NO); }
BOOL DIBatteryInfoEnabled(void)         { return DIPrefBool(@"BatteryInfoEnabled", NO); }
BOOL DIBluetoothBatteryEnabled(void)    { return DIPrefBool(@"BluetoothBatteryEnabled", NO); }
BOOL DICPUInfoEnabled(void)             { return DIPrefBool(@"CPUInfoEnabled", NO); }
BOOL DIMemoryInfoEnabled(void)          { return DIPrefBool(@"MemoryInfoEnabled", NO); }
BOOL DIStorageInfoEnabled(void)         { return DIPrefBool(@"StorageInfoEnabled", NO); }
BOOL DIThermalInfoEnabled(void)         { return DIPrefBool(@"ThermalInfoEnabled", NO); }
BOOL DINetworkIPInfoEnabled(void)       { return DIPrefBool(@"NetworkIPInfoEnabled", NO); }
BOOL DIUptimeInfoEnabled(void)          { return DIPrefBool(@"UptimeInfoEnabled", NO); }
BOOL DIStepsInfoEnabled(void)           { return DIPrefBool(@"StepsInfoEnabled", NO); }

BOOL DIBubbleDismissModeValue(void)
{
    return DIPrefEnumMatches(@"BubbleDismissMode", @[@"swipe", @"swipeup", @"1"]);
}

BOOL DIHeaderStyleValue(void)
{
    return DIPrefEnumMatches(@"HeaderStyle", @[@"1"]);
}

BOOL DIWeatherRefreshModeValue(void)
{
    return DIPrefEnumMatches(@"WeatherRefreshMode", @[@"open", @"onopen", @"1"]);
}

BOOL DIWeatherSourceValue(void)
{
    return DIPrefEnumMatches(@"WeatherSource", @[@"caiyun", @"1"]);
}

unsigned long long DIActiveToolsMask(void)
{
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDIPrefsDomain);

    unsigned long long mask = 0;
    if (DIPrefBool(@"WeatherEnabled", YES))          mask |= (1ULL << 0);
    if (DIPrefBool(@"NetworkSpeedEnabled", YES))     mask |= (1ULL << 1);
    if (DIPrefBool(@"ChargingInfoEnabled", NO))      mask |= (1ULL << 2);
    if (DIPrefBool(@"BatteryInfoEnabled", NO))       mask |= (1ULL << 3);
    if (DIPrefBool(@"BluetoothBatteryEnabled", NO))  mask |= (1ULL << 4);
    if (DIPrefBool(@"CPUInfoEnabled", NO))           mask |= (1ULL << 5);
    if (DIPrefBool(@"MemoryInfoEnabled", NO))        mask |= (1ULL << 6);
    if (DIPrefBool(@"StorageInfoEnabled", NO))       mask |= (1ULL << 7);
    if (DIPrefBool(@"ThermalInfoEnabled", NO))       mask |= (1ULL << 8);
    if (DIPrefBool(@"NetworkIPInfoEnabled", NO))     mask |= (1ULL << 9);
    if (DIPrefBool(@"UptimeInfoEnabled", NO))        mask |= (1ULL << 10);
    if (DIPrefBool(@"StepsInfoEnabled", NO))         mask |= (1ULL << 11);
    return mask;
}

double DIWeatherRefreshInterval(void)
{
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDIPrefsDomain);
    CFPropertyListRef raw = CFPreferencesCopyAppValue(CFSTR("WeatherRefreshInterval"),
                                                      (__bridge CFStringRef)kDIPrefsDomain);
    double interval = 900.0;
    if (raw) {
        id value = (__bridge id)raw;
        if ([value isKindOfClass:[NSNumber class]] || [value isKindOfClass:[NSString class]]) {
            double parsed = [value doubleValue];
            if (parsed > 0.0) {
                interval = parsed;
            }
        }
        CFRelease(raw);
    }
    if (interval < 300.0)   interval = 300.0;
    if (interval > 86400.0) interval = 86400.0;
    return interval;
}

#pragma mark - 城市 / Token

NSString *DICaiyunToken(void)
{
    return DIPrefTrimmedString(@"CaiyunToken");
}

NSString *DIWeatherCity(void)
{
    return DIPrefTrimmedString(@"WeatherCity");
}

BOOL DIWeatherCityCoordinate(NSString *city, double *latitude, double *longitude)
{
    if (city.length == 0) {
        return NO;
    }

    // 1) 先看「名字 + 坐标」这一对是否属于当前城市，名字不符直接放弃
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDIPrefsDomain);
    CFPropertyListRef nameRaw = CFPreferencesCopyAppValue(CFSTR("WeatherCityCoordForName"),
                                                          (__bridge CFStringRef)kDIPrefsDomain);
    if (nameRaw) {
        if ([(__bridge id)nameRaw isKindOfClass:[NSString class]]) {
            NSString *cachedName = [(NSString *)(__bridge id)nameRaw
                                    stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (cachedName.length == 0 || ![cachedName isEqualToString:city]) {
                CFRelease(nameRaw);
                return NO;
            }
        }
        CFRelease(nameRaw);
    }

    // 2) 解析 "lat,lon"
    CFPropertyListRef coordRaw = CFPreferencesCopyAppValue(CFSTR("WeatherCityCoord"),
                                                           (__bridge CFStringRef)kDIPrefsDomain);
    if (!coordRaw) {
        return NO;
    }
    BOOL ok = NO;
    if ([(__bridge id)coordRaw isKindOfClass:[NSString class]]) {
        NSString *text = [(NSString *)(__bridge id)coordRaw stringByReplacingOccurrencesOfString:@"，" withString:@","];
        text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSArray<NSString *> *parts = [text componentsSeparatedByString:@","];
        if (parts.count == 2) {
            NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
            NSString *latText = [parts[0] stringByTrimmingCharactersInSet:ws];
            NSString *lonText = [parts[1] stringByTrimmingCharactersInSet:ws];
            if (latText.length > 0 && lonText.length > 0) {
                NSScanner *latScanner = [NSScanner scannerWithString:latText];
                latScanner.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
                double lat = 0.0;
                if ([latScanner scanDouble:&lat] && latScanner.isAtEnd && isfinite(lat)) {
                    NSScanner *lonScanner = [NSScanner scannerWithString:lonText];
                    lonScanner.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
                    double lon = 0.0;
                    if ([lonScanner scanDouble:&lon] && lonScanner.isAtEnd && isfinite(lon)) {
                        if (lat >= -90.0 && lat <= 90.0 && lon >= -180.0 && lon <= 180.0) {
                            if (!(lat == 0.0 && lon == 0.0)) {
                                if (latitude)  *latitude = lat;
                                if (longitude) *longitude = lon;
                                ok = YES;
                            }
                        }
                    }
                }
            }
        }
    }
    CFRelease(coordRaw);
    return ok;
}

#pragma mark - 变更回调

static void (^gDIEnabledChangeHandler)(BOOL) = nil;
static BOOL gDIConfigObserving = NO;
static BOOL gDISpringBoardProcess = NO;

void DISetEnabledChangeHandler(void (^handler)(BOOL enabled))
{
    gDIEnabledChangeHandler = [handler copy];
}

static void DIDispatchEnabledChange(BOOL enabled)
{
    void (^handler)(BOOL) = gDIEnabledChangeHandler;
    if (!handler) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        handler(enabled);
    });
}

#pragma mark - 通知回调

static void DIDarwinConfigChanged(CFNotificationCenterRef center, void *observer,
                                  CFStringRef name, const void *object,
                                  CFDictionaryRef userInfo)
{
    if (gDISpringBoardProcess) {
        DIReloadEnabledState();
        DIInvalidateEnabledCache();
        DIDispatchEnabledChange(DIEnabled());
    } else {
        DIReloadEnabledState();
        DIDispatchEnabledChange(DIEnabled());
    }
}

static void DIDarwinRespring(CFNotificationCenterRef center, void *observer,
                             CFStringRef name, const void *object,
                             CFDictionaryRef userInfo)
{
    // 原实现：150ms 后 kill(getpid(), 9) 让 SpringBoard 重启
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(150 * NSEC_PER_MSEC)),
                   dispatch_get_main_queue(), ^{
        kill(getpid(), SIGKILL);
    });
}

void DIStartConfigObservation(void)
{
    if (gDIConfigObserving) {
        return;
    }
    gDIConfigObserving = YES;

    gDISpringBoardProcess = [[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.apple.springboard"];

    CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(darwin, NULL, DIDarwinConfigChanged,
                                    (__bridge CFStringRef)kDINotifyChanged,
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);

    if (!gDISpringBoardProcess) {
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *note) {
            DIReloadEnabledState();
            DIDispatchEnabledChange(DIEnabled());
        }];
        return;
    }

    // SpringBoard：先把当前值同步进通知状态，再监听 respring 请求
    DIReloadEnabledState();
    CFNotificationCenterAddObserver(darwin, NULL, DIDarwinRespring,
                                    (__bridge CFStringRef)kDINotifyRespring,
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);

    // 原实现在 5 秒后再补一次同步（防止开机早期偏好还没就绪）
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        DIReloadEnabledState();
        DIDispatchEnabledChange(DIEnabled());
    });
}

#pragma mark - 卡片主题

NSInteger DICardThemeValue(void)
{
    // dev 域优先（设置页写入处）
    CFPreferencesAppSynchronize(CFSTR("com.dev.callassiststatusbar"));
    CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("CACCardTheme"),
                                                    CFSTR("com.dev.callassiststatusbar"));
    NSInteger t = -1;
    if (v) {
        if (CFGetTypeID(v) == CFNumberGetTypeID()) {
            int iv = 0; if (CFNumberGetValue((CFNumberRef)v, kCFNumberIntType, &iv)) t = iv;
        } else if (CFGetTypeID(v) == CFStringGetTypeID()) {
            t = [(__bridge NSString *)v integerValue];
        }
        CFRelease(v);
    }
    if (t < 0) {
        CFPreferencesAppSynchronize((__bridge CFStringRef)kDIPrefsDomain);
        CFPropertyListRef v2 = CFPreferencesCopyAppValue(CFSTR("CACCardTheme"),
                                                        (__bridge CFStringRef)kDIPrefsDomain);
        if (v2) {
            if (CFGetTypeID(v2) == CFNumberGetTypeID()) {
                int iv = 0; if (CFNumberGetValue((CFNumberRef)v2, kCFNumberIntType, &iv)) t = iv;
            } else if (CFGetTypeID(v2) == CFStringGetTypeID()) {
                t = [(__bridge NSString *)v2 integerValue];
            }
            CFRelease(v2);
        }
    }
    if (t < 0 || t > 5) t = 0;
    return t;
}
