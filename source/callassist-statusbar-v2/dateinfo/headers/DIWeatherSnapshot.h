//
//  DIWeatherSnapshot : NSObject
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DIWeatherSnapshot : NSObject
{
    BOOL _hasData;
    NSString * _currentTempText;
    NSString * _conditionText;
    NSString * _highLowText;
    NSString * _aqiText;
    UIColor * _aqiColor;
    UIImage * _conditionIcon;
    NSDate * _updatedAt;
    NSString * _statusText;
    NSArray * _dailyForecasts;
    NSString * _trendText;
}
@property (copy, nonatomic) NSString * currentTempText;
@property (copy, nonatomic) NSString * conditionText;
@property (copy, nonatomic) NSString * highLowText;
@property (copy, nonatomic) NSString * aqiText;
@property (strong, nonatomic) UIColor * aqiColor;
@property (strong, nonatomic) UIImage * conditionIcon;
@property (nonatomic) BOOL hasData;
@property (strong, nonatomic) NSDate * updatedAt;
@property (copy, nonatomic) NSString * statusText;
@property (copy, nonatomic) NSArray * dailyForecasts;
@property (copy, nonatomic) NSString * trendText;

@end
