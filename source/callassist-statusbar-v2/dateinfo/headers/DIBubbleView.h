//
//  DIBubbleView : UIView
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DIBubbleView : UIView
{
    BOOL _holidayLoading;
    BOOL _weatherVisible;
    BOOL _networkSpeedVisible;
    BOOL _weatherHasData;
    id /*block*/ _onSwipeUpDismiss;
    id /*block*/ _onPreferredSizeChanged;
    UIView * _contentView;
    UIVisualEffectView * _blurView;
    UIView * _tintView;
    UIView * _speedBand;
    UIView * _weatherSeparator;
    UIView * _forecastSeparator;
    UILabel * _dateLabel;
    NSString * _lastDateLine;
    NSString * _lastTimeLine;
    NSString * _lastLunar;
    UILabel * _timeLabel;
    long long _headerStyle;
    UIImageView * _weatherIconView;
    UIImage * _rawWeatherIcon;
    UILabel * _weatherMainLabel;
    UILabel * _weatherDescLabel;
    UILabel * _weatherRangeLabel;
    UIImageView * _locationPinView;
    UILabel * _cityLabel;
    UIView * _aqiBadgeView;
    UIView * _aqiDotView;
    UILabel * _weatherAQILabel;
    UILabel * _weatherTrendLabel;
    UILabel * _weatherUpdateLabel;
    UILabel * _speedLabel;
    DIHolidayPillView * _holidayPill;
    DISystemToolsCardView * _systemToolsCard;
    NSArray * _holidayCountdowns;
    unsigned long long _holidayRowCount;
    unsigned long long _systemToolsMask;
    NSArray * _dailyForecasts;
    NSMutableArray * _dayLabels;
    NSMutableArray * _dayIcons;
    NSMutableArray * _dayLowLabels;
    NSMutableArray * _dayHighLabels;
    NSMutableArray * _dayBars;
    CALayer * _shapeMask;
    CALayer * _cardMask;
    CAShapeLayer * _arrowMask;
    double _arrowX;
    UISwipeGestureRecognizer * _swipeUpGesture;
    UITapGestureRecognizer * _tapGesture;
}
@property (strong, nonatomic) UIView * contentView;
@property (strong, nonatomic) UIVisualEffectView * blurView;
@property (strong, nonatomic) UIView * tintView;
@property (strong, nonatomic) UIView * speedBand;
@property (strong, nonatomic) UIView * weatherSeparator;
@property (strong, nonatomic) UIView * forecastSeparator;
@property (strong, nonatomic) UILabel * dateLabel;
@property (copy, nonatomic) NSString * lastDateLine;
@property (copy, nonatomic) NSString * lastTimeLine;
@property (copy, nonatomic) NSString * lastLunar;
@property (strong, nonatomic) UILabel * timeLabel;
@property (nonatomic) long long headerStyle;
@property (strong, nonatomic) UIImageView * weatherIconView;
@property (strong, nonatomic) UIImage * rawWeatherIcon;
@property (strong, nonatomic) UILabel * weatherMainLabel;
@property (strong, nonatomic) UILabel * weatherDescLabel;
@property (strong, nonatomic) UILabel * weatherRangeLabel;
@property (strong, nonatomic) UIImageView * locationPinView;
@property (strong, nonatomic) UILabel * cityLabel;
@property (strong, nonatomic) UIView * aqiBadgeView;
@property (strong, nonatomic) UIView * aqiDotView;
@property (strong, nonatomic) UILabel * weatherAQILabel;
@property (strong, nonatomic) UILabel * weatherTrendLabel;
@property (strong, nonatomic) UILabel * weatherUpdateLabel;
@property (strong, nonatomic) UILabel * speedLabel;
@property (strong, nonatomic) DIHolidayPillView * holidayPill;
@property (strong, nonatomic) DISystemToolsCardView * systemToolsCard;
@property (copy, nonatomic) NSArray * holidayCountdowns;
@property (nonatomic) BOOL holidayLoading;
@property (nonatomic) unsigned long long holidayRowCount;
@property (nonatomic) BOOL weatherVisible;
@property (nonatomic) BOOL networkSpeedVisible;
@property (nonatomic) unsigned long long systemToolsMask;
@property (nonatomic) BOOL weatherHasData;
@property (copy, nonatomic) NSArray * dailyForecasts;
@property (strong, nonatomic) NSMutableArray * dayLabels;
@property (strong, nonatomic) NSMutableArray * dayIcons;
@property (strong, nonatomic) NSMutableArray * dayLowLabels;
@property (strong, nonatomic) NSMutableArray * dayHighLabels;
@property (strong, nonatomic) NSMutableArray * dayBars;
@property (strong, nonatomic) CALayer * shapeMask;
@property (strong, nonatomic) CALayer * cardMask;
@property (strong, nonatomic) CAShapeLayer * arrowMask;
@property (nonatomic) double arrowX;
@property (readonly, strong, nonatomic) UISwipeGestureRecognizer * swipeUpGesture;
@property (readonly, strong, nonatomic) UITapGestureRecognizer * tapGesture;
@property (copy, nonatomic) id /*block*/ onSwipeUpDismiss;
@property (copy, nonatomic) id /*block*/ onPreferredSizeChanged;

- (id)initWithFrame:(CGRect)arg1;
- (double)weatherTrendExtraHeight;
- (CGSize)preferredSize;
- (CGSize)activeSize;
- (double)holidayExtraHeight;
- (double)activeCardHeight;
- (UIBezierPath *)arrowPath;
- (UIBezierPath *)silhouettePath;
- (void)setArrowCenterX:(double)arg1;
- (void)placeWithLeft:(double)arg1 top:(double)arg2 arrowCenterX:(double)arg3;
- (void)updateSystemSnapshot:(id)arg1;
- (unsigned long long)holidayRowsForCountdowns:(id)arg1 loading:(BOOL)arg2;
- (void)refreshHolidayRows;
- (void)updateHolidayCountdowns:(id)arg1;
- (void)refreshAQIBadgeVisibility;
- (void)setForecastStripVisible:(BOOL)arg1;
- (void)updateWeatherSnapshot:(id)arg1;
- (void)updateDateLine:(id)arg1 timeLine:(id)arg2 uploadLine:(id)arg3 downloadLine:(id)arg4;
- (void)presentAnimated;
- (void)dismissAnimatedWithCompletion:(id /*block*/)arg1;
- (void)handleSwipeUp:(id)arg1;
- (void)handleBubbleTap:(id)arg1;
- (void)applyStyleForTraitCollection:(id)arg1;
- (void)refreshWeatherIconShadowsForDark:(BOOL)arg1;
- (void)traitCollectionDidChange:(id)arg1;
- (void)layoutSubviews;
- (void)layoutWeatherContentWithTop:(double)arg1 contentWidth:(double)arg2;
@end
