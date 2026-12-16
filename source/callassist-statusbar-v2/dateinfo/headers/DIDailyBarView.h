//
//  DIDailyBarView : UIView
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DIDailyBarView : UIView
{
    BOOL _shadowDark;
    UIImageView * _shadowView;
    CAGradientLayer * _gradient;
}
@property (nonatomic) UIImageView * shadowView;
@property (nonatomic) CAGradientLayer * gradient;
@property (nonatomic) BOOL shadowDark;

- (id)initWithFrame:(CGRect)arg1;
- (void)layoutSubviews;
- (void)updateShadowForDark:(BOOL)arg1;
- (void)applyLow:(double)arg1 high:(double)arg2 rangeMin:(double)arg3 rangeMax:(double)arg4 lowColor:(id)arg5 highColor:(id)arg6;
@end
