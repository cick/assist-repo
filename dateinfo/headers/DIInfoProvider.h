//
//  DIInfoProvider : NSObject
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DIInfoProvider : NSObject
{
    BOOL _networkSpeedEnabled;
    id /*block*/ _updateBlock;
    NSObject<OS_dispatch_source> * _timer;
    NSDateFormatter * _dateFormatter;
    NSDateFormatter * _timeFormatter;
    NSString * _cachedDateLine;
    long long _cachedDateLineDay;
    unsigned long long _generation;
    DIAnonStruct0 _baseline;
}
@property (copy, nonatomic) void (^updateBlock)(NSString *dateLine, NSString *timeLine, NSString *upload, NSString *download);
@property (strong, nonatomic) NSObject<OS_dispatch_source> * timer;
@property (strong, nonatomic) NSDateFormatter * dateFormatter;
@property (strong, nonatomic) NSDateFormatter * timeFormatter;
@property (copy, nonatomic) NSString * cachedDateLine;
@property (nonatomic) long long cachedDateLineDay;
@property (nonatomic) DIAnonStruct0 baseline;
@property (nonatomic) unsigned long long generation;
@property (nonatomic) BOOL networkSpeedEnabled;

- (id)initWithUpdateBlock:(void (^)(NSString *dateLine, NSString *timeLine, NSString *upload, NSString *download))arg1;
- (void)dealloc;
- (void)handleTimeOrLocaleChange;
- (void)rebuildFormatters;
- (id)dateLineForDate:(id)arg1;
- (void)emitWithUpload:(unsigned long long)arg1 download:(unsigned long long)arg2;
- (void)start;
- (void)stop;
@end
