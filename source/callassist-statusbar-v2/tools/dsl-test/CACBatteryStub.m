//
//  CACBatteryStub.m —— 测试用替身
//
//  真实实现（src/CACBattery.m）走 IOKit 读 AppleSmartBattery，
//  而 IOKit 的 kIOMasterPortDefault 在 iOS 模拟器上被标为不可用，链不进去。
//  DSL 测试并不关心电池数值，只要 `[CACBattery shared]` 能回个合理的数就行，
//  所以这里提供一个同接口的替身，测试编译时用它替换真实实现。
//

#import "CACBattery.h"

@implementation CACBattery

+ (instancetype)shared {
    static CACBattery *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _percent    = 82;
        _temperature = 31.5;
        _current    = -420;
        _voltage    = 3.87;
        _watt       = -1.63;
        _charging   = NO;
    }
    return self;
}

- (void)refresh { /* 测试替身：什么都不做 */ }

@end
