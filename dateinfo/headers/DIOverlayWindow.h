//
//  DIOverlayWindow : UIWindow
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DIOverlayWindow : UIWindow
{
    DIOverlayRootView * _rootView;
    long long _targetOrientation;
    BOOL _passThroughOutsideBubble;
    id /*block*/ _onTapOutside;
    id /*block*/ _onLayout;
    UIView * _bubbleView;
}
@property (copy, nonatomic) id /*block*/ onTapOutside;
@property (copy, nonatomic) id /*block*/ onLayout;
@property (strong, nonatomic) UIView * bubbleView;
@property (nonatomic) BOOL passThroughOutsideBubble;
@property (nonatomic) long long targetOrientation;

- (void)di_commonInit;
- (id)initWithFrame:(CGRect)arg1;
- (id)initWithWindowScene:(id)arg1;
- (CGRect)screenBounds;
- (void)configureForTargetOrientation:(long long)arg1 orientedFrame:(CGRect)arg2;
- (BOOL)pointInside:(CGPoint)arg1 withEvent:(id)arg2;
- (void)presentBubble:(id)arg1;
@end
