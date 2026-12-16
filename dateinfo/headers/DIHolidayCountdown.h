//
//  DIHolidayCountdown : NSObject
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayProvider;

@interface DIHolidayCountdown : NSObject
{
    NSString * _name;
    NSString * _detail;
}
@property (copy, nonatomic) NSString * name;
@property (copy, nonatomic) NSString * detail;

@end
