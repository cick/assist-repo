//
//  DISystemMonitor : NSObject
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DISystemMonitor : NSObject
{
    BOOL _started;
    BOOL _cachedHasValidIP;
    BOOL _stepsFetching;
    BOOL _hasPrevCPUTicks;
    unsigned int _maxCPUMHz;
    id /*block*/ _onAsyncUpdate;
    unsigned long long _activeMask;
    unsigned long long _generation;
    NSString * _cachedStorageText;
    NSString * _cachedNetworkIPText;
    NSString * _cachedStepsText;
    long long _cachedStepsDayKey;
    double _cachedStepsUpdatedAt;
    unsigned long long _prevCPUActive;
    unsigned long long _prevCPUTotal;
    double _lastCPUUsagePercent;
}
@property (nonatomic) unsigned long long activeMask;
@property (nonatomic) BOOL started;
@property (nonatomic) unsigned long long generation;
@property (copy, nonatomic) NSString * cachedStorageText;
@property (copy, nonatomic) NSString * cachedNetworkIPText;
@property (nonatomic) BOOL cachedHasValidIP;
@property (copy, nonatomic) NSString * cachedStepsText;
@property (nonatomic) long long cachedStepsDayKey;
@property (nonatomic) double cachedStepsUpdatedAt;
@property (nonatomic) BOOL stepsFetching;
@property (nonatomic) unsigned int maxCPUMHz;
@property (nonatomic) unsigned long long prevCPUActive;
@property (nonatomic) unsigned long long prevCPUTotal;
@property (nonatomic) BOOL hasPrevCPUTicks;
@property (nonatomic) double lastCPUUsagePercent;
@property (copy, nonatomic) void (^onAsyncUpdate)(void);

- (id)init;
- (void)dealloc;
- (void)startWithMask:(unsigned long long)arg1;
- (void)updateMask:(unsigned long long)arg1;
- (void)stop;
- (void)populatePowerSourceInto:(id)arg1 mask:(unsigned long long)arg2;
- (double)sampleCPUUsagePercent;
- (id)sampleCPUText;
- (id)sampleMemoryText;
- (id)sampleStorageTextWithForce:(BOOL)arg1;
- (id)sampleUptimeText;
- (id)sampleBluetoothDevices;
- (void)populateThermalInto:(id)arg1;
- (void)populateNetworkIPInto:(id)arg1 force:(BOOL)arg2;
- (void)triggerStepsFetchIfNeededWithGeneration:(unsigned long long)arg1;
- (id)sampleWithMask:(unsigned long long)arg1 forceStatic:(BOOL)arg2;
@end
