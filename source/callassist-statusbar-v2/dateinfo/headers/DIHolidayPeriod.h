//
//  DIHolidayPeriod : NSObject
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayCountdown, DIHolidayProvider;

@interface DIHolidayPeriod : NSObject
{
    NSString * _name;
    NSDate * _start;
    NSDate * _end;
}
@property (copy, nonatomic) NSString * name;
@property (strong, nonatomic) NSDate * start;
@property (strong, nonatomic) NSDate * end;

@end
