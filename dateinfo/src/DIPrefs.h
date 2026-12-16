//
//  DIPrefs.h
//  偏好读取层 —— 对应原二进制 0x6868 ~ 0x7dc8 的 C 函数群
//
//  全部读 com.zhuifeng.dateinfo 域，语义与原实现逐条对齐：
//    · 「默认开」的开关：键不存在 ⇒ YES
//    · 「默认关」的开关：键不存在 ⇒ NO
//

#import <Foundation/Foundation.h>

/// 插件总开关。原实现走 Darwin 通知状态：
/// 通知名 com.zhuifeng.dateinfo.disabled，state==1 表示已禁用。
/// 读不到通知状态时一律按「启用」处理。
BOOL DIEnabled(void);

/// 低电量/省电模式下是否跳过刷新（默认 YES）
BOOL DIAvoidActivity(void);

/// 气泡关闭方式：YES = 上滑关闭（swipe / swipeup / 1），NO = 点空白关闭
BOOL DIBubbleDismissModeValue(void);

/// 头部样式：1 = 紧凑，其余 = 默认
BOOL DIHeaderStyleValue(void);

/// 天气模块总开关（默认 YES）
BOOL DIWeatherEnabled(void);

/// 工具区掩码。位定义：
///   bit0 天气 / bit1 网速 / bit2 充电 / bit3 电池 / bit4 蓝牙 / bit5 CPU
///   bit6 内存 / bit7 存储 / bit8 温控 / bit9 IP   / bit10 运行 / bit11 步数
unsigned long long DIActiveToolsMask(void);

BOOL DINetworkSpeedEnabled(void);       // 默认 YES
BOOL DIChargingInfoEnabled(void);       // 默认 NO
BOOL DIBatteryInfoEnabled(void);        // 默认 NO
BOOL DIBluetoothBatteryEnabled(void);   // 默认 NO
BOOL DICPUInfoEnabled(void);            // 默认 NO
BOOL DIMemoryInfoEnabled(void);         // 默认 NO
BOOL DIStorageInfoEnabled(void);        // 默认 NO
BOOL DIThermalInfoEnabled(void);        // 默认 NO
BOOL DINetworkIPInfoEnabled(void);      // 默认 NO
BOOL DIUptimeInfoEnabled(void);         // 默认 NO
BOOL DIStepsInfoEnabled(void);          // 默认 NO
BOOL DIHolidayCountdownEnabled(void);   // 默认 YES

/// 天气刷新间隔，钳制到 [300, 86400]，默认 900
double DIWeatherRefreshInterval(void);

/// 刷新时机：YES = 打开气泡时刷新（open / onopen / 1），NO = 定时刷新
BOOL DIWeatherRefreshModeValue(void);

/// 天气源：YES = 彩云，NO = 系统天气
BOOL DIWeatherSourceValue(void);

/// 彩云天气 Token（去空白，空串视为未配置）
NSString *DICaiyunToken(void);

/// 手动指定城市名（去空白，空串表示跟随定位）
NSString *DIWeatherCity(void);

/// 取手动指定城市的缓存坐标。city 与缓存里的名字不一致时返回 NO。
BOOL DIWeatherCityCoordinate(NSString *city, double *latitude, double *longitude);

/// 总开关变更回调（原二进制 DAT_00066258），主线程异步派发
void DISetEnabledChangeHandler(void (^handler)(BOOL enabled));

/// 开始监听配置变更。重复调用安全。
///   · 监听 com.zhuifeng.dateinfo.Changed
///   · SpringBoard 进程额外监听 .Respring（150ms 后自杀重启）
///   · 其它进程监听 UIApplicationDidBecomeActiveNotification
void DIStartConfigObservation(void);

/// 强制重读 com.zhuifeng.dateinfo/Enabled 并同步 Darwin 通知状态
void DIReloadEnabledState(void);

/// 丢弃 DIEnabled() 的缓存，下次调用重新读
void DIInvalidateEnabledCache(void);

/// 卡片主题（0=默认玻璃 1=深色玻璃 2=浅色 3=午夜 4=霓虹 5=液态玻璃）。
/// 双域读取：设置页写 com.dev.callassiststatusbar，原生域 com.zhuifeng.dateinfo 兜底。
NSInteger DICardThemeValue(void);
