//
//  DIWeatherProvider : NSObject
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DIWeatherProvider : NSObject
{
    BOOL _enabled;
    BOOL _fetchInFlight;
    BOOL _lockedOrBlanked;
    BOOL _networkReachable;
    BOOL _bubbleVisible;
    BOOL _geocodeInFlight;
    BOOL _cityCoordCacheLoaded;
    DIWeatherSnapshot * _latestSnapshot;
    id /*block*/ _onUpdate;
    id _cityModel;
    NSObject<OS_dispatch_source> * _refreshTimer;
    double _refreshInterval;
    NSDate * _lastSuccessDate;
    NSDate * _lastAttemptDate;
    NSString * _currentCityID;
    unsigned long long _fetchGeneration;
    NSString * _lastStatusText;
    long long _refreshMode;
    unsigned long long _retryAttempt;
    unsigned long long _deferredGeneration;
    CLGeocoder * _geocoder;
    NSMutableDictionary * _cityCoordCache;
    NSString * _lastConfiguredCityKey;
    long long _weatherSource;
    NSString * _lastConfiguredToken;
    NSURLSession * _caiyunSession;
    NSURLSessionDataTask * _activeCaiyunTask;
}
@property (strong, nonatomic) DIWeatherSnapshot * latestSnapshot;
@property (strong, nonatomic) id cityModel;
@property (strong, nonatomic) NSObject<OS_dispatch_source> * refreshTimer;
@property (nonatomic) BOOL enabled;
@property (nonatomic) double refreshInterval;
@property (nonatomic) BOOL fetchInFlight;
@property (strong, nonatomic) NSDate * lastSuccessDate;
@property (strong, nonatomic) NSDate * lastAttemptDate;
@property (copy, nonatomic) NSString * currentCityID;
@property (nonatomic) unsigned long long fetchGeneration;
@property (copy, nonatomic) NSString * lastStatusText;
@property (nonatomic) BOOL lockedOrBlanked;
@property (nonatomic) BOOL networkReachable;
@property (nonatomic) long long refreshMode;
@property (nonatomic) BOOL bubbleVisible;
@property (nonatomic) unsigned long long retryAttempt;
@property (nonatomic) unsigned long long deferredGeneration;
@property (strong, nonatomic) CLGeocoder * geocoder;
@property (nonatomic) BOOL geocodeInFlight;
@property (strong, nonatomic) NSMutableDictionary * cityCoordCache;
@property (nonatomic) BOOL cityCoordCacheLoaded;
@property (copy, nonatomic) NSString * lastConfiguredCityKey;
@property (nonatomic) long long weatherSource;
@property (copy, nonatomic) NSString * lastConfiguredToken;
@property (readonly, strong, nonatomic) NSURLSession * caiyunSession;
@property (readonly, strong, nonatomic) NSURLSessionDataTask * activeCaiyunTask;
@property (copy, nonatomic) id /*block*/ onUpdate;

- (id)init;
- (void)dealloc;
- (id)ensureCaiyunSession;
- (void)cancelActiveHTTPFetch;
- (BOOL)networkUsableNow;
- (void)handleNetworkReachable:(BOOL)arg1;
- (void)startNetworkMonitoring;
- (void)publishStatusText:(id)arg1;
- (void)publishSnapshot:(id)arg1 markSuccess:(BOOL)arg2;
- (void)cancelPendingRefresh;
- (void)scheduleRefreshAfter:(double)arg1 reason:(id)arg2;
- (void)handleRefreshFailure;
- (void)updateTimerLifecycle;
- (void)restartTimerIfAllowed;
- (void)refreshWithLocation:(id)arg1 locationName:(id)arg2 cityID:(id)arg3;
- (void)refreshCaiyunWithLocation:(id)arg1 locationName:(id)arg2 cityID:(id)arg3;
- (void)refreshAppleWithLocation:(id)arg1 locationName:(id)arg2 cityID:(id)arg3;
- (void)loadCityCoordCacheIfNeeded;
- (BOOL)cachedCoordinateForCity:(id)arg1 latitude:(double *)arg2 longitude:(double *)arg3;
- (void)storeCachedCoordinateForCity:(id)arg1 latitude:(double)arg2 longitude:(double)arg3;
- (void)geocodeAndRefreshCity:(id)arg1 reason:(id)arg2;
- (void)refreshIfNeededWithReason:(id)arg1;
- (void)refreshIfNeededWithReason:(id)arg1 force:(BOOL)arg2;
- (void)bubbleDidShow;
- (void)bubbleDidHide;
- (void)configureWithEnabled:(BOOL)arg1 mode:(long long)arg2 refreshInterval:(double)arg3;
- (void)stopTimer;
- (void)startTimerWithInterval:(double)arg1;

+ (id)sharedProvider;
@end
