//
//  DIHolidayProvider : NSObject
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown;

@interface DIHolidayProvider : NSObject
{
    BOOL _fetching;
    BOOL _lockedOrBlanked;
    BOOL _cacheLoaded;
    BOOL _stateLoaded;
    BOOL _loggedBaselineOnce;
    id /*block*/ _onUpdate;
    id /*block*/ _onLoadingChanged;
    NSURLSession * _session;
    NSMutableArray * _tasks;
    double _nextRetryAt;
    long long _failureCount;
    unsigned long long _generation;
    NSArray * _cachedPeriods;
    NSMutableDictionary * _state;
}
@property (readonly, strong, nonatomic) NSURLSession * session;
@property (strong, nonatomic) NSMutableArray * tasks;
@property (nonatomic, getter=isFetching) BOOL fetching;
@property (nonatomic) BOOL lockedOrBlanked;
@property (nonatomic) double nextRetryAt;
@property (nonatomic) long long failureCount;
@property (nonatomic) unsigned long long generation;
@property (strong, nonatomic) NSArray * cachedPeriods;
@property (nonatomic) BOOL cacheLoaded;
@property (strong, nonatomic) NSMutableDictionary * state;
@property (nonatomic) BOOL stateLoaded;
@property (nonatomic) BOOL loggedBaselineOnce;
@property (copy, nonatomic) void (^onUpdate)(NSArray *periods);
@property (copy, nonatomic) void (^onLoadingChanged)(BOOL loading);

- (id)init;
- (void)dealloc;
- (void)start;
- (void)loadStateIfNeeded;
- (id)mutableETags;
- (BOOL)writeState;
- (id)periods;
- (void)storePeriods:(id)arg1;
- (BOOL)periods:(id)arg1 containYear:(long long)arg2;
- (BOOL)period:(id)arg1 isInYear:(long long)arg2;
- (id)currentCountdowns;
- (void)refreshIfNeededWithReason:(id)arg1;
- (id)requestWithURL:(id)arg1 accept:(id)arg2 etag:(id)arg3;
- (void)beginFetchWithReason:(id)arg1;
- (void)beginFallbackJSONFetchForYears:(id)arg1 generation:(unsigned long long)arg2 startedAt:(double)arg3;
- (void)fetchFallbackYear:(long long)arg1 generation:(unsigned long long)arg2 sourceIndex:(unsigned long long)arg3 completion:(void (^)(NSArray *periods, NSString *sourceName, BOOL ok))arg4;
- (void)completeSuccessWithPeriods:(id)arg1 sourceName:(id)arg2 startedAt:(double)arg3 generation:(unsigned long long)arg4;
- (void)completeFailureWithGeneration:(unsigned long long)arg1;
- (BOOL)isFetching;

+ (id)sharedProvider;
@end
