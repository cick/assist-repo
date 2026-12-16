//
//  DISystemSnapshot : NSObject
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DISystemSnapshot : NSObject
{
    BOOL _isCharging;
    BOOL _isExternalConnected;
    BOOL _hasValidNetworkIP;
    NSString * _chargingText;
    NSString * _chargingModeText;
    NSString * _chargingActualWattsText;
    NSString * _chargingVoltageText;
    NSString * _batteryLevelText;
    NSString * _batteryHealthText;
    NSString * _batteryTempText;
    NSString * _batteryCycleText;
    NSString * _batteryCurrentText;
    NSString * _batteryRemainText;
    long long _batteryLevelPercent;
    NSArray * _bluetoothDevices;
    NSString * _cpuText;
    NSString * _memoryText;
    NSString * _storageText;
    NSString * _thermalText;
    long long _thermalLevel;
    NSString * _networkIPText;
    NSString * _stepsText;
    NSString * _uptimeText;
}
@property (copy, nonatomic) NSString * chargingText;
@property (copy, nonatomic) NSString * chargingModeText;
@property (copy, nonatomic) NSString * chargingActualWattsText;
@property (copy, nonatomic) NSString * chargingVoltageText;
@property (nonatomic) BOOL isCharging;
@property (nonatomic) BOOL isExternalConnected;
@property (copy, nonatomic) NSString * batteryLevelText;
@property (copy, nonatomic) NSString * batteryHealthText;
@property (copy, nonatomic) NSString * batteryTempText;
@property (copy, nonatomic) NSString * batteryCycleText;
@property (copy, nonatomic) NSString * batteryCurrentText;
@property (copy, nonatomic) NSString * batteryRemainText;
@property (nonatomic) long long batteryLevelPercent;
@property (copy, nonatomic) NSArray * bluetoothDevices;
@property (copy, nonatomic) NSString * cpuText;
@property (copy, nonatomic) NSString * memoryText;
@property (copy, nonatomic) NSString * storageText;
@property (copy, nonatomic) NSString * thermalText;
@property (nonatomic) long long thermalLevel;
@property (copy, nonatomic) NSString * networkIPText;
@property (nonatomic) BOOL hasValidNetworkIP;
@property (copy, nonatomic) NSString * stepsText;
@property (copy, nonatomic) NSString * uptimeText;

@end
