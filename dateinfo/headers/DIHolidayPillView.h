//
//  DIHolidayPillView : UIView
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DIHolidayPillView : UIView
{
    BOOL _loading;
    NSArray * _items;
    NSArray * _leftLabels;
    NSArray * _rightLabels;
    UIView * _centerDivider;
}
@property (copy, nonatomic) NSArray * items;
@property (strong, nonatomic) NSArray * leftLabels;
@property (strong, nonatomic) NSArray * rightLabels;
@property (strong, nonatomic) UIView * centerDivider;
@property (nonatomic) BOOL loading;

- (id)initWithFrame:(CGRect)arg1;
- (void)applyStyleForDark:(BOOL)arg1;
- (id)di_makeLabel;
- (void)setCountdowns:(NSArray *)countdowns loading:(BOOL)loading;
- (void)layoutSubviews;
- (id)di_attributedTextForIndex:(NSUInteger)index;
@end
