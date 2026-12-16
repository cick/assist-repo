//
//  CACBattery.h
//  CallAssistStatusBar v2
//
//  通过 IOKit 读 AppleSmartBattery，拿到电量/温度/电流/电压/充电状态。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACBattery : NSObject

@property (nonatomic, readonly) NSInteger percent;
@property (nonatomic, readonly) double    temperature;   // ℃
@property (nonatomic, readonly) NSInteger current;       // mA（负数=放电）
@property (nonatomic, readonly) double    voltage;       // V
@property (nonatomic, readonly) double    watt;          // W（负=放电）
@property (nonatomic, readonly, getter=isCharging) BOOL charging;

+ (instancetype)shared;

// 重新读一次；失败时保留上一次的值
- (void)refresh;

@end

NS_ASSUME_NONNULL_END
