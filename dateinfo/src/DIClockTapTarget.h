//
//  DIClockTapTarget.h
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DISystemToolsCardView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

/// 点到状态栏时钟时，回调给插件的位置信息
/// （原二进制里以 56 字节结构体传值：8 + 8 + 8 + 32 + 1）
typedef struct {
    NSInteger orientation;   // 当前界面方向
    CGFloat   anchorX;       // 时钟中心 x（已折算到界面方向坐标）
    CGFloat   anchorY;       // 时钟底边 y
    CGRect    clockRect;     // 状态栏前景视图的 rect（方向坐标）
    BOOL      valid;         // 是否拿到可信坐标
} DIClockTapAnchor;

/// 状态栏热点总开关（原二进制 DAT_000660e0）
extern BOOL gDIStatusBarHotspotEnabled;

/// 状态栏热点在「屏幕固定坐标系」里的范围，实时维护。
/// sendEvent: 钩子用它判断触点是不是落在时钟上（避免误收气泡）。
extern CGRect gDIHotspotRect;

/// ★ 0.9.354 补回：原二进制 %ctor 调用 DIInstallStatusBarHotspot 装时钟热点。
/// 内部 dispatch_once，重复调用安全；tapHandler 在主线程回调。
void DIInstallStatusBarHotspot(void (^tapHandler)(void));

/// 开关热点，同时刷新已装好的热点视图的 userInteractionEnabled。
void DISetStatusBarHotspotEnabled(BOOL enabled);

/// 点到时钟的回调（原二进制 DAT_00066388）
extern void (^gDIClockTapHandler)(UIWindowScene *scene, DIClockTapAnchor anchor);

@interface DIClockTapTarget : NSObject

- (void)handleTap:(id)arg1;
- (BOOL)gestureRecognizer:(id)arg1 shouldRecognizeSimultaneouslyWithGestureRecognizer:(id)arg2;
@end
