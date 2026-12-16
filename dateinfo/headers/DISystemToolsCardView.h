//
//  DISystemToolsCardView : UIView
//  由 DateInfo.dylib 的 ObjC 元数据还原
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreLocation/CoreLocation.h>
#import "DITypes.h"

@class DIOverlayRootView, DIOverlayWindow, DIDailyBarView, DIHolidayPillView, DIBubbleView, DIInfoProvider, DIBluetoothBatteryItem, DISystemSnapshot, DISystemMonitor, DIDailyForecast, DIWeatherSnapshot, DIWeatherProvider, DIClockTapTarget, DIHolidayPeriod, DIHolidayCountdown, DIHolidayProvider;

@interface DISystemToolsCardView : UIView
{
    BOOL _chargingExpanded;
    BOOL _hasValidIP;
    BOOL _showingIPCopied;
    unsigned long long _toolsMask;
    UIView * _sepTop;
    UIImageView * _chargingIcon;
    UILabel * _chargingTitle;
    UIView * _chargingMidDivider;
    UILabel * _chargingCellPower;
    UILabel * _chargingCellMode;
    UILabel * _chargingCellActual;
    UILabel * _chargingCellVoltage;
    UIImageView * _batteryIcon;
    UILabel * _batteryHeaderTitle;
    UIView * _batteryMidDivider;
    UILabel * _batteryCellLevel;
    UILabel * _batteryCellHealth;
    UILabel * _batteryCellTemp;
    UILabel * _batteryCellCycle;
    UILabel * _batteryCellCurrent;
    UILabel * _batteryCellRemain;
    UIImageView * _btIcon;
    UILabel * _btHeaderTitle;
    UILabel * _btEmptyLabel;
    NSArray * _btDeviceNameLabels;
    NSArray * _btDevicePctLabels;
    unsigned long long _btDeviceCount;
    UIImageView * _cpuIcon;
    UILabel * _cpuTitle;
    UILabel * _cpuValue;
    UIImageView * _memIcon;
    UILabel * _memTitle;
    UILabel * _memValue;
    UIImageView * _storageIcon;
    UILabel * _storageTitle;
    UILabel * _storageValue;
    UIImageView * _thermalIcon;
    UILabel * _thermalTitle;
    UILabel * _thermalValue;
    UIImageView * _ipIcon;
    UILabel * _ipTitle;
    UILabel * _ipValue;
    NSString * _currentIPAddress;
    unsigned long long _ipCopyGeneration;
    UIImageView * _stepsIcon;
    UILabel * _stepsTitle;
    UILabel * _stepsValue;
    UIImageView * _uptimeIcon;
    UILabel * _uptimeTitle;
    UILabel * _uptimeValue;
    UIView * _sepAfterCharging;
    UIView * _sepAfterBattery;
    UIView * _sepAfterBluetooth;
    long long _lastBatteryLevel;
    struct CGRect _ipRowRect;
}
@property (nonatomic) unsigned long long toolsMask;
@property (strong, nonatomic) UIView * sepTop;
@property (strong, nonatomic) UIImageView * chargingIcon;
@property (strong, nonatomic) UILabel * chargingTitle;
@property (strong, nonatomic) UIView * chargingMidDivider;
@property (strong, nonatomic) UILabel * chargingCellPower;
@property (strong, nonatomic) UILabel * chargingCellMode;
@property (strong, nonatomic) UILabel * chargingCellActual;
@property (strong, nonatomic) UILabel * chargingCellVoltage;
@property (nonatomic) BOOL chargingExpanded;
@property (strong, nonatomic) UIImageView * batteryIcon;
@property (strong, nonatomic) UILabel * batteryHeaderTitle;
@property (strong, nonatomic) UIView * batteryMidDivider;
@property (strong, nonatomic) UILabel * batteryCellLevel;
@property (strong, nonatomic) UILabel * batteryCellHealth;
@property (strong, nonatomic) UILabel * batteryCellTemp;
@property (strong, nonatomic) UILabel * batteryCellCycle;
@property (strong, nonatomic) UILabel * batteryCellCurrent;
@property (strong, nonatomic) UILabel * batteryCellRemain;
@property (strong, nonatomic) UIImageView * btIcon;
@property (strong, nonatomic) UILabel * btHeaderTitle;
@property (strong, nonatomic) UILabel * btEmptyLabel;
@property (strong, nonatomic) NSArray * btDeviceNameLabels;
@property (strong, nonatomic) NSArray * btDevicePctLabels;
@property (nonatomic) unsigned long long btDeviceCount;
@property (strong, nonatomic) UIImageView * cpuIcon;
@property (strong, nonatomic) UILabel * cpuTitle;
@property (strong, nonatomic) UILabel * cpuValue;
@property (strong, nonatomic) UIImageView * memIcon;
@property (strong, nonatomic) UILabel * memTitle;
@property (strong, nonatomic) UILabel * memValue;
@property (strong, nonatomic) UIImageView * storageIcon;
@property (strong, nonatomic) UILabel * storageTitle;
@property (strong, nonatomic) UILabel * storageValue;
@property (strong, nonatomic) UIImageView * thermalIcon;
@property (strong, nonatomic) UILabel * thermalTitle;
@property (strong, nonatomic) UILabel * thermalValue;
@property (strong, nonatomic) UIImageView * ipIcon;
@property (strong, nonatomic) UILabel * ipTitle;
@property (strong, nonatomic) UILabel * ipValue;
@property (copy, nonatomic) NSString * currentIPAddress;
@property (nonatomic) BOOL hasValidIP;
@property (nonatomic) BOOL showingIPCopied;
@property (nonatomic) unsigned long long ipCopyGeneration;
@property (readonly, nonatomic) struct CGRect ipRowRect;
@property (strong, nonatomic) UIImageView * stepsIcon;
@property (strong, nonatomic) UILabel * stepsTitle;
@property (strong, nonatomic) UILabel * stepsValue;
@property (strong, nonatomic) UIImageView * uptimeIcon;
@property (strong, nonatomic) UILabel * uptimeTitle;
@property (strong, nonatomic) UILabel * uptimeValue;
@property (strong, nonatomic) UIView * sepAfterCharging;
@property (strong, nonatomic) UIView * sepAfterBattery;
@property (strong, nonatomic) UIView * sepAfterBluetooth;
@property (nonatomic) long long lastBatteryLevel;

- (double)preferredHeight;
- (id)initWithFrame:(CGRect)arg1;
- (void)applyStyleForDark:(BOOL)arg1;
- (void)applyMask:(unsigned long long)arg1;
- (BOOL)updateSnapshot:(id)arg1;
- (BOOL)handleTapAtLocalPoint:(CGPoint)arg1;
- (void)di_layoutRowAtY:(double)arg1 width:(double)arg2 icon:(id)arg3 title:(id)arg4 value:(id)arg5;
- (void)layoutSubviews;

+ (double)preferredHeightForMask:(unsigned long long)arg1 chargingExpanded:(BOOL)arg2 btDeviceCount:(unsigned long long)arg3;
@end
