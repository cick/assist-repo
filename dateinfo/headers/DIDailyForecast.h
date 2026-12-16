//
//  DIDailyForecast : NSObject
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DIDailyForecast : NSObject
{
    NSString * _weekday;
    NSString * _lowText;
    NSString * _highText;
    double _lowValue;
    double _highValue;
    UIImage * _icon;
}
@property (copy, nonatomic) NSString * weekday;
@property (copy, nonatomic) NSString * lowText;
@property (copy, nonatomic) NSString * highText;
@property (nonatomic) double lowValue;
@property (nonatomic) double highValue;
@property (strong, nonatomic) UIImage * icon;

@end
