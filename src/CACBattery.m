//
//  CACBattery.m
//  CallAssistStatusBar v2
//

#import "CACBattery.h"
#import <IOKit/IOKitLib.h>
#import <math.h>

@implementation CACBattery

+ (instancetype)shared {
    static CACBattery *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _percent = -1;
        [self refresh];
    }
    return self;
}

// 读 AppleSmartBattery 的属性字典；失败返回 nil
static NSDictionary *CACSmartBatteryProperties(void) {
    io_service_t svc = MACH_PORT_NULL;
    @try {
        svc = IOServiceGetMatchingService(kIOMasterPortDefault,
                                          IOServiceMatching("AppleSmartBattery"));
    } @catch (NSException *e) {
        return nil;
    }
    if (!svc) return nil;

    CFMutableDictionaryRef props = NULL;
    kern_return_t kr = IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0);
    IOObjectRelease(svc);
    if (kr != KERN_SUCCESS || props == NULL) return nil;
    return (__bridge_transfer NSDictionary *)props;
}

- (void)refresh {
    @try {
        NSDictionary *d = CACSmartBatteryProperties();
        if (![d isKindOfClass:[NSDictionary class]] || d.count == 0) return;

        NSInteger cur = [d[@"CurrentCapacity"] integerValue];
        NSInteger max = [d[@"MaxCapacity"] integerValue];
        if (max > 0 && cur <= max) {
            _percent = (NSInteger)llround((double)cur / (double)max * 100.0);
        } else {
            _percent = cur;
        }
        if (_percent > 100) _percent = 100;
        if (_percent < 0)   _percent = 0;

        id t = d[@"Temperature"];                 // 1/100 ℃
        _temperature = (t != nil) ? [t doubleValue] / 100.0 : 0;

        id a = d[@"InstantAmperage"] ?: d[@"Amperage"];
        _current = (a != nil) ? (NSInteger)[a longLongValue] : 0;

        id v = d[@"Voltage"];                     // mV
        _voltage = (v != nil) ? [v doubleValue] / 1000.0 : 0;

        _watt = _voltage * ((double)_current / 1000.0);

        id ch = d[@"IsCharging"];
        _charging = (ch != nil) ? [ch boolValue] : NO;

        if (_temperature < -20 || _temperature > 120) _temperature = 0;   // 异常值过滤
    } @catch (NSException *e) {
        // 保持上一次的值
    }
}

@end
