//
//  CACWeather.m
//  CallAssistStatusBar v2
//
//  仿原版「天气模块」：独立悬浮窗显示 城市 + 天气图标 + 温度(+湿度/风速)。
//  定位支持九宫格（水平 左/中/右 × 垂直 顶/中/底）+ 边距微调 + 屏幕内拖动微调。
//  数据来源：open-meteo（免密钥、HTTPS、JSON），先按城市地理编码再取当前天气。
//  跨进程缓存文件：谁先取到谁写盘，其余进程直接读，避免重复联网 / App 沙盒挡网。
//
//  安全设计（与 CACFloatSpeed 一致）：
//  - 独立 UIWindow，windowLevel 高于状态栏；hitTest 只有「内容块 _box」吃触摸，其余穿透。
//  - 所有对外方法 @try/@catch，异常绝不外泄。
//  - 不 hook 任何系统方法。
//

#import "CACWeather.h"
#import "CACPrefs.h"
#import "CACTimeDSL.h"     // 复用通用 DSL 元素解析（格式/大小/颜色/背景…），天气专属 token 在本文件展开
#import "CACShared.h"      // CACSharedProcessIsSpringBoard（判定本进程是不是 SpringBoard/桌面）
#import "CACFloatingShared.h"  // ★ v0.9.39：CACFloatAppIsFrontmost / CACFloatUprightAngle
#import "CACWeatherTemplates.h"  // ★ v0.9.56：彩云小组件风「一行/多行」模板（与设置面板共用一份定义）
#import <objc/message.h>   // objc_msgSend（锁屏检测里显式调用）
#import <CoreLocation/CoreLocation.h>   // ★ v0.9.35：GPS 定位（在 dylib/SpringBoard 内取坐标，避开设置 App 无定位权限）
#import <QuartzCore/QuartzCore.h>       // ★ v0.9.58：CADisplayLink（滚动播报的跑马灯驱动）
#import <AVFoundation/AVFoundation.h>   // ★ v0.9.59：四击语音播报（AVSpeechSynthesizer）
#include <stdarg.h>                     // ★ v0.9.35：cacDbg: 用 va_list/va_start/va_end 写调试日志

/// ★ v0.9.56：默认格式串 = 彩云小组件风「一行版」。
///   模板本体已抽到 src/CACWeatherTemplates.h（dylib 与设置面板共用同一份，
///   以前两处各写一份、改一处漏一处 —— 用户点「套用模板」发现版式没变就是它）。
///   关闭「启用背景格式」时不走这里（用老的默认样式，保留现有背景）。
static NSString *const kCACWeatherDSLDefault = kCACWeatherTplCaiyunOne;

/// ★ v0.9.42：彩云天气（caiyunapp.com / API v2.6）国内数据源。
///   内置的是官方**示例** token —— 全网共用、额度随时可能耗尽（返回
///   `API quota is exhausted`）。要长期稳定用，请到彩云天气开放平台
///   （console.caiyunapp.com）免费申请自己的 token，填进设置里的「彩云 Token」。
///   ★ v0.9.55：示例 token 实测已**长期耗尽**，所以彩云取数失败会自动回落
///   open-meteo（见 cacForecastCaiyun），用户不填 token 也不会“取不到天气”。
static NSString *const kCACCaiyunTokenDefault = @"TAkhjf8d1nlSlspN";

/// ★ v0.9.55：彩云**地名搜索**（免密钥、不校验 token）。
///   实测它对国内市/县覆盖远好于 open-meteo 的 geocoding ——
///   蕲春 / 苍南 / 仙游 / 鹿邑 / 郏县 / 无为 这些 open-meteo 查不到的，
///   它全能返回准确经纬度。注意：**带「市/县/省」后缀会查不到**（温岭市 → 空），
///   所以失败后要按去后缀再试一次。
static NSString *const kCACCaiyunPlaceAPI = @"https://api.caiyunapp.com/v2/place";

static NSString *const kCACDomain    = @"com.dev.callassiststatusbar";
static NSString *const kCACOriginKey = @"weatherOrigin";
/// 跨进程天气缓存（JSON）。SpringBoard 取到后写盘，App 进程直接读。
static NSString *const kCACCachePath =
    @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.weather.json";

/// ★ v0.9.35：GPS 定位改在 dylib（SpringBoard 进程）里做。
///   原因：设置面板 bundle 跑在 Preferences.app 里，而 Preferences 没有
///   `NSLocationWhenInUseUsageDescription`，CoreLocation 授权弹窗出不来、直接被拒，
///   所以「获取定位（GPS）」按钮在设置里点只能失败。
///   改为：按钮发 Darwin 通知 → SpringBoard 里的 dylib 取真实 GPS → 写偏好 → 回通知。
static NSString *const kCACWeatherGPSRequest = @"com.dev.callassiststatusbar/weatherGPSRequest";
static NSString *const kCACWeatherGPSSuccess = @"com.dev.callassiststatusbar/weatherGPSSuccess";
static NSString *const kCACWeatherGPSFail    = @"com.dev.callassiststatusbar/weatherGPSFail";
/// 偏好变更通知（与 Tweak.x 里 dylib 端监听的是同一个名字，避免重复定义）
static NSString *const kCACPrefsNotifyLocal  = @"com.dev.callassiststatusbar/prefs";

#pragma mark - 只吃自己那一块的窗口

@interface CACWeatherWindow : UIWindow
@property (nonatomic, weak) UIView *passView;
@property (nonatomic, weak) UIView *passView2;   // ★ v0.9.62：停靠小图标也要吃触摸
@end

@implementation CACWeatherWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    if (v == nil) return nil;
    UIView *p = v;
    while (p && p != _passView) p = p.superview;
    if (p == _passView) return v;
    p = v;
    while (p && p != _passView2) p = p.superview;
    return (p == _passView2) ? v : nil;
}
@end

#pragma mark - 天气数据快照

@interface CACWeatherData : NSObject
@property (nonatomic, copy) NSString *city;
@property (nonatomic, copy) NSString *emoji;
@property (nonatomic, copy) NSString *desc;
@property (nonatomic, assign) NSInteger code;     // ★ WMO 天气代码（彩色图标映射用）
@property (nonatomic, assign) NSInteger temp;     // ℃（四舍五入整数）
@property (nonatomic, assign) NSInteger humidity; // %
@property (nonatomic, assign) NSInteger wind;     // km/h
@property (nonatomic, assign) NSTimeInterval ts;

// ★ v0.9.40：原版天气关键字要用到的「日级」数据（open-meteo 的 daily 段）
@property (nonatomic, assign) BOOL      hasDaily;   // daily 段是否解析成功
@property (nonatomic, assign) NSInteger tmax;       // 今日最高温度（zgwd）
@property (nonatomic, assign) NSInteger tmin;       // 今日最低温度（zdwd）
@property (nonatomic, assign) NSInteger precip;     // 今日降雨概率 %（jygl），-1 = 无
@property (nonatomic, assign) NSInteger mrCode;     // 明日 WMO 代码
@property (nonatomic, copy)   NSString *mrDesc;     // 明日天气文字（mrtq）
@property (nonatomic, assign) NSInteger mrMax;      // 明日最高温度（mrzg）
@property (nonatomic, assign) NSInteger mrMin;      // 明日最低温度（mrzd）
@property (nonatomic, assign) NSInteger mrPrecip;   // 明日降雨概率 %（mrjy），-1 = 无

// ★ v0.9.42：彩云天气扩展字段（open-meteo 源下恒为「无」，token 展开时自动空着）
@property (nonatomic, assign) NSInteger src;        // 数据源：0=open-meteo  1=彩云天气
/// ★ v0.9.71：当前是不是夜间 —— 彩云 App 夜里显示月亮，旧版这里恒为白天，
/// 于是「早上看是太阳、晚上还是太阳」，看起来就像「和彩云 App 偶尔不一致」。
@property (nonatomic, assign) BOOL      isNight;
@property (nonatomic, assign) BOOL      hasExtra;   // 体感温度是否解析到
@property (nonatomic, assign) NSInteger apparent;   // 体感温度 ℃（txwd）
@property (nonatomic, assign) NSInteger aqi;        // 中国标准 AQI，-1 = 无
@property (nonatomic, assign) NSInteger pm25;       // PM2.5 μg/m³，-1 = 无
@property (nonatomic, copy)   NSString *aqiDesc;    // 空气质量文字（优 / 良 …）
@property (nonatomic, copy)   NSString *keypoint;   // 彩云一句话预报（forecast_keypoint）
// ★ v0.9.57：彩云小组件要素（realtime / daily.astro / life_index 里能拿到的都开放给模板）
@property (nonatomic, assign) NSInteger visibility;  // 能见度 km，-1 = 无
@property (nonatomic, assign) NSInteger pressure;    // 气压 hPa，-1 = 无
@property (nonatomic, assign) NSInteger cloud;       // 云量 %，-1 = 无
@property (nonatomic, assign) NSInteger windDir;     // 风向角度 0~360，-1 = 无
@property (nonatomic, assign) NSInteger windLevel;   // 蒲福风级 0~12，-1 = 无
@property (nonatomic, copy)   NSString *windDirText; // 风向中文（西南风）
@property (nonatomic, copy)   NSString *sunrise;     // 日出 HH:mm
@property (nonatomic, copy)   NSString *sunset;      // 日落 HH:mm
@property (nonatomic, copy)   NSString *uv;          // 紫外线（最弱/弱/中等/强/很强）
@property (nonatomic, copy)   NSString *dressing;    // 穿衣指数
@property (nonatomic, copy)   NSString *comfort;     // 舒适度指数
@property (nonatomic, copy)   NSString *carWash;     // 洗车指数
@property (nonatomic, copy)   NSString *coldRisk;    // 感冒指数
@property (nonatomic, copy)   NSString *minutely;    // 未来两小时降水描述（彩云独有）
// ★ v0.9.71：彩云「分钟级降水」/minutely 端点的原始数据 + 解析结果。
//   points 是未来 120 分钟、每分钟一个降水强度（mm/h），在 App 里就是那条柱状图；
//   老缓存 / 接口失败时 points 为 nil → 相关 token 一律展开成空串（优雅降级）。
@property (nonatomic, copy)   NSArray<NSNumber *> *minutelyPoints;
@property (nonatomic, assign) NSInteger minutelyProb;    // 两小时内最大降水概率 %，-1 = 无
@property (nonatomic, assign) BOOL      minutelySnow;     // 降水类型：YES=雪 NO=雨

// ★ v0.9.73：「逐小时」模板（M3）要用的小时级数据。
//   两个数据源都给：open-meteo 走 hourly.*，彩云走 result.hourly.*（hourlysteps=9）。
//   拿不到就是 nil → 模板自动退回「只有当前温度」的降级版式，不会画空柱子。
@property (nonatomic, copy)   NSArray<NSNumber *>  *hourlyTemps;  // 未来 8 小时温度（℃）
@property (nonatomic, copy)   NSArray<NSNumber *>  *hourlyProbs;  // 降水概率 %（-1 未知）
@property (nonatomic, copy)   NSArray<NSNumber *>  *hourlyCodes;  // WMO 代码
@property (nonatomic, copy)   NSArray<NSString *>  *hourlyHours;  // 时刻，如 "14"

// ★ v0.9.88：「15 天」大卡（编号 13）用的逐日数据。
//   每项是一个字典：
//     l  周几（今天 / 明天 / 周三）     d  日期（10/27）
//     c  WMO 代码                      t  天气文字（多云）
//     hi 最高温                        lo 最低温
//     p  降水概率（-1 = 未知）          w  风力（西南风2级）
//     a  AQI（-1 = 无）                ad 空气文字（优 / 良 …）
//   ★ 用「一个数组 + 字典」而不是 9 条平行数组：解析 / 缓存 / 降级都只走一个入口，
//     少一个字段就少一次「某个模板整列空白」的排查。
@property (nonatomic, copy)   NSArray<NSDictionary *> *days;
@end

@implementation CACWeatherData
- (instancetype)init {
    if ((self = [super init])) {
        _precip = -1; _mrPrecip = -1; _aqi = -1; _pm25 = -1; _minutelyProb = -1;
    }
    return self;
}
@end

#pragma mark - WMO 天气代码 → (emoji, 中文)

static NSArray<NSString *> *CACWeatherWMO(NSInteger code) {
    switch (code) {
        case 0:   return @[@"☀️", @"晴"];
        case 1:   return @[@"🌤️", @"晴间多云"];
        case 2:   return @[@"⛅", @"多云"];
        case 3:   return @[@"☁️", @"阴"];
        case 45:  return @[@"🌫️", @"雾"];
        case 48:  return @[@"🌫️", @"雾凇"];
        case 51:  return @[@"🌦️", @"小毛毛雨"];
        case 53:  return @[@"🌦️", @"毛毛雨"];
        case 55:  return @[@"🌧️", @"强毛毛雨"];
        case 56:  return @[@"🌧️", @"冻毛毛雨"];
        case 57:  return @[@"🌧️", @"冻毛毛雨"];
        case 61:  return @[@"🌧️", @"小雨"];
        case 63:  return @[@"🌧️", @"中雨"];
        case 65:  return @[@"🌧️", @"大雨"];
        case 66:  return @[@"🌧️", @"冻雨"];
        case 67:  return @[@"🌧️", @"冻雨"];
        case 71:  return @[@"🌨️", @"小雪"];
        case 73:  return @[@"🌨️", @"中雪"];
        case 75:  return @[@"🌨️", @"大雪"];
        case 77:  return @[@"🌨️", @"雪粒"];
        case 80:  return @[@"🌦️", @"阵雨"];
        case 81:  return @[@"🌦️", @"阵雨"];
        case 82:  return @[@"⛈️", @"强阵雨"];
        case 85:  return @[@"🌨️", @"阵雪"];
        case 86:  return @[@"🌨️", @"阵雪"];
        case 95:  return @[@"⛈️", @"雷阵雨"];
        case 96:  return @[@"⛈️", @"雷阵雨伴冰雹"];
        case 99:  return @[@"⛈️", @"雷阵雨伴冰雹"];
        default:  return @[@"🌡️", @"未知"];
    }
}

#pragma mark - ★ v0.9.88：15 天逐日（「15天」大卡）

/// AQI 数值 → 中文等级（接口没给 description 时兜底）
static NSString *CACWeatherAQIDesc(NSInteger aqi) {
    if (aqi < 0)   return @"";
    if (aqi <= 50) return @"优";
    if (aqi <= 100) return @"良";
    if (aqi <= 150) return @"轻度";
    if (aqi <= 200) return @"中度";
    if (aqi <= 300) return @"重度";
    return @"严重";
}

/// "2026-10-27" → （今天 / 明天 / 周三 ， 10/27）
/// 第一项固定「今天」、第二项「明天」，之后按真实星期走 —— 与彩云 App 的写法一致。
static void CACDayLabel(NSString *ds, NSInteger idx, NSString **outLabel, NSString **outMD) {
    NSString *label = (idx == 0) ? @"今天" : ((idx == 1) ? @"明天" : @"");
    NSString *md = @"";
    @try {
        static NSDateFormatter *inF = nil;
        static NSArray<NSString *> *wds = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            inF = [NSDateFormatter new];
            inF.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            inF.dateFormat = @"yyyy-MM-dd";
            inF.timeZone = [NSTimeZone localTimeZone];
            wds = @[@"周日", @"周一", @"周二", @"周三", @"周四", @"周五", @"周六"];
        });
        NSDate *d = [inF dateFromString:(ds ?: @"")];
        if (!d) {
            // 有的源给 "2026-10-27T00:00" —— 取前 10 位再试一次
            if (ds.length >= 10) d = [inF dateFromString:[ds substringToIndex:10]];
        }
        if (d) {
            if (label.length == 0) {
                NSInteger wd = [[NSCalendar currentCalendar]
                                component:NSCalendarUnitWeekday fromDate:d];
                if (wd >= 1 && wd <= 7) label = wds[(NSUInteger)(wd - 1)];
            }
            NSDateComponents *c = [[NSCalendar currentCalendar]
                                   components:(NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:d];
            md = [NSString stringWithFormat:@"%ld/%ld", (long)c.month, (long)c.day];
        }
    } @catch (NSException *e) {}
    if (outLabel) *outLabel = (label ?: @"");
    if (outMD)    *outMD    = md;
}

/// 一天 → 字典（字段含义见 CACWeatherData.days 的注释）
static NSDictionary *CACDayEntry(NSString *dateStr, NSInteger idx, NSInteger code,
                                 NSInteger hi, NSInteger lo, NSInteger prob,
                                 NSString *wind, NSInteger aqi, NSString *aqiDesc) {
    NSString *label = nil, *md = nil;
    CACDayLabel(dateStr, idx, &label, &md);
    NSArray<NSString *> *wm = CACWeatherWMO(code);
    NSString *ad = (aqiDesc.length ? aqiDesc : CACWeatherAQIDesc(aqi));
    // ★ v0.9.90：把 ISO 日期一起存下来（`ds`）。`d` 只是给人看的「10/27」，
    //   跨年 / 跨月没法用来判重；15 天卡补数据时要按**日期**去重，不能按下标硬拼。
    return @{ @"l": (label ?: @""), @"d": (md ?: @""), @"c": @(code),
              @"t": (wm.count > 1 ? wm[1] : @""), @"hi": @(hi), @"lo": @(lo),
              @"p": @(prob), @"w": (wind ?: @""), @"a": @(aqi), @"ad": (ad ?: @""),
              @"ds": (dateStr ?: @"") };
}

#pragma mark - 数组/字典取值助手（open-meteo 的 daily 段可能缺项 / 为 null）

/// 安全取数组里的数值：越界、NSNull、非数字 → NAN
static double CACWeatherNumAt(NSArray *a, NSUInteger idx) {
    @try {
        if ([a isKindOfClass:[NSArray class]] && idx < a.count) {
            id v = a[idx];
            if ([v isKindOfClass:[NSNumber class]]) return [v doubleValue];
        }
    } @catch (NSException *e) {}
    return NAN;
}

/// 温度类：取不到 → 0
static NSInteger CACWeatherIntAt(NSArray *a, NSUInteger idx) {
    double v = CACWeatherNumAt(a, idx);
    return isnan(v) ? 0 : (NSInteger)round(v);
}

/// 降雨概率类：取不到 → -1（显示时空着，而不是画一个假的 0%）
static NSInteger CACWeatherProbAt(NSArray *a, NSUInteger idx) {
    double v = CACWeatherNumAt(a, idx);
    return isnan(v) ? -1 : (NSInteger)round(v);
}

/// 从字典取整数（NSNull / 类型不对 → def）
static NSInteger CACWeatherIntFromDict(NSDictionary *d, NSString *key, NSInteger def) {
    @try {
        id v = [d objectForKey:key];
        if ([v isKindOfClass:[NSNumber class]]) return [v integerValue];
    } @catch (NSException *e) {}
    return def;
}

#pragma mark - ★ v0.9.42 彩云天气 JSON 取值助手

/// 按 keyPath 取值（中途取不到 / NSNull / 抛异常 → nil）。
/// 为什么不直接 `[j valueForKeyPath:]`：路径中间出现 NSNull 时会**崩**，
/// 而彩云的 air_quality / precipitation 这类块常常是 null。
static id CACWeatherPath(id root, NSString *path) {
    @try {
        if (!root || path.length == 0) return nil;
        id v = [root valueForKeyPath:path];
        if (v == [NSNull null] || [v isKindOfClass:[NSNull class]]) return nil;
        return v;
    } @catch (NSException *e) {}
    return nil;
}

/// 字典取字符串（类型不对 → @""）
static NSString *CACWeatherStr(id d, NSString *key) {
    @try {
        if (![d isKindOfClass:[NSDictionary class]]) return @"";
        id v = [d objectForKey:key];
        if ([v isKindOfClass:[NSString class]]) return (NSString *)v;
        if ([v isKindOfClass:[NSNumber class]])  return [(NSNumber *)v stringValue];
    } @catch (NSException *e) {}
    return @"";
}

/// 字典取浮点数（取不到 → def）。
/// 彩云的湿度是 0~1 小数、风速是 m/s 小数，用整数助手取会先被 lround 抹掉精度
/// （3.25 m/s → 3 → 10.8km/h，而不是 11.7km/h），所以必须有一个 double 版本。
static double CACWeatherDblDef(id d, NSString *key, double def) {
    @try {
        if ([d isKindOfClass:[NSDictionary class]]) {
            id v = [d objectForKey:key];
            if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v doubleValue];
        }
    } @catch (NSException *e) {}
    return def;
}

/// 字典取整数（取不到 → def）
static NSInteger CACWeatherIntDef(id d, NSString *key, NSInteger def) {
    @try {
        if (![d isKindOfClass:[NSDictionary class]]) return def;
        id v = [d objectForKey:key];
        if ([v isKindOfClass:[NSNumber class]]) return (NSInteger)lround([(NSNumber *)v doubleValue]);
    } @catch (NSException *e) {}
    return def;
}

/// 数组取字典元素（越界 / 类型不对 → nil）
static id CACWeatherArrObj(id a, NSUInteger idx) {
    @try {
        if ([a isKindOfClass:[NSArray class]] && idx < [(NSArray *)a count]) {
            id v = [(NSArray *)a objectAtIndex:idx];
            if ([v isKindOfClass:[NSDictionary class]]) return v;
        }
    } @catch (NSException *e) {}
    return nil;
}

/// 降水概率归一成百分数：彩云给 0~1 的小数，open-meteo 给 0~100 —— 两种都要认。
static NSInteger CACWeatherProbNorm(id v) {
    @try {
        if ([v isKindOfClass:[NSNumber class]]) {
            double p = [(NSNumber *)v doubleValue];
            if (p < 0) return -1;
            if (p <= 1.0001) p *= 100.0;      // 0.35 → 35%
            return (NSInteger)round(p);
        }
    } @catch (NSException *e) {}
    return -1;
}

/// ★ v0.9.56：按「候选键路径」取数值 / 字符串，第一个能解析的就算数。
///   为什么需要：彩云不同版本 / 不同套餐返回的字段**形状不统一** ——
///   `air_quality.aqi` 有时是数字（45），有时是字典（{chn:45, usa:...}），
///   pm25 也可能直接挂在 realtime 下。写死一条路径的后果是
///   「明明有 AQI 数据，悬浮窗上却永远是空的」。这里逐个候选试，谁也漏不掉。
static double CACWeatherDblAnyPath(id root, NSArray<NSString *> *paths, double def) {
    for (NSString *p in paths) {
        id v = CACWeatherPath(root, p);
        if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v doubleValue];
    }
    return def;
}
static NSString *CACWeatherStrAnyPath(id root, NSArray<NSString *> *paths) {
    for (NSString *p in paths) {
        id v = CACWeatherPath(root, p);
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return (NSString *)v;
        if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    }
    return @"";
}

#pragma mark - 彩云 skycon → (WMO 天气代码, 中文)

/// 彩云的天气现象代码 → @[WMO 代码字符串, 中文]。
/// WMO 代码是本工程图标体系（SF Symbol / 配色）的唯一入口，
/// 所以彩云侧也统一映射回 WMO，图标/彩色逻辑完全复用，不改一行渲染代码。
static NSArray<NSString *> *CACWeatherCaiyunSkycon(NSString *skycon) {
    static NSDictionary<NSString *, NSArray<NSString *> *> *m;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        m = @{
            @"CLEAR_DAY":             @[@"0",  @"晴"],
            @"CLEAR_NIGHT":           @[@"0",  @"晴"],
            @"PARTLY_CLOUDY_DAY":     @[@"2",  @"多云"],
            @"PARTLY_CLOUDY_NIGHT":   @[@"2",  @"多云"],
            @"CLOUDY":                @[@"3",  @"阴"],
            @"LIGHT_HAZE":            @[@"45", @"轻度雾霾"],
            @"MODERATE_HAZE":         @[@"45", @"中度雾霾"],
            @"HEAVY_HAZE":            @[@"45", @"重度雾霾"],
            @"HAZE":                  @[@"45", @"雾霾"],
            @"FOG":                   @[@"45", @"雾"],
            @"LIGHT_RAIN":            @[@"61", @"小雨"],
            @"MODERATE_RAIN":         @[@"63", @"中雨"],
            @"HEAVY_RAIN":            @[@"65", @"大雨"],
            @"STORM_RAIN":            @[@"65", @"暴雨"],
            @"RAIN":                  @[@"63", @"雨"],
            @"LIGHT_SNOW":            @[@"71", @"小雪"],
            @"MODERATE_SNOW":         @[@"73", @"中雪"],
            @"HEAVY_SNOW":            @[@"75", @"大雪"],
            @"STORM_SNOW":            @[@"75", @"暴雪"],
            @"SNOW":                  @[@"73", @"雪"],
            @"SLEET":                 @[@"67", @"雨夹雪"],
            @"THUNDER_SHOWER":        @[@"95", @"雷阵雨"],
            @"HAIL":                  @[@"96", @"冰雹"],
            @"WIND":                  @[@"3",  @"大风"],
            @"DUST":                  @[@"45", @"浮尘"],
            @"SAND":                  @[@"45", @"沙尘"],
        };
    });
    NSString *k = @"";
    @try { k = [(skycon ?: @"") uppercaseString]; } @catch (NSException *e) {}
    if (k.length) {
        NSArray<NSString *> *v = [m objectForKey:k];
        if (v.count >= 2) return v;
    }
    // 没见过的值：不猜天气，把原文显示出来（方便用户反馈「这是啥」）
    return @[@"3", (skycon.length ? skycon : @"未知")];
}


#pragma mark - ★ v0.9.57：彩云小组件字段的解析工具

/// ISO8601 / 任意时间串 → "HH:mm"（open-meteo 的 sunrise 是 "2026-10-10T06:30"）
static NSString *CACWeatherHHMM(id v) {
    if (![v isKindOfClass:[NSString class]]) return @"";
    NSString *t = (NSString *)v;
    if (t.length < 5) return @"";
    NSRange r = [t rangeOfString:@"T"];
    if (r.location != NSNotFound && r.location + 6 <= t.length)
        return [t substringWithRange:NSMakeRange(r.location + 1, 5)];
    // 已经是 "06:30" / "06:30:00" 这种
    return [t substringToIndex:5];
}

/// 彩云 daily.astro 的日出日落节点 → "HH:mm"。
/// 两种形状都认：`"sunrise": {"time":"05:32"}` 与 `"sunrise": "05:32"`。
static NSString *CACWeatherAstroTime(id node) {
    NSString *t = nil;
    if ([node isKindOfClass:[NSString class]])      t = (NSString *)node;
    else if ([node isKindOfClass:[NSDictionary class]])
        t = CACWeatherStr((NSDictionary *)node, @"time");
    if (![t isKindOfClass:[NSString class]] || t.length < 5) return @"";
    return [t substringFromIndex:t.length - 5];
}

/// 紫外线指数 → 中文等级（与彩云 / 国标口径一致）
static NSString *CACWeatherUVText(double v) {
    if (isnan(v) || v < 0) return @"";
    if (v < 3.0)  return @"最弱";
    if (v < 6.0)  return @"弱";
    if (v < 8.0)  return @"中等";
    if (v < 11.0) return @"强";
    return @"很强";
}

/// 风速 km/h → 蒲福风级 0~12（两个数据源都只有风速，风级由它换算）
static NSInteger CACWeatherBeaufortFromKmh(double kmh) {
    static const double t[12] = {1, 6, 12, 20, 29, 39, 50, 62, 75, 89, 103, 118};
    if (!(kmh > 0)) return 0;
    for (NSInteger i = 0; i < 12; i++) if (kmh < t[i]) return i;
    return 12;
}

#pragma mark - ★ v0.9.71：文字颜色（纯色 / 多色渐变）+ 分钟级降水工具

/// 单个色值 → UIColor。支持 `#RRGGBB` / `RRGGBB` / `#AARRGGBB`（8 位按 AARRGGBB 解释，
/// 与 CACPrefs 的 colorForKey 完全一致的约定）。解析不出来返回 nil。
static UIColor *CACWeatherColorFromToken(NSString *raw) {
    if (![raw isKindOfClass:[NSString class]]) return nil;
    NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (!(s.length == 6 || s.length == 8)) return nil;
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&v]) return nil;
    CGFloat a = 1.0, r, g, b;
    if (s.length == 8) {
        a = ((v >> 24) & 0xFF) / 255.0;
        r = ((v >> 16) & 0xFF) / 255.0;
        g = ((v >>  8) & 0xFF) / 255.0;
        b = ( v        & 0xFF) / 255.0;
    } else {
        r = ((v >> 16) & 0xFF) / 255.0;
        g = ((v >>  8) & 0xFF) / 255.0;
        b = ( v        & 0xFF) / 255.0;
    }
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

/// `weatherTextColor` → 颜色数组。分隔符认 `,` `，` `|` 和空白：
///   `#ffffff`                     → 1 个（纯色，旧版行为）
///   `#ff9a00,#ffffff,#00d2ff`     → 3 个（逐字渐变）
/// 一个都解析不出来返回 nil（调用方退回白色）。
static NSArray<UIColor *> *CACWeatherColorList(NSString *raw) {
    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) return nil;
    NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@",，| \t\r\n"];
    NSMutableArray<UIColor *> *out = [NSMutableArray new];
    for (NSString *part in [raw componentsSeparatedByCharactersInSet:sep]) {
        UIColor *c = CACWeatherColorFromToken(part);
        if (c) [out addObject:c];
    }
    return out.count ? out : nil;
}

/// 渐变取色：t∈[0,1] 在 stops 之间按 RGB 线性插值（与 CSS 线性渐变的观感一致）。
static UIColor *CACWeatherGradientColor(NSArray<UIColor *> *stops, CGFloat t) {
    if (stops.count == 0) return [UIColor whiteColor];
    if (stops.count == 1) return stops[0];
    if (t <= 0) return stops.firstObject;
    if (t >= 1) return stops.lastObject;
    CGFloat x = t * (CGFloat)(stops.count - 1);
    NSInteger i = (NSInteger)floor(x);
    if (i >= (NSInteger)stops.count - 1) i = (NSInteger)stops.count - 2;
    CGFloat f = x - (CGFloat)i;
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 0, r2 = 0, g2 = 0, b2 = 0, a2 = 0;
    if (![stops[(NSUInteger)i] getRed:&r1 green:&g1 blue:&b1 alpha:&a1]) { r1 = g1 = b1 = 1; a1 = 1; }
    if (![stops[(NSUInteger)i + 1] getRed:&r2 green:&g2 blue:&b2 alpha:&a2]) { r2 = g2 = b2 = 1; a2 = 1; }
    return [UIColor colorWithRed:r1 + (r2 - r1) * f
                           green:g1 + (g2 - g1) * f
                            blue:b1 + (b2 - b1) * f
                           alpha:a1 + (a2 - a1) * f];
}

/// 把富文本里**仍然使用基础色**的字符换成逐字渐变。
/// 段里显式写了 `文字颜色=#xxx` 的字符保持原样 —— 尊重用户的分段配色，
/// 只有「跟随全局文字颜色」的部分才吃渐变。
static void CACWeatherApplyGradient(NSMutableAttributedString *m,
                                    NSArray<UIColor *> *stops, UIColor *base) {
    if (!m || stops.count < 2 || m.length == 0) return;
    NSMutableIndexSet *idx = [NSMutableIndexSet indexSet];
    [m enumerateAttribute:NSForegroundColorAttributeName
                  inRange:NSMakeRange(0, m.length)
                  options:0
               usingBlock:^(id value, NSRange range, BOOL *stop) {
        if ([value isKindOfClass:[UIColor class]] && base && ![(UIColor *)value isEqual:base]) return;
        [idx addIndexesInRange:range];
    }];
    if (idx.count == 0) return;
    CGFloat denom = (m.length > 1) ? (CGFloat)(m.length - 1) : 1.0;
    [idx enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) {
        [m addAttribute:NSForegroundColorAttributeName
                  value:CACWeatherGradientColor(stops, (CGFloat)i / denom)
                  range:NSMakeRange(i, 1)];
    }];
}

/// 降水强度 mm/h → 观感等级（按彩云 App 的强度分档做了合并简化）。
/// `0.03` 以下视为「没在下」—— 这是彩云自己的无降水阈值。
static NSString *CACWeatherPrecipLevel(double v) {
    if (!(v > 0.03)) return @"";
    if (v < 0.25)    return @"毛毛雨";
    if (v < 0.35)    return @"小雨";
    if (v < 0.48)    return @"中雨";
    if (v < 0.75)    return @"大雨";
    return @"暴雨";
}

/// 分钟级降水柱状图（就是彩云 App 小组件里那条 120 分钟走势）。
/// 120 个点 → 60 根柱子（每根代表 2 分钟），高度按峰值归一化；
/// 无降水的时段留一条很矮的基线，看起来才不会「空一块」。
static UIImage *CACWeatherMinutelyImage(NSArray<NSNumber *> *pts, UIColor *tint, CGFloat fontSize) {
    if (pts.count < 2) return nil;
    @try {
        const NSInteger bars = 60;
        CGFloat w = MAX(92.0, fontSize * 9.0);
        CGFloat h = MAX(16.0, fontSize * 2.0);
        UIGraphicsImageRenderer *r =
            [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h)];
        return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            double peak = 0.05;
            for (NSNumber *n in pts) {
                double v = [n isKindOfClass:[NSNumber class]] ? n.doubleValue : 0;
                if (v > peak) peak = v;
            }
            CGFloat gap = 1.0;
            CGFloat bw  = (w - gap * (bars - 1)) / (CGFloat)bars;
            if (bw < 1.0) { gap = 0.0; bw = w / (CGFloat)bars; }
            UIColor *on  = tint ?: [UIColor whiteColor];
            UIColor *off = [on colorWithAlphaComponent:0.22];
            for (NSInteger i = 0; i < bars; i++) {
                double v = 0;
                NSInteger from = i * 2;
                for (NSInteger k = from; k < from + 2; k++) {
                    if (k < (NSInteger)pts.count) {
                        NSNumber *n = pts[(NSUInteger)k];
                        if ([n isKindOfClass:[NSNumber class]] && n.doubleValue > v) v = n.doubleValue;
                    }
                }
                CGFloat ratio = (CGFloat)(v / peak);
                if (!(v > 0.03)) ratio = 0.06;
                CGFloat bh = MAX(1.5, ratio * h);
                CGRect rc = CGRectMake((CGFloat)i * (bw + gap), h - bh, bw, bh);
                UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:rc
                                                                 cornerRadius:MIN(bw / 2.0, 1.5)];
                [(v > 0.03 ? on : off) setFill];
                [p fill];
            }
        }];
    } @catch (NSException *e) {}
    return nil;
}

/// 生活指数取值。彩云有两处形状：
///   · `realtime.life_index.ultraviolet` → **对象** `{index,desc}`；
///   · `daily.life_index.carWashing`    → **数组** `[{date,index,desc}, …]`（按天）。
/// 统一按「先数组、后对象」处理。
static NSString *CACWeatherLifeDesc(id lifeIdx, NSString *key, NSInteger dayIdx) {
    if (![lifeIdx isKindOfClass:[NSDictionary class]]) return @"";
    id node = [(NSDictionary *)lifeIdx objectForKey:key];
    id item = nil;
    if ([node isKindOfClass:[NSArray class]]) {
        NSArray *a = (NSArray *)node;
        if (dayIdx >= 0 && dayIdx < (NSInteger)a.count) item = a[(NSUInteger)dayIdx];
    } else if (node) {
        item = node;
    }
    if (![item isKindOfClass:[NSDictionary class]]) return @"";
    NSString *d = CACWeatherStr((NSDictionary *)item, @"desc");
    return d ?: @"";
}

/// 取数组第 i 个元素（越界返回 nil），NSNumber / NSString 都能拿
static id CACWeatherArrObjAt(id arr, NSInteger i) {
    if (![arr isKindOfClass:[NSArray class]]) return nil;
    NSArray *a = (NSArray *)arr;
    if (i < 0 || i >= (NSInteger)a.count) return nil;
    return a[(NSUInteger)i];
}

#pragma mark - 锁屏检测（复用工程现成写法）

// 与 CACTimeHook 的 CACIsLockScreenVisible 同思路：SBLockScreenManager.sharedInstance.isLockScreenShowing。
// 非 SpringBoard 进程里该类不存在 → 直接返回 NO（天气模块只跑在 SpringBoard，无副作用）。
static BOOL CACWeatherLockScreenVisible(void) {
    @try {
        Class m = NSClassFromString(@"SBLockScreenManager");
        if (m) {
            SEL sShared = NSSelectorFromString(@"sharedInstance");
            SEL sLock   = NSSelectorFromString(@"isLockScreenShowing");
            if ([m respondsToSelector:sShared]) {
                id inst = ((id (*)(id, SEL))objc_msgSend)((id)m, sShared);
                if (inst && [inst respondsToSelector:sLock]) {
                    return ((BOOL (*)(id, SEL))objc_msgSend)(inst, sLock);
                }
            }
        }
    } @catch (NSException *e) {}
    return NO;
}

#pragma mark - 天气模块

@interface CACWeather () <UIGestureRecognizerDelegate>
- (void)cacApplyTemplate;
// ★ v0.9.75：三款新模板（定义在 cacTplDraw: 之后，提前声明避免 -Werror 的「找不到方法」）
- (void)cacTplDrawCaiyun:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg;
- (void)cacTplDrawRadar:(CGRect)b  k:(CGFloat)k fg:(UIColor *)fg;
- (void)cacTplDrawGauge:(CGRect)b  k:(CGFloat)k fg:(UIColor *)fg;
// ★ v0.9.80：明日天气块（大卡 / 极光 / 彩云共用；彩云的调用点在定义之前，必须先声明）
- (void)cacTplDrawTomorrow:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg compact:(BOOL)compact;
- (UIImage *)cacSymbolImageForCode:(NSInteger)code size:(CGFloat)size night:(BOOL)wantNight;
- (void)cacHideTemplateViews;
// ★ v0.9.88：L5「15 天」大卡（静态底 + 可滑动的 15 列长条）
- (void)cacTplDraw15DayBase:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg;
- (void)cacTplDraw15DayColumn:(CGRect)col index:(NSInteger)i k:(CGFloat)k fg:(UIColor *)fg;
- (UIImage *)cacTpl15DayStripImageWithSize:(CGSize)sz k:(CGFloat)k;
- (void)cacSetupDayScrollWithSize:(CGSize)sz k:(CGFloat)k key:(NSString *)key;
- (void)cacHideDayScroll;
@end

@implementation CACWeather {
    CACWeatherWindow *_win;
    UIView           *_box;
    UILabel          *_label;
    UIImageView      *_iconView;      // ★ 彩色天气图标（SF Symbols）
    UIPanGestureRecognizer *_pan;
    UILongPressGestureRecognizer *_longPress;   // ★ 长按打开天气 App
    UITapGestureRecognizer  *_tripleTap;    // ★ v0.9.41：三击关闭悬浮窗
    CGPoint          _savedCenter;      // 归一化坐标比例（0..1），跟屏幕尺寸解耦
    BOOL             _hasSaved;
    // ★ v0.9.38：拖动进行中 → 每拍的定位（cacPositionInHost:）直接跳过，
    //   否则每秒按预设位置回写 center，会把刚拖出来的位置打回去 = 「拖不动 / 一直弹回」。
    BOOL             _dragging;
    NSInteger        _prevPosH;
    NSInteger        _prevPosV;

    // 偏好缓存
    BOOL     _on;
    NSString *_city;
    NSInteger _posH;   // 0左 1中 2右
    NSInteger _posV;   // 0顶 1中 2底
    CGFloat  _marginX;
    CGFloat  _marginY;
    CGFloat  _fontSize;
    BOOL     _showIcon;
    BOOL     _showCity;
    BOOL     _showHumi;
    BOOL     _showWind;
    UIColor *_textColor;
    // ★ v0.9.71：文字颜色支持「纯色 / 多色渐变（2 色起，推荐 3 色以上）」。
    //   weatherTextColor 里用逗号分隔多个色值即可，例如 `#ff9a00,#ffffff,#00d2ff`。
    //   只有 1 个色值 = 纯色（与旧版行为完全一致）；>=2 个才走逐字渐变。
    NSArray<UIColor *> *_textColors;
    // ★ v0.9.82：颜色原串。一是给模板重绘缓存键做签名（改颜色立即重画，不用切模板），
    //   二是判断「颜色真的变了」才清缓存，避免每秒无谓重绘。
    NSString *_textColorRaw;
    BOOL     _transparent;
    CGFloat  _radius;
    NSInteger _refreshMin;
    BOOL     _lock;

    // ★ 轮次二新增偏好
    BOOL     _useFormat;     // 启用背景格式（按 DSL 自定义，否则用默认样式）
    NSString *_formatDSL;    // 天气格式代码
    BOOL     _showDistrict;  // 显示区县名称
    CGFloat  _upDown;        // 位置上下微调（叠加九宫格）
    CGFloat  _leftRight;     // 位置左右微调（叠加九宫格）
    CGFloat  _boxW;          // 整体宽度（0=自适应）
    CGFloat  _boxH;          // 整体高度（0=自适应）
    CGFloat  _lineSpacing;   // 行距
    NSInteger _align;        // 0居左 1居中 2居右
    BOOL     _hideOnLock;    // 锁屏隐藏显示
    BOOL     _debugBorder;   // 显示调试边框
    BOOL     _hideInApp;     // 仅在主屏幕显示（App 内隐藏天气图层）
    NSInteger _lpTarget;     // ★ 长按天气打开的目标：0=系统天气 1=墨迹天气 2=第三方
    NSString *_lpScheme;     // ★ 第三方天气 URL Scheme（lpTarget=2 时生效）

    // ★ v0.9.39
    BOOL     _landscape;     // 横屏显示模式（内容跟随设备旋转，相对用户身体保持正立）
    CGFloat  _rotAngle;      // 上面算出来的实际补偿角（0 / ±90°）：定位/夹边界时用来换宽高

    // ★ v0.9.41
    NSInteger _lineMode;      // 天气显示方式：0=一行显示  1=多行显示
    BOOL      _tripleTapClose;// 三击悬浮窗 = 关闭它（总开关，默认开）
    BOOL      _closedByTap;   // 已被三击关闭（内存态：respring 或「总开关关一下再开」即恢复）

    // ★ 本轮：GPS 定位（「获取定位」按钮写入经纬度，直接用坐标取天气，跳过城市地理编码）
    double   _gpsLat;        // GPS 纬度（>0 有效）
    double   _gpsLon;        // GPS 经度（>0 有效）
    NSString *_gpsCity;      // GPS 反查出的城市名（与 weatherCity 一致时走坐标取数）

    // 数据
    CACWeatherData *_data;
    NSString       *_cachedCity;   // 地理编码后解析出的城市名
    NSString       *_district;     // 省市/区县（admin2/admin1 较具体者）
    double         _cachedLat;
    double         _cachedLon;
    BOOL           _fetching;
    BOOL           _fetchFailed;   // ★ 取数失败标记（用于显示「获取失败」而非永久「加载中」）
    NSString      *_fetchErr;      // ★ v0.9.42：服务端给的错误原文（token 无效 / 额度耗尽…）

    // ★ v0.9.42：彩云天气数据源
    BOOL           _caiyunOn;      // 「启用彩云天气」开关
    NSString      *_caiyunToken;   // 彩云 Token（空 = 用内置示例 token）

    // ★ v0.9.56：位置解析重构（根除「定位一直不对 / 显示别的城市天气」）
    NSString      *_geoCity;       // 当前 _cachedLat/_cachedLon 是**为哪个位置身份**解析的
                                   //   （自动定位时 = 该城市名；手动城市时 = 输入的城市名）。
                                   //   ★ 判据一律用「用户输入的那个名字」，不用接口回显名
                                   //   （输入「温岭市」而接口回「温岭」会让判据永远不相等）。
    NSTimeInterval _lastTryTs;     // 上次真正发起取数的时间（限速闸，见 cacMaybeFetch）
    BOOL           _caiyunFellBack;// 本轮彩云失败已回落 open-meteo（避免同一次请求里反复回落）
    BOOL           _topUpRunning;  // ★ v0.9.90：「15 天」数据补足正在请求（防并发）
    NSInteger      _locMode;       // ★ 位置来源：0=自动定位（GPS/IP 坐标优先） 1=手动城市
    BOOL           _locFromGPS;    // ★ 当前坐标是不是来自 GPS/IP（用于「位置身份」比对）
    // ★ v0.9.56：双击打开彩云天气网页
    BOOL           _doubleTapEnabled;
    NSString      *_doubleTapURL;
    UITapGestureRecognizer *_doubleTap;

    // ★ v0.9.57：背景不透明度全局乘子 + 取数卡死自愈 + tweak 侧 IP 定位兜底
    CGFloat        _bgOpacity;     // 0.0~1.0，乘在「默认黑底 0.45」与「DSL 段背景色」之上
    NSTimeInterval _fetchStartTs;  // 本轮取数起始时间（超过 25 秒判定卡死，强制复位 _fetching）
    NSTimeInterval _lastIpTryTs;   // 上次 IP 定位尝试时间（限速闸 120 秒）
    BOOL           _ipLocating;    // IP 定位进行中

    // ★ v0.9.59：滚动播报新引擎（单行=逐条上滚轮播；多行=左右翻页）+ 整体缩放 + 四击语音播报
    BOOL           _scrollOn;        // 「滚动播报」总开关
    BOOL           _scrollTomorrow;  // 单行上滚轮播是否包含「明日」条目
    CGFloat        _scrollSpeed;     // 滚动速度（pt/秒；多行翻页间隔也由它推导）
    NSInteger      _bcDay;           // 多行翻页当前页：0=今日 1=明日
    CADisplayLink *_bcLink;          // 单行竖滚驱动（不用时立刻 invalidate，省电）
    CGFloat        _bcRollY;         // 竖滚相位（label 在卡片内的 y 偏移）
    NSString      *_bcSig;           // 竖滚指纹：相同则**保持相位**，每秒重排不闪回
    NSTimer       *_bcTimer;         // ★ v0.9.59：多行左右翻页定时器（按滚动速度推导间隔）
    CGFloat        _bcRollX;         // ★ v0.9.61：横向滚动相位（label 在卡片内的 x 偏移）
    BOOL           _bcHoriz;         // ★ v0.9.61：当前单行滚动是否横向（NO=竖向上滚 / YES=横向）
    NSInteger      _scrollDir;       // ★ v0.9.61：单行滚动方向 0=竖向上滚 1=横向(从左往右) 2=横向(从右往左)
    CACWeatherData*_mrData;          // 明日伪数据（供多行第 2 页渲染，渲染时临时替换 _data）
    UISwipeGestureRecognizer *_swipeL; // ★ v0.9.59：多行手动左滑翻页
    UISwipeGestureRecognizer *_swipeR; // ★ v0.9.59：多行手动右滑翻页
    AVSpeechSynthesizer *_synth;    // ★ v0.9.59：四击语音播报
    CGFloat        _scale;           // 整体缩放（1.0 = 与旧版逐像素一致）
    BOOL           _quadSpeak;       // 「四击语音播报」开关
    UITapGestureRecognizer *_quadTap;

    // ★ v0.9.62：五击吸附停靠（仿 FV 悬浮视频小图标靠边）
    BOOL               _dockEnabled; // 「五击停靠小图标」开关
    // ★ v0.9.92：数值顺序不能动（0/1/2 已经写进用户偏好），下边/自由只能追加在 3/4
    NSInteger          _dockPos;      // 0=上边 1=左边 2=右边 3=下边 4=自由悬浮
    BOOL               _docked;       // 当前是否已吸附停靠
    UIView            *_dockIcon;     // 停靠小图标（独立浮在窗口层，不被 _box 裁切）
    UILabel           *_dockLabel;    // 小图标内的「emoji\n温度」
    UITapGestureRecognizer *_dockTap;  // 点小图标 → 展开回卡片
    UITapGestureRecognizer *_quintTap; // 五击 → 停靠
    // ★ v0.9.80：双指缩放（只对模板 ≥3 生效；经典/微标/胶囊保持原样）
    UIPinchGestureRecognizer *_pinch;
    CGFloat                 _pinchBase;
    // ★ v0.9.81：是否已经自动停靠过一次。标记落盘后完全听用户的，不再自动收卡片。
    BOOL                    _dockSeen;

    // ★ v0.9.88：L5「15 天」大卡 —— 卡片底是静态图，15 列是一条可单指左右滑动的长条
    UIScrollView      *_dayScroll;    // 横向滚动容器（只在 tpl==13 时显示）
    UIImageView       *_dayStrip;     // 15 列拼成的长条图
    NSString          *_dayStripKey;  // 长条图缓存键（与整卡键同源）
    BOOL               _tplThumbMode; // 正在给设置页画缩略图（缩略图里没有滚动视图，直接画前几列）

    // ★ v0.9.72：天气卡片模板（0=经典 1=玻璃胶囊 2=小组件 3=大卡）
    NSInteger          _tpl;
    BOOL               _rainCard;    // 下雨时自动切「降水卡片」
    UIImageView       *_tplView;     // 模板整卡（Core Graphics 一次画成一张图）
    UIVisualEffectView *_tplBlur;    // 玻璃档的实时模糊底板
    NSString          *_tplKey;      // 重绘缓存键
    // ★ v0.9.63：停靠小图标「贴边半隐藏 + 可拖动」
    UIPanGestureRecognizer *_dockPan;   // 拖小图标（松手吸附最近的边）
    BOOL               _dockDragging;   // 拖动中：update 每拍别重定位覆盖手指
    CGFloat            _dockFrac;       // 沿边位置比例 0~1（<0 = 未拖动过 → 沿边居中）
    CGFloat            _dockHide;       // 贴边隐藏比例：0=整颗露出只贴边，0.5=半隐藏（默认）
    CGFloat            _dockFreeX;      // ★ v0.9.92：自由模式下的归一化坐标（<0 = 还没放过）
    CGFloat            _dockFreeY;
    UIView        *_speakBar;        // 播报气泡（仿彩云：白底圆角 + 浅绿圆形喇叭 + 黑字）
    UIView        *_speakCircle;     // 气泡左边的浅绿圆底
    UIImageView   *_speakIcon;       // 喇叭图标
    UILabel       *_speakLabel;
    NSUInteger     _speakToken;      // 连续四击时让上一个隐藏定时器失效

    // ★ v0.9.35：GPS 定位管理器（仅 SpringBoard 进程里真正发起）
    CLLocationManager *_locMgr;
    BOOL              _gpsReqPending;
    BOOL              _gpsTimedOut;
}

+ (instancetype)shared {
    static CACWeather *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _posH = 2; _posV = 0; _prevPosH = -1; _prevPosV = -1;
        _marginX = 12.0; _marginY = 50.0; _fontSize = 13.0; _radius = 8.0;
        _refreshMin = 15; _showIcon = YES; _showCity = YES;
        _city = @"北京";
        _align = 1; _useFormat = NO;
        [self cacLoadOrigin];
        [self cacSetupGPSObserver];
    }
    return self;
}

#pragma mark - 位置存取（拖动记忆）

/// ★ v0.9.46：**无条件**写日志。cacDbg: 开头有 `if (!_debugBorder) return;`
/// —— 没开「显示调试边框」就一行都不写盘，长按这种需要取证的事件绝不能走它。
/// （本轮排查就卡在这里：用户回传的日志里只有 [ftime]，天气模块一行都没有。）
- (void)cacAlways:(NSString *)fmt, ... {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [weather] %@\n",
                          [NSDate date], msg];
        NSString *path = @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.weather.log";
        // ★ v0.9.49：长按的「兜底枚举」在后台队列里也会写这条日志，必须加锁，
        //   否则两处同时 append 会串行交错、日志内容被写坏。
        @synchronized (@"cacWeatherLog") {
            NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
            if (fh) {
                [fh seekToEndOfFile];
                [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
                [fh closeFile];
            } else {
                [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
            }
        }
    } @catch (NSException *e) {}
}

- (void)cacLoadOrigin {
    _hasSaved = NO;
    @try {
        CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kCACOriginKey,
                                                        (__bridge CFStringRef)kCACDomain);
        NSString *s = (__bridge_transfer NSString *)v;
        if ([s isKindOfClass:[NSString class]]) {
            NSArray<NSString *> *p = [s componentsSeparatedByString:@","];
            if (p.count == 2) {
                _savedCenter = CGPointMake([p[0] doubleValue], [p[1] doubleValue]);
                _hasSaved = YES;
            }
        }
        // ★ v0.9.46 诊断：盘里到底存没存住（区分「没写进去」和「写了没读出来」）
        [self cacAlways:@"loadOrigin raw=%@ hasSaved=%d center=%.4f,%.4f",
            (s ? s : @"(nil)"), _hasSaved, _savedCenter.x, _savedCenter.y];
    } @catch (NSException *e) {}
}

- (void)cacSaveOrigin {
    @try {
        NSString *s = [NSString stringWithFormat:@"%.5f,%.5f", _savedCenter.x, _savedCenter.y];
        CFPreferencesSetAppValue((__bridge CFStringRef)kCACOriginKey,
                                 (__bridge CFStringRef)s,
                                 (__bridge CFStringRef)kCACDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
    } @catch (NSException *e) {}
}

+ (void)resetOrigin {
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)kCACOriginKey, NULL,
                                 (__bridge CFStringRef)kCACDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
    } @catch (NSException *e) {}
}

#pragma mark - 建/拆

- (UIWindowScene *)cacWindowScene {
    @try {
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]] &&
                sc.activationState == UISceneActivationStateForegroundActive) {
                return (UIWindowScene *)sc;
            }
        }
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]]) return (UIWindowScene *)sc;
        }
    } @catch (NSException *e) {}
    return nil;
}

- (void)cacBuildIfNeeded {
    if (_win && _box) return;
    if (!CACSharedProcessIsSpringBoard()) return;   // ★ 非桌面进程不建天气窗
    @try {
        UIWindowScene *ws = [self cacWindowScene];
        if (!ws) return;

        _win = [[CACWeatherWindow alloc] initWithWindowScene:ws];
        _win.frame = ws.coordinateSpace.bounds;
        // ★ 与时间层（画进状态栏窗口，UIWindowLevelStatusBar）保持一致，不再 +2 置顶
        _win.windowLevel = UIWindowLevelStatusBar;
        _win.backgroundColor = [UIColor clearColor];
        _win.rootViewController = [UIViewController new];
        // ★ v0.9.90：窗口 / 根视图尺寸对齐（根视图同时是拖动手势的挂载点和夹边界来源）
        CACFloatFitWindow(_win);
        _win.hidden = NO;

        _box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 120, 28)];
        _box.clipsToBounds = YES;
        _win.passView = _box;
        [_win.rootViewController.view addSubview:_box];

        _label = [[UILabel alloc] initWithFrame:_box.bounds];
        _label.textAlignment = NSTextAlignmentCenter;
        _label.numberOfLines = 0;
        _label.lineBreakMode = NSLineBreakByWordWrapping;
        _label.adjustsFontSizeToFitWidth = NO;
        [_box addSubview:_label];

        // ★ 彩色天气图标（SF Symbols 多色渲染），放在文字左侧
        _iconView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.userInteractionEnabled = NO;
        [_box addSubview:_iconView];

        // ★ v0.9.72：模板层（毛玻璃底板 + 整卡图片），默认隐藏，只有选了模板才用
        _tplBlur = [[UIVisualEffectView alloc] initWithEffect:
                    [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
        _tplBlur.hidden = YES;
        _tplBlur.userInteractionEnabled = NO;
        [_box addSubview:_tplBlur];

        _tplView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _tplView.contentMode = UIViewContentModeScaleToFill;
        _tplView.userInteractionEnabled = NO;
        _tplView.hidden = YES;
        _tplView.clipsToBounds = YES;
        [_box addSubview:_tplView];

        _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(cacPan:)];
        // ★ v0.9.88：起点落在「15 天」滚动条上时不接管拖动，让 UIScrollView 自己滑
        //   （否则单指一滑就是拖卡片，永远滚不动那 15 天）。
        _pan.delegate = self;
        [_box addGestureRecognizer:_pan];

        // ★ 长按天气悬浮窗 → 打开天气 App（与拖动互斥：长按时不触发拖动）
        _longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(cacLongPress:)];
        _longPress.minimumPressDuration = 0.6;
        [_pan requireGestureRecognizerToFail:_longPress];
        [_box addGestureRecognizer:_longPress];

        // ★ v0.9.41：三击 → 关闭当前悬浮窗。
        //   与拖动 / 长按天然互斥：拖动有位移、长按要按住不动、三击是「快速点三下」，
        //   系统手势仲裁会各自判定，不会互相误触。
        _tripleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacTripleTap:)];
        _tripleTap.numberOfTapsRequired    = 3;
        _tripleTap.numberOfTouchesRequired = 1;
        [_box addGestureRecognizer:_tripleTap];

        // ★ v0.9.56：双击 → 打开彩云天气网页（默认 https://caiyunapp.com/h5/）。
        //   与三击的仲裁：双击要求「三击先失败」才轮到它 ——
        //   连点三下时三击先满足（关窗），连点两下时三击数不够自然失败、双击接手（开网页）。
        //   少了这行 requireGestureRecognizerToFail，双击会被三击的等待窗口拖慢甚至抢走。
        _doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacDoubleTap:)];
        _doubleTap.numberOfTapsRequired    = 2;
        _doubleTap.numberOfTouchesRequired = 1;
        [_doubleTap requireGestureRecognizerToFail:_tripleTap];
        [_box addGestureRecognizer:_doubleTap];

        // ★ v0.9.58：四击 → 语音播报气泡。
        //   与既有手势链的仲裁：四击 > 三击 > 双击 ——
        //   三击要求「四击先失败」（[_tripleTap requireGestureRecognizerToFail:_quadTap]），
        //   双击又要求三击先失败，所以连点 4/3/2 下分别只命中一个。
        //   ★ 代价：四击存在时，三击/双击都要多等一个连击间隔才判定（与 v0.9.54 四击关时间窗同一个取舍）。
        _quadTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacQuadTap:)];
        _quadTap.numberOfTapsRequired    = 4;
        _quadTap.numberOfTouchesRequired = 1;
        [_box addGestureRecognizer:_quadTap];
        [_tripleTap requireGestureRecognizerToFail:_quadTap];

        // ★ v0.9.59：多行「左右翻页」手动滑动（自动翻页由 timer 负责；这里只管手动）。
        //   与拖动(_pan)可共存：快速横滑命中这里翻页，按住拖动仍由 _pan 移动窗口。
        _swipeL = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(cacSwipe:)];
        _swipeL.direction = UISwipeGestureRecognizerDirectionLeft;
        [_box addGestureRecognizer:_swipeL];
        _swipeR = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(cacSwipe:)];
        _swipeR.direction = UISwipeGestureRecognizerDirectionRight;
        [_box addGestureRecognizer:_swipeR];

        // ★ v0.9.62：五击 → 吸附停靠小图标（需开启「五击停靠」开关）。仲裁链：五击 > 四击 > 三击 > 双击，
        //   所以 _quadTap 要求「五击先失败」才判定，连点 5 下时四击自然失败、五击接手。
        _quintTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacQuintTap:)];
        _quintTap.numberOfTapsRequired    = 5;
        _quintTap.numberOfTouchesRequired = 1;
        [_box addGestureRecognizer:_quintTap];
        [_quadTap requireGestureRecognizerToFail:_quintTap];

        // ★ v0.9.80：双指缩放悬浮卡片。与单指拖动(_pan)天然分离 ——
        //   这里把 _pan 限制成 1 指，否则两指按下时拖动和缩放会同时开工，卡片会「边缩边跑」。
        _pan.maximumNumberOfTouches = 1;
        _pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(cacPinch:)];
        [_box addGestureRecognizer:_pinch];

        // ★ v0.9.62：吸附小图标（停靠态显示，点击展开回卡片）。独立浮在窗口层，
        //   不被 _box 的 clipsToBounds 裁切；由 CACWeatherWindow.passView2 放行触摸。
        _dockIcon = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 46, 46)];
        _dockIcon.hidden = YES;
        _dockIcon.layer.cornerRadius = 23.0;
        _dockIcon.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.5];
        _dockIcon.clipsToBounds = YES;
        _dockIcon.userInteractionEnabled = YES;
        [_win.rootViewController.view addSubview:_dockIcon];
        _win.passView2 = _dockIcon;
        _dockLabel = [[UILabel alloc] initWithFrame:_dockIcon.bounds];
        _dockLabel.numberOfLines = 2;
        _dockLabel.textAlignment = NSTextAlignmentCenter;
        _dockLabel.textColor = [UIColor whiteColor];
        _dockLabel.font = [UIFont systemFontOfSize:14];
        _dockLabel.lineBreakMode = NSLineBreakByClipping;
        [_dockIcon addSubview:_dockLabel];
        _dockTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacDockTap:)];
        [_dockIcon addGestureRecognizer:_dockTap];

        // ★ v0.9.63：小图标可拖动 —— 松手自动吸附到最近的边（上/左/右），沿边位置记进偏好。
        //   _dockTap 要求「拖动先失败」才判定：挪一点点不会误判成「点击展开」。
        _dockPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(cacDockPan:)];
        _dockPan.minimumNumberOfTouches = 1;
        _dockPan.maximumNumberOfTouches = 1;
        [_dockIcon addGestureRecognizer:_dockPan];
        [_dockTap requireGestureRecognizerToFail:_dockPan];

        // ★ v0.9.63：贴边「半隐藏」时有一半在窗口外 —— 宿主视图绝不能裁切，
        //   否则看到的是被切掉半颗的圆（而不是一颗完整圆只露出一半）。
        _win.rootViewController.view.clipsToBounds = NO;

        // ★ v0.9.58：播报气泡 —— 仿彩云天气那条通知（白底圆角 + 浅绿圆形喇叭 + 黑字）。
        //   ★ 它**不能**放进 _box：_box 开了 clipsToBounds（跑马灯要裁切），气泡要显示在卡片**外面**（上方）。
        //   ★ 也不能吃触摸：userInteractionEnabled=NO，且 CACWeatherWindow.hitTest 只放行 _box 子树，
        //     所以它在窗口层天然穿透，不会挡住拖动 / 手势。
        [self cacBuildSpeakBar];

        // ★ v0.9.39：设备方向一变立刻重排（否则最多要等下一个 1s tick，看着像没跟上）。
        //   先 remove 再 add：窗口可能被拆掉重建，避免观察者越挂越多（self 是单例，不会泄漏）。
        CACFloatEnsureOrientationNotifications();
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:UIDeviceOrientationDidChangeNotification
                                                      object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(cacOrientationChanged:)
                                                     name:UIDeviceOrientationDidChangeNotification
                                                   object:nil];
    } @catch (NSException *e) {
        _win = nil; _box = nil; _label = nil;
    }
}

/// ★ v0.9.39：设备方向变化 → 立刻重排（横屏显示模式下把内容转正 + 重新夹回屏内）
- (void)cacOrientationChanged:(NSNotification *)note {
    @try { [self update]; } @catch (NSException *e) {}
}

- (void)teardown {
    @try {
        // ★ v0.9.39：窗口拆了就把设备方向观察者摘掉（重建时会重新挂）
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:UIDeviceOrientationDidChangeNotification
                                                      object:nil];
        if (_label) [_label removeFromSuperview];
        if (_box)   [_box removeFromSuperview];
        if (_dockIcon) [_dockIcon removeFromSuperview];
        if (_win)   _win.hidden = YES;
    } @catch (NSException *e) {}
    [self cacStopBroadcast];    // ★ v0.9.59：窗口拆了必须停竖滚 link + 翻页 timer，否则会一直空转
    if (_synth) { [_synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate]; _synth = nil; }
    _speakToken++;              // ★ v0.9.58：让上一个「4 秒后隐藏气泡」的定时器失效
    if (_speakBar) { [_speakBar removeFromSuperview]; }
    _speakBar = nil; _speakCircle = nil; _speakIcon = nil; _speakLabel = nil;
    _label = nil; _box = nil; _win = nil;
    _dockIcon = nil; _dockLabel = nil; _dockTap = nil; _quintTap = nil;
    _dockPan = nil; _dockDragging = NO;   // ★ v0.9.63
    _tripleTap = nil;
    _doubleTap = nil;
    _quadTap   = nil;
    _dragging = NO;   // ★ v0.9.38：窗口拆了就别再认为「拖动中」，否则定位会被永久跳过
    _rotAngle = 0.0;  // ★ v0.9.39：新窗口默认不旋转
    _closedByTap = NO; // ★ v0.9.41：拆窗即复位 —— 总开关关一下再开就能恢复显示
}

#pragma mark - 调试日志（仅「显示调试边框」开启时写文件，便于排查天气不显示）

- (void)cacDbg:(NSString *)fmt, ... {
    if (!_debugBorder) return;
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ %@\n",
                          [NSDate date], msg];
        NSString *path = @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.weather.log";
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
        if (fh) {
            [fh seekToEndOfFile];
            [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [fh closeFile];
        } else {
            [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        }
    } @catch (NSException *e) {}
}

#pragma mark - 拖动

- (void)cacPan:(UIPanGestureRecognizer *)g {
    @try {
        if (_lock) {                       // 位置锁定
            _dragging = NO;
            return;
        }
        UIView *host = _box.superview;
        if (!host) return;

        // ★ v0.9.96：夹边界用屏幕矩形（窗口是 812×812 的正方形，拿宿主当屏幕会拖到屏幕外）
        CGSize scrSz = CACFloatScreenRect(_win).size;
        if (scrSz.width < 1 || scrSz.height < 1) scrSz = host.bounds.size;
        CGFloat W = scrSz.width, H = scrSz.height;
        if (W < 1 || H < 1) return;

        if (g.state == UIGestureRecognizerStateBegan) _dragging = YES;

        // ★ v0.9.38：改为**增量式**（设备上已验证可拖的悬浮球就是这个写法）。
        //   老写法 `_panStart + translation` 是绝对位移：中途有别的代码动过 _box.center 就算错。
        CGPoint t = [g translationInView:host];
        [g setTranslation:CGPointZero inView:host];
        CGPoint c = CGPointMake(_box.center.x + t.x, _box.center.y + t.y);

        // ★ v0.9.39：旋转 90° 后视觉宽高互换，夹边界按视觉尺寸算
        CGFloat vw = _box.bounds.size.width, vh = _box.bounds.size.height;
        if (fabs(_rotAngle) > 0.01) { CGFloat tt = vw; vw = vh; vh = tt; }
        CGFloat hw = vw / 2.0, hh = vh / 2.0;
        if (c.x < hw) c.x = hw;
        if (c.x > W - hw) c.x = W - hw;
        if (c.y < hh + 20) c.y = hh + 20;
        if (c.y > H - hh) c.y = H - hh;
        _box.center = c;

        // ★ 每一拍都记住位置（手势被打断也不白拖）
        _savedCenter = CGPointMake(c.x / W, c.y / H);
        _hasSaved = YES;

        if (g.state == UIGestureRecognizerStateEnded ||
            g.state == UIGestureRecognizerStateCancelled ||
            g.state == UIGestureRecognizerStateFailed) {
            _dragging = NO;
            [self cacSaveOrigin];
        }
    } @catch (NSException *e) {}
}

#pragma mark - 长按打开天气 App（v0.9.47：Scheme 失败 → 按包名枚举兜底）

// ★ v0.9.47：`caiyunweather://` 只是网上「例如」的写法，实测用户装的彩云天气
//   （真实 bundle id = net.colorfulclouds.app）根本没注册它 → openURL 静默失败，
//   表现就是「系统天气能开、选彩云点不动」。所以 Scheme 只当快路径，全失败后
//   用 LSApplicationWorkspace 枚举已装 App、按 bundle id 直接拉起（不依赖 Scheme 注册）。

static id cacLSWorkspace(void) {
    Class cls = NSClassFromString(@"LSApplicationWorkspace");
    if (!cls) return nil;
    SEL s = NSSelectorFromString(@"defaultWorkspace");
    if (![cls respondsToSelector:s]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)((id)cls, s);
}

static NSArray *cacInstalledAppProxies(void) {
    id w = cacLSWorkspace();
    if (!w) return nil;
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *name in @[@"allInstalledApplications", @"allApplications"]) {
        SEL s = NSSelectorFromString(name);
        if (![w respondsToSelector:s]) continue;
        id arr = ((id (*)(id, SEL))objc_msgSend)(w, s);
        if ([arr isKindOfClass:[NSArray class]]) [out addObjectsFromArray:(NSArray *)arr];
    }
    return out.count ? out : nil;
}

static NSString *cacProxyString(id p, NSString *selName) {
    SEL s = NSSelectorFromString(selName);
    if (![p respondsToSelector:s]) return nil;
    id v = ((id (*)(id, SEL))objc_msgSend)(p, s);
    return [v isKindOfClass:[NSString class]] ? (NSString *)v : nil;
}

/// 在已安装 App 里按关键字（包名 / 显示名）找 bundle id，去重。
/// ⚠️ 这个函数要遍历设备上**全部**已装 App（几百个），真机上要好几秒 ——
///    只能从后台队列调用，绝不能挡在长按/主线程的必经路径上。
static NSArray<NSString *> *cacFindBundleIDs(NSArray<NSString *> *keys) {
    NSMutableArray *hits = [NSMutableArray array];
    for (id p in cacInstalledAppProxies()) {
        @try {
            NSString *bid = cacProxyString(p, @"bundleIdentifier");
            NSString *nm  = cacProxyString(p, @"itemName");
            if (nm.length == 0) nm = cacProxyString(p, @"localizedName");
            NSString *hay = [NSString stringWithFormat:@"%@|%@", bid ?: @"", nm ?: @""];
            for (NSString *k in keys) {
                if ([hay rangeOfString:k options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
                if (bid.length && ![hits containsObject:bid]) [hits addObject:bid];
                break;
            }
        } @catch (NSException *e) {}
    }
    return hits;
}

static BOOL cacOpenAppByBundleID(NSString *bid) {
    id w = cacLSWorkspace();
    if (!w || bid.length == 0) return NO;
    SEL s = NSSelectorFromString(@"openApplicationWithBundleID:");
    if (![w respondsToSelector:s]) return NO;
    @try { return ((BOOL (*)(id, SEL, id))objc_msgSend)(w, s, bid); }
    @catch (NSException *e) { return NO; }
}

#pragma mark - ★ v0.9.49 长按提速：把「枚举几百个 App」挪出常见路径

//  用户实测：长按选彩云天气后要**等 15 秒左右**才打开。
//  原因有两条，都在原实现里：
//    ① `caiyunweather://weather` / `://` / `caiyunapp://` 三个串都没被注册，
//       而 `openURL:` 打**未注册**的 scheme 时回调回来得很慢（几秒），三个串串起来十几秒；
//    ② 三个串都失败后走全量枚举（几百个 App，还调 localizedName）。
//  现在：canOpenURL 预筛掉 ①；「已知包名直连 + 解析结果持久化缓存」把 ② 变成一次性成本。

/// 解析出来的「关键字 → bundle id」缓存键
static NSString *cacBidCacheKey(NSArray<NSString *> *keys) {
    return [[keys componentsJoinedByString:@"|"] lowercaseString];
}

/// 上次为这组关键字解析出的 bundle id（写进偏好，respring / 重装插件后仍在）
static NSString *cacCachedBid(NSArray<NSString *> *keys) {
    NSString *k = cacBidCacheKey(keys);
    if (k.length == 0) return nil;
    @try {
        NSString *s = (__bridge_transfer NSString *)CFPreferencesCopyAppValue(
            (__bridge CFStringRef)[@"weatherBid_" stringByAppendingString:k],
            (__bridge CFStringRef)kCACDomain);
        return ([s isKindOfClass:[NSString class]] && s.length) ? s : nil;
    } @catch (NSException *e) {}
    return nil;
}

static void cacRememberBid(NSArray<NSString *> *keys, NSString *bid) {
    if (![bid isKindOfClass:[NSString class]] || bid.length == 0) return;
    NSString *k = cacBidCacheKey(keys);
    if (k.length == 0) return;
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)[@"weatherBid_" stringByAppendingString:k],
                                 (__bridge CFPropertyListRef)bid,
                                 (__bridge CFStringRef)kCACDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
    } @catch (NSException *e) {}
}

/// 写死的已知包名（试错成本只是一次 XPC，毫秒级）。
/// 目的：常见 App 第一次长按就能直连，不必先枚举一遍。
static NSArray<NSString *> *cacKnownBIDs(NSArray<NSString *> *keys) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *k in keys) {
        NSString *lk = [k lowercaseString];
        if ([lk containsString:@"colorfulclouds"] || [lk containsString:@"caiyun"] ||
            [k containsString:@"彩云"]) {
            [out addObjectsFromArray:@[@"net.colorfulclouds.app", @"com.colorfulclouds.weather"]];
        } else if ([lk containsString:@"moji"] || [k containsString:@"墨迹"]) {
            [out addObjectsFromArray:@[@"com.moji.mjweather", @"com.moji.MojiWeather"]];
        }
    }
    return out;
}

/// 兜底：按关键字找 bundle id 再拉起。三条路按「从快到慢」排：
///   ① 上次解析出来的（跨 respring）→ ② 写死的已知包名 → ③ 才枚举（放后台队列）
- (void)cacOpenByKeys:(NSArray<NSString *> *)keys label:(NSString *)label {
    NSMutableArray<NSString *> *tries = [NSMutableArray array];
    NSString *cached = cacCachedBid(keys);
    if (cached.length) [tries addObject:cached];
    for (NSString *b in cacKnownBIDs(keys)) if (![tries containsObject:b]) [tries addObject:b];

    for (NSString *bid in tries) {
        BOOL ok = cacOpenAppByBundleID(bid);
        [self cacAlways:@"[%@] 已知包名 %@ → %@", label, bid, ok ? @"OK" : @"失败"];
        if (ok) { cacRememberBid(keys, bid); return; }
    }

    // ★ 真枚举很慢（几百个 App）→ 必须丢后台，否则会卡住 SpringBoard 主线程
    [self cacAlways:@"[%@] 已知包名都不行 → 后台枚举已装 App（这一次会慢几秒，之后走缓存）", label];
    __weak typeof(self) w = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<NSString *> *bids = cacFindBundleIDs(keys);
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(w) ss = w;
            if (!ss) return;
            [ss cacAlways:@"[%@] 枚举到 %lu 个 bid=%@", label, (unsigned long)bids.count,
                          bids.count ? [bids componentsJoinedByString:@","] : @"(无)"];
            for (NSString *bid in bids) {
                BOOL ok = cacOpenAppByBundleID(bid);
                [ss cacAlways:@"[%@] 兜底 openApplicationWithBundleID %@ → %@",
                              label, bid, ok ? @"OK" : @"失败"];
                if (ok) { cacRememberBid(keys, bid); return; }
            }
        });
    });
}

/// 依次试 scheme，全失败后走 cacOpenByKeys: 兜底。
/// ★ `canOpenURL:` 预筛是关键：未注册的 scheme 会被直接跳过，
///   避免 `openURL:` 每个都拖几秒才回调（这就是「15 秒」的元凶之一）。
- (void)cacOpenSchemes:(NSArray<NSString *> *)schemes idx:(NSUInteger)i
                  keys:(NSArray<NSString *> *)keys label:(NSString *)label {
    if (i < schemes.count) {
        NSString *s = schemes[i];
        NSURL *u = [NSURL URLWithString:s];
        if (!u || ![[UIApplication sharedApplication] canOpenURL:u]) {
            [self cacAlways:@"[%@] scheme 未注册，跳过 %@", label, s];
            [self cacOpenSchemes:schemes idx:i + 1 keys:keys label:label];
            return;
        }
        [self cacAlways:@"[%@] 试 scheme=%@", label, s];
        [[UIApplication sharedApplication] openURL:u options:@{}
          completionHandler:^(BOOL ok) {
            if (ok) { [self cacAlways:@"[%@] openURL OK scheme=%@", label, s]; return; }
            [self cacAlways:@"[%@] openURL 失败 scheme=%@", label, s];
            [self cacOpenSchemes:schemes idx:i + 1 keys:keys label:label];
        }];
        return;
    }
    [self cacOpenByKeys:keys label:label];
}

/// 彩云天气专用。★ v0.9.49：**先按包名直连**（一次 XPC，毫秒级），
/// 不行再试 scheme，最后才枚举 —— 顺序反过来就是用户抱怨的「等 15 秒」。
- (void)cacOpenCaiyun {
    NSArray<NSString *> *keys = @[@"colorfulclouds", @"彩云", @"caiyun"];
    NSString *bid = cacCachedBid(keys);
    if (bid.length == 0) bid = @"net.colorfulclouds.app";
    if (cacOpenAppByBundleID(bid)) {
        [self cacAlways:@"[caiyun] 包名直连 %@ → OK", bid];
        cacRememberBid(keys, bid);
        return;
    }
    [self cacAlways:@"[caiyun] 包名直连 %@ 失败，改试 scheme", bid];
    [self cacOpenSchemes:@[@"caiyunweather://weather", @"caiyunweather://", @"caiyunapp://"]
                     idx:0 keys:keys label:@"caiyun"];
}

/// ★ v0.9.48 第三方（自定义）：用户填的那一格到底填了什么，四种都认 ——
///   ① `xxx://path`（完整 Scheme）  ② 裸 `xxx://`
///   ③ 包名 `net.colorfulclouds.app`  ④ App 名（如「彩云天气」）
///   ★ v0.9.49：③ 先按包名直连（毫秒级），失败才退回按名称枚举。
- (void)cacOpenCustom {
    NSString *raw = [_lpScheme stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (raw.length == 0) { [self cacAlways:@"[custom] 没填 URL Scheme / 包名，放弃"]; return; }

    NSRange r = [raw rangeOfString:@"://"];
    if (r.location == NSNotFound) {
        // 只有字母数字 . - _ → 大概率是包名，直接按包名拉起
        NSCharacterSet *okset = [NSCharacterSet characterSetWithCharactersInString:
                                 @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_"];
        if ([raw rangeOfCharacterFromSet:[okset invertedSet]].location == NSNotFound) {
            [self cacAlways:@"[custom] 当作包名直连：%@", raw];
            if (cacOpenAppByBundleID(raw)) {
                [self cacAlways:@"[custom] 包名直连 %@ → OK", raw];
                return;
            }
            [self cacAlways:@"[custom] 包名直连 %@ 失败", raw];
        }
        [self cacAlways:@"[custom] 按包名/App 名枚举：%@", raw];
        [self cacOpenByKeys:@[raw] label:@"custom"];
        return;
    }
    NSString *bare = [raw substringToIndex:r.location + 3];   // "caiyunweather://"
    NSString *word = [raw substringToIndex:r.location];       // "caiyunweather"
    NSArray<NSString *> *cands = [raw isEqualToString:bare] ? @[raw] : @[raw, bare];
    [self cacOpenSchemes:cands idx:0
                    keys:(word.length ? @[word] : @[])
                   label:@"custom"];
}

- (void)cacLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    @try {
        // 彩云走「包名直连 → scheme → 枚举」专用通道
        if (_lpTarget == 3) { [self cacOpenCaiyun]; return; }
        // 第三方是用户自己填的串，Scheme / 包名 / App 名都认
        if (_lpTarget == 2) { [self cacOpenCustom]; return; }

        NSString *scheme = nil;
        switch (_lpTarget) {
            case 1:  scheme = @"mojiweather://";  break;   // 墨迹天气
            default: scheme = @"weather://";       break;   // 系统天气
        }
        [self cacAlways:@"longpress: target=%ld scheme=%@", (long)_lpTarget, (scheme ? scheme : @"(空)")];
        if (scheme.length == 0) { [self cacAlways:@"longpress: 无 scheme，放弃"]; return; }
        NSURL *u = [NSURL URLWithString:scheme];
        if (!u) { [self cacAlways:@"longpress: URL 非法 scheme=%@", scheme]; return; }
        [[UIApplication sharedApplication] openURL:u options:@{}
          completionHandler:^(BOOL opened) {
            if (opened) { [self cacAlways:@"longpress: openURL OK scheme=%@", scheme]; return; }
            [self cacAlways:@"longpress: openURL 失败 scheme=%@（App 未装 / Scheme 未注册？）", scheme];
            // 墨迹天气兜底：按包名直连 / 枚举
            if (_lpTarget == 1) [self cacOpenByKeys:@[@"moji", @"墨迹"] label:@"moji"];
        }];
    } @catch (NSException *e) {}
}

#pragma mark - 三击关闭悬浮窗（★ v0.9.41）

/// 三击悬浮窗 → 关掉它（直到 respring，或到设置里把「显示天气」总开关关一下再开）。
/// 之所以不写进偏好：写盘会让它**跨 respring 一直消失**，用户会以为插件坏了；
/// 内存态的收益是「注销一次就回来」，代价只是「换了个开关才回来」，更好排查。
- (void)cacTripleTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateRecognized) return;
    @try {
        if (!_tripleTapClose) return;
        _closedByTap = YES;
        if (_box) _box.hidden = YES;
        if (_win) _win.hidden = YES;
        [self cacDbg:@"triple-tap: 已关闭天气悬浮窗（respring 或总开关关一下再开即恢复）"];
    } @catch (NSException *e) {}
}

#pragma mark - 双击打开彩云天气网页（★ v0.9.56）

/// 双击悬浮窗 → 打开彩云天气网页版（默认 https://caiyunapp.com/h5/）。
/// 网址可在设置里改（weatherDoubleTapURL）；只填域名（没写 ://）会自动补 https://。
- (void)cacDoubleTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateRecognized) return;
    if (!_doubleTapEnabled) return;
    @try {
        NSString *raw = [( _doubleTapURL ?: @"" ) stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (raw.length == 0) raw = kCACWeatherDoubleTapURLDefault;
        if ([raw rangeOfString:@"://"].location == NSNotFound)   // 用户可能只填了 caiyunapp.com/h5/
            raw = [@"https://" stringByAppendingString:raw];
        NSURL *u = [NSURL URLWithString:raw];
        if (!u) { [self cacAlways:@"[dbltap] URL 非法：%@", raw]; return; }
        [self cacAlways:@"[dbltap] 打开 %@", raw];
        [[UIApplication sharedApplication] openURL:u options:@{}
          completionHandler:^(BOOL ok) {
            if (!ok) [self cacAlways:@"[dbltap] openURL 失败：%@", raw];
        }];
    } @catch (NSException *e) {}
}

#pragma mark - 偏好

- (void)reloadFromPrefs {
    @try {
        _on        = [CACPrefs boolForKey:@"isShowWeather"    def:NO];
        _city      = [[CACPrefs stringForKey:@"weatherCity"   def:@"北京"] copy];
        if (_city.length == 0) _city = @"北京";   // ★ 城市为空时退回默认，避免永远取不到数
        _posH      = [CACPrefs intForKey:@"weatherPosH"       def:2];
        _posV      = [CACPrefs intForKey:@"weatherPosV"       def:0];
        _marginX   = [CACPrefs floatForKey:@"weatherMarginX"  def:12];
        _marginY   = [CACPrefs floatForKey:@"weatherMarginY"  def:50];
        _fontSize  = [CACPrefs floatForKey:@"weatherFontSize" def:13];
        _showIcon  = [CACPrefs boolForKey:@"weatherShowIcon"  def:YES];
        _showCity  = [CACPrefs boolForKey:@"weatherShowCity"  def:YES];
        _showHumi  = [CACPrefs boolForKey:@"weatherShowHumi"  def:NO];
        _showWind  = [CACPrefs boolForKey:@"weatherShowWind"  def:NO];
        // ★ v0.9.71：文字颜色支持 `#fff` 或 `#ff9a00,#ffffff,#00d2ff`（2 色起逐字渐变）。
        //   只有 1 个色值时 _textColors.count == 1，渲染路径与旧版完全一致。
        // ★ v0.9.82：颜色串本身也要记下来 —— 模板整卡是「一次画成一张 PNG」的，
        //   重绘缓存键里不带颜色就会出现「设置里改了色、卡片要到切模板才变」。
        NSString *colorRaw = [CACPrefs stringForKey:@"weatherTextColor" def:@"#ffffff"];
        if (![colorRaw isKindOfClass:[NSString class]] || colorRaw.length == 0) colorRaw = @"#ffffff";
        BOOL colorChanged = (_textColorRaw != nil && ![colorRaw isEqualToString:_textColorRaw]);
        _textColorRaw = [colorRaw copy];
        _textColors = CACWeatherColorList(colorRaw);
        if (_textColors.count == 0) _textColors = @[[UIColor whiteColor]];
        _textColor  = _textColors.firstObject ?: [UIColor whiteColor];
        if (colorChanged) _tplKey = nil;   // 强制下一帧重画（不用切模板）
        _transparent = [CACPrefs boolForKey:@"weatherTransparent" def:NO];
        _radius    = [CACPrefs floatForKey:@"weatherRadius"   def:8];
        // ★ v0.9.57：悬浮窗背景不透明度（滑块 0~100，默认 100 = 完全保持模板/默认设定）。
        //   语义是**乘子**：最终 alpha = 原值 × (滑块/100)。
        //   默认 100 保证「不动滑块 = 观感与旧版逐像素一致」，往左滑才越来越透。
        {
            CGFloat bo = [CACPrefs floatForKey:@"weatherBgOpacity" def:100];
            if (bo < 0)   bo = 0;
            if (bo > 100) bo = 100;
            _bgOpacity = bo / 100.0;
        }
        _refreshMin = [CACPrefs intForKey:@"weatherRefreshMin" def:15];
        _lock      = [CACPrefs boolForKey:@"weatherLock"      def:NO];

        // ★ 轮次二新增
        _useFormat    = [CACPrefs boolForKey:@"weatherUseFormat"    def:NO];
        _formatDSL    = [[CACPrefs stringForKey:@"weatherFormatDSL" def:kCACWeatherDSLDefault] copy];
        _showDistrict = [CACPrefs boolForKey:@"weatherShowDistrict" def:NO];
        _upDown       = [CACPrefs floatForKey:@"weatherUpDown"      def:0];
        _leftRight    = [CACPrefs floatForKey:@"weatherLeftRight"   def:0];
        _boxW         = [CACPrefs floatForKey:@"weatherBoxW"        def:0];
        _boxH         = [CACPrefs floatForKey:@"weatherBoxH"        def:0];
        _lineSpacing  = [CACPrefs floatForKey:@"weatherLineSpacing" def:0];
        _align        = [CACPrefs intForKey:@"weatherAlign"          def:1];
        _hideOnLock   = [CACPrefs boolForKey:@"weatherHideOnLock"   def:NO];
        _debugBorder  = [CACPrefs boolForKey:@"weatherDebugBorder"  def:NO];
        // ★ 「仅在桌面显示」默认 YES。判据是「**前台有没有 App**」（不是「本进程是不是 App」），
        //   理由见 CACFloatingShared.h —— 天气窗只跑在 SpringBoard，老判据恒为假、开关形同虚设。
        _hideInApp    = [CACPrefs boolForKey:@"weatherHideInApp"    def:YES];

        // ★ v0.9.39：横屏显示模式（开启后内容跟随设备物理方向旋转，横着拿也能正着看）
        _landscape    = [CACPrefs boolForKey:@"weatherLandscape"    def:NO];

        // ★ v0.9.41：显示方式（一行 / 多行）+ 三击关闭
        // ★ v0.9.73：卡片模板改走**新键 `weatherTplStyle`（0~9）**。
        //   为什么换键：v0.9.72 用的是 weatherTpl 的 0~3，而「10 款模板」编号必然撞车
        //   （老的 1=胶囊 与新编号 1=微标 无法区分）→ 直接换新键，老值只当迁移来源。
        //   0 经典 / 1 S1微标 / 2 S2玻璃胶囊 / 3 S3情报流 / 4 M1小组件 /
        //   5 M2双栏 / 6 M3逐小时 / 7 L1大卡 / 8 L2极光 / 9（黑白，v0.9.81 已删除 → 回落 0）
        //   ★ v0.9.75 追加：10 彩云主界面 / 11 降水雷达 / 12 仪表三环
        {
            // 只有「新键真的没被写过」时才看老键。
            // 不能用 intForKey:def:-1 判：0（经典）是合法值，读出来分不清「没写过」和「选了经典」。
            NSInteger st = 2;                       // 全新安装默认 S2 玻璃胶囊（单行、不挡视线）
            if ([CACPrefs hasKey:@"weatherTplStyle"]) {
                st = [CACPrefs intForKey:@"weatherTplStyle" def:2];
            } else if ([CACPrefs hasKey:@"weatherTpl"]) {
                switch ([CACPrefs intForKey:@"weatherTpl" def:0]) {
                    case 1:  st = 2; break;   // 旧「玻璃胶囊」→ S2
                    case 2:  st = 4; break;   // 旧「小组件」  → M1
                    case 3:  st = 7; break;   // 旧「大卡」    → L1
                    default: st = 0; break;   // 旧「经典样式」→ 经典
                }
            }
            if (st < 0 || st > 13) st = 2;      // ★ v0.9.88：13 = 15 天卡
            if (st == 9) st = 0;          // ★ v0.9.81：黑白模板已删除 → 老用户回落「经典」
            _tpl = st;
        }
        _rainCard       = [CACPrefs boolForKey:@"weatherRainCard"      def:YES];
        _lineMode       = [CACPrefs intForKey:@"weatherLineMode"       def:0];
        if (_lineMode != 1) _lineMode = 0;          // 0=一行（默认） 1=多行
        _bcDay = 0;                                 // ★ v0.9.59：重置翻页到第 1 页（今日）
        _tripleTapClose = [CACPrefs boolForKey:@"weatherTripleTapClose" def:NO];
        // 关掉「三击关闭」这个开关 = 立刻恢复被关掉的悬浮窗（给用户一条不用 respring 的退路）
        if (!_tripleTapClose) _closedByTap = NO;

        // ★ 长按打开天气 App：0=系统天气 1=墨迹天气 2=第三方（自定义 URL Scheme）
        _lpTarget     = [CACPrefs intForKey:@"weatherLongPressTarget" def:0];
        _lpScheme     = [[CACPrefs stringForKey:@"weatherLongPressScheme" def:@""] copy];
        // ★ v0.9.46 诊断：设置里选的「长按打开目标」到底有没有传进 tweak
        //   （面板写了 3，但 tweak 读出来还是 0 的话，长按永远开的是系统天气）
        [self cacAlways:@"prefs: 显示天气=%d lpTarget=%ld lpScheme=%@",
            _on, (long)_lpTarget, (_lpScheme.length ? _lpScheme : @"(空)")];

        // ★ v0.9.42：彩云天气数据源。
        //   ★ v0.9.56：默认改为**开**（用户明确要求「调用的彩云 API 的天气」）。
        //   安全性由「未填 Token 时直接走 open-meteo」保证 —— 不会因为默认开就什么都取不到。
        _caiyunOn    = [CACPrefs boolForKey:@"weatherCaiyunEnabled" def:YES];
        _caiyunToken = [[[CACPrefs stringForKey:@"weatherCaiyunToken" def:@""]
                            stringByTrimmingCharactersInSet:
                                [NSCharacterSet whitespaceAndNewlineCharacterSet]] copy];

        // ★ 本轮：GPS 定位坐标（「获取定位」按钮写入）
        _gpsLat  = [CACPrefs floatForKey:@"weatherLat"  def:0];
        _gpsLon  = [CACPrefs floatForKey:@"weatherLon"  def:0];
        _gpsCity = [[CACPrefs stringForKey:@"weatherGpsCity" def:@""] copy];

        // ★ v0.9.56：位置来源（0=自动定位用 GPS/IP 坐标，1=手动城市名）+ 双击打开网址。
        //   注意：所有坐标作废都在 cacMaybeFetch 里按「位置身份」判定，这里只负责把偏好读进来。
        _locMode          = [CACPrefs intForKey:@"weatherLocMode" def:0];
        if (_locMode != 1) _locMode = 0;
        _doubleTapEnabled = [CACPrefs boolForKey:@"weatherDoubleTapEnabled" def:YES];
        _doubleTapURL     = [[CACPrefs stringForKey:@"weatherDoubleTapURL"
                                              def:kCACWeatherDoubleTapURLDefault] copy];

        // ★ v0.9.58：滚动播报 / 整体缩放 / 四击语音播报。
        //   默认全部「开 / 100」= 观感与旧版一致（滚动只在内容真的超出视窗时才动）。
        _scrollOn       = [CACPrefs boolForKey:@"weatherScrollEnabled"  def:YES];
        _scrollTomorrow = [CACPrefs boolForKey:@"weatherScrollTomorrow" def:YES];
        _scrollSpeed    = [CACPrefs floatForKey:@"weatherScrollSpeed"   def:40];
        if (_scrollSpeed < 4)   _scrollSpeed = 4;     // 下限 4pt/s：再慢就看着像卡住了
        if (_scrollSpeed > 200) _scrollSpeed = 200;
        _scrollDir      = [CACPrefs intForKey:@"weatherScrollDir"  def:0];
        if (_scrollDir < 0 || _scrollDir > 2) _scrollDir = 0;   // 0=竖向上滚 1=横向(左→右) 2=横向(右→左)
        {
            CGFloat sc = [CACPrefs floatForKey:@"weatherScale" def:100];
            if (sc < 40)  sc = 40;                    // 40%~200%，防止缩到看不见 / 放大到出屏
            if (sc > 200) sc = 200;
            _scale = sc / 100.0;
        }
        _quadSpeak      = [CACPrefs boolForKey:@"weatherQuadTapSpeak"   def:YES];

        // ★ v0.9.62：五击吸附停靠
        // ★ v0.9.81：**默认就是「左侧吸附小图标」**（修 v0.9.80 没生效的那次）。
        //
        //   v0.9.80 的判据是「`weatherDockEnabled` 与 `weatherDockPos` 两个键都没被写过」。
        //   真机上一旦用户以前碰过这两个开关（或设置页把默认值落过盘），`hasKey` 就为真，
        //   默认值立刻退回「关 + 右侧」→ 新装根本不收成小图标。
        //   现在改用**独立的「已自动停靠过」标记** `weatherDockSeen`：
        //   标记不存在 = 从没给这个用户收过 → 第一次显示天气时无条件收成左侧小图标一次；
        //   标记落盘之后完全按用户的开关 / 拖动走，绝不反复收卡片。
        _dockSeen     = [CACPrefs hasKey:@"weatherDockSeen"];
        _dockEnabled  = [CACPrefs boolForKey:@"weatherDockEnabled" def:YES];
        _dockPos      = [CACPrefs intForKey:@"weatherDockPos" def:1];   // 0=上 1=左 2=右 3=下 4=自由 → 默认左
        if (_dockPos < CACDockPosTop || _dockPos > CACDockPosFree) _dockPos = 1;
        // ★ v0.9.81：**停靠态也落盘**。「默认左侧小图标」不能只在第一次生效 ——
        //   用户注销 / 重启桌面回来，应该还是那颗小图标，而不是又变回大卡片。
        _docked = [CACPrefs boolForKey:@"weatherDockCollapsed" def:NO];

        // ★ v0.9.63：拖动记忆（沿边位置比例）+ 贴边隐藏比例
        {
            CGFloat fr = [CACPrefs floatForKey:@"weatherDockFrac" def:-1.0];
            if (fr < 0.0) fr = 0.5;          // 没拖过 → 沿边居中
            if (fr > 1.0) fr = 1.0;
            _dockFrac = fr;

            CGFloat hd = [CACPrefs floatForKey:@"weatherDockHide" def:50.0] / 100.0;
            if (hd < 0.0)  hd = 0.0;         // 0 = 整颗露出、只贴边
            if (hd > 0.75) hd = 0.75;        // 再多就只剩一丝，点不着了
            _dockHide = hd;

            // ★ v0.9.92：自由悬浮模式的位置
            _dockFreeX = [CACPrefs floatForKey:@"weatherDockFreeX" def:-1.0];
            _dockFreeY = [CACPrefs floatForKey:@"weatherDockFreeY" def:-1.0];

            if (_dockIcon) { _dockDragging = NO; [self cacPositionDock]; }
        }

        _fetchFailed = NO;   // ★ 重新读偏好 = 新一轮尝试，清除上次的失败标记
        _lastTryTs   = 0;    // ★ 连限速闸一起归零，改完设置立刻重取
        [self cacLoadOrigin];
        // ★ 九宫格选择变了 → 让分段预设覆盖拖动记忆（拖动优先级让位于新锚点）
        // ★ v0.9.46：只有「确实从旧值变成了新值」才算变。
        //   老写法拿 _prevPosH=-1 当哨兵，进程启动后**第一次** reload 必然判定「变了」，
        //   把刚从盘里读回来的拖动位置清掉 = 每次 respring/重启位置都弹回默认九宫格。
        //   与 CACFloatTime 同一个根因。
        if (_prevPosH >= 0 && _prevPosV >= 0 &&
            (_posH != _prevPosH || _posV != _prevPosV)) {
            _hasSaved = NO;
        }
        _prevPosH = _posH; _prevPosV = _posV;
        [self cacLoadCacheFile];
    } @catch (NSException *e) {}
    [self update];
}

#pragma mark - 彩色天气图标（SF Symbols 多色）

/// WMO 代码 → 系统天气符号名（fill 变体自带多色：太阳黄 / 云灰 / 雨蓝）
/// ★ v0.9.71：夜间符号（只有「晴 / 晴间多云 / 多云」三档有月亮版本，
/// 其余天气（雨/雪/雾/雷）昼夜同图标 —— 与彩云 App 一致）。
static NSString *CACWeatherSymbolNameNight(NSInteger code) {
    switch (code) {
        case 0:  return @"moon.stars.fill";
        case 1:  return @"moon.stars.fill";
        case 2:  return @"cloud.moon.fill";
        default: return nil;
    }
}

static NSString *CACWeatherSymbolName(NSInteger code) {
    switch (code) {
        case 0:   return @"sun.max.fill";
        case 1:   return @"sun.min";
        case 2:   return @"cloud.sun.fill";
        case 3:   return @"cloud.fill";
        case 45:  return @"cloud.fog.fill";
        case 48:  return @"cloud.fog.fill";
        case 51:  case 53:  case 55:  return @"cloud.drizzle.fill";
        case 56:  case 57:  return @"cloud.drizzle.fill";
        case 61:  case 63:  case 65:  return @"cloud.rain.fill";
        case 66:  case 67:  return @"cloud.rain.fill";
        case 71:  case 73:  case 75:  case 77:  return @"cloud.snow.fill";
        case 80:  case 81:  case 82:  return @"cloud.rain.fill";
        case 85:  case 86:  return @"cloud.snow.fill";
        case 95:  case 96:  case 99:  return @"cloud.bolt.rain.fill";
        default:  return @"cloud.fill";
    }
}

/// 天气符号的**兜底配色**：拿不到「多色符号」时按天气类型染色，绝不返回黑/白单色。
/// 对齐系统天气卡片：云/雾是白的、太阳是黄的、雨是蓝的、雪是青的。
static UIColor *CACWeatherSymbolColor(NSInteger code) {
    switch (code) {
        case 0:  case 1:  case 2:                        // 晴 / 晴间多云 / 多云（含太阳）
        case 95: case 96: case 99:                       // 雷
            return [UIColor systemYellowColor];
        case 51: case 53: case 55: case 56: case 57:     // 毛毛雨 / 冻毛毛雨
        case 61: case 63: case 65: case 66: case 67:     // 小/中/大雨 / 冻雨
        case 80: case 81: case 82:                       // 阵雨
            return [UIColor systemBlueColor];
        case 71: case 73: case 75: case 77:              // 雪
        case 85: case 86:
            return [UIColor systemTealColor];
        default:                                         // 阴 / 雾：白（与系统卡片里的云一致）
            return [UIColor whiteColor];
    }
}

/// 生成「当前天气」对应的彩色 UIImage（失败时返回 nil）。
///
/// ★ v0.9.39 修复「图标只有黑白」——之前两个断点让「多色符号」这条路从来没走通过：
///   ① `configurationPreferringMulticolor` 是**类方法**（`+`，见 iOS16.4 SDK
///      UIImageSymbolConfiguration.h:72），老代码写在 `[cfg ...]`（**实例**）上问
///      respondsToSelector → 恒为 NO → 多色配置从未生效，拿到的是单色符号；
///   ② 取图选择器是 `systemImageNamed:withConfiguration:`（UIImage.h:90），
///      老代码写成 `systemImageNamed:configuration:` —— 该选择器**根本不存在** → 取不到图。
///   两条都断 → 只剩兜底 `imageWithTintColor:[UIColor labelColor]`，
///   浅色环境下 labelColor 就是**黑色**，于是屏幕上只有一个黑太阳。
///
///   现在：多色符号（iOS15+）→ 单色符号按天气配色 → 最后**一律强制原色渲染**
///   （SF Symbol 默认是模板图，不强制就会被 imageView 的 tintColor 染成单色）。
- (UIImage *)cacIconImage {
    return [self cacIconImageAtSize:((_fontSize > 0) ? _fontSize + 2.0 : 15.0)];
}

/// ★ v0.9.40：按指定字号取彩色天气符号图。
///   格式代码里的 `{格式=icon,大小=18}` 要求图标用**该段自己的字号**，
///   所以取图尺寸必须能按段传入（左侧独立图标仍用 _fontSize）。
- (UIImage *)cacSymbolImageForCode:(NSInteger)code size:(CGFloat)size night:(BOOL)wantNight {
    NSString *name = CACWeatherSymbolName(code);
    BOOL night = (wantNight && code >= 0 && code <= 2);
    if (night) {
        NSString *nn = CACWeatherSymbolNameNight(code);
        if (nn.length) name = nn;
    }
    if (name.length == 0) return nil;
    CGFloat sz = size;
    if (sz < 8)  sz = 8;
    if (sz > 96) sz = 96;

    UIImage *img = nil;

    // ① 首选：系统多色符号（iOS 15+）
    if (@available(iOS 15.0, *)) {
        @try {
            UIImageSymbolConfiguration *szCfg =
                [UIImageSymbolConfiguration configurationWithPointSize:sz weight:UIImageSymbolWeightMedium];
            UIImageSymbolConfiguration *cfg =
                [[UIImageSymbolConfiguration configurationPreferringMulticolor]
                    configurationByApplyingConfiguration:szCfg];
            if (cfg) img = [UIImage systemImageNamed:name withConfiguration:cfg];
        } @catch (NSException *e) {}
    }

    // ② 兜底：单色符号 + 天气配色（iOS 14 / 该符号没有多色变体）
    if (!img) {
        @try {
            UIImage *sym = [UIImage systemImageNamed:name];
            @try {
                UIImageSymbolConfiguration *szCfg =
                    [UIImageSymbolConfiguration configurationWithPointSize:sz weight:UIImageSymbolWeightMedium];
                UIImage *sized = [UIImage systemImageNamed:name withConfiguration:szCfg];
                if (sized) sym = sized;
            } @catch (NSException *e) {}
            // 夜间月亮类符号用近白色，别被「太阳=黄」的配色染成黄色月亮
            UIColor *tint = night ? [UIColor colorWithWhite:0.94 alpha:1.0]
                                  : CACWeatherSymbolColor(code);
            if (sym) img = [sym imageWithTintColor:tint
                                     renderingMode:UIImageRenderingModeAlwaysOriginal];
        } @catch (NSException *e) {}
    }

    // ③ 强制原色：否则模板图会被 imageView 的 tintColor 重新染成单色（黑）
    if (img) img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    return img;
}

/// 当前天气的彩色图标（原有入口，逻辑不变）
- (UIImage *)cacIconImageAtSize:(CGFloat)size {
    if (!_data) return nil;
    NSInteger code = [self cacCurrentCode];
    return [self cacSymbolImageForCode:code size:size night:_data.isNight];
}

/// 当前天气代码（优先用 _data，否则默认晴）
- (NSInteger)cacCurrentCode {
    if (_data) return _data.code;
    return 0;
}

#pragma mark - 显示文本

/// ★ v0.9.42：把服务端错误原文翻成一句人话，直接显示到悬浮窗上。
///   不然用户只能看到「获取失败」，根本不知道是 Token 没填、额度用完还是网络问题。
static NSString *CACWeatherErrText(NSString *raw) {
    NSString *r = @"";
    @try { r = [(raw ?: @"") lowercaseString]; } @catch (NSException *e) {}
    if (r.length == 0) return @"天气获取失败";
    if ([r rangeOfString:@"quota"].length)    return @"彩云额度已用完";
    if ([r rangeOfString:@"invalid"].length)  return @"彩云Token无效";
    if ([r rangeOfString:@"rate"].length ||
        [r rangeOfString:@"too many"].length) return @"彩云请求过快";
    if ([r rangeOfString:@"permission"].length ||
        [r rangeOfString:@"unauthor"].length) return @"彩云无权限";
    // 其它：原文太长会撑爆悬浮窗，截一段就好
    return (raw.length > 18) ? [raw substringToIndex:18] : raw;
}

- (NSString *)cacBuildText {
    if (!_data) {
        // ★ v0.9.57：**失败信息必须排在「加载中」前面**。
        //   旧顺序是 `if (_fetching) → 返回「天气加载中…」` 在前，而一次「地理编码链路 + 取数」
        //   最坏要几十秒，这段时间里 _fetching 一直是 YES ⇒ 用户全程只看到「天气加载中…」，
        //   已经判定的失败原因（如「没查到城市坐标」）永远轮不到显示。
        //   这就是「自动获取容易失败、一直显示天气加载中」的真身（第二个）。
        if (_fetchFailed) {
            // ★ v0.9.42：失败时把「为什么失败」画出来（彩云最常见的就是额度 / Token 问题）
            NSString *who = (_cachedCity.length ? _cachedCity
                                                 : (_city.length ? _city : @"天气"));
            return [NSString stringWithFormat:@"%@ %@", who, CACWeatherErrText(_fetchErr)];
        }
        if (_fetching) {
            // 还没拿到坐标 = 正在定位；已经拿到坐标 = 正在取天气。分开提示，用户能看出卡在哪一步。
            return (_cachedLat > 0) ? @"天气加载中…" : @"定位中…";
        }
        return @"天气加载中…";
    }
    // ★ v0.9.41：分两段拼 —— 「多行显示」时城市单独一行、温度/湿度/风速一行。
    NSMutableString *head = [NSMutableString string];
    if (_showCity && _data.city.length) {
        [head appendFormat:@"%@", _data.city];
        if (_showDistrict && _district.length) [head appendFormat:@" %@", _district];
    }
    NSMutableString *body = [NSMutableString string];
    // ★ 天气图标改为左侧彩色 SF Symbol（_iconView），文字里不再塞 emoji，避免重复
    [body appendFormat:@"%ld°", (long)_data.temp];
    if (_showHumi && _data.humidity > 0) [body appendFormat:@" 湿度%ld%%", (long)_data.humidity];
    if (_showWind && _data.wind > 0)      [body appendFormat:@" 风%ldkm/h", (long)_data.wind];

    NSMutableString *s = [NSMutableString string];
    if ((_lineMode != 0) && head.length && body.length) {
        [s appendString:head]; [s appendString:@"\n"]; [s appendString:body];
    } else if (head.length && body.length) {
        [s appendFormat:@"%@ %@", head, body];
    } else {
        [s appendString:(head.length ? head : body)];
    }
    NSString *t = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return t.length ? t : @"—";
}

/// ★ v0.9.71：默认模式（未启用格式代码）的富文本。
/// 走 attributedText 是为了两件事：① 多色渐变；② 「行距」在默认模式下也生效
/// （以前 lineSpacing 只在 DSL 分支设置，用户关着「启用背景格式」拖动行距毫无变化）。
- (NSAttributedString *)cacPlainAttributed:(NSString *)text {
    CGFloat fs = _fontSize; if (fs < 6) fs = 6; if (fs > 48) fs = 48;
    UIFont *font = [UIFont systemFontOfSize:fs weight:UIFontWeightMedium];
    UIColor *tc = _textColor ?: [UIColor whiteColor];
    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.lineSpacing = _lineSpacing;
    p.alignment = (_align == 0) ? NSTextAlignmentLeft
                : (_align == 2) ? NSTextAlignmentRight
                               : NSTextAlignmentCenter;
    p.lineBreakMode = (_lineMode == 0) ? NSLineBreakByTruncatingTail : NSLineBreakByWordWrapping;
    NSMutableAttributedString *m =
        [[NSMutableAttributedString alloc] initWithString:(text ?: @"")
                                               attributes:@{ NSFontAttributeName: font,
                                                             NSForegroundColorAttributeName: tc,
                                                             NSParagraphStyleAttributeName: p }];
    CACWeatherApplyGradient(m, _textColors, tc);
    return m;
}

- (void)cacApplyText {
    if (!_label || !_box) return;
    if (_docked) return;   // ★ v0.9.62：停靠态卡片隐藏，别在隐藏的 _box 上重建/滚动

    // ★ v0.9.72：卡片模板（0=经典）。模板自己算尺寸、自己画整卡，
    //   与下面「label + 图标 + DSL」那套完全解耦 —— 互不影响，出问题也能一键退回经典。
    if (_tpl > 0 && _data) {
        // 注意：本分支在「多行翻页临时换 _data」之前，这里拿到的就是真实数据，无需还原。
        [self cacApplyTemplate];
        return;
    }
    [self cacHideTemplateViews];

    // ★ v0.9.59：多行滚动播报翻到第 2 页（明日）时，临时把渲染数据源指向「明日伪数据」。
    CACWeatherData *cacRealData = _data;
    if (_scrollOn && _lineMode != 0 && _scrollTomorrow && _bcDay == 1 && _data) {
        if (!_mrData) _mrData = [CACWeatherData new];
        _mrData.city     = _data.city;
        _mrData.desc     = _data.mrDesc;
        _mrData.code     = _data.mrCode;
        _mrData.emoji    = @"";
        _mrData.temp     = (int)round((_data.mrMax + _data.mrMin) / 2.0);
        _mrData.tmin     = _data.mrMin;
        _mrData.tmax     = _data.mrMax;
        _mrData.precip   = _data.mrPrecip;
        _mrData.hasDaily = _data.hasDaily;
        _mrData.humidity = _data.humidity;
        _mrData.wind     = _data.wind;
        _mrData.aqi      = _data.aqi;
        _mrData.aqiDesc  = _data.aqiDesc;
        _data = _mrData;
    }

    // ★ v0.9.40：格式代码里的 `{格式=icon}` 会**内联**一张彩色符号图（按该段字号），
    //   所以启用格式代码时必须把左侧那张独立图标关掉，否则同一个图标会画两遍。
    //   ★ 没有数据时不走格式代码 → 退回默认样式，好让「加载中 / 获取失败」看得见。
    NSString *dsl = [self cacEffectiveDSL];
    NSAttributedString *attr = nil;
    if (_useFormat && _data) attr = [self cacDSLAttributed:dsl];
    // ★ v0.9.59：单行滚动播报改为「逐条上滚轮播」，明日不再拼进同一行（改作独立滚动条目）；
    //   多行滚动播报改为「左右翻页」（今日/明日两页），也不在此拼接到同一段。
    BOOL dslMode = (attr.length > 0);

    if (!dslMode) {
        if (_showIcon) _iconView.image = [self cacIconImage];
        else           _iconView.image = nil;
    } else {
        _iconView.image  = nil;
        _iconView.hidden = YES;
    }

    // ★ v0.9.41：一行显示 = 文字与图标挤在同一行（不换行、超宽截断）；
    //   多行显示 = 保留格式串里的换行（含「一行一个 {..}」自动翻出来的换行）。
    BOOL singleLine = (_lineMode == 0);
    _label.numberOfLines = singleLine ? 1 : 0;
    _label.lineBreakMode = singleLine ? NSLineBreakByTruncatingTail : NSLineBreakByWordWrapping;

    if (dslMode) {
        // ── DSL 自定义模式（开启「启用背景格式」）──
        if (_scrollOn && _lineMode != 0 && _scrollTomorrow) {
            // ★ v0.9.61：多行翻页模式下，DSL 自定义卡片也给每页加「今日/明日」标识（与默认模式一致，否则翻页分不清是哪天）
            NSString *dayTag = (_bcDay == 1) ? @"明日" : @"今日";
            CGFloat fs = _fontSize; if (fs < 6) fs = 6; if (fs > 48) fs = 48;
            UIColor *tc = _textColor ?: [UIColor whiteColor];
            NSDictionary *da = @{ NSFontAttributeName: [UIFont systemFontOfSize:fs weight:UIFontWeightMedium],
                                  NSForegroundColorAttributeName: tc };
            NSMutableAttributedString *m = [[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"%@\n", dayTag] attributes:da];
            [m appendAttributedString:attr];
            CACWeatherApplyGradient(m, _textColors, tc);   // ★ v0.9.71：今日/明日标识也吃渐变
            _label.attributedText = m;
        } else {
            _label.attributedText = attr;
        }

        // 背景：取首个带背景色的元素；圆角：取首个写了圆角弧度的元素
        UIColor *bg = nil; CGFloat bgAlpha = 1.0; CGFloat corner = -1;
        NSArray<CACTimeElement *> *els = [CACTimeDSL elementsFromDSL:dsl];
        for (CACTimeElement *e in els) {
            if (e.bgColor) { bg = e.bgColor; bgAlpha = e.bgAlpha; }
            if (e.cornerRadius > 0.0001) corner = e.cornerRadius;
        }
        // ★ v0.9.57：全局背景不透明度作为**乘子**叠在段背景色之上。
        //   滑块默认 100（=1.0）时结果与旧版逐像素一致；往左滑才整体变透。
        if (bg) {
            CGFloat fa = bgAlpha * _bgOpacity;
            _box.backgroundColor = (fa >= 0.999) ? bg : [bg colorWithAlphaComponent:fa];
        } else {
            _box.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.45 * _bgOpacity];
        }
        CGFloat r = (corner > 0) ? corner : _radius;
        if (r < 0) r = 0;
        _box.layer.cornerRadius = r;
    } else {
        // ── 默认模式（关闭「启用背景格式」，保留现有背景）──
        // ★ v0.9.59：默认模式直接显示今日（明日由滚动播报的「上滚轮播 / 左右翻页」单独呈现）
        NSString *plain = nil;
        {
            NSString *t0 = [self cacBuildText];
            if (_scrollOn && _lineMode != 0 && _scrollTomorrow) {
                // ★ v0.9.60(fix)：多行翻页模式给每页加「今日/明日」标识，否则翻页时无法区分是哪天
                NSString *dayTag = (_bcDay == 1) ? @"明日" : @"今日";
                plain = [NSString stringWithFormat:@"%@\n%@", dayTag, t0];
            } else {
                plain = t0;
            }
        }
        CGFloat fs = _fontSize; if (fs < 6) fs = 6; if (fs > 48) fs = 48;
        _label.font = [UIFont systemFontOfSize:fs weight:UIFontWeightMedium];
        _label.textColor = _textColor ?: [UIColor whiteColor];
        _label.textAlignment = (_align == 0) ? NSTextAlignmentLeft
                              : (_align == 2) ? NSTextAlignmentRight
                                              : NSTextAlignmentCenter;
        // ★ v0.9.71：默认模式也走富文本 —— 多色渐变生效，且「行距」不再只对格式代码模式有效。
        _label.attributedText = [self cacPlainAttributed:plain];
        CGFloat r = _radius; if (r < 0) r = 0;
        _box.layer.cornerRadius = r;
        _box.backgroundColor = _transparent ? [UIColor clearColor]
                                            : [UIColor colorWithWhite:0.0 alpha:0.45 * _bgOpacity];
    }

    // ── 尺寸：固定宽高 or 自适应内容；图标在左、文字在右，整体上下居中 ──
    CGFloat pad = 8.0;
    BOOL hasIcon = (!dslMode && _showIcon && _iconView.image != nil);   // ★ v0.9.40：格式代码模式下图标在文字里

    // ★ v0.9.58：滚动播报开启时，文字**按自然宽度**排版（不折行、不截断），
    //   超出视窗的部分由 _box 裁掉、再由跑马灯平移 —— 顺带治好「城市名太长被折成两行」。
    //   ★ 为什么要显式 sizeThatFits 而不是 sizeToFit：多行 label 的 sizeToFit 会**按当前
    //     bounds 宽度折行**，拿到的就不是自然宽度了（那样永远不会溢出 ⇒ 永远不会滚）。
    if (_scrollOn) {
        CGSize nat = [_label sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
        _label.bounds = CGRectMake(0, 0, ceil(MAX(nat.width,  1.0)),
                                         ceil(MAX(nat.height, 1.0)));
    } else {
        [_label sizeToFit];
    }
    CGFloat gap = hasIcon ? 5.0 : 0.0;
    CGFloat iconSz = hasIcon ? (MAX(_label.bounds.size.height, (_fontSize > 0 ? _fontSize : 15.0))) : 0.0;
    if (iconSz > 64) iconSz = 64;

    CGFloat textW = _label.bounds.size.width;
    CGFloat textH = _label.bounds.size.height;
    if (textW < 1) textW = 1;
    if (textH < 1) textH = (_fontSize > 0 ? _fontSize : 15.0);

    CGFloat contentW = iconSz + gap + textW;
    CGFloat contentH = MAX(iconSz, textH);

    CGFloat bw = contentW + pad * 2.0;
    CGFloat bh = contentH + pad * 2.0;
    // ★ v0.9.41：一行模式下不再换行，天然会比多行宽 —— 上限按**屏宽**兜（不许超出屏幕）
    CGFloat maxBW = 420.0;
    UIView *hostV = _box.superview;
    if (hostV && hostV.bounds.size.width > 20.0) {
        CGFloat sw = hostV.bounds.size.width - 8.0;
        if (singleLine) maxBW = MIN(420.0, sw);
        // ★ v0.9.58：滚动模式下**多行也不许超过屏宽** —— 否则跑马灯的视窗本身就伸到屏幕外了
        if (_scrollOn)  maxBW = MIN(maxBW, sw);
    }
    if (bw < 40) bw = 40;  if (bw > maxBW) bw = maxBW;
    if (bh < 20) bh = 20;  if (bh > 200) bh = 200;
    if (_boxW > 0) bw = _boxW;
    if (_boxH > 0) bh = _boxH;
    _box.bounds = CGRectMake(0, 0, bw, bh);

    // 内容块整体水平居中（box 被用户固定得更宽时也不会偏左）
    CGFloat blockX = pad;
    if (_boxW > 0 && bw > contentW + pad * 2.0) blockX = (bw - contentW) / 2.0;

    if (hasIcon) {
        CGFloat iy = (bh - iconSz) / 2.0;            // 图标上下居中
        _iconView.frame = CGRectMake(blockX, iy, iconSz, iconSz);
        _iconView.hidden = NO;
    } else {
        _iconView.hidden = YES;
    }
    CGFloat labelX = blockX + (hasIcon ? (iconSz + gap) : 0);
    CGFloat labelY = (bh - textH) / 2.0;             // 文字上下居中
    // ★ v0.9.58：内容比视窗宽 → 交给跑马灯（向左滚）；否则静态排版（与旧版逐像素一致）
    // ★ v0.9.59：滚动播报分两种 —— 单行=逐条上滚轮播；多行=左右自动翻页（今日↔明日）
    if (_scrollOn && _lineMode == 0) {
        // ★ v0.9.61：单行滚动播报支持「竖向上滚 / 横向(从左往右) / 横向(从右往左)」三种，由 weatherScrollDir 选
        if (_scrollDir == 0) [self cacSetupVerticalBroadcast];
        else                 [self cacSetupHorizontalBroadcast];
    } else if (_scrollOn && _lineMode != 0 && _scrollTomorrow) {
        // ★ v0.9.61：多行翻页仅在「显示明日天气」开启时生效（关闭则只显示今日静态卡片，无翻页）
        _bcHoriz = NO;
        _label.frame = CGRectMake(labelX, labelY, textW, textH);
        [self cacEnsurePagerTimer];
    } else {
        [self cacStopBroadcast];
        _label.frame = CGRectMake(labelX, labelY, textW, textH);
    }
    _data = cacRealData;   // ★ v0.9.59：还原真实数据源（多行翻页临时替换过）
}

#pragma mark - 天气格式代码（DSL token 展开）

/// ★ v0.9.40：把**原版关键字**全部接上，并支持「一行一个 {..}」的书写方式。
///
/// 原版（com.xybp888.CallAssistSetting）天气说明里的关键字表，逐条照抄：
///   icon = 图标        city = 当前城市      dqtq = 当前天气      dqwd = 当前温度
///   zgwd = 最高温度     zdwd = 最低温度      jygl = 降雨概率
///   mrtq = 明日天气     mrzg = 明日最高温度  mrzd = 明日最低温度  mrjy = 明日降雨概率
/// 中文别名（本工程原有写法）继续有效：城市 / 区县 / 图标 / 天气 / 温度 / 湿度 / 风速。
///
/// 之前用户从原版抄过来的格式串「不能正常显示」，就是下面两条：
///   ① 只认中文词 → `dqtq`、`mrtq` 这些裸词被当普通文字**原样画出来**
///      （屏幕上出现 "dqtq dqwd°" 这种字样）；
///   ② 原版格式串习惯**一行一个 {..}**，而本工程只有 `{换行=1}` 才换行 →
///      六行被拼成一长条。这里把 `{}` 外的换行自动翻成换行元素。
/// ★ v0.9.41：singleLine=YES 时，{} 外的换行**直接丢掉**（一行显示），
///   否则翻成换行元素（多行显示）。分段之间的空格在 cacDSLAttributed: 里按实际文字补。
static NSString *CACWeatherDSLNormalizeIn(NSString *dsl, BOOL singleLine) {
    if (![dsl isKindOfClass:[NSString class]] || dsl.length == 0) return dsl;
    // 先去掉两端空白：免得末尾的换行多顶出一行
    NSString *s = [dsl stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (s.length == 0) return s;
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length + 16];
    NSInteger depth = 0;
    BOOL changed = NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (depth == 0 && (c == '\n' || c == '\r')) {     // 花括号外的换行
            changed = YES;
            if (c == '\r' && i + 1 < s.length && [s characterAtIndex:i + 1] == '\n') i++;  // \r\n
            // 一行显示：换行直接吞掉（段间空格在渲染时按实际文字补，避免双空格）
            if (!singleLine) [out appendString:@"{换行=1}"];
            continue;
        }
        if (c == '{')      depth++;
        else if (c == '}') { if (depth > 0) depth--; }
        [out appendFormat:@"%C", c];
    }
    return changed ? out : s;
}

/// 天气 token 全集（原版关键字 + 中文别名）
- (NSArray<NSString *> *)cacWeatherTokens {
    static NSArray<NSString *> *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        t = @[@"icon", @"city", @"district", @"dqtq", @"dqwd", @"zgwd", @"zdwd",
              @"jygl", @"mrtq", @"mrzg", @"mrzd", @"mrjy",
              // ★ v0.9.42：彩云专属（open-meteo 源下这些为空，不会画出无意义文字）
              @"cykp", @"txwd", @"aqi", @"pm25",
              // ★ v0.9.55：彩云小组件版式常用（带度数符号 / 组合形式，省得在格式串里手写拼接）
              @"最高最低", @"最高", @"最低", @"降雨", @"空气值",
              @"城市", @"区县", @"图标", @"天气", @"温度", @"湿度", @"风速",
              @"体感", @"预报", @"空气", @"质量",
              // ★ v0.9.57：对齐彩云 iOS 小组件能展示的全部要素。
              //   注意正则按**长度降序**拼 alternation，所以 4 字的「最高最低 / 降水描述」
              //   永远先于 2 字的「最高 / 最低」被匹配，不会互相截坏。
              //   ⚠️ 这些词**本身就是 token**，不能再当普通文字标签写进格式串：
              //      想显示「风」字要写成「风力」之类，否则会被展开成数值。
              @"降水描述", @"能见度", @"舒适度", @"紫外线",
              @"气压", @"云量", @"风向", @"风级", @"日出", @"日落",
              @"穿衣", @"洗车", @"感冒",
              // ★ v0.9.71：分钟级降水（彩云 /minutely 端点）。
              //   全部「拿不到就空串」—— 没填 Token / 接口失败时不会画出假数据，
              //   模板会自动塌成只剩「降水描述」一行（优雅降级）。
              @"降水提醒", @"降水强度", @"降水峰值", @"降水概率", @"降水时长",
              @"降水图", @"降水类型"];
    });
    return t;
}

/// token 的正则（**一次性**扫描替换）。
/// 为什么不用逐词 replaceOccurrences：那样「先展开出来的文字」会被后面的 token 再替换一遍，
/// 而且 `zgwd`/`zdwd`、`mrtq`/`mrzg` 这种同前缀词一旦顺序写错就会互相截坏。
- (NSRegularExpression *)cacWeatherTokenRegex {
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray<NSString *> *toks = [[self cacWeatherTokens]
            sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
                if (a.length != b.length)
                    return (a.length > b.length) ? NSOrderedAscending : NSOrderedDescending;
                return [a compare:b];
            }];
        NSMutableArray<NSString *> *esc = [NSMutableArray arrayWithCapacity:toks.count];
        for (NSString *t in toks)
            [esc addObject:[NSRegularExpression escapedPatternForString:t]];
        NSString *pat = [NSString stringWithFormat:@"(%@)", [esc componentsJoinedByString:@"|"]];
        re = [NSRegularExpression regularExpressionWithPattern:pat options:0 error:NULL];
    });
    return re;
}

/// 风向角度 → 16 方位中文（彩云 realtime.wind.direction 是 0~360°）。
/// 只用作 windDirText 缺失时的兜底：彩云自己有方向中文时优先用它的。
static NSString *CACWeatherWindDirText(double deg) {
    if (!(deg >= 0) || !(deg <= 360)) return @"";
    NSArray<NSString *> *n = @[@"北风", @"北东北风", @"东北风", @"东东北风",
                               @"东风", @"东东南风", @"东南风", @"南东南风",
                               @"南风", @"南西南风", @"西南风", @"西西南风",
                               @"西风", @"西西北风", @"西北风", @"北西北风"];
    NSInteger i = (NSInteger)floor((deg + 11.25) / 22.5);
    if (i < 0) i = 0;
    if (i > 15) i = 15;
    return n[(NSUInteger)i];
}

/// 蒲福风级（0~12）→ 中文（无风 / 软风 / 微风 / … 飓风）
static NSString *CACWeatherWindLevelText(NSInteger lv) {
    NSArray<NSString *> *n = @[@"无风", @"软风", @"轻风", @"微风", @"和风", @"清风", @"强风",
                               @"疾风", @"大风", @"烈风", @"狂风", @"暴风", @"飓风"];
    if (lv < 0) return @"";
    if (lv >= (NSInteger)n.count) lv = (NSInteger)n.count - 1;
    return n[(NSUInteger)lv];
}

/// 单个 token → 文字（`icon` / `图标` 不走这里，它们是内联图片）
- (NSString *)cacWeatherTokenValue:(NSString *)tok {
    CACWeatherData *d = _data;
    if ([tok isEqualToString:@"city"]     || [tok isEqualToString:@"城市"])
        return (d.city.length ? d.city : (_city.length ? _city : @""));
    if ([tok isEqualToString:@"district"] || [tok isEqualToString:@"区县"])
        return _district ?: @"";
    if ([tok isEqualToString:@"dqtq"]     || [tok isEqualToString:@"天气"])
        return d.desc ?: @"";
    if ([tok isEqualToString:@"dqwd"])     return [NSString stringWithFormat:@"%ld", (long)d.temp];
    if ([tok isEqualToString:@"温度"])     return [NSString stringWithFormat:@"%ld°", (long)d.temp];
    if ([tok isEqualToString:@"zgwd"])     return (d.hasDaily ? [NSString stringWithFormat:@"%ld", (long)d.tmax] : @"");
    if ([tok isEqualToString:@"zdwd"])     return (d.hasDaily ? [NSString stringWithFormat:@"%ld", (long)d.tmin] : @"");
    if ([tok isEqualToString:@"jygl"])     return ((d.hasDaily && d.precip >= 0)
                                                   ? [NSString stringWithFormat:@"%ld", (long)d.precip] : @"");
    if ([tok isEqualToString:@"mrtq"])     return (d.mrDesc.length ? d.mrDesc : @"");
    if ([tok isEqualToString:@"mrzg"])     return (d.hasDaily ? [NSString stringWithFormat:@"%ld", (long)d.mrMax] : @"");
    if ([tok isEqualToString:@"mrzd"])     return (d.hasDaily ? [NSString stringWithFormat:@"%ld", (long)d.mrMin] : @"");
    if ([tok isEqualToString:@"mrjy"])     return ((d.hasDaily && d.mrPrecip >= 0)
                                                   ? [NSString stringWithFormat:@"%ld", (long)d.mrPrecip] : @"");
    if ([tok isEqualToString:@"湿度"])     return (d.humidity > 0
                                                   ? [NSString stringWithFormat:@"%ld%%", (long)d.humidity] : @"");
    if ([tok isEqualToString:@"风速"])     return (d.wind > 0
                                                   ? [NSString stringWithFormat:@"%ldkm/h", (long)d.wind] : @"");
    // ★ v0.9.42：彩云专属关键字
    if ([tok isEqualToString:@"cykp"] || [tok isEqualToString:@"预报"])
        return (d.keypoint.length ? d.keypoint : @"");
    if ([tok isEqualToString:@"txwd"] || [tok isEqualToString:@"体感"])
        return (d.hasExtra ? [NSString stringWithFormat:@"%ld", (long)d.apparent] : @"");
    if ([tok isEqualToString:@"aqi"])
        return (d.aqi >= 0 ? [NSString stringWithFormat:@"%ld", (long)d.aqi] : @"");
    if ([tok isEqualToString:@"pm25"])
        return (d.pm25 >= 0 ? [NSString stringWithFormat:@"%ld", (long)d.pm25] : @"");
    if ([tok isEqualToString:@"空气"] || [tok isEqualToString:@"质量"])
        return (d.aqiDesc.length ? d.aqiDesc : @"");
    // ★ v0.9.55：彩云小组件版式专用
    //   最高/最低 = 带度数符号的今日高低温；最高最低 = 「26°/31°」（低在前，与彩云小组件一致）；
    //   降雨 = 带百分号的降雨概率（jygl 只给数字）；空气值 = 「良 52」（描述 + 数值，缺哪个给哪个）。
    if ([tok isEqualToString:@"最高"])
        return (d.hasDaily ? [NSString stringWithFormat:@"%ld°", (long)d.tmax] : @"");
    if ([tok isEqualToString:@"最低"])
        return (d.hasDaily ? [NSString stringWithFormat:@"%ld°", (long)d.tmin] : @"");
    if ([tok isEqualToString:@"最高最低"])
        return (d.hasDaily ? [NSString stringWithFormat:@"%ld°/%ld°", (long)d.tmin, (long)d.tmax] : @"");
    if ([tok isEqualToString:@"降雨"])
        return ((d.hasDaily && d.precip >= 0) ? [NSString stringWithFormat:@"%ld%%", (long)d.precip] : @"");
    if ([tok isEqualToString:@"空气值"]) {
        NSString *t = d.aqiDesc.length ? d.aqiDesc : @"";
        NSString *v = (d.aqi >= 0) ? [NSString stringWithFormat:@"%ld", (long)d.aqi] : @"";
        if (t.length && v.length) return [NSString stringWithFormat:@"%@ %@", t, v];
        return (t.length ? t : v);
    }

    // ★ v0.9.57：彩云小组件要素。取值规则统一为「拿不到就返回空串」——
    //   这样 token 在 open-meteo 源下不会画出「0°」「-1」这种假数据。
    if ([tok isEqualToString:@"能见度"])
        return (d.visibility >= 0 ? [NSString stringWithFormat:@"能见度%ldkm", (long)d.visibility] : @"");
    if ([tok isEqualToString:@"气压"])
        return (d.pressure >= 0 ? [NSString stringWithFormat:@"%ldhPa", (long)d.pressure] : @"");
    if ([tok isEqualToString:@"云量"])
        return (d.cloud >= 0 ? [NSString stringWithFormat:@"云%ld%%", (long)d.cloud] : @"");
    if ([tok isEqualToString:@"风向"]) {
        NSString *t = d.windDirText.length ? d.windDirText
                                          : CACWeatherWindDirText((double)d.windDir);
        if (t.length) return t;
        return (d.wind > 0 ? [NSString stringWithFormat:@"%ldkm/h", (long)d.wind] : @"");
    }
    if ([tok isEqualToString:@"风级"])
        return (d.windLevel >= 0 ? CACWeatherWindLevelText(d.windLevel) : @"");
    if ([tok isEqualToString:@"日出"])
        return (d.sunrise.length ? [NSString stringWithFormat:@"日出 %@", d.sunrise] : @"");
    if ([tok isEqualToString:@"日落"])
        return (d.sunset.length ? [NSString stringWithFormat:@"日落 %@", d.sunset] : @"");
    if ([tok isEqualToString:@"紫外线"])
        return (d.uv.length ? [NSString stringWithFormat:@"紫外线%@", d.uv] : @"");
    if ([tok isEqualToString:@"穿衣"])
        return (d.dressing.length ? d.dressing : @"");
    if ([tok isEqualToString:@"舒适度"])
        return (d.comfort.length ? d.comfort : @"");
    if ([tok isEqualToString:@"洗车"])
        return (d.carWash.length ? d.carWash : @"");
    if ([tok isEqualToString:@"感冒"])
        return (d.coldRisk.length ? d.coldRisk : @"");
    if ([tok isEqualToString:@"降水描述"])
        return (d.minutely.length ? d.minutely : @"");

    // ★ v0.9.71：分钟级降水（数据来自彩云 /minutely 端点，open-meteo 源下全为空）
    if ([tok isEqualToString:@"降水类型"])
        return (d.minutelyPoints.count ? (d.minutelySnow ? @"雪" : @"雨") : @"");
    if ([tok isEqualToString:@"降水强度"]) {
        if (!d.minutelyPoints.count) return @"";
        double v = [[d.minutelyPoints firstObject] doubleValue];
        return CACWeatherPrecipLevel(v);          // 没在下 = 空串，不画「无」
    }
    if ([tok isEqualToString:@"降水峰值"]) {
        if (!d.minutelyPoints.count) return @"";
        double peak = 0;
        for (NSNumber *n in d.minutelyPoints)
            if (n.doubleValue > peak) peak = n.doubleValue;
        if (!(peak > 0.03)) return @"未来两小时无降水";
        return [NSString stringWithFormat:@"峰值%.1fmm/h", peak];
    }
    if ([tok isEqualToString:@"降水概率"])
        return (d.minutelyProb >= 0
                ? [NSString stringWithFormat:@"概率%ld%%", (long)d.minutelyProb] : @"");
    if ([tok isEqualToString:@"降水时长"]) {
        if (!d.minutelyPoints.count) return @"";
        NSInteger mins = 0;
        for (NSNumber *n in d.minutelyPoints)
            if (n.doubleValue > 0.03) mins++;
        return (mins > 0 ? [NSString stringWithFormat:@"持续%ld分钟", (long)mins]
                         : @"未来两小时无降水");
    }
    /// 一句话提示：与彩云 App 顶部那句「约 X 分钟后开始下雨 / 正在下雨，约 X 分钟后停」同义。
    /// 拿不到 points 时退回接口自带的 description（通常和 App 文案一致）。
    if ([tok isEqualToString:@"降水提醒"]) {
        NSArray<NSNumber *> *p = d.minutelyPoints;
        NSString *word = d.minutelySnow ? @"雪" : @"雨";
        if (p.count == 0) return (d.minutely.length ? d.minutely : @"");
        if ([[p firstObject] doubleValue] > 0.03) {
            NSInteger stop = -1;
            for (NSInteger i = 0; i < (NSInteger)p.count; i++) {
                if ([p[(NSUInteger)i] doubleValue] <= 0.03) { stop = i; break; }
            }
            if (stop < 0) return [NSString stringWithFormat:@"正在下%@ · 未来两小时持续", word];
            if (stop == 0) return [NSString stringWithFormat:@"正在下%@", word];
            return [NSString stringWithFormat:@"正在下%@ · 约%ld分钟后停", word, (long)stop];
        }
        NSInteger start = -1;
        for (NSInteger i = 1; i < (NSInteger)p.count; i++) {
            if ([p[(NSUInteger)i] doubleValue] > 0.03) { start = i; break; }
        }
        if (start < 0) return @"未来两小时无降水";
        return [NSString stringWithFormat:@"约%ld分钟后开始下%@", (long)start, word];
    }
    return @"";
}

#pragma mark - ★ v0.9.72：天气卡片模板（S2 胶囊 / M1 小组件 / L1 大卡 / S4·L4 降水）

static CGFloat CACTPLC(CGFloat v, CGFloat lo, CGFloat hi) {
    return (v < lo) ? lo : ((v > hi) ? hi : v);
}

static CGFloat CACTPLKernW(NSString *s, UIFont *f, CGFloat kern) {
    if (s.length == 0 || !f) return 0.0;
    NSDictionary *at = (kern > 0.001)
        ? @{ NSFontAttributeName: f, NSKernAttributeName: @(kern) }
        : @{ NSFontAttributeName: f };
    return ceil([s sizeWithAttributes:at].width) + 1.0;
}

/// ★ v0.9.80：**渲染期字色方案**。
///
/// 模板里所有文字都走 `CACTPLDraw` 系列，逐个函数加「渐变」参数要改几十处签名；
/// 而整卡渲染是主线程串行的一次 Core Graphics 绘制，用一个文件内静态变量把当前
/// 方案传下去最省事、也不会串味（`cacTplDraw:` 用 @try/@finally 保证复位）。
///   gCACTPLStops      : >=2 个色值 = 逐字渐变；nil/1 个 = 纯色（与旧版逐像素一致）
///   gCACTPLTransparent: 透明模式，卡片底色按比例压薄
static NSArray<UIColor *> *gCACTPLStops = nil;
static BOOL gCACTPLTransparent = NO;
/// ★ v0.9.81：小组件 / 双栏 / 逐小时 的卡片底色按天气取色 —— 0 白天 / 1 夜间 / 2 降水。
/// v0.9.80 的纯灰玻璃压在浅色壁纸上发闷（用户反馈「灰色换个好看的颜色」），
/// 这里换成三套**低饱和冷色**渐变（天青→蓝紫 / 深靛→暗紫 / 钢蓝），白字依旧压得住。
static NSInteger gCACTPLCardMood = 0;

/// 把「原色 + alpha」的层次保住的前提下，给整段文字套渐变。
/// 不能直接复用 CACWeatherApplyGradient：那个版本会把次级文字（0.42 alpha）
/// 一起提成全亮，模板里的层级就全糊了。
static void CACTPLApplyStops(NSMutableAttributedString *m, UIColor *base) {
    if (gCACTPLStops.count < 2 || m.length == 0) return;
    CGFloat a = 1.0;
    @try { a = CGColorGetAlpha(base.CGColor); } @catch (NSException *e) { a = 1.0; }
    if (a <= 0.001) a = 1.0;
    NSUInteger n = m.length;
    for (NSUInteger i = 0; i < n; i++) {
        CGFloat t = (n <= 1) ? 0.0 : (CGFloat)i / (CGFloat)(n - 1);
        UIColor *c = CACWeatherGradientColor(gCACTPLStops, t);
        if (a < 0.999) c = [c colorWithAlphaComponent:a];
        [m addAttribute:NSForegroundColorAttributeName value:c range:NSMakeRange(i, 1)];
    }
}

/// 单行文字（尾部截断）。rect 是「左上原点」的绘制区。
static void CACTPLDraw(NSString *s, CGRect r, UIFont *f, UIColor *c,
                       NSTextAlignment al, CGFloat kern) {
    if (s.length == 0 || !f || !c) return;
    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.alignment = al;
    p.lineBreakMode = NSLineBreakByTruncatingTail;
    NSMutableDictionary *at = [NSMutableDictionary dictionaryWithCapacity:4];
    at[NSFontAttributeName] = f;
    at[NSForegroundColorAttributeName] = c;
    at[NSParagraphStyleAttributeName] = p;
    if (kern > 0.001) at[NSKernAttributeName] = @(kern);

    if (gCACTPLStops.count >= 2) {
        NSMutableAttributedString *m = [[NSMutableAttributedString alloc] initWithString:s attributes:at];
        CACTPLApplyStops(m, c);
        [m drawInRect:r];
        return;
    }
    [s drawInRect:r withAttributes:at];
}

/// ★ v0.9.80 / v0.9.81：模板卡片底（小组件 / 双栏 / 逐小时统一用这一层）。
///
/// v0.9.80 给的是「纯灰玻璃」——压在浅色壁纸上发闷、发脏，用户直接说「灰色换个好看的颜色」。
/// 现在按天气取三套**低饱和冷色**渐变（`gCACTPLCardMood`）：
///   · 白天：天青 → 蓝紫（清爽，像晴天的天光）
///   · 夜间：深靛 → 暗紫（安静的夜色，不刺眼）
///   · 降水：钢蓝 → 冷灰蓝（和雨天的情绪一致）
/// 再叠一层**顶部白色反光**（模拟玻璃厚度）+ 一圈高光描边，卡片就有「材质感」而不是一块灰。
/// 透明模式下整体压到约 55%，保证「背景透明」这个开关仍然有意义。
static void CACTPLCardBase(CGRect b, CGFloat rad, CGFloat k) {
    (void)k;
    // ★ v0.9.82：用户反馈「这三个模版太透明了，看不清楚」，要求照极光那样配色。
    //   极光之所以清楚，是因为它的底是**不透明深色**（CACTPLAuroraGradient）。
    //   这里把原来的「0.62 alpha 玻璃」换成同思路的三套不透明深色渐变 + 两团柔光：
    //     · 白天：深天蓝 → 蓝紫（顶部天光、右下紫晕）
    //     · 夜间：深空蓝 → 墨紫
    //     · 降水：深钢蓝 → 冷蓝
    //   白字/淡色字压上去对比足够，再也不会「隔着壁纸看不清」。
    //   「背景透明」开关仍然有效：打开后整体按 60% 压薄。
    CGFloat dim = gCACTPLTransparent ? 0.60 : 1.0;

    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:b
                                                       cornerRadius:MAX(rad, 0.0)];
    if (!ctx) { CACTPLRoundRect(b, rad, [UIColor colorWithRed:0.09 green:0.14 blue:0.30 alpha:dim]); return; }

    CGContextSaveGState(ctx);
    [clip addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    if (cs) {
        // ① 主渐变（上 → 下，三段）
        CGFloat loc[3] = { 0.0, 0.55, 1.0 };
        CGFloat comp[12];
        if (gCACTPLCardMood == 1) {          // 夜间：深空蓝 → 墨紫
            CGFloat t[12] = { 0.035, 0.047, 0.115,
                              0.080, 0.075, 0.200,
                              0.055, 0.045, 0.130 };
            memcpy(comp, t, sizeof(comp));
        } else if (gCACTPLCardMood == 2) {   // 降水：深钢蓝 → 冷蓝
            CGFloat t[12] = { 0.030, 0.070, 0.140,
                              0.055, 0.115, 0.215,
                              0.028, 0.062, 0.115 };
            memcpy(comp, t, sizeof(comp));
        } else {                             // 白天：深天蓝 → 蓝紫
            CGFloat t[12] = { 0.060, 0.130, 0.310,
                              0.100, 0.170, 0.415,
                              0.185, 0.105, 0.355 };
            memcpy(comp, t, sizeof(comp));
        }
        for (NSInteger i = 0; i < 3; i++) comp[i * 4 + 3] = dim;   // 只压 alpha，本色不变

        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comp, loc, 3);
        if (g) {
            CGContextDrawLinearGradient(ctx, g,
                CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b)),
                CGPointMake(CGRectGetMidX(b), CGRectGetMaxY(b)), 0);
            CGGradientRelease(g);
        }

        // ② 两团柔光（极光同款手法）：左上青绿 + 右下紫，给深底一点「气」
        struct { CGFloat px, py, pr, r, g, bl, a; } glows[2];
        if (gCACTPLCardMood == 1) {
            struct { CGFloat px, py, pr, r, g, bl, a; } t[2] = {
                { 0.16, 0.02, 0.95, 0.10, 0.72, 1.00, 0.20 },
                { 0.90, 0.96, 0.90, 0.60, 0.32, 1.00, 0.24 },
            };
            memcpy(glows, t, sizeof(glows));
        } else if (gCACTPLCardMood == 2) {
            struct { CGFloat px, py, pr, r, g, bl, a; } t[2] = {
                { 0.18, 0.04, 0.95, 0.16, 0.56, 0.98, 0.18 },
                { 0.88, 0.94, 0.90, 0.22, 0.44, 0.86, 0.16 },
            };
            memcpy(glows, t, sizeof(glows));
        } else {
            struct { CGFloat px, py, pr, r, g, bl, a; } t[2] = {
                { 0.14, 0.00, 0.95, 0.10, 0.86, 0.78, 0.26 },
                { 0.92, 0.98, 0.95, 0.58, 0.30, 1.00, 0.30 },
            };
            memcpy(glows, t, sizeof(glows));
        }
        CGFloat W = CGRectGetWidth(b), H = CGRectGetHeight(b);
        for (NSInteger i = 0; i < 2; i++) {
            CGFloat gl[2] = { 0.0, 1.0 };
            CGFloat gc[8] = { glows[i].r, glows[i].g, glows[i].bl, glows[i].a * dim,
                              glows[i].r, glows[i].g, glows[i].bl, 0.0 };
            CGGradientRef gg = CGGradientCreateWithColorComponents(cs, gc, gl, 2);
            if (gg) {
                CGPoint ctr = CGPointMake(CGRectGetMinX(b) + W * glows[i].px,
                                          CGRectGetMinY(b) + H * glows[i].py);
                CGFloat rr = MAX(W, H) * glows[i].pr;
                CGContextDrawRadialGradient(ctx, gg, ctr, 0, ctr, rr, 0);
                CGGradientRelease(gg);
            }
        }

        // ③ 顶部高光：极薄一层白，卡片有厚度而不是死黑一块
        CGFloat hl[2] = { 0.0, 1.0 };
        CGFloat hc[8] = { 1.0, 1.0, 1.0, 0.13 * dim,
                          1.0, 1.0, 1.0, 0.0 };
        CGGradientRef gh = CGGradientCreateWithColorComponents(cs, hc, hl, 2);
        if (gh) {
            CGContextDrawLinearGradient(ctx, gh,
                CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b)),
                CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b) + H * 0.55), 0);
            CGGradientRelease(gh);
        }
        CGColorSpaceRelease(cs);
    }
    CGContextRestoreGState(ctx);

    CACTPLStrokeRect(b, rad, [UIColor colorWithWhite:1.0 alpha:0.20 * dim], 1.0);
}

/// 多行文字（按宽度自动折行，不截断）
static void CACTPLDrawWrap(NSString *s, CGRect r, UIFont *f, UIColor *c, NSTextAlignment al) {
    if (s.length == 0 || !f || !c) return;
    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.alignment = al;
    // 中文没有空格，用 WordWrapping 会出现「一行挤不下就整段截掉」；按字符折行才稳
    p.lineBreakMode = NSLineBreakByCharWrapping;
    NSDictionary *at = @{ NSFontAttributeName: f,
                          NSForegroundColorAttributeName: c,
                          NSParagraphStyleAttributeName: p };
    if (gCACTPLStops.count >= 2) {
        NSMutableAttributedString *m = [[NSMutableAttributedString alloc] initWithString:s attributes:at];
        CACTPLApplyStops(m, c);
        [m drawInRect:r];
        return;
    }
    [s drawInRect:r withAttributes:at];
}

/// 以 cy 为竖直中心画单行文字
static void CACTPLDrawMid(NSString *s, CGFloat x, CGFloat cy, UIFont *f,
                          UIColor *c, CGFloat kern) {
    if (s.length == 0 || !f) return;
    CGFloat h = ceil(f.lineHeight);
    CGFloat w = CACTPLKernW(s, f, kern) + 2.0;
    CACTPLDraw(s, CGRectMake(x, cy - h / 2.0, w, h), f, c, NSTextAlignmentLeft, kern);
}

static void CACTPLFillRect(CGRect r, UIColor *c) {
    if (!c) return;
    [c setFill];
    UIRectFill(r);
}

/// 1 个物理像素高的 hairline（3x 屏上不会变成 3px 粗灰条）
static void CACTPLHairLine(CGRect r, UIColor *c) {
    CGFloat sc = [UIScreen mainScreen].scale;
    if (sc < 1.0) sc = 1.0;
    CACTPLFillRect(CGRectMake(r.origin.x, r.origin.y, r.size.width, 1.0 / sc), c);
}

static void CACTPLRoundRect(CGRect r, CGFloat rad, UIColor *fill) {
    if (!fill) return;
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:MAX(rad, 0.0)];
    [fill setFill];
    [p fill];
}

static void CACTPLStrokeRect(CGRect r, CGFloat rad, UIColor *stroke, CGFloat w) {
    if (!stroke || w <= 0) return;
    CGRect rr = CGRectInset(r, w / 2.0, w / 2.0);
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:rr
                                                     cornerRadius:MAX(rad - w / 2.0, 0.0)];
    p.lineWidth = w;
    [stroke setStroke];
    [p stroke];
}

/// AQI 等级色（优/良/轻度/中度以上）
static UIColor *CACTPLAQIColor(NSInteger aqi) {
    if (aqi < 0)    return [UIColor colorWithWhite:1.0 alpha:0.45];
    if (aqi <= 50)  return [UIColor colorWithRed:0.36 green:0.86 blue:0.55 alpha:1.0];
    if (aqi <= 100) return [UIColor colorWithRed:0.98 green:0.79 blue:0.30 alpha:1.0];
    if (aqi <= 150) return [UIColor colorWithRed:0.98 green:0.56 blue:0.26 alpha:1.0];
    return [UIColor colorWithRed:0.95 green:0.33 blue:0.36 alpha:1.0];
}

/// 大卡背景：晴天=黄昏渐变 / 雨天=深蓝渐变。全部用 Core Graphics 画，无位图。
static void CACTPLSkyGradient(CGRect b, BOOL rain) {
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (!c) return;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextSaveGState(c);
    CGContextClipToRect(c, b);

    if (rain) {
        CGFloat loc[3] = { 0.0, 0.52, 1.0 };
        CGFloat comp[12] = {
            0.055, 0.110, 0.180, 1.0,
            0.043, 0.102, 0.169, 1.0,
            0.024, 0.055, 0.086, 1.0
        };
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comp, loc, 3);
        CGContextDrawLinearGradient(c, g,
            CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b)),
            CGPointMake(CGRectGetMidX(b), CGRectGetMaxY(b)), 0);
        CGGradientRelease(g);

        CGFloat l2[2] = { 0.0, 1.0 };
        CGFloat c2[8] = { 0.27, 0.51, 0.78, 0.40, 0.27, 0.51, 0.78, 0.0 };
        CGGradientRef g2 = CGGradientCreateWithColorComponents(cs, c2, l2, 2);
        CGPoint top = CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b));
        CGContextDrawRadialGradient(c, g2, top, 0, top, CGRectGetWidth(b) * 0.92, 0);
        CGGradientRelease(g2);
    } else {
        CGFloat loc[4] = { 0.0, 0.40, 0.72, 1.0 };
        CGFloat comp[16] = {
            0.043, 0.071, 0.145, 1.0,
            0.106, 0.165, 0.290, 1.0,
            0.290, 0.227, 0.345, 1.0,
            0.760, 0.455, 0.250, 1.0
        };
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comp, loc, 4);
        CGContextDrawLinearGradient(c, g,
            CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b)),
            CGPointMake(CGRectGetMidX(b), CGRectGetMaxY(b)), 0);
        CGGradientRelease(g);

        CGFloat l2[2] = { 0.0, 1.0 };
        CGFloat c2[8] = { 1.0, 0.72, 0.44, 0.50, 1.0, 0.72, 0.44, 0.0 };
        CGGradientRef g2 = CGGradientCreateWithColorComponents(cs, c2, l2, 2);
        CGPoint bot = CGPointMake(CGRectGetMidX(b), CGRectGetMaxY(b));
        CGContextDrawRadialGradient(c, g2, bot, 0, bot, CGRectGetWidth(b) * 0.82, 0);
        CGGradientRelease(g2);
    }

    CGContextRestoreGState(c);
    CGColorSpaceRelease(cs);
}

/// 分钟级降水柱状图（最多 120 根）
static void CACTPLDrawBars(NSArray<NSNumber *> *pts, CGRect r, UIColor *tint) {
    if (pts.count < 2 || r.size.height < 4 || r.size.width < 8) return;
    double maxV = 0.4;
    for (NSNumber *n in pts) {
        if ([n isKindOfClass:[NSNumber class]] && n.doubleValue > maxV) maxV = n.doubleValue;
    }
    NSInteger n = (NSInteger)pts.count;
    if (n > 120) n = 120;
    CGFloat gap = 1.0;
    CGFloat bw = (r.size.width - gap * (CGFloat)(n - 1)) / (CGFloat)n;
    if (bw < 1.2) {
        gap = 0.5;
        bw = (r.size.width - gap * (CGFloat)(n - 1)) / (CGFloat)n;
    }
    if (bw < 0.6) bw = 0.6;
    for (NSInteger i = 0; i < n; i++) {
        double v = [pts[(NSUInteger)i] doubleValue];
        CGFloat hh;
        if (v <= 0.03) {
            hh = 1.5;
        } else {
            hh = MAX(2.5, (CGFloat)(v / maxV) * r.size.height);
        }
        CGFloat x = r.origin.x + (CGFloat)i * (bw + gap);
        CGRect br = CGRectMake(x, CGRectGetMaxY(r) - hh, bw, hh);
        CGFloat a = (v <= 0.03) ? 0.16 : (0.50 + 0.50 * CACTPLC((CGFloat)(v / maxV), 0.0, 1.0));
        UIColor *col = [tint colorWithAlphaComponent:a];
        [col setFill];
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:br cornerRadius:MIN(bw / 2.0, 1.2)];
        [p fill];
    }
}

/// 单行版 sparkline（走势线）
static void CACTPLDrawSpark(NSArray<NSNumber *> *pts, CGRect r, UIColor *tint) {
    if (pts.count < 2 || r.size.height < 4) return;
    double maxV = 0.4;
    for (NSNumber *n in pts) {
        if ([n isKindOfClass:[NSNumber class]] && n.doubleValue > maxV) maxV = n.doubleValue;
    }
    NSInteger n = (NSInteger)pts.count;
    if (n > 60) n = 60;
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (NSInteger i = 0; i < n; i++) {
        double v = [pts[(NSUInteger)i] doubleValue];
        CGFloat x = r.origin.x + r.size.width * (CGFloat)i / (CGFloat)(n - 1);
        CGFloat y = CGRectGetMaxY(r) - CACTPLC((CGFloat)(v / maxV), 0.0, 1.0) * r.size.height;
        if (i == 0) [p moveToPoint:CGPointMake(x, y)];
        else        [p addLineToPoint:CGPointMake(x, y)];
    }
    p.lineWidth = 1.4;
    p.lineJoinStyle = kCGLineJoinRound;
    p.lineCapStyle  = kCGLineCapRound;
    [tint setStroke];
    [p stroke];
}

- (CGFloat)cacTplScale {
    CGFloat fs = (_fontSize > 1.0) ? _fontSize : 13.0;
    return CACTPLC(fs / 13.0, 0.85, 1.6);
}

- (NSString *)cacTplCity {
    NSString *c = (_data.city.length ? _data.city : _city);
    if (_showDistrict && _district.length && c.length &&
        [c rangeOfString:_district].location == NSNotFound) {
        return [NSString stringWithFormat:@"%@ %@", c, _district];
    }
    return c ?: @"";
}

/// 现在有没有在下（含 5 分钟内要下）—— 决定是否自动切降水卡片
- (BOOL)cacTplRaining {
    NSArray<NSNumber *> *p = _data.minutelyPoints;
    if (p.count == 0) return NO;
    for (NSNumber *n in p) {
        if ([n isKindOfClass:[NSNumber class]] && n.doubleValue > 0.03) return YES;
    }
    return NO;
}

/// 这一帧要不要按「降水版」画（正在/即将下雨 且 开了「自动换降水卡片」）。
///
/// ★ v0.9.73：不再用 11 / 13 这种「伪编号」表示降水态。
///   10 款模板每款都有自己的降水版，编号被降水态污染之后 `switch` 会迅速失控
///   （v0.9.72 就是靠 11/13 硬编码两档，再加模板只能继续加魔法数字）。
///   现在模板编号只表示版式，降水与否是一个独立的 BOOL。
- (BOOL)cacTplRainOn {
    if (_tpl <= 0) return NO;
    if (!_rainCard) return NO;
    return [self cacTplRaining];
}

- (BOOL)cacTplSingleLine:(NSInteger)t { return (t >= 1 && t <= 3); }
- (BOOL)cacTplBigCard:(NSInteger)t    { return (t >= 7 && t <= 12); }

/// 降水单行的内容宽度（S1/S2/S3 共用）
- (CGFloat)cacTplRainRowWidth:(CGFloat)k {
    UIFont *fn = [UIFont systemFontOfSize:12.5 * k weight:UIFontWeightMedium];
    UIFont *fm = [UIFont systemFontOfSize:10.0 * k weight:UIFontWeightRegular];
    CGFloat w = 24.0 * k + 15.0 * k + 7.0 * k
              + CACTPLKernW([self cacTplRainLine], fn, 0) + 8.0 * k
              + ((_data.minutelyPoints.count > 2) ? (52.0 * k + 7.0 * k) : 0.0)
              + CACTPLKernW([self cacTplRainMM], fm, 0.3 * k) + 4.0 * k;
    return ceil(w);
}

/// S3「情报流」的指标项（顺序 = 从左到右）
- (NSArray<NSArray<NSString *> *> *)cacTplFeedItems {
    NSMutableArray<NSArray<NSString *> *> *a = [NSMutableArray array];
    if (_data.hasExtra)
        [a addObject:@[ @"体感", [NSString stringWithFormat:@"%ld°", (long)_data.apparent] ]];
    if (_data.humidity > 0)
        [a addObject:@[ @"湿度", [NSString stringWithFormat:@"%ld%%", (long)_data.humidity] ]];
    if (_data.windLevel >= 0)
        [a addObject:@[ @"风", CACWeatherWindLevelText(_data.windLevel) ]];
    else if (_data.wind > 0)
        [a addObject:@[ @"风", [NSString stringWithFormat:@"%ldkm/h", (long)_data.wind] ]];
    if (_data.aqi >= 0)
        [a addObject:@[ @"空气", (_data.aqiDesc.length ? _data.aqiDesc
                                                      : [NSString stringWithFormat:@"%ld", (long)_data.aqi]) ]];
    return a;
}

/// S3 的整行宽度（与绘制用同一套常量，改一处必须改另一处）
- (CGFloat)cacTplFeedWidth:(CGFloat)k {
    UIFont *ft = [UIFont systemFontOfSize:15.0 * k weight:UIFontWeightSemibold];
    UIFont *fv = [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightMedium];
    UIFont *fl = [UIFont systemFontOfSize:9.0 * k weight:UIFontWeightMedium];
    NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
    CGFloat w = 12.0 * k;
    w += CACTPLKernW(tt, ft, -0.2 * k);
    if (_data.desc.length) w += 6.0 * k + CACTPLKernW(_data.desc, fv, 0.2 * k);
    for (NSArray<NSString *> *kv in [self cacTplFeedItems]) {
        w += 9.0 * k;                                  // 分隔点占位
        w += CACTPLKernW(kv[0], fl, 0.4 * k) + 3.0 * k + CACTPLKernW(kv[1], fv, 0);
    }
    w += 12.0 * k;
    return ceil(w);
}

- (NSString *)cacTplRainLine {
    NSString *s = [self cacWeatherTokenValue:@"降水提醒"];
    return (s.length ? s : @"未来两小时无降水");
}

- (NSString *)cacTplRainMM {
    NSArray<NSNumber *> *p = _data.minutelyPoints;
    if (p.count == 0) return @"";
    double v = [p.firstObject doubleValue];
    if (v <= 0.03) return @"";
    return [NSString stringWithFormat:@"%.1fmm/h", v];
}

- (NSString *)cacTplRainSub {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSString *dur  = [self cacWeatherTokenValue:@"降水时长"];
    NSString *peak = [self cacWeatherTokenValue:@"降水峰值"];
    NSString *prob = [self cacWeatherTokenValue:@"降水概率"];
    if (dur.length && [dur rangeOfString:@"无降水"].location == NSNotFound) [parts addObject:dur];
    if (peak.length && [peak rangeOfString:@"无降水"].location == NSNotFound) [parts addObject:peak];
    if (prob.length) [parts addObject:prob];
    return [parts componentsJoinedByString:@" · "];
}

- (CGSize)cacTplSizeFor:(NSInteger)tpl k:(CGFloat)k {
    BOOL rain = [self cacTplRainOn];

    // ── 单行三款 ──
    if (tpl == 1) {                          // S1 微标：无底板，只靠字重和阴影
        if (rain) return CGSizeMake([self cacTplRainRowWidth:k], ceil(22.0 * k));
        UIFont *ft = [UIFont systemFontOfSize:15.0 * k weight:UIFontWeightSemibold];
        UIFont *fd = [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightRegular];
        NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
        CGFloat w = 16.0 * k + 5.0 * k + CACTPLKernW(tt, ft, -0.2 * k) + 5.0 * k;
        if (_data.desc.length) w += CACTPLKernW(_data.desc, fd, 0) + 3.0 * k;
        return CGSizeMake(ceil(w), ceil(21.0 * k));
    }
    if (tpl == 2) {                          // S2 玻璃胶囊
        if (rain) return CGSizeMake([self cacTplRainRowWidth:k], ceil(30.0 * k));
        UIFont *fc = [UIFont systemFontOfSize:11.0 * k weight:UIFontWeightMedium];
        UIFont *ft = [UIFont systemFontOfSize:14.0 * k weight:UIFontWeightSemibold];
        UIFont *fd = [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightRegular];
        NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
        CGFloat w = 24.0 * k
                  + CACTPLKernW([self cacTplCity], fc, 0.3 * k) + 9.0 * k + 1.0 + 9.0 * k
                  + CACTPLKernW(tt, ft, -0.2 * k) + 6.0 * k
                  + CACTPLKernW(_data.desc ?: @"", fd, 0) + 9.0 * k
                  + ((_data.aqi >= 0) ? (5.0 * k + 6.0 * k) : 0.0);
        return CGSizeMake(ceil(w), ceil(30.0 * k));
    }
    if (tpl == 3) {                          // S3 情报流
        if (rain) return CGSizeMake([self cacTplRainRowWidth:k], ceil(26.0 * k));
        return CGSizeMake([self cacTplFeedWidth:k], ceil(26.0 * k));
    }

    // ── 多行三款 ──
    if (tpl == 4) return CGSizeMake(300.0 * k, 176.0 * k);   // M1 小组件
    if (tpl == 5) return CGSizeMake(300.0 * k, 152.0 * k);   // M2 双栏玻璃
    if (tpl == 6) return CGSizeMake(300.0 * k, 172.0 * k);   // M3 逐小时

    // ── 大卡 ──
    if (tpl == 10) return CGSizeMake(320.0 * k, 372.0 * k);   // L4 彩云主界面
    if (tpl == 11) return CGSizeMake(320.0 * k, 300.0 * k);   // M4 降水雷达
    if (tpl == 12) return CGSizeMake(320.0 * k, 300.0 * k);   // M5 仪表
    if (tpl == 13) return CGSizeMake(320.0 * k, 216.0 * k);   // ★ v0.9.88：L5 15 天（横向滑动）
    return CGSizeMake(320.0 * k, 300.0 * k);
}

- (CGFloat)cacTplRadiusFor:(NSInteger)tpl h:(CGFloat)h {
    if (tpl == 1) return 0.0;                       // 微标无底板
    if (tpl == 2 || tpl == 3) return h / 2.0;       // 胶囊
    if (tpl == 10) return 26.0 * [self cacTplScale];// 彩云：和 App 卡片一致的圆角
    if (tpl == 13) return 24.0 * [self cacTplScale];// ★ v0.9.88：15 天卡
    if (tpl == 4 || tpl == 5 || tpl == 6) return 22.0 * [self cacTplScale];
    return 28.0 * [self cacTplScale];               // 大卡
}

- (UIImage *)cacTplImageFor:(NSInteger)tpl size:(CGSize)sz {
    if (sz.width < 8.0 || sz.height < 8.0) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    fmt.scale  = 0;                      // 跟随屏幕（3x 屏上文字不糊）
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];
    CGFloat k = [self cacTplScale];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        @try { [self cacTplDraw:tpl inRect:CGRectMake(0, 0, sz.width, sz.height) k:k]; }
        @catch (NSException *e) {}
    }];
}

/// ★ v0.9.75：给设置页「模板库」生成预览图（每款一张 PNG，写到共享目录）。
///
/// 为什么由 dylib 生成而不是设置面板自己画：
///   设置面板是独立进程，拿不到这里的绘制代码；而「预览和真实卡片必须长得一样」
///   是这一轮的核心要求。所以用**同一套 `cacTplDraw:`**、固定示例数据渲染，
///   设置页只负责读文件显示 —— 天然 1:1。
///
/// 只在 SpringBoard 进程跑一次（调用方已保证），失败会在下一拍重试。
- (void)cacWriteTemplateThumbsIfNeeded {
    static BOOL done = NO;
    if (done) return;

    CACWeatherData *keepData = _data;
    BOOL keepRain   = _rainCard;
    UIColor *keepFg = _textColor;
    BOOL keepDistrict = _showDistrict;

    CACWeatherData *demo = [self cacDemoData];
    if (!demo) return;

    _data        = demo;
    _rainCard    = NO;                      // 库里的预览统一是「非降水」形态
    _textColor   = [UIColor whiteColor];    // 彩云 / 极光 / 黑白都是深色底，固定白字
    _showDistrict = NO;

    BOOL allOK = YES;
    _tplThumbMode = YES;                   // ★ v0.9.88：缩略图里把 15 天的前几列直接画出来
    for (NSInteger t = 1; t <= 13; t++) {
        if (t == 9) continue;              // ★ v0.9.81：黑白模板已删除，不再生成预览
        @autoreleasepool {
            @try {
                CGFloat k = 0.85;           // 320 宽的卡片 → 约 272，缩略图看着正合适
                CGSize sz = [self cacTplSizeFor:t k:k];
                if (sz.width < 16.0 || sz.height < 16.0) { allOK = NO; continue; }
                UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
                fmt.opaque = NO;
                fmt.scale  = 2.0;               // 固定 2x：缩略图不需要 3x，文件小一半
                UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];
                UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
                    @try { [self cacTplDraw:t inRect:CGRectMake(0, 0, sz.width, sz.height) k:k]; }
                    @catch (NSException *e) {}
                }];
                NSString *path = CACWeatherThumbPath(t);
                NSData *png = img ? UIImagePNGRepresentation(img) : nil;
                if (!png || !path || ![png writeToFile:path atomically:YES]) allOK = NO;
            } @catch (NSException *e) { allOK = NO; }
        }
    }

    _tplThumbMode = NO;
    _data         = keepData;
    _rainCard     = keepRain;
    _textColor    = keepFg;
    _showDistrict = keepDistrict;

    done = allOK;
}

/// 预览图用的固定示例数据（南京市 · 19° 晴 · 湿度 96% · 东北风 3 级 · AQI 30 优）。
/// 数值刻意写死 —— 预览不该随真实天气抖动。
- (CACWeatherData *)cacDemoData {
    CACWeatherData *d = [CACWeatherData new];
    d.city = @"南京市";
    d.desc = @"晴朗";
    d.temp = 19;
    d.humidity = 96;
    d.wind = 12;
    d.windLevel = 3;
    d.windDirText = @"东北风";
    d.hasExtra = YES;
    d.apparent = 19;
    d.aqi = 30;
    d.aqiDesc = @"优";
    d.pm25 = 12;
    d.hasDaily = YES;
    d.tmin = 15;
    d.tmax = 23;
    d.mrMin = 17;
    d.mrMax = 23;
    d.mrDesc = @"多云";
    d.isNight = YES;
    d.cloud = 12;
    d.uv = @"弱";
    d.pressure = 1012;
    d.visibility = 18;
    d.sunrise = @"06:12";
    d.sunset = @"18:42";
    d.code = 0;
    d.ts = 0;

    NSMutableArray<NSNumber *> *pts = [NSMutableArray array];
    for (NSInteger i = 0; i < 120; i++) {
        double v = 0.0;
        if (i >= 12 && i < 62) v = 0.45 + 0.35 * sin((double)i / 7.0);
        [pts addObject:@(v)];
    }
    d.minutelyPoints = pts;
    d.minutelyProb = 62;
    d.minutely = @"正在下小雨，约 30 分钟后转小";

    d.hourlyHours = @[ @"现在", @"20", @"21", @"22", @"23", @"00", @"01" ];
    d.hourlyTemps = @[ @19, @19, @18, @18, @17, @17, @16 ];
    d.hourlyProbs = @[ @10, @15, @30, @45, @60, @40, @20 ];
    d.hourlyCodes = @[ @0, @1, @2, @3, @61, @61, @2 ];

    // ★ v0.9.88：15 天（模板库缩略图用）。数值固定，预览不该随真实天气抖。
    {
        NSArray<NSNumber *> *codes = @[ @0, @0, @2, @3, @0, @61, @61, @2, @1, @0, @3, @80, @0, @1, @2 ];
        NSArray<NSNumber *> *his   = @[ @24, @21, @21, @21, @24, @19, @20, @22, @25, @26, @23, @18, @21, @24, @22 ];
        NSArray<NSNumber *> *los   = @[ @15, @15, @13, @15, @13, @12, @11, @14, @16, @17, @15, @11, @13, @15, @14 ];
        NSArray<NSNumber *> *probs = @[ @0, @10, @60, @20, @5, @80, @75, @30, @10, @0, @15, @90, @5, @10, @20 ];
        NSArray<NSString *> *wnds  = @[ @"西北风2级", @"东北风3级", @"东南风2级", @"西南风2级",
                                        @"西南风2级", @"东风3级", @"北风2级", @"东北风2级",
                                        @"西南风3级", @"西风2级", @"西北风3级", @"北风4级",
                                        @"西南风2级", @"东风1级", @"东北风2级" ];
        NSDate *now = [NSDate date];
        NSMutableArray<NSDictionary *> *days = [NSMutableArray array];
        for (NSInteger i = 0; i < 15; i++) {
            NSDate *day = [now dateByAddingTimeInterval:86400.0 * (double)i];
            NSDateFormatter *fm = [NSDateFormatter new];
            fm.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            fm.dateFormat = @"yyyy-MM-dd";
            NSString *ds = [fm stringFromDate:day];
            [days addObject:CACDayEntry(ds, i, codes[(NSUInteger)i].integerValue,
                                        his[(NSUInteger)i].integerValue,
                                        los[(NSUInteger)i].integerValue,
                                        probs[(NSUInteger)i].integerValue,
                                        wnds[(NSUInteger)i], (i % 3 == 0) ? 46 : 62,
                                        (i % 3 == 0) ? @"优" : @"良")];
        }
        d.days = days;
    }
    return d;
}

- (void)cacApplyTemplate {
    if (!_box || !_tplView || !_data) return;
    NSInteger tpl = _tpl;                       // ★ v0.9.73：降水态不再改编号
    if (tpl <= 0) { [self cacHideTemplateViews]; return; }

    CGFloat k = [self cacTplScale];
    CGSize sz = [self cacTplSizeFor:tpl k:k];

    CGFloat maxW = 340.0;
    UIView *host = _box.superview;
    if (host && host.bounds.size.width > 20.0) maxW = host.bounds.size.width - 16.0;
    if (maxW < 48.0) maxW = 48.0;
    if (_boxW > 0) sz.width  = _boxW;      // 面板上的「整体宽度 / 高度」仍然最高优先
    if (_boxH > 0) sz.height = _boxH;
    sz.width  = CACTPLC(sz.width,  48.0, maxW);
    sz.height = CACTPLC(sz.height, 22.0, 420.0);

    _box.bounds = CGRectMake(0, 0, sz.width, sz.height);
    CGFloat rad = [self cacTplRadiusFor:tpl h:sz.height];
    _box.layer.cornerRadius = rad;
    _box.backgroundColor = [UIColor clearColor];   // 背景由模板自己画（或走毛玻璃层）
    _box.clipsToBounds = YES;

    // 经典路径的 label / 独立图标全部让位
    _label.hidden = YES;
    _iconView.hidden = YES;

    // 玻璃档：真模糊放底层，文字图画在上层
    // ★ v0.9.82：小组件 / 双栏 / 逐小时现在有**不透明**的深色卡片底（见 CACTPLCardBase），
    //   再垫一层 UIVisualEffectView 完全看不见、还白耗一次实时模糊 → 玻璃档只留给单行款 2/3。
    BOOL glass = (tpl >= 2 && tpl <= 3);
    _tplBlur.hidden = !(glass && !_transparent);
    if (!_tplBlur.hidden) {
        _tplBlur.frame = _box.bounds;
        _tplBlur.layer.cornerRadius = rad;
        _tplBlur.clipsToBounds = YES;
    }

    _tplView.hidden = NO;
    _tplView.frame  = _box.bounds;

    // ★ v0.9.82：缓存键补上「文字颜色串 + 昼夜 + 卡片底色 mood」。
    //   以前只认模板号/尺寸/温度…，改了颜色这张图还命中旧缓存 → 必须切模板才刷新。
    NSString *ck = _textColorRaw ?: @"#ffffff";
    NSString *key = [NSString stringWithFormat:@"t%ld|%.1fx%.1f|%.0f|%ld|%ld|%ld|%ld|%lu|%lu|%d|%d|%d|%d|%@",
                     (long)tpl, sz.width, sz.height, _data.ts,
                     (long)_data.temp, (long)_data.apparent, (long)_data.aqi,
                     (long)_data.humidity,
                     (unsigned long)_data.minutelyPoints.count,
                     (unsigned long)_data.hourlyTemps.count,
                     _transparent ? 1 : 0, (int)(_fontSize * 10), [self cacTplRainOn] ? 1 : 0,
                     _data.isNight ? 1 : 0, ck];
    if (!_tplView.image || ![key isEqualToString:_tplKey]) {
        _tplKey = key;
        _tplView.image = [self cacTplImageFor:tpl size:sz];
    }

    // ★ v0.9.88：15 天卡 —— 静态底之上再挂一条可横向滑动的 15 列长条。
    //   其它模板一律把长条收起来（否则切走之后它还会浮在卡片上）。
    if (tpl == 13) {
        [self cacSetupDayScrollWithSize:sz k:k key:key];
        [_box bringSubviewToFront:_dayScroll];
    } else {
        [self cacHideDayScroll];
    }

    // 模板是静态卡片：停掉跑马灯 / 翻页（否则会改 label 的 frame 和相位）
    [self cacStopBroadcast];
    [self cacStopPagerTimer];
}

- (void)cacHideTemplateViews {
    [self cacHideDayScroll];      // ★ v0.9.88：15 天卡的滚动条也要一起收
    if (_tplView) {
        _tplView.hidden = YES;
        _tplView.image  = nil;
    }
    if (_tplBlur) _tplBlur.hidden = YES;
    _tplKey = nil;
    if (_label) _label.hidden = NO;
}

- (void)cacTplDraw:(NSInteger)tpl inRect:(CGRect)b k:(CGFloat)k {
    UIColor *fg = _textColor ?: [UIColor whiteColor];
    BOOL rain = [self cacTplRainOn];

    // ★ v0.9.80：把当前字色方案交给 CACTPLDraw 系列（含缩略图渲染，天然 1:1）
    gCACTPLStops = (_textColors.count >= 2) ? _textColors : nil;
    gCACTPLTransparent = _transparent;
    gCACTPLCardMood = rain ? 2 : (_data.isNight ? 1 : 0);   // ★ v0.9.81：卡片底按天气取色

    @try {
    switch (tpl) {
        case 1:  [self cacTplDrawMicro:b  k:k fg:fg rain:rain]; break;   // S1 微标
        case 2:  [self cacTplDrawPill:b   k:k fg:fg rain:rain]; break;   // S2 玻璃胶囊
        case 3:  [self cacTplDrawFeed:b   k:k fg:fg rain:rain]; break;   // S3 情报流
        case 4:  [self cacTplDrawWidget:b k:k fg:fg];           break;   // M1 小组件
        case 5:  [self cacTplDrawDuo:b    k:k fg:fg];           break;   // M2 双栏玻璃
        case 6:  [self cacTplDrawHourly:b k:k fg:fg];           break;   // M3 逐小时
        case 8:  [self cacTplDrawAurora:b k:k fg:fg rain:rain]; break;   // L2 极光
        case 10: [self cacTplDrawCaiyun:b k:k fg:fg];            break;   // L4 彩云主界面
        case 11: [self cacTplDrawRadar:b  k:k fg:fg];            break;   // M4 降水雷达
        case 12: [self cacTplDrawGauge:b  k:k fg:fg];            break;   // M5 仪表
        case 13: [self cacTplDraw15DayBase:b k:k fg:fg];         break;   // ★ v0.9.88：L5 15 天
        default: [self cacTplDrawBig:b    k:k fg:fg rain:rain paintSky:YES]; break;  // L1
    }
    } @finally {
        gCACTPLStops = nil;
        gCACTPLCardMood = 0;
    }
}

#pragma mark - ★ v0.9.73：S1 微标 / S3 情报流 / M2 双栏 / M3 逐小时 / L2 极光 / L3 黑白

/// 带阴影的单行文字（微标没有底板，压在花壁纸上必须靠阴影托一下才读得清）
static void CACTPLDrawMidShadow(NSString *s, CGFloat x, CGFloat cy, UIFont *f,
                                UIColor *c, CGFloat kern) {
    if (s.length == 0 || !f) return;
    CGFloat h = ceil(f.lineHeight);
    CGFloat w = CACTPLKernW(s, f, kern) + 2.0;
    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.alignment = NSTextAlignmentLeft;
    p.lineBreakMode = NSLineBreakByTruncatingTail;
    NSShadow *sh = [NSShadow new];
    sh.shadowColor   = [UIColor colorWithWhite:0.0 alpha:0.55];
    sh.shadowBlurRadius = 3.0;
    sh.shadowOffset  = CGSizeMake(0.0, 1.0);
    NSMutableDictionary *at = [NSMutableDictionary dictionary];
    at[NSFontAttributeName] = f;
    at[NSForegroundColorAttributeName] = c;
    at[NSParagraphStyleAttributeName] = p;
    at[NSShadowAttributeName] = sh;
    if (kern > 0.001) at[NSKernAttributeName] = @(kern);
    [s drawInRect:CGRectMake(x, cy - h / 2.0, w, h) withAttributes:at];
}

/// 极光背景：深空底 + 三团柔光（青绿 / 紫 / 蓝）。纯 Core Graphics，无位图。
static void CACTPLAuroraGradient(CGRect b) {
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (!c) return;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextSaveGState(c);
    CGContextClipToRect(c, b);

    CGFloat W = CGRectGetWidth(b), H = CGRectGetHeight(b);
    // 底色
    CGFloat loc[3] = { 0.0, 0.55, 1.0 };
    CGFloat base[12] = {
        0.031, 0.043, 0.078, 1.0,
        0.043, 0.055, 0.106, 1.0,
        0.020, 0.024, 0.043, 1.0
    };
    CGGradientRef g0 = CGGradientCreateWithColorComponents(cs, base, loc, 3);
    CGContextDrawLinearGradient(c, g0,
        CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b)),
        CGPointMake(CGRectGetMidX(b), CGRectGetMaxY(b)), 0);
    CGGradientRelease(g0);

    // 三团柔光：位置/半径/颜色都是相对卡片尺寸的，缩放时不变形
    struct { CGFloat px, py, pr; CGFloat r, g, bl, a; } blobs[3] = {
        { 0.18, 0.10, 0.95, 0.12, 0.82, 0.76, 0.55 },   // 青绿
        { 0.86, 0.26, 0.85, 0.48, 0.36, 1.00, 0.42 },   // 紫
        { 0.50, 1.02, 1.10, 0.18, 0.42, 1.00, 0.38 },   // 蓝
    };
    for (NSInteger i = 0; i < 3; i++) {
        CGFloat l[2] = { 0.0, 1.0 };
        CGFloat comp[8] = { blobs[i].r, blobs[i].g, blobs[i].bl, blobs[i].a,
                            blobs[i].r, blobs[i].g, blobs[i].bl, 0.0 };
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comp, l, 2);
        CGPoint ctr = CGPointMake(CGRectGetMinX(b) + W * blobs[i].px,
                                 CGRectGetMinY(b) + H * blobs[i].py);
        CGContextDrawRadialGradient(c, g, ctr, 0, ctr, W * blobs[i].pr, 0);
        CGGradientRelease(g);
    }

    // 顶部一层极薄的亮边，模拟玻璃厚度
    CGFloat hl[2] = { 0.0, 1.0 };
    CGFloat hc[8] = { 1.0, 1.0, 1.0, 0.16, 1.0, 1.0, 1.0, 0.0 };
    CGGradientRef gh = CGGradientCreateWithColorComponents(cs, hc, hl, 2);
    CGContextDrawLinearGradient(c, gh,
        CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b)),
        CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b) + H * 0.35), 0);
    CGGradientRelease(gh);

    CGContextRestoreGState(c);
    CGColorSpaceRelease(cs);
}

// ── S1 微标（无底板：图标 + 温度 + 天气，靠字重与阴影浮在壁纸上）──
- (void)cacTplDrawMicro:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg rain:(BOOL)rain {
    if (rain) { [self cacTplDrawRainRow:b k:k fg:fg]; return; }
    CGFloat cy = CGRectGetMidY(b);
    CGFloat x = 0;
    UIImage *ic = [self cacIconImageAtSize:15.0 * k];
    if (ic) {
        [ic drawInRect:CGRectMake(x, cy - 7.5 * k, 15.0 * k, 15.0 * k)];
        x += 15.0 * k + 5.0 * k;
    }
    NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
    UIFont *ft = [UIFont systemFontOfSize:15.0 * k weight:UIFontWeightSemibold];
    CACTPLDrawMidShadow(tt, x, cy, ft, fg, -0.2 * k);
    x += CACTPLKernW(tt, ft, -0.2 * k) + 5.0 * k;
    if (_data.desc.length) {
        UIFont *fd = [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightRegular];
        CACTPLDrawMidShadow(_data.desc, x, cy, fd, [fg colorWithAlphaComponent:0.92], 0);
    }
}

// ── 降水单行（S1/S2/S3 共用）：雨伞 + 一句话 + 走势线 + 当前强度 ──
- (void)cacTplDrawRainRow:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg {
    (void)fg;
    CGFloat cy = CGRectGetMidY(b);
    UIColor *accent = [UIColor colorWithRed:0.62 green:0.83 blue:1.0 alpha:1.0];
    CGFloat x = 12.0 * k;

    UIImage *umb = [UIImage systemImageNamed:@"umbrella.fill"];
    if (umb) {
        UIImage *im = [umb imageWithTintColor:accent
                                renderingMode:UIImageRenderingModeAlwaysOriginal];
        CGFloat isz = 15.0 * k;
        [im drawInRect:CGRectMake(x, cy - isz / 2.0, isz, isz)];
        x += isz + 7.0 * k;
    }

    UIFont *fn = [UIFont systemFontOfSize:12.5 * k weight:UIFontWeightMedium];
    NSString *line = [self cacTplRainLine];
    CACTPLDrawMid(line, x, cy, fn, accent, 0);
    x += CACTPLKernW(line, fn, 0) + 8.0 * k;

    if (_data.minutelyPoints.count > 2) {
        CGRect sr = CGRectMake(x, cy - 7.0 * k, 52.0 * k, 14.0 * k);
        CACTPLDrawSpark(_data.minutelyPoints, sr, accent);
        x += 52.0 * k + 7.0 * k;
    }

    NSString *mm = [self cacTplRainMM];
    if (mm.length) {
        UIFont *fm = [UIFont systemFontOfSize:10.0 * k weight:UIFontWeightRegular];
        CACTPLDrawMid(mm, x, cy, fm, [accent colorWithAlphaComponent:0.85], 0.3 * k);
    }
}

// ── S3 情报流（一行跑马灯式的信息串：温度 + 天气 + 体感 / 湿度 / 风 / 空气）──
- (void)cacTplDrawFeed:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg rain:(BOOL)rain {
    CGFloat h = b.size.height;
    if (!_transparent) {
        CACTPLRoundRect(b, h / 2.0, [UIColor colorWithWhite:1.0 alpha:0.06]);
        CACTPLStrokeRect(b, h / 2.0, [UIColor colorWithWhite:1.0 alpha:0.13], 1.0);
    }
    if (rain) { [self cacTplDrawRainRow:b k:k fg:fg]; return; }

    CGFloat cy = CGRectGetMidY(b);
    UIFont *ft = [UIFont systemFontOfSize:15.0 * k weight:UIFontWeightSemibold];
    UIFont *fv = [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightMedium];
    UIFont *fl = [UIFont systemFontOfSize:9.0 * k weight:UIFontWeightMedium];
    CGFloat x = 12.0 * k;

    NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
    CACTPLDrawMid(tt, x, cy, ft, fg, -0.2 * k);
    x += CACTPLKernW(tt, ft, -0.2 * k);
    if (_data.desc.length) {
        x += 6.0 * k;
        CACTPLDrawMid(_data.desc, x, cy, fv, [fg colorWithAlphaComponent:0.72], 0.2 * k);
        x += CACTPLKernW(_data.desc, fv, 0.2 * k);
    }

    for (NSArray<NSString *> *kv in [self cacTplFeedItems]) {
        x += 9.0 * k;
        UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:
                             CGRectMake(x - 4.5 * k, cy - 1.2 * k, 2.4 * k, 2.4 * k)];
        [[fg colorWithAlphaComponent:0.30] setFill];
        [dot fill];

        CACTPLDrawMid(kv[0], x, cy, fl, [fg colorWithAlphaComponent:0.42], 0.4 * k);
        x += CACTPLKernW(kv[0], fl, 0.4 * k) + 3.0 * k;
        CACTPLDrawMid(kv[1], x, cy, fv, [fg colorWithAlphaComponent:0.92], 0);
        x += CACTPLKernW(kv[1], fv, 0);
    }
}

// ── M2 双栏玻璃（左：大字温度；右：2×2 指标；中间一条竖 hairline）──
- (void)cacTplDrawDuo:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg {
    CGFloat W = b.size.width, H = b.size.height;
    CACTPLCardBase(b, 22.0 * k, k);          // ★ v0.9.80：统一卡片底
    CGFloat pad = 18.0 * k;

    // 左栏
    NSString *city = [[self cacTplCity] uppercaseString];
    CACTPLDraw(city, CGRectMake(pad, pad, (W - pad * 2.0) * 0.42, 13.0 * k),
               [UIFont systemFontOfSize:10.0 * k weight:UIFontWeightSemibold],
               [fg colorWithAlphaComponent:0.52], NSTextAlignmentLeft, 1.2 * k);

    NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
    CACTPLDraw(tt, CGRectMake(pad - 2.0 * k, pad + 16.0 * k, 160.0 * k, 56.0 * k),
               [UIFont systemFontOfSize:46.0 * k weight:UIFontWeightUltraLight],
               fg, NSTextAlignmentLeft, -2.0 * k);

    if (_data.desc.length) {
        CACTPLDraw(_data.desc, CGRectMake(pad, H - pad - 16.0 * k, (W - pad * 2.0) * 0.44, 16.0 * k),
                   [UIFont systemFontOfSize:12.0 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.80], NSTextAlignmentLeft, 0.2 * k);
    }

    // 竖分隔
    CGFloat sc = [UIScreen mainScreen].scale;
    if (sc < 1.0) sc = 1.0;
    CGFloat dx = pad + (W - pad * 2.0) * 0.44 + 10.0 * k;
    CACTPLFillRect(CGRectMake(dx, pad, 1.0 / sc, H - pad * 2.0),
                   [fg colorWithAlphaComponent:0.12]);

    // 右栏 2×2
    CGFloat rx = dx + 14.0 * k;
    CGFloat rw = W - rx - pad;
    if (rw < 40.0 * k) rw = 40.0 * k;
    CGFloat colW = rw / 2.0;

    NSString *wind = @"—";
    if (_data.windLevel >= 0) wind = CACWeatherWindLevelText(_data.windLevel);
    else if (_data.wind > 0)  wind = [NSString stringWithFormat:@"%ldkm/h", (long)_data.wind];
    NSString *air = @"—";
    if (_data.aqiDesc.length) air = (_data.aqi >= 0
                                    ? [NSString stringWithFormat:@"%@ %ld", _data.aqiDesc, (long)_data.aqi]
                                    : _data.aqiDesc);
    else if (_data.aqi >= 0)  air = [NSString stringWithFormat:@"%ld", (long)_data.aqi];

    NSArray<NSString *> *keys = @[ @"体感", @"湿度", @"风", @"空气" ];
    NSArray<NSString *> *vals = @[
        (_data.hasExtra ? [NSString stringWithFormat:@"%ld°", (long)_data.apparent] : @"—"),
        (_data.humidity > 0 ? [NSString stringWithFormat:@"%ld%%", (long)_data.humidity] : @"—"),
        wind, air
    ];
    CGFloat rowY[2] = { pad + 4.0 * k, H / 2.0 + 2.0 * k };
    for (NSInteger i = 0; i < 4; i++) {
        CGFloat x = rx + colW * (CGFloat)(i % 2);
        CGFloat y = rowY[i / 2];
        CACTPLDraw(keys[(NSUInteger)i], CGRectMake(x, y, colW, 11.0 * k),
                   [UIFont systemFontOfSize:9.0 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.40], NSTextAlignmentLeft, 0.6 * k);
        CACTPLDraw(vals[(NSUInteger)i], CGRectMake(x, y + 12.0 * k, colW, 16.0 * k),
                   [UIFont systemFontOfSize:12.5 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.92], NSTextAlignmentLeft, 0);
    }
}

// ── M3 逐小时（顶部当前温度 + 未来 6 小时柱状走势）──
//
// 数据：两个源都会给 `hourlyTemps`（open-meteo hourly / 彩云 hourlysteps）。
// 拿不到时**不画假数据**，退回「用分钟级降水点采样 6 段」并标注 0′/20′/…，
// 这样至少还是一张有信息量的图，而不是一片空白。
- (void)cacTplDrawHourly:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg {
    CGFloat W = b.size.width, H = b.size.height;
    CACTPLCardBase(b, 22.0 * k, k);          // ★ v0.9.80：统一卡片底
    CGFloat pad = 16.0 * k;

    // 顶部：大字温度 + 右侧天气 / 高低温
    NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
    CACTPLDraw(tt, CGRectMake(pad - 1.0 * k, pad - 4.0 * k, 150.0 * k, 42.0 * k),
               [UIFont systemFontOfSize:30.0 * k weight:UIFontWeightSemibold],
               fg, NSTextAlignmentLeft, -0.8 * k);

    CGFloat rx = W - pad - 130.0 * k;
    if (rx < pad + 80.0 * k) rx = pad + 80.0 * k;
    if (_data.desc.length) {
        CACTPLDraw(_data.desc, CGRectMake(rx, pad - 1.0 * k, W - pad - rx, 14.0 * k),
                   [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.78], NSTextAlignmentRight, 0.2 * k);
    }
    if (_data.hasDaily) {
        NSString *hl = [NSString stringWithFormat:@"%ld° / %ld°", (long)_data.tmin, (long)_data.tmax];
        CACTPLDraw(hl, CGRectMake(rx, pad + 15.0 * k, W - pad - rx, 13.0 * k),
                   [UIFont systemFontOfSize:10.5 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.42], NSTextAlignmentRight, 0.2 * k);
    }

    CGFloat lineY = pad + 42.0 * k;
    CACTPLHairLine(CGRectMake(pad, lineY, W - pad * 2.0, 1.0),
                   [fg colorWithAlphaComponent:0.10]);

    // 列数据
    NSInteger cols = 6;
    NSMutableArray<NSString *> *labels = [NSMutableArray array];
    NSMutableArray<NSNumber *> *bars = [NSMutableArray array];      // 0~1
    NSMutableArray<NSString *> *temps = [NSMutableArray array];
    if (_data.hourlyTemps.count >= 2) {
        for (NSInteger i = 0; i < cols && i < (NSInteger)_data.hourlyTemps.count; i++) {
            NSString *hh = (i < (NSInteger)_data.hourlyHours.count) ? _data.hourlyHours[(NSUInteger)i] : @"";
            [labels addObject:(i == 0 ? @"现在" : (hh.length ? [NSString stringWithFormat:@"%@时", hh] : @"—"))];
            NSInteger p = (i < (NSInteger)_data.hourlyProbs.count)
                        ? _data.hourlyProbs[(NSUInteger)i].integerValue : -1;
            [bars addObject:@(p < 0 ? 0.0 : (CGFloat)p / 100.0)];
            [temps addObject:[NSString stringWithFormat:@"%ld°",
                              (long)_data.hourlyTemps[(NSUInteger)i].integerValue]];
        }
    } else if (_data.minutelyPoints.count >= 12) {
        NSArray<NSNumber *> *p = _data.minutelyPoints;
        for (NSInteger i = 0; i < cols; i++) {
            NSInteger from = i * 20;
            NSInteger to   = MIN(from + 20, (NSInteger)p.count);
            double peak = 0;
            for (NSInteger j = from; j < to; j++) {
                double v = [p[(NSUInteger)j] doubleValue];
                if (v > peak) peak = v;
            }
            [labels addObject:(i == 0 ? @"现在" : [NSString stringWithFormat:@"%ld′", (long)(i * 20)])];
            [bars addObject:@(CACTPLC((CGFloat)(peak / 2.0), 0.0, 1.0))];
            [temps addObject:@""];                       // 没有温度就空着，不编
        }
    }
    if (labels.count == 0) return;

    CGFloat areaTop = lineY + 10.0 * k;
    CGFloat areaBot = H - pad - 14.0 * k;
    if (areaBot < areaTop + 20.0 * k) areaBot = areaTop + 20.0 * k;
    CGFloat colW = (W - pad * 2.0) / (CGFloat)labels.count;

    UIColor *accent = [UIColor colorWithRed:0.62 green:0.83 blue:1.0 alpha:1.0];
    for (NSInteger i = 0; i < (NSInteger)labels.count; i++) {
        CGFloat x = pad + colW * (CGFloat)i;
        CGFloat cx = x + colW / 2.0;

        CACTPLDraw(labels[(NSUInteger)i], CGRectMake(x, areaTop, colW, 11.0 * k),
                   [UIFont systemFontOfSize:9.0 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.40], NSTextAlignmentCenter, 0.2 * k);

        // 柱子：高度 = 降水概率（0 也给一条极浅的底线，视觉上是一行）
        CGFloat bmaxH = areaBot - (areaTop + 15.0 * k) - 15.0 * k;
        if (bmaxH < 6.0 * k) bmaxH = 6.0 * k;
        CGFloat prob = bars[(NSUInteger)i].doubleValue;
        CGFloat bh = MAX(2.0 * k, bmaxH * prob);
        CGFloat bw = MIN(9.0 * k, colW * 0.5);
        CGRect br = CGRectMake(cx - bw / 2.0, areaBot - 15.0 * k - bh, bw, bh);
        CGFloat alpha = (prob <= 0.001) ? 0.14 : (0.35 + 0.55 * prob);
        [[accent colorWithAlphaComponent:alpha] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:br cornerRadius:bw / 2.0] fill];

        NSString *tv = temps[(NSUInteger)i];
        if (tv.length) {
            CACTPLDraw(tv, CGRectMake(x, areaBot - 13.0 * k, colW, 14.0 * k),
                       [UIFont systemFontOfSize:11.0 * k weight:UIFontWeightMedium],
                       [fg colorWithAlphaComponent:0.90], NSTextAlignmentCenter, 0);
        }
    }
}

// ── L2 极光玻璃（极光背景 + 内嵌玻璃面板 + 大卡内容）──
- (void)cacTplDrawAurora:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg rain:(BOOL)rain {
    CACTPLAuroraGradient(b);
    CGRect panel = CGRectInset(b, 7.0 * k, 7.0 * k);
    CACTPLRoundRect(panel, 22.0 * k, [UIColor colorWithWhite:1.0 alpha:0.050]);
    CACTPLStrokeRect(panel, 22.0 * k, [UIColor colorWithWhite:1.0 alpha:0.13], 1.0);
    // 内容复用大卡排版（不再自己画天空）
    [self cacTplDrawBig:b k:k fg:fg rain:rain paintSky:NO];
}

#pragma mark - ★ v0.9.75：彩云主界面 / 雷达 / 仪表（编号 10 / 11 / 12）

/// SF Symbol 画进指定矩形（无图就静默跳过，不画占位框）
static void CACTPLSymbol(NSString *name, CGRect r, UIColor *tint) {
    if (![name isKindOfClass:[NSString class]] || name.length == 0) return;
    UIImage *img = [UIImage systemImageNamed:name];
    if (!img) return;
    UIImage *t = tint ? [img imageWithTintColor:tint renderingMode:UIImageRenderingModeAlwaysOriginal] : img;
    [t drawInRect:r];
}

/// 彩云主界面的夜空底：深蓝渐变 + 星点 + 右上月牙。
static void CACTPLCaiyunSky(CGRect b, BOOL night) {
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (!c) return;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextSaveGState(c);
    CGContextClipToRect(c, b);
    CGFloat W = CGRectGetWidth(b), H = CGRectGetHeight(b);

    CGFloat loc[3] = { 0.0, 0.55, 1.0 };
    CGFloat nightComp[12] = {
        0.055, 0.098, 0.255, 1.0,
        0.118, 0.212, 0.455, 1.0,
        0.255, 0.373, 0.588, 1.0
    };
    // 白天：彩云 App 那种「从深空蓝到浅天蓝」的日间天空
    CGFloat dayComp[12] = {
        0.145, 0.318, 0.612, 1.0,
        0.267, 0.494, 0.792, 1.0,
        0.529, 0.702, 0.878, 1.0
    };
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, night ? nightComp : dayComp, loc, 3);
    CGContextDrawLinearGradient(c, g,
        CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b)),
        CGPointMake(CGRectGetMidX(b), CGRectGetMaxY(b)), 0);
    CGGradientRelease(g);

    if (!night) {                       // 白天不画星月，直接结束（省一遍 CG 状态）
        CGContextRestoreGState(c);
        CGColorSpaceRelease(cs);
        return;
    }

    // 星点：固定线性同余序列 —— 同一张卡片每次渲染位置一致，不会「闪烁」
    unsigned seed = 20260124u;
    for (NSInteger i = 0; i < 46; i++) {
        seed = seed * 1664525u + 1013904223u;
        CGFloat rx = (CGFloat)((seed >> 8) % 1000u) / 1000.0;
        seed = seed * 1664525u + 1013904223u;
        CGFloat ry = (CGFloat)((seed >> 8) % 1000u) / 1000.0;
        if (ry > 0.66) continue;                       // 下半部留给指标格
        seed = seed * 1664525u + 1013904223u;
        CGFloat rr = 0.7 + (CGFloat)((seed >> 8) % 100u) / 100.0 * 0.9;
        seed = seed * 1664525u + 1013904223u;
        CGFloat aa = 0.14 + (CGFloat)((seed >> 8) % 100u) / 100.0 * 0.55;
        CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:1.0 alpha:aa].CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(CGRectGetMinX(b) + rx * W,
                                                 CGRectGetMinY(b) + ry * H, rr, rr));
    }

    // 月牙：大圆 - 偏移圆（even-odd 挖洞），外加一层柔光
    CGFloat scale = H / 372.0;
    CGFloat mx = CGRectGetMinX(b) + W * 0.815;
    CGFloat my = CGRectGetMinY(b) + H * 0.185;
    CGFloat mr = 25.0 * scale;
    CGFloat gl[2] = { 0.0, 1.0 };
    CGFloat gc[8] = { 1.0, 0.98, 0.86, 0.30, 1.0, 0.98, 0.86, 0.0 };
    CGGradientRef gg = CGGradientCreateWithColorComponents(cs, gc, gl, 2);
    CGContextDrawRadialGradient(c, gg, CGPointMake(mx, my), mr * 0.35,
                                CGPointMake(mx, my), mr * 2.6, 0);
    CGGradientRelease(gg);

    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddEllipseInRect(path, NULL, CGRectMake(mx - mr, my - mr, mr * 2.0, mr * 2.0));
    CGPathAddEllipseInRect(path, NULL,
        CGRectMake(mx - mr + mr * 0.62, my - mr - mr * 0.20, mr * 2.0, mr * 2.0));
    CGContextAddPath(c, path);
    CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:1.0 alpha:0.93].CGColor);
    CGContextEOFillPath(c);
    CGPathRelease(path);

    CGContextRestoreGState(c);
    CGColorSpaceRelease(cs);
}

/// 一格玻璃指标：左图标 + 右侧「值 / 标签」两行（彩云主界面那六块）
static void CACTPLMetricTile(CGRect r, NSString *symbol, NSString *value,
                             NSString *label, UIColor *fg, CGFloat k) {
    CACTPLRoundRect(r, 11.0 * k, [UIColor colorWithWhite:1.0 alpha:0.115]);
    CACTPLStrokeRect(r, 11.0 * k, [UIColor colorWithWhite:1.0 alpha:0.14], 0.8);

    CGFloat icon = 15.0 * k;
    CACTPLSymbol(symbol, CGRectMake(CGRectGetMinX(r) + 11.0 * k,
                                    CGRectGetMidY(r) - icon / 2.0, icon, icon),
                 [fg colorWithAlphaComponent:0.62]);

    CGFloat tx = CGRectGetMinX(r) + 11.0 * k + icon + 8.0 * k;
    CGFloat tw = CGRectGetMaxX(r) - 9.0 * k - tx;
    if (tw < 20.0 * k) tw = 20.0 * k;
    CACTPLDraw(value, CGRectMake(tx, CGRectGetMinY(r) + 7.0 * k, tw, 16.0 * k),
               [UIFont systemFontOfSize:12.5 * k weight:UIFontWeightSemibold],
               [fg colorWithAlphaComponent:0.96], NSTextAlignmentLeft, 0.1 * k);
    CACTPLDraw(label, CGRectMake(tx, CGRectGetMinY(r) + 23.0 * k, tw, 12.0 * k),
               [UIFont systemFontOfSize:8.5 * k weight:UIFontWeightRegular],
               [fg colorWithAlphaComponent:0.44], NSTextAlignmentLeft, 0.2 * k);
}

/// 环形进度（仪表模版）
static void CACTPLRing(CGRect r, CGFloat pct, UIColor *tint, CGFloat k) {
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (!c) return;
    CGFloat lw = 5.0 * k;
    CGPoint ctr = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
    CGFloat rad = (CGRectGetWidth(r) - lw) / 2.0;
    if (rad < 4.0 * k) return;

    CGContextSetLineWidth(c, lw);
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetStrokeColorWithColor(c, [UIColor colorWithWhite:1.0 alpha:0.13].CGColor);
    CGContextAddArc(c, ctr.x, ctr.y, rad, 0, (CGFloat)M_PI * 2.0, 0);
    CGContextStrokePath(c);

    if (pct < 0) pct = 0;
    if (pct > 1) pct = 1;
    if (pct > 0.001) {
        CGContextSetStrokeColorWithColor(c, tint.CGColor);
        CGContextAddArc(c, ctr.x, ctr.y, rad,
                        (CGFloat)(-M_PI_2),
                        (CGFloat)(-M_PI_2 + M_PI * 2.0 * pct), 0);
        CGContextStrokePath(c);
    }
}

// ── L4 彩云主界面（用户给的截图：夜空 + 大温度 + 六格玻璃指标）──
- (void)cacTplDrawCaiyun:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg {
    CACTPLCaiyunSky(b, _data.isNight);

    CGFloat W = b.size.width, H = b.size.height;
    CGFloat pad = 16.0 * k;

    // ★ v0.9.81：**「明日」块挪到左侧**（用户要求；其它模板一律不动）。
    //   既然左上是明日，大温度 / 天气描述就不能再按整卡居中 —— 改成「右半边居中」，
    //   否则 82pt 的大字会压到明日块上。cx = 左侧留出 leftW 之后的区域中心。
    CGFloat leftW = 104.0 * k;
    CGFloat cx = pad + leftW + (W - pad * 2.0 - leftW) / 2.0;

    // 顶部：城市（左） / 更新时间（右）
    CACTPLDraw([self cacTplCity], CGRectMake(pad, 14.0 * k, W - pad * 2.0 - 78.0 * k, 14.0 * k),
               [UIFont systemFontOfSize:11.0 * k weight:UIFontWeightSemibold],
               [fg colorWithAlphaComponent:0.90], NSTextAlignmentLeft, 0.3 * k);

    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"HH:mm";
    CACTPLDraw([NSString stringWithFormat:@"%@ 更新", [df stringFromDate:[NSDate date]]],
               CGRectMake(W - pad - 96.0 * k, 14.0 * k, 96.0 * k, 13.0 * k),
               [UIFont systemFontOfSize:9.0 * k weight:UIFontWeightRegular],
               [fg colorWithAlphaComponent:0.38], NSTextAlignmentRight, 0.3 * k);

    // ★ v0.9.81：左侧「明日」块（原先在右上，用户要求改到左边）
    [self cacTplDrawTomorrow:CGRectMake(pad, 34.0 * k, leftW, 52.0 * k)
                          k:k fg:fg compact:YES];

    // 大温度（右半边居中）
    NSString *tt = [NSString stringWithFormat:@"%ld", (long)_data.temp];
    UIFont *ft = [UIFont systemFontOfSize:82.0 * k weight:UIFontWeightLight];
    CGFloat tw = CACTPLKernW(tt, ft, -2.0 * k);
    CGFloat tx = cx - tw / 2.0 - 6.0 * k;
    CACTPLDraw(tt, CGRectMake(tx, 34.0 * k, tw + 10.0 * k, 92.0 * k), ft,
               [fg colorWithAlphaComponent:0.98], NSTextAlignmentLeft, -2.0 * k);
    CACTPLDraw(@"°", CGRectMake(tx + tw - 1.0 * k, 40.0 * k, 30.0 * k, 30.0 * k),
               [UIFont systemFontOfSize:28.0 * k weight:UIFontWeightLight],
               [fg colorWithAlphaComponent:0.90], NSTextAlignmentLeft, 0);

    // 天气描述（居中，前面一个小月亮 / 太阳）
    NSString *desc = (_data.desc.length ? _data.desc : @"—");
    UIFont *fd = [UIFont systemFontOfSize:12.0 * k weight:UIFontWeightMedium];
    CGFloat dw = CACTPLKernW(desc, fd, 0.6 * k);
    CGFloat symW = 14.0 * k;
    CGFloat totalW = symW + 5.0 * k + dw;
    CGFloat dx = cx - totalW / 2.0;          // ★ v0.9.81：跟着大温度走右半边
    CACTPLSymbol((_data.isNight ? @"moon.fill" : @"sun.max.fill"),
                 CGRectMake(dx, 126.0 * k, symW, symW),
                 [fg colorWithAlphaComponent:0.72]);
    CACTPLDraw(desc, CGRectMake(dx + symW + 5.0 * k, 124.0 * k, dw + 6.0 * k, 16.0 * k),
               fd, [fg colorWithAlphaComponent:0.82], NSTextAlignmentLeft, 0.6 * k);

    // 六格指标（2 列 × 3 行）
    CGFloat gap = 8.0 * k;
    CGFloat tileW = (W - pad * 2.0 - gap) / 2.0;
    CGFloat tileH = 44.0 * k;
    CGFloat top = 152.0 * k;

    NSString *windVal = @"—";
    NSString *windLab = @"风速";
    if (_data.windDirText.length || _data.windLevel >= 0) {
        NSString *dir = _data.windDirText.length ? _data.windDirText : @"风";
        NSString *lv  = (_data.windLevel >= 0
                         ? [NSString stringWithFormat:@"%@ %ld级", dir, (long)_data.windLevel]
                         : (_data.wind > 0 ? [NSString stringWithFormat:@"%ldkm/h", (long)_data.wind] : dir));
        windVal = lv;
        windLab = @"风向风力";
    }
    NSString *airVal = @"—";
    if (_data.aqi >= 0) {
        airVal = (_data.aqiDesc.length
                  ? [NSString stringWithFormat:@"%ld %@", (long)_data.aqi, _data.aqiDesc]
                  : [NSString stringWithFormat:@"%ld", (long)_data.aqi]);
    } else if (_data.aqiDesc.length) {
        airVal = _data.aqiDesc;
    }
    NSString *pmVal = (_data.pm25 >= 0 ? [NSString stringWithFormat:@"%ld μg/m³", (long)_data.pm25] : @"—");
    NSString *sunVal = @"—";
    if (_data.sunrise.length && _data.sunset.length)
        sunVal = [NSString stringWithFormat:@"%@ · %@", _data.sunrise, _data.sunset];
    else if (_data.sunset.length) sunVal = _data.sunset;

    NSArray<NSArray<NSString *> *> *tiles = @[
        @[ @"thermometer.medium", (_data.hasExtra ? [NSString stringWithFormat:@"%ld°", (long)_data.apparent] : @"—"), @"体感温度" ],
        @[ @"wind",               windVal, windLab ],
        @[ @"humidity.fill",      (_data.humidity > 0 ? [NSString stringWithFormat:@"%ld%%", (long)_data.humidity] : @"—"), @"相对湿度" ],
        @[ @"aqi.medium",         airVal,  @"空气质量" ],
        @[ @"aqi.low",            pmVal,   @"空气详情" ],
        @[ @"sunset.fill",        sunVal,  @"朝晚霞图层" ],
    ];
    for (NSInteger i = 0; i < (NSInteger)tiles.count; i++) {
        NSInteger col = i % 2, row = i / 2;
        CGRect r = CGRectMake(pad + col * (tileW + gap),
                              top + row * (tileH + gap), tileW, tileH);
        CACTPLMetricTile(r, tiles[i][0], tiles[i][1], tiles[i][2], fg, k);
    }

    // 底部：今日 / 明日（彩云那种一行两段）
    CGFloat by = H - 28.0 * k;
    NSString *today = (_data.hasDaily
        ? [NSString stringWithFormat:@"今天 %ld°~%ld°", (long)_data.tmin, (long)_data.tmax] : @"今天 —");
    NSString *tmr = @"";
    if (_data.mrDesc.length || _data.mrMax != 0 || _data.mrMin != 0)
        tmr = [NSString stringWithFormat:@"   明天 %ld°~%ld°", (long)_data.mrMin, (long)_data.mrMax];
    NSString *foot = [today stringByAppendingString:tmr];
    CACTPLDraw(foot, CGRectMake(pad, by, W - pad * 2.0, 14.0 * k),
               [UIFont systemFontOfSize:10.0 * k weight:UIFontWeightRegular],
               [fg colorWithAlphaComponent:0.50], NSTextAlignmentLeft, 0.3 * k);
}

// ── M4 降水雷达（把 /minutely 的 120 分钟单独做成一张卡）──
- (void)cacTplDrawRadar:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg {
    CGFloat W = b.size.width, H = b.size.height;
    CGFloat pad = 18.0 * k;

    // 深蓝黑底 + 顶部一点冷光，像雷达屏
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (c) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextSaveGState(c);
        CGContextClipToRect(c, b);
        CGFloat loc[2] = { 0.0, 1.0 };
        CGFloat comp[8] = { 0.043, 0.075, 0.125, 1.0, 0.016, 0.027, 0.043, 1.0 };
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comp, loc, 2);
        CGContextDrawLinearGradient(c, g,
            CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b)),
            CGPointMake(CGRectGetMidX(b), CGRectGetMaxY(b)), 0);
        CGGradientRelease(g);
        CGContextRestoreGState(c);
        CGColorSpaceRelease(cs);
    }

    CACTPLDraw([self cacTplCity], CGRectMake(pad, pad, W - pad * 2.0 - 70.0 * k, 13.0 * k),
               [UIFont systemFontOfSize:9.5 * k weight:UIFontWeightMedium],
               [fg colorWithAlphaComponent:0.55], NSTextAlignmentLeft, 1.8 * k);

    BOOL raining = [self cacTplRaining];
    NSString *head = [self cacTplRainLine];
    CACTPLDrawWrap(head, CGRectMake(pad, pad + 18.0 * k, W - pad * 2.0, 44.0 * k),
                   [UIFont systemFontOfSize:17.0 * k weight:UIFontWeightSemibold],
                   fg, NSTextAlignmentLeft);

    NSString *sub = [self cacTplRainSub];
    if (sub.length) {
        CACTPLDraw(sub, CGRectMake(pad, pad + 66.0 * k, W - pad * 2.0, 14.0 * k),
                   [UIFont systemFontOfSize:10.0 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.46], NSTextAlignmentLeft, 0.2 * k);
    }

    // 柱状图
    CGFloat chartY = pad + 88.0 * k;
    CGFloat chartH = H - chartY - 74.0 * k;
    if (chartH < 30.0 * k) chartH = 30.0 * k;
    UIColor *accent = raining
        ? [UIColor colorWithRed:0.42 green:0.74 blue:1.0 alpha:1.0]
        : [UIColor colorWithWhite:1.0 alpha:0.22];
    CGRect cr = CGRectMake(pad, chartY, W - pad * 2.0, chartH);
    if (_data.minutelyPoints.count) {
        CACTPLDrawBars(_data.minutelyPoints, cr, accent);
    } else {
        CACTPLHairLine(CGRectMake(pad, CGRectGetMidY(cr), W - pad * 2.0, 1.0),
                       [fg colorWithAlphaComponent:0.10]);
        CACTPLDraw(@"暂无分钟级降水数据", CGRectMake(pad, CGRectGetMidY(cr) - 8.0 * k, W - pad * 2.0, 14.0 * k),
                   [UIFont systemFontOfSize:10.0 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.34], NSTextAlignmentCenter, 0.2 * k);
    }

    // 底部三格：峰值 / 概率 / 累计
    CGFloat tileY = H - pad - 46.0 * k;
    CGFloat gap = 8.0 * k;
    CGFloat tw3 = (W - pad * 2.0 - gap * 2.0) / 3.0;
    NSString *peak = [self cacWeatherTokenValue:@"降水峰值"];
    if ([peak rangeOfString:@"无降水"].location != NSNotFound) peak = @"—";
    if ([peak hasPrefix:@"峰值"]) peak = [peak substringFromIndex:2];
    NSString *prob = [self cacWeatherTokenValue:@"降水概率"];
    if ([prob hasPrefix:@"概率"]) prob = [prob substringFromIndex:2];
    if (!prob.length) prob = @"—";
    double sum = 0;
    for (NSNumber *n in _data.minutelyPoints) sum += n.doubleValue / 60.0;
    NSString *total = (_data.minutelyPoints.count
                       ? [NSString stringWithFormat:@"%.1fmm", sum] : @"—");

    NSArray<NSArray<NSString *> *> *cells = @[
        @[ @"峰值", peak ], @[ @"概率", prob ], @[ @"累计", total ]
    ];
    for (NSInteger i = 0; i < 3; i++) {
        CGRect r = CGRectMake(pad + i * (tw3 + gap), tileY, tw3, 46.0 * k);
        CACTPLRoundRect(r, 11.0 * k, [UIColor colorWithWhite:1.0 alpha:0.07]);
        CACTPLDraw(cells[i][1], CGRectMake(CGRectGetMinX(r), CGRectGetMinY(r) + 7.0 * k,
                                           CGRectGetWidth(r), 18.0 * k),
                   [UIFont systemFontOfSize:12.5 * k weight:UIFontWeightSemibold],
                   [fg colorWithAlphaComponent:0.92], NSTextAlignmentCenter, 0);
        CACTPLDraw(cells[i][0], CGRectMake(CGRectGetMinX(r), CGRectGetMinY(r) + 26.0 * k,
                                           CGRectGetWidth(r), 12.0 * k),
                   [UIFont systemFontOfSize:8.5 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.40], NSTextAlignmentCenter, 0.4 * k);
    }
}

// ── M5 仪表（湿度 / 空气质量 / 云量三个环）──
- (void)cacTplDrawGauge:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg {
    CGFloat W = b.size.width;

    CGContextRef c = UIGraphicsGetCurrentContext();
    if (c) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextSaveGState(c);
        CGContextClipToRect(c, b);
        CGFloat loc[2] = { 0.0, 1.0 };
        CGFloat comp[8] = { 0.086, 0.106, 0.145, 1.0, 0.035, 0.043, 0.059, 1.0 };
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comp, loc, 2);
        CGContextDrawLinearGradient(c, g,
            CGPointMake(CGRectGetMidX(b), CGRectGetMinY(b)),
            CGPointMake(CGRectGetMidX(b), CGRectGetMaxY(b)), 0);
        CGGradientRelease(g);
        CGContextRestoreGState(c);
        CGColorSpaceRelease(cs);
    }

    CGFloat pad = 18.0 * k;
    CACTPLDraw([self cacTplCity], CGRectMake(pad, pad, W - pad * 2.0 - 70.0 * k, 13.0 * k),
               [UIFont systemFontOfSize:9.5 * k weight:UIFontWeightMedium],
               [fg colorWithAlphaComponent:0.55], NSTextAlignmentLeft, 1.8 * k);

    // 左上大温度 + 右侧天气 / 高低温
    NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
    CACTPLDraw(tt, CGRectMake(pad - 2.0 * k, pad + 16.0 * k, 150.0 * k, 58.0 * k),
               [UIFont systemFontOfSize:46.0 * k weight:UIFontWeightLight],
               fg, NSTextAlignmentLeft, -1.4 * k);
    if (_data.desc.length) {
        CACTPLDraw(_data.desc, CGRectMake(W - pad - 120.0 * k, pad + 30.0 * k, 120.0 * k, 16.0 * k),
                   [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.82], NSTextAlignmentRight, 0.3 * k);
    }
    if (_data.hasDaily) {
        CACTPLDraw([NSString stringWithFormat:@"%ld° / %ld°", (long)_data.tmin, (long)_data.tmax],
                   CGRectMake(W - pad - 120.0 * k, pad + 50.0 * k, 120.0 * k, 14.0 * k),
                   [UIFont systemFontOfSize:10.0 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.42], NSTextAlignmentRight, 0.2 * k);
    }

    // 三个环
    CGFloat ringY = pad + 84.0 * k;
    CGFloat ringS = 78.0 * k;
    CGFloat gap = (W - pad * 2.0 - ringS * 3.0) / 2.0;
    if (gap < 6.0 * k) gap = 6.0 * k;

    struct { CGFloat pct; NSInteger has; NSString *title; NSString *val; UIColor *tint; } rings[3];
    rings[0].pct = (_data.humidity > 0) ? (CGFloat)_data.humidity / 100.0 : 0;
    rings[0].has = (_data.humidity > 0);
    rings[0].title = @"湿度";
    rings[0].val = (_data.humidity > 0 ? [NSString stringWithFormat:@"%ld%%", (long)_data.humidity] : @"—");
    rings[0].tint = [UIColor colorWithRed:0.35 green:0.72 blue:1.0 alpha:1.0];

    rings[1].pct = (_data.aqi >= 0) ? MIN(1.0, (CGFloat)_data.aqi / 300.0) : 0;
    rings[1].has = (_data.aqi >= 0);
    rings[1].title = @"空气";
    rings[1].val = (_data.aqi >= 0
                    ? [NSString stringWithFormat:@"%ld", (long)_data.aqi]
                    : (_data.aqiDesc.length ? _data.aqiDesc : @"—"));
    rings[1].tint = CACTPLAQIColor(_data.aqi);

    rings[2].pct = (_data.cloud >= 0) ? (CGFloat)_data.cloud / 100.0 : 0;
    rings[2].has = (_data.cloud >= 0);
    rings[2].title = @"云量";
    rings[2].val = (_data.cloud >= 0 ? [NSString stringWithFormat:@"%ld%%", (long)_data.cloud] : @"—");
    rings[2].tint = [UIColor colorWithWhite:0.86 alpha:1.0];

    for (NSInteger i = 0; i < 3; i++) {
        CGFloat x = pad + i * (ringS + gap);
        CGRect rr = CGRectMake(x, ringY, ringS, ringS);
        CACTPLRing(rr, rings[i].has ? rings[i].pct : 0, rings[i].tint, k);
        CACTPLDraw(rings[i].val,
                   CGRectMake(x, CGRectGetMidY(rr) - 11.0 * k, ringS, 22.0 * k),
                   [UIFont systemFontOfSize:15.0 * k weight:UIFontWeightSemibold],
                   [fg colorWithAlphaComponent:rings[i].has ? 0.94 : 0.30],
                   NSTextAlignmentCenter, -0.2 * k);
        CACTPLDraw(rings[i].title,
                   CGRectMake(x, CGRectGetMaxY(rr) + 7.0 * k, ringS, 13.0 * k),
                   [UIFont systemFontOfSize:9.0 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.44], NSTextAlignmentCenter, 0.6 * k);
    }

    // 底部一行：体感 / 风 / 紫外线
    CGFloat by = CGRectGetMaxY(b) - pad - 34.0 * k;
    CACTPLHairLine(CGRectMake(pad, by - 10.0 * k, W - pad * 2.0, 1.0),
                   [fg colorWithAlphaComponent:0.09]);
    NSString *feel = (_data.hasExtra ? [NSString stringWithFormat:@"体感 %ld°", (long)_data.apparent] : @"");
    NSString *wind = (_data.windLevel >= 0
                      ? [NSString stringWithFormat:@"%@ %ld级",
                         _data.windDirText.length ? _data.windDirText : @"风", (long)_data.windLevel]
                      : (_data.wind > 0 ? [NSString stringWithFormat:@"%ldkm/h", (long)_data.wind] : @""));
    NSString *uv = (_data.uv.length ? [NSString stringWithFormat:@"紫外线 %@", _data.uv] : @"");
    NSString *foot = [[@[ feel, wind, uv ] filteredArrayUsingPredicate:
                       [NSPredicate predicateWithBlock:^BOOL(NSString *s, NSDictionary *bind) {
                           return (s.length > 0);
                       }]] componentsJoinedByString:@"　·　"];
    if (foot.length) {
        CACTPLDraw(foot, CGRectMake(pad, by, W - pad * 2.0, 14.0 * k),
                   [UIFont systemFontOfSize:9.5 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.48], NSTextAlignmentLeft, 0.2 * k);
    }
}

// ── S2 玻璃胶囊 / S4 降水单行 ──
- (void)cacTplDrawPill:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg rain:(BOOL)rain {
    CGFloat cy = CGRectGetMidY(b);
    CGFloat h  = b.size.height;
    if (!_transparent) {
        CACTPLRoundRect(b, h / 2.0, [UIColor colorWithWhite:1.0 alpha:0.06]);
        CACTPLStrokeRect(b, h / 2.0, [UIColor colorWithWhite:1.0 alpha:0.14], 1.0);
    }

    if (!rain) {
        UIFont *fc = [UIFont systemFontOfSize:11.0 * k weight:UIFontWeightMedium];
        UIFont *ft = [UIFont systemFontOfSize:14.0 * k weight:UIFontWeightSemibold];
        UIFont *fd = [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightRegular];
        UIColor *dim = [fg colorWithAlphaComponent:0.55];

        CGFloat x = 12.0 * k;
        NSString *city = [self cacTplCity];
        CACTPLDrawMid(city, x, cy, fc, dim, 0.3 * k);
        x += CACTPLKernW(city, fc, 0.3 * k) + 9.0 * k;

        CGFloat sc = [UIScreen mainScreen].scale;
        if (sc < 1.0) sc = 1.0;
        CACTPLFillRect(CGRectMake(x, cy - 5.5 * k, 1.0 / sc, 11.0 * k),
                       [fg colorWithAlphaComponent:0.18]);
        x += 1.0 + 9.0 * k;

        NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
        CACTPLDrawMid(tt, x, cy, ft, fg, -0.2 * k);
        x += CACTPLKernW(tt, ft, -0.2 * k) + 6.0 * k;

        if (_data.desc.length) {
            CACTPLDrawMid(_data.desc, x, cy, fd, [fg colorWithAlphaComponent:0.66], 0);
            x += CACTPLKernW(_data.desc, fd, 0) + 9.0 * k;
        }
        if (_data.aqi >= 0) {
            CGFloat d = 5.0 * k;
            UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:
                                 CGRectMake(x, cy - d / 2.0, d, d)];
            [CACTPLAQIColor(_data.aqi) setFill];
            [dot fill];
        }
        return;
    }

    // 降水版：雨伞 + 一句话 + 走势线 + 当前强度（三款单行共用）
    [self cacTplDrawRainRow:b k:k fg:fg];
}

// ── M1 小组件 ──
- (void)cacTplDrawWidget:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg {
    CACTPLCardBase(b, 24.0 * k, k);          // ★ v0.9.80：统一卡片底
    CGFloat pad = 18.0 * k;
    CGFloat W = b.size.width;

    NSString *city = [[self cacTplCity] uppercaseString];
    CACTPLDraw(city, CGRectMake(pad, pad, W - pad * 2.0 - 62.0 * k, 14.0 * k),
               [UIFont systemFontOfSize:10.5 * k weight:UIFontWeightSemibold],
               [fg colorWithAlphaComponent:0.55], NSTextAlignmentLeft, 1.2 * k);

    CGFloat isz = 52.0 * k;
    UIImage *ic = [self cacIconImageAtSize:isz];
    if (ic) [ic drawInRect:CGRectMake(W - pad - isz, pad - 6.0 * k, isz, isz)];

    NSString *tt = [NSString stringWithFormat:@"%ld°", (long)_data.temp];
    CACTPLDraw(tt, CGRectMake(pad - 2.0 * k, pad + 14.0 * k, 210.0 * k, 60.0 * k),
               [UIFont systemFontOfSize:50.0 * k weight:UIFontWeightUltraLight],
               fg, NSTextAlignmentLeft, -2.2 * k);

    CGFloat y = pad + 74.0 * k;
    if (_data.desc.length) {
        CACTPLDraw(_data.desc, CGRectMake(pad, y, W - pad * 2.0, 16.0 * k),
                   [UIFont systemFontOfSize:12.5 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.80], NSTextAlignmentLeft, 0.2 * k);
        y += 18.0 * k;
    }
    if (_data.hasDaily) {
        NSString *hl = [NSString stringWithFormat:@"最高 %ld°　最低 %ld°",
                        (long)_data.tmax, (long)_data.tmin];
        CACTPLDraw(hl, CGRectMake(pad, y, W - pad * 2.0, 15.0 * k),
                   [UIFont systemFontOfSize:11.0 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.42], NSTextAlignmentLeft, 0.2 * k);
    }

    CGFloat lineY = CGRectGetMaxY(b) - 46.0 * k;
    CACTPLHairLine(CGRectMake(pad, lineY, W - pad * 2.0, 1.0),
                   [fg colorWithAlphaComponent:0.10]);

    NSString *wind = @"—";
    if (_data.windLevel >= 0)      wind = CACWeatherWindLevelText(_data.windLevel);
    else if (_data.wind > 0)       wind = [NSString stringWithFormat:@"%ldkm/h", (long)_data.wind];
    NSString *air = @"—";
    if (_data.aqiDesc.length)      air = _data.aqiDesc;
    else if (_data.aqi >= 0)       air = [NSString stringWithFormat:@"%ld", (long)_data.aqi];

    NSArray<NSString *> *keys = @[ @"体感", @"湿度", @"风", @"空气" ];
    NSArray<NSString *> *vals = @[
        (_data.hasExtra ? [NSString stringWithFormat:@"%ld°", (long)_data.apparent] : @"—"),
        (_data.humidity > 0 ? [NSString stringWithFormat:@"%ld%%", (long)_data.humidity] : @"—"),
        wind, air
    ];

    CGFloat colW = (W - pad * 2.0) / 4.0;
    for (NSInteger i = 0; i < 4; i++) {
        CGFloat x = pad + colW * (CGFloat)i;
        CACTPLDraw(keys[(NSUInteger)i], CGRectMake(x, lineY + 9.0 * k, colW, 12.0 * k),
                   [UIFont systemFontOfSize:9.5 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.38], NSTextAlignmentLeft, 0.6 * k);
        CACTPLDraw(vals[(NSUInteger)i], CGRectMake(x, lineY + 22.0 * k, colW, 16.0 * k),
                   [UIFont systemFontOfSize:12.5 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.92], NSTextAlignmentLeft, 0);
    }
}

// ── ★ v0.9.80：明日天气块（大卡 / 极光 / 彩云共用）──
//
// 用户给的彩云截图就是这块：`17°~23°` / `明天 [优]` / 天气图标 + `多云`。
// 大卡和极光右侧原本只有 4 个指标，上半个右侧是空的，加这块正好补上。
// 数据来自 open-meteo / 彩云 daily 段已经在解析的 mrMax / mrMin / mrDesc / mrCode，
// 拿不到就**不画**（绝不编一个假温度）。
- (void)cacTplDrawTomorrow:(CGRect)r k:(CGFloat)k fg:(UIColor *)fg compact:(BOOL)compact {
    BOOL hasT = (_data.mrMax != 0 || _data.mrMin != 0);
    if (!hasT && _data.mrDesc.length == 0) return;

    CGFloat x = CGRectGetMinX(r), y = CGRectGetMinY(r), w = r.size.width;
    if (w < 48.0 * k) return;

    NSString *temp = hasT
        ? [NSString stringWithFormat:@"%ld°~%ld°", (long)_data.mrMin, (long)_data.mrMax]
        : @"—";
    UIFont *ft = [UIFont systemFontOfSize:(compact ? 14.5 : 17.0) * k weight:UIFontWeightSemibold];
    CGFloat th = (compact ? 19.0 : 22.0) * k;
    CACTPLDraw(temp, CGRectMake(x, y, w, th), ft,
               [fg colorWithAlphaComponent:0.96], NSTextAlignmentLeft, -0.2 * k);

    // 右上角天气图标
    CGFloat isz = (compact ? 22.0 : 27.0) * k;
    UIImage *ic = [self cacSymbolImageForCode:_data.mrCode size:isz night:NO];
    if (ic) [ic drawInRect:CGRectMake(x + w - isz, y - 1.0 * k, isz, isz)];

    // 第二行：明天 + 空气徽章 + 天气文字
    CGFloat ly = y + th + 2.0 * k;
    UIFont *fl = [UIFont systemFontOfSize:(compact ? 9.5 : 10.5) * k weight:UIFontWeightMedium];
    CACTPLDraw(@"明天", CGRectMake(x, ly, 32.0 * k, 13.0 * k), fl,
               [fg colorWithAlphaComponent:0.55], NSTextAlignmentLeft, 0.2 * k);

    NSString *aqi = nil;
    if (_data.aqiDesc.length) {
        aqi = _data.aqiDesc;
    } else if (_data.aqi >= 0) {
        aqi = [NSString stringWithFormat:@"%ld", (long)_data.aqi];
    }
    CGFloat badgeEnd = x + 32.0 * k;
    if (aqi.length) {
        CGFloat bw = CACTPLKernW(aqi, fl, 0) + 9.0 * k;
        CGRect br = CGRectMake(badgeEnd + 3.0 * k, ly - 1.5 * k, bw, 15.0 * k);
        CACTPLRoundRect(br, 4.0 * k, [UIColor colorWithRed:0.30 green:0.85 blue:0.80 alpha:0.20]);
        CACTPLDraw(aqi, CGRectMake(CGRectGetMinX(br), CGRectGetMinY(br) + 1.0 * k,
                                   CGRectGetWidth(br), 13.0 * k),
                   fl, [UIColor colorWithRed:0.52 green:0.96 blue:0.90 alpha:0.95],
                   NSTextAlignmentCenter, 0);
        badgeEnd = CGRectGetMaxX(br);
    }

    if (_data.mrDesc.length) {
        UIFont *fd = [UIFont systemFontOfSize:(compact ? 10.0 : 11.0) * k weight:UIFontWeightMedium];
        CGFloat dx = badgeEnd + 6.0 * k;
        CGFloat dw = x + w - dx;
        if (dw > 20.0 * k) {
            CACTPLDraw(_data.mrDesc, CGRectMake(dx, ly, dw, 13.0 * k), fd,
                       [fg colorWithAlphaComponent:0.82], NSTextAlignmentRight, 0.2 * k);
        }
    }
}

// ── 底部四项指标（大卡共用）──
- (void)cacTplDrawMetrics:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg
                    pairs:(NSArray<NSArray<NSString *> *> *)pairs {
    if (pairs.count == 0) return;
    CGFloat pad = 20.0 * k;
    CGFloat W = b.size.width;
    CGFloat lineY = CGRectGetMaxY(b) - 56.0 * k;
    CACTPLHairLine(CGRectMake(pad, lineY, W - pad * 2.0, 1.0),
                   [fg colorWithAlphaComponent:0.14]);
    CGFloat colW = (W - pad * 2.0) / (CGFloat)pairs.count;
    for (NSInteger i = 0; i < (NSInteger)pairs.count; i++) {
        NSArray<NSString *> *kv = pairs[(NSUInteger)i];
        CGFloat x = pad + colW * (CGFloat)i;
        CACTPLDraw(kv[0], CGRectMake(x, lineY + 9.0 * k, colW, 12.0 * k),
                   [UIFont systemFontOfSize:9.0 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.42], NSTextAlignmentLeft, 0.8 * k);
        CACTPLDraw(kv[1], CGRectMake(x, lineY + 22.0 * k, colW, 16.0 * k),
                   [UIFont systemFontOfSize:12.0 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.92], NSTextAlignmentLeft, 0);
    }
}

// ── L1 Cinematic / L4 降水大卡 ──
- (void)cacTplDrawBig:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg rain:(BOOL)rain paintSky:(BOOL)paintSky {
    if (paintSky) CACTPLSkyGradient(b, rain);
    CGFloat pad = 20.0 * k;
    CGFloat W = b.size.width;

    // 顶部：城市 + 更新时间
    CACTPLDraw([[self cacTplCity] uppercaseString],
               CGRectMake(pad, pad, W - pad * 2.0 - 76.0 * k, 14.0 * k),
               [UIFont systemFontOfSize:10.5 * k weight:UIFontWeightSemibold],
               [fg colorWithAlphaComponent:0.62], NSTextAlignmentLeft, 1.4 * k);

    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"HH:mm";
    NSString *when = [NSString stringWithFormat:@"%@ 更新", [df stringFromDate:[NSDate date]]];
    CACTPLDraw(when, CGRectMake(W - pad - 92.0 * k, pad, 92.0 * k, 14.0 * k),
               [UIFont systemFontOfSize:10.0 * k weight:UIFontWeightRegular],
               [fg colorWithAlphaComponent:0.40], NSTextAlignmentRight, 0.4 * k);

    if (!rain) {
        // ★ v0.9.80：右上「明日」块 —— 大卡/极光右侧上半一直空着，补上正好
        {
            CGFloat rw = (W - pad * 2.0) * 0.42;
            if (rw < 88.0 * k)  rw = 88.0 * k;
            if (rw > 140.0 * k) rw = 140.0 * k;
            [self cacTplDrawTomorrow:CGRectMake(W - pad - rw, pad + 28.0 * k, rw, 56.0 * k)
                                  k:k fg:fg compact:NO];
        }
        CGFloat H = CGRectGetMaxY(b);
        CGFloat tempY = H - 214.0 * k;
        NSString *tt = [NSString stringWithFormat:@"%ld", (long)_data.temp];
        CACTPLDraw(tt, CGRectMake(pad - 3.0 * k, tempY, 240.0 * k, 104.0 * k),
                   [UIFont systemFontOfSize:86.0 * k weight:UIFontWeightUltraLight],
                   fg, NSTextAlignmentLeft, -3.0 * k);
        // 度数符号单独画（超细字重的 ° 位置更稳）
        CGFloat tw = CACTPLKernW(tt, [UIFont systemFontOfSize:86.0 * k weight:UIFontWeightUltraLight], -3.0 * k);
        CACTPLDraw(@"°", CGRectMake(pad - 3.0 * k + tw - 1.0 * k, tempY + 6.0 * k, 40.0 * k, 40.0 * k),
                   [UIFont systemFontOfSize:34.0 * k weight:UIFontWeightLight],
                   fg, NSTextAlignmentLeft, 0);

        if (_data.desc.length) {
            NSString *d = (_data.hasExtra
                ? [NSString stringWithFormat:@"%@　体感 %ld°", _data.desc, (long)_data.apparent]
                : _data.desc);
            CACTPLDraw(d, CGRectMake(pad, H - 110.0 * k, W - pad * 2.0, 18.0 * k),
                       [UIFont systemFontOfSize:13.0 * k weight:UIFontWeightRegular],
                       [fg colorWithAlphaComponent:0.86], NSTextAlignmentLeft, 0.2 * k);
        }
        if (_data.hasDaily) {
            NSString *hl = [NSString stringWithFormat:@"最高 %ld°　最低 %ld°",
                            (long)_data.tmax, (long)_data.tmin];
            CACTPLDraw(hl, CGRectMake(pad, H - 88.0 * k, W - pad * 2.0, 16.0 * k),
                       [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightRegular],
                       [fg colorWithAlphaComponent:0.44], NSTextAlignmentLeft, 0.2 * k);
        }

        NSString *wind = @"—";
        if (_data.windLevel >= 0) wind = CACWeatherWindLevelText(_data.windLevel);
        else if (_data.wind > 0)  wind = [NSString stringWithFormat:@"%ldkm/h", (long)_data.wind];
        NSString *air = @"—";
        if (_data.aqiDesc.length)     air = (_data.aqi >= 0
                                            ? [NSString stringWithFormat:@"%@ %ld", _data.aqiDesc, (long)_data.aqi]
                                            : _data.aqiDesc);
        else if (_data.aqi >= 0)      air = [NSString stringWithFormat:@"%ld", (long)_data.aqi];
        NSString *sunset = (_data.sunset.length ? _data.sunset : @"—");

        [self cacTplDrawMetrics:b k:k fg:fg pairs:@[
            @[ @"湿度", (_data.humidity > 0
                        ? [NSString stringWithFormat:@"%ld%%", (long)_data.humidity] : @"—") ],
            @[ @"风",   wind ],
            @[ @"空气", air ],
            @[ @"日落", sunset ]
        ]];
        return;
    }

    // ── L4 降水大卡 ──
    NSString *head = [self cacTplRainLine];
    CACTPLDrawWrap(head, CGRectMake(pad, 38.0 * k, W - pad * 2.0, 56.0 * k),
                   [UIFont systemFontOfSize:21.0 * k weight:UIFontWeightSemibold],
                   fg, NSTextAlignmentLeft);

    NSString *sub = [self cacTplRainSub];
    if (sub.length) {
        CACTPLDraw(sub, CGRectMake(pad, 94.0 * k, W - pad * 2.0, 16.0 * k),
                   [UIFont systemFontOfSize:11.0 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.48], NSTextAlignmentLeft, 0.2 * k);
    }

    CGFloat chartY = 118.0 * k;
    CGFloat chartH = CGRectGetMaxY(b) - 88.0 * k - chartY;
    if (chartH < 28.0 * k) chartH = 28.0 * k;
    UIColor *accent = [UIColor colorWithRed:0.62 green:0.83 blue:1.0 alpha:1.0];
    CGRect cr = CGRectMake(pad, chartY, W - pad * 2.0, chartH);
    CACTPLDrawBars(_data.minutelyPoints, cr, accent);

    CGFloat axY = CGRectGetMaxY(cr) + 6.0 * k;
    UIFont *fa = [UIFont systemFontOfSize:8.5 * k weight:UIFontWeightRegular];
    UIColor *ca = [fg colorWithAlphaComponent:0.28];
    BOOL has120 = (_data.minutelyPoints.count >= 90);
    CACTPLDraw(@"现在", CGRectMake(pad, axY, 40.0 * k, 11.0 * k), fa, ca, NSTextAlignmentLeft, 0.4 * k);
    CACTPLDraw(has120 ? @"60′" : @"30′",
               CGRectMake(pad + (W - pad * 2.0) * 0.5 - 20.0 * k, axY, 40.0 * k, 11.0 * k),
               fa, ca, NSTextAlignmentCenter, 0.4 * k);
    CACTPLDraw(has120 ? @"120′" : @"60′",
               CGRectMake(W - pad - 40.0 * k, axY, 40.0 * k, 11.0 * k),
               fa, ca, NSTextAlignmentRight, 0.4 * k);

    NSString *peak = [self cacWeatherTokenValue:@"降水峰值"];
    if ([peak rangeOfString:@"无降水"].location != NSNotFound) peak = @"—";
    if ([peak hasPrefix:@"峰值"]) peak = [peak substringFromIndex:2];   // 键已经写了「峰值」
    NSString *prob = [self cacWeatherTokenValue:@"降水概率"];
    if ([prob hasPrefix:@"概率"]) prob = [prob substringFromIndex:2];
    if (!prob.length) prob = @"—";
    NSString *type = [self cacWeatherTokenValue:@"降水类型"];
    if (!type.length) type = @"—";
    double sum = 0;
    for (NSNumber *n in _data.minutelyPoints) sum += n.doubleValue / 60.0;   // mm/h ÷ 60 ≈ mm
    NSString *total = [NSString stringWithFormat:@"%.1f mm", sum];

    [self cacTplDrawMetrics:b k:k fg:fg pairs:@[
        @[ @"累计", total ],
        @[ @"峰值", peak ],
        @[ @"类型", type ],
        @[ @"概率", prob ]
    ]];
}

/// 内联天气图标：NSTextAttachment + 彩色 SF Symbol，**按该段字号**取图，并继承该段的偏移 / 颜色。
- (NSAttributedString *)cacIconInlineAttributedWithAttrs:(NSDictionary *)attrs {
    if (!_showIcon || !_data) return nil;
    @try {
        UIFont *f = [attrs objectForKey:NSFontAttributeName];
        if (![f isKindOfClass:[UIFont class]]) f = nil;
        CGFloat fs = f ? f.pointSize : ((_fontSize > 0) ? _fontSize : 14.0);
        UIImage *img = [self cacIconImageAtSize:fs];
        if (!img) return nil;
        NSTextAttachment *att = [NSTextAttachment new];
        att.image = img;
        // 底边贴基线（略带 descender），再叠加该段的「偏移」（NSBaselineOffset 对附件同样生效）
        att.bounds = CGRectMake(0, (f ? f.descender : -2.0), img.size.width, img.size.height);
        NSMutableAttributedString *a =
            [[NSAttributedString attributedStringWithAttachment:att] mutableCopy];
        if (attrs.count) [a addAttributes:attrs range:NSMakeRange(0, a.length)];
        return a;
    } @catch (NSException *e) {}
    return nil;
}

/// ★ v0.9.71：`降水图` 的内联附件 —— 把 /minutely 的 120 个点画成 60 根小柱子。
/// 尺寸跟着该段字号走，颜色跟全局文字色（渐变时取第一个色），和文字同呼吸。
- (NSAttributedString *)cacMinutelyInlineAttributedWithAttrs:(NSDictionary *)attrs {
    if (!_data.minutelyPoints.count) return nil;
    @try {
        UIFont *f = [attrs objectForKey:NSFontAttributeName];
        if (![f isKindOfClass:[UIFont class]]) f = nil;
        CGFloat fs = f ? f.pointSize : ((_fontSize > 0) ? _fontSize : 14.0);
        UIImage *img = CACWeatherMinutelyImage(_data.minutelyPoints, _textColor, fs);
        if (!img) return nil;
        NSTextAttachment *att = [NSTextAttachment new];
        att.image = img;
        att.bounds = CGRectMake(0, (f ? f.descender : -2.0), img.size.width, img.size.height);
        NSMutableAttributedString *a =
            [[NSAttributedString attributedStringWithAttachment:att] mutableCopy];
        if (attrs.count) [a addAttributes:attrs range:NSMakeRange(0, a.length)];
        return a;
    } @catch (NSException *e) {}
    return nil;
}

/// 把 `格式=` 后面的内容展开成富文本：裸词 token 换值，`icon` 换一张内联彩色符号图。
/// attrs = 该段的字体 / 颜色 / 字距 / 偏移（内联图标一并继承）。
- (NSAttributedString *)cacExpandWeather:(NSString *)fmt attrs:(NSDictionary *)attrs {
    if (fmt.length == 0) return [[NSAttributedString alloc] initWithString:@"" attributes:attrs];
    NSMutableAttributedString *out = [NSMutableAttributedString new];
    NSRegularExpression *re = [self cacWeatherTokenRegex];
    __block NSUInteger last = 0;
    if (re) {
        [re enumerateMatchesInString:fmt options:0 range:NSMakeRange(0, fmt.length)
                          usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
            if (m.range.location > last) {
                NSString *seg = [fmt substringWithRange:NSMakeRange(last, m.range.location - last)];
                [out appendAttributedString:
                    [[NSAttributedString alloc] initWithString:seg attributes:attrs]];
            }
            NSString *tok = [fmt substringWithRange:m.range];
            if ([tok isEqualToString:@"icon"] || [tok isEqualToString:@"图标"]) {
                NSAttributedString *ic = [self cacIconInlineAttributedWithAttrs:attrs];
                if (ic.length) [out appendAttributedString:ic];
            } else if ([tok isEqualToString:@"降水图"]) {
                // ★ v0.9.71：分钟级降水走势图（内联图片，不是文字）
                NSAttributedString *ch = [self cacMinutelyInlineAttributedWithAttrs:attrs];
                if (ch.length) [out appendAttributedString:ch];
            } else {
                NSString *v = [self cacWeatherTokenValue:tok];
                if (v.length)
                    [out appendAttributedString:
                        [[NSAttributedString alloc] initWithString:v attributes:attrs]];
            }
            last = m.range.location + m.range.length;
        }];
    }
    if (last < fmt.length) {
        NSString *seg = [fmt substringWithRange:NSMakeRange(last, fmt.length - last)];
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:seg attributes:attrs]];
    }
    return out;
}

/// 生效的格式串（把 `{}` 外的换行按显示方式处理：多行→换行元素 / 一行→吞掉）
- (NSString *)cacEffectiveDSL {
    NSString *dsl = (_formatDSL.length ? _formatDSL : kCACWeatherDSLDefault);
    return CACWeatherDSLNormalizeIn(dsl, (_lineMode == 0));
}

/// 把天气格式代码渲染成富文本（复用 CACTimeDSL 的通用元素解析：大小/加粗/颜色/字距/偏移…）。
/// 背景色由调用方（cacApplyText）取首个带背景色的元素应用到 _box；
/// 本方法只负责文字内容 + 逐段字体/前景色/行距/对齐。
- (NSAttributedString *)cacDSLAttributed:(NSString *)dsl {
    NSArray<CACTimeElement *> *els = [CACTimeDSL elementsFromDSL:dsl];
    if (els.count == 0) return nil;

    BOOL singleLine = (_lineMode == 0);
    NSMutableAttributedString *out = [NSMutableAttributedString new];
    for (CACTimeElement *e in els) {
        NSMutableDictionary *a = [NSMutableDictionary dictionary];

        // ★ v0.9.40：没写「大小」的段也要有确定字号 —— 内联图标要按它取图，
        //   否则会退化成 label 的默认字号（17pt），跟周围文字不搭。
        CGFloat fs = (e.fontSize > 0.0) ? e.fontSize : _fontSize;
        if (fs < 6)  fs = 6;
        if (fs > 96) fs = 96;
        CGFloat wgt = e.hasWeight ? e.weight : 0.5;
        if (wgt < -1) wgt = -1;
        if (wgt > 1)  wgt = 1;
        a[NSFontAttributeName] = [UIFont monospacedDigitSystemFontOfSize:fs weight:wgt];

        UIColor *col = e.textColor ?: _textColor ?: [UIColor whiteColor];
        a[NSForegroundColorAttributeName] = col;
        if (fabs(e.kern) > 0.0001)   a[NSKernAttributeName] = @(e.kern);
        if (fabs(e.offset) > 0.0001) a[NSBaselineOffsetAttributeName] = @(e.offset);

        if (e.format.length > 0) {
            NSString *fmt = e.format;
            // ★ v0.9.41：一行模式下格式里手写的换行也摊平成空格，绝不出现第二行
            if (singleLine && [fmt rangeOfString:@"\n"].length)
                fmt = [fmt stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
            NSAttributedString *piece = [self cacExpandWeather:fmt attrs:a];
            // ★ 一行模式：段与段之间**按实际文字**补一个空格（左右已有空白就不再补），
            //   这样「一行一个 {..}」的写法既能拼成一行，也不会出现双空格 / 粘成一坨。
            if (singleLine && out.length && piece.length) {
                NSString *cur = out.string;
                unichar pc = [cur characterAtIndex:cur.length - 1];
                unichar nc = [piece.string characterAtIndex:0];
                BOOL pws = (pc == ' ' || pc == '\t' || pc == '\n');
                BOOL nws = (nc == ' ' || nc == '\t' || nc == '\n');
                if (!pws && !nws)
                    [out appendAttributedString:
                        [[NSAttributedString alloc] initWithString:@" " attributes:a]];
            }
            [out appendAttributedString:piece];
        }
        // ★ v0.9.41：一行模式下显式写的 {换行=1} 也不生效（语义就是「强制一行」）
        if (e.breaks && !singleLine) {
            [out appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:a]];
        }
    }
    if (out.length == 0) return nil;

    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.lineSpacing = _lineSpacing;
    p.alignment = (_align == 0) ? NSTextAlignmentLeft
                : (_align == 2) ? NSTextAlignmentRight
                               : NSTextAlignmentCenter;
    p.lineBreakMode = singleLine ? NSLineBreakByTruncatingTail : NSLineBreakByWordWrapping;
    [out addAttribute:NSParagraphStyleAttributeName value:p range:NSMakeRange(0, out.length)];
    // ★ v0.9.71：多色渐变（2 色起）→ 逐字插值上色。
    //   只有显式写了 `文字颜色=` 的段保留自己的颜色，其余跟随全局色。
    CACWeatherApplyGradient(out, _textColors, _textColor);
    return out;
}

#pragma mark - ★ v0.9.88：L5「15 天」大卡（单指左右滑动）

//  版式（照彩云 App 的 15 天列表）：一列一天 ——
//      周几 / 日期 / 天气图标 / 最高温 / 最低温 / 天气文字 / 风力 / 空气质量徽章
//  一屏约 5 列，**单指左右滑动**看满 15 天（UIScrollView 的原生惯性 + 回弹）。
//
//  为什么是「静态底 + 长条图」而不是一张整卡图：
//    · 整卡渲染出来是死图，滚不动；
//    · 卡片底有圆角 / 渐变 / 柔光，必须固定（跟着滚会看到圆角跑出屏幕）；
//    · 长条只在「数据 / 颜色 / 尺寸」变化时重画，1 秒一次的重排不会重绘它。

/// AQI → 徽章底色（与彩云 App 的色阶一致：优青 / 良黄绿 / 轻度橙 / 中度红 / 重度紫）
static UIColor *CACTPLAqiColor(NSInteger aqi) {
    if (aqi <= 50)  return [UIColor colorWithRed:0.09 green:0.75 blue:0.66 alpha:1.0];
    if (aqi <= 100) return [UIColor colorWithRed:0.52 green:0.77 blue:0.20 alpha:1.0];
    if (aqi <= 150) return [UIColor colorWithRed:0.98 green:0.62 blue:0.16 alpha:1.0];
    if (aqi <= 200) return [UIColor colorWithRed:0.93 green:0.30 blue:0.24 alpha:1.0];
    return [UIColor colorWithRed:0.60 green:0.25 blue:0.55 alpha:1.0];
}

/// 日字典取值（JSON 里可能是 NSNull / 数字，一律兜干净）
static NSString *CACDayStr(NSDictionary *d, NSString *key) {
    if (![d isKindOfClass:[NSDictionary class]]) return @"";
    id v = [d objectForKey:key];
    if ([v isKindOfClass:[NSString class]]) return (NSString *)v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    return @"";
}
static NSInteger CACDayInt(NSDictionary *d, NSString *key, NSInteger def) {
    if (![d isKindOfClass:[NSDictionary class]]) return def;
    id v = [d objectForKey:key];
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v integerValue];
    return def;
}

/// 一天那一列。`col` 是这一列在画布上的矩形（宽 = 列宽，高 = 长条高）。
- (void)cacTplDraw15DayColumn:(CGRect)col index:(NSInteger)i k:(CGFloat)k fg:(UIColor *)fg {
    NSArray<NSDictionary *> *days = _data.days;
    if (i < 0 || i >= (NSInteger)days.count) return;
    NSDictionary *d = days[(NSUInteger)i];
    if (![d isKindOfClass:[NSDictionary class]]) return;

    CGFloat x = CGRectGetMinX(col), y = CGRectGetMinY(col), w = col.size.width;
    if (w < 20.0 || CGRectGetHeight(col) < 80.0) return;

    NSString *lab  = CACDayStr(d, @"l");
    NSString *md   = CACDayStr(d, @"d");
    NSString *desc = CACDayStr(d, @"t");
    NSInteger hi   = CACDayInt(d, @"hi", 0);
    NSInteger lo   = CACDayInt(d, @"lo", 0);
    NSInteger code = CACDayInt(d, @"c", 0);
    NSInteger prob = CACDayInt(d, @"p", -1);
    NSInteger aqi  = CACDayInt(d, @"a", -1);
    NSString *ad   = CACDayStr(d, @"ad");
    NSString *wind = CACDayStr(d, @"w");

    // ① 周几 + 日期
    CACTPLDraw(lab, CGRectMake(x, y, w, 16.0 * k),
               [UIFont systemFontOfSize:12.5 * k weight:UIFontWeightSemibold],
               [fg colorWithAlphaComponent:0.96], NSTextAlignmentCenter, 0.2 * k);
    if (md.length) {
        CACTPLDraw(md, CGRectMake(x, y + 15.0 * k, w, 12.0 * k),
                   [UIFont systemFontOfSize:9.5 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.40], NSTextAlignmentCenter, 0.2 * k);
    }

    // ② 天气图标（彩色 SF Symbol）
    CGFloat isz = 30.0 * k;
    UIImage *ic = [self cacSymbolImageForCode:code size:isz night:NO];
    if (ic) [ic drawInRect:CGRectMake(x + (w - isz) / 2.0, y + 29.0 * k, isz, isz)];

    // ③ 高低温
    CACTPLDraw([NSString stringWithFormat:@"%ld°", (long)hi],
               CGRectMake(x, y + 61.0 * k, w, 22.0 * k),
               [UIFont systemFontOfSize:17.0 * k weight:UIFontWeightSemibold],
               [fg colorWithAlphaComponent:0.98], NSTextAlignmentCenter, -0.3 * k);
    CACTPLDraw([NSString stringWithFormat:@"%ld°", (long)lo],
               CGRectMake(x, y + 82.0 * k, w, 16.0 * k),
               [UIFont systemFontOfSize:11.5 * k weight:UIFontWeightRegular],
               [fg colorWithAlphaComponent:0.55], NSTextAlignmentCenter, 0);

    // ④ 天气文字 + 风力
    if (desc.length) {
        CACTPLDraw(desc, CGRectMake(x, y + 101.0 * k, w, 14.0 * k),
                   [UIFont systemFontOfSize:10.0 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.88], NSTextAlignmentCenter, 0.2 * k);
    }
    if (wind.length) {
        CACTPLDraw(wind, CGRectMake(x, y + 116.0 * k, w, 12.0 * k),
                   [UIFont systemFontOfSize:8.5 * k weight:UIFontWeightRegular],
                   [fg colorWithAlphaComponent:0.45], NSTextAlignmentCenter, 0);
    }

    // ⑤ 徽章：有空气就画空气（彩云同款），没有就画降水概率
    NSString *badge = nil;
    UIColor *bc = nil;
    if (aqi >= 0) {
        badge = (ad.length ? [NSString stringWithFormat:@"%@ %ld", ad, (long)aqi]
                           : [NSString stringWithFormat:@"%ld", (long)aqi]);
        bc = CACTPLAqiColor(aqi);
    } else if (prob >= 0 && prob > 0) {
        badge = [NSString stringWithFormat:@"%ld%%", (long)prob];
        bc = [UIColor colorWithRed:0.20 green:0.53 blue:0.86 alpha:1.0];
    }
    if (badge.length) {
        CGFloat bh = 17.0 * k;
        CGFloat by = y + 133.0 * k;
        CGRect br = CGRectMake(x + 5.0 * k, by, w - 10.0 * k, bh);
        [[bc colorWithAlphaComponent:0.92] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:br cornerRadius:bh / 2.0] fill];
        CACTPLDraw(badge, CGRectMake(br.origin.x, by + (bh - 12.0 * k) / 2.0,
                                     br.size.width, 12.0 * k),
                   [UIFont systemFontOfSize:9.0 * k weight:UIFontWeightSemibold],
                   [UIColor colorWithWhite:1.0 alpha:0.97], NSTextAlignmentCenter, 0.3 * k);
    }
}

/// 卡片底 + 标题（静态层）。15 列由 `_dayScroll` 叠在上面滚。
- (void)cacTplDraw15DayBase:(CGRect)b k:(CGFloat)k fg:(UIColor *)fg {
    CGFloat W = b.size.width, H = b.size.height;
    CGFloat rad = 24.0 * k;
    CACTPLCardBase(b, rad, k);

    CGFloat pad = 14.0 * k;
    CACTPLDraw(@"15 天预报", CGRectMake(pad, 9.0 * k, 150.0 * k, 18.0 * k),
               [UIFont systemFontOfSize:13.0 * k weight:UIFontWeightSemibold],
               [fg colorWithAlphaComponent:0.96], NSTextAlignmentLeft, 0.2 * k);

    NSString *city = [self cacTplCity];
    if (city.length) {
        CACTPLDraw(city, CGRectMake(W - pad - 130.0 * k, 11.0 * k, 130.0 * k, 14.0 * k),
                   [UIFont systemFontOfSize:9.5 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.48], NSTextAlignmentRight, 0.2 * k);
    }
    CACTPLHairLine(CGRectMake(pad, 34.0 * k, W - pad * 2.0, 1.0),
                   [fg colorWithAlphaComponent:0.12]);

    // 缩略图（设置页）里没有滚动视图 → 直接画前几列，保证预览和真卡长得一样
    if (_tplThumbMode && _data.days.count) {
        CGFloat colW = 64.0 * k;
        CGFloat stripH = H - 42.0 * k - 12.0 * k;
        NSInteger n = (NSInteger)ceil((W - pad * 2.0) / colW);
        for (NSInteger i = 0; i < n && i < (NSInteger)_data.days.count; i++) {
            [self cacTplDraw15DayColumn:CGRectMake(pad + colW * (CGFloat)i, 38.0 * k, colW, stripH)
                                  index:i k:k fg:fg];
        }
    }

    // 没有逐日数据（彩云 Token 无效 / 网络断了）→ 明说，而不是给一张空卡
    if (_data.days.count == 0) {
        CACTPLDraw(@"暂无 15 天数据（检查彩云 Token 与网络）",
                   CGRectMake(pad, H * 0.5 - 9.0 * k, W - pad * 2.0, 18.0 * k),
                   [UIFont systemFontOfSize:10.5 * k weight:UIFontWeightMedium],
                   [fg colorWithAlphaComponent:0.55], NSTextAlignmentCenter, 0.2 * k);
    }

    // 底部提示（真卡里也画，滚动条压不住它 —— 滚动条只占中间那块）
    // ★ v0.9.90：天数按**真实数据**写（以前硬编码「共 15 天」，只剩 3 天时那句话就是假的）
    NSUInteger dn = _data.days.count;
    NSString *foot = dn ? [NSString stringWithFormat:@"单指左右滑动 · 共 %lu 天", (unsigned long)dn]
                        : @"单指左右滑动 · 15 天";
    CACTPLDraw(foot, CGRectMake(pad, H - 13.0 * k, W - pad * 2.0, 11.0 * k),
               [UIFont systemFontOfSize:8.5 * k weight:UIFontWeightRegular],
               [fg colorWithAlphaComponent:0.30], NSTextAlignmentCenter, 0.4 * k);
}

/// 15 列拼成的长条图（透明底，只有列内容）。
- (UIImage *)cacTpl15DayStripImageWithSize:(CGSize)sz k:(CGFloat)k {
    if (sz.width < 8.0 || sz.height < 8.0) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    fmt.scale  = 0;                     // 跟随屏幕
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];

    NSArray<UIColor *> *keepStops = gCACTPLStops;
    gCACTPLStops = (_textColors.count >= 2) ? _textColors : nil;
    UIColor *fg = _textColor ?: [UIColor whiteColor];

    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        @try {
            CGFloat colW = 64.0 * k;
            for (NSUInteger i = 0; i < _data.days.count; i++) {
                CGRect cr = CGRectMake(colW * (CGFloat)i, 0, colW, sz.height);
                [self cacTplDraw15DayColumn:cr index:(NSInteger)i k:k fg:fg];
            }
        } @catch (NSException *e) {}
    }];
    gCACTPLStops = keepStops;
    return img;
}

/// 建 / 更新滚动条（工具方法，幂等）。
- (void)cacSetupDayScrollWithSize:(CGSize)sz k:(CGFloat)k key:(NSString *)key {
    if (!_box) return;
    CGFloat W = sz.width, H = sz.height;
    CGFloat top = 38.0 * k;
    CGFloat stripH = H - top - 16.0 * k;
    if (stripH < 60.0 * k) stripH = 60.0 * k;

    if (!_dayScroll) {
        _dayScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
        _dayScroll.backgroundColor = [UIColor clearColor];
        _dayScroll.showsHorizontalScrollIndicator = NO;
        _dayScroll.showsVerticalScrollIndicator   = NO;
        _dayScroll.alwaysBounceHorizontal = YES;
        _dayScroll.alwaysBounceVertical   = NO;
        _dayScroll.scrollEnabled = YES;
        _dayScroll.directionalLockEnabled = YES;   // 只认水平方向，别把竖向拖动抢走
        _dayScroll.clipsToBounds = YES;
        _dayScroll.userInteractionEnabled = YES;
        [_box addSubview:_dayScroll];

        _dayStrip = [[UIImageView alloc] initWithFrame:CGRectZero];
        _dayStrip.contentMode = UIViewContentModeScaleToFill;
        _dayStrip.userInteractionEnabled = NO;
        _dayStrip.backgroundColor = [UIColor clearColor];
        [_dayScroll addSubview:_dayStrip];
    }
    _dayScroll.hidden = NO;

    CGFloat colW = 64.0 * k;
    NSUInteger n = _data.days.count;
    CGFloat contentW = MAX(colW * (CGFloat)n, W);
    _dayScroll.frame = CGRectMake(0, top, W, stripH);
    _dayScroll.contentInset = UIEdgeInsetsMake(0, 8.0 * k, 0, 8.0 * k);
    _dayScroll.contentSize = CGSizeMake(contentW, stripH);
    _dayStrip.frame = CGRectMake(0, 0, contentW, stripH);

    // 长条图缓存：整卡键同源 + 列数，数据变了才重画
    NSString *sk = [NSString stringWithFormat:@"%@|%lu", (key ?: @""), (unsigned long)n];
    if (!_dayStrip.image || ![sk isEqualToString:(_dayStripKey ?: @"")]) {
        _dayStripKey = sk;
        _dayStrip.image = [self cacTpl15DayStripImageWithSize:CGSizeMake(contentW, stripH) k:k];
    }

    // 换模板回来时保留滚动位置（除非超出新的内容宽度）
    if (_dayScroll.contentOffset.x > contentW - W + 1.0) {
        _dayScroll.contentOffset = CGPointMake(0, 0);
    }
}

- (void)cacHideDayScroll {
    if (_dayScroll) _dayScroll.hidden = YES;
}

#pragma mark - ★ v0.9.58：滚动播报（跑马灯）

/// 「明日天气」播报串，例如 `明日 小雨 18°/25°`。
/// 只有「滚动播报开 + 勾了追加 + 显示方式=一行 + 真有天气数据」时才非空 —— 其余情况返回空串，
/// 调用方一律要判空（空串代表「不追加」，不是「追加一个空段」）。
#pragma mark - ★ v0.9.59：滚动播报新引擎（单行=逐条上滚轮播；多行=左右翻页今日↔明日）

/// 单行「逐条上滚轮播」的条目：今日 / 明日 / 今日高低温 / 空气质量 / 湿度 各一行。
- (NSArray<NSAttributedString *> *)cacBroadcastItems {
    CACWeatherData *d = _data;
    if (!d) return @[];
    CGFloat fs = _fontSize; if (fs < 6) fs = 6; if (fs > 48) fs = 48;
    UIFont  *font = [UIFont systemFontOfSize:fs weight:UIFontWeightMedium];
    UIColor *tc   = _textColor ?: [UIColor whiteColor];
    NSDictionary *a = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: tc };
    NSMutableArray<NSAttributedString *> *arr = [NSMutableArray new];
    NSString *today = [self cacBuildText];
    // ★ v0.9.71：滚动播报的每一条也走渐变（否则渐变模式下滚动起来变成纯色）
    NSMutableAttributedString *(^mk)(NSString *) = ^NSMutableAttributedString *(NSString *s) {
        NSMutableAttributedString *m =
            [[NSMutableAttributedString alloc] initWithString:(s ?: @"") attributes:a];
        CACWeatherApplyGradient(m, _textColors, tc);
        return m;
    };
    if (today.length) [arr addObject:mk(today)];
    if (_scrollTomorrow && d.hasDaily && (d.mrDesc.length || d.mrMax != 0 || d.mrMin != 0)) {
        NSString *t = [NSString stringWithFormat:@"明日 %@ %ld°/%ld°",
                       (d.mrDesc ?: @""), (long)d.mrMin, (long)d.mrMax];
        [arr addObject:mk(t)];
    }
    if (d.hasDaily) [arr addObject:mk([NSString stringWithFormat:@"今日 %ld°~%ld°",
                                       (long)d.tmin, (long)d.tmax])];
    if (d.aqi > 0) [arr addObject:mk([NSString stringWithFormat:@"空气 %@ AQI%ld",
                                      (d.aqiDesc ?: @""), (long)d.aqi])];
    if (d.humidity > 0) [arr addObject:mk([NSString stringWithFormat:@"湿度 %ld%%",
                                           (long)d.humidity])];
    return arr.count ? arr : @[];
}

/// 单行：把所有条目拼成一列，卡片裁成一行高，整列**向上连续滚动**（逐条滚出、循环）。
- (void)cacSetupVerticalBroadcast {
    _bcHoriz = NO;
    NSArray<NSAttributedString *> *items = [self cacBroadcastItems];
    if (items.count == 0) { [self cacStopBroadcast]; return; }
    CGFloat fs = _fontSize; if (fs < 6) fs = 6; if (fs > 48) fs = 48;
    UIFont  *font = [UIFont systemFontOfSize:fs weight:UIFontWeightMedium];
    UIColor *tc   = _textColor ?: [UIColor whiteColor];

    NSMutableAttributedString *joined = [NSMutableAttributedString new];
    for (NSUInteger i = 0; i < items.count; i++) {
        if (i > 0) [joined appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:@{ NSFontAttributeName: font }]];
        [joined appendAttributedString:items[i]];
    }
    _label.attributedText = joined;
    _label.numberOfLines  = 0;
    _label.lineBreakMode  = NSLineBreakByTruncatingTail;
    _label.textColor      = tc;
    _label.textAlignment   = (_align == 0) ? NSTextAlignmentLeft
                             : (_align == 2) ? NSTextAlignmentRight
                                             : NSTextAlignmentCenter;

    // 卡片宽 = 最宽那条；高 = 一行 + 内边距（裁切成一行的视窗）
    CGFloat maxW = 0;
    for (NSAttributedString *it in items) {
        CGRect r = [it boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)
                                    options:NSStringDrawingUsesLineFragmentOrigin context:nil];
        if (r.size.width > maxW) maxW = r.size.width;
    }
    UIView *host = _box.superview;
    CGFloat sw = (host && host.bounds.size.width > 20) ? host.bounds.size.width - 8.0 : 320.0;
    CGFloat pad = 8.0;
    CGFloat lineH = font.lineHeight;
    CGFloat bw = MIN(MAX(ceil(maxW), 40.0), MIN(420.0, sw));
    CGFloat bh = pad * 2.0 + ceil(lineH);
    _box.bounds = CGRectMake(0, 0, bw, bh);

    CGSize nat = [_label sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    _label.bounds = CGRectMake(0, 0, ceil(MAX(nat.width, 1.0)), ceil(MAX(nat.height, 1.0)));
    CGFloat totalH = _label.bounds.size.height;

    CGFloat startY = pad;
    NSString *sig = [NSString stringWithFormat:@"%.1f/%.1f/%.0f/%lu",
                     bw, totalH, _scrollSpeed, (unsigned long)items.count];
    if (_bcLink && [_bcSig isEqualToString:sig]) {
        _label.frame = CGRectMake(0, _bcRollY, _label.bounds.size.width, _label.bounds.size.height);
        return;
    }
    _bcSig   = sig;
    _bcRollY = startY;
    if (!_bcLink) {
        _bcLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(cacBroadcastTick:)];
        _bcLink.preferredFramesPerSecond = 30;
        [_bcLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    _label.frame = CGRectMake(0, _bcRollY, _label.bounds.size.width, _label.bounds.size.height);
}

/// ★ v0.9.61：单行横向滚动播报（跑马灯）。方向由 _scrollDir 决定：
///   1 = 从左往右（内容整体右移，从左侧外进入、右侧外离开）；2 = 从右往左（经典 ticker，内容左移）。
- (void)cacSetupHorizontalBroadcast {
    NSArray<NSAttributedString *> *items = [self cacBroadcastItems];
    if (items.count == 0) { [self cacStopBroadcast]; return; }
    CGFloat fs = _fontSize; if (fs < 6) fs = 6; if (fs > 48) fs = 48;
    UIFont  *font = [UIFont systemFontOfSize:fs weight:UIFontWeightMedium];
    UIColor *tc   = _textColor ?: [UIColor whiteColor];
    NSDictionary *base = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: tc };

    // 把所有条目用分隔串拼成一行（横向不换行）
    NSMutableAttributedString *full = [NSMutableAttributedString new];
    NSString *sep = @"      ";
    for (NSUInteger i = 0; i < items.count; i++) {
        if (i > 0) [full appendAttributedString:[[NSAttributedString alloc] initWithString:sep attributes:base]];
        [full appendAttributedString:items[i]];
    }
    _label.attributedText = full;
    _label.numberOfLines  = 1;
    _label.lineBreakMode  = NSLineBreakByClipping;   // 横向裁切：超出视窗的部分由 _box 裁掉
    _label.textAlignment   = NSTextAlignmentLeft;

    CGFloat pad = 8.0;
    CGFloat lineH = font.lineHeight;
    UIView *host = _box.superview;
    CGFloat sw = (host && host.bounds.size.width > 20) ? host.bounds.size.width - 8.0 : 320.0;
    CGFloat W = MIN(420.0, sw);
    if (W < 40) W = 40;

    CGSize nat = [_label sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    CGFloat T = ceil(nat.width);
    CGFloat bh = pad * 2.0 + ceil(lineH);
    _box.bounds = CGRectMake(0, 0, W, bh);
    _label.bounds = CGRectMake(0, 0, MAX(T, 1.0), ceil(lineH));

    // 指纹：方向 / 视窗宽 / 文本宽 / 速度 / 条目数 任一变化都重建相位，避免闪回
    NSString *sig = [NSString stringWithFormat:@"H%.1f/%.0f/%.1f/%.0f/%d",
                     W, T, _scrollSpeed, (float)_scrollDir, (int)items.count];
    if (_bcLink && _bcHoriz && [_bcSig isEqualToString:sig]) {
        _label.frame = CGRectMake(_bcRollX, (bh - lineH) / 2.0, _label.bounds.size.width, lineH);
        return;
    }
    _bcSig   = sig;
    _bcHoriz = YES;
    // 起始位置：从左往右 → 文本初始在左外(-T)；从右往左 → 文本初始在右外(W)
    _bcRollX = (_scrollDir == 1) ? -T : W;
    if (!_bcLink) {
        _bcLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(cacBroadcastTick:)];
        _bcLink.preferredFramesPerSecond = 30;
        [_bcLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    _label.frame = CGRectMake(_bcRollX, (bh - lineH) / 2.0, _label.bounds.size.width, lineH);
}

/// ★ v0.9.61：单行横向滚动每帧：按方向平移 label.x，越过边界后回到另一侧循环。
- (void)cacBroadcastTickH:(CADisplayLink *)link {
    CGFloat dt = link.duration;
    if (!(dt > 0.0) || dt > 0.5) dt = 1.0 / 30.0;
    CGFloat W = _box.bounds.size.width;
    CGFloat T = _label.bounds.size.width;
    CGFloat lineH = _label.bounds.size.height;
    if (_scrollDir == 1) {
        // 从左往右：x 增大；越过右边界回到左外
        _bcRollX += _scrollSpeed * dt;
        if (_bcRollX > W) _bcRollX = -T;
    } else {
        // 从右往左：x 减小；越过左边界回到右外
        _bcRollX -= _scrollSpeed * dt;
        if (_bcRollX < -T) _bcRollX = W;
    }
    _label.frame = CGRectMake(_bcRollX, (_box.bounds.size.height - lineH) / 2.0, T, lineH);
}

/// 多行：按速度定时自动翻页（今日→明日→回到今日）。间隔随速度增大而变短。
- (void)cacEnsurePagerTimer {
    if (!_scrollOn || _lineMode == 0 || !_scrollTomorrow) { [self cacStopPagerTimer]; return; }
    if (_bcTimer) return;
    CGFloat interval = MAX(2.0, MIN(20.0, 140.0 / _scrollSpeed));
    _bcTimer = [NSTimer scheduledTimerWithTimeInterval:interval
                                                target:self
                                              selector:@selector(cacPagerTick:)
                                              userInfo:nil
                                               repeats:YES];
}

- (void)cacStopPagerTimer {
    if (_bcTimer) { [_bcTimer invalidate]; _bcTimer = nil; }
}

- (void)cacPagerTick:(NSTimer *)t {
    if (!_on || !_scrollOn || _lineMode == 0 || !_scrollTomorrow) { [self cacStopPagerTimer]; return; }
    [self cacPagerToDay:(int)((_bcDay + 1) % 2) animated:YES];
}

/// 翻到指定页（0=今日 1=明日），带左右滑动过渡。
- (void)cacPagerToDay:(int)day animated:(BOOL)animated {
    if (day == _bcDay && !animated) { [self update]; return; }
    UILabel *ghost = nil;
    if (animated && _label) {
        ghost = [[UILabel alloc] initWithFrame:_label.frame];
        ghost.attributedText = _label.attributedText;
        ghost.numberOfLines  = _label.numberOfLines;
        ghost.lineBreakMode  = _label.lineBreakMode;
        ghost.backgroundColor = _box.backgroundColor;
        ghost.textAlignment   = _label.textAlignment;
        [_box addSubview:ghost];
    }
    int from = (int)_bcDay;
    _bcDay = day;
    [self cacApplyText];                 // 重渲染目标页到 _label（位置已归位到 labelX/labelY）
    if (animated && ghost) {
        CGFloat w = _box.bounds.size.width;
        BOOL forward = (day > from);
        CGRect newF = _label.frame;
        _label.frame = CGRectOffset(newF, forward ? w : -w, 0);
        [UIView animateWithDuration:0.35 delay:0
                             options:UIViewAnimationOptionCurveEaseOut
                          animations:^{
                              ghost.frame = CGRectOffset(ghost.frame, forward ? -w : w, 0);
                              _label.frame = newF;
                          }
                          completion:^(BOOL f){ [ghost removeFromSuperview]; }];
    }
}

#pragma mark - ★ v0.9.88：手势仲裁（15 天卡的横向滑动优先）

/// 起点落在「15 天」滚动条上 → 拖动卡片的手势不开始，把这一串触摸交给 UIScrollView。
/// 卡片其它区域（标题 / 底部提示 / 边缘）照常可以拖动整张卡。
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g == (UIGestureRecognizer *)_pan && _dayScroll && !_dayScroll.hidden && _box) {
        CGPoint p = [g locationInView:_box];
        if (CGRectContainsPoint(_dayScroll.frame, p)) return NO;
    }
    return YES;
}

- (void)cacSwipe:(UISwipeGestureRecognizer *)g {
    if (_dayScroll && !_dayScroll.hidden) return;   // ★ v0.9.88：15 天卡里的横滑归滚动条
    if (!_scrollOn || _lineMode == 0 || !_scrollTomorrow) return;          // 只在多行翻页模式生效
    if (g.state != UIGestureRecognizerStateEnded) return;
    [self cacPagerToDay:(int)((_bcDay + 1) % 2) animated:YES];
}

/// 停掉所有滚动播报资源（竖滚 display link + 翻页 timer）。
- (void)cacStopBroadcast {
    if (_bcLink) { [_bcLink invalidate]; _bcLink = nil; }
    [self cacStopPagerTimer];
    _bcSig   = nil;
    _bcRollY = 0.0;
    _bcRollX = 0.0;
    _bcHoriz = NO;
}

/// 单行竖滚每帧：整列向上移 `_scrollSpeed*dt`，滚过末尾后回到顶部循环。
- (void)cacBroadcastTick:(CADisplayLink *)link {
    if (!_box || _box.hidden || !_on || !_scrollOn || _lineMode != 0) { [self cacStopBroadcast]; return; }
    if (_bcHoriz) { [self cacBroadcastTickH:link]; return; }
    CGFloat dt = link.duration;
    if (!(dt > 0.0) || dt > 0.5) dt = 1.0 / 30.0;
    CGFloat fs = _fontSize; if (fs < 6) fs = 6; if (fs > 48) fs = 48;
    CGFloat lineH = [UIFont systemFontOfSize:fs weight:UIFontWeightMedium].lineHeight;
    CGFloat pad = 8.0;
    CGFloat totalH = _label.bounds.size.height;
    CGFloat endY = pad - (totalH - lineH);
    _bcRollY -= _scrollSpeed * dt;
    if (_bcRollY < endY) _bcRollY = pad;
    CGRect f = _label.frame;
    f.origin.y = _bcRollY;
    _label.frame = f;
}

#pragma mark - ★ v0.9.58：四击语音播报（仿彩云天气那条白底播报气泡）

/// 建气泡（只建一次，之后只改 frame / 文字）。
- (void)cacBuildSpeakBar {
    if (_speakBar) return;
    if (!_win || !_box) return;
    @try {
        UIView *host = _box.superview;
        if (!host) return;

        _speakBar = [[UIView alloc] initWithFrame:CGRectZero];
        _speakBar.backgroundColor = [UIColor colorWithWhite:0.98 alpha:1.0];
        _speakBar.layer.cornerRadius = 23.0;
        _speakBar.layer.shadowColor   = [UIColor blackColor].CGColor;
        _speakBar.layer.shadowOpacity = 0.18;
        _speakBar.layer.shadowRadius  = 9.0;
        _speakBar.layer.shadowOffset  = CGSizeMake(0, 2.0);
        // ★ 绝不吃触摸：它悬在卡片外面，一旦吃触摸就会挡住拖动 / 三击 / 四击
        _speakBar.userInteractionEnabled = NO;
        _speakBar.hidden = YES;

        _speakCircle = [[UIView alloc] initWithFrame:CGRectZero];
        _speakCircle.backgroundColor = [UIColor colorWithRed:0.851 green:0.961 blue:0.894 alpha:1.0];
        _speakCircle.userInteractionEnabled = NO;
        [_speakBar addSubview:_speakCircle];

        _speakIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
        _speakIcon.contentMode = UIViewContentModeScaleAspectFit;
        _speakIcon.tintColor = [UIColor colorWithRed:0.204 green:0.780 blue:0.349 alpha:1.0];
        if (@available(iOS 13.0, *)) _speakIcon.image = [UIImage systemImageNamed:@"speaker.wave.3.fill"];
        _speakIcon.userInteractionEnabled = NO;
        [_speakBar addSubview:_speakIcon];

        _speakLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _speakLabel.numberOfLines = 1;
        _speakLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _speakLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightMedium];
        _speakLabel.textColor = [UIColor colorWithWhite:0.10 alpha:1.0];
        _speakLabel.userInteractionEnabled = NO;
        [_speakBar addSubview:_speakLabel];

        // 与 _box 同一个父视图（rootViewController.view）→ 坐标可直接用 _box.frame 推算
        [host addSubview:_speakBar];
    } @catch (NSException *e) {}
}

/// 播报文案：优先用彩云的**分钟级降水描述**（「未来两小时不会下雨」这类口语化句子），
/// 没有就自己拼一句（城市 + 天气 + 温度 + 今日高低温 + 湿度）。
- (NSString *)cacSpeakText {
    CACWeatherData *d = _data;
    if (!d) return (_fetching ? @"天气还在路上，稍等一下" : @"天气暂时没取到，稍后再试");
    if (d.minutely.length) return d.minutely;
    NSMutableString *s = [NSMutableString string];
    if (d.city.length) [s appendFormat:@"%@", d.city];
    if (d.desc.length) [s appendFormat:@"当前%@，", d.desc];
    else               [s appendString:@"，"];
    [s appendFormat:@"%@°", @(d.temp)];
    if (d.hasDaily)     [s appendFormat:@"，今日%@°~%@°", @(d.tmin), @(d.tmax)];
    if (d.humidity > 0) [s appendFormat:@"，湿度%ld%%", (long)d.humidity];
    return s.length ? s : @"天气数据还没准备好";
}

/// ★ v0.9.59：按当前显示的「页」取播报文案（多行翻页时读对应那天）。
- (NSString *)cacSpeakTextForDay:(int)day {
    CACWeatherData *d = _data;
    if (!d) return (_fetching ? @"天气还在路上，稍等一下" : @"天气暂时没取到，稍后再试");
    if (day == 1 && d.hasDaily) {
        NSMutableString *s = [NSMutableString string];
        if (d.city.length) [s appendFormat:@"%@，", d.city];
        [s appendFormat:@"明日%@，%ld度到%ld度", (d.mrDesc.length ? d.mrDesc : @""), (long)d.mrMin, (long)d.mrMax];
        if (d.mrPrecip >= 0) [s appendFormat:@"，降水概率%ld%%", (long)d.mrPrecip];
        return s;
    }
    return [self cacSpeakText];
}

/// ★ v0.9.59：用系统语音合成朗读（中文）。
- (void)cacSpeakAloud:(NSString *)text {
    @try {
        if (text.length == 0) return;
        if (!_synth) {
            _synth = [[AVSpeechSynthesizer alloc] init];
            _synth.delegate = (id<AVSpeechSynthesizerDelegate>)self;
        }
        if ([_synth isSpeaking]) [_synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
        // ★ v0.9.60(fix)：强制走**扬声器（外放）**。SpringBoard 默认音频会话会把语音路由到听筒，
        //   没连蓝牙时外放听不见；设为 Playback + DefaultToSpeaker（+DuckOthers 只压低、不掐断别的音）。
        AVAudioSession *as = [AVAudioSession sharedInstance];
        NSError *err = nil;
        if ([as respondsToSelector:@selector(setCategory:withOptions:error:)]) {
            [as setCategory:AVAudioSessionCategoryPlayback
                withOptions:AVAudioSessionCategoryOptionDuckOthers | AVAudioSessionCategoryOptionDefaultToSpeaker
                      error:&err];
        }
        [as setActive:YES error:&err];
        AVSpeechUtterance *u = [[AVSpeechUtterance alloc] initWithString:text];
        AVSpeechSynthesisVoice *v = [AVSpeechSynthesisVoice voiceWithLanguage:@"zh-CN"];
        if (!v) v = [AVSpeechSynthesisVoice voiceWithLanguage:[[NSLocale preferredLanguages] firstObject]];
        u.voice = v;
        u.rate  = 0.52;
        u.volume = 1.0;
        [_synth speakUtterance:u];
    } @catch (NSException *e) {}
}

/// ★ v0.9.60(fix)：朗读结束 / 被打断后把音频会话交还系统，恢复其它音频、不再占着扬声器。
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didFinishSpeechUtterance:(AVSpeechUtterance *)utterance {
    @try {
        NSError *err = nil;
        [[AVAudioSession sharedInstance] setActive:NO
                                        withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                              error:&err];
    } @catch (NSException *e) {}
}
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didCancelSpeechUtterance:(AVSpeechUtterance *)utterance {
    @try {
        NSError *err = nil;
        [[AVAudioSession sharedInstance] setActive:NO
                                        withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                              error:&err];
    } @catch (NSException *e) {}
}

/// 「在悬浮窗**顶部**展示」：默认贴卡片上沿；上方空间不够（贴到状态栏了）就翻到卡片下沿。
- (void)cacLayoutSpeakBar {
    if (!_speakBar || !_speakLabel || !_box) return;
    UIView *host = _speakBar.superview;
    if (!host) return;
    @try {
        CGFloat h = 46.0;
        CGFloat circle = 32.0, gapL = 7.0, gapC = 9.0, padR = 16.0;
        CGFloat hostW = host.bounds.size.width;
        // ★ 文字上限按屏宽算：气泡再长也不许顶出屏幕
        CGFloat maxTextW = hostW - 40.0 - (gapL + circle + gapC + padR);
        if (maxTextW < 40.0) maxTextW = 40.0;
        CGSize ts = [_speakLabel sizeThatFits:CGSizeMake(maxTextW, h)];
        CGFloat tw = ceil(MIN(ts.width, maxTextW));
        if (tw < 8.0) tw = 8.0;
        CGFloat w = gapL + circle + gapC + tw + padR;
        if (w > hostW - 16.0) w = hostW - 16.0;

        // ★ 用 _box.frame（不是 bounds）—— frame 已含 transform 效果，缩放后也能对齐卡片中心
        CGFloat x = CGRectGetMidX(_box.frame) - w / 2.0;
        if (x < 8.0) x = 8.0;
        if (x + w > hostW - 8.0) x = hostW - 8.0 - w;
        CGFloat y = CGRectGetMinY(_box.frame) - h - 8.0;
        if (y < 34.0) y = CGRectGetMaxY(_box.frame) + 8.0;   // 上方挤不下 → 贴卡片下沿

        _speakBar.frame = CGRectMake(x, y, w, h);
        _speakBar.layer.cornerRadius = h / 2.0;
        _speakCircle.frame = CGRectMake(gapL, (h - circle) / 2.0, circle, circle);
        _speakCircle.layer.cornerRadius = circle / 2.0;
        _speakIcon.frame   = CGRectMake(gapL + (circle - 17.0) / 2.0, (h - 17.0) / 2.0, 17.0, 17.0);
        _speakLabel.frame  = CGRectMake(gapL + circle + gapC, 0.0, tw, h);
    } @catch (NSException *e) {}
}

- (void)cacShowSpeak {
    [self cacBuildSpeakBar];
    if (!_speakBar || !_speakLabel || !_box) return;
    _speakLabel.text = [self cacSpeakText];
    [self cacLayoutSpeakBar];
    // ★ v0.9.59：四击播报加语音朗读（多行翻到「明日」页时读明日）
    [self cacSpeakAloud:[self cacSpeakTextForDay:(int)_bcDay]];
    _speakBar.hidden = NO;
    _speakBar.alpha  = 0.0;
    [UIView animateWithDuration:0.18 animations:^{ _speakBar.alpha = 1.0; }];

    // 4 秒后淡出。★ 连续四击时用 token 让旧定时器失效 —— 否则第二次播报会被
    // 第一次的定时器提前收走（表现为「点了四击但气泡一闪就没」）。
    _speakToken++;
    NSUInteger my = _speakToken;
    __weak CACWeather *ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        CACWeather *ss = ws;
        if (!ss) return;
        if (ss->_speakToken != my) return;
        [UIView animateWithDuration:0.35 animations:^{ ss->_speakBar.alpha = 0.0; }
                         completion:^(BOOL fin){ ss->_speakBar.hidden = YES; }];
    });
}

- (void)cacQuadTap:(UITapGestureRecognizer *)g {
    @try {
        if (g.state != UIGestureRecognizerStateEnded) return;
        if (!_quadSpeak) return;
        [self cacShowSpeak];
    } @catch (NSException *e) {}
}

#pragma mark - ★ v0.9.80：双指缩放

/// 双指捏合 = 改 `weatherScale`（40%~200%），和设置页那个滑块是同一个值，两边互通。
/// 为什么经典 / 微标 / 胶囊不参与：
///   这三款是「贴边一行字 / 一行胶囊」，大小由字号和内容宽度决定，硬缩放只会让字发虚、
///   还会跟状态栏其它元素挤在一起；从「情报流」开始的整卡模板才有缩放的意义。
- (void)cacPinch:(UIPinchGestureRecognizer *)g {
    @try {
        if (!_box || _docked) return;
        if (_tpl < 3) return;
        if (_lock) return;

        if (g.state == UIGestureRecognizerStateBegan) {
            _pinchBase = (_scale > 0.01) ? _scale : 1.0;
        } else if (g.state == UIGestureRecognizerStateChanged) {
            CGFloat s = _pinchBase * g.scale;
            if (s < 0.60) s = 0.60;
            if (s > 1.80) s = 1.80;
            _scale = s;
            CGAffineTransform tr = CGAffineTransformMakeRotation(_rotAngle);
            tr = CGAffineTransformConcat(tr, CGAffineTransformMakeScale(s, s));
            _box.transform = tr;
        } else if (g.state == UIGestureRecognizerStateEnded ||
                   g.state == UIGestureRecognizerStateCancelled ||
                   g.state == UIGestureRecognizerStateFailed) {
            NSInteger pct = (NSInteger)lround(_scale * 100.0);
            if (pct < 40)  pct = 40;
            if (pct > 200) pct = 200;
            // 写回偏好：下次 respring / 重开设置页仍是这个大小
            CFPreferencesSetAppValue(CFSTR("weatherScale"),
                                     (__bridge CFPropertyListRef)@(pct),
                                     CFSTR("com.dev.callassiststatusbar"));
            CFPreferencesAppSynchronize(CFSTR("com.dev.callassiststatusbar"));
            [self update];       // 重算一次位置：放大后别顶出屏幕
        }
    } @catch (NSException *e) {}
}

#pragma mark - ★ v0.9.62：五击吸附停靠（仿 FV 小图标靠边）

- (void)cacQuintTap:(UITapGestureRecognizer *)g {
    @try {
        if (g.state != UIGestureRecognizerStateEnded) return;
        if (!_dockEnabled) return;   // 没开「五击停靠」开关就不吸附
        if (_docked) return;         // 已经停靠了，等点小图标展开
        [self cacDock];
    } @catch (NSException *e) {}
}

/// 把卡片吸附收起成边上的小图标（仿 FV 悬浮视频停靠）。
- (void)cacDock {
    if (_docked) return;
    _docked = YES;
    [self cacWritePref:@YES forKey:@"weatherDockCollapsed"];   // ★ v0.9.81：注销后仍保持小图标
    _dockDragging = NO;              // ★ v0.9.63：五击进来的，确保不残留拖动态
    [self cacStopBroadcast];         // 停下竖滚 link + 翻页 timer，停靠态不滚动
    if (_win) _win.hidden = NO;
    [UIView animateWithDuration:0.25 animations:^{ _box.alpha = 0.0; }
                     completion:^(BOOL fin){ _box.hidden = YES; _box.alpha = 1.0; }];
    // ★ v0.9.92：自由悬浮模式 —— 小图标就落在卡片当前位置（肉眼是「原地缩小」）
    if (!CACDockIsEdge(_dockPos) && _box) {
        CGRect scr0 = CACFloatScreenRect(_win);
        if (scr0.size.width > 1.0 && scr0.size.height > 1.0) {
            _dockFreeX = (_box.center.x - scr0.origin.x) / scr0.size.width;
            _dockFreeY = (_box.center.y - scr0.origin.y) / scr0.size.height;
        }
    }
    if (_dockIcon) {
        _dockIcon.hidden = NO;
        _dockIcon.alpha = 0.0;
        _dockIcon.transform = [self cacDockTransform:0.2];
        [self cacUpdateDockLabel];
        [self cacPositionDock];
        [UIView animateWithDuration:0.28 delay:0.02 options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            self->_dockIcon.alpha = 1.0;
            self->_dockIcon.transform = [self cacDockTransform:1.0];
        } completion:nil];
    }
}

/// 点击停靠小图标 → 弹回展开成卡片。
- (void)cacDockTap:(UITapGestureRecognizer *)g {
    @try {
        if (g.state != UIGestureRecognizerStateEnded) return;
        [self cacExpandDock];
    } @catch (NSException *e) {}
}

- (void)cacExpandDock {
    if (!_docked) return;
    _docked = NO;
    [self cacWritePref:@NO forKey:@"weatherDockCollapsed"];    // ★ v0.9.81：展开了就记住，别再自动收
    _dockDragging = NO;              // ★ v0.9.63
    if (_dockIcon) {
        [UIView animateWithDuration:0.22 animations:^{
            self->_dockIcon.alpha = 0.0;
            self->_dockIcon.transform = [self cacDockTransform:0.2];
        } completion:^(BOOL fin){
            self->_dockIcon.hidden = YES;
            self->_dockIcon.alpha = 1.0;
            self->_dockIcon.transform = [self cacDockTransform:1.0];
        }];
    }
    _box.hidden = NO;
    _box.alpha = 0.0;
    [self cacApplyText];                       // 重新渲染卡片（停靠态被跳过，这里补回）
    [self cacPositionInHost:_box.superview];   // 回到上次位置（拖动记忆或九宫格）
    [UIView animateWithDuration:0.26 delay:0.0 options:UIViewAnimationOptionCurveEaseOut
                     animations:^{ _box.alpha = 1.0; } completion:nil];
}

/// 图标的 transform = 旋转（横屏）+ 缩放（动画用）。
/// ★ v0.9.92：横屏下小图标必须跟着转 —— 否则天气 icon / 温度是躺着的。
///   所有改 `_dockIcon.transform` 的地方都要走它，别直接写 identity（会把旋转冲掉）。
- (CGAffineTransform)cacDockTransform:(CGFloat)scale {
    CGAffineTransform tr = CGAffineTransformMakeRotation(_rotAngle);
    if (fabs(scale - 1.0) > 0.001)
        tr = CGAffineTransformConcat(tr, CGAffineTransformMakeScale(scale, scale));
    return tr;
}

/// ★ v0.9.63：按「停靠边 + 沿边比例 + 贴边隐藏比例」算小图标中心点。
/// ★ v0.9.92：坐标系改成「窗口里的物理屏幕矩形」，并且把「用户眼里的边」映射成物理边。
///   老写法直接用 `host.bounds`（窗口根视图）—— 窗口为了收全触摸会铺得比屏幕大，
///   于是小图标会被算到屏幕外；横屏时更是整颗跑到用户看不见的那一侧。
- (CGPoint)cacDockCenterForPos:(NSInteger)pos frac:(CGFloat)frac hostSize:(CGSize)hs {
    @try {
        if (!_dockIcon) return CGPointZero;
        CGRect scr = CACFloatScreenRect(_win);
        if (scr.size.width < 1.0 || scr.size.height < 1.0) scr = CGRectMake(0, 0, hs.width, hs.height);
        if (scr.size.width < 1.0 || scr.size.height < 1.0) return _dockIcon.center;

        CGRect pscr = CACPhysScreenRect(_rotAngle, scr.size);
        CACDockPos phy = CACDockPhysicalPos((CACDockPos)pos, _rotAngle);
        // ★ v0.9.95：**恢复原有「吸附边栏」半隐藏**（横屏也保留）。
        //   v0.9.94 曾在横屏把 hide 归零，理由是「斜切会切到字」—— 那是**窗口坐标**时代的结论。
        //   现在几何已全在物理屏坐标系里，hide 是沿物理边**轴向**平移，横屏同样只是平移半个身位，
        //   不存在斜切，所以横竖屏统一按 _dockHide 处理。
        CGFloat useHide = _dockHide;
        CGPoint phys = CACDockCenter(phy, frac, _dockIcon.bounds.size, pscr, useHide, NO);
        return CACWinFromPhysPoint(phys, _rotAngle, scr.size);
    } @catch (NSException *e) {}
    return _dockIcon.center;
}

/// 小图标内容 = 天气 emoji + 温度。
/// ★ v0.9.63：标签只铺在**可见的那一条带**上 —— 否则贴边半隐藏时文字正好被屏幕边切成两半；
///   可见带太扁（贴上/下边）时改单行 + 自动缩字号。
/// ★ v0.9.95：横屏也做半隐藏（吸附边栏原手感）。露哪半条按**物理边**算，不是逻辑边。
- (void)cacUpdateDockLabel {
    if (!_dockLabel || !_dockIcon) return;
    CGFloat iw = _dockIcon.bounds.size.width, ih = _dockIcon.bounds.size.height;

    CGFloat h = _dockDragging ? 0.0 : _dockHide;    // 拖动中整颗可见 → 标签占满
    if (h < 0.0)  h = 0.0;
    if (h > 0.75) h = 0.75;
    if (!CACDockIsEdge(_dockPos)) h = 0.0;

    // ★ v0.9.95：露哪半条必须按**物理边**判断。横屏时「用户眼里的上边」其实是物理右边，
    //   直接拿逻辑 pos 选带会选错半边 → 字被排到隐藏的那一侧，露出一条空白。
    CACDockPos bphy = CACDockPhysicalPos((CACDockPos)_dockPos, _rotAngle);

    CGRect band;
    if (!CACDockIsEdge(_dockPos)) {
        band = _dockIcon.bounds;                                            // 自由：整颗
    } else if (bphy == CACDockPosTop) {
        band = CGRectMake(0, ih * h, iw, ih * (1.0 - h));                    // 物理上边：露下半条
    } else if (bphy == CACDockPosBottom) {
        band = CGRectMake(0, 0, iw, ih * (1.0 - h));                         // 物理下边：露上半条
    } else if (bphy == CACDockPosLeft) {
        band = CGRectMake(iw * h, 0, iw * (1.0 - h), ih);                    // 物理左边：露右半条
    } else {
        band = CGRectMake(0, 0, iw * (1.0 - h), ih);                         // 物理右边：露左半条
    }
    if (band.size.width  < 1.0) band.size.width  = 1.0;
    if (band.size.height < 1.0) band.size.height = 1.0;
    _dockLabel.frame = band;
    _dockLabel.textAlignment = NSTextAlignmentCenter;

    NSString *emoji = (_data && _data.emoji.length) ? _data.emoji : @"☁︎";
    NSString *temp  = _data ? [NSString stringWithFormat:@"%d°", (int)_data.temp] : @"";

    if (band.size.height < 30.0) {      // 可见带很扁（贴上/下边）→ 单行「emoji+温度」自动缩
        _dockLabel.numberOfLines = 1;
        _dockLabel.adjustsFontSizeToFitWidth = YES;
        _dockLabel.minimumScaleFactor = 0.55;
        _dockLabel.text = temp.length ? [NSString stringWithFormat:@"%@%@", emoji, temp] : emoji;
        CGFloat f = band.size.height * 0.72;
        if (f < 9.0) f = 9.0;
        if (f > 16.0) f = 16.0;
        _dockLabel.font = [UIFont systemFontOfSize:f weight:UIFontWeightSemibold];
    } else {                            // 竖条（贴左/右边）/ 自由悬浮 → emoji 换行 + 温度
        _dockLabel.numberOfLines = 2;
        _dockLabel.adjustsFontSizeToFitWidth = NO;
        _dockLabel.minimumScaleFactor = 1.0;
        _dockLabel.text = temp.length ? [NSString stringWithFormat:@"%@\n%@", emoji, temp] : emoji;
        CGFloat f = MIN(band.size.width, band.size.height) * 0.50;
        if (f < 9.0) f = 9.0;
        if (f > 15.0) f = 15.0;
        _dockLabel.font = [UIFont systemFontOfSize:f weight:UIFontWeightSemibold];
    }
}

/// 按「停靠位置」把小图标贴到边上（上 / 下 / 左 / 右），贴边半隐藏；自由模式按记录坐标摆。
/// ★ v0.9.94：所有几何改在**物理屏坐标系**里做（理由同时间窗），横屏下也能贴到任意物理边。
/// ★ v0.9.95：恢复「吸附边栏」半隐藏 —— 贴边时按 _dockHide 露出一半，且**不再夹回整颗入屏**。
- (void)cacPositionDock {
    if (!_dockIcon) return;
    if (_dockDragging) return;      // ★ v0.9.63：拖动中绝不重定位（否则每秒被 update 拽回边上）
    CGRect scr = CACFloatScreenRect(_win);
    if (scr.size.width < 1.0 || scr.size.height < 1.0) scr = _win.bounds;
    if (scr.size.width < 1.0 || scr.size.height < 1.0) return;

    CGSize ib = _dockIcon.bounds.size;
    CGFloat hw = ib.width / 2.0, hh = ib.height / 2.0;
    CGRect pscr = CACPhysScreenRect(_rotAngle, scr.size);

    CGPoint phys;
    if (CACDockIsEdge(_dockPos)) {
        // ★ v0.9.95：恢复原有「吸附边栏」—— 贴边时按 _dockHide 半隐藏（默认 0.5，露一半）。
        phys = CACDockCenter(CACDockPhysicalPos((CACDockPos)_dockPos, _rotAngle),
                             _dockFrac, ib, pscr, _dockHide, NO);
        // ★ 这里**绝不能**再夹「整颗留在屏内」：那正好会把该露出去的那一半拽回来，
        //   于是「半隐藏在边栏」就退化成「整颗贴在边内侧」—— 正是上一版丢掉的效果。
    } else {
        CGFloat fx = (_dockFreeX >= 0.0) ? _dockFreeX : 0.5;
        CGFloat fy = (_dockFreeY >= 0.0) ? _dockFreeY : 0.5;
        phys = CGPointMake(pscr.origin.x + fx * pscr.size.width,
                          pscr.origin.y + fy * pscr.size.height);
        if (phys.x < pscr.origin.x + hw) phys.x = pscr.origin.x + hw;
        if (phys.x > CGRectGetMaxX(pscr) - hw) phys.x = CGRectGetMaxX(pscr) - hw;
        if (phys.y < pscr.origin.y + hh) phys.y = pscr.origin.y + hh;
        if (phys.y > CGRectGetMaxY(pscr) - hh) phys.y = CGRectGetMaxY(pscr) - hh;
    }
    _dockIcon.center = CACWinFromPhysPoint(phys, _rotAngle, scr.size);
    _dockIcon.transform = [self cacDockTransform:1.0];
    [self cacUpdateDockLabel];
}

#pragma mark - ★ v0.9.63：停靠小图标拖动（松手吸附最近的边）

- (void)cacDockPan:(UIPanGestureRecognizer *)g {
    @try {
        if (!_dockIcon) return;
        UIView *host = _dockIcon.superview;
        if (!host) return;
        CGRect scr = CACFloatScreenRect(_win);
        if (scr.size.width < 1.0 || scr.size.height < 1.0) scr = host.bounds;
        if (scr.size.width < 1.0 || scr.size.height < 1.0) return;

        CGSize ib = _dockIcon.bounds.size;
        CGFloat hw = ib.width / 2.0, hh = ib.height / 2.0;
        CGRect pscr = CACPhysScreenRect(_rotAngle, scr.size);

        if (g.state == UIGestureRecognizerStateBegan) {
            _dockDragging = YES;
            if (_dockIcon.layer.animationKeys.count) [_dockIcon.layer removeAllAnimations];
            [self cacUpdateDockLabel];      // _dockDragging 已置位 → 立刻变回「整颗可见」的标签布局
            [UIView animateWithDuration:0.12 animations:^{
                self->_dockIcon.transform = [self cacDockTransform:1.10];
            }];
        }

        // 增量式；★ v0.9.94：位移先旋到物理屏坐标系再移动 / 夹边界
        CGPoint t = [g translationInView:host];
        [g setTranslation:CGPointZero inView:host];
        CGFloat c = cos(-_rotAngle), s = sin(-_rotAngle);
        CGPoint tp = CGPointMake(t.x * c - t.y * s, t.x * s + t.y * c);
        CGPoint phys = CACPhysFromWinPoint(_dockIcon.center, _rotAngle, scr.size);
        phys.x += tp.x; phys.y += tp.y;
        // ★ v0.9.95：拖动时允许图标像贴边那样**挂出去半个身位**（kx/ky 按 _dockHide 收窄）。
        //   否则从「半隐藏在边栏」的状态一按下，第一帧就被夹回整颗入屏，会看到一下弹跳。
        //   hide=0.5 时 kx/ky 恰好为 0 → 中心可以压到屏幕边上，正好露一半。
        CGFloat kx = hw * (1.0 - 2.0 * _dockHide); if (kx < 0.0) kx = 0.0;
        CGFloat ky = hh * (1.0 - 2.0 * _dockHide); if (ky < 0.0) ky = 0.0;
        if (phys.x < pscr.origin.x + kx) phys.x = pscr.origin.x + kx;
        if (phys.x > CGRectGetMaxX(pscr) - kx) phys.x = CGRectGetMaxX(pscr) - kx;
        if (phys.y < pscr.origin.y + ky) phys.y = pscr.origin.y + ky;
        if (phys.y > CGRectGetMaxY(pscr) - ky) phys.y = CGRectGetMaxY(pscr) - ky;
        _dockIcon.center = CACWinFromPhysPoint(phys, _rotAngle, scr.size);

        if (g.state == UIGestureRecognizerStateEnded ||
            g.state == UIGestureRecognizerStateCancelled ||
            g.state == UIGestureRecognizerStateFailed) {
            _dockDragging = NO;
            [self cacSnapDockFromCenter:_dockIcon.center hostSize:scr.size];
        }
    } @catch (NSException *e) {}
}

/// 松手后就近吸附到 上 / 下 / 左 / 右 边，并把「沿边比例」写进偏好
/// （下次进设置 / 重启仍在原位）。四条边都算 —— v0.9.92 补上「下边」。
- (void)cacSnapDockFromCenter:(CGPoint)c hostSize:(CGSize)hs {
    @try {
        if (!_dockIcon) return;
        CGRect scr = CACFloatScreenRect(_win);
        if (scr.size.width < 1.0 || scr.size.height < 1.0) scr = CGRectMake(0, 0, hs.width, hs.height);
        if (scr.size.width < 1.0 || scr.size.height < 1.0) return;

        CGRect pscr = CACPhysScreenRect(_rotAngle, scr.size);
        CGPoint phys = CACPhysFromWinPoint(c, _rotAngle, scr.size);
        CGFloat dist = 0.0, frac = 0.5;
        CACDockPos phy = CACDockNearestEdge(phys, pscr, &dist, &frac);

        // 吸附阈值：屏幕短边的 1/6，夹在 48~96 之间（理由同时间窗）
        CGFloat thresh = MIN(pscr.size.width, pscr.size.height) / 6.0;
        if (thresh < 48.0) thresh = 48.0;
        if (thresh > 96.0) thresh = 96.0;

        // ★ 自由模式：贴边只做「视觉吸附」，不改模式（理由见时间窗同处注释）
        if (!CACDockIsEdge(_dockPos)) {
            CGPoint dst = phys;
            if (dist <= thresh) dst = CACDockCenter(phy, frac, _dockIcon.bounds.size, pscr, 0.0, NO);
            _dockFreeX = (dst.x - pscr.origin.x) / MAX(1.0, pscr.size.width);
            _dockFreeY = (dst.y - pscr.origin.y) / MAX(1.0, pscr.size.height);
            [self cacWritePref:@(_dockFreeX) forKey:@"weatherDockFreeX"];
            [self cacWritePref:@(_dockFreeY) forKey:@"weatherDockFreeY"];
            [UIView animateWithDuration:0.20 delay:0.0 options:UIViewAnimationOptionCurveEaseOut
                             animations:^{
                self->_dockIcon.center = CACWinFromPhysPoint(dst, self->_rotAngle, scr.size);
                self->_dockIcon.transform = [self cacDockTransform:1.0];
            } completion:^(BOOL fin){ [self cacUpdateDockLabel]; }];
            [self cacAlways:@"[dock] 自由吸附 dist=%.0f free=%.3f,%.3f", dist, _dockFreeX, _dockFreeY];
            return;
        }

        if (dist <= thresh) {                       // 拖到边上 → 吸附并记住这条边
            _dockPos = CACDockLogicalPos(phy, _rotAngle);
            if (frac < 0.06) frac = 0.06;
            if (frac > 0.94) frac = 0.94;
            _dockFrac = frac;

            CGPoint dst = CACWinFromPhysPoint(
                CACDockCenter(CACDockPhysicalPos((CACDockPos)_dockPos, _rotAngle),
                              _dockFrac, _dockIcon.bounds.size, pscr,
                              _dockHide, NO),
                _rotAngle, scr.size);
            [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut
                             animations:^{
                self->_dockIcon.center = dst;
                self->_dockIcon.transform = [self cacDockTransform:1.0];
            } completion:^(BOOL fin){ [self cacUpdateDockLabel]; }];

            [self cacWritePref:@(_dockPos)  forKey:@"weatherDockPos"];
            [self cacWritePref:@(_dockFrac) forKey:@"weatherDockFrac"];
            [self cacDbg:@"dock snap pos=%ld frac=%.3f hide=%.2f dist=%.0f", (long)_dockPos, _dockFrac, _dockHide, dist];
        } else {                                     // 钉死在某条边：拖离了边就弹回去
            CGPoint dst = CACWinFromPhysPoint(
                CACDockCenter(CACDockPhysicalPos((CACDockPos)_dockPos, _rotAngle),
                              _dockFrac, _dockIcon.bounds.size, pscr,
                              _dockHide, NO),
                _rotAngle, scr.size);
            [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut
                             animations:^{
                self->_dockIcon.center = dst;
                self->_dockIcon.transform = [self cacDockTransform:1.0];
            } completion:^(BOOL fin){ [self cacUpdateDockLabel]; }];
        }
    } @catch (NSException *e) {}
}

#pragma mark - 定位（九宫格 + 边距 + 拖动覆盖）

- (void)cacPositionInHost:(UIView *)host {
    // ★ v0.9.38：手指按住期间绝不重定位（理由见 ivar 处注释）
    if (_dragging) return;
    if (!host) return;
    // ★ v0.9.96：用「屏幕矩形」而不是宿主 bounds —— 窗口为了收全触摸会铺成
    //   812×812 的正方形，直接拿它当边界会把默认位置算到屏幕右侧以外（看不见）。
    CGSize hs = CACFloatScreenRect(_win).size;
    if (hs.width < 1 || hs.height < 1) hs = host.bounds.size;
    if (hs.width < 1 || hs.height < 1) return;
    // ★ v0.9.58：整体缩放走的是 transform ⇒ `_box.bounds` **不会变**，
    //   而屏幕上看到的尺寸是 bounds × _scale。夹边界 / 九宫格边距都必须按**视觉**尺寸算，
    //   否则放大后的卡片会被允许贴到屏幕外（边上留白也算少）。
    CGFloat sc = (_scale > 0.01) ? _scale : 1.0;
    CGFloat w = _box.bounds.size.width * sc, h = _box.bounds.size.height * sc;
    // ★ v0.9.39：旋转 90° 后**视觉**宽高互换 —— 夹边界必须按视觉尺寸算，否则会露出屏幕外
    if (fabs(_rotAngle) > 0.01) { CGFloat t = w; w = h; h = t; }

    CGPoint c;
    if (_hasSaved) {
        c = CGPointMake(_savedCenter.x * hs.width, _savedCenter.y * hs.height);
    } else {
        CGFloat cx;
        switch (_posH) {
            case 0:  cx = _marginX + w / 2.0; break;
            case 1:  cx = hs.width / 2.0;      break;
            default: cx = hs.width - _marginX - w / 2.0; break;
        }
        CGFloat cy;
        switch (_posV) {
            case 0:  cy = _marginY + h / 2.0;             break;
            case 1:  cy = hs.height / 2.0;                break;
            default: cy = hs.height - _marginY - h / 2.0; break;
        }
        c = CGPointMake(cx, cy);
    }

    // ★ 微调：叠加在九宫格 / 拖动记忆之上（向左负、向右正；向上负、向下正）
    c.x += _leftRight;
    c.y += _upDown;

    CGFloat hw = w / 2.0, hh = h / 2.0;
    if (c.x < hw) c.x = hw;
    if (c.x > hs.width  - hw) c.x = hs.width  - hw;
    if (c.y < hh + 20) c.y = hh + 20;
    if (c.y > hs.height - hh) c.y = hs.height - hh;
    _box.center = c;
}

#pragma mark - 刷新

- (void)update {
    @try {
        // ★ v0.9.75：预览图只为设置页服务，和「天气开关」无关 ——
        //   用户完全可能先到设置里挑模板、再打开天气。所以放在最前面生成。
        if (CACSharedProcessIsSpringBoard()) [self cacWriteTemplateThumbsIfNeeded];
        if (!_on) { [self teardown]; return; }
        // ★ 天气图层只属于桌面进程（SpringBoard）。其它被注入进程（各 App / 设置）一律不建窗口，
        //   从根本上杜绝「SpringBoard 天气窗 + 前台 App 天气窗」叠在一起的重复图层，
        //   这也是「天气只在桌面显示」的硬性保证（与是否关掉「仅在主屏幕显示」无关）。
        if (!CACSharedProcessIsSpringBoard()) { [self teardown]; return; }
        [self cacBuildIfNeeded];
        if (!_box || !_label) return;
        // ★ v0.9.41：三击关闭后保持隐藏（respring 或总开关关一下再开即恢复）
        if (_closedByTap) {
            _box.hidden = YES; if (_win) _win.hidden = YES;
            [self cacDbg:@"hidden: closedByTap=1"];
            return;
        }
        [self cacDbg:@"update on=%d win=%p box=%p label=%p SB=%d city=%@ gps=%.4f,%.4f",
            _on, _win, _box, _label, CACSharedProcessIsSpringBoard(), _city, _gpsLat, _gpsLon];

        // 阴影（两种模式共用）
        _label.layer.shadowColor   = [UIColor blackColor].CGColor;
        _label.layer.shadowRadius  = 1.0;
        _label.layer.shadowOpacity = 0.9;
        _label.layer.shadowOffset  = CGSizeZero;
        _label.layer.masksToBounds = NO;

        // 调试边框
        if (_debugBorder) {
            _box.layer.borderWidth = 1.0;
            _box.layer.borderColor = [UIColor redColor].CGColor;
        } else {
            _box.layer.borderWidth = 0.0;
            _box.layer.borderColor = nil;
        }

        // 文本 + 背景 + 尺寸（DSL / 默认两模式）
        [self cacApplyText];

        // ★ v0.9.90：窗口尺寸 + 根视图尺寸每拍对齐（否则横竖屏切换后只剩半屏能拖）
        CACFloatFitWindow(_win);

        // ★ v0.9.39：横屏显示模式 —— 让内容相对**用户身体**保持正立。
        // ★ v0.9.90：补偿角只看设备物理方向（详见 CACFloatingShared.h 的注释），
        //   并且扣掉「宿主窗口自己已经横过来」的那一次，避免双重旋转。
        @try {
            CGFloat rot = 0.0;
            // ★ v0.9.96：坐标空间已经横过来（横屏全屏 App）时不再补角，理由同时间窗。
            if (_landscape && !CACFloatSpaceIsLandscape(_win)) rot = CACFloatOverlayAngleForWindow(_win);
            _rotAngle = rot;
            // ★ v0.9.58：整体缩放与横屏旋转叠在同一个 transform 上。
            //   均匀缩放与旋转可交换，顺序无关；_scale==1.0 时退化成纯旋转（与旧版一致）。
            //   圆角 / 内边距 / 图标 / 背景会一起放大 —— 这才是「整体缩放」的语义。
            CGAffineTransform tr = CGAffineTransformMakeRotation(_rotAngle);
            if (fabs(_scale - 1.0) > 0.001)
                tr = CGAffineTransformConcat(tr, CGAffineTransformMakeScale(_scale, _scale));
            _box.transform = tr;
        } @catch (NSException *e) {}

        [self cacMaybeFetch];

        // 锁屏隐藏
        BOOL locked = NO;
        @try { locked = (_hideOnLock && CACWeatherLockScreenVisible()); } @catch (NSException *e) {}

        // ★ 「仅在桌面显示」：判据是「**前台有没有 App**」（见 CACFloatingShared.h）。
        //   老写法 `!CACSharedProcessIsSpringBoard()` 判的是「本进程是不是 App」——
        //   而天气窗 v0.9.37 起只跑在 SpringBoard，这个条件恒为假 ⇒ 开关形同虚设。
        BOOL inApp = NO;
        @try { inApp = (_hideInApp && CACFloatAppIsFrontmost()); } @catch (NSException *e) {}
        if (locked || inApp) {
            [self cacDbg:@"hidden: locked=%d inApp=%d hideOnLock=%d hideInApp=%d front=%@",
                locked, inApp, _hideOnLock, _hideInApp, CACFloatFrontDiag()];
            _box.hidden = YES; if (_dockIcon) _dockIcon.hidden = YES; if (_win) _win.hidden = YES; return;
        }

        // ★ v0.9.62：停靠态 —— 卡片收起，只留边上的小图标（点它展开回卡片）
        if (_docked) {
            if (!_dockIcon) {
                // ★ v0.9.81：落盘的停靠态还在，但这一拍图标还没建出来。
                //   以前会直接 `_box.hidden = YES` 然后 return —— 天气整块消失、又没有小图标，
                //   看起来就是「天气不见了」。这里退回展开态，等图标建好再说。
                _docked = NO;
            } else {
                _box.hidden = YES;
                if (_win) _win.hidden = NO;
                _dockIcon.hidden = NO;
                [self cacUpdateDockLabel];
                [self cacPositionDock];
                return;
            }
        }

        _box.hidden = NO;
        UIView *host = _box.superview;
        [self cacPositionInHost:host];

        // ★ v0.9.81：第一次真正显示 → 直接收成**左侧**小图标。
        //   只做一次（`weatherDockSeen` 落盘）：用户点开小图标之后完全按他自己的操作走，
        //   不会每秒把卡片收回去（那会变成「点不开」）。
        if (!_dockSeen) {
            _dockSeen    = YES;
            _dockEnabled = YES;
            [self cacWritePref:@YES forKey:@"weatherDockSeen"];
            if (![CACPrefs hasKey:@"weatherDockEnabled"])
                [self cacWritePref:@YES forKey:@"weatherDockEnabled"];
            if (![CACPrefs hasKey:@"weatherDockPos"]) {
                _dockPos = 1;              // 左
                [self cacWritePref:@(1) forKey:@"weatherDockPos"];
            }
            [self cacDock];
            return;
        }
        [self cacDbg:@"shown box=(%.0f,%.0f) host=(%.0fx%.0f) data=%@",
            _box.center.x, _box.center.y, host.bounds.size.width, host.bounds.size.height,
            _data ? _data.city : @"(none)"];
    } @catch (NSException *e) {}
}

#pragma mark - 取数（open-meteo，免密钥，跨进程缓存，内部节流）

- (void)cacMaybeFetch {
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];

    // ── ★ v0.9.57：取数卡死自愈 ──────────────────────────────────────
    //   _fetching 是本法开头那道总闸。只要有任何一条网络回调**没回来**
    //   （进程被挂起 / 系统掐断连接 / 服务端不响应 / weak self 变 nil 提前 return），
    //   它就永远是 YES —— 于是**之后永远不再取数**，悬浮窗定格在「天气加载中…」。
    //   这是「自动获取还是容易失败、一直显示天气加载中」的真身（第一个）。
    //   这里给整轮取数一个硬上限：超过 25 秒一律强制复位并标失败，
    //   下一拍就能重新发起（配合 90 秒限速闸，不会变成死循环打网络）。
    if (_fetching && _fetchStartTs > 0 && (now - _fetchStartTs) > 25.0) {
        [self cacAlways:@"[fetch] 超过 25 秒未回调 → 强制复位（避免永久卡在『加载中』）"];
        _fetching    = NO;
        _fetchFailed = YES;
        _fetchErr    = @"网络超时，稍后自动重试";
    }
    if (_fetching) return;
    NSString *city = (_city.length ? _city : @"北京");
    NSInteger refresh = _refreshMin; if (refresh < 1) refresh = 1;

    // ── 位置身份判定（★ v0.9.56 重构的核心）────────────────────────────
    //   两种来源二选一，**不再靠「城市名是否相等」这种脆弱判据**：
    //     · 自动定位（_locMode==0）：用 GPS/IP 坐标。只要坐标还在、还是这一对，就一直有效；
    //     · 手动城市（_locMode==1）：用城市名地理编码。名字一变就必须重新解析。
    //   ★ 老代码的坑：从不清理 _cachedLat —— 用户把城市从「北京」改成「上海」后，
    //     地理编码链路第一句 `if (_cachedLat > 0) { then(); }` 直接短路，
    //     拿**北京的坐标**去取数、还显示成北京 —— 这就是「定位一直不对」的真身。
    //   ★ 另外还要求「城市名没被手动改过」：GPS/IP 写坐标时会同时把 weatherCity 与
    //     weatherGpsCity 写成**同一个名字**；之后用户若在「城市」输入框里直接改掉 weatherCity，
    //     两者就不再一致 —— 那说明用户要手动指定城市，自动定位必须让位。
    //     （这条兜住了「城市输入框改完却不生效」：那条路不会经过设置里的按钮，改不到 weatherLocMode。）
    BOOL gpsOverridden = (_gpsCity.length > 0) && ![_city isEqualToString:_gpsCity];
    BOOL autoLoc = (_locMode == 0) && (_gpsLat > 0.000001) && (_gpsLon > 0.000001)
                   && !gpsOverridden;

    // ── ★ v0.9.57：自动定位的 IP 兜底（异步补一次，**不阻塞本轮**）────────
    //   真身份：用户选的是「自动定位」，但 GPS 坐标从来就没拿到过（_gpsLat == 0）。
    //   老代码在这种情况下一声不吭地退化成「拿手动城市名（默认北京）取天气」——
    //   用户看到的就是「自动获取还是容易失败」：其实定位压根没发生，
    //   画的是默认城市，城市名再查不到就一直加载中。
    //   现在 tweak 自己在后台补一次 IP 定位（不必用户再去设置里点按钮），
    //   拿到城市/坐标后写回偏好并触发一次刷新。
    //   ★ 刻意**不 return**：本轮仍按现有城市名取一遍数，保证有天气可看、不白屏；
    //     等 IP 结果回来再覆盖成真实位置（下一拍就生效）。
    //   ★ v0.9.168：**闸门改成只认 locMode**，不再用「城市是不是空/北京」判断。
    //     真机 bug：用户开了「自动定位」，但 weatherCity 还留着上次的「南京」，
    //     gpsLat=0、gpsCity 空 → cityIsPlaceholder=0 且 cityIsFromLoc=0
    //     → IP 兜底**永远不触发**，而 GPS 又因为 SpringBoard 没有定位 TCC 授权拿不到坐标
    //     （TCC 库里 SpringBoard 只有 Pasteboard，没有 Location）→ 城市永远停在旧值，
    //     表现正是「本地天气不生效」。
    //     locMode 本身是可信的：设置里选城市 / 手输城市都走 cacSetManualCity:，
    //     那条路会把 locMode 写成 1 并清掉坐标（v0.9.56）。所以 locMode==0 就是「要自动定位」。
    //     仍保留 !gpsOverridden：万一城市名与上次定位结果不一致，说明用户手动指定过，让位。
    BOOL cityIsPlaceholder = (_city.length == 0) || [_city isEqualToString:@"北京"];
    BOOL cityIsFromLoc    = (_gpsCity.length > 0) && [_city isEqualToString:_gpsCity];
    (void)cityIsPlaceholder; (void)cityIsFromLoc;   // 留作日志排查，不再参与判定
    if (_locMode == 0 && !(_gpsLat > 0.000001) && !_ipLocating
        && !gpsOverridden
        && (now - _lastIpTryTs) > 120.0) {
        _lastIpTryTs = now;
        [self cacAlways:@"[iploc] 触发（locMode=0 gpsLat=0 city=%@ gpsCity=%@）", _city, _gpsCity];
        [self cacIpLocate];
    }
    BOOL locValid;
    if (autoLoc) {
        locValid = (_cachedLat > 0 && _cachedLon > 0) && _locFromGPS
                   && fabs(_cachedLat - _gpsLat) < 0.00001
                   && fabs(_cachedLon - _gpsLon) < 0.00001;
    } else {
        locValid = (_cachedLat > 0 && _cachedLon > 0) && !_locFromGPS
                   && _geoCity.length > 0 && [_geoCity isEqualToString:city];
    }
    if (!locValid) {                       // 坐标不属于「当前该用的位置」→ 立刻作废
        _cachedLat = 0; _cachedLon = 0;
        _cachedCity = nil; _district = nil; _geoCity = nil; _locFromGPS = NO;
        // ★ v0.9.56：旧位置的数据也一起丢掉 —— 否则换城市后、新数据回来前，
        //   悬浮窗会短暂画着**上一个城市**的天气（看着就像「改了没生效」）。
        _data = nil;
    }

    BOOL srcMatch = (_data && _data.src == (NSInteger)(_caiyunOn ? 1 : 0));
    BOOL ageOK    = (_data && fabs(now - _data.ts) < (NSTimeInterval)refresh * 60.0);
    if (locValid && ageOK && srcMatch) return;     // 位置对 + 数据新 + 源一致 → 什么都不用做

    // ── 限速闸（★ 取代 v0.9.55 的「解析失败就永久上锁」）───────────────
    //   旧做法第一次没查到坐标就把这个城市永久锁死、网络恢复也不重试 ——
    //   用户看到的就是「天气一直加载中」。现在失败后 90 秒再试：自愈，且不会每秒打网络。
    NSTimeInterval gap = (locValid && srcMatch) ? (NSTimeInterval)refresh * 60.0 : 90.0;
    if (_lastTryTs > 0 && (now - _lastTryTs) < gap) return;
    _lastTryTs    = now;
    _fetchStartTs = now;   // ★ v0.9.57：本轮取数起始时间（卡死自愈用，见方法开头）
    _caiyunFellBack = NO;

    // ── 自动定位：坐标本来就绪，直接用（整条地理编码链路都跳过）────────
    if (autoLoc) {
        // ★ v0.9.57：老代码这条分支**忘了把 _fetching 置 YES** → 取数途中悬浮窗
        //   既不显示「加载中」，也挡不住并发重复请求。补上。
        _fetching   = YES;
        _cachedLat  = _gpsLat;
        _cachedLon  = _gpsLon;
        _locFromGPS = YES;
        _geoCity    = city;
        _cachedCity = (_gpsCity.length ? _gpsCity : city);
        [self cacAlways:@"[loc] 自动定位 (%.4f,%.4f) 显示名=%@", _gpsLat, _gpsLon, _cachedCity];
        [self cacFetchNow];
        return;
    }

    _fetching = YES;
    __weak typeof(self) w = self;
    if (!locValid) [self cacGeocode:city then:^{ [w cacFetchNow]; }];
    else           [w cacFetchNow];
}
#pragma mark - 地理编码（★ v0.9.56：坐标即真理，三级兜底）
//
//  ★ v0.9.56 重构要点：
//    · 「位置身份」判定集中在上面的 cacMaybeFetch（坐标属不属于当前该用的位置），
//      换城市 / 换定位方式时**立刻作废旧坐标**，不再拿上一个城市的坐标去取数；
//    · 拿到的坐标会随天气一起写进跨进程缓存文件（含 fromgps 标记），下次直接复用，
//      省掉整条地理编码链路 —— 那正是「小城市取不到天气」卡住的那一步；
//    · 失败不再永久上锁，由 90 秒限速闸兜住，恢复网络后自愈。
//
//  为什么必须改：open-meteo 的 geocoding **查不到国内小城市/县城**。
//  实测（2026-10）：蕲春 / 苍南 / 仙游 / 鹿邑 全部返回空（只有 generationtime_ms），
//  只有温岭这种能查到。查不到坐标 → 根本没走到取天气那一步 → 用户看到的就是
//  「小城市取不到天气」「换成彩云 API 也还是取不到」（彩云只负责天气，坐标还是它给的）。
//  现在改成三级兜底，前两级都不用密钥：
//    ① 彩云地名搜索 /v2/place —— 实测小城市全覆盖，且**不校验 token**；
//    ② open-meteo geocoding —— 原逻辑，国际/大城市仍然好用；
//    ③ Apple CLGeocoder —— 系统自带，国内覆盖好，最后兜底。

/// 去掉行政区后缀（市/县/区/省…）。
/// 彩云地名搜索**认不出带后缀的写法**（实测「温岭市」→ 空、「温岭」→ 命中），
/// 而用户手动输入几乎都会带「市/县」，所以第一轮失败后要拿去掉后缀的再查一次。
/// 削完至少留 2 个字（「郏县」削完只剩「郏」→ 太短，不削）。
static NSString *CACGeoStripSuffix(NSString *s) {
    NSString *t = [s stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length == 0) return t;
    NSArray<NSString *> *suf = @[@"特别行政区", @"自治区", @"自治县", @"自治州",
                                 @"地区", @"省", @"市", @"县", @"区", @"州", @"盟", @"旗"];
    for (NSString *x in suf) {
        if ([t hasSuffix:x] && (t.length - x.length) >= 2)
            return [t substringToIndex:t.length - x.length];
    }
    return t;
}

/// 从彩云 formatted_address（如「中国 湖北省 黄冈市 蕲春」）拆出 (城市, 区县)。
/// 末段 = 地名本身；倒数第二段 = 上级市/州（用来填「显示区县名称」）。
static void CACGeoFromAddress(NSString *addr, NSString **outCity, NSString **outDistrict) {
    if (outCity)     *outCity = nil;
    if (outDistrict) *outDistrict = nil;
    if (![addr isKindOfClass:[NSString class]] || addr.length == 0) return;
    NSMutableArray<NSString *> *ps = [NSMutableArray array];
    for (NSString *p in [addr componentsSeparatedByString:@" "]) {
        NSString *q = [p stringByTrimmingCharactersInSet:
                          [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (q.length) [ps addObject:q];
    }
    if (ps.count == 0) return;
    if (outCity) *outCity = ps.lastObject;
    if (outDistrict && ps.count >= 2) {
        NSString *d = ps[ps.count - 2];
        if (![d isEqualToString:@"中国"] && ![d isEqualToString:ps.lastObject])
            *outDistrict = d;
    }
}

// ★ v0.9.57：地理编码从「三级串行」改成「三路并发竞速」。
//
//  老链路 cacGeoChain（本轮已删除）是**串行**的：
//      彩云原样(12s 超时) → 彩云去后缀(12s) → open-meteo(15s) → Apple CLGeocoder
//  一级一级排队等，最坏能把用户晾 40~50 秒；而这期间 _fetching 一直是 YES，
//  悬浮窗全程只显示「天气加载中…」——「自动获取容易失败 + 一直加载中」就是这么来的。
//
//  这三路其实互不依赖，**同时问、谁先给出坐标就用谁**即可：
//    · 彩云地名搜索 /v2/place —— 国内小城市覆盖最好、不校验 token；
//    · Apple CLGeocoder     —— 系统级、国内覆盖好、通常 1~2 秒就回；
//    · open-meteo geocoding —— 国际 / 大城市好用。
//  最坏耗时从 ~45 秒压到 ~5 秒（单级超时也一并缩到 5 秒）。
//  再叠一道 10 秒硬超时：不管哪一路不回调，都保证收口，绝不再挂死。
- (void)cacGeocode:(NSString *)city then:(void (^)(void))then {
    if (_cachedLat > 0 && _cachedLon > 0) { if (then) then(); return; }

    __block BOOL settled = NO;
    __block NSInteger pending = 3;      // 彩云链（两步算一路）/ Apple / open-meteo
    __weak typeof(self) w = self;

    // 收口：只允许成功一次（多路同时命中时，后来者直接忽略）
    void (^settle)(void) = ^{
        @synchronized (@"cacGeoRace") {
            if (settled) return;
            settled = YES;
        }
        CACWeather *s = w; if (!s) return;
        if (then) then();
    };

    // 单路完成：拿到坐标立刻收口；没拿到就计数减一，三路都跑完仍没坐标才收口
    // （收口后的 then 会走 cacFetchNow，那里会按「坐标为空」判失败并给出原因）
    void (^oneDone)(void) = ^{
        CACWeather *s = w; if (!s) return;
        if (s->_cachedLat > 0 && s->_cachedLon > 0) { settle(); return; }
        BOOL empty = NO;
        @synchronized (@"cacGeoRace") {
            pending--;
            empty = (pending <= 0);
        }
        if (empty) settle();
    };

    // ① 彩云地名搜索：先按原样问，没命中再拿「去掉行政后缀」的名字问一次（同属一路）
    [self cacGeoCaiyun:city then:^{
        CACWeather *s = w; if (!s) return;
        BOOL did = NO;
        @synchronized (@"cacGeoRace") { did = settled; }
        if (did) return;
        if (s->_cachedLat > 0 && s->_cachedLon > 0) { settle(); return; }
        NSString *st = CACGeoStripSuffix(city);
        if (st.length == 0 || [st isEqualToString:city]) { oneDone(); return; }
        [s cacAlways:@"[geo] 彩云未命中 → 去后缀重试：%@ → %@", city, st];
        [s cacGeoCaiyun:st then:oneDone];
    }];
    // ② Apple CLGeocoder：与彩云同时发（系统级，通常最快）
    [self cacGeoApple:city then:oneDone];
    // ③ open-meteo geocoding：也同时发
    [self cacGeoOpenMeteo:city then:oneDone];

    // ④ 硬超时（10 秒）：三路都不回调（例如 CLGeocoder 无响应）也必须收口。
    //    否则 _fetching 会一直挂住 —— 那正是「一直加载中」的成因。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        BOOL did = NO;
        @synchronized (@"cacGeoRace") { did = settled; }
        if (did) return;
        CACWeather *s = w; if (!s) return;
        [s cacAlways:@"[geo] 10 秒硬超时收口（坐标%@）",
            (s->_cachedLat > 0 ? @"已拿到" : @"仍为空，本轮判失败")];
        settle();
    });
}

/// ① 彩云地名搜索（免密钥、不校验 token，国内市县覆盖最好）
- (void)cacGeoCaiyun:(NSString *)q0 then:(void (^)(void))next {
    NSString *q = [q0 stringByAddingPercentEncodingWithAllowedCharacters:
                       [NSCharacterSet URLQueryAllowedCharacterSet]];
    if (q.length == 0) { if (next) next(); return; }
    NSString *tok = [self cacCaiyunToken];
    NSString *u = [NSString stringWithFormat:@"%@?query=%@&token=%@",
                   kCACCaiyunPlaceAPI, q, (tok ?: @"")];
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:u]
                                        cachePolicy:NSURLRequestReloadIgnoringCacheData
                                    timeoutInterval:5];
    __weak typeof(self) w = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        CACWeather *strong = w;
        if (!strong) return;
        @try {
            if (d.length) {
                id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
                id p0 = CACWeatherArrObj([j objectForKey:@"places"], 0);
                if (p0) {
                    id loc = CACWeatherPath(p0, @"location");
                    double lat = CACWeatherDblDef(loc, @"lat", 0);
                    double lng = CACWeatherDblDef(loc, @"lng", 0);
                    @synchronized (strong) {
                        if (lat != 0 && lng != 0 && !(strong->_cachedLat != 0 && strong->_cachedLon != 0)) {
                        strong->_cachedLat = lat;
                        strong->_cachedLon = lng;
                        NSString *nm = nil, *dt = nil;
                        CACGeoFromAddress(CACWeatherStr(p0, @"formatted_address"), &nm, &dt);
                        strong->_cachedCity = (nm.length ? nm : q0);
                        strong->_geoCity    = q0;          // ★ 记住“为哪个输入名解析的”
                        strong->_locFromGPS = NO;          // ★ v0.9.56：坐标来自城市名解析
                        if (dt.length) strong->_district = dt;
                        [strong cacAlways:@"[geo] 彩云命中 %@ → %@ (%.4f,%.4f)",
                            q0, strong->_cachedCity, lat, lng];
                        }
                    }
                }
            }
        } @catch (NSException *ex) {}
        if (next) next();
    }];
    [task resume];
}

/// ② open-meteo 地理编码（原逻辑；国际 / 大城市 OK，国内小城市常查不到）
- (void)cacGeoOpenMeteo:(NSString *)city then:(void (^)(void))next {
    NSString *q = [city stringByAddingPercentEncodingWithAllowedCharacters:
                       [NSCharacterSet URLQueryAllowedCharacterSet]];
    if (q.length == 0) { if (next) next(); return; }
    NSString *u = [NSString stringWithFormat:
        @"https://geocoding-api.open-meteo.com/v1/search?name=%@&count=1&language=zh&format=json", q];
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:u]
                                         cachePolicy:NSURLRequestReloadIgnoringCacheData
                                     timeoutInterval:5];
    __weak typeof(self) w = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        CACWeather *strong = w;
        if (!strong) return;
        @try {
            if (d.length) {
                id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
                NSArray *res = [j valueForKeyPath:@"results"];
                if (res.count) {
                    id o = res[0];
                    double lat = [[o valueForKey:@"latitude"] doubleValue];
                    double lon = [[o valueForKey:@"longitude"] doubleValue];
                    NSString *nm = [o valueForKey:@"name"];
                    NSString *a1 = [o valueForKey:@"admin1"];
                    NSString *a2 = [o valueForKey:@"admin2"];
                    @synchronized (strong) {
                        if (lat != 0 && lon != 0 && !(strong->_cachedLat != 0 && strong->_cachedLon != 0)) {
                        strong->_cachedLat  = lat;
                        strong->_cachedLon  = lon;
                        strong->_cachedCity = (nm.length ? nm : city);
                        strong->_geoCity    = city;        // ★
                        strong->_locFromGPS = NO;          // ★ v0.9.56：坐标来自城市名解析
                        // 区县：优先 admin2（不同于城市名），否则 admin1（不同于城市名）
                        NSMutableString *dd = [NSMutableString string];
                        if ([a2 isKindOfClass:[NSString class]] && a2.length && ![a2 isEqualToString:nm])
                            [dd appendString:a2];
                        if ([a1 isKindOfClass:[NSString class]] && a1.length &&
                            ![a1 isEqualToString:nm] && ![a1 isEqualToString:a2]) {
                            if (dd.length) [dd appendString:@" "];
                            [dd appendString:a1];
                        }
                        strong->_district = dd;
                        [strong cacAlways:@"[geo] open-meteo 命中 %@ → %@ (%.4f,%.4f)",
                            city, strong->_cachedCity, lat, lon];
                        }
                    }
                }
            }
        } @catch (NSException *ex) {}
        if (next) next();
    }];
    [task resume];
}

/// ③ Apple CLGeocoder（系统自带，国内覆盖好；最后兜底）
- (void)cacGeoApple:(NSString *)city then:(void (^)(void))next {
    __weak typeof(self) w = self;
    @try {
        CLGeocoder *g = [[CLGeocoder alloc] init];
        [g geocodeAddressString:city completionHandler:^(NSArray<CLPlacemark *> *pm, NSError *err) {
            CACWeather *strong = w;
            if (!strong) return;
            @try {
                CLPlacemark *p = pm.firstObject;
                if (p && p.location) {
                    CLLocationCoordinate2D c = p.location.coordinate;
                    @synchronized (strong) {
                        if (c.latitude != 0 && c.longitude != 0 && !(strong->_cachedLat != 0 && strong->_cachedLon != 0)) {
                        strong->_cachedLat  = c.latitude;
                        strong->_cachedLon  = c.longitude;
                        strong->_cachedCity = p.locality ?: (p.administrativeArea ?: city);
                        strong->_geoCity    = city;    // ★
                        strong->_locFromGPS = NO;      // ★ v0.9.56：坐标来自城市名解析
                        NSString *dt = p.subLocality ?: p.administrativeArea;
                        if ([dt isKindOfClass:[NSString class]] && dt.length &&
                            ![dt isEqualToString:strong->_cachedCity])
                            strong->_district = dt;
                        [strong cacAlways:@"[geo] CLGeocoder 命中 %@ → %@ (%.4f,%.4f)",
                            city, strong->_cachedCity, c.latitude, c.longitude];
                        }
                    }
                } else {
                    [strong cacAlways:@"[geo] CLGeocoder 未命中 city=%@ err=%@",
                        city, err ? err.localizedDescription : @"(无)"];
                }
            } @catch (NSException *ex) {}
            if (next) next();
        }];
    } @catch (NSException *e) {
        [self cacAlways:@"[geo] CLGeocoder 抛异常：%@", e];
        if (next) next();
    }
}

#pragma mark - ★ v0.9.57：tweak 侧 IP 定位兜底

//  为什么必须内置在 tweak 里：设置面板那套 IP 定位要用户**手动点按钮**才跑。
//  而用户在设置里选了「自动定位（GPS）」之后，SpringBoard 里的 CLLocationManager
//  经常根本给不出坐标（授权未决 / 定位服务只对 App 可用 / 无 SIM / 系统掐断），
//  _gpsLat 永远是 0 → 「自动定位」实际上从没发生过：老代码会一声不吭地
//  退化成「拿手动城市名（默认北京）取天气」，用户看到的就是
//  「自动获取还是容易失败」——画的是默认城市，城市名再查不到就一直加载中。
//  这里让天气模块**自己**补一次 IP 定位，拿到城市 / 坐标就直接取天气。
//
//  接口与设置面板一致（前几个国内可直连），但只保留 4 个、超时压到 5 秒 ——
//  这是无人值守的兜底链路，不能拖住刷新节奏。

/// 从 IP 接口返回的字典里按候选键取第一个非空字符串
static NSString *CACIpPickStr(NSDictionary *d, NSArray<NSString *> *keys) {
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    for (NSString *k in keys) {
        id v = d[k];
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return (NSString *)v;
    }
    return nil;
}

/// 从 IP 接口返回的字典里按候选键取第一个非零数值
static double CACIpPickDbl(NSDictionary *d, NSArray<NSString *> *keys) {
    if (![d isKindOfClass:[NSDictionary class]]) return 0.0;
    for (NSString *k in keys) {
        id v = d[k];
        if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v doubleValue];
        if ([v isKindOfClass:[NSString class]]) {
            double x = [(NSString *)v doubleValue];
            if (x != 0.0) return x;
        }
    }
    return 0.0;
}

/// 去掉行政后缀（IP 接口常回「深圳市」「广东省」，带后缀去查天气会查不到）
static NSString *CACIpStripSuffix(NSString *s) {
    NSString *t = [s stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length == 0) return t;
    for (NSString *x in @[@"特别行政区", @"自治区", @"省", @"市", @"区", @"县", @"州"]) {
        if ([t hasSuffix:x] && (t.length - x.length) >= 2)
            return [t substringToIndex:t.length - x.length];
    }
    return t;
}

- (void)cacIpLocate {
    if (_ipLocating) return;
    _ipLocating = YES;
    [self cacAlways:@"[iploc] 自动定位兜底：GPS 坐标为空 → 试 IP 定位"];
    NSArray<NSString *> *eps = @[
        @"https://whois.pconline.com.cn/ipJson.jsp?ip=&json=true",   // 国内最准（返回 GBK）
        @"https://realip.cc/",                                        // 国内可直连，带经纬度
        @"https://ipwhois.app/json/?format=json",                      // 带经纬度
        @"https://ipapi.co/json/",                                     // 带经纬度
        @"https://qifu-api.baidubce.com/ip/local/geo/v1/district",      // ★ v0.9.168：国内可达，{data:{prov,city}}
    ];
    [self cacIpTry:eps idx:0];
}

- (void)cacIpTry:(NSArray<NSString *> *)eps idx:(NSUInteger)i {
    if (i >= eps.count) {
        _ipLocating  = NO;
        _fetchFailed = YES;
        _fetchErr    = @"定位失败，请检查网络或手动选城市";
        [self cacAlways:@"[iploc] %lu 个 IP 接口全部失败", (unsigned long)eps.count];
        __weak typeof(self) w = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            CACWeather *s = w; if (s) [s update];
        });
        return;
    }
    NSString *urlStr = eps[i];
    NSURL *u = [NSURL URLWithString:urlStr];
    if (!u) { [self cacIpTry:eps idx:i + 1]; return; }

    NSURLRequest *req = [NSURLRequest requestWithURL:u
                                        cachePolicy:NSURLRequestReloadIgnoringCacheData
                                    timeoutInterval:5];
    __weak typeof(self) w = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        CACWeather *strong = w;
        if (!strong) return;
        // ★ v0.9.168：以前这条分支静默换下一个接口，日志里只剩「4 个接口全部失败」，
        //   根本看不出是网络不通、ATS 拒绝还是解析失败。现在每个接口都留痕。
        if (e || d.length == 0) {
            [strong cacAlways:@"[iploc] %@ 失败 err=%@ len=%lu",
                urlStr, e.localizedDescription ?: @"(no error)", (unsigned long)d.length];
        }
        BOOL ok = NO;
        @try {
            if (d.length) {
                // pconline 返回 GBK，其余是 UTF-8；两种都试
                NSString *raw = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
                if (!raw) raw = [[NSString alloc] initWithData:d encoding:0x80000632];   // GBK
                if (raw.length) {
                    // 有的接口（pconline）会包一层 `if(window.IPCallBack){IPCallBack({...});}`，
                    // 掐出最外层大括号内的 JSON 再解析
                    NSString *js = raw;
                    NSRange ob = [raw rangeOfString:@"{"];
                    NSRange cb = [raw rangeOfString:@"}" options:NSBackwardsSearch];
                    if (ob.location != NSNotFound && cb.location != NSNotFound && cb.location > ob.location)
                        js = [raw substringWithRange:NSMakeRange(ob.location, cb.location - ob.location + 1)];

                    id j = [NSJSONSerialization JSONObjectWithData:
                                [js dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
                    NSDictionary *jd = [j isKindOfClass:[NSDictionary class]] ? (NSDictionary *)j : nil;
                    // ★ v0.9.168：有的接口把字段包在 data 里（百度 qifu：{data:{prov,city,district}}）
                    if ([jd[@"data"] isKindOfClass:[NSDictionary class]]) jd = jd[@"data"];

                    NSString *city = CACIpPickStr(jd, @[@"city", @"city_name", @"cityName",
                                                        @"pro", @"province", @"region"]);
                    double lat = CACIpPickDbl(jd, @[@"latitude", @"lat"]);
                    double lon = CACIpPickDbl(jd, @[@"longitude", @"lon", @"lng"]);
                    BOOL hasCoord = (lat != 0.0 && lon != 0.0);

                    if (city.length || hasCoord) {
                        NSString *nm = CACIpStripSuffix(city.length
                                        ? city
                                        : [NSString stringWithFormat:@"%.3f,%.3f", lat, lon]);
                        strong->_gpsCity = [nm copy];
                        // ★ 必须**同时**更新内存里的 _city：cacMaybeFetch 判「自动定位」时要
                        //   求 `_city == _gpsCity`（不一致就认定用户手动改过城市、自动定位让位）。
                        //   只写 _gpsCity 不改 _city 的话，IP 定位刚成功就被判成「被手动覆盖」，
                        //   整条兜底白做 —— 这是容易漏的一步。
                        strong->_city    = [nm copy];
                        strong->_gpsLat  = hasCoord ? lat : 0;
                        strong->_gpsLon  = hasCoord ? lon : 0;
                        strong->_ipLocating = NO;
                        strong->_lastTryTs  = 0;      // 放行：下一拍立刻按真位置取数
                        strong->_lastIpTryTs = [NSDate timeIntervalSinceReferenceDate];
                        // 同步落盘：设置面板能显示这个城市，冷启动也能直接复用
                        [strong cacWritePref:nm            forKey:@"weatherCity"];
                        [strong cacWritePref:nm            forKey:@"weatherGpsCity"];
                        [strong cacWritePref:@(hasCoord ? lat : 0) forKey:@"weatherLat"];
                        [strong cacWritePref:@(hasCoord ? lon : 0) forKey:@"weatherLon"];
                        [strong cacAlways:@"[iploc] 命中 %@ → city=%@ lat=%.4f lon=%.4f",
                            urlStr, nm, hasCoord ? lat : 0, hasCoord ? lon : 0];
                        ok = YES;
                    } else {
                        [strong cacAlways:@"[iploc] 未解析出城市 %@（头部原文：%@）", urlStr,
                            raw.length > 120 ? [raw substringToIndex:120] : raw];
                    }
                }
            }
        } @catch (NSException *ex) {
            [strong cacAlways:@"[iploc] 解析异常 %@：%@", urlStr, ex];
        }
        if (!ok) { [strong cacIpTry:eps idx:i + 1]; return; }
        __weak typeof(strong) wp = strong;
        dispatch_async(dispatch_get_main_queue(), ^{
            CACWeather *s = wp; if (s) [s update];
        });
    }];
    [task resume];
}

- (void)cacForecast {
    // ★ v0.9.57：坐标为空 = **定位没成功**，不是「取数失败」。给出准确原因，
    //   否则用户只看到一句含糊的「天气获取失败」，不知道要检查定位。
    if (!(_cachedLat > 0)) {
        _fetchFailed = YES; _fetching = NO;
        _fetchErr    = @"定位未成功（自动定位失败可手动选城市）";
        return;
    }
    NSString *u = [NSString stringWithFormat:
        @"https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f"
        // ★ v0.9.57：补上风向/体感/气压/云量/能见度 —— 不开彩云时也能凑齐
        //   「彩云小组件」版式需要的字段（open-meteo 全部免费提供）。
        @"&current=temperature_2m,relative_humidity_2m,weather_code,is_day,wind_speed_10m,"
        @"wind_direction_10m,apparent_temperature,surface_pressure,cloud_cover,visibility"
        // ★ v0.9.40：日级数据 —— 原版关键字 zgwd/zdwd/jygl（今日）与
        //   mrtq/mrzg/mrzd/mrjy（明日）都靠这一段；forecast_days=2 即「今天 + 明天」
        // ★ v0.9.57：再补 sunrise/sunset/uv_index_max（日出日落 + 紫外线等级）
        @"&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,"
        @"sunrise,sunset,uv_index_max,"
        // ★ v0.9.88：15 天卡要用逐日风力
        @"wind_speed_10m_max,wind_direction_10m_dominant"
        // ★ v0.9.73：逐小时（M3 模板）。forecast_hours 从「现在」开始给，
        //   但为了不依赖这个语义，解析时仍按 hourly.time 里的钟点自己定位起点。
        @"&hourly=temperature_2m,precipitation_probability,weather_code&forecast_hours=12"
        // ★ v0.9.88：2 → 16（「15天」大卡）；下标 0/1 依旧是今天/明天，旧字段不受影响
        @"&forecast_days=16&timezone=auto",
        _cachedLat, _cachedLon];
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:u]
                                         cachePolicy:NSURLRequestReloadIgnoringCacheData
                                     timeoutInterval:8];
    __weak typeof(self) w = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        CACWeather *strong = w;
        if (!strong) return;
        @try {
            if (d.length) {
                id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
                id cur = [j valueForKeyPath:@"current"];
                if (cur) {
                    NSInteger temp = (NSInteger)round([[cur valueForKey:@"temperature_2m"] doubleValue]);
                    NSInteger humi = (NSInteger)round([[cur valueForKey:@"relative_humidity_2m"] doubleValue]);
                    NSInteger code = [[cur valueForKey:@"weather_code"] integerValue];
                    NSInteger wind = (NSInteger)round([[cur valueForKey:@"wind_speed_10m"] doubleValue]);
                    CACWeatherData *wd = [CACWeatherData new];
                    wd.isNight = ([[cur valueForKey:@"is_day"] integerValue] == 0);
                    strong->_cachedCity = strong->_cachedCity ?: strong->_city;
                    wd.city     = strong->_cachedCity ?: strong->_city;
                    NSArray *wm = CACWeatherWMO(code);
                    wd.emoji = wm[0]; wd.desc = wm[1];
                    wd.code = code;
                    wd.temp = temp; wd.humidity = humi; wd.wind = wind;

                    // ★ v0.9.57：对齐彩云能给的字段，保证「不开彩云」也有完整的版式
                    double wdv = CACWeatherDblDef(cur, @"wind_direction_10m", NAN);
                    if (!isnan(wdv)) wd.windDir = (NSInteger)lround(wdv);
                    wd.windLevel = CACWeatherBeaufortFromKmh((double)wind);
                    double apv = CACWeatherDblDef(cur, @"apparent_temperature", NAN);
                    if (!isnan(apv)) { wd.hasExtra = YES; wd.apparent = (NSInteger)lround(apv); }
                    double prv = CACWeatherDblDef(cur, @"surface_pressure", NAN);
                    if (!isnan(prv)) wd.pressure = (NSInteger)lround(prv);
                    double ccv = CACWeatherDblDef(cur, @"cloud_cover", NAN);
                    if (!isnan(ccv)) wd.cloud = (NSInteger)lround(ccv);
                    double vsv = CACWeatherDblDef(cur, @"visibility", NAN);
                    if (!isnan(vsv)) wd.visibility = (NSInteger)lround(vsv / 1000.0);  // open-meteo 给的是米

                    // ★ v0.9.40：日级数据（今天 + 明天）。daily[i] 下标 0 = 今天、1 = 明天。
                    id daily = [j valueForKeyPath:@"daily"];
                    if ([daily isKindOfClass:[NSDictionary class]]) {
                        NSArray *dmax = [daily objectForKey:@"temperature_2m_max"];
                        NSArray *dmin = [daily objectForKey:@"temperature_2m_min"];
                        NSArray *dcod = [daily objectForKey:@"weather_code"];
                        NSArray *dpp  = [daily objectForKey:@"precipitation_probability_max"];
                        if ([dmax isKindOfClass:[NSArray class]] && dmax.count > 0) {
                            wd.hasDaily = YES;
                            wd.tmax   = CACWeatherIntAt(dmax, 0);
                            wd.tmin   = CACWeatherIntAt(dmin, 0);
                            wd.precip = CACWeatherProbAt(dpp, 0);
                            if (dmax.count > 1) {
                                wd.mrMax    = CACWeatherIntAt(dmax, 1);
                                wd.mrMin    = CACWeatherIntAt(dmin, 1);
                                wd.mrPrecip = CACWeatherProbAt(dpp, 1);
                                if (dcod.count > 1) {
                                    NSInteger mc = CACWeatherIntAt(dcod, 1);
                                    wd.mrCode = mc;
                                    wd.mrDesc = CACWeatherWMO(mc)[1];
                                }
                            }
                            // ★ v0.9.57：日出日落（ISO8601 → HH:mm）+ 紫外线等级
                            id sr0 = CACWeatherArrObjAt([daily objectForKey:@"sunrise"], 0);
                            if (sr0) wd.sunrise = CACWeatherHHMM(sr0);
                            id ss0 = CACWeatherArrObjAt([daily objectForKey:@"sunset"], 0);
                            if (ss0) wd.sunset = CACWeatherHHMM(ss0);
                            id uv0 = CACWeatherArrObjAt([daily objectForKey:@"uv_index_max"], 0);
                            if ([uv0 isKindOfClass:[NSNumber class]])
                                wd.uv = CACWeatherUVText([(NSNumber *)uv0 doubleValue]);

                            // ★ v0.9.88：15 天逐日（与彩云同一种字典格式，绘制代码只认这一种）
                            NSArray *dtime = [daily objectForKey:@"time"];
                            NSArray *dws   = [daily objectForKey:@"wind_speed_10m_max"];
                            NSArray *dwd   = [daily objectForKey:@"wind_direction_10m_dominant"];
                            NSUInteger nd = [dtime isKindOfClass:[NSArray class]]
                                          ? [(NSArray *)dtime count] : 0;
                            if (nd > 15) nd = 15;
                            NSMutableArray<NSDictionary *> *outDays =
                                [NSMutableArray arrayWithCapacity:nd];
                            for (NSUInteger i = 0; i < nd; i++) {
                                id ds = dtime[i];
                                if (![ds isKindOfClass:[NSString class]]) continue;
                                NSInteger c = CACWeatherIntAt(dcod, i);
                                double wsv = CACWeatherNumAt(dws, i);
                                double wdv = CACWeatherNumAt(dwd, i);
                                NSString *windTxt = @"";
                                if (!isnan(wsv)) {
                                    NSInteger lv = CACWeatherBeaufortFromKmh(wsv);
                                    NSString *dirTxt = isnan(wdv) ? @"" : CACWeatherWindDirText(wdv);
                                    windTxt = [NSString stringWithFormat:@"%@%ld级", dirTxt, (long)lv];
                                }
                                [outDays addObject:CACDayEntry(ds, (NSInteger)i, c,
                                                               CACWeatherIntAt(dmax, i),
                                                               CACWeatherIntAt(dmin, i),
                                                               CACWeatherProbAt(dpp, i),
                                                               windTxt, -1, @"")];
                            }
                            if (outDays.count) wd.days = outDays;
                        }
                    }
                    // ★ v0.9.73：逐小时（未来 8 小时）
                    id hourly = [j valueForKeyPath:@"hourly"];
                    if ([hourly isKindOfClass:[NSDictionary class]]) {
                        NSArray *ht   = [hourly objectForKey:@"time"];
                        NSArray *htmp = [hourly objectForKey:@"temperature_2m"];
                        NSArray *hpp  = [hourly objectForKey:@"precipitation_probability"];
                        NSArray *hcod = [hourly objectForKey:@"weather_code"];
                        if ([ht isKindOfClass:[NSArray class]] && [htmp isKindOfClass:[NSArray class]]) {
                            NSInteger nowHour = -1;
                            @try {
                                nowHour = [[NSCalendar currentCalendar]
                                           component:NSCalendarUnitHour fromDate:[NSDate date]];
                            } @catch (NSException *e) {}
                            NSUInteger start = 0;
                            for (NSUInteger i = 0; i < ht.count; i++) {
                                NSString *tstr = ht[i];
                                if (![tstr isKindOfClass:[NSString class]] || tstr.length < 13) continue;
                                NSInteger hh = [[tstr substringWithRange:NSMakeRange(11, 2)] integerValue];
                                if (hh == nowHour) { start = i; break; }
                            }
                            NSMutableArray *tt = [NSMutableArray array];
                            NSMutableArray *pp = [NSMutableArray array];
                            NSMutableArray *cc = [NSMutableArray array];
                            NSMutableArray *hhs = [NSMutableArray array];
                            for (NSUInteger i = start; i < ht.count && tt.count < 8; i++) {
                                NSString *tstr = ht[i];
                                if (![tstr isKindOfClass:[NSString class]] || tstr.length < 13) continue;
                                [tt  addObject:@(CACWeatherIntAt(htmp, (NSInteger)i))];
                                [pp  addObject:@(CACWeatherProbAt(hpp, (NSInteger)i))];
                                [cc  addObject:@(hcod.count > i ? CACWeatherIntAt(hcod, (NSInteger)i) : 0)];
                                [hhs addObject:[tstr substringWithRange:NSMakeRange(11, 2)]];
                            }
                            if (tt.count) {
                                wd.hourlyTemps = tt;
                                wd.hourlyProbs = pp;
                                wd.hourlyCodes = cc;
                                wd.hourlyHours = hhs;
                            }
                        }
                    }
                    wd.ts   = [NSDate timeIntervalSinceReferenceDate];
                    strong->_data = wd;
                    strong->_fetchFailed = NO;
                    strong->_fetchErr    = nil;   // ★ v0.9.42：切回 open-meteo 成功就清掉彩云的错误
                    [strong cacSaveCacheFile];
                    [strong cacDbg:@"forecast ok city=%@ temp=%ld code=%ld", wd.city, (long)temp, (long)code];
                    __weak typeof(strong) wp = strong;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        CACWeather *ss = wp; if (ss) [ss cacApplyText];
                    });
                }
            }
        } @catch (NSException *ex) {}
        if (!strong->_data) { [strong cacDbg:@"forecast FAIL: no data (d.len=%lu)", (unsigned long)d.length]; strong->_fetchFailed = YES; }
        strong->_fetching = NO;
    }];
    [task resume];
}

/// ★ v0.9.42：按当前数据源分派（彩云 / open-meteo）。
///   两个源的「经纬度 → 天气」是同一份 CACWeatherData，下游渲染完全不用管来源。
- (void)cacFetchNow {
    // ★ v0.9.56：彩云只在**用户填了自己的 Token** 时才请求。
    //   内置官方示例 Token 实测长期 `API quota is exhausted`，拿它去请求等于每次刷新
    //   白等一轮超时；没填就直接走 open-meteo —— 保证「一定有天气可看」。
    if (_caiyunOn && _caiyunToken.length > 0) { [self cacForecastCaiyun]; return; }
    if (_caiyunOn) [self cacAlways:@"[src] 彩云已开但未填 Token → 本次走 open-meteo"];
    [self cacForecast];
}

/// 生效的彩云 token（用户没填就用内置的官方示例 token）
- (NSString *)cacCaiyunToken {
    return (_caiyunToken.length ? _caiyunToken : kCACCaiyunTokenDefault);
}

/// ★ v0.9.42：彩云天气 v2.6 取数。
///
/// 接口：`GET https://api.caiyunapp.com/v2.6/{token}/{经度},{纬度}/weather`
///   ⚠️ 路径里是**经度在前**、纬度在后（与 open-meteo 的「纬度,经度」正好相反），
///      而响应里的 `location` 数组又是 [纬度, 经度] —— 写反了会拿到别的城市的天气。
/// 用到的块：`result.realtime`（温度/湿度/天空/风/体感/空气质量）、
///          `result.daily`（今明两天的最高温最低温/天空/降水概率）、
///          `result.forecast_keypoint`（一句话预报）。
/// 坐标仍然复用 open-meteo 的地理编码（免密钥），彩云只负责天气本身。
- (void)cacForecastCaiyun {
    NSString *tok = [self cacCaiyunToken];
    NSString *tokEnc = [tok stringByAddingPercentEncodingWithAllowedCharacters:
                        [NSCharacterSet URLPathAllowedCharacterSet]];
    if ((tokEnc ?: tok).length == 0) {
        _fetchFailed = YES; _fetchErr = @"彩云 Token 为空"; _fetching = NO; return;
    }
    if (!(_cachedLat > 0)) {
        _fetchFailed = YES; _fetching = NO;
        _fetchErr    = @"定位未成功（自动定位失败可手动选城市）";
        return;
    }

    NSString *u = [NSString stringWithFormat:
        @"https://api.caiyunapp.com/v2.6/%@/%.4f,%.4f/weather"
        // ★ v0.9.88：dailysteps 2 → 15（「15天」大卡要用满 15 天；多取 13 天几乎不增加开销）
        @"?alert=true&dailysteps=15&hourlysteps=9&lang=zh_CN",   // ★ v0.9.73：9 步＝当前 + 未来 8 小时
        (tokEnc ?: tok), _cachedLon, _cachedLat];
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:u]
                                         cachePolicy:NSURLRequestReloadIgnoringCacheData
                                     timeoutInterval:8];
    __weak typeof(self) w = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        CACWeather *strong = w;
        if (!strong) return;
        @try {
            if (d.length) {
                id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
                NSString *st = CACWeatherStr(j, @"status");
                if (st.length && ![st isEqualToString:@"ok"]) {
                    // ★ 服务端明确报错：把原文透给用户（token 无效 / 额度耗尽 / 参数错）
                    NSString *msg = CACWeatherStr(j, @"error");
                    strong->_fetchErr = msg.length ? msg : @"彩云取数失败";
                    [strong cacDbg:@"caiyun FAIL status=%@ err=%@", st, msg];
                } else {
                    id res = CACWeatherPath(j, @"result");
                    id rt  = CACWeatherPath(res, @"realtime");
                    double tv = 0;
                    @try {
                        id vx = CACWeatherPath(rt, @"temperature");
                        tv = [vx isKindOfClass:[NSNumber class]] ? [(NSNumber *)vx doubleValue] : NAN;
                    } @catch (NSException *ex) { tv = NAN; }
                    if (!isnan(tv)) {
                        CACWeatherData *wd = [CACWeatherData new];
                        wd.src  = 1;
                        wd.city = strong->_cachedCity ?: strong->_city;
                        wd.temp = (NSInteger)round(tv);

                        // 湿度：彩云给 0~1 的小数（0.55），open-meteo 给百分数（55）—— 都要认
                        double hvf = CACWeatherDblDef(rt, @"humidity", NAN);
                        wd.humidity = isnan(hvf) ? 0
                                    : (NSInteger)round((hvf <= 1.0001 ? hvf * 100.0 : hvf));

                        // 当前天空（realtime.skycon 优先，拿不到再看 daily.skycon[0]）
                        NSString *sky = CACWeatherStr(rt, @"skycon");
                        if (sky.length == 0)
                            sky = CACWeatherStr(CACWeatherArrObj(CACWeatherPath(res, @"daily.skycon"), 0), @"value");
                        NSArray<NSString *> *sk = CACWeatherCaiyunSkycon(sky);
                        wd.code  = [sk[0] integerValue];
                        wd.desc  = sk[1];
                        wd.isNight = ([sky rangeOfString:@"NIGHT"].location != NSNotFound);
                        wd.emoji = CACWeatherWMO(wd.code)[0];

                        // 风速：彩云 m/s → 统一成 km/h（与 open-meteo 口径一致）
                        double wsf = CACWeatherDblDef(CACWeatherPath(rt, @"wind"), @"speed", NAN);
                        wd.wind = isnan(wsf) ? 0 : (NSInteger)round(wsf * 3.6);

                        // 体感温度 / 空气质量（彩云独有）
                        NSInteger ap = CACWeatherIntDef(rt, @"apparent_temperature", -999);
                        if (ap != -999) { wd.hasExtra = YES; wd.apparent = ap; }
                        // ★ v0.9.56：AQI / PM2.5 / 空气质量文字都改成「多候选路径」——
                        //   彩云 realtime.air_quality 的形状各版本不一致（见上方助手注释）。
                        id aq = CACWeatherPath(rt, @"air_quality");
                        id aqx = (aq ? aq : rt);
                        double aqv  = CACWeatherDblAnyPath(aqx, @[@"aqi.chn", @"aqi", @"chn"], -1);
                        double pmv  = CACWeatherDblAnyPath(aqx, @[@"pm25", @"pm2_5"], -1);
                        wd.aqi     = (aqv >= 0) ? (NSInteger)lround(aqv) : -1;
                        wd.pm25    = (pmv >= 0) ? (NSInteger)lround(pmv) : -1;
                        wd.aqiDesc = CACWeatherStrAnyPath(aqx, @[@"description.chn", @"description"]);

                        // 一句话预报（{格式=cykp}）
                        wd.keypoint = CACWeatherStr(res, @"forecast_keypoint");

                        // ★ v0.9.57：彩云小组件要素。单位在各版本间不统一，一律做自适应，
                        //   免得「能见度 25 显示成 0.025」这种低级错。
                        double visv = CACWeatherDblDef(rt, @"visibility", NAN);
                        if (!isnan(visv)) {
                            double km = (visv > 1000.0) ? visv / 1000.0 : visv;   // 米 → km
                            wd.visibility = (NSInteger)lround(km);
                        }
                        double prv = CACWeatherDblDef(rt, @"pressure", NAN);
                        if (!isnan(prv)) {
                            double hpa = (prv > 2000.0) ? prv / 100.0 : prv;      // Pa → hPa
                            wd.pressure = (NSInteger)lround(hpa);
                        }
                        double clv = CACWeatherDblDef(rt, @"cloudrate", NAN);
                        if (!isnan(clv)) {
                            double pct = (clv <= 1.0001) ? clv * 100.0 : clv;     // 0~1 → %
                            wd.cloud = (NSInteger)lround(pct);
                        }
                        // 风向：彩云只给角度，中文方位在 token 侧按 16 方位折算
                        double wdv = CACWeatherDblDef(CACWeatherPath(rt, @"wind"), @"direction", NAN);
                        if (!isnan(wdv)) wd.windDir = (NSInteger)lround(wdv);
                        // 风级：两个源都只有风速，用 km/h 折算蒲福风级
                        wd.windLevel = CACWeatherBeaufortFromKmh((double)wd.wind);
                        // 未来两小时降水描述（彩云独有，小组件里很爱用）
                        wd.minutely = CACWeatherStr(CACWeatherPath(res, @"minutely"), @"description");
                        // 实时生活指数（只有紫外 / 舒适是实时的，其余在 daily 里）
                        id rlife = CACWeatherPath(rt, @"life_index");
                        wd.uv      = CACWeatherLifeDesc(rlife, @"ultraviolet", 0);
                        wd.comfort = CACWeatherLifeDesc(rlife, @"comfort", 0);

                        // 日级：今天 / 明天（zgwd / zdwd / jygl / mrtq / mrzg / mrzd / mrjy）
                        id daily = CACWeatherPath(res, @"daily");
                        id dt = CACWeatherPath(daily, @"temperature");
                        if ([dt isKindOfClass:[NSArray class]] && [(NSArray *)dt count] > 0) {
                            wd.hasDaily = YES;
                            wd.tmax = CACWeatherIntDef(CACWeatherArrObj(dt, 0), @"max", 0);
                            wd.tmin = CACWeatherIntDef(CACWeatherArrObj(dt, 0), @"min", 0);
                            id dp = CACWeatherPath(daily, @"precipitation");
                            wd.precip = CACWeatherProbNorm([CACWeatherArrObj(dp, 0) objectForKey:@"probability"]);
                            if ([(NSArray *)dt count] > 1) {
                                wd.mrMax = CACWeatherIntDef(CACWeatherArrObj(dt, 1), @"max", 0);
                                wd.mrMin = CACWeatherIntDef(CACWeatherArrObj(dt, 1), @"min", 0);
                                wd.mrPrecip = CACWeatherProbNorm([CACWeatherArrObj(dp, 1) objectForKey:@"probability"]);
                            }
                            // 明日天气文字：daily.skycon[1]
                            id ds = CACWeatherPath(daily, @"skycon");
                            if ([(id)ds isKindOfClass:[NSArray class]] && [(NSArray *)ds count] > 1) {
                                NSString *mr = CACWeatherStr(CACWeatherArrObj(ds, 1), @"value");
                                if (mr.length) {
                                    NSArray<NSString *> *mm = CACWeatherCaiyunSkycon(mr);
                                    wd.mrDesc = mm[1];
                                    wd.mrCode = [mm[0] integerValue];
                                }
                            }
                            // ★ v0.9.57：日出日落（daily.astro[0]）+ 逐日生活指数。
                            //   穿衣 / 洗车 / 感冒只在 daily 里有；舒适度与紫外线 realtime 也给了，
                            //   这里用 daily 的覆盖（口径是「今天」）。
                            id astro0 = CACWeatherArrObjAt(CACWeatherPath(daily, @"astro"), 0);
                            if ([astro0 isKindOfClass:[NSDictionary class]]) {
                                wd.sunrise = CACWeatherAstroTime([(NSDictionary *)astro0 objectForKey:@"sunrise"]);
                                wd.sunset  = CACWeatherAstroTime([(NSDictionary *)astro0 objectForKey:@"sunset"]);
                            }
                            id dlife = CACWeatherPath(daily, @"life_index");
                            NSString *lvv = nil;
                            lvv = CACWeatherLifeDesc(dlife, @"dressing",   0); if (lvv.length) wd.dressing = lvv;
                            lvv = CACWeatherLifeDesc(dlife, @"carWashing", 0); if (lvv.length) wd.carWash  = lvv;
                            lvv = CACWeatherLifeDesc(dlife, @"coldRisk",   0); if (lvv.length) wd.coldRisk = lvv;
                            lvv = CACWeatherLifeDesc(dlife, @"comfort",    0); if (lvv.length) wd.comfort  = lvv;
                            if (!wd.uv.length) {
                                lvv = CACWeatherLifeDesc(dlife, @"ultraviolet", 0);
                                if (lvv.length) wd.uv = lvv;
                            }
                        }
                        // ★★★ v0.9.88：15 天逐日（「15天」大卡）。彩云 `daily` 的
                        //   temperature / skycon / precipitation / wind / air_quality 都是
                        //   **按天平行的数组**，下标一一对应 —— 只按温度数组的长度取，
                        //   其余取不到就留空（降级成少一两项，绝不编假数据）。
                        {
                            NSArray *dtemp = CACWeatherPath(daily, @"temperature");
                            NSArray *dsky  = CACWeatherPath(daily, @"skycon");
                            NSArray *dpre  = CACWeatherPath(daily, @"precipitation");
                            NSArray *dwind = CACWeatherPath(daily, @"wind");
                            NSArray *daq   = CACWeatherPath(daily, @"air_quality");
                            NSUInteger nd = [dtemp isKindOfClass:[NSArray class]]
                                          ? [(NSArray *)dtemp count] : 0;
                            if (nd > 15) nd = 15;
                            NSMutableArray<NSDictionary *> *outDays =
                                [NSMutableArray arrayWithCapacity:nd];
                            for (NSUInteger i = 0; i < nd; i++) {
                                id t = CACWeatherArrObj(dtemp, i);
                                if (![t isKindOfClass:[NSDictionary class]]) continue;
                                NSString *ds = CACWeatherStr(t, @"date");
                                NSInteger hi = CACWeatherIntDef(t, @"max", 0);
                                NSInteger lo = CACWeatherIntDef(t, @"min", 0);

                                NSString *skv = CACWeatherStr(CACWeatherArrObj(dsky, i), @"value");
                                NSInteger code = skv.length
                                    ? [CACWeatherCaiyunSkycon(skv)[0] integerValue] : 0;

                                NSInteger prob = CACWeatherProbNorm(
                                    [CACWeatherArrObj(dpre, i) objectForKey:@"probability"]);

                                // 风：彩云给的是「按天的 max / min / avg」，用 avg 更贴近感受
                                NSString *windTxt = @"";
                                id wd0 = CACWeatherArrObj(dwind, i);
                                id wavg = CACWeatherPath(wd0, @"avg");
                                if (![wavg isKindOfClass:[NSDictionary class]]) wavg = wd0;
                                double ws = CACWeatherDblDef(wavg, @"speed", NAN);
                                double wdir = CACWeatherDblDef(wavg, @"direction", NAN);
                                if (!isnan(ws)) {
                                    NSInteger lv = CACWeatherBeaufortFromKmh(ws * 3.6);
                                    NSString *dirTxt = isnan(wdir) ? @"" : CACWeatherWindDirText(wdir);
                                    windTxt = [NSString stringWithFormat:@"%@%ld级",
                                               dirTxt, (long)lv];
                                }

                                // 空气：彩云 daily 里不一定有；有就按天给，没有留 -1
                                NSInteger aqi = -1;
                                NSString *aqiTxt = @"";
                                id aq0 = CACWeatherArrObj(daq, i);
                                if ([aq0 isKindOfClass:[NSDictionary class]]) {
                                    double v = CACWeatherDblAnyPath(aq0, @[@"aqi.chn", @"aqi", @"chn"], -1);
                                    if (v >= 0) aqi = (NSInteger)lround(v);
                                    aqiTxt = CACWeatherStrAnyPath(aq0, @[@"description.chn",
                                                                         @"description"]);
                                }

                                [outDays addObject:CACDayEntry(ds, (NSInteger)i, code,
                                                               hi, lo, prob, windTxt,
                                                               aqi, aqiTxt)];
                            }
                            if (outDays.count) wd.days = outDays;
                        }

                        // ★ v0.9.73：逐小时（result.hourly.temperature / precipitation / skycon）
                        //   每个元素形如 {"value":26,"datetime":"2026-10-23T14:00+08:00"}。
                        id hourly = CACWeatherPath(res, @"hourly");
                        if ([hourly isKindOfClass:[NSDictionary class]]) {
                            NSArray *htemp = CACWeatherPath(hourly, @"temperature");
                            NSArray *hprec = CACWeatherPath(hourly, @"precipitation");
                            NSArray *hsky  = CACWeatherPath(hourly, @"skycon");
                            if ([htemp isKindOfClass:[NSArray class]] && htemp.count) {
                                NSMutableArray *tt = [NSMutableArray array];
                                NSMutableArray *pp = [NSMutableArray array];
                                NSMutableArray *cc = [NSMutableArray array];
                                NSMutableArray *hhs = [NSMutableArray array];
                                for (NSUInteger i = 0; i < htemp.count && tt.count < 8; i++) {
                                    id e = htemp[i];
                                    if (![e isKindOfClass:[NSDictionary class]]) continue;
                                    [tt addObject:@(CACWeatherIntDef(e, @"value", 0))];
                                    double pr = CACWeatherDblDef(CACWeatherArrObj(hprec, (NSInteger)i),
                                                                 @"probability", NAN);
                                    [pp addObject:@(isnan(pr) ? -1 : (NSInteger)lround(
                                        (pr <= 1.0001 ? pr * 100.0 : pr)))];
                                    NSString *sk = CACWeatherStr(CACWeatherArrObj(hsky, (NSInteger)i), @"value");
                                    NSInteger c = sk.length ? [CACWeatherCaiyunSkycon(sk)[0] integerValue] : 0;
                                    [cc addObject:@(c)];
                                    NSString *when = CACWeatherStr(e, @"datetime");
                                    if (when.length >= 13)
                                        [hhs addObject:[when substringWithRange:NSMakeRange(11, 2)]];
                                    else
                                        [hhs addObject:@""];
                                }
                                if (tt.count) {
                                    wd.hourlyTemps = tt;
                                    wd.hourlyProbs = pp;
                                    wd.hourlyCodes = cc;
                                    wd.hourlyHours = hhs;
                                }
                            }
                        }
                        wd.ts = [NSDate timeIntervalSinceReferenceDate];
                        strong->_data       = wd;
                        strong->_fetchFailed = NO;
                        strong->_fetchErr    = nil;
                        [strong cacSaveCacheFile];
                        [strong cacDbg:@"caiyun ok city=%@ skycon=%@ temp=%ld humi=%ld aqi=%ld kp=%@",
                            wd.city, sky, (long)wd.temp, (long)wd.humidity, (long)wd.aqi, wd.keypoint];
                        // ★ v0.9.71：天气出数后，再补一次「分钟级降水」。
                        //   单独一个端点是因为 /weather 只给一句 description，
                        //   要画柱状图必须有 precipitation_2h 这 120 个点。
                        [strong cacFetchMinutely];
                        // ★ v0.9.90：彩云免费档只回 3 天 → 用 open-meteo 把「15天」卡补满
                        [strong cacTopUp15DaysIfNeeded];
                        __weak typeof(strong) wp = strong;
                        dispatch_async(dispatch_get_main_queue(), ^{
                            CACWeather *ss = wp; if (ss) [ss cacApplyText];
                        });
                    }
                }
            }
        } @catch (NSException *ex) {}
        if (!strong->_data) {
            // ★ v0.9.55：彩云取不到（额度耗尽 / Token 无效 / 网络不通）→ **自动回落 open-meteo**，
            //   保证「一定有天气可看」。这一步很关键：内置示例 Token 实测已长期
            //   `API quota is exhausted`，老代码只会把「彩云额度已用完」画在悬浮窗上、
            //   用户就觉得「换了彩云 API 反而啥都没有」。
            //   回落用的坐标此刻一定已经拿到（地理编码链路先跑），所以 open-meteo 必定能出数。
            [strong cacAlways:@"[cy] 彩云失败 → 回落 open-meteo：%@",
                (strong->_fetchErr.length ? strong->_fetchErr : @"无数据")];
            if (!strong->_caiyunFellBack) {
                strong->_caiyunFellBack = YES;
                strong->_fetchFailed    = NO;   // 先别标失败；回落成功就什么都不用说
                [strong cacForecast];           // 回落取数（open-meteo）
            }
        }
        strong->_fetching = NO;
    }];
    [task resume];
}

#pragma mark - ★ v0.9.90：「15 天」大卡的数据补足

/// 彩云 `dailysteps` 的**实际上限由套餐决定**（官方文档：`1~16`，
/// 「实际上限由套餐决定，超出套餐上限时按套餐上限返回」；免费档只给 **3 天**）。
/// 所以只靠彩云，免费 Token 的机器上「15天」大卡永远只有 3 列 —— 真机上看到的就是这个。
///
/// 补法：彩云给几天就用几天（它带 AQI / 生活指数，仍是主数据源），
/// **缺的天数用 open-meteo 补满 15 天**（免费、`forecast_days=16` 稳定给 16 天；
/// 补出来的那几天没有 AQI → 徽章自动退化成降水概率，绘制代码本来就允许缺 AQI）。
///
/// 三条硬约束：
///   ① 只**追加**不覆盖：按 ISO 日期（`ds`）去重，彩云已有的那一天绝不替换；
///   ② 只在 `days.count < 15` 时发请求，且同一时刻只允许一个在飞（`_topUpRunning`）；
///   ③ 合并 / 落盘 / 重绘**全部回主线程** —— 绘制线程正在读 `_data.days`。
- (void)cacTopUp15DaysIfNeeded {
    if (!_data) return;
    if (_data.days.count >= 15) return;
    if (_topUpRunning) return;
    if (fabs(_cachedLat) < 0.0001 || fabs(_cachedLon) < 0.0001) return;

    _topUpRunning = YES;
    NSString *u = [NSString stringWithFormat:
        @"https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f"
        @"&daily=weather_code,temperature_2m_max,temperature_2m_min,"
        @"precipitation_probability_max,wind_speed_10m_max,wind_direction_10m_dominant"
        @"&forecast_days=16&timezone=auto",
        _cachedLat, _cachedLon];
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:u]
                                         cachePolicy:NSURLRequestReloadIgnoringCacheData
                                     timeoutInterval:10];
    __weak typeof(self) w = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        CACWeather *strong = w;
        if (!strong) return;
        NSMutableArray<NSDictionary *> *om = [NSMutableArray array];
        @try {
            if (d.length) {
                id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
                id daily = [j valueForKeyPath:@"daily"];
                if ([daily isKindOfClass:[NSDictionary class]]) {
                    NSArray *dtime = [daily objectForKey:@"time"];
                    NSArray *dmax  = [daily objectForKey:@"temperature_2m_max"];
                    NSArray *dmin  = [daily objectForKey:@"temperature_2m_min"];
                    NSArray *dcod  = [daily objectForKey:@"weather_code"];
                    NSArray *dpp   = [daily objectForKey:@"precipitation_probability_max"];
                    NSArray *dws   = [daily objectForKey:@"wind_speed_10m_max"];
                    NSArray *dwd   = [daily objectForKey:@"wind_direction_10m_dominant"];
                    NSUInteger n = [dtime isKindOfClass:[NSArray class]]
                                 ? [(NSArray *)dtime count] : 0;
                    if (n > 15) n = 15;
                    for (NSUInteger i = 0; i < n; i++) {
                        id ds = dtime[i];
                        if (![ds isKindOfClass:[NSString class]]) continue;
                        NSInteger c = CACWeatherIntAt(dcod, i);
                        double wsv = CACWeatherNumAt(dws, i);
                        double wdv = CACWeatherNumAt(dwd, i);
                        NSString *windTxt = @"";
                        if (!isnan(wsv)) {
                            NSString *dirTxt = isnan(wdv) ? @"" : CACWeatherWindDirText(wdv);
                            windTxt = [NSString stringWithFormat:@"%@%ld级",
                                       dirTxt, (long)CACWeatherBeaufortFromKmh(wsv)];
                        }
                        [om addObject:CACDayEntry(ds, (NSInteger)i, c,
                                                  CACWeatherIntAt(dmax, i),
                                                  CACWeatherIntAt(dmin, i),
                                                  CACWeatherProbAt(dpp, i),
                                                  windTxt, -1, @"")];
                    }
                }
            }
        } @catch (NSException *ex) {}
        dispatch_async(dispatch_get_main_queue(), ^{
            CACWeather *s = w;
            if (!s) return;
            s->_topUpRunning = NO;
            if (!om.count) return;
            NSArray<NSDictionary *> *cur = s->_data.days;
            if (cur.count >= 15) return;

            NSMutableArray<NSDictionary *> *merged =
                [NSMutableArray arrayWithArray:(cur ?: @[])];
            NSMutableSet<NSString *> *have = [NSMutableSet set];
            for (NSDictionary *e in merged) {
                if (![e isKindOfClass:[NSDictionary class]]) continue;
                NSString *ds = [e objectForKey:@"ds"];
                if ([ds isKindOfClass:[NSString class]] && ds.length) [have addObject:ds];
            }
            for (NSDictionary *e in om) {
                if (merged.count >= 15) break;
                NSString *ds = [e objectForKey:@"ds"];
                if (ds.length && [have containsObject:ds]) continue;
                [merged addObject:e];
                if (ds.length) [have addObject:ds];
            }
            if (merged.count == cur.count) return;
            s->_data.days = merged;
            [s cacSaveCacheFile];
            [s cacDbg:@"[15d] 补足：彩云 %lu 天 + open-meteo → %lu 天",
                (unsigned long)cur.count, (unsigned long)merged.count];
            [s update];
        });
    }];
    [task resume];
}

#pragma mark - ★ v0.9.71：彩云分钟级降水（/minutely）

/// `GET https://api.caiyunapp.com/v2.6/{token}/{经度},{纬度}/minutely?lang=zh_CN`
///
/// 返回 `result.minutely`：
///   · `description`        —— 一句话（与 App 顶部那句基本一致）
///   · `precipitation_2h`   —— **未来 120 分钟、每分钟一个降水强度（mm/h）**
///   · `probability`        —— 逐分钟降水概率（0~1，部分版本没有）
///   · `skycon`             —— RAIN / SNOW（决定「下雨」还是「下雪」）
///
/// 为什么要单独请求：`/weather` 的 minutely 段只有 description，
/// 拿不到这 120 个点就画不出彩云小组件里那条柱状图。
/// ★ 失败 / 没填 Token / 没有坐标 → 直接返回，`minutelyPoints` 保持 nil，
///   模板里的降水 token 一律展开成空串（优雅降级，不画假数据）。
- (void)cacFetchMinutely {
    if (!(_caiyunOn && _caiyunToken.length > 0)) return;
    // 坐标不能用 `> 0` 判：南半球纬度 / 西半球经度都是负数（国内用户虽然是正的，
    // 但没必要为一个纯门禁用负坐标的用户）。只排除「还没定位到」的全 0。
    if (fabs(_cachedLat) < 0.0001 || fabs(_cachedLon) < 0.0001 || _data == nil) return;

    NSString *tok = [self cacCaiyunToken];
    NSString *tokEnc = [tok stringByAddingPercentEncodingWithAllowedCharacters:
                        [NSCharacterSet URLPathAllowedCharacterSet]];
    if ((tokEnc ?: tok).length == 0) return;

    NSString *u = [NSString stringWithFormat:
        @"https://api.caiyunapp.com/v2.6/%@/%.4f,%.4f/minutely?lang=zh_CN",
        (tokEnc ?: tok), _cachedLon, _cachedLat];
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:u]
                                         cachePolicy:NSURLRequestReloadIgnoringCacheData
                                     timeoutInterval:8];
    __weak typeof(self) w = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        CACWeather *strong = w;
        if (!strong || !d.length) return;
        @try {
            id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
            NSString *st = CACWeatherStr(j, @"status");
            if (st.length && ![st isEqualToString:@"ok"]) {
                [strong cacDbg:@"minutely FAIL status=%@ err=%@", st, CACWeatherStr(j, @"error")];
                return;
            }
            id mn = CACWeatherPath(j, @"result.minutely");
            if (![mn isKindOfClass:[NSDictionary class]]) return;

            NSMutableArray<NSNumber *> *pts = [NSMutableArray new];
            id pv = [(NSDictionary *)mn objectForKey:@"precipitation_2h"];
            if ([pv isKindOfClass:[NSArray class]]) {
                for (id x in (NSArray *)pv) {
                    if ([x isKindOfClass:[NSNumber class]]) [pts addObject:(NSNumber *)x];
                }
            }
            // 概率：彩云给 0~1 的小数；个别版本给 0~100，做自适应
            double pmax = -1;
            id pv2 = [(NSDictionary *)mn objectForKey:@"probability"];
            if ([pv2 isKindOfClass:[NSArray class]]) {
                for (id x in (NSArray *)pv2) {
                    if (![x isKindOfClass:[NSNumber class]]) continue;
                    double p = [(NSNumber *)x doubleValue];
                    if (p <= 1.0001) p *= 100.0;
                    if (p > pmax) pmax = p;
                }
            }
            NSString *desc = CACWeatherStr(mn, @"description");
            NSString *sky  = CACWeatherStr(mn, @"skycon");
            if (pts.count == 0 && desc.length == 0) return;

            dispatch_async(dispatch_get_main_queue(), ^{
                CACWeather *ss = w;
                CACWeatherData *cur = ss->_data;
                if (!ss || !cur) return;
                if (pts.count) { cur.minutelyPoints = pts; cur.minutelySnow = ([sky containsString:@"SNOW"]); }
                if (desc.length) cur.minutely = desc;
                if (pmax >= 0) cur.minutelyProb = (NSInteger)lround(pmax);
                [ss cacSaveCacheFile];
                [ss cacApplyText];
                [ss cacDbg:@"minutely ok pts=%lu prob=%ld snow=%d desc=%@",
                    (unsigned long)pts.count, (long)cur.minutelyProb, cur.minutelySnow, desc];
            });
        } @catch (NSException *ex) {}
    }];
    [task resume];
}

#pragma mark - 跨进程缓存文件

- (void)cacSaveCacheFile {
    @try {
        if (!_data) return;
        NSDictionary *d = @{ @"city": (_data.city ?: @""),
                             // ★ v0.9.55：存「用户输入的城市名」——判缓存是否可用靠它，
                             //   比接口回显名（可能把「温岭市」回成「温岭」）可靠。
                             @"geocity": (_geoCity ?: @""),
                             // ★ v0.9.56：这组坐标是否来自 GPS/IP —— 读回后据此判定
                             //   「位置身份」还能不能复用（自动定位模式才认它）
                             @"fromgps": @(_locFromGPS),
                             @"district": (_district ?: @""),
                             @"lat":  @(_cachedLat),
                             @"lon":  @(_cachedLon),
                             @"temp": @(_data.temp),
                             @"humi": @(_data.humidity),
                             @"wind": @(_data.wind),
                             @"wcode": @(_data.code),
                             @"hasdaily": @(_data.hasDaily),
                             @"tmax": @(_data.tmax),
                             @"tmin": @(_data.tmin),
                             @"precip": @(_data.precip),
                             @"mrdesc": (_data.mrDesc ?: @""),
                             @"mrmax": @(_data.mrMax),
                             @"mrmin": @(_data.mrMin),
                             @"mrpp": @(_data.mrPrecip),
                             @"code": (_data.desc ?: @""),
                             @"emoji":(_data.emoji ?: @""),
                             // ★ v0.9.42：彩云扩展字段（老缓存没有这些键 → 读回时保持「无」）
                             @"src":  @(_data.src),
                             @"apparent": @(_data.apparent),
                             @"hasextra": @(_data.hasExtra),
                             @"aqi":  @(_data.aqi),
                             @"pm25": @(_data.pm25),
                             @"aqidesc": (_data.aqiDesc ?: @""),
                             @"keypoint": (_data.keypoint ?: @""),
                             // ★ v0.9.57：彩云小组件要素（老缓存没这些键 → 读回时保持「无」）
                             @"vis":      @(_data.visibility),
                             @"pres":     @(_data.pressure),
                             @"cloud":    @(_data.cloud),
                             @"wdir":     @(_data.windDir),
                             @"wlv":      @(_data.windLevel),
                             @"dirtext":  (_data.windDirText ?: @""),
                             @"sunrise":  (_data.sunrise   ?: @""),
                             @"sunset":   (_data.sunset    ?: @""),
                             @"uv":       (_data.uv        ?: @""),
                             @"dressing": (_data.dressing  ?: @""),
                             @"comfort":  (_data.comfort   ?: @""),
                             @"carwash":  (_data.carWash   ?: @""),
                             @"coldrisk": (_data.coldRisk  ?: @""),
                             @"minutely": (_data.minutely  ?: @""),
                             // ★ v0.9.71：分钟级降水的 120 个点 + 概率 + 雨/雪
                             @"isnight":  @(_data.isNight),
                             @"minpts":   (_data.minutelyPoints ?: @[]),
                             @"minprob":  @(_data.minutelyProb),
                             @"minsnow":  @(_data.minutelySnow),
                             // ★ v0.9.73：逐小时（M3 模板）
                             @"htemps":   (_data.hourlyTemps ?: @[]),
                             @"hprobs":   (_data.hourlyProbs ?: @[]),
                             @"hcodes":   (_data.hourlyCodes ?: @[]),
                             @"hhours":   (_data.hourlyHours ?: @[]),
                             // ★ v0.9.88：15 天逐日（老缓存没有这个键 → 读回为 nil，模板自动降级）
                             @"days":     (_data.days ?: @[]),
                             @"ts":   @(_data.ts) };
        NSData *j = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
        if (j) [j writeToFile:kCACCachePath atomically:YES];
    } @catch (NSException *e) {}
}

- (void)cacLoadCacheFile {
    @try {
        NSData *j = [NSData dataWithContentsOfFile:kCACCachePath];
        if (!j) return;
        NSDictionary *d = [NSJSONSerialization JSONObjectWithData:j options:0 error:nil];
        if (![d isKindOfClass:[NSDictionary class]]) return;
        NSString *c = d[@"city"];
        NSString *gc = d[@"geocity"];    // ★ v0.9.55：用户输入的城市名
        double ts = [d[@"ts"] doubleValue];
        if (![c isKindOfClass:[NSString class]] || c.length == 0 || !(ts > 0)) return;
        // ★ v0.9.55：缓存可用性优先比「输入名 geocity」；老缓存文件没这个键 → 退回比接口回显的 city。
        if ([gc isKindOfClass:[NSString class]] && gc.length) {
            if (![_city isEqualToString:gc]) return;
        } else {
            if (![_city isEqualToString:c]) return;
        }
        // ★ 放宽「展示用」缓存年龄：只要位置对得上就先用上次的天气（旧总比「加载中」好），
        //   是否真正后台刷新由 cacMaybeFetch 的 fresh 判据决定。
        //   ★ v0.9.56：24h → 7 天。缓存里的**坐标**比天气数值值钱得多 ——
        //   有坐标就不必再走地理编码（那正是「小城市取不到」的那一步）。
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (fabs(now - ts) > 7.0 * 24.0 * 3600.0) return;
        CACWeatherData *wd = [CACWeatherData new];
        wd.city = c;
        wd.temp = [d[@"temp"] integerValue];
        wd.humidity = [d[@"humi"] integerValue];
        wd.wind = [d[@"wind"] integerValue];
        wd.desc = d[@"code"]; wd.emoji = d[@"emoji"]; wd.ts = ts;
        wd.code = CACWeatherIntFromDict(d, @"wcode", 0);
        // ★ v0.9.40：日级字段（老缓存文件里没有 → 保持「无」，token 显示为空而不是 0）
        wd.hasDaily  = [d[@"hasdaily"] boolValue];
        wd.tmax      = CACWeatherIntFromDict(d, @"tmax", 0);
        wd.tmin      = CACWeatherIntFromDict(d, @"tmin", 0);
        wd.precip    = CACWeatherIntFromDict(d, @"precip", -1);
        wd.mrDesc    = [d[@"mrdesc"] isKindOfClass:[NSString class]] ? d[@"mrdesc"] : @"";
        wd.mrMax     = CACWeatherIntFromDict(d, @"mrmax", 0);
        wd.mrMin     = CACWeatherIntFromDict(d, @"mrmin", 0);
        wd.mrPrecip  = CACWeatherIntFromDict(d, @"mrpp", -1);
        // ★ v0.9.42：彩云扩展字段（老缓存文件里没有 → 保持默认「无」）
        wd.src        = CACWeatherIntFromDict(d, @"src", 0);
        wd.hasExtra   = [d[@"hasextra"] boolValue];
        wd.apparent   = CACWeatherIntFromDict(d, @"apparent", 0);
        wd.aqi        = CACWeatherIntFromDict(d, @"aqi", -1);
        wd.pm25       = CACWeatherIntFromDict(d, @"pm25", -1);
        wd.aqiDesc    = [d[@"aqidesc"] isKindOfClass:[NSString class]] ? d[@"aqidesc"] : @"";
        wd.keypoint   = [d[@"keypoint"] isKindOfClass:[NSString class]] ? d[@"keypoint"] : @"";
        // ★ v0.9.57：彩云小组件要素（老缓存文件里没有 → 保持默认「无」）
        wd.visibility = CACWeatherIntFromDict(d, @"vis", -1);
        wd.pressure   = CACWeatherIntFromDict(d, @"pres", -1);
        wd.cloud      = CACWeatherIntFromDict(d, @"cloud", -1);
        wd.windDir    = CACWeatherIntFromDict(d, @"wdir", -1);
        wd.windLevel  = CACWeatherIntFromDict(d, @"wlv", -1);
        wd.windDirText= [d[@"dirtext"]  isKindOfClass:[NSString class]] ? d[@"dirtext"]  : @"";
        wd.sunrise    = [d[@"sunrise"]  isKindOfClass:[NSString class]] ? d[@"sunrise"]  : @"";
        wd.sunset     = [d[@"sunset"]   isKindOfClass:[NSString class]] ? d[@"sunset"]   : @"";
        wd.uv         = [d[@"uv"]       isKindOfClass:[NSString class]] ? d[@"uv"]       : @"";
        wd.dressing   = [d[@"dressing"] isKindOfClass:[NSString class]] ? d[@"dressing"] : @"";
        wd.comfort    = [d[@"comfort"]  isKindOfClass:[NSString class]] ? d[@"comfort"]  : @"";
        wd.carWash    = [d[@"carwash"]  isKindOfClass:[NSString class]] ? d[@"carwash"]  : @"";
        wd.coldRisk   = [d[@"coldrisk"] isKindOfClass:[NSString class]] ? d[@"coldrisk"] : @"";
        wd.minutely   = [d[@"minutely"] isKindOfClass:[NSString class]] ? d[@"minutely"] : @"";
        // ★ v0.9.71：分钟级降水（老缓存没有这些键 → 保持「无」，token 展开为空）
        id mp = d[@"minpts"];
        if ([mp isKindOfClass:[NSArray class]] && [(NSArray *)mp count]) wd.minutelyPoints = mp;
        wd.isNight      = [d[@"isnight"] boolValue];
        wd.minutelyProb = CACWeatherIntFromDict(d, @"minprob", -1);
        wd.minutelySnow = [d[@"minsnow"] boolValue];
        // ★ v0.9.73：逐小时（老缓存没有这些键 → 保持 nil，M3 自动降级）
        id ht = d[@"htemps"];
        if ([ht isKindOfClass:[NSArray class]] && [(NSArray *)ht count]) wd.hourlyTemps = ht;
        id hp = d[@"hprobs"];
        if ([hp isKindOfClass:[NSArray class]]) wd.hourlyProbs = hp;
        id hc = d[@"hcodes"];
        if ([hc isKindOfClass:[NSArray class]]) wd.hourlyCodes = hc;
        id hh = d[@"hhours"];
        if ([hh isKindOfClass:[NSArray class]]) wd.hourlyHours = hh;
        // ★ v0.9.88：15 天逐日（老缓存没有 → 保持 nil）
        id dy = d[@"days"];
        if ([dy isKindOfClass:[NSArray class]] && [(NSArray *)dy count]) wd.days = dy;
        _data = wd;
        _cachedCity = c;
        _geoCity = ([gc isKindOfClass:[NSString class]] && gc.length) ? gc : c;   // ★ v0.9.55
        _district = [d[@"district"] isKindOfClass:[NSString class]] ? d[@"district"] : @"";
        _cachedLat = [d[@"lat"] doubleValue];
        _cachedLon = [d[@"lon"] doubleValue];
        _locFromGPS = [d[@"fromgps"] boolValue];   // ★ v0.9.56
    } @catch (NSException *e) {}
}

#pragma mark - v0.9.35 GPS 定位（在 dylib / SpringBoard 内取真实坐标）

- (void)cacSetupGPSObserver {
    @try {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        (__bridge void *)self,
                                        &CACWeatherGPSRequestCB,
                                        (__bridge CFStringRef)kCACWeatherGPSRequest,
                                        NULL,
                                        CFNotificationSuspensionBehaviorCoalesce);
    } @catch (NSException *e) {}
}

static void CACWeatherGPSRequestCB(CFNotificationCenterRef center, void *observer,
                                   CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    @try {
        CACWeather *self = (__bridge CACWeather *)observer;
        [self cacGPSRequest];
    } @catch (NSException *e) {}
}

/// 收到设置面板的请求：只有 SpringBoard 进程真正发起定位（系统进程有定位能力、不弹 App 级授权窗）。
/// 其它被注入进程（设置、各 App）一律忽略，避免重复发起。
- (void)cacGPSRequest {
    if (!CACSharedProcessIsSpringBoard()) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [self cacGPSStart]; } @catch (NSException *e) {}
    });
}

- (void)cacGPSStart {
    // ★ v0.9.49：不再因为「上一次请求还没回来」就静默丢弃本次请求 ——
    //   老写法 `if (_gpsReqPending) return;` 会让设置端白等 10 秒后报「GPS 无响应」，
    //   用户看到的就是「点了获取定位没反应」。现在无条件重开一轮。
    [self cacAlways:@"[gps] start（上一次 pending=%d）", _gpsReqPending];

    if (![CLLocationManager locationServicesEnabled]) {
        [self cacAlways:@"[gps] 系统「定位服务」总开关是关的"];
        [self cacGPSFail]; return;
    }
    if (!_locMgr) {
        _locMgr = [[CLLocationManager alloc] init];
        _locMgr.delegate = self;
    }
    _locMgr.desiredAccuracy = kCLLocationAccuracyKilometer;
    _locMgr.distanceFilter  = CLLocationDistanceMax;

    CLAuthorizationStatus st = _locMgr.authorizationStatus;   // 实例方法（类方法 iOS14 已弃用）
    [self cacAlways:@"[gps] authStatus=%d（0未决 1受限 2拒绝 3总是 4使用时）", (int)st];
    if (st == kCLAuthorizationStatusDenied || st == kCLAuthorizationStatusRestricted) {
        [self cacGPSFail]; return;
    }
    if (st == kCLAuthorizationStatusNotDetermined) {
        // SpringBoard 属于系统进程，这一步不会弹窗；补上是为了避免
        // 「进程从未请求过授权 → 请求定位永远不回调」这个死局。
        @try { [_locMgr requestWhenInUseAuthorization]; } @catch (NSException *e) {}
    }

    _gpsReqPending = YES;
    _gpsTimedOut   = NO;

    // 兜底 1：3.5 秒没结果 → requestLocation 在某些进程里不被支持，改持续更新
    __weak typeof(self) w1 = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(w1) ss = w1;
        if (ss && ss->_gpsReqPending) {
            [ss cacAlways:@"[gps] requestLocation 3.5 秒无响应 → 改 startUpdatingLocation"];
            @try { [ss->_locMgr startUpdatingLocation]; } @catch (NSException *e) {}
        }
    });

    // 兜底 2：12 秒还没拿到就当失败，让设置端退回 IP 定位
    __weak typeof(self) w2 = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(w2) ss = w2;
        if (ss && ss->_gpsReqPending && !ss->_gpsTimedOut) {
            [ss cacAlways:@"[gps] 12 秒超时，判失败"];
            ss->_gpsReqPending = NO;
            [ss cacGPSFail];
        }
    });

    [self cacAlways:@"[gps] requestLocation …"];
    @try { [_locMgr requestLocation]; }
    @catch (NSException *e) {
        [self cacAlways:@"[gps] requestLocation 抛异常：%@", e];
        @try { [_locMgr startUpdatingLocation]; } @catch (NSException *e2) {}
    }
}

- (void)cacGPSFail {
    _gpsReqPending = NO;
    [self cacAlways:@"[gps] FAIL → 通知设置端退回 IP 定位"];
    @try {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)kCACWeatherGPSFail, NULL, NULL, true);
    } @catch (NSException *e) {}
}

- (void)cacGPSCommit:(CLLocationCoordinate2D)c name:(NSString *)name {
    _gpsReqPending = NO;
    _gpsTimedOut   = YES;
    [self cacAlways:@"[gps] OK lat=%.5f lon=%.5f city=%@", c.latitude, c.longitude, name ?: @"(空)"];
    @try {
        [self cacWritePref:@(c.latitude)  forKey:@"weatherLat"];
        [self cacWritePref:@(c.longitude) forKey:@"weatherLon"];
        [self cacWritePref:(name ?: @"")   forKey:@"weatherGpsCity"];
        [self cacWritePref:(name ?: @"")   forKey:@"weatherCity"];
        // 让 dylib 重新读偏好（天气改用坐标取数）
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)kCACPrefsNotifyLocal, NULL, NULL, true);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)kCACWeatherGPSSuccess, NULL, NULL, true);
    } @catch (NSException *e) {}
}

- (void)cacWritePref:(id)value forKey:(NSString *)key {
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value,
                                 (__bridge CFStringRef)kCACDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
    } @catch (NSException *e) {}
}

#pragma mark CLLocationManagerDelegate（仅 SpringBoard 真正调用）

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *loc = locations.firstObject;
    [self cacAlways:@"[gps] didUpdateLocations n=%lu lat=%.5f lon=%.5f acc=%.0f",
        (unsigned long)locations.count,
        loc ? loc.coordinate.latitude  : 0.0,
        loc ? loc.coordinate.longitude : 0.0,
        loc ? loc.horizontalAccuracy   : -1.0];
    if (!loc || !(loc.coordinate.latitude != 0.0) || !(loc.coordinate.longitude != 0.0)) {
        [manager stopUpdatingLocation];
        [self cacGPSFail]; return;
    }
    CLLocationCoordinate2D c = loc.coordinate;
    [manager stopUpdatingLocation];
    __weak typeof(self) w = self;
    CLGeocoder *geo = [[CLGeocoder alloc] init];
    [geo reverseGeocodeLocation:loc completionHandler:^(NSArray<CLPlacemark *> *pm, NSError *err) {
        __strong typeof(w) ss = w; if (!ss) return;
        NSString *name = nil;
        if (pm.count) {
            CLPlacemark *p = pm[0];
            name = p.locality ?: p.administrativeArea ?: p.name;
        }
        if (!name) name = [NSString stringWithFormat:@"%.2f,%.2f", c.latitude, c.longitude];
        [ss cacAlways:@"[gps] 反向地理编码 city=%@ err=%@", name,
                        err ? err.localizedDescription : @"(无)"];
        [ss cacGPSCommit:c name:name];
    }];
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    [self cacAlways:@"[gps] didFailWithError domain=%@ code=%ld %@",
        error.domain, (long)error.code, error.localizedDescription ?: @""];
    [manager stopUpdatingLocation];
    [self cacGPSFail];
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    CLAuthorizationStatus st = manager.authorizationStatus;
    [self cacAlways:@"[gps] 授权变化 → %d", (int)st];
    if (st == kCLAuthorizationStatusDenied || st == kCLAuthorizationStatusRestricted) {
        if (_gpsReqPending) [self cacGPSFail];
    }
}

@end
