//
//  CACBubbleExtra.m
//  CallAssistStatusBar
//
//  v0.9.325
//  ────────────────────────────────────────────────────────────────
//  背景：快捷时间胶囊来自第三方 DateInfo.dylib（只有二进制、没有源码）。
//  往气泡里加行只能：hook -[DIBubbleView layoutSubviews]，在原布局跑完之后
//  插自己的子视图；同时接管高度（preferredSize / activeSize / activeCardHeight），
//  否则新行会被裁掉。
//
//  实测几何（2026-12-07，202x610.5 气泡，内容宽 178，左右各 12）：
//    y=18   日期      y=37  时间
//    y=58   节日胶囊(2x2)
//    y=98.5 分隔线    y=106 城市  y=130 天气图标/温度  y=158 天气趋势(降雨提醒)
//    y=177.5 分隔线   y=185.5/206.5/227.5 三天预报  y=247.5 更新时间
//    y=263.5 系统工具卡(高 318)     y=587.5 网速条(高 23，底部锚定)
//
//  本版插入三行：
//    ① 日出日落（三天预报上方，带图标）
//    ② 穿衣建议（紧跟日出日落）
//    ③ 机型 + iOS 版本（系统工具卡下方、网速条上方 = 倒数第二行）
//  高度：每行 16pt，全部开启 +48。
//
//  另外：
//    · 长按气泡 → 打开「快捷时间胶囊」设置页
//    · 「未来1小时降雨提醒」开关直接复用原生天气趋势行（关掉时该行隐藏且高度归零）
//    · 诊断日志：/var/mobile/Library/Preferences/cac_bubble_extra.log
//

#import "CACBubbleExtra.h"

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <sys/sysctl.h>
#import <math.h>
#import <dlfcn.h>
#import <IOKit/IOKitLib.h>

static NSString *const kCACBXDomain  = @"com.zhuifeng.dateinfo";
static NSString *const kCACBXLogPath = @"/var/mobile/Library/Preferences/cac_bubble_extra.log";
static NSString *const kCACBXCache   = @"/var/mobile/Library/Preferences/cac_bx_weather.json";
static NSString *const kCACBXOilCache = @"/var/mobile/Library/Preferences/cac_bx_oil.json";

static const void *kCACBXStateKey   = &kCACBXStateKey;   // 气泡上的 CACBXState
static IMP gCACBXOrigLayout = NULL;
static IMP gCACBXOrigPreferredSize = NULL;
static IMP gCACBXOrigTrendExtra = NULL;
static IMP gCACBXOrigPlace = NULL;      // 0.9.377：气泡上岛居中
static IMP gCACBXOrigClockTap = NULL;   // 0.9.377：单击/双击触发
static BOOL gCACBXInstalled = NO;
static NSInteger gCACBXDumpCount = 0;
static __weak UIView *gCACBXBubble = nil;
static __weak UIWindow *gCACBXHostWindow = nil;   // ★ 0.9.362：气泡收起后仍能弹面板
static UIWindowLevel const kCACBXPanelWindowLevel  = 2100.0;
static UIWindowLevel const kCACBXDetailWindowLevel = 2200.0;
static UIWindow          *gCACBXDetailWin = nil;
static UIWindow          *gCACBXPanelWin  = nil;  // 面板窗口，供 detail 取 windowScene

#pragma mark - 基础设施

static void CACBXLog(NSString *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    NSString *body = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);

    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"HH:mm:ss";
    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [df stringFromDate:[NSDate date]], body];

    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:kCACBXLogPath];
    if (fh) {
        @try { [fh seekToEndOfFile]; [fh writeData:data]; [fh closeFile]; }
        @catch (NSException *e) {}
    } else {
        [data writeToFile:kCACBXLogPath atomically:YES];
    }
}

static NSTimeInterval gCACBXPrefsAt = 0;   // ★ 0.9.350：可被 CACBXPrefsFlush 清零

static NSDictionary *CACBXPrefsDict(void) {
    static NSDictionary *cache = nil;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (cache && now - gCACBXPrefsAt < 1.5) return cache;

    NSMutableDictionary *out = [NSMutableDictionary dictionary];

    // 1) 偏好域（cfprefsd）
    CFPreferencesAppSynchronize((__bridge CFStringRef)kCACBXDomain);
    CFArrayRef keys = CFPreferencesCopyKeyList((__bridge CFStringRef)kCACBXDomain,
                                               kCFPreferencesCurrentUser,
                                               kCFPreferencesAnyHost);
    if (keys) {
        CFDictionaryRef d = CFPreferencesCopyMultiple(keys,
                                                      (__bridge CFStringRef)kCACBXDomain,
                                                      kCFPreferencesCurrentUser,
                                                      kCFPreferencesAnyHost);
        if (d) {
            [(__bridge NSDictionary *)d enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) {
                out[k] = v;
            }];
            CFRelease(d);
        }
        CFRelease(keys);
    }

    // 2) 文件兜底（rootless 真实路径）
    if (out.count == 0) {
        NSDictionary *file = [NSDictionary dictionaryWithContentsOfFile:
                              @"/var/jb/var/mobile/Library/Preferences/com.zhuifeng.dateinfo.plist"];
        if (!file) file = [NSDictionary dictionaryWithContentsOfFile:
                           @"/var/mobile/Library/Preferences/com.zhuifeng.dateinfo.plist"];
        if (file) [out addEntriesFromDictionary:file];
    }

    cache = [out copy];
    gCACBXPrefsAt = now;
    return cache;
}

/// ★ 0.9.350：设置页刚写完偏好 → 立刻作废 1.5s 缓存，否则气泡会先按旧省份画一次
static void CACBXPrefsFlush(void) { gCACBXPrefsAt = 0; }

static BOOL CACBXBoolPref(NSString *key, BOOL fallback) {
    id v = CACBXPrefsDict()[key];
    if (v == nil) return fallback;
    if ([v respondsToSelector:@selector(boolValue)]) return [v boolValue];
    return fallback;
}

static NSString *CACBXStrPref(NSString *key) {
    id v = CACBXPrefsDict()[key];
    return [v isKindOfClass:[NSString class]] ? v : nil;
}

static CGFloat CACBXFloatPref(NSString *key, CGFloat fallback) {
    id v = CACBXPrefsDict()[key];
    if (v == nil) return fallback;
    if (![v respondsToSelector:@selector(doubleValue)]) return fallback;
    return (CGFloat)[v doubleValue];
}

static id CACBXValue(UIView *v, NSString *key) {
    id out = nil;
    @try { out = [v valueForKey:key]; } @catch (NSException *e) { out = nil; }
    return out;
}

#pragma mark - 开关（缓存 delta 需要跟 preferredSize 同源）

static BOOL CACBXSunOn(void)    { return CACBXBoolPref(@"CACSunMoonEnabled", YES); }
static BOOL CACBXDressOn(void)  { return CACBXBoolPref(@"CACDressTipEnabled", YES); }
static BOOL CACBXDeviceOn(void) { return CACBXBoolPref(@"CACDeviceInfoEnabled", YES); }
static BOOL CACBXColorOn(void)  { return CACBXBoolPref(@"CACColorIconsEnabled", YES); }
static BOOL CACBXRainOn(void)   { return CACBXBoolPref(@"CACRainAlertEnabled", YES); }
static BOOL CACBXHolidayOn(void){ return CACBXBoolPref(@"CACHolidayCustomEnabled", YES); }
static BOOL CACBXSepOn(void)   { return CACBXBoolPref(@"CACRowSeparatorEnabled", YES); }
static BOOL CACBXOilOn(void)   { return CACBXBoolPref(@"CACOilPriceEnabled", YES); }
/// 0.9.377：胶囊气泡上岛（居中显示）；触发方式 0=单击显示，1=双击显示
static BOOL CACBXIslandBubbleOn(void) { return CACBXBoolPref(@"CACBubbleIslandEnabled", NO); }
static NSInteger CACBXTapMode(void) {
    NSInteger m = (NSInteger)CACBXFloatPref(@"CACBubbleTapMode", 0.0);
    return (m == 1) ? 1 : 0;
}
static NSString *CACBXOilProvince(void) {
    NSString *p = CACBXStrPref(@"CACOilProvince");
    return p.length ? p : @"浙江";
}

#pragma mark - 0.9.379 新开关
/// 充电信息总开关；0.9.380 起只在正在充电时显示，曲线改为充电动画
static BOOL CACBXChargeOn(void)   { return CACBXBoolPref(@"CACChargeInfoEnabled", YES); }
/// 0.9.388：充电动画样式 0..9
/// 0闪电跳动 1电池充能 2流光穿梭 3能量波纹 4星光闪烁 5彩虹脉冲 6能量漩涡 7心跳脉冲 8均衡律动 9星轨环绕
static NSInteger CACBXChargeAnimStyle(void) {
    NSInteger s = (NSInteger)CACBXFloatPref(@"CACChargeAnimStyle", 0.0);
    return (s >= 0 && s <= 9) ? s : 0;
}
/// 个性名称：开关 + 文本，开启后在时间行上方展示
static BOOL CACBXNicknameOn(void){ return CACBXBoolPref(@"CACNicknameEnabled", NO); }
static NSString *CACBXNickname(void) {
    NSString *s = CACBXStrPref(@"CACNicknameText");
    return s.length ? s : nil;
}
/// 万年历：点击时间弹出月历，开关控制是否接管点击
static BOOL CACBXCalendarOn(void){ return CACBXBoolPref(@"CACCalendarEnabled", YES); }

/// 0.9.388：充电采样 + 预计充满（IOPMPowerSource，每秒一次）
#define kCACBXChargeSamples 90
#define kCACBXChargeHist    180
static double   gCACBXChargeWatts[kCACBXChargeSamples];
static NSInteger gCACBXChargeCount = 0;      // 已采样总数
static double   gCACBXChargeNowWatts = 0.0;  // 充电功率（优先适配器标称）
static double   gCACBXChargeBattWatts = 0.0; // 真正进入电池的功率（V*I）
static double   gCACBXChargeNowAmps  = 0.0;
static BOOL     gCACBXChargePlugged  = NO;
static BOOL     gCACBXChargeIsCharging = NO;
static NSInteger gCACBXChargeCapacity = -1;  // 当前电量百分比
static double   gCACBXChargeFullWatts = 0.0; // 适配器峰值功率参考
static double   gCACBXChargeFullWh = 0.0;    // 由电池容量与电压算出的满电能量 Wh
static NSTimeInterval gCACBXChargeHistT[kCACBXChargeHist];
static NSInteger gCACBXChargeHistCap[kCACBXChargeHist];
static NSInteger gCACBXChargeHistCount = 0;
static BOOL     gCACBXChargeSession = NO;

/// 读一次电池状态，更新全局采样值；返回本次功率(W)
static double CACBXSampleChargeOnce(void) {
    double watts = 0.0;
    io_service_t svc = IOServiceGetMatchingService((mach_port_t)0,
        IOServiceMatching("IOPMPowerSource"));
    if (!svc) return 0.0;
    CFMutableDictionaryRef props = NULL;
    kern_return_t kr = IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0);
    IOObjectRelease(svc);
    if (kr != 0 || !props) return 0.0;
    NSDictionary *d = (__bridge_transfer NSDictionary *)props;

    BOOL external = [d[@"ExternalConnected"] boolValue];
    BOOL charging = [d[@"IsCharging"] boolValue];
    NSInteger cap = [d[@"CurrentCapacity"] integerValue];
    long long voltage = [d[@"Voltage"] longLongValue];      // mV
    long long amp = [d[@"InstantAmperage"] longLongValue];  // mA（有符号）
    if (amp == 0) amp = [d[@"Amperage"] longLongValue];

    double volts = (double)voltage / 1000.0;
    if (volts < 2.0 || volts > 5.5) volts = 3.85;

    gCACBXChargePlugged    = external;
    gCACBXChargeIsCharging = external && charging;
    gCACBXChargeCapacity   = (cap >= 0 && cap <= 100) ? cap : -1;
    gCACBXChargeNowAmps    = fabs((double)amp) / 1000.0;    // A

    NSDictionary *adapter = [d[@"AdapterDetails"] isKindOfClass:[NSDictionary class]]
                          ? d[@"AdapterDetails"] : nil;
    watts = [adapter[@"Watts"] doubleValue];
    if (watts <= 0 && adapter) {
        double v = [adapter[@"Voltage"] doubleValue];
        double c = [adapter[@"Current"] doubleValue];
        if (v > 0 && c > 0) watts = (v / 1000.0) * (c / 1000.0);
    }
    // 真正进入电池的功率：电压 × 电流（比适配器标称瓦数更贴近实际充电速度）
    double battW = 0.0;
    if (external && charging && amp != 0) battW = fabs(volts * ((double)amp / 1000.0));
    if (battW <= 0.05 && watts > 0) battW = watts * 0.88;   // 无电流读数时按 88% 效率折算
    gCACBXChargeBattWatts = (external && charging) ? battW : 0.0;
    gCACBXChargeNowWatts  = (external && charging) ? (watts > 0 ? watts : battW) : 0.0;

    // 满电能量：NominalChargeCapacity / AppleRawMaxCapacity / DesignCapacity（mAh）× 当前电压
    long long mah = [d[@"NominalChargeCapacity"] longLongValue];
    if (mah <= 100 || mah > 80000) mah = [d[@"AppleRawMaxCapacity"] longLongValue];
    if (mah <= 100 || mah > 80000) mah = [d[@"DesignCapacity"] longLongValue];
    if (mah > 100 && mah <= 80000) gCACBXChargeFullWh = ((double)mah / 1000.0) * volts;

    // 功率环形缓冲
    NSInteger idx = gCACBXChargeCount % kCACBXChargeSamples;
    gCACBXChargeWatts[idx] = gCACBXChargeNowWatts;
    gCACBXChargeCount++;
    if (gCACBXChargeNowWatts > gCACBXChargeFullWatts) gCACBXChargeFullWatts = gCACBXChargeNowWatts;

    // 电量历史：充电会话内按秒记录，用于「实测充电速度」估算（能自动体现 80% 后的涓流减速）
    if (gCACBXChargeIsCharging && gCACBXChargeCapacity >= 0 && gCACBXChargeCapacity < 100) {
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (!gCACBXChargeSession) {
            gCACBXChargeSession = YES;
            gCACBXChargeHistCount = 0;
        }
        if (gCACBXChargeHistCount > 0) {
            NSInteger lastIdx = (gCACBXChargeHistCount - 1) % kCACBXChargeHist;
            // 拔插重来 / 电量突降 → 重新开一段历史
            if (gCACBXChargeCapacity < gCACBXChargeHistCap[lastIdx] - 2) {
                gCACBXChargeHistCount = 0;
            }
        }
        NSInteger hi = gCACBXChargeHistCount % kCACBXChargeHist;
        gCACBXChargeHistT[hi] = now;
        gCACBXChargeHistCap[hi] = gCACBXChargeCapacity;
        gCACBXChargeHistCount++;
    } else if (!gCACBXChargeIsCharging || gCACBXChargeCapacity >= 100) {
        gCACBXChargeSession = NO;
        gCACBXChargeHistCount = 0;
    }
    return watts;
}

/// 用最近 5 分钟电量变化做线性回归，得到真实充电速度（%/小时）；样本不足返回 -1
static double CACBXChargeMeasuredRatePerHour(void) {
    NSInteger total = MIN(gCACBXChargeHistCount, (NSInteger)kCACBXChargeHist);
    if (total < 3) return -1.0;
    NSInteger newestIdx = (gCACBXChargeHistCount - 1) % kCACBXChargeHist;
    NSTimeInterval newestT = gCACBXChargeHistT[newestIdx];
    double sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
    double n = 0.0;
    NSTimeInterval firstT = 0.0, lastT = 0.0;
    NSInteger firstCap = 0, lastCap = 0;
    BOOL has = NO;
    for (NSInteger i = 0; i < total; i++) {
        NSInteger idx = (gCACBXChargeHistCount - total + i) % kCACBXChargeHist;
        NSTimeInterval t = gCACBXChargeHistT[idx];
        if (newestT - t > 300.0) continue;          // 只看最近 5 分钟
        double dt = t - newestT;                    // ≤ 0
        double cv = (double)gCACBXChargeHistCap[idx];
        if (!has) { firstT = t; firstCap = (NSInteger)cv; has = YES; }
        lastT = t; lastCap = (NSInteger)cv;
        sx += dt; sy += cv; sxx += dt * dt; sxy += dt * cv;
        n += 1.0;
    }
    if (n < 3.0) return -1.0;
    if (lastT - firstT < 25.0) return -1.0;         // 至少 25 秒才够算速度
    if (lastCap <= firstCap) return -1.0;           // 电量还没涨，先交给能量法
    double den = n * sxx - sx * sx;
    if (den <= 1e-9) return -1.0;
    double slopePerSec = (n * sxy - sx * sy) / den; // %/秒
    if (slopePerSec <= 0.0) return -1.0;
    double ratePerHour = slopePerSec * 3600.0;
    if (ratePerHour < 1.0 || ratePerHour > 250.0) return -1.0;
    return ratePerHour;
}

static NSString *CACBXFormatRemainHours(double hours) {
    if (hours <= 0.02) return @"即将充满";
    if (hours > 12.0) return @"10 小时以上";
    NSInteger mins = (NSInteger)llround(hours * 60.0);
    if (mins < 1) mins = 1;
    if (mins < 60) return [NSString stringWithFormat:@"%ld 分钟", (long)mins];
    return [NSString stringWithFormat:@"%ld 小时 %02ld 分", (long)(mins / 60), (long)(mins % 60)];
}

/// 预计充满剩余时间：优先用最近实测充电速度（%/小时）推算，
/// 样本不足时退回「满电 Wh × 剩余百分比 ÷ 实际进电池功率」，并按 80% 涓流做衰减修正。
static NSString *CACBXChargeRemainText(void) {
    if (!gCACBXChargePlugged) return nil;
    if (gCACBXChargeCapacity >= 100) return @"已充满";
    if (!gCACBXChargeIsCharging) return @"暂停充电";
    if (gCACBXChargeCapacity < 0) return @"计算中";

    double cap = (double)gCACBXChargeCapacity;
    // 1) 实测充电速度
    double rate = CACBXChargeMeasuredRatePerHour();
    if (rate > 0.5) {
        double hours = (100.0 - cap) / rate;
        return CACBXFormatRemainHours(hours);
    }
    // 2) 能量估算法
    double w = gCACBXChargeBattWatts;
    if (w < 0.2) {
        double sum = 0.0; NSInteger n = 0;
        NSInteger total = MIN(gCACBXChargeCount, (NSInteger)kCACBXChargeSamples);
        for (NSInteger i = 0; i < total; i++) {
            double v = gCACBXChargeWatts[i];
            if (v > 0.2) { sum += v; n++; }
        }
        w = (n > 0) ? (sum / n) : gCACBXChargeNowWatts;
    }
    if (w < 0.2) return @"计算中";
    double fullWh = (gCACBXChargeFullWh > 3.0 && gCACBXChargeFullWh < 30.0) ? gCACBXChargeFullWh : 13.0;
    double needWh = fullWh * (100.0 - cap) / 100.0;
    double hours = needWh / w;
    // 80% 以后进入恒压阶段，速度明显放缓
    if (cap >= 90.0) hours *= 1.65;
    else if (cap >= 80.0) hours *= 1.28;
    else if (cap >= 70.0) hours *= 1.10;
    return CACBXFormatRemainHours(hours);
}

/// 0.9.380：三款预设充电动画，取代原来的绿色功率曲线。
///  0 闪电跳动：三颗闪电依次呼吸；1 电池充能：电量条往复充能；2 流光穿梭：三点沿轨道跑动。
static UIView *CACBXChargeBoltView(CGFloat size, UIColor *color) {
    UIImage *img = [UIImage systemImageNamed:@"bolt.fill"];
    if (img) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
        iv.frame = CGRectMake(0, 0, size, size);
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.tintColor = color;
        return iv;
    }
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, size, size)];
    l.text = @"⚡";
    l.font = [UIFont systemFontOfSize:size - 1];
    l.textColor = color;
    l.textAlignment = NSTextAlignmentCenter;
    return l;
}

@interface CACBXChargeAnimView : UIView
@property (nonatomic) NSInteger style;
@end

@implementation CACBXChargeAnimView {
    NSInteger _builtStyle;
    NSInteger _lastW;
    NSInteger _lastH;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = YES;
        _builtStyle = -1;
        _lastW = 0;
        _lastH = 0;
    }
    return self;
}

- (void)setStyle:(NSInteger)style {
    if (_style == style) return;
    _style = style;
    [self cacBuildAnim];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    NSInteger w = (NSInteger)CGRectGetWidth(self.bounds);
    NSInteger h = (NSInteger)CGRectGetHeight(self.bounds);
    if (_builtStyle != _style || w != _lastW || h != _lastH) [self cacBuildAnim];
}

- (void)cacBuildAnim {
    for (UIView *v in [self.subviews copy]) [v removeFromSuperview];
    _builtStyle = _style;
    _lastW = (NSInteger)CGRectGetWidth(self.bounds);
    _lastH = (NSInteger)CGRectGetHeight(self.bounds);

    CGFloat H = CGRectGetHeight(self.bounds);
    BOOL colored = CACBXColorOn();
    UIColor *main = colored ? [UIColor systemGreenColor] : [UIColor secondaryLabelColor];
    UIColor *warm = colored ? [UIColor systemYellowColor] : [UIColor secondaryLabelColor];

    if (_style == 0) {
        for (NSInteger i = 0; i < 3; i++) {
            UIView *bolt = CACBXChargeBoltView(16, warm);
            bolt.frame = CGRectMake(4 + i * 22, (H - 16) / 2.0, 16, 16);
            [self addSubview:bolt];

            CAKeyframeAnimation *pulse = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
            pulse.values = @[@0.55f, @1.14f, @0.92f, @0.55f];
            pulse.keyTimes = @[@0.0f, @0.30f, @0.58f, @1.0f];
            pulse.duration = 1.26;
            pulse.repeatCount = HUGE_VALF;
            pulse.beginTime = CACurrentMediaTime() + i * 0.18;
            [bolt.layer addAnimation:pulse forKey:@"cacBoltPulse"];

            CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
            fade.fromValue = @0.35f;
            fade.toValue = @1.0f;
            fade.duration = 0.63;
            fade.autoreverses = YES;
            fade.repeatCount = HUGE_VALF;
            fade.beginTime = CACurrentMediaTime() + i * 0.18;
            [bolt.layer addAnimation:fade forKey:@"cacBoltFade"];
        }
        return;
    }

    if (_style == 1) {
        UIView *shell = [[UIView alloc] initWithFrame:CGRectMake(2, (H - 13) / 2.0, 38, 13)];
        shell.layer.borderWidth = 1.3;
        shell.layer.borderColor = main.CGColor;
        shell.layer.cornerRadius = 3.2;
        shell.backgroundColor = [UIColor clearColor];
        [self addSubview:shell];

        UIView *cap = [[UIView alloc] initWithFrame:CGRectMake(41, (H - 5) / 2.0, 2.5, 5)];
        cap.backgroundColor = main;
        cap.layer.cornerRadius = 1.0;
        [self addSubview:cap];

        UIView *fill = [[UIView alloc] initWithFrame:CGRectMake(4, (H - 8) / 2.0, 34, 8)];
        fill.backgroundColor = [main colorWithAlphaComponent:0.85];
        fill.layer.cornerRadius = 2.0;
        fill.layer.anchorPoint = CGPointMake(0, 0.5);
        fill.frame = CGRectMake(4, (H - 8) / 2.0, 34, 8);
        [self insertSubview:fill aboveSubview:shell];
        CABasicAnimation *charge = [CABasicAnimation animationWithKeyPath:@"transform.scale.x"];
        charge.fromValue = @0.08f;
        charge.toValue = @1.0f;
        charge.duration = 1.45;
        charge.autoreverses = YES;
        charge.repeatCount = HUGE_VALF;
        charge.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [fill.layer addAnimation:charge forKey:@"cacBatteryFill"];

        UIView *bolt = CACBXChargeBoltView(17, warm);
        bolt.frame = CGRectMake(49, (H - 17) / 2.0, 17, 17);
        [self addSubview:bolt];
        CABasicAnimation *blink = [CABasicAnimation animationWithKeyPath:@"opacity"];
        blink.fromValue = @0.45f;
        blink.toValue = @1.0f;
        blink.duration = 0.72;
        blink.autoreverses = YES;
        blink.repeatCount = HUGE_VALF;
        [bolt.layer addAnimation:blink forKey:@"cacBatteryBolt"];
        return;
    }

    if (_style == 2) {
        // style == 2：三点流光
        UIView *track = [[UIView alloc] initWithFrame:CGRectMake(2, (H - 9) / 2.0, 50, 9)];
        track.layer.borderWidth = 1.0;
        track.layer.borderColor = [main colorWithAlphaComponent:0.55].CGColor;
        track.layer.cornerRadius = 4.5;
        track.backgroundColor = [main colorWithAlphaComponent:0.08];
        [self addSubview:track];

        for (NSInteger i = 0; i < 3; i++) {
            UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(4, (H - 6) / 2.0, 6, 6)];
            dot.backgroundColor = (i == 1 && colored) ? [UIColor systemBlueColor] : main;
            dot.layer.cornerRadius = 3.0;
            [self insertSubview:dot aboveSubview:track];

            CAKeyframeAnimation *move = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
            move.values = @[@5.0f, @19.0f, @34.0f, @46.0f, @34.0f, @19.0f, @5.0f];
            move.duration = 1.8;
            move.repeatCount = HUGE_VALF;
            move.beginTime = CACurrentMediaTime() + i * 0.22;
            move.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            [dot.layer addAnimation:move forKey:@"cacFlowX"];

            CABasicAnimation *glow = [CABasicAnimation animationWithKeyPath:@"opacity"];
            glow.fromValue = @0.35f;
            glow.toValue = @1.0f;
            glow.duration = 0.9;
            glow.autoreverses = YES;
            glow.repeatCount = HUGE_VALF;
            [dot.layer addAnimation:glow forKey:@"cacFlowGlow"];
        }

        UIView *bolt = CACBXChargeBoltView(17, warm);
        bolt.frame = CGRectMake(58, (H - 17) / 2.0, 17, 17);
        [self addSubview:bolt];
        return;
    }

    if (_style == 3) {
        // style == 3：能量波纹 —— 中心闪电 + 三圈向外扩散的波纹
        CGFloat cx = 20.0;
        CGFloat cy = H / 2.0;
        UIColor *waveColor = colored ? [UIColor systemTealColor] : [UIColor secondaryLabelColor];
        for (NSInteger i = 0; i < 3; i++) {
            UIView *ring = [[UIView alloc] initWithFrame:CGRectMake(cx - 8, cy - 8, 16, 16)];
            ring.backgroundColor = [UIColor clearColor];
            ring.layer.borderWidth = 1.4;
            ring.layer.borderColor = waveColor.CGColor;
            ring.layer.cornerRadius = 8.0;
            [self addSubview:ring];

            CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
            scale.fromValue = @0.45f;
            scale.toValue = @2.35f;
            scale.duration = 2.1;
            scale.repeatCount = HUGE_VALF;
            scale.beginTime = CACurrentMediaTime() + i * 0.7;
            scale.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            [ring.layer addAnimation:scale forKey:@"cacWaveScale"];

            CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
            fade.fromValue = @0.85f;
            fade.toValue = @0.0f;
            fade.duration = 2.1;
            fade.repeatCount = HUGE_VALF;
            fade.beginTime = CACurrentMediaTime() + i * 0.7;
            fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            [ring.layer addAnimation:fade forKey:@"cacWaveFade"];
        }
        UIView *bolt = CACBXChargeBoltView(16, warm);
        bolt.frame = CGRectMake(cx - 8, cy - 8, 16, 16);
        [self addSubview:bolt];
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        pulse.fromValue = @0.82f;
        pulse.toValue = @1.12f;
        pulse.duration = 0.7;
        pulse.autoreverses = YES;
        pulse.repeatCount = HUGE_VALF;
        [bolt.layer addAnimation:pulse forKey:@"cacWaveBolt"];

        UIView *bolt2 = CACBXChargeBoltView(15, main);
        bolt2.frame = CGRectMake(50, cy - 7.5, 15, 15);
        [self addSubview:bolt2];
        CABasicAnimation *blink = [CABasicAnimation animationWithKeyPath:@"opacity"];
        blink.fromValue = @0.35f;
        blink.toValue = @1.0f;
        blink.duration = 0.8;
        blink.autoreverses = YES;
        blink.repeatCount = HUGE_VALF;
        [bolt2.layer addAnimation:blink forKey:@"cacWaveBolt2"];
        return;
    }

    if (_style == 4) {
        // style == 4：星光闪烁 —— 多颗星芒错落闪烁
        NSArray *xs = @[@6.0, @20.0, @35.0, @50.0, @63.0];
        NSArray *ys = @[@0.30, @0.68, @0.28, @0.66, @0.36];
        NSArray *sizes = @[@12.0, @10.0, @14.0, @10.0, @12.0];
        NSArray *colors = colored ? @[[UIColor systemYellowColor], [UIColor systemOrangeColor],
                                      [UIColor systemYellowColor], [UIColor systemPinkColor],
                                      [UIColor systemYellowColor]]
                                  : @[[UIColor secondaryLabelColor]];
        for (NSInteger i = 0; i < xs.count; i++) {
            CGFloat sz = [sizes[i] doubleValue];
            UILabel *star = [[UILabel alloc] initWithFrame:CGRectMake([xs[i] doubleValue], H * [ys[i] doubleValue] - sz / 2.0, sz, sz)];
            star.text = @"✦";
            star.font = [UIFont systemFontOfSize:sz - 1];
            star.textAlignment = NSTextAlignmentCenter;
            star.textColor = colors[i % colors.count];
            [self addSubview:star];

            CAKeyframeAnimation *tw = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
            tw.values = @[@0.35f, @1.18f, @0.55f, @0.9f, @0.35f];
            tw.keyTimes = @[@0.0f, @0.25f, @0.5f, @0.75f, @1.0f];
            tw.duration = 1.7 + (i % 3) * 0.25;
            tw.repeatCount = HUGE_VALF;
            tw.beginTime = CACurrentMediaTime() + i * 0.23;
            [star.layer addAnimation:tw forKey:@"cacStarTwinkle"];

            CABasicAnimation *rot = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            rot.fromValue = @(-0.35f);
            rot.toValue = @(0.35f);
            rot.duration = 1.1 + (i % 2) * 0.3;
            rot.autoreverses = YES;
            rot.repeatCount = HUGE_VALF;
            [star.layer addAnimation:rot forKey:@"cacStarRotate"];
        }
        UIView *bolt = CACBXChargeBoltView(13, warm);
        bolt.frame = CGRectMake(33, (H - 13) / 2.0, 13, 13);
        [self addSubview:bolt];
        return;
    }

    if (_style == 5) {
        // style == 5：彩虹脉冲 —— 彩虹渐变条 + 高光扫过
        CAGradientLayer *rainbow = [CAGradientLayer layer];
        rainbow.frame = CGRectMake(2, (H - 10) / 2.0, 54, 10);
        rainbow.cornerRadius = 5.0;
        rainbow.startPoint = CGPointMake(0, 0.5);
        rainbow.endPoint = CGPointMake(1, 0.5);
        rainbow.colors = colored
            ? @[(id)[UIColor systemRedColor].CGColor, (id)[UIColor systemOrangeColor].CGColor,
                (id)[UIColor systemYellowColor].CGColor, (id)[UIColor systemGreenColor].CGColor,
                (id)[UIColor systemTealColor].CGColor, (id)[UIColor systemBlueColor].CGColor,
                (id)[UIColor systemPurpleColor].CGColor]
            : @[(id)[UIColor secondaryLabelColor].CGColor, (id)[UIColor tertiaryLabelColor].CGColor,
                (id)[UIColor secondaryLabelColor].CGColor];
        [self.layer addSublayer:rainbow];
        CABasicAnimation *breathe = [CABasicAnimation animationWithKeyPath:@"opacity"];
        breathe.fromValue = @0.45f;
        breathe.toValue = @1.0f;
        breathe.duration = 0.95;
        breathe.autoreverses = YES;
        breathe.repeatCount = HUGE_VALF;
        [rainbow addAnimation:breathe forKey:@"cacRainbowBreathe"];

        UIView *shine = [[UIView alloc] initWithFrame:CGRectMake(0, (H - 10) / 2.0, 12, 10)];
        shine.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.55];
        shine.layer.cornerRadius = 5.0;
        [self addSubview:shine];
        CAKeyframeAnimation *sweep = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
        sweep.values = @[@2.0f, @56.0f, @56.0f, @2.0f];
        sweep.keyTimes = @[@0.0f, @0.45f, @0.55f, @1.0f];
        sweep.duration = 1.9;
        sweep.repeatCount = HUGE_VALF;
        sweep.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [shine.layer addAnimation:sweep forKey:@"cacRainbowSweep"];

        UIView *bolt = CACBXChargeBoltView(17, warm);
        bolt.frame = CGRectMake(60, (H - 17) / 2.0, 17, 17);
        [self addSubview:bolt];
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        pulse.fromValue = @0.85f;
        pulse.toValue = @1.15f;
        pulse.duration = 0.62;
        pulse.autoreverses = YES;
        pulse.repeatCount = HUGE_VALF;
        [bolt.layer addAnimation:pulse forKey:@"cacRainbowBolt"];
        return;
    }

    if (_style == 6) {
        // style == 6：能量漩涡 —— 两圈反向旋转的圆弧 + 中心闪电
        CGFloat cx = 22.0, cy = H / 2.0;
        UIColor *c1 = colored ? [UIColor systemIndigoColor] : [UIColor secondaryLabelColor];
        UIColor *c2 = colored ? [UIColor systemTealColor] : [UIColor tertiaryLabelColor];
        for (NSInteger i = 0; i < 2; i++) {
            CGFloat r = (i == 0) ? 12.0 : 7.5;
            CAShapeLayer *arc = [CAShapeLayer layer];
            arc.frame = CGRectMake(cx - r, cy - r, r * 2.0, r * 2.0);
            UIBezierPath *bp = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(1.5, 1.5, r * 2.0 - 3.0, r * 2.0 - 3.0)];
            arc.path = bp.CGPath;
            arc.fillColor = [UIColor clearColor].CGColor;
            arc.strokeColor = ((i == 0) ? c1 : c2).CGColor;
            arc.lineWidth = 2.0;
            arc.lineCap = kCALineCapRound;
            arc.strokeStart = 0.0;
            arc.strokeEnd = 0.62;
            [self.layer addSublayer:arc];
            CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            spin.fromValue = @(0.0);
            spin.toValue = @((i == 0) ? (M_PI * 2.0) : (-M_PI * 2.0));
            spin.duration = (i == 0) ? 1.5 : 0.95;
            spin.repeatCount = HUGE_VALF;
            [arc addAnimation:spin forKey:@"cacVortexSpin"];
        }
        UIView *bolt = CACBXChargeBoltView(15, warm);
        bolt.frame = CGRectMake(cx - 7.5, cy - 7.5, 15, 15);
        [self addSubview:bolt];
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
        pulse.fromValue = @0.55f; pulse.toValue = @1.0f;
        pulse.duration = 0.55; pulse.autoreverses = YES; pulse.repeatCount = HUGE_VALF;
        [bolt.layer addAnimation:pulse forKey:@"cacVortexBolt"];

        UIView *bolt2 = CACBXChargeBoltView(14, main);
        bolt2.frame = CGRectMake(53, cy - 7.0, 14, 14);
        [self addSubview:bolt2];
        CABasicAnimation *pulse2 = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        pulse2.fromValue = @0.82f; pulse2.toValue = @1.18f;
        pulse2.duration = 0.72; pulse2.autoreverses = YES; pulse2.repeatCount = HUGE_VALF;
        [bolt2.layer addAnimation:pulse2 forKey:@"cacVortexBolt2"];
        return;
    }

    if (_style == 7) {
        // style == 7：心跳脉冲 —— 心电波形逐段画出 + 右侧闪电
        CGFloat cy = H / 2.0;
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(3.0, cy)];
        [p addLineToPoint:CGPointMake(15.0, cy)];
        [p addLineToPoint:CGPointMake(20.0, cy - 6.0)];
        [p addLineToPoint:CGPointMake(25.0, cy + 7.0)];
        [p addLineToPoint:CGPointMake(30.0, cy - 9.0)];
        [p addLineToPoint:CGPointMake(35.0, cy + 3.5)];
        [p addLineToPoint:CGPointMake(40.0, cy)];
        [p addLineToPoint:CGPointMake(56.0, cy)];
        CAShapeLayer *ecg = [CAShapeLayer layer];
        ecg.frame = self.bounds;
        ecg.path = p.CGPath;
        ecg.fillColor = [UIColor clearColor].CGColor;
        ecg.strokeColor = main.CGColor;
        ecg.lineWidth = 1.8;
        ecg.lineCap = kCALineCapRound;
        ecg.lineJoin = kCALineJoinRound;
        [self.layer addSublayer:ecg];

        CABasicAnimation *draw = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        draw.fromValue = @0.0f;
        draw.toValue = @1.0f;
        draw.duration = 1.35;
        draw.repeatCount = HUGE_VALF;
        draw.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [ecg addAnimation:draw forKey:@"cacEcgDraw"];
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @0.25f; fade.toValue = @1.0f;
        fade.duration = 0.68; fade.autoreverses = YES; fade.repeatCount = HUGE_VALF;
        [ecg addAnimation:fade forKey:@"cacEcgFade"];

        UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(56.5, cy - 2.5, 5, 5)];
        dot.backgroundColor = main;
        dot.layer.cornerRadius = 2.5;
        [self addSubview:dot];
        CABasicAnimation *blink = [CABasicAnimation animationWithKeyPath:@"opacity"];
        blink.fromValue = @0.2f; blink.toValue = @1.0f;
        blink.duration = 0.6; blink.autoreverses = YES; blink.repeatCount = HUGE_VALF;
        [dot.layer addAnimation:blink forKey:@"cacEcgDot"];

        UIView *bolt = CACBXChargeBoltView(15, warm);
        bolt.frame = CGRectMake(61, cy - 7.5, 15, 15);
        [self addSubview:bolt];
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        pulse.fromValue = @0.85f; pulse.toValue = @1.15f;
        pulse.duration = 0.5; pulse.autoreverses = YES; pulse.repeatCount = HUGE_VALF;
        [bolt.layer addAnimation:pulse forKey:@"cacEcgBolt"];
        return;
    }

    if (_style == 8) {
        // style == 8：均衡律动 —— 三根电量柱错落起伏
        UIView *shell = [[UIView alloc] initWithFrame:CGRectMake(4, (H - 14) / 2.0, 42, 14)];
        shell.layer.borderWidth = 1.1;
        shell.layer.borderColor = [main colorWithAlphaComponent:0.55].CGColor;
        shell.layer.cornerRadius = 7.0;
        shell.backgroundColor = [main colorWithAlphaComponent:0.06];
        [self addSubview:shell];

        NSArray *cols = colored ? @[[UIColor systemGreenColor], [UIColor systemTealColor], [UIColor systemBlueColor]]
                                : @[[UIColor secondaryLabelColor]];
        for (NSInteger i = 0; i < 3; i++) {
            UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(8 + i * 10.0, 3.0, 6.0, 8.0)];
            bar.backgroundColor = cols[i % cols.count];
            bar.layer.cornerRadius = 3.0;
            bar.layer.anchorPoint = CGPointMake(0.5, 1.0);
            bar.center = CGPointMake(8 + i * 10.0 + 3.0, 11.0);
            [shell addSubview:bar];

            CABasicAnimation *bounce = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
            bounce.fromValue = @0.22f;
            bounce.toValue = @1.0f;
            bounce.duration = 0.62;
            bounce.autoreverses = YES;
            bounce.repeatCount = HUGE_VALF;
            bounce.beginTime = CACurrentMediaTime() + i * 0.16;
            bounce.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            [bar.layer addAnimation:bounce forKey:@"cacEqBounce"];

            CABasicAnimation *glow = [CABasicAnimation animationWithKeyPath:@"opacity"];
            glow.fromValue = @0.45f; glow.toValue = @1.0f;
            glow.duration = 0.62; glow.autoreverses = YES; glow.repeatCount = HUGE_VALF;
            glow.beginTime = CACurrentMediaTime() + i * 0.16;
            [bar.layer addAnimation:glow forKey:@"cacEqGlow"];
        }
        UIView *bolt = CACBXChargeBoltView(17, warm);
        bolt.frame = CGRectMake(50, (H - 17) / 2.0, 17, 17);
        [self addSubview:bolt];
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
        pulse.fromValue = @0.4f; pulse.toValue = @1.0f;
        pulse.duration = 0.8; pulse.autoreverses = YES; pulse.repeatCount = HUGE_VALF;
        [bolt.layer addAnimation:pulse forKey:@"cacEqBolt"];
        return;
    }

    if (_style == 9) {
        // style == 9：星轨环绕 —— 两颗卫星沿不同轨道绕中心闪电旋转
        CGFloat cx = 21.0, cy = H / 2.0;
        for (NSInteger i = 0; i < 2; i++) {
            CGFloat orbitR = (i == 0) ? 13.0 : 8.0;
            UIView *orbit = [[UIView alloc] initWithFrame:CGRectMake(cx - orbitR, cy - orbitR, orbitR * 2.0, orbitR * 2.0)];
            orbit.backgroundColor = [UIColor clearColor];
            [self addSubview:orbit];

            CAShapeLayer *track = [CAShapeLayer layer];
            track.frame = CGRectMake(0, 0, orbitR * 2.0, orbitR * 2.0);
            track.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0.8, 0.8, orbitR * 2.0 - 1.6, orbitR * 2.0 - 1.6)].CGPath;
            track.fillColor = [UIColor clearColor].CGColor;
            track.strokeColor = [main colorWithAlphaComponent:(i == 0 ? 0.35 : 0.55)].CGColor;
            track.lineWidth = 0.9;
            [orbit.layer addSublayer:track];

            UIView *sat = [[UIView alloc] initWithFrame:CGRectMake(orbitR - 2.5, -1.5, 5, 5)];
            sat.backgroundColor = colored ? ((i == 0) ? [UIColor systemYellowColor] : [UIColor systemPinkColor]) : main;
            sat.layer.cornerRadius = 2.5;
            sat.layer.shadowColor = sat.backgroundColor.CGColor;
            sat.layer.shadowOpacity = 0.9;
            sat.layer.shadowRadius = 2.5;
            sat.layer.shadowOffset = CGSizeZero;
            [orbit addSubview:sat];

            CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            spin.fromValue = @(0.0);
            spin.toValue = @((i == 0) ? (M_PI * 2.0) : (-M_PI * 2.0));
            spin.duration = (i == 0) ? 1.9 : 1.15;
            spin.repeatCount = HUGE_VALF;
            [orbit.layer addAnimation:spin forKey:@"cacOrbitSpin"];
        }
        UIView *bolt = CACBXChargeBoltView(15, warm);
        bolt.frame = CGRectMake(cx - 7.5, cy - 7.5, 15, 15);
        [self addSubview:bolt];
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        pulse.fromValue = @0.85f; pulse.toValue = @1.15f;
        pulse.duration = 0.66; pulse.autoreverses = YES; pulse.repeatCount = HUGE_VALF;
        [bolt.layer addAnimation:pulse forKey:@"cacOrbitBolt"];

        UIView *bolt2 = CACBXChargeBoltView(16, main);
        bolt2.frame = CGRectMake(52, cy - 8.0, 16, 16);
        [self addSubview:bolt2];
        CABasicAnimation *blink = [CABasicAnimation animationWithKeyPath:@"opacity"];
        blink.fromValue = @0.4f; blink.toValue = @1.0f;
        blink.duration = 0.85; blink.autoreverses = YES; blink.repeatCount = HUGE_VALF;
        [bolt2.layer addAnimation:blink forKey:@"cacOrbitBolt2"];
        return;
    }
}
@end

static const CGFloat kCACBXRowH = 16.0;   // 行高 15 + 间距 1
// ★ 0.9.330：气泡底部有圆角 + 9pt 小箭头区，网速条贴到 bounds 底边会被圆角裁掉，
//   所以在 preferredSize 里额外留 14pt 底部安全区（网速条本身高固定 23，不再拉伸）。
// ★ 0.9.350：底栏从 71 压到 30（文字 12pt 贴底栏上沿），留白同步 46 → 10，
//   保证底栏顶边仍然正好落在油价四价行下方（不会把整块往下推出一大片空白）。
static const CGFloat kCACBXBottomPad = 4.0;   // 0.9.365：底栏 30→24，安全区同步 10→4
// ★ 0.9.346：底部新增 分隔线(2) + 油价标题行(16) + 油价四价行(30) = 48pt，
//   这些行都在「运行」（原生工具卡最后一行）下方、网速底栏上方。

static CGFloat CACBXTopRows(void) {
    CGFloat h = 0;
    if (CACBXNicknameOn() && CACBXNickname().length) h += kCACBXRowH;  // 0.9.379 个性名称
    if (CACBXSunOn())   h += kCACBXRowH;
    if (CACBXDressOn()) h += kCACBXRowH;
    return h;
}

static CGFloat CACBXBottomRows(void) {
    CGFloat h = 0;
    if (CACBXDeviceOn())  h += kCACBXRowH;
    if (CACBXHolidayOn()) h += kCACBXRowH;
    return h;
}

/// 0.9.380：充电信息只在「正在充电」时出现（充电状态 / 预计充满 / 动画行）
static CGFloat CACBXChargeRows(void) {
    if (!CACBXChargeOn() || !gCACBXChargeIsCharging) return 0;
    return kCACBXRowH + kCACBXRowH + 26.0;
}

/// ★ 0.9.339：原生「未来 1 小时降雨」行（weatherTrendLabel）自己算的位置不可靠
///   —— 实测它落在 y=185.5，正好压住预报第一行（181）；换个城市文字一变，它又跑到
///   137 跟日出日落行叠在一起（用户：「多城市天气切换的时候显示堆叠了」）。
///   所以位置由我们接管：给它单独一行，放在日出日落上面，高度也由我们加。
static CGFloat CACBXTotalExtra(void) {
    CGFloat h = CACBXTopRows() + CACBXBottomRows() + CACBXChargeRows() + kCACBXBottomPad;
    if (CACBXSepOn()) h += 2.0;
    if (CACBXOilOn()) h += 20.0 + 30.0;
    return h;
}

#pragma mark - 天气数据（open-meteo：日出日落 + 体感温度/风/降水）

static NSDictionary *gCACBXWX = nil;
static NSTimeInterval gCACBXWXAt = 0;
static BOOL gCACBXFetched = NO;
/// 0.9.377：多城市轮播时的「当前城市」。 sunrise / 穿衣必须跟它走，
/// 不能固定读 WeatherCityCoord（那个只在设置里选主城市时写，轮播不更新）。
static NSString *gCACBXActiveCity = nil;

static NSString *CACBXActiveCity(void) {
    if (gCACBXActiveCity.length) return gCACBXActiveCity;
    NSString *c = CACBXStrPref(@"WeatherCity");
    return c.length ? c : @"";
}

static NSString *CACBXCoord(void) {
    NSString *city = CACBXActiveCity();
    NSString *prefCity = CACBXStrPref(@"WeatherCity");
    NSString *prefCoord = CACBXStrPref(@"WeatherCityCoord");

    // 主城市：沿用设置页选好的坐标（含 GPS / 手动经纬度）
    if (prefCoord.length && (city.length == 0 || [city isEqualToString:prefCity])) {
        return prefCoord;
    }

    // 轮播到的第二城市：先用 DateInfo 内置城市表解析，再退回 CLGeocoder 写过的缓存
    if (city.length) {
        BOOL (*coordFn)(NSString *, double *, double *) =
            (BOOL (*)(NSString *, double *, double *))dlsym(RTLD_DEFAULT, "DIWeatherCityCoordinate");
        double lat = 0.0, lon = 0.0;
        if (coordFn && coordFn(city, &lat, &lon)) {
            return [NSString stringWithFormat:@"%.6f,%.6f", lat, lon];
        }
        int (*lookupFn)(NSString *, double *, double *, NSString **) =
            (int (*)(NSString *, double *, double *, NSString **))dlsym(RTLD_DEFAULT, "DILookupCity");
        NSString *ambiguous = nil;
        if (lookupFn && lookupFn(city, &lat, &lon, &ambiguous) > 0) {
            return [NSString stringWithFormat:@"%.6f,%.6f", lat, lon];
        }
        // DateInfo 的地理编码缓存（/var/mobile/Library/Preferences/dateinfo_city_cache.plist 类）
        NSString *cachePath = @"/var/mobile/Library/Preferences/cac_bx_city_coords.json";
        NSDictionary *cc = [NSDictionary dictionaryWithContentsOfFile:cachePath];
        NSString *saved = cc[city];
        if ([saved isKindOfClass:[NSString class]] && saved.length) return saved;
    }
    return prefCoord.length ? prefCoord : @"32.0603,118.7969";
}

static void CACBXLoadCache(void) {
    if (gCACBXWX) return;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kCACBXCache];
    if (![d isKindOfClass:[NSDictionary class]]) return;
    // ★ 换了城市就别拿旧城市的日出/穿衣顶着：宁可先「加载中…」再拉新数据
    NSString *cachedCity = d[@"city"];
    NSString *want = CACBXStrPref(@"WeatherCity");
    if (cachedCity.length && want.length && ![cachedCity isEqualToString:want]) return;
    gCACBXWX = d;
    gCACBXWXAt = [d[@"ts"] doubleValue];
}

/// 轮播切换城市后调用：作废旧城市缓存并立刻按新城市重拉
static void CACBXFetchWeather(void);
static void CACBXWeatherCityChanged(NSString *city) {
    gCACBXActiveCity = [city copy];
    gCACBXWX = nil;
    gCACBXWXAt = 0;
    gCACBXFetched = NO;
    CACBXLog(@"城市切换 → %@，穿衣/日出缓存已失效", city);
    CACBXFetchWeather();
}

static void CACBXPostRowsChanged(void) {
    UIView *b = gCACBXBubble;
    if (!b) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [b setNeedsLayout];
    });
}

/// ★ 0.9.348：油价模块。数据源换成 xxapi（免费无 key、一次返回全国 31 省）：
///   https://v2.xxapi.cn/api/oilPrice
///   data[] 每省含 regionName + n92/n95/n98/n0 + n92Change 等涨跌。
///   全省缓存一份，切换省份【立即生效、无需重新请求】；6 小时刷新一次，点油价行可强制刷新。
static NSDictionary *gCACBXOil = nil;
static NSTimeInterval gCACBXOilAt = 0;
static BOOL gCACBXOilFetched = NO;

static void CACBXLoadOilCache(void) {
    if (gCACBXOil) return;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kCACBXOilCache];
    if ([d isKindOfClass:[NSDictionary class]]) {
        gCACBXOil = d;
        gCACBXOilAt = [d[@"ts"] doubleValue];
    }
}

/// ★ 0.9.347：设置页选完省份 → Darwin 通知 → 立刻清缓存重抓
static void CACBXScheduleOilFetch(BOOL force);   // 前置声明（回调在前、定义在后）
static void CACBXOilRefreshCallback(CFNotificationCenterRef center, void *observer,
                                    CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    CACBXLog(@"收到油价省份变更通知 → 切换省份（用缓存的全省数据）");
    gCACBXOilFetched = NO;
    CACBXPostRowsChanged();          // 标题/四价立即按新省份重绘
    CACBXScheduleOilFetch(NO);       // 缓存过期才真正重新请求
}

static void CACBXFetchOil(BOOL force);
static void CACBXScheduleOilFetch(BOOL force) {
    if (!CACBXOilOn()) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    CACBXLoadOilCache();
    static NSTimeInterval lastTry = 0;
    if (gCACBXOilFetched) return;
    if (now - lastTry < 30.0) return;                       // ★ 0.9.348：节流，避免 4029 限流
    // ★ 0.9.348：旧缓存（顶层 n92、无 provinces）视为无效，必须拉新格式
    BOOL hasProvinces = (gCACBXOil && [gCACBXOil[@"provinces"] isKindOfClass:[NSDictionary class]]);
    if (hasProvinces && !force && now - gCACBXOilAt < 21600) return;  // 6 小时内不重复
    lastTry = now;
    gCACBXOilFetched = YES;
    CACBXFetchOil(NO);
}

/// "下次油价12月10日24时调整" → "12.10"
static NSString *CACBXOilNextDate(id raw) {
    if (![raw isKindOfClass:[NSString class]]) return nil;
    NSString *s = raw;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"([0-9]{1,2})月([0-9]{1,2})日"
                                          options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:s options:0 range:NSMakeRange(0, s.length)];
    if (!m || m.numberOfRanges < 3) return nil;
    NSInteger mo = [s substringWithRange:[m rangeAtIndex:1]].integerValue;
    NSInteger da = [s substringWithRange:[m rangeAtIndex:2]].integerValue;
    return [NSString stringWithFormat:@"%02ld.%02ld", (long)mo, (long)da];
}

static void CACBXFetchOil(BOOL force) {
    (void)force;
    NSString *url = @"https://v2.xxapi.cn/api/oilPrice";
    NSURL *u = [NSURL URLWithString:url];
    if (!u) { gCACBXOilFetched = NO; return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u];
    req.timeoutInterval = 15;
    req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    NSURLSessionDataTask *task =
        [[NSURLSession sharedSession] dataTaskWithRequest:req
            completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (!data || err) {
            CACBXLog(@"油价拉取失败 err=%@", err.localizedDescription ?: @"?");
            gCACBXOilFetched = NO;
            return;
        }
        NSError *jerr = nil;
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jerr];
        NSDictionary *root = [json isKindOfClass:[NSDictionary class]] ? json : nil;
        NSArray *list = [root[@"data"] isKindOfClass:[NSArray class]] ? root[@"data"] : nil;
        if (![root[@"code"] isEqual:@(200)] || !list.count) {
            CACBXLog(@"油价解析失败 code=%@ msg=%@", root[@"code"] ?: @"?", root[@"msg"] ?: @"?");
            gCACBXOilFetched = NO;
            return;
        }
        // 全省缓存：provinces = { 省名: {n92,n95,n98,n0,change} }
        NSMutableDictionary *provs = [NSMutableDictionary dictionary];
        for (NSDictionary *it in list) {
            if (![it isKindOfClass:[NSDictionary class]]) continue;
            NSString *name = it[@"regionName"];
            if (![name isKindOfClass:[NSString class]] || !name.length) continue;
            NSMutableDictionary *one = [NSMutableDictionary dictionary];
            for (NSString *key in @[@"n92", @"n95", @"n98", @"n0"]) {
                id v = it[key];
                if ([v isKindOfClass:[NSNumber class]]) one[key] = v;
            }
            // 涨跌取 92# 的变化量：-0.36 → ↓0.36
            id chg = it[@"n92Change"];
            if ([chg isKindOfClass:[NSNumber class]]) {
                double d = [chg doubleValue];
                one[@"change"] = [NSString stringWithFormat:@"%@%.2f",
                                  d >= 0 ? @"↑" : @"↓", fabs(d)];
            }
            NSString *date = it[@"date"];
            if ([date isKindOfClass:[NSString class]]) one[@"date"] = date;
            provs[name] = one;
        }
        if (!provs.count) { gCACBXOilFetched = NO; return; }
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        out[@"ts"] = @([NSDate timeIntervalSinceReferenceDate]);
        out[@"provinces"] = [provs copy];
        gCACBXOil = [out copy];
        gCACBXOilAt = [out[@"ts"] doubleValue];
        gCACBXOilFetched = NO;
        [out writeToFile:kCACBXOilCache atomically:YES];
        CACBXLog(@"油价已更新 共%lu省 浙江92=%@", (unsigned long)provs.count,
                 provs[@"浙江省"][@"n92"] ?: @"-");
        CACBXPostRowsChanged();
    }];
    [task resume];
}

static void CACBXFetchWeather(void);
static void CACBXScheduleFetch(void) {
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    CACBXLoadCache();
    if (gCACBXWX && now - gCACBXWXAt < 900) return;
    if (gCACBXFetched) return;
    gCACBXFetched = YES;
    CACBXFetchWeather();
}

static void CACBXFetchWeather(void) {
    NSString *coord = CACBXCoord();
    NSArray *parts = [coord componentsSeparatedByString:@","];
    if (parts.count < 2) return;
    NSString *url = [NSString stringWithFormat:
                     @"https://api.open-meteo.com/v1/forecast?latitude=%@&longitude=%@"
                     @"&current=temperature_2m,apparent_temperature,relative_humidity_2m,"
                     @"wind_speed_10m,precipitation,weather_code,uv_index"
                     @"&daily=sunrise,sunset&timezone=Asia%%2FShanghai&forecast_days=1",
                     [parts[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]],
                     [parts[1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];

    NSURL *u = [NSURL URLWithString:url];
    if (!u) return;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u];
    req.timeoutInterval = 12;
    req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;

    NSURLSessionDataTask *task =
        [[NSURLSession sharedSession] dataTaskWithRequest:req
                                        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (!data || err) {
            CACBXLog(@"天气拉取失败 err=%@", err.localizedDescription ?: @"?");
            gCACBXFetched = NO;
            return;
        }
        NSError *jerr = nil;
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jerr];
        if (![json isKindOfClass:[NSDictionary class]]) {
            CACBXLog(@"天气解析失败 %@", jerr.localizedDescription ?: @"?");
            gCACBXFetched = NO;
            return;
        }

        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        out[@"ts"] = @([NSDate timeIntervalSinceReferenceDate]);
        out[@"city"] = CACBXActiveCity() ?: @"";

        NSDictionary *cur = json[@"current"];
        if ([cur isKindOfClass:[NSDictionary class]]) {
            out[@"temp"]     = cur[@"temperature_2m"] ?: @0;
            out[@"feels"]    = cur[@"apparent_temperature"] ?: @0;
            out[@"humidity"] = cur[@"relative_humidity_2m"] ?: @0;
            out[@"wind"]     = cur[@"wind_speed_10m"] ?: @0;
            out[@"precip"]   = cur[@"precipitation"] ?: @0;
            out[@"code"]     = cur[@"weather_code"] ?: @0;
            out[@"uv"]       = cur[@"uv_index"] ?: @0;
        }

        NSDictionary *daily = json[@"daily"];
        if ([daily isKindOfClass:[NSDictionary class]]) {
            NSArray *sr = daily[@"sunrise"];
            NSArray *ss = daily[@"sunset"];
            if ([sr isKindOfClass:[NSArray class]] && sr.count) out[@"sunriseRaw"] = sr[0];
            if ([ss isKindOfClass:[NSArray class]] && ss.count) out[@"sunsetRaw"]  = ss[0];
        }

        gCACBXWX = [out copy];
        gCACBXWXAt = [out[@"ts"] doubleValue];
        gCACBXFetched = NO;
        [out writeToFile:kCACBXCache atomically:YES];

        CACBXLog(@"天气已更新 city=%@ sunrise=%@ sunset=%@ feels=%@ humidity=%@ wind=%@ precip=%@",
                 out[@"city"], out[@"sunriseRaw"], out[@"sunsetRaw"], out[@"feels"],
                 out[@"humidity"], out[@"wind"], out[@"precip"]);

        CACBXPostRowsChanged();
    }];
    [task resume];
}

// "2026-12-07T06:52" -> "06:52"
static NSString *CACBXHHMM(id raw) {
    if (![raw isKindOfClass:[NSString class]]) return nil;
    NSString *s = raw;
    NSRange r = [s rangeOfString:@"T"];
    if (r.location != NSNotFound && s.length >= r.location + 6) {
        return [s substringWithRange:NSMakeRange(r.location + 1, 5)];
    }
    return nil;
}

static NSString *CACBXSunLine(void) {
    CACBXLoadCache();
    NSString *sr = CACBXHHMM(gCACBXWX[@"sunriseRaw"]);
    NSString *ss = CACBXHHMM(gCACBXWX[@"sunsetRaw"]);
    if (!sr) sr = @"--:--";
    if (!ss) ss = @"--:--";
    return [NSString stringWithFormat:@"日出 %@ · 日落 %@", sr, ss];
}

#pragma mark - 穿衣建议

static NSString *CACBXDressLine(void) {
    CACBXLoadCache();
    if (!gCACBXWX) return @"穿衣建议加载中…";

    double feels    = [gCACBXWX[@"feels"]    doubleValue];
    double wind     = [gCACBXWX[@"wind"]     doubleValue];
    double precip   = [gCACBXWX[@"precip"]   doubleValue];
    double humidity = [gCACBXWX[@"humidity"] doubleValue];
    double uv       = [gCACBXWX[@"uv"]       doubleValue];
    NSInteger code  = [gCACBXWX[@"code"]     integerValue];

    // 0.9.377：体感温度分层 + 材质/配件建议，不再只有一句「出门」
    NSString *base = nil;
    if (feels >= 33)       base = @"酷暑 轻薄透气·遮阳帽·多补水";
    else if (feels >= 28)  base = @"炎热 短袖短裤·防晒补水";
    else if (feels >= 22)  base = @"温热 短袖棉麻·注意防晒";
    else if (feels >= 16)  base = @"舒适 长袖T恤/薄衫·宜出行";
    else if (feels >= 10)  base = @"微凉 卫衣/薄外套·早晚添衣";
    else if (feels >= 4)   base = @"偏冷 夹克+毛衣·注意保暖";
    else if (feels >= -2)  base = @"寒冷 厚外套+毛衣·围巾";
    else if (feels >= -10) base = @"严冬 羽绒服+保暖内衣·手套";
    else                   base = @"极寒 厚羽绒+帽子手套·少外出";

    NSMutableString *s = [base mutableCopy];
    // 天气叠加项：最多再补两段，保证 178pt 行内可读
    if (precip >= 0.1 || (code >= 51 && code <= 67)) {
        [s appendString:@"，有雨带伞"];
    } else if (humidity >= 82) {
        [s appendString:@"，潮湿速干"];
    }
    if (wind >= 24) {
        [s appendString:@"，大风防风"];
    } else if (uv >= 7 && feels >= 22) {
        [s appendString:@"，紫外线强"];
    }
    return s;
}

#pragma mark - 机型映射

static NSString *CACBXMachine(void) {
    size_t size = 0;
    if (sysctlbyname("hw.machine", NULL, &size, NULL, 0) != 0) return nil;
    char *buf = malloc(size);
    if (!buf) return nil;
    NSString *out = nil;
    if (sysctlbyname("hw.machine", buf, &size, NULL, 0) == 0) {
        out = [NSString stringWithUTF8String:buf];
    }
    free(buf);
    return out;
}

static NSString *CACBXDeviceName(void) {
    static NSDictionary *map = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            @"iPhone10,1": @"iPhone 8",        @"iPhone10,4": @"iPhone 8",
            @"iPhone10,2": @"iPhone 8 Plus",   @"iPhone10,5": @"iPhone 8 Plus",
            @"iPhone10,3": @"iPhone X",        @"iPhone10,6": @"iPhone X",
            @"iPhone11,8": @"iPhone XR",       @"iPhone11,2": @"iPhone XS",
            @"iPhone11,4": @"iPhone XS Max",   @"iPhone11,6": @"iPhone XS Max",
            @"iPhone12,1": @"iPhone 11",       @"iPhone12,3": @"iPhone 11 Pro",
            @"iPhone12,5": @"iPhone 11 Pro Max",
            @"iPhone12,8": @"iPhone SE 2",
            @"iPhone13,1": @"iPhone 12 mini",  @"iPhone13,2": @"iPhone 12",
            @"iPhone13,3": @"iPhone 12 Pro",   @"iPhone13,4": @"iPhone 12 Pro Max",
            @"iPhone14,4": @"iPhone 13 mini",  @"iPhone14,5": @"iPhone 13",
            @"iPhone14,2": @"iPhone 13 Pro",   @"iPhone14,3": @"iPhone 13 Pro Max",
            @"iPhone14,6": @"iPhone SE 3",
            @"iPhone14,7": @"iPhone 14",       @"iPhone14,8": @"iPhone 14 Plus",
            @"iPhone15,2": @"iPhone 14 Pro",   @"iPhone15,3": @"iPhone 14 Pro Max",
            @"iPhone15,4": @"iPhone 15",       @"iPhone15,5": @"iPhone 15 Plus",
            @"iPhone16,1": @"iPhone 15 Pro",   @"iPhone16,2": @"iPhone 15 Pro Max",
            @"iPhone17,3": @"iPhone 16",       @"iPhone17,4": @"iPhone 16 Plus",
            @"iPhone17,1": @"iPhone 16 Pro",   @"iPhone17,2": @"iPhone 16 Pro Max",
            @"iPhone17,5": @"iPhone 16e",
        };
    });
    NSString *m = CACBXMachine();
    if (!m) return @"iPhone";
    NSString *name = map[m];
    return name ?: m;
}

static NSString *CACBXDeviceLine(void) {
    return [NSString stringWithFormat:@"%@ · iOS %@",
            CACBXDeviceName(), [[UIDevice currentDevice] systemVersion]];
}

#pragma mark - 自定义节日

// 数据（写在胶囊偏好域）：CACHolidays = @[ @{name, date:"yyyy-MM-dd", note, yearly,
//                                            type, tag, theme, opacity,
//                                            remind, time, alarm, rangeEnd} ]
static NSArray *CACBXHolidays(void) {
    id v = CACBXPrefsDict()[@"CACHolidays"];
    if (![v isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (id it in (NSArray *)v) {
        if ([it isKindOfClass:[NSDictionary class]]) {
            NSDictionary *d = it;
            if ([(d[@"name"] ?: @"") isKindOfClass:[NSString class]] &&
                [(d[@"date"] ?: @"") isKindOfClass:[NSString class]] &&
                [d[@"name"] length] > 0) {
                [out addObject:d];
            }
        }
    }
    return out;
}

/// 标签定义（与设置页同一份 CACHTags）
static NSArray *CACBXTags(void) {
    id v = CACBXPrefsDict()[@"CACHTags"];
    if (![v isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (id it in (NSArray *)v) {
        if ([it isKindOfClass:[NSDictionary class]] && [it[@"name"] isKindOfClass:[NSString class]]) {
            [out addObject:it];
        }
    }
    return out;
}

static UIColor *CACBXColorFromHex(NSString *hex, UIColor *fallback) {
    if (![hex isKindOfClass:[NSString class]]) return fallback;
    NSString *s = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (s.length != 6) return fallback;
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&v]) return fallback;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0
                           alpha:1.0];
}

#pragma mark - 0.9.384 背景预设 / 闹钟 / 导航

static BOOL CACBXAlarmOn(NSDictionary *h) {
    return [h[@"remind"] boolValue] && [h[@"alarm"] boolValue];
}

static NSArray<NSArray<NSString *> *> *CACBXBGHexes(void) {
    return @[ @[],
              @[ @"FF6B6B", @"FF9E7A", @"FFC371" ],
              @[ @"2E3192", @"1BFFFF", @"4FACFE" ],
              @[ @"0F2027", @"2C5364", @"34A853" ],
              @[ @"FF5F8F", @"FF99AC", @"FFC2D1" ],
              @[ @"1A1B4B", @"5B2E91", @"C33764" ],
              @[ @"FF512F", @"DD2476", @"FF8A00" ],
              @[ @"00C9A7", @"4B6CB7", @"182848" ],
              @[ @"F6D365", @"FDA085", @"F8B195" ] ];
}

static UIImage *CACBXBGImage(NSInteger idx) {
    NSArray *hex = (idx >= 1 && idx < (NSInteger)CACBXBGHexes().count) ? CACBXBGHexes()[idx] : nil;
    if (!hex.count) return nil;
    static NSCache *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [[NSCache alloc] init]; });
    NSString *key = [NSString stringWithFormat:@"bxbg-%ld", (long)idx];
    UIImage *cached = [cache objectForKey:key];
    if (cached) return cached;
    CGSize sz = CGSizeMake(480, 260);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 2.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        NSArray *colors = @[ CACBXColorFromHex(hex[0], [UIColor blackColor]),
                             CACBXColorFromHex(hex[1], [UIColor blackColor]),
                             CACBXColorFromHex(hex.count > 2 ? hex[2] : hex[1], [UIColor blackColor]) ];
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        NSArray *cf = @[ (__bridge id)[colors[0] CGColor],
                         (__bridge id)[colors[1] CGColor],
                         (__bridge id)[colors[2] CGColor] ];
        CGGradientRef grad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cf, NULL);
        CGContextDrawLinearGradient(c, grad, CGPointMake(0, 0), CGPointMake(sz.width, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(space);
        CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:1.0 alpha:0.16].CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(sz.width * 0.56, -40, 220, 220));
        CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:1.0 alpha:0.09].CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(-50, sz.height * 0.50, 190, 190));
        CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:0.0 alpha:0.12].CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(sz.width * 0.35, sz.height * 0.55, 160, 160));
        CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:0.0 alpha:0.18].CGColor);
        CGContextFillRect(c, CGRectMake(0, sz.height * 0.62, sz.width, sz.height * 0.38));
    }];
    if (img) [cache setObject:img forKey:key];
    return img;
}

static UIWindow *gCACBXMapWin = nil;
static NSTimer  *gCACBXMapTimer = nil;

/// 弹出「选择导航地图」底部 ActionSheet。
/// 0.9.387 层级修复：优先挂在详情窗口（2200，独立全屏窗口）自己的 rootVC 上，
/// 弹窗必然压在详情卡片之上；详情窗口不可用时才新建更高层级的独立窗口（2240）。
/// onFinish：选完地图 / 取消 / 复制地址后回调（用于收起详情）。
static void CACBXOpenMap(NSString *address, NSString *title, UIViewController *host, void (^onFinish)(void)) {
    NSString *addr = [address stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (addr.length == 0) return;
    NSString *q = [addr stringByAddingPercentEncodingWithAllowedCharacters:
                   [NSCharacterSet URLQueryAllowedCharacterSet]] ?: addr;
    NSString *dest = title.length ? [title stringByAppendingFormat:@" %@", addr] : addr;
    NSString *dq = [dest stringByAddingPercentEncodingWithAllowedCharacters:
                    [NSCharacterSet URLQueryAllowedCharacterSet]] ?: q;

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"选择导航地图"
                                                                   message:addr
                                                            preferredStyle:UIAlertControllerStyleActionSheet];

    UIViewController *presenter = nil;
    BOOL usingMapWin = NO;
    if (host) {
        presenter = host;
    } else if (gCACBXDetailWin && !gCACBXDetailWin.hidden &&
               gCACBXDetailWin.rootViewController &&
               gCACBXDetailWin.rootViewController.presentedViewController == nil) {
        presenter = gCACBXDetailWin.rootViewController;
    }
    if (!presenter) {
        UIWindowScene *scene = nil;
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]] &&
                sc.activationState == UISceneActivationStateForegroundActive) {
                scene = (UIWindowScene *)sc;
                break;
            }
        }
        if (!scene) scene = gCACBXPanelWin.windowScene;
        if (!scene) scene = gCACBXDetailWin.windowScene;
        if (scene) {
            if (!gCACBXMapWin || gCACBXMapWin.windowScene != scene) {
                gCACBXMapWin = [[UIWindow alloc] initWithWindowScene:scene];
                gCACBXMapWin.windowLevel = kCACBXDetailWindowLevel + 40.0;   // 2240：高于详情 2200 / 面板 2100 / 气泡 2001
                gCACBXMapWin.backgroundColor = [UIColor clearColor];
                UIViewController *rvc = [[UIViewController alloc] init];
                rvc.view.backgroundColor = [UIColor clearColor];
                gCACBXMapWin.rootViewController = rvc;
            }
            gCACBXMapWin.frame = scene.coordinateSpace.bounds;
            gCACBXMapWin.hidden = NO;
            gCACBXMapWin.userInteractionEnabled = YES;
            presenter = gCACBXMapWin.rootViewController;
            usingMapWin = YES;
        }
    }
    if (!presenter) { if (onFinish) onFinish(); return; }

    __block BOOL keepAlive = NO;
    void (^finish)(void) = ^{
        if (onFinish) onFinish();
    };

    NSArray *rows = @[
        @[ @"高德地图", [NSString stringWithFormat:@"iosamap://path?sourceApplication=Assit&dname=%@&dev=0&t=0", dq] ],
        @[ @"百度地图", [NSString stringWithFormat:@"baidumap://map/geocoder?address=%@&src=ios.assit", q] ],
        @[ @"苹果地图", [NSString stringWithFormat:@"http://maps.apple.com/?q=%@", q] ],
        @[ @"其他地图（复制地址）", @"" ],
    ];
    for (NSArray *row in rows) {
        [sheet addAction:[UIAlertAction actionWithTitle:row[0] style:UIAlertActionStyleDefault
                                               handler:^(UIAlertAction *act) {
            (void)act;
            NSString *urlStr = row[1];
            if (urlStr.length == 0) {
                UIPasteboard.generalPasteboard.string = addr;
                dispatch_async(dispatch_get_main_queue(), ^{ finish(); });
                return;
            }
            NSURL *u = [NSURL URLWithString:urlStr];
            if (!u) { finish(); return; }
            [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:^(BOOL ok) {
                if (ok) {
                    dispatch_async(dispatch_get_main_queue(), ^{ finish(); });
                    return;
                }
                // 未安装对应地图：复制地址并弹提示（保持详情窗口，提示框同样挂在它的 rootVC 上）
                UIPasteboard.generalPasteboard.string = addr;
                keepAlive = YES;
                dispatch_async(dispatch_get_main_queue(), ^{
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{
                        __weak UIViewController *wp = presenter;
                        UIAlertController *a = [UIAlertController
                            alertControllerWithTitle:@"未安装对应地图"
                                             message:[NSString stringWithFormat:@"已复制地址：%@", addr]
                                      preferredStyle:UIAlertControllerStyleAlert];
                        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel
                                                          handler:^(UIAlertAction *aa) {
                            (void)aa;
                            keepAlive = NO;
                        }]];
                        [wp presentViewController:a animated:YES completion:nil];
                    });
                });
            }];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel
                                           handler:^(UIAlertAction *act) {
        (void)act;
        dispatch_async(dispatch_get_main_queue(), ^{ finish(); });
    }]];
    sheet.popoverPresentationController.sourceView = presenter.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds),
                                                                 CGRectGetMidY(presenter.view.bounds), 1, 1);
    [presenter presentViewController:sheet animated:YES completion:nil];

    // 独立窗口模式：弹窗关闭后自动隐藏透明窗口，避免一直拦截触摸
    if (usingMapWin && gCACBXMapWin) {
        [gCACBXMapTimer invalidate];
        __weak UIViewController *wp = presenter;
        __block NSInteger idleTicks = 0;
        gCACBXMapTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) {
            if (wp.presentedViewController == nil && !keepAlive) {
                idleTicks++;
                if (idleTicks >= 2) {
                    [t invalidate];
                    gCACBXMapWin.hidden = YES;
                    gCACBXMapWin.userInteractionEnabled = NO;
                    gCACBXMapTimer = nil;
                }
            } else {
                idleTicks = 0;
            }
        }];
    }
}

static NSString *CACBXTagOf(NSDictionary *h) {
    NSString *tag = [h[@"tag"] isKindOfClass:[NSString class]] ? h[@"tag"] : nil;
    if (tag.length) return tag;
    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : nil;
    return type.length ? type : @"纪念日";
}

static UIColor *CACBXTagColor(NSString *tag) {
    for (NSDictionary *t in CACBXTags()) {
        if ([t[@"name"] isEqualToString:tag ?: @""]) {
            return CACBXColorFromHex(t[@"color"], [UIColor systemPinkColor]);
        }
    }
    if ([tag isEqualToString:@"考试"])   return [UIColor systemBlueColor];
    if ([tag isEqualToString:@"生日"])   return [UIColor systemOrangeColor];
    if ([tag isEqualToString:@"纪念日"]) return [UIColor systemPinkColor];
    return [UIColor systemGrayColor];
}

static NSDateFormatter *CACBXDayFmt(void) {
    static NSDateFormatter *f = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"yyyy-MM-dd";
        f.calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        f.timeZone = [NSTimeZone localTimeZone];
    });
    return f;
}

static NSDateFormatter *CACBXShowFmt(void) {
    static NSDateFormatter *f = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"M月d日";
        f.timeZone = [NSTimeZone localTimeZone];
    });
    return f;
}

static NSDate *CACBXStartOfDay(NSDate *d) {
    return [[NSCalendar currentCalendar] startOfDayForDate:d];
}

/// 解析节日日期并按「每年重复」滚到下一次，返回天数（已排序用）
/// ★ 考试且设了 rangeEnd：区间内 → 0（就是今天，红字）；区间前 → 到开始日天数
static void CACBXRollExamRange(NSDate *d, NSDate *rangeEnd, BOOL yearly,
                               NSDate **outS, NSDate **outE) {
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *today = [cal startOfDayForDate:[NSDate date]];
    NSDate *s0 = [cal startOfDayForDate:d];
    NSDate *e0 = [cal startOfDayForDate:rangeEnd];
    if (yearly && s0 && e0) {
        NSDateComponents *sc = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:s0];
        NSDateComponents *ec = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:e0];
        NSInteger baseY = sc.year;
        for (NSInteger add = 0; add < 100; add++) {
            sc.year = baseY + add;
            ec.year = baseY + add;
            NSDate *ss = [cal dateFromComponents:sc];
            NSDate *ee = [cal dateFromComponents:ec];
            if (ss && ee && [ee compare:today] != NSOrderedAscending) { s0 = ss; e0 = ee; break; }
        }
    }
    if (outS) *outS = s0;
    if (outE) *outE = e0;
}

static NSInteger CACBXHolidayDays(NSDictionary *h, NSDate **outDate) {
    NSString *s = h[@"date"];
    NSDate *d = [CACBXDayFmt() dateFromString:s ?: @""];
    if (!d) {
        if (outDate) *outDate = nil;
        return NSIntegerMax;
    }
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *today = CACBXStartOfDay([NSDate date]);
    BOOL yearly = [h[@"yearly"] boolValue];

    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @"";
    NSString *re = [h[@"rangeEnd"] isKindOfClass:[NSString class]] ? h[@"rangeEnd"] : nil;
    NSDate *rangeEnd = re.length ? [CACBXDayFmt() dateFromString:re] : nil;
    if ([type isEqualToString:@"考试"] && rangeEnd) {
        NSDate *s0 = nil, *e0 = nil;
        CACBXRollExamRange(d, rangeEnd, yearly, &s0, &e0);
        if (s0 && [today compare:s0] == NSOrderedAscending) {
            if (outDate) *outDate = s0;
            return (NSInteger)([s0 timeIntervalSinceDate:today] / 86400.0 + 0.5);
        }
        if (e0 && [today compare:e0] != NSOrderedDescending) {
            if (outDate) *outDate = today;
            return 0;                       // 考试进行中 = 今天
        }
        if (e0) {
            if (outDate) *outDate = e0;
            NSInteger passed = (NSInteger)([today timeIntervalSinceDate:e0] / 86400.0 + 0.5);
            return -(passed > 0 ? passed : 1);
        }
    }

    NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                 fromDate:d];
    if (yearly) {
        NSDateComponents *ty = [cal components:NSCalendarUnitYear fromDate:today];
        c.year = ty.year;
        NSDate *cand = [cal dateFromComponents:c];
        if ([cand compare:today] == NSOrderedAscending) {
            c.year = ty.year + 1;
            cand = [cal dateFromComponents:c];
        }
        d = cand;
    }
    NSDate *dd = CACBXStartOfDay(d);
    if ([dd compare:today] == NSOrderedAscending) {
        if (outDate) *outDate = dd;
        // ★ 0.9.363：返回真实的「已过天数」（负数），正计时条目要用到。
        NSInteger passed = (NSInteger)([today timeIntervalSinceDate:dd] / 86400.0 + 0.5);
        return -(passed > 0 ? passed : 1);
    }
    NSInteger days = (NSInteger)([dd timeIntervalSinceDate:today] / 86400.0 + 0.5);
    if (outDate) *outDate = dd;
    return days;
}

/// 按天数排序后的条目：@[@{@"h":dict, @"days":num, @"date":NSDate}]
static NSArray *CACBXHolidaySorted(void) {
    NSMutableArray *arr = [NSMutableArray array];
    for (NSDictionary *h in CACBXHolidays()) {
        NSDate *d = nil;
        NSInteger days = CACBXHolidayDays(h, &d);
        // ★ 0.9.363：已过的条目不再丢弃 —— 它们就是「正数日」（已 N 天）。
        [arr addObject:@{ @"h": h, @"days": @(days), @"date": d ?: [NSDate date] }];
    }
    [arr sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSInteger da = [a[@"days"] integerValue], db = [b[@"days"] integerValue];
        BOOL fa = (da >= 0), fb = (db >= 0);
        if (fa != fb) return fa ? NSOrderedAscending : NSOrderedDescending;   // 倒数日在前
        if (!fa) return da > db ? NSOrderedAscending : (da < db ? NSOrderedDescending : NSOrderedSame);
        return [a[@"days"] compare:b[@"days"]];
    }];
    return arr;
}

static BOOL CACBXHolidayIsToday(void) {
    NSArray *list = CACBXHolidaySorted();
    if (list.count == 0) return NO;
    return [list[0][@"days"] integerValue] == 0;
}

/// 彩带标签小图（和设置页同款：左内凹、右尖角、白字）
static UIImage *CACBXRibbonImage(NSString *text, UIColor *color) {
    UIFont *f = [UIFont systemFontOfSize:9.0 weight:UIFontWeightBold];
    CGSize ts = [(text ?: @"") sizeWithAttributes:@{ NSFontAttributeName: f }];
    CGFloat w = ceil(ts.width) + 12.0;
    CGFloat h = 13.0;                  // 行高只有 16，彩带必须压在 13 以内
    if (w < 20.0) w = 20.0;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 3.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h) format:fmt];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        (void)ctx;
        CGFloat tip = 5.0, notch = 3.0;
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(notch, 0)];
        [p addLineToPoint:CGPointMake(w - tip, 0)];
        [p addLineToPoint:CGPointMake(w, h / 2.0)];
        [p addLineToPoint:CGPointMake(w - tip, h)];
        [p addLineToPoint:CGPointMake(notch, h)];
        [p addLineToPoint:CGPointMake(0, h / 2.0)];
        [p closePath];
        [(color ?: [UIColor systemGrayColor]) setFill];
        [p fill];

        NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
        ps.alignment = NSTextAlignmentCenter;
        [(text ?: @"") drawInRect:CGRectMake(notch + 1.0, (h - 11.0) / 2.0, w - tip - notch - 2.0, 11.0)
                  withAttributes:@{ NSFontAttributeName: f,
                                    NSForegroundColorAttributeName: [UIColor whiteColor],
                                    NSParagraphStyleAttributeName: ps }];
    }];
}

/// 左侧天数胶囊：未来「还有 N 天」蓝，当天「今天」红，过去「已 N 天」粉。
static NSString *CACBXDayPillText(NSDictionary *h, UIColor **outColor) {
    NSDate *d = nil;
    NSInteger days = CACBXHolidayDays(h, &d);
    if (days > 0) {
        if (outColor) *outColor = [UIColor systemBlueColor];
        return [NSString stringWithFormat:@"还有 %ld 天", (long)days];
    }
    if (days == 0) {
        if (outColor) *outColor = [UIColor systemRedColor];
        return @"今天";
    }
    if (days < 0) {
        if (outColor) *outColor = [UIColor systemPinkColor];
        return [NSString stringWithFormat:@"已 %ld 天", (long)-days];
    }
    if (outColor) *outColor = [UIColor systemGrayColor];
    return @"";
}

/// 天数胶囊小图（实心圆角，白字，和右侧彩带区分开）
static UIImage *CACBXDayPillImage(NSString *text, UIColor *color) {
    UIFont *f = [UIFont systemFontOfSize:9.0 weight:UIFontWeightBold];
    CGSize ts = [(text ?: @"") sizeWithAttributes:@{ NSFontAttributeName: f }];
    CGFloat w = ceil(ts.width) + 12.0;
    CGFloat h = 13.0;
    if (w < 24.0) w = 24.0;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 3.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h) format:fmt];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        (void)ctx;
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, w, h) cornerRadius:h / 2.0];
        [(color ?: [UIColor systemGrayColor]) setFill];
        [p fill];

        NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
        ps.alignment = NSTextAlignmentCenter;
        [(text ?: @"") drawInRect:CGRectMake(3.0, (h - 11.0) / 2.0, w - 6.0, 11.0)
                  withAttributes:@{ NSFontAttributeName: f,
                                    NSForegroundColorAttributeName: [UIColor whiteColor],
                                    NSParagraphStyleAttributeName: ps }];
    }];
}

/// ★ 0.9.362：气泡纪念日行富文本 —— 彩带 tag + 名称 + 天数；当天整行红字。
static NSAttributedString *CACBXHolidayRowAttr(BOOL todayRed) {
    NSArray *list = CACBXHolidaySorted();
    UIFont *font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightRegular];
    UIColor *base = todayRed ? [UIColor systemRedColor] : [UIColor labelColor];
    if (list.count == 0) {
        return [[NSAttributedString alloc] initWithString:@"纪念日 · 点我添加"
                                              attributes:@{ NSFontAttributeName: font,
                                                            NSForegroundColorAttributeName: base }];
    }
    NSDictionary *first = list[0];
    NSDictionary *h = first[@"h"];
    NSString *name = [h[@"name"] isKindOfClass:[NSString class]] ? h[@"name"] : @"纪念日";
    // ★ 0.9.363：天数移到左侧胶囊，标题只留名称（+ 条数）
    NSString *titleTxt = (list.count > 1)
        ? [NSString stringWithFormat:@"%@ · 共%lu", name, (unsigned long)list.count]
        : name;

    NSString *tag = CACBXTagOf(h);
    UIColor *tagColor = CACBXTagColor(tag);

    NSMutableAttributedString *out = [[NSMutableAttributedString alloc] init];

    // 左：天数胶囊（还有 N 天 / 今天 / 已 N 天）
    UIColor *dayColor = nil;
    NSString *dayText = CACBXDayPillText(h, &dayColor);
    if (dayText.length) {
        UIImage *img = CACBXDayPillImage(dayText, dayColor);
        NSTextAttachment *att = [[NSTextAttachment alloc] init];
        att.image = img;
        att.bounds = CGRectMake(0, -2.5, img.size.width, img.size.height);
        [out appendAttributedString:[NSAttributedString attributedStringWithAttachment:att]];
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:@" "
                                                                    attributes:@{ NSFontAttributeName: font }]];
    }

    if (tag.length) {
        UIImage *img = CACBXRibbonImage(tag, tagColor);
        NSTextAttachment *att = [[NSTextAttachment alloc] init];
        att.image = img;
        att.bounds = CGRectMake(0, -2.5, img.size.width, img.size.height);
        [out appendAttributedString:[NSAttributedString attributedStringWithAttachment:att]];
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:@" "
                                                                    attributes:@{ NSFontAttributeName: font }]];
    }
    [out appendAttributedString:[[NSAttributedString alloc] initWithString:titleTxt
                                                               attributes:@{ NSFontAttributeName: font,
                                                                             NSForegroundColorAttributeName: base }]];
    return out;
}

/// 节日 → 图标 + 颜色（彩色图标开关关掉时统一灰）
static void CACBXHolidayIcon(NSString *name, NSString **sym, UIColor **color);  // 前置声明

/// 0.9.377 多彩分类：按 type（其次 tag）给一套「类别色 + 图标」，供卡片/详情/列表统一使用
static void CACBXCategory(NSDictionary *h, NSString *name, NSString **sym, UIColor **color) {
    NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @"";
    NSString *tag  = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"tag"] : @"";
    if (!type.length) type = tag;
    NSString *s = @"gift.fill";
    UIColor *c = [UIColor systemPinkColor];
    if ([type isEqualToString:@"考试"]) {
        s = @"graduationcap.fill"; c = [UIColor systemBlueColor];
    } else if ([type isEqualToString:@"生日"]) {
        s = @"birthday.cake.fill"; c = [UIColor systemOrangeColor];
    } else if ([type isEqualToString:@"纪念日"]) {
        s = @"heart.fill"; c = [UIColor systemPinkColor];
    } else if ([tag isEqualToString:@"旅行"]) {
        s = @"airplane"; c = [UIColor systemTealColor];
    } else if ([tag isEqualToString:@"工作"]) {
        s = @"briefcase.fill"; c = [UIColor systemIndigoColor];
    } else if ([tag isEqualToString:@"健康"]) {
        s = @"heartbeat"; c = [UIColor systemGreenColor];
    } else if ([tag isEqualToString:@"家人"]) {
        s = @"house.fill"; c = [UIColor systemBrownColor];
    } else if ([type isEqualToString:@"其他"]) {
        s = @"star.fill"; c = [UIColor systemPurpleColor];
    } else {
        CACBXHolidayIcon(name, &s, &c);   // 内置节日名兜底
    }
    if (!CACBXColorOn()) c = [UIColor secondaryLabelColor];
    if (sym) *sym = s;
    if (color) *color = c;
}

static void CACBXHolidayIcon(NSString *name, NSString **sym, UIColor **color) {
    NSString *n = name ?: @"";
    NSString *s = @"gift.fill";
    UIColor *c = [UIColor systemPinkColor];
    if ([n containsString:@"生"] || [n containsString:@"寿"]) { s = @"birthday.cake.fill"; c = [UIColor systemPinkColor]; }
    else if ([n containsString:@"元旦"] || [n containsString:@"春节"] || [n containsString:@"新年"]) { s = @"party.popper.fill"; c = [UIColor systemRedColor]; }
    else if ([n containsString:@"圣诞"]) { s = @"gift.fill"; c = [UIColor systemGreenColor]; }
    else if ([n containsString:@"情人节"] || [n containsString:@"七夕"] || [n containsString:@"纪念"]) { s = @"heart.fill"; c = [UIColor systemPinkColor]; }
    else if ([n containsString:@"中秋"] || [n containsString:@"团圆"]) { s = @"moon.stars.fill"; c = [UIColor systemOrangeColor]; }
    else if ([n containsString:@"国庆"]) { s = @"flag.fill"; c = [UIColor systemRedColor]; }
    else if ([n containsString:@"清明"]) { s = @"leaf.fill"; c = [UIColor systemGreenColor]; }
    else if ([n containsString:@"端午"]) { s = @"drop.fill"; c = [UIColor systemTealColor]; }
    else if ([n containsString:@"劳动"] || [n containsString:@"五一"]) { s = @"hammer.fill"; c = [UIColor systemBrownColor]; }
    else if ([n containsString:@"儿童"]) { s = @"balloon.fill"; c = [UIColor systemYellowColor]; }
    else if ([n containsString:@"毕业"] || [n containsString:@"考"]) { s = @"graduationcap.fill"; c = [UIColor systemIndigoColor]; }
    else if ([n containsString:@"结婚"] || [n containsString:@"婚"]) { s = @"heart.circle.fill"; c = [UIColor systemPinkColor]; }
    if (!CACBXColorOn()) c = [UIColor secondaryLabelColor];
    if (sym) *sym = s;
    if (color) *color = c;
}

#pragma mark - 节日详情卡片（8 套主题 + 透明度 + 备注全文）

typedef NS_ENUM(NSInteger, CACBXPanelThemeKind) {
    CACBXPanelThemeDark = 0,
    CACBXPanelThemeLight,
    CACBXPanelThemeMidnight,
    CACBXPanelThemeNeon,
    CACBXPanelThemePaper,
    CACBXPanelThemeForest,
    CACBXPanelThemeSakura,
    CACBXPanelThemeLiquid,
};

typedef struct {
    BOOL              blur;
    UIBlurEffectStyle blurStyle;
    UIColor          *bg;
    UIImage          *bgImage;
    UIColor          *border;
    CGFloat           borderWidth;
    UIColor          *text;
    UIColor          *sub;
    UIColor          *weak;
    UIColor          *sep;
    UIColor          *dim;
    CGFloat           radius;
} CACBXPanelStyle;

/// ★ 0.9.363：弹窗主题独立于「卡片详情主题」。
///   CACPopupTheme >= 0 用它；= -1（默认）跟随该条目的类型色。
///   改这里不会影响气泡内展开的详情卡（那套仍走 CACBubblePanelTheme）。
static NSInteger CACBXPopupThemeForEntry(NSDictionary *h) {
    CGFloat v = CACBXFloatPref(@"CACPopupTheme", -1.0);
    if (v >= 0.0) {
        NSInteger t = (NSInteger)v;
        if (t >= 0 && t <= 7) return t;
    }
    NSString *tag = CACBXTagOf(h);
    if ([tag isEqualToString:@"生日"] || [tag isEqualToString:@"纪念日"] ||
        [tag isEqualToString:@"毕业"] || [tag isEqualToString:@"购房"]) {
        return CACBXPanelThemeSakura;
    }
    if ([tag isEqualToString:@"考试"] || [tag isEqualToString:@"工作"]) {
        return CACBXPanelThemeMidnight;
    }
    if ([tag isEqualToString:@"旅行"] || [tag isEqualToString:@"健康"] ||
        [tag isEqualToString:@"宠物"]) {
        return CACBXPanelThemeForest;
    }
    if ([tag isEqualToString:@"家人"]) return CACBXPanelThemePaper;
    return CACBXPanelThemeDark;
}

static BOOL CACBXColorIsLight(UIColor *c) {
    if (!c) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) return NO;
    return (0.299 * r + 0.587 * g + 0.114 * b) > 0.60;
}

/// 0=主题默认 / 1=自定义底色 / 2=自定义背景图（文件路径）
static CACBXPanelStyle CACBXApplyCustomBg(CACBXPanelStyle s) {
    NSInteger mode = (NSInteger)CACBXFloatPref(@"CACPopupBgMode", 0.0);
    if (mode == 1) {
        UIColor *c = CACBXColorFromHex(CACBXStrPref(@"CACPopupBgColor"), nil);
        if (c) {
            BOOL light = CACBXColorIsLight(c);
            s.blur = NO; s.bgImage = nil; s.bg = c;
            s.text = light ? [UIColor colorWithWhite:0.07 alpha:1.0] : [UIColor whiteColor];
            s.sub  = light ? [UIColor colorWithWhite:0.22 alpha:1.0] : [UIColor colorWithWhite:1.0 alpha:0.80];
            s.weak = light ? [UIColor colorWithWhite:0.34 alpha:1.0] : [UIColor colorWithWhite:1.0 alpha:0.64];
            s.sep  = light ? [UIColor colorWithWhite:0.0 alpha:0.13] : [UIColor colorWithWhite:1.0 alpha:0.18];
            s.dim  = [UIColor colorWithWhite:0.0 alpha:0.42];
            s.border = light ? [UIColor colorWithWhite:0.0 alpha:0.12] : [UIColor colorWithWhite:1.0 alpha:0.22];
        }
    } else if (mode == 2) {
        NSString *path = CACBXStrPref(@"CACPopupBgImage");
        UIImage *img = path.length ? [UIImage imageWithContentsOfFile:path] : nil;
        if (img) {
            s.blur = NO; s.bgImage = img; s.bg = [UIColor blackColor];
            s.text = [UIColor whiteColor];
            s.sub  = [UIColor colorWithWhite:1.0 alpha:0.84];
            s.weak = [UIColor colorWithWhite:1.0 alpha:0.68];
            s.sep  = [UIColor colorWithWhite:1.0 alpha:0.22];
            s.dim  = [UIColor colorWithWhite:0.0 alpha:0.42];
            s.border = [UIColor colorWithWhite:1.0 alpha:0.24];
        }
    }
    return s;
}

static CACBXPanelStyle CACBXPanelStyleFor(NSInteger t) {
    CACBXPanelStyle s = (CACBXPanelStyle){ .blur = NO,
                                           .blurStyle = UIBlurEffectStyleDark,
                                           .radius = 22.0 };
    switch (t) {
        case CACBXPanelThemeLight:
            s.blur = YES;
            s.blurStyle = UIBlurEffectStyleSystemMaterialLight;
            // ★ 固定「浅底 + 深字」：labelColor 在深色模式会变白 → 白字压浅底，完全看不清
            s.text  = [UIColor colorWithRed:0.08 green:0.09 blue:0.11 alpha:1.0];
            s.sub   = [UIColor colorWithRed:0.25 green:0.28 blue:0.33 alpha:1.0];
            s.weak  = [UIColor colorWithRed:0.38 green:0.41 blue:0.46 alpha:1.0];
            s.sep   = [UIColor colorWithWhite:0.0 alpha:0.13];
            s.dim   = [UIColor colorWithWhite:0.0 alpha:0.28];
            s.border = [UIColor colorWithWhite:0.0 alpha:0.10];
            s.borderWidth = 0.5;
            break;
        case CACBXPanelThemeMidnight:
            s.bg    = [UIColor colorWithRed:0.043 green:0.075 blue:0.133 alpha:1.0];
            s.text  = [UIColor whiteColor];
            s.sub   = [UIColor colorWithWhite:1.0 alpha:0.62];
            s.weak  = [UIColor colorWithWhite:1.0 alpha:0.45];
            s.sep   = [UIColor colorWithWhite:1.0 alpha:0.12];
            s.dim   = [UIColor colorWithWhite:0.0 alpha:0.52];
            s.border = [UIColor colorWithRed:0.35 green:0.55 blue:0.95 alpha:0.35];
            s.borderWidth = 1.0; s.radius = 20.0;
            break;
        case CACBXPanelThemeNeon:
            s.bg    = [UIColor colorWithWhite:0.03 alpha:1.0];
            s.text  = [UIColor whiteColor];
            s.sub   = [UIColor colorWithWhite:1.0 alpha:0.66];
            s.weak  = [UIColor colorWithWhite:1.0 alpha:0.48];
            s.sep   = [UIColor colorWithRed:0.0 green:0.85 blue:1.0 alpha:0.22];
            s.dim   = [UIColor colorWithWhite:0.0 alpha:0.62];
            s.border = [UIColor colorWithRed:0.0 green:0.85 blue:1.0 alpha:0.85];
            s.borderWidth = 1.5; s.radius = 24.0;
            break;
        case CACBXPanelThemePaper:
            s.bg    = [UIColor colorWithRed:0.969 green:0.953 blue:0.918 alpha:1.0];
            s.text  = [UIColor colorWithRed:0.23 green:0.18 blue:0.13 alpha:1.0];
            s.sub   = [UIColor colorWithRed:0.36 green:0.31 blue:0.25 alpha:1.0];
            s.weak  = [UIColor colorWithRed:0.45 green:0.40 blue:0.34 alpha:1.0];
            s.sep   = [UIColor colorWithWhite:0.0 alpha:0.10];
            s.dim   = [UIColor colorWithWhite:0.0 alpha:0.30];
            s.border = [UIColor colorWithWhite:0.0 alpha:0.08];
            s.borderWidth = 0.5; s.radius = 18.0;
            break;
        case CACBXPanelThemeForest:
            s.bg    = [UIColor colorWithRed:0.06 green:0.16 blue:0.12 alpha:1.0];
            s.text  = [UIColor colorWithRed:0.90 green:1.0 blue:0.92 alpha:1.0];
            s.sub   = [UIColor colorWithRed:0.62 green:0.88 blue:0.70 alpha:1.0];
            s.weak  = [UIColor colorWithRed:0.50 green:0.76 blue:0.58 alpha:1.0];
            s.sep   = [UIColor colorWithRed:0.40 green:0.85 blue:0.55 alpha:0.20];
            s.dim   = [UIColor colorWithWhite:0.0 alpha:0.48];
            s.border = [UIColor colorWithRed:0.30 green:0.80 blue:0.48 alpha:0.6];
            s.borderWidth = 1.2; s.radius = 20.0;
            break;
        case CACBXPanelThemeSakura:
            s.bg    = [UIColor colorWithRed:1.0 green:0.94 blue:0.96 alpha:1.0];
            s.text  = [UIColor colorWithRed:0.45 green:0.16 blue:0.30 alpha:1.0];
            s.sub   = [UIColor colorWithRed:0.62 green:0.32 blue:0.45 alpha:1.0];
            s.weak  = [UIColor colorWithRed:0.72 green:0.48 blue:0.58 alpha:1.0];
            s.sep   = [UIColor colorWithRed:0.9 green:0.4 blue:0.6 alpha:0.18];
            s.dim   = [UIColor colorWithRed:0.2 green:0.0 blue:0.1 alpha:0.30];
            s.border = [UIColor colorWithRed:1.0 green:0.5 blue:0.7 alpha:0.7];
            s.borderWidth = 1.2; s.radius = 22.0;
            break;
        case CACBXPanelThemeLiquid:
            // ★ 液态也固定浅底深字，避免跟随系统深色模式后「浅毛玻璃 + 白字」
            s.blur = YES;
            s.blurStyle = UIBlurEffectStyleSystemMaterialLight;
            s.text  = [UIColor colorWithRed:0.08 green:0.09 blue:0.11 alpha:1.0];
            s.sub   = [UIColor colorWithRed:0.25 green:0.28 blue:0.33 alpha:1.0];
            s.weak  = [UIColor colorWithRed:0.38 green:0.41 blue:0.46 alpha:1.0];
            s.sep   = [UIColor colorWithWhite:0.0 alpha:0.16];
            s.dim   = [UIColor colorWithWhite:0.0 alpha:0.34];
            s.border = [UIColor colorWithWhite:1.0 alpha:0.65];
            s.borderWidth = 1.0; s.radius = 26.0;
            break;
        default:
            s.blur = YES;
            s.blurStyle = UIBlurEffectStyleDark;
            s.text  = [UIColor whiteColor];
            s.sub   = [UIColor colorWithWhite:1.0 alpha:0.55];
            s.weak  = [UIColor colorWithWhite:1.0 alpha:0.42];
            s.sep   = [UIColor colorWithWhite:1.0 alpha:0.10];
            s.dim   = [UIColor colorWithWhite:0.0 alpha:0.45];
            break;
    }
    return CACBXApplyCustomBg(s);
}

/// 自定义背景图铺满卡片，并加一层遮罩保证文字始终可读
static void CACBXDecorateCardBackground(UIView *host, CACBXPanelStyle ps) {
    if (!ps.bgImage) return;
    UIImageView *iv = [[UIImageView alloc] initWithImage:ps.bgImage];
    iv.frame = host.bounds;
    iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    [host insertSubview:iv atIndex:0];
    UIView *scrim = [[UIView alloc] initWithFrame:host.bounds];
    scrim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.46];
    scrim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    scrim.userInteractionEnabled = NO;
    [host insertSubview:scrim atIndex:1];
}

#pragma mark - 节日详情子卡片（点列表某条进入）

/// 0.9.378 层级收敛：
/// 之前面板 level=1000000 且详情复用它，远超系统/截屏能正常合成的层级，
/// 真机出现「详情卡片被桌面图标穿透盖住」。现在收敛到合理区间：
///   详情 2200  >  面板 2100  >  气泡 DIOverlayWindow 2001  >  桌面图标(0)

@interface CACBXHolidayDetail : UIView
+ (void)presentEntry:(NSDictionary *)item inWindow:(UIWindow *)win;
/// 关闭详情（面板保持不动，可继续点别的条目）
+ (void)dismissAnimated:(BOOL)animated;
- (void)closeAnimated:(BOOL)animated;
/// 调试用：离屏渲染一张 PNG（锁屏/息屏也能看）
+ (void)renderPreviewToPath:(NSString *)path;
@end

@implementation CACBXHolidayDetail {
    NSDictionary *_item;
    UIControl     *_dim;
    UIView        *_card;
}

/// 详情独占一个更高层窗口：面板关/开都不影响它，它关闭也不碰面板。
+ (UIWindow *)ensureDetailWindowForScene:(UIWindowScene *)scene bounds:(CGRect)bounds {
    if (!scene) {
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]] &&
                sc.activationState == UISceneActivationStateForegroundActive) {
                scene = (UIWindowScene *)sc;
                break;
            }
        }
    }
    if (!scene) return nil;
    if (!gCACBXDetailWin || gCACBXDetailWin.windowScene != scene) {
        gCACBXDetailWin = [[UIWindow alloc] initWithWindowScene:scene];
        gCACBXDetailWin.windowLevel = kCACBXDetailWindowLevel;
        gCACBXDetailWin.backgroundColor = [UIColor clearColor];
        gCACBXDetailWin.rootViewController = [[UIViewController alloc] init];
        gCACBXDetailWin.rootViewController.view.backgroundColor = [UIColor clearColor];
    }
    gCACBXDetailWin.frame = bounds;
    gCACBXDetailWin.hidden = NO;
    gCACBXDetailWin.userInteractionEnabled = YES;   // 关闭时被置 NO，重开必须恢复
    return gCACBXDetailWin;
}

+ (void)dismissAnimated:(BOOL)animated {
    if (!gCACBXDetailWin) return;
    CACBXHolidayDetail *last = nil;
    UIView *droot = gCACBXDetailWin.rootViewController.view ?: gCACBXDetailWin;
    for (UIView *v in [droot.subviews copy]) {
        if ([v isKindOfClass:[CACBXHolidayDetail class]]) last = (CACBXHolidayDetail *)v;
    }
    if (last) [last closeAnimated:animated];
    else {
        gCACBXDetailWin.hidden = YES;
        gCACBXDetailWin.userInteractionEnabled = NO;
    }
}

+ (void)presentEntry:(NSDictionary *)item inWindow:(UIWindow *)win {
    if (![item isKindOfClass:[NSDictionary class]]) return;
    UIWindow *base = win ?: gCACBXPanelWin;
    UIWindow *dw = [self ensureDetailWindowForScene:base.windowScene bounds:base.bounds];
    if (!dw) return;

    // 只清旧详情，绝不移除面板（面板由它自己的 × 关闭）
    // 0.9.387：卡片挂到详情窗口 rootVC.view 上（而不是 window 直属），
    // 这样挂在 rootVC 上的地图 ActionSheet 一定在卡片之上，层级不会再错。
    UIView *droot = dw.rootViewController.view ?: dw;
    for (UIView *v in [droot.subviews copy]) {
        if ([v isKindOfClass:[CACBXHolidayDetail class]]) [v removeFromSuperview];
    }

    CACBXHolidayDetail *d = [[CACBXHolidayDetail alloc] initWithFrame:droot.bounds];
    d->_item = item;
    [d build];
    [droot addSubview:d];
    [droot bringSubviewToFront:d];
    d.alpha = 0.0;
    d->_card.transform = CGAffineTransformMakeScale(0.94, 0.94);
    [UIView animateWithDuration:0.20 delay:0
         usingSpringWithDamping:0.88 initialSpringVelocity:0.5
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        d.alpha = 1.0;
        d->_card.transform = CGAffineTransformIdentity;
    } completion:nil];
    CACBXLog(@"详情已弹出 level=%.0f（面板 %.0f）",
             kCACBXDetailWindowLevel, kCACBXPanelWindowLevel);
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    }
    return self;
}

- (void)build {
    NSDictionary *h   = _item[@"h"] ?: @{};
    NSInteger days    = [_item[@"days"] integerValue];
    NSDate *date      = _item[@"date"];
    NSString *tag     = CACBXTagOf(h);
    UIColor *tagColor = CACBXTagColor(tag);
    NSString *type    = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @"";
    NSString *rangeEnd = [h[@"rangeEnd"] isKindOfClass:[NSString class]] ? h[@"rangeEnd"] : nil;
    BOOL isExam = [type isEqualToString:@"考试"] && rangeEnd.length > 0;
    NSDate *endDate = rangeEnd.length ? [CACBXDayFmt() dateFromString:rangeEnd] : nil;

    CACBXPanelStyle ps = CACBXPanelStyleFor(CACBXPopupThemeForEntry(h));
    CGFloat alpha = 0.96;
    if (h[@"opacity"]) alpha = [h[@"opacity"] floatValue];

    CGFloat w = self.bounds.size.width, hgt = self.bounds.size.height;
    CGFloat cardW = MIN(320.0, w - 48.0);
    CGFloat cardH = MIN(hgt - 110.0, 640.0);

    _dim = [[UIControl alloc] initWithFrame:self.bounds];
    _dim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.34];
    _dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_dim addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_dim];

    UIView *card = nil;
    if (ps.blur) {
        UIVisualEffectView *v = [[UIVisualEffectView alloc]
                                 initWithEffect:[UIBlurEffect effectWithStyle:ps.blurStyle]];
        card = v;
    } else {
        card = [[UIView alloc] init];
        card.backgroundColor = [(ps.bg ?: [UIColor blackColor]) colorWithAlphaComponent:alpha];
    }
    card.frame = CGRectMake((w - cardW) / 2.0, (hgt - cardH) / 2.0, cardW, cardH);
    card.layer.cornerRadius = ps.radius;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    if (ps.border && ps.borderWidth > 0) {
        card.layer.borderWidth = ps.borderWidth;
        card.layer.borderColor = ps.border.CGColor;
    }
    [self addSubview:card];
    _card = card;

    UIView *host = [card isKindOfClass:[UIVisualEffectView class]]
                 ? ((UIVisualEffectView *)card).contentView : card;
    CACBXDecorateCardBackground(host, ps);

    // 0.9.384：预设背景图（编辑页选择后同步到胶囊详情）
    NSInteger bgPreset = [h[@"bgPreset"] integerValue];
    UIImage *bgImg = bgPreset > 0 ? CACBXBGImage(bgPreset) : nil;
    if (bgImg) {
        card.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.94];
        UIImageView *iv = [[UIImageView alloc] initWithFrame:host.bounds];
        iv.image = bgImg;
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        iv.alpha = 0.92;
        [host insertSubview:iv atIndex:0];
        UIView *shade = [[UIView alloc] initWithFrame:host.bounds];
        shade.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.18];
        shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [host insertSubview:shade aboveSubview:iv];
        ps.text = [UIColor whiteColor];
        ps.sub  = [UIColor colorWithWhite:1.0 alpha:0.78];
        ps.weak = [UIColor colorWithWhite:1.0 alpha:0.62];
        ps.sep  = [UIColor colorWithWhite:1.0 alpha:0.20];
    }

    // ---- 顶部：彩带标签 + 关闭
    UIImage *rib = CACBXRibbonImage(tag, tagColor);
    UIImageView *ribView = [[UIImageView alloc] initWithImage:rib];
    ribView.frame = CGRectMake(18, 18, rib.size.width, rib.size.height);
    [host addSubview:ribView];

    UILabel *typeLab = [[UILabel alloc] initWithFrame:CGRectMake(18 + rib.size.width + 7.0, 18,
                                                                 80, rib.size.height)];
    typeLab.text = type;
    typeLab.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium];
    typeLab.textColor = ps.weak ?: [UIColor colorWithWhite:1.0 alpha:0.5];
    [host addSubview:typeLab];

    // 0.9.384：闹钟提醒角标
    BOOL alarmOn = CACBXAlarmOn(h);
    if (alarmOn) {
        UILabel *bell = [[UILabel alloc] initWithFrame:CGRectMake(cardW - 44 - 78, 18, 70, 22)];
        bell.text = @"🔔 闹钟";
        bell.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightSemibold];
        bell.textColor = [UIColor systemYellowColor];
        bell.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.28];
        bell.layer.cornerRadius = 11;
        bell.layer.cornerCurve = kCACornerCurveContinuous;
        bell.clipsToBounds = YES;
        bell.textAlignment = NSTextAlignmentCenter;
        [host addSubview:bell];
    }

    UIButton *x = [UIButton buttonWithType:UIButtonTypeSystem];
    x.frame = CGRectMake(cardW - 44, 12, 32, 32);
    [x setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    x.tintColor = ps.sub ?: [UIColor colorWithWhite:1.0 alpha:0.55];
    [x addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [host addSubview:x];

    // ---- 名称（0.9.377：左侧多彩分类图标 + 名称）
    NSString *catSym = nil; UIColor *catColor = nil;
    CACBXCategory(h, h[@"name"], &catSym, &catColor);
    UIView *catBadge = [[UIView alloc] initWithFrame:CGRectMake(18, 45, 26, 26)];
    catBadge.backgroundColor = [catColor colorWithAlphaComponent:0.22];
    catBadge.layer.cornerRadius = 8.0;
    catBadge.layer.cornerCurve = kCACornerCurveContinuous;
    [host addSubview:catBadge];
    UIImageView *catIV = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:catSym ?: @"star.fill"]];
    catIV.frame = CGRectMake(5, 5, 16, 16);
    catIV.contentMode = UIViewContentModeScaleAspectFit;
    catIV.tintColor = catColor;
    [catBadge addSubview:catIV];

    UILabel *name = [[UILabel alloc] initWithFrame:CGRectMake(52, 44, cardW - 70, 28)];
    name.text = h[@"name"] ?: @"";
    name.font = [UIFont systemFontOfSize:21 weight:UIFontWeightSemibold];
    name.textColor = ps.text ?: [UIColor whiteColor];
    name.lineBreakMode = NSLineBreakByTruncatingTail;
    [host addSubview:name];

    // ---- 大数字（0.9.384：改成真正的倒计时文案，不再显示「今天是第 N 天」）
    NSString *kicker = nil, *big = nil, *unit = nil;
    BOOL todayFlag = NO;
    {
        NSCalendar *cal = [NSCalendar currentCalendar];
        NSDate *todayStart = [cal startOfDayForDate:[NSDate date]];
        if (isExam && date && endDate) {
            NSDate *s0 = [cal startOfDayForDate:date];
            NSDate *e0 = [cal startOfDayForDate:endDate];
            NSInteger total = (NSInteger)llround([e0 timeIntervalSinceDate:s0] / 86400.0) + 1;
            if (total < 1) total = 1;
            if ([todayStart compare:s0] == NSOrderedAscending) {
                NSInteger rem = (NSInteger)llround([s0 timeIntervalSinceDate:todayStart] / 86400.0);
                kicker = @"距离开始还有";
                big = [NSString stringWithFormat:@"%ld", (long)MAX(0, rem)];
                unit = [NSString stringWithFormat:@"共 %ld 天", (long)total];
            } else if ([todayStart compare:e0] == NSOrderedDescending) {
                NSInteger past = (NSInteger)llround([todayStart timeIntervalSinceDate:e0] / 86400.0);
                kicker = @"已经结束";
                big = [NSString stringWithFormat:@"%ld", (long)past];
                unit = [NSString stringWithFormat:@"共 %ld 天", (long)total];
            } else {
                NSInteger rem = (NSInteger)llround([e0 timeIntervalSinceDate:todayStart] / 86400.0);
                todayFlag = YES;
                if (rem <= 0) {
                    kicker = @"今天";
                    big = @"最后一天";
                    unit = [NSString stringWithFormat:@"考试进行中 · 共 %ld 天", (long)total];
                } else {
                    kicker = @"距离结束还有";
                    big = [NSString stringWithFormat:@"%ld", (long)rem];
                    unit = [NSString stringWithFormat:@"考试进行中 · 共 %ld 天", (long)total];
                }
            }
        } else if (date) {
            if (days < 0) {
                kicker = @"已经过去";
                big = [NSString stringWithFormat:@"%ld", (long)-days];
                unit = [NSString stringWithFormat:@"已过去 %ld 天", (long)-days];
            } else if (days == 0) {
                todayFlag = YES;
                kicker = @"就是";
                big = @"今天";
                NSInteger years = [[NSCalendar currentCalendar] components:NSCalendarUnitYear
                                                                  fromDate:date toDate:[NSDate date]
                                                                   options:0].year;
                unit = years > 0 ? [NSString stringWithFormat:@"第 %ld 周年", (long)years] : @"就是今天";
            } else {
                // 精确到时间：填了时间/日期时间就额外算小时
                NSDate *target = [cal startOfDayForDate:date];
                NSString *dt = [h[@"dateTime"] isKindOfClass:[NSString class]] ? h[@"dateTime"] : nil;
                NSString *tm = [h[@"time"] isKindOfClass:[NSString class]] ? h[@"time"] : nil;
                if ([h[@"yearly"] boolValue]) {
                    NSDateComponents *c = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:date];
                    c.year = [cal component:NSCalendarUnitYear fromDate:todayStart];
                    NSDate *cand = [cal dateFromComponents:c];
                    if ([cand compare:todayStart] == NSOrderedAscending) {
                        c.year += 1;
                        cand = [cal dateFromComponents:c];
                    }
                    target = [cal startOfDayForDate:cand];
                }
                NSDateFormatter *hf = [[NSDateFormatter alloc] init];
                hf.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
                hf.dateFormat = @"HH:mm";
                NSDate *timed = nil;
                if (dt.length >= 16) {
                    NSDateFormatter *ff = [[NSDateFormatter alloc] init];
                    ff.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
                    ff.dateFormat = @"yyyy-MM-dd HH:mm";
                    timed = [ff dateFromString:dt];
                    if (timed && [h[@"yearly"] boolValue]) {
                        NSDateComponents *c = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitHour|NSCalendarUnitMinute) fromDate:timed];
                        c.year = [cal component:NSCalendarUnitYear fromDate:target];
                        timed = [cal dateFromComponents:c];
                        if ([timed compare:[NSDate date]] == NSOrderedAscending) {
                            c.year += 1;
                            timed = [cal dateFromComponents:c];
                        }
                    }
                } else if (tm.length) {
                    NSDate *t = [hf dateFromString:tm];
                    if (t) {
                        NSDateComponents *tc = [cal components:(NSCalendarUnitHour|NSCalendarUnitMinute) fromDate:t];
                        NSDateComponents *dc = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:target];
                        dc.hour = tc.hour; dc.minute = tc.minute;
                        timed = [cal dateFromComponents:dc];
                    }
                }
                NSTimeInterval iv = timed ? [timed timeIntervalSinceNow] : [target timeIntervalSinceNow];
                if (iv > 0) {
                    NSInteger dd = (NSInteger)(iv / 86400.0);
                    NSInteger hh = (NSInteger)((iv - dd * 86400.0) / 3600.0);
                    if (dd <= 0 && hh <= 0) { dd = 1; hh = 0; }
                    kicker = @"距离还有";
                    big = [NSString stringWithFormat:@"%ld", (long)MAX(0, dd)];
                    unit = hh > 0 ? [NSString stringWithFormat:@"还有 %ld 天 %ld 小时", (long)MAX(0, dd), (long)hh]
                                  : [NSString stringWithFormat:@"还有 %ld 天", (long)MAX(0, dd)];
                } else {
                    kicker = @"距离还有";
                    big = [NSString stringWithFormat:@"%ld", (long)days];
                    unit = [NSString stringWithFormat:@"还有 %ld 天", (long)days];
                }
            }
        } else {
            kicker = @"日期";
            big = @"—";
            unit = @"未设置";
        }
    }

    UILabel *kick = [[UILabel alloc] initWithFrame:CGRectMake(18, 80, cardW - 36, 16)];
    kick.text = kicker;
    kick.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    kick.textColor = ps.sub ?: [UIColor colorWithWhite:1.0 alpha:0.6];
    [host addSubview:kick];

    UIColor *accent = tagColor;
    if (todayFlag) accent = [UIColor systemRedColor];
    else if (days < 0 && !isExam) accent = [UIColor systemPinkColor];
    if (bgImg) accent = [UIColor whiteColor];

    UILabel *num = [[UILabel alloc] initWithFrame:CGRectMake(18, 96, cardW - 36, 66)];
    num.text = big;
    num.font = [UIFont systemFontOfSize:56 weight:UIFontWeightBold];
    num.textColor = accent;
    num.adjustsFontSizeToFitWidth = YES;
    num.minimumScaleFactor = 0.5;
    num.baselineAdjustment = UIBaselineAdjustmentAlignCenters;
    [host addSubview:num];

    // 小胶囊：还有 N 天 / DAY +N / 共 M 天
    UIFont *pillFont = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    CGSize pillFit = [unit sizeWithAttributes:@{ NSFontAttributeName: pillFont }];
    CGFloat pillW = MIN(cardW - 36, ceil(pillFit.width) + 22.0);
    UIView *pill = [[UIView alloc] initWithFrame:CGRectMake(18, 166, pillW, 22.0)];
    pill.backgroundColor = [accent colorWithAlphaComponent:0.16];
    pill.layer.cornerRadius = 11.0;
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    [host addSubview:pill];

    UILabel *pillLab = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, pillW, 22.0)];
    pillLab.text = unit;
    pillLab.font = pillFont;
    pillLab.textColor = ps.text ?: [UIColor whiteColor];   // ★ 浅色主题下 accent 太淡，用前景色
    pillLab.textAlignment = NSTextAlignmentCenter;
    [pill addSubview:pillLab];

    // ---- 日期（考试显示区间）
    NSString *dateStr = date ? [CACBXShowFmt() stringFromDate:date] : @"";
    if (isExam) {
        NSDate *ed = endDate;
        if (ed && date) {
            NSString *ds1 = [CACBXShowFmt() stringFromDate:date];
            NSString *ds2 = [CACBXShowFmt() stringFromDate:ed];
            dateStr = [ds1 isEqualToString:ds2] ? ds1 : [NSString stringWithFormat:@"%@ — %@", ds1, ds2];
        }
    } else if ([h[@"yearly"] boolValue]) {
        dateStr = [dateStr stringByAppendingString:@" · 每年"];
    }
    UILabel *dateLab = [[UILabel alloc] initWithFrame:CGRectMake(18, 196, cardW - 36, 16)];
    dateLab.text = dateStr;
    dateLab.font = [UIFont systemFontOfSize:12];
    dateLab.textColor = ps.sub ?: [UIColor colorWithWhite:1.0 alpha:0.6];
    [host addSubview:dateLab];

    // ---- 0.9.387：详情下半部分重排（考试场次卡片化 / 导航整行按钮 / 提醒胶囊 / 正文），可上下滚动
    CGFloat lowerTop = 224.0;
    CGFloat lowerH = MAX(80.0, cardH - lowerTop - 40.0);
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:CGRectMake(0, lowerTop, cardW, lowerH)];
    sv.backgroundColor = [UIColor clearColor];
    sv.showsVerticalScrollIndicator = YES;
    sv.alwaysBounceVertical = NO;
    sv.delaysContentTouches = NO;
    sv.canCancelContentTouches = NO;
    [host addSubview:sv];

    CGFloat cw = cardW - 36.0;
    __block CGFloat cy = 2.0;
    UIColor *bodyColor = ps.text ?: [UIColor whiteColor];
    UIColor *subColor  = ps.sub ?: [UIColor colorWithWhite:1.0 alpha:0.68];
    CGFloat boxFillA = bgImg ? 0.14 : 0.07;
    UIColor *boxFill  = [bodyColor colorWithAlphaComponent:boxFillA];
    UIColor *lineCol  = ps.sep ?: [UIColor colorWithWhite:1.0 alpha:0.12];

    void (^addCaption)(NSString *) = ^(NSString *t) {
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(18, cy, cw, 14)];
        l.text = t;
        l.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
        l.textColor = [accent colorWithAlphaComponent:0.95];
        [sv addSubview:l];
        cy += 18.0;
    };
    void (^addBodyLine)(NSString *, UIFont *, UIColor *) = ^(NSString *t, UIFont *f, UIColor *c) {
        NSMutableParagraphStyle *st = [[NSMutableParagraphStyle alloc] init];
        st.lineSpacing = 2.0;
        st.lineBreakMode = NSLineBreakByWordWrapping;
        CGRect br = [t boundingRectWithSize:CGSizeMake(cw, CGFLOAT_MAX)
                                    options:NSStringDrawingUsesLineFragmentOrigin
                                 attributes:@{ NSFontAttributeName: f, NSParagraphStyleAttributeName: st }
                                    context:nil];
        CGFloat hh = MAX(16.0, ceil(br.size.height));
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(18, cy, cw, hh)];
        l.numberOfLines = 0;
        l.attributedText = [[NSAttributedString alloc] initWithString:t
                                                            attributes:@{ NSFontAttributeName: f,
                                                                          NSForegroundColorAttributeName: c,
                                                                          NSParagraphStyleAttributeName: st }];
        [sv addSubview:l];
        cy += hh + 3.0;
    };

    // ---- 考试场次：每场一张小卡片，「第 N 场」徽章 + 名称 + 独立一行时间
    NSArray *exams = [h[@"exams"] isKindOfClass:[NSArray class]] ? h[@"exams"] : nil;
    if (isExam && exams.count) {
        addCaption(@"考试场次");
        NSDateFormatter *full = [[NSDateFormatter alloc] init];
        full.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        full.dateFormat = @"yyyy-MM-dd HH:mm";
        NSDateFormatter *md = [[NSDateFormatter alloc] init];
        md.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
        md.dateFormat = @"M月d日";
        NSDateFormatter *hm = [[NSDateFormatter alloc] init];
        hm.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        hm.dateFormat = @"HH:mm";
        for (NSUInteger k = 0; k < exams.count; k++) {
            id obj = exams[k];
            if (![obj isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary *e = obj;
            NSString *atS = [e[@"at"] isKindOfClass:[NSString class]] ? e[@"at"] : @"";
            if (atS.length < 16 && date) {
                atS = [NSString stringWithFormat:@"%@ 09:00", [CACBXDayFmt() stringFromDate:date]];
            }
            NSDate *at = [full dateFromString:atS];
            if (!at) continue;
            NSString *edS = [e[@"end"] isKindOfClass:[NSString class]] ? e[@"end"] : @"";
            NSDate *en = edS.length ? [full dateFromString:edS] : nil;
            if (!en || [en compare:at] != NSOrderedDescending) en = [at dateByAddingTimeInterval:2 * 3600];
            NSString *nm = ([e[@"name"] isKindOfClass:[NSString class]] && [e[@"name"] length]) ? e[@"name"] : @"";

            NSString *when = nil;
            if ([[md stringFromDate:at] isEqualToString:[md stringFromDate:en]]) {
                when = [NSString stringWithFormat:@"%@ %@ – %@", [md stringFromDate:at],
                                                                    [hm stringFromDate:at], [hm stringFromDate:en]];
            } else {
                when = [NSString stringWithFormat:@"%@ %@ – %@ %@", [md stringFromDate:at], [hm stringFromDate:at],
                                                                    [md stringFromDate:en], [hm stringFromDate:en]];
            }

            CGFloat pad = 8.0;
            CGFloat badgeW = 44.0, badgeH = 19.0, gap = 7.0;
            CGFloat tx = 18.0 + pad + badgeW + gap;
            CGFloat tw = cw - pad * 2 - badgeW - gap;
            BOOL hasName = nm.length > 0;
            CGFloat boxH = hasName ? (pad + badgeH + 4.0 + 16.0 + pad) : (pad + badgeH + pad);

            UIView *box = [[UIView alloc] initWithFrame:CGRectMake(18.0, cy, cw, boxH)];
            box.backgroundColor = boxFill;
            box.layer.cornerRadius = 12.0;
            box.layer.cornerCurve = kCACornerCurveContinuous;
            box.layer.borderWidth = 0.5;
            box.layer.borderColor = [lineCol colorWithAlphaComponent:0.12].CGColor;
            [sv addSubview:box];

            UILabel *badge = [[UILabel alloc] initWithFrame:CGRectMake(pad, pad, badgeW, badgeH)];
            badge.text = [NSString stringWithFormat:@"第 %lu 场", (unsigned long)(k + 1)];
            badge.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold];
            badge.textColor = accent;
            badge.backgroundColor = [accent colorWithAlphaComponent:0.18];
            badge.textAlignment = NSTextAlignmentCenter;
            badge.layer.cornerRadius = 6.0;
            badge.layer.cornerCurve = kCACornerCurveContinuous;
            badge.clipsToBounds = YES;
            [box addSubview:badge];

            if (hasName) {
                UILabel *nmLab = [[UILabel alloc] initWithFrame:CGRectMake(tx - 18.0, pad, tw, 19.0)];
                nmLab.text = nm;
                nmLab.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
                nmLab.textColor = bodyColor;
                nmLab.lineBreakMode = NSLineBreakByTruncatingTail;
                [box addSubview:nmLab];

                UILabel *whenLab = [[UILabel alloc] initWithFrame:CGRectMake(tx - 18.0, pad + badgeH + 4.0, tw, 16.0)];
                whenLab.text = when;
                whenLab.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
                whenLab.textColor = subColor;
                whenLab.lineBreakMode = NSLineBreakByTruncatingTail;
                whenLab.minimumScaleFactor = 0.8;
                whenLab.adjustsFontSizeToFitWidth = YES;
                [box addSubview:whenLab];
            } else {
                UILabel *whenLab = [[UILabel alloc] initWithFrame:CGRectMake(tx - 18.0, pad + (badgeH - 16.0) / 2.0, tw, 16.0)];
                whenLab.text = when;
                whenLab.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
                whenLab.textColor = subColor;
                whenLab.lineBreakMode = NSLineBreakByTruncatingTail;
                whenLab.minimumScaleFactor = 0.8;
                whenLab.adjustsFontSizeToFitWidth = YES;
                [box addSubview:whenLab];
            }
            cy += boxH + 7.0;
        }
        cy += 1.0;
    }

    // ---- 导航地址：地址独立成块，下方整行「地图导航」按钮，好点且不被挤
    NSString *addr = [h[@"address"] isKindOfClass:[NSString class]] ? h[@"address"] : nil;
    UIButton *navBtn = nil;
    if (addr.length) {
        addCaption(@"导航地址");
        CGFloat pad = 8.0;
        UIFont *af = [UIFont systemFontOfSize:12];
        NSString *addrLine = [NSString stringWithFormat:@"📍 %@", addr];
        CGRect abr = [addrLine boundingRectWithSize:CGSizeMake(cw - pad * 2, CGFLOAT_MAX)
                                            options:NSStringDrawingUsesLineFragmentOrigin
                                         attributes:@{ NSFontAttributeName: af }
                                            context:nil];
        CGFloat ah = MAX(17.0, ceil(abr.size.height));
        CGFloat nh = 34.0;
        CGFloat boxH = pad + ah + 6.0 + nh + pad;

        UIView *navBox = [[UIView alloc] initWithFrame:CGRectMake(18.0, cy, cw, boxH)];
        navBox.backgroundColor = boxFill;
        navBox.layer.cornerRadius = 12.0;
        navBox.layer.cornerCurve = kCACornerCurveContinuous;
        navBox.layer.borderWidth = 0.5;
        navBox.layer.borderColor = [lineCol colorWithAlphaComponent:0.12].CGColor;
        [sv addSubview:navBox];

        UILabel *al = [[UILabel alloc] initWithFrame:CGRectMake(pad, pad, cw - pad * 2, ah)];
        al.text = addrLine;
        al.font = af;
        al.textColor = bodyColor;
        al.numberOfLines = 0;
        [navBox addSubview:al];

        UIButton *nav = [UIButton buttonWithType:UIButtonTypeSystem];
        nav.frame = CGRectMake(pad, pad + ah + 6.0, cw - pad * 2, nh);
        [nav setImage:[UIImage systemImageNamed:@"location.fill"] forState:UIControlStateNormal];
        [nav setTitle:@" 地图导航" forState:UIControlStateNormal];
        [nav setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        nav.tintColor = [UIColor whiteColor];
        nav.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        nav.backgroundColor = [UIColor systemBlueColor];
        nav.layer.cornerRadius = 10.0;
        nav.layer.cornerCurve = kCACornerCurveContinuous;
        nav.userInteractionEnabled = YES;
        nav.exclusiveTouch = YES;
        [nav addTarget:self action:@selector(navTapped) forControlEvents:UIControlEventTouchUpInside];
        [navBox addSubview:nav];
        navBtn = nav;
        cy += boxH + 8.0;
    }

    // ---- 提醒：到点提醒时间 / 区间内每天提醒 / 闹钟持续响铃（黄色胶囊）
    BOOL remindOn = [h[@"remind"] boolValue];
    BOOL everyDay = isExam && [h[@"rangeEveryDay"] boolValue];
    BOOL remindAlarmOn = CACBXAlarmOn(h);
    NSArray *rTimes = [h[@"times"] isKindOfClass:[NSArray class]] ? h[@"times"] : nil;
    if (remindOn || everyDay || remindAlarmOn) {
        addCaption(@"提醒");
        if (remindOn) {
            NSMutableArray *tms = [NSMutableArray array];
            for (id v in rTimes) {
                if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) [tms addObject:v];
            }
            NSString *line = tms.count
                ? [NSString stringWithFormat:@"⏰ 到点提醒  %@", [tms componentsJoinedByString:@" / "]]
                : @"⏰ 到点提醒";
            addBodyLine(line, [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium], bodyColor);
        }
        if (everyDay) {
            addBodyLine(@"📅 区间内每天提醒", [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium], bodyColor);
        }
        if (remindAlarmOn) {
            NSString *at = @"🔔 闹钟持续响铃";
            UIFont *af2 = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
            CGFloat w = MIN(cw, ceil([at sizeWithAttributes:@{ NSFontAttributeName: af2 }].width) + 28.0);
            UILabel *chip = [[UILabel alloc] initWithFrame:CGRectMake(18.0, cy + 1.0, w, 22.0)];
            chip.text = at;
            chip.font = af2;
            chip.textColor = [UIColor systemYellowColor];
            chip.backgroundColor = [[UIColor systemYellowColor] colorWithAlphaComponent:0.16];
            chip.textAlignment = NSTextAlignmentCenter;
            chip.layer.cornerRadius = 11.0;
            chip.layer.cornerCurve = kCACornerCurveContinuous;
            chip.clipsToBounds = YES;
            [sv addSubview:chip];
            cy += 25.0;
        }
        cy += 4.0;
    }

    if (cy > 8.0) {
        UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(18, cy, cw, 0.5)];
        sep.backgroundColor = lineCol;
        [sv addSubview:sep];
        cy += 8.0;
    }

    // ---- 标题正文（完整展示，超出可上下滚动）
    NSString *note = [h[@"note"] isKindOfClass:[NSString class]] ? h[@"note"] : @"";
    if (note.length == 0) {
        addBodyLine(@"没有正文，可在设置里点「编辑」补充", [UIFont systemFontOfSize:13], subColor);
    } else {
        addCaption(@"标题正文");
        addBodyLine(note, [UIFont systemFontOfSize:13.5], bodyColor);
    }
    sv.contentSize = CGSizeMake(cardW, cy + 14.0);
    if (navBtn) [navBtn.superview bringSubviewToFront:navBtn];

    // ---- 底部：类型提示
    UILabel *foot = [[UILabel alloc] initWithFrame:CGRectMake(18, cardH - 34, cardW - 36, 14)];
    foot.text = [NSString stringWithFormat:@"%@ · 可在设置中修改或删除", type.length ? type : @"纪念日"];
    foot.font = [UIFont systemFontOfSize:10.5];
    foot.textColor = ps.weak ?: [UIColor colorWithWhite:1.0 alpha:0.35];
    [host addSubview:foot];
}

+ (void)renderPreviewToPath:(NSString *)path {
    NSArray *list = CACBXHolidaySorted();
    if (list.count == 0) return;
    CGSize sz = CGSizeMake(428.0, 926.0);
    CACBXHolidayDetail *d = [[CACBXHolidayDetail alloc] initWithFrame:CGRectMake(0, 0, sz.width, sz.height)];
    d->_item = list.firstObject;
    [d build];

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 2.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextSetFillColorWithColor(ctx.CGContext, [UIColor whiteColor].CGColor);
        CGContextFillRect(ctx.CGContext, CGRectMake(0, 0, sz.width, sz.height));
        [d.layer renderInContext:ctx.CGContext];
    }];
    [UIImagePNGRepresentation(img) writeToFile:path atomically:YES];
}

/// 详情的 × / 遮罩只关详情本身：面板保持原样，可继续点其他条目。
- (void)navTapped {
    NSDictionary *h = [_item[@"h"] isKindOfClass:[NSDictionary class]] ? _item[@"h"] : @{};
    NSString *addr = [h[@"address"] isKindOfClass:[NSString class]] ? h[@"address"] : nil;
    NSString *title = [h[@"name"] isKindOfClass:[NSString class]] ? h[@"name"] : @"";
    if (addr.length == 0) return;
    CACBXLog(@"详情导航点击 addr=%@", addr);
    // 0.9.387：不再先关详情再弹窗（那样弹窗挂在普通窗口上会被 2200 详情 / 2100 面板盖住）。
    // 改为直接挂在详情窗口（2200，独立全屏窗口）自己的 rootVC 上弹出 ActionSheet，
    // 弹窗必然压在卡片之上；选完地图 / 取消 / 复制地址后再收起详情。
    __weak typeof(self) ws = self;
    CACBXOpenMap(addr, title, nil, ^{
        [ws closeAnimated:NO];
    });
}

- (void)close { [self closeAnimated:YES]; }

- (void)closeAnimated:(BOOL)animated {
    CACBXHolidayDetail *me = self;
    self.userInteractionEnabled = NO;   // 关闭动画期间不挡面板，可立刻点其他条目
    void (^finish)(void) = ^{
        [me removeFromSuperview];
        // ★ 修复：window 设了 rootViewController 后，rootVC.view 永远在 subviews 里，
        //   所以 subviews.count==0 永远不成立 → 窗口不隐藏 → 全屏透明窗口拦截所有触摸
        //   （主屏幕点不动、面板 × 关不掉、点条目无反应）。改为检查是否还有别的详情视图。
        BOOL hasOtherDetail = NO;
        UIView *droot = gCACBXDetailWin.rootViewController.view ?: gCACBXDetailWin;
        for (UIView *v in droot.subviews) {
            if ([v isKindOfClass:[CACBXHolidayDetail class]]) { hasOtherDetail = YES; break; }
        }
        if (gCACBXDetailWin && !hasOtherDetail) {
            gCACBXDetailWin.hidden = YES;
            gCACBXDetailWin.userInteractionEnabled = NO;   // 隐藏后绝不拦截触摸
        }
        CACBXLog(@"详情已关闭 winHidden=%d", gCACBXDetailWin.hidden);
    };
    if (!animated) { finish(); return; }
    [UIView animateWithDuration:0.16 animations:^{
        me.alpha = 0.0;
        me->_card.transform = CGAffineTransformMakeScale(0.95, 0.95);
    } completion:^(BOOL finished) {
        (void)finished;
        finish();
    }];
}

@end

#pragma mark - 0.9.379 万年历（点时间弹出月视图，公历 + 农历）

static UIWindow *gCACBXCalWin = nil;

/// 农历短文本：初一显示月名（如「冬月」），否则显示初X/十X/廿X
static NSString *CACBXLunarShort(NSDate *date) {
    static NSCalendar *cal = nil;
    static NSArray *months = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierChinese];
        months = @[@"正月",@"二月",@"三月",@"四月",@"五月",@"六月",
                   @"七月",@"八月",@"九月",@"十月",@"冬月",@"腊月"];
    });
    NSDateComponents *c = [cal components:(NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:date];
    if (c.month < 1 || c.month > 12) return @"";
    if (c.day == 1) return months[c.month - 1];
    NSInteger d = c.day;
    NSArray *digits = @[@"一",@"二",@"三",@"四",@"五",@"六",@"七",@"八",@"九",@"十"];
    if (d < 11) return [NSString stringWithFormat:@"初%@", digits[d-1]];
    if (d < 20) return [NSString stringWithFormat:@"十%@", digits[d-11]];
    if (d == 20) return @"二十";
    if (d < 30) return [NSString stringWithFormat:@"廿%@", digits[d-21]];
    return @"三十";
}

static NSString *CACBXLunarDayText(NSInteger d) {
    NSArray *digits = @[@"一",@"二",@"三",@"四",@"五",@"六",@"七",@"八",@"九",@"十"];
    if (d < 1) return @"";
    if (d == 10) return @"初十";
    if (d < 11) return [NSString stringWithFormat:@"初%@", digits[d - 1]];
    if (d < 20) return [NSString stringWithFormat:@"十%@", digits[d - 11]];
    if (d == 20) return @"二十";
    if (d < 30) return [NSString stringWithFormat:@"廿%@", digits[d - 21]];
    return @"三十";
}

/// 完整农历：农历冬月初十（闰月会带「闰」）
static NSString *CACBXLunarFull(NSDate *date) {
    static NSArray *months = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        months = @[@"正月",@"二月",@"三月",@"四月",@"五月",@"六月",
                   @"七月",@"八月",@"九月",@"十月",@"冬月",@"腊月"];
    });
    NSCalendar *cn = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierChinese];
    NSDateComponents *c = [cn components:(NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:date];
    if (c.month < 1 || c.month > 12) return @"";
    BOOL leap = NO;
    if ([c respondsToSelector:@selector(isLeapMonth)]) leap = c.isLeapMonth;
    return [NSString stringWithFormat:@"农历%@%@%@", leap ? @"闰" : @"", months[c.month - 1], CACBXLunarDayText(c.day)];
}

/// 干支年 + 生肖，如「丙午年 · 属马」
static NSString *CACBXGanZhiYear(NSDate *date) {
    NSCalendar *cn = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierChinese];
    NSInteger y = [cn component:NSCalendarUnitYear fromDate:date];
    if (y < 1 || y > 60) {
        NSInteger g = [[NSCalendar currentCalendar] component:NSCalendarUnitYear fromDate:date];
        y = ((g - 1984) % 60 + 60) % 60 + 1;
    }
    NSArray *stems = @[@"甲",@"乙",@"丙",@"丁",@"戊",@"己",@"庚",@"辛",@"壬",@"癸"];
    NSArray *branches = @[@"子",@"丑",@"寅",@"卯",@"辰",@"巳",@"午",@"未",@"申",@"酉",@"戌",@"亥"];
    NSArray *zodiac = @[@"鼠",@"牛",@"虎",@"兔",@"龙",@"蛇",@"马",@"羊",@"猴",@"鸡",@"狗",@"猪"];
    NSInteger idx = (y - 1) % 60;
    return [NSString stringWithFormat:@"%@%@年 · 属%@", stems[idx % 10], branches[idx % 12], zodiac[idx % 12]];
}

/// 二十四节气（21 世纪通用近似公式，个别年份可能差一天）
static NSString *CACBXSolarTerm(NSDate *date) {
    static NSArray *names = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[@"小寒",@"大寒",@"立春",@"雨水",@"惊蛰",@"春分",@"清明",@"谷雨",
                  @"立夏",@"小满",@"芒种",@"夏至",@"小暑",@"大暑",@"立秋",@"处暑",
                  @"白露",@"秋分",@"寒露",@"霜降",@"立冬",@"小雪",@"大雪",@"冬至"];
    });
    static const double Cs[24] = { 5.4055, 20.12, 3.87, 18.73, 5.63, 20.646, 4.81, 20.1,
                                   5.52, 21.04, 5.678, 21.37, 7.108, 22.83, 7.5, 23.13,
                                   7.646, 23.042, 8.318, 23.438, 7.438, 22.36, 7.18, 21.94 };
    NSDateComponents *dc = [[NSCalendar currentCalendar]
        components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:date];
    NSInteger y2 = dc.year % 100;
    for (int i = 0; i < 24; i++) {
        NSInteger month = i / 2 + 1;
        if (month != dc.month) continue;
        NSInteger L = (i < 4) ? (NSInteger)floor((y2 - 1) / 4.0) : (NSInteger)floor(y2 / 4.0);
        NSInteger day = (NSInteger)floor(y2 * 0.2422 + Cs[i]) - L;
        if (day == dc.day) return names[i];
    }
    return nil;
}

/// 公历 / 农历常见节日
static NSString *CACBXFestival(NSDate *date) {
    NSDateComponents *dc = [[NSCalendar currentCalendar]
        components:(NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:date];
    NSString *gf = nil;
    if (dc.month == 1 && dc.day == 1) gf = @"元旦";
    else if (dc.month == 5 && dc.day == 1) gf = @"劳动节";
    else if (dc.month == 10 && dc.day == 1) gf = @"国庆节";
    NSCalendar *cn = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierChinese];
    NSDateComponents *lc = [cn components:(NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:date];
    NSString *lf = nil;
    if (lc.month == 1 && lc.day == 1) lf = @"春节";
    else if (lc.month == 1 && lc.day == 15) lf = @"元宵节";
    else if (lc.month == 5 && lc.day == 5) lf = @"端午节";
    else if (lc.month == 7 && lc.day == 7) lf = @"七夕节";
    else if (lc.month == 8 && lc.day == 15) lf = @"中秋节";
    else if (lc.month == 9 && lc.day == 9) lf = @"重阳节";
    else if (lc.month == 12 && lc.day == 8) lf = @"腊八节";
    if (lc.month == 12) {
        NSRange r = [cn rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:date];
        if (lc.day == (NSInteger)r.length) lf = @"除夕";
    }
    if (gf && lf) return [NSString stringWithFormat:@"%@ · %@", gf, lf];
    return gf ?: lf;
}

@interface CACBXCalendarView : UIView <WKNavigationDelegate>
@property (nonatomic, strong) NSDate *shownMonth;
@property (nonatomic, strong) NSDate *selectedDate;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIView *grid;
@property (nonatomic, strong) UILabel *infoTitle;
@property (nonatomic, strong) UILabel *infoSub;
@property (nonatomic, strong) UILabel *infoSub2;
+ (void)present;
+ (void)dismiss;
@end

@implementation CACBXCalendarView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _shownMonth = [NSDate date];
        _selectedDate = [NSDate date];
        [self buildShell];
        [self renderGrid];
        [self updateInfo];
    }
    return self;
}

- (void)buildShell {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake((w - 320) / 2, (h - 500) / 2, 320, 500)];
    card.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.96];
    card.layer.cornerRadius = 20;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    card.clipsToBounds = YES;
    [self addSubview:card];

    _titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 14, 196, 30)];
    _titleLabel.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
    _titleLabel.textColor = [UIColor whiteColor];
    [card addSubview:_titleLabel];

    UIButton *prev = [UIButton buttonWithType:UIButtonTypeSystem];
    prev.frame = CGRectMake(224, 14, 28, 30);
    [prev setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    prev.tintColor = [UIColor whiteColor];
    [prev addTarget:self action:@selector(prevMonth) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:prev];

    UIButton *next = [UIButton buttonWithType:UIButtonTypeSystem];
    next.frame = CGRectMake(252, 14, 28, 30);
    [next setImage:[UIImage systemImageNamed:@"chevron.right"] forState:UIControlStateNormal];
    next.tintColor = [UIColor whiteColor];
    [next addTarget:self action:@selector(nextMonth) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:next];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(282, 14, 28, 30);
    [close setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    close.tintColor = [UIColor colorWithWhite:1.0 alpha:0.6];
    [close addTarget:self action:@selector(closeCal) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:close];

    _grid = [[UIView alloc] initWithFrame:CGRectMake(12, 52, 296, 256)];
    [card addSubview:_grid];

    UIView *info = [[UIView alloc] initWithFrame:CGRectMake(14, 314, 292, 100)];
    info.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    info.layer.cornerRadius = 14;
    info.layer.cornerCurve = kCACornerCurveContinuous;
    [card addSubview:info];

    _infoTitle = [[UILabel alloc] initWithFrame:CGRectMake(12, 10, 268, 22)];
    _infoTitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _infoTitle.textColor = [UIColor whiteColor];
    [info addSubview:_infoTitle];

    _infoSub = [[UILabel alloc] initWithFrame:CGRectMake(12, 34, 268, 18)];
    _infoSub.font = [UIFont systemFontOfSize:12.5];
    _infoSub.textColor = [UIColor colorWithWhite:1.0 alpha:0.78];
    _infoSub.adjustsFontSizeToFitWidth = YES;
    _infoSub.minimumScaleFactor = 0.75;
    [info addSubview:_infoSub];

    _infoSub2 = [[UILabel alloc] initWithFrame:CGRectMake(12, 56, 172, 34)];
    _infoSub2.numberOfLines = 2;
    _infoSub2.font = [UIFont systemFontOfSize:11.5];
    _infoSub2.textColor = [UIColor colorWithWhite:1.0 alpha:0.6];
    [info addSubview:_infoSub2];

    UIButton *more = [UIButton buttonWithType:UIButtonTypeSystem];
    more.frame = CGRectMake(192, 58, 88, 28);
    [more setTitle:@"查看更多 ›" forState:UIControlStateNormal];
    more.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    [more setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    more.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16];
    more.layer.cornerRadius = 14;
    more.layer.cornerCurve = kCACornerCurveContinuous;
    [more addTarget:self action:@selector(moreTapped) forControlEvents:UIControlEventTouchUpInside];
    [info addSubview:more];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(16, 474, 288, 16)];
    hint.text = @"点日期查看当日信息 · 左右箭头切换月份";
    hint.font = [UIFont systemFontOfSize:10.5];
    hint.textColor = [UIColor colorWithWhite:1.0 alpha:0.4];
    hint.textAlignment = NSTextAlignmentCenter;
    [card addSubview:hint];

    // 0.9.385：网页版完整万年历入口（黄历宜忌 / 农历 / 节气 / 吉神凶煞 等完整功能）
    UIButton *web = [UIButton buttonWithType:UIButtonTypeSystem];
    web.frame = CGRectMake(16, 422, 288, 42);
    [web setTitle:@"🌐 网页版完整万年历（黄历宜忌）›" forState:UIControlStateNormal];
    web.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [web setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    web.backgroundColor = [UIColor systemRedColor];
    web.layer.cornerRadius = 12;
    web.layer.cornerCurve = kCACornerCurveContinuous;
    [web addTarget:self action:@selector(openWebCalendar) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:web];
}

- (void)renderGrid {
    for (UIView *v in [_grid.subviews copy]) [v removeFromSuperview];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *comp = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth) fromDate:_shownMonth];
    NSDate *first = [cal dateFromComponents:({ NSDateComponents *f = [NSDateComponents new]; f.year = comp.year; f.month = comp.month; f.day = 1; f; })];
    NSInteger weekday = [cal component:NSCalendarUnitWeekday fromDate:first];
    NSRange days = [cal rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:first];
    NSInteger startIdx = weekday - 1;

    NSArray *weekNames = @[@"日",@"一",@"二",@"三",@"四",@"五",@"六"];
    CGFloat cw = 296.0 / 7.0;
    for (NSInteger i = 0; i < 7; i++) {
        UILabel *wl = [[UILabel alloc] initWithFrame:CGRectMake(i*cw, 0, cw, 20)];
        wl.text = weekNames[i];
        wl.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
        wl.textColor = (i == 0 || i == 6) ? [UIColor systemRedColor] : [UIColor colorWithWhite:1.0 alpha:0.55];
        wl.textAlignment = NSTextAlignmentCenter;
        [_grid addSubview:wl];
    }

    NSDate *today = [NSDate date];
    NSDateComponents *tdc = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:today];
    NSDateComponents *sdc = _selectedDate
        ? [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:_selectedDate] : nil;
    for (NSInteger d = 1; d <= (NSInteger)days.length; d++) {
        NSInteger idx = startIdx + d - 1;
        NSInteger row = idx / 7, col = idx % 7;
        CGFloat x = col * cw, y = 24.0 + row * 38.0;
        NSDateComponents *dc = [NSDateComponents new];
        dc.year = comp.year; dc.month = comp.month; dc.day = d;
        NSDate *date = [cal dateFromComponents:dc];
        BOOL isToday = (dc.year == tdc.year && dc.month == tdc.month && dc.day == tdc.day);
        BOOL isSel = (sdc && dc.year == sdc.year && dc.month == sdc.month && dc.day == sdc.day);

        UIButton *cell = [UIButton buttonWithType:UIButtonTypeCustom];
        cell.frame = CGRectMake(x + 2, y, cw - 4, 35);
        cell.tag = d;
        cell.backgroundColor = isToday ? [UIColor systemRedColor]
                            : (isSel ? [UIColor colorWithWhite:1.0 alpha:0.20] : [UIColor clearColor]);
        cell.layer.cornerRadius = 8;
        cell.layer.cornerCurve = kCACornerCurveContinuous;
        if (isSel && !isToday) {
            cell.layer.borderWidth = 1.0;
            cell.layer.borderColor = [UIColor systemRedColor].CGColor;
        }
        [cell addTarget:self action:@selector(dayTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_grid addSubview:cell];

        UILabel *dl = [[UILabel alloc] initWithFrame:CGRectMake(0, 3, cw - 4, 18)];
        dl.text = [NSString stringWithFormat:@"%ld", (long)d];
        dl.font = [UIFont systemFontOfSize:15 weight:(isToday || isSel) ? UIFontWeightBold : UIFontWeightRegular];
        dl.textColor = isToday ? [UIColor whiteColor]
                     : (col == 0 || col == 6) ? [UIColor systemRedColor] : [UIColor whiteColor];
        dl.textAlignment = NSTextAlignmentCenter;
        dl.userInteractionEnabled = NO;
        [cell addSubview:dl];

        UILabel *ll = [[UILabel alloc] initWithFrame:CGRectMake(0, 20, cw - 4, 13)];
        ll.text = CACBXLunarShort(date);
        ll.font = [UIFont systemFontOfSize:9.0];
        ll.textColor = isToday ? [[UIColor whiteColor] colorWithAlphaComponent:0.9]
                     : [UIColor colorWithWhite:1.0 alpha:0.45];
        ll.textAlignment = NSTextAlignmentCenter;
        ll.userInteractionEnabled = NO;
        [cell addSubview:ll];
    }
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"yyyy年 M月";
    f.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    _titleLabel.text = [f stringFromDate:first];
}

- (void)dayTapped:(UIButton *)b {
    NSInteger d = b.tag;
    if (d <= 0) return;
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *mc = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth) fromDate:_shownMonth];
    NSDateComponents *dc = [NSDateComponents new];
    dc.year = mc.year; dc.month = mc.month; dc.day = d;
    NSDate *date = [cal dateFromComponents:dc];
    if (!date) return;
    _selectedDate = date;
    [self renderGrid];
    [self updateInfo];
}

- (void)shiftMonth:(NSInteger)delta {
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *mc = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth) fromDate:_shownMonth];
    NSInteger total = mc.year * 12 + (mc.month - 1) + delta;
    NSDateComponents *nc = [NSDateComponents new];
    nc.year = total / 12;
    nc.month = total % 12 + 1;
    nc.day = 1;
    NSDate *first = [cal dateFromComponents:nc];
    if (!first) return;
    _shownMonth = first;
    NSDate *today = [NSDate date];
    NSDateComponents *tc = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth) fromDate:today];
    _selectedDate = (tc.year == nc.year && tc.month == nc.month) ? today : first;
    [self renderGrid];
    [self updateInfo];
}
- (void)prevMonth { [self shiftMonth:-1]; }
- (void)nextMonth { [self shiftMonth:1]; }

- (void)updateInfo {
    NSDate *d = _selectedDate ?: [NSDate date];
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    f.dateFormat = @"M月d日 EEEE";
    NSDateFormatter *yf = [[NSDateFormatter alloc] init];
    yf.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    yf.dateFormat = @"yyyy年";
    _infoTitle.text = [NSString stringWithFormat:@"%@%@", [yf stringFromDate:d], [f stringFromDate:d]];

    NSString *lunar = CACBXLunarFull(d);
    NSString *gz = CACBXGanZhiYear(d);
    _infoSub.text = [NSString stringWithFormat:@"%@ · %@", lunar, gz];

    NSMutableArray *bits = [NSMutableArray array];
    NSString *fest = CACBXFestival(d);
    if (fest.length) [bits addObject:fest];
    NSString *term = CACBXSolarTerm(d);
    if (term.length) [bits addObject:[NSString stringWithFormat:@"节气·%@", term]];
    NSTimeInterval delta = [d timeIntervalSinceNow];
    if (delta > 0) [bits addObject:[NSString stringWithFormat:@"%ld 天后", (long)llround(delta / 86400.0)]];
    else if (delta < 0) [bits addObject:[NSString stringWithFormat:@"%ld 天前", (long)-llround(delta / 86400.0)]];
    else [bits addObject:@"今天"];
    _infoSub2.text = [bits componentsJoinedByString:@" · "];
}

/// 查看更多：当日完整信息面板
- (void)moreTapped {
    UIView *root = self.superview ?: self;
    UIView *old = [root viewWithTag:7788];
    if (old) { [old removeFromSuperview]; return; }

    NSDate *d = _selectedDate ?: [NSDate date];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *dc = [cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitWeekday) fromDate:d];
    NSArray *weekNames = @[@"周日",@"周一",@"周二",@"周三",@"周四",@"周五",@"周六"];
    NSInteger wd = (dc.weekday >= 1 && dc.weekday <= 7) ? dc.weekday - 1 : 0;
    NSInteger dayOfYear = [cal ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitYear forDate:d];
    NSDateComponents *yc = [cal components:NSCalendarUnitYear fromDate:d];
    NSDateComponents *j1 = [NSDateComponents new]; j1.year = yc.year; j1.month = 1; j1.day = 1;
    NSDate *jan1 = [cal dateFromComponents:j1];
    NSInteger jan1Wd = [cal component:NSCalendarUnitWeekday fromDate:jan1];
    NSInteger weekOfYear = (dayOfYear + jan1Wd - 2) / 7 + 1;
    NSRange monthDays = [cal rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:d];

    NSString *lunar = CACBXLunarFull(d);
    NSString *gz = CACBXGanZhiYear(d);
    NSString *term = CACBXSolarTerm(d);
    NSString *fest = CACBXFestival(d);
    NSTimeInterval delta = [d timeIntervalSinceNow];
    NSString *dist = delta > 0 ? [NSString stringWithFormat:@"%ld 天后", (long)llround(delta / 86400.0)]
                    : delta < 0 ? [NSString stringWithFormat:@"%ld 天前", (long)-llround(delta / 86400.0)]
                    : @"今天";

    NSArray *rows = @[
        @[ @"公历", [NSString stringWithFormat:@"%ld年%ld月%ld日 %@", (long)dc.year, (long)dc.month, (long)dc.day, weekNames[wd]] ],
        @[ @"农历", lunar.length ? lunar : @"—" ],
        @[ @"干支", gz ],
        @[ @"节气", term.length ? term : @"—" ],
        @[ @"节日", fest.length ? fest : @"—" ],
        @[ @"距今天", dist ],
        @[ @"年内", [NSString stringWithFormat:@"第 %ld 天 · 第 %ld 周", (long)dayOfYear, (long)weekOfYear] ],
        @[ @"本月", [NSString stringWithFormat:@"共 %ld 天", (long)monthDays.length] ],
    ];

    CGFloat boxW = 300.0, boxH = 82.0 + rows.count * 30.0 + 56.0;
    UIView *ov = [[UIView alloc] initWithFrame:root.bounds];
    ov.tag = 7788;
    ov.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];
    ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [root addSubview:ov];

    UIView *box = [[UIView alloc] initWithFrame:CGRectMake((ov.bounds.size.width - boxW) / 2,
                                                          (ov.bounds.size.height - boxH) / 2, boxW, boxH)];
    box.backgroundColor = [UIColor colorWithWhite:0.10 alpha:0.98];
    box.layer.cornerRadius = 20;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.borderWidth = 0.5;
    box.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
    [ov addSubview:box];

    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(18, 16, boxW - 36, 24)];
    t.text = @"万年历 · 当日详情";
    t.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    t.textColor = [UIColor whiteColor];
    [box addSubview:t];

    CGFloat yy = 52.0;
    for (NSArray *r in rows) {
        UILabel *k = [[UILabel alloc] initWithFrame:CGRectMake(18, yy, 58, 22)];
        k.text = r[0];
        k.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        k.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];
        [box addSubview:k];
        UILabel *v = [[UILabel alloc] initWithFrame:CGRectMake(80, yy, boxW - 98, 22)];
        v.text = r[1];
        v.font = [UIFont systemFontOfSize:13.5];
        v.textColor = [UIColor whiteColor];
        v.adjustsFontSizeToFitWidth = YES;
        v.minimumScaleFactor = 0.8;
        [box addSubview:v];
        yy += 30.0;
    }

    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    done.frame = CGRectMake(18, boxH - 50, boxW - 36, 36);
    [done setTitle:@"知道了" forState:UIControlStateNormal];
    done.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [done setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    done.backgroundColor = [UIColor systemRedColor];
    done.layer.cornerRadius = 12;
    done.layer.cornerCurve = kCACornerCurveContinuous;
    [done addTarget:self action:@selector(closeMore:) forControlEvents:UIControlEventTouchUpInside];
    [box addSubview:done];

    ov.alpha = 0.0;
    [UIView animateWithDuration:0.16 animations:^{ ov.alpha = 1.0; }];
}

- (void)closeMore:(UIButton *)b {
    UIView *ov = b.superview.superview;
    [UIView animateWithDuration:0.14 animations:^{ ov.alpha = 0.0; }
                     completion:^(BOOL f) { (void)f; [ov removeFromSuperview]; }];
}

- (void)closeCal { [CACBXCalendarView dismiss]; }

#pragma mark - 0.9.388 网页版完整万年历（内置 WKWebView，网址可在设置修改）

static NSString *const kCACBXDefaultCalendarURL = @"https://mobile.51wnl-cq.com/huangli_tab_h5/";

/// 解析设置里的「万年历网址」：
///  - 留空 → 默认 https://mobile.51wnl-cq.com/huangli_tab_h5/
///  - 支持 {date} / {yyyy} / {MM} / {dd} 占位符与 %@（替换为所选日期）
///  - 旧版 bmcx 万年历域名仍按 yyyy-MM-dd__wannianrili 路径拼接
static NSString *CACBXCalendarWebURLForDate(NSDate *d) {
    NSDate *date = d ?: [NSDate date];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *dc = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay) fromDate:date];
    NSString *dateStr = [NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)dc.year, (long)dc.month, (long)dc.day];

    NSString *u = CACBXStrPref(@"CACCalendarWebURL");
    if ([u isKindOfClass:[NSString class]]) {
        u = [u stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    } else {
        u = nil;
    }
    if (u.length == 0) u = kCACBXDefaultCalendarURL;
    if (![u hasPrefix:@"http://"] && ![u hasPrefix:@"https://"]) {
        u = [@"https://" stringByAppendingString:u];
    }

    if ([u rangeOfString:@"{date}"].location != NSNotFound) {
        return [u stringByReplacingOccurrencesOfString:@"{date}" withString:dateStr];
    }
    if ([u rangeOfString:@"{yyyy}"].location != NSNotFound ||
        [u rangeOfString:@"{MM}"].location != NSNotFound ||
        [u rangeOfString:@"{dd}"].location != NSNotFound) {
        u = [u stringByReplacingOccurrencesOfString:@"{yyyy}" withString:[NSString stringWithFormat:@"%04ld", (long)dc.year]];
        u = [u stringByReplacingOccurrencesOfString:@"{MM}" withString:[NSString stringWithFormat:@"%02ld", (long)dc.month]];
        u = [u stringByReplacingOccurrencesOfString:@"{dd}" withString:[NSString stringWithFormat:@"%02ld", (long)dc.day]];
        return u;
    }
    if ([u rangeOfString:@"%@"].location != NSNotFound) {
        return [u stringByReplacingOccurrencesOfString:@"%@" withString:dateStr];
    }
    if ([u rangeOfString:@"wannianrili.bmcx.com"].location != NSNotFound) {
        return [NSString stringWithFormat:@"https://wannianrili.bmcx.com/%@__wannianrili/", dateStr];
    }
    return u;
}

- (NSString *)webCalendarURLString {
    return CACBXCalendarWebURLForDate(_selectedDate ?: [NSDate date]);
}

- (void)openWebCalendar {
    UIView *old = [self viewWithTag:7799];
    if (old) { [old removeFromSuperview]; return; }
    NSURL *url = [NSURL URLWithString:[self webCalendarURLString]];
    if (!url) return;

    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    UIView *ov = [[UIView alloc] initWithFrame:self.bounds];
    ov.tag = 7799;
    ov.backgroundColor = [UIColor colorWithWhite:0.06 alpha:1.0];
    ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:ov];

    CGFloat top = self.safeAreaInsets.top;
    if (top < 20.0) top = 44.0;
    CGFloat barH = top + 44.0;
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, barH)];
    bar.backgroundColor = [UIColor colorWithWhite:0.10 alpha:1.0];
    [ov addSubview:bar];
    UIView *line = [[UIView alloc] initWithFrame:CGRectMake(0, barH - 0.5, W, 0.5)];
    line.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    [bar addSubview:line];

    UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem];
    back.frame = CGRectMake(8, top, 70, 44);
    [back setTitle:@"‹ 返回" forState:UIControlStateNormal];
    back.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [back setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [back addTarget:self action:@selector(closeWebCalendar) forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:back];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(78, top, W - 156, 44)];
    title.text = @"完整万年历";
    title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    title.textColor = [UIColor whiteColor];
    title.textAlignment = NSTextAlignmentCenter;
    [bar addSubview:title];

    UIButton *refresh = [UIButton buttonWithType:UIButtonTypeSystem];
    refresh.frame = CGRectMake(W - 134, top, 58, 44);
    [refresh setTitle:@"刷新" forState:UIControlStateNormal];
    refresh.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [refresh setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [refresh addTarget:self action:@selector(refreshWebCalendar) forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:refresh];

    UIButton *safari = [UIButton buttonWithType:UIButtonTypeSystem];
    safari.frame = CGRectMake(W - 72, top, 64, 44);
    [safari setTitle:@"Safari" forState:UIControlStateNormal];
    safari.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [safari setTitleColor:[UIColor systemBlueColor] forState:UIControlStateNormal];
    [safari addTarget:self action:@selector(safariWebCalendar) forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:safari];

    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    cfg.defaultWebpagePreferences.allowsContentJavaScript = YES;
    WKWebView *wv = [[WKWebView alloc] initWithFrame:CGRectMake(0, barH, W, H - barH) configuration:cfg];
    wv.customUserAgent = @"Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Mobile/15E148 Safari/604.1";
    wv.tag = 7801;
    wv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    wv.navigationDelegate = self;
    wv.allowsBackForwardNavigationGestures = YES;
    wv.opaque = NO;
    wv.backgroundColor = [UIColor colorWithWhite:0.06 alpha:1.0];
    wv.scrollView.backgroundColor = [UIColor colorWithWhite:0.06 alpha:1.0];
    [ov addSubview:wv];

    UIActivityIndicatorView *spin = [[UIActivityIndicatorView alloc]
                                     initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spin.tag = 7800;
    spin.color = [UIColor whiteColor];
    spin.center = CGPointMake(W / 2.0, barH + (H - barH) / 2.0);
    spin.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                            UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [spin startAnimating];
    [ov addSubview:spin];

    CACBXLog(@"打开网页万年历 %@", url.absoluteString);
    [wv loadRequest:[NSURLRequest requestWithURL:url]];
}

- (void)closeWebCalendar {
    UIView *ov = [self viewWithTag:7799];
    if (!ov) return;
    [ov removeFromSuperview];
}

- (void)refreshWebCalendar {
    UIView *ov = [self viewWithTag:7799];
    WKWebView *wv = (WKWebView *)[ov viewWithTag:7801];
    if (![wv isKindOfClass:[WKWebView class]]) return;
    UIActivityIndicatorView *spin = (UIActivityIndicatorView *)[ov viewWithTag:7800];
    [spin startAnimating];
    if (wv.URL) [wv reload];
    else [wv loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:[self webCalendarURLString]]]];
}

- (void)safariWebCalendar {
    NSURL *url = [NSURL URLWithString:[self webCalendarURLString]];
    if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    (void)webView; (void)navigation;
    UIView *ov = [self viewWithTag:7799];
    UIActivityIndicatorView *spin = (UIActivityIndicatorView *)[ov viewWithTag:7800];
    [spin stopAnimating];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    (void)webView; (void)navigation; (void)error;
    UIView *ov = [self viewWithTag:7799];
    UIActivityIndicatorView *spin = (UIActivityIndicatorView *)[ov viewWithTag:7800];
    [spin stopAnimating];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    (void)webView; (void)navigation; (void)error;
    UIView *ov = [self viewWithTag:7799];
    UIActivityIndicatorView *spin = (UIActivityIndicatorView *)[ov viewWithTag:7800];
    [spin stopAnimating];
}

+ (void)present {
    UIWindowScene *scene = nil;
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if ([sc isKindOfClass:[UIWindowScene class]] &&
            sc.activationState == UISceneActivationStateForegroundActive) { scene = (UIWindowScene *)sc; break; }
    }
    if (!scene && gCACBXPanelWin) scene = gCACBXPanelWin.windowScene;
    if (!scene) return;
    if (!gCACBXCalWin || gCACBXCalWin.windowScene != scene) {
        gCACBXCalWin = [[UIWindow alloc] initWithWindowScene:scene];
        gCACBXCalWin.windowLevel = kCACBXDetailWindowLevel + 1;
        gCACBXCalWin.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.5];
    }
    gCACBXCalWin.frame = scene.coordinateSpace.bounds;
    for (UIView *v in [gCACBXCalWin.subviews copy]) [v removeFromSuperview];
    CACBXCalendarView *view = [[CACBXCalendarView alloc] initWithFrame:gCACBXCalWin.bounds];
    [gCACBXCalWin addSubview:view];
    gCACBXCalWin.hidden = NO;
    [gCACBXCalWin makeKeyAndVisible];
}
+ (void)dismiss {
    gCACBXCalWin.hidden = YES;
}
@end

/// 0.9.377：面板「＋ 添加纪念日 / 考试」→ 打开设置并 push 纪念日管理页
static void CACBXOpenHolidays(void);

@interface CACBXHolidayPanel : UIView
@property (nonatomic, strong) UIControl *dim;
@property (nonatomic, strong) UIView *card;
@end

static CACBXHolidayPanel *gCACBXPanel = nil;      // 注：类型见下方 @interface 定义
static BOOL               gCACBXPanelOwnWin = NO;

@implementation CACBXHolidayPanel {
    NSMutableSet *_expandedNotes;   // 已点「展开全文」的行号
}

/// 面板自己开一个窗口：气泡浮层在 DIOverlayWindow（level 2001），
/// 挂到普通 key window 上会被气泡压住 → 看起来「点了没反应」。
/// 0.9.378：层级收敛为 2100，仅比气泡高一点点；过高会让桌面图标穿透合成。
+ (UIWindow *)panelWindow {
    UIWindowScene *scene = nil;
    NSInteger best = -1;
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        NSInteger score = 1;
        if (sc.activationState == UISceneActivationStateForegroundActive) score = 4;
        else if (sc.activationState == UISceneActivationStateForegroundInactive) score = 2;
        if (score > best) { best = score; scene = (UIWindowScene *)sc; }
    }
    if (!scene) return nil;

    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.frame = scene.coordinateSpace.bounds;
    w.windowLevel = kCACBXPanelWindowLevel;   // 2100：高于气泡 2001，低于详情 2200
    w.backgroundColor = [UIColor clearColor];
    w.rootViewController = [[UIViewController alloc] init];
    w.rootViewController.view.backgroundColor = [UIColor clearColor];
    w.hidden = NO;
    return w;
}

+ (void)presentInWindow:(UIWindow *)win {
    if (gCACBXPanel && gCACBXPanel.window == nil) gCACBXPanel = nil;
    if (gCACBXPanel) { [gCACBXPanel close]; return; }

    UIWindow *w = [self panelWindow];
    BOOL own = (w != nil);
    if (!w) w = win;
    if (!w) { CACBXLog(@"节日面板：没有可用窗口"); return; }

    gCACBXPanelWin = w;
    gCACBXPanelOwnWin = own;

    CACBXHolidayPanel *p = [[CACBXHolidayPanel alloc] initWithFrame:w.bounds];
    p.backgroundColor = [UIColor clearColor];
    p.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    gCACBXPanel = p;
    [w addSubview:p];
    [w bringSubviewToFront:p];
    p.layer.zPosition = 100000.0;
    [p buildUI];
    CACBXLog(@"节日面板已弹出 list=%lu win=%@ level=%.0f",
             (unsigned long)CACBXHolidaySorted().count,
             NSStringFromClass([w class]), w.windowLevel);

    p.alpha = 0.0;
    p.card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        p.alpha = 1.0;
        p.card.transform = CGAffineTransformIdentity;
    } completion:nil];
}

/// 一行高度：默认只显示 2 行备注，点「展开全文」才显示全部
- (CGFloat)heightForItem:(NSDictionary *)item width:(CGFloat)w
                expanded:(BOOL)expanded foldable:(BOOL *)outFold noteHeight:(CGFloat *)outNoteH {
    NSDictionary *h = item[@"h"];
    NSString *note = [h[@"note"] isKindOfClass:[NSString class]] ? h[@"note"] : nil;
    UIFont *font = [UIFont systemFontOfSize:12.5];
    if (!note.length) {
        if (outFold) *outFold = NO;
        if (outNoteH) *outNoteH = 0;
        return 66.0;
    }
    CGRect full = [note boundingRectWithSize:CGSizeMake(w, CGFLOAT_MAX)
                                     options:(NSStringDrawingUsesLineFragmentOrigin |
                                              NSStringDrawingUsesFontLeading)
                                  attributes:@{ NSFontAttributeName: font }
                                     context:nil];
    CGFloat fullH = ceil(full.size.height);
    CGFloat twoH  = ceil(font.lineHeight * 2.0) + 1.0;
    BOOL fold = fullH > twoH + 1.0;
    CGFloat nh = (expanded || !fold) ? fullH : twoH;
    if (outFold) *outFold = fold;
    if (outNoteH) *outNoteH = nh;
    return 66.0 + nh + (fold ? 26.0 : 6.0);
}

- (void)buildUI {
    CGSize sz = self.bounds.size;
    NSArray *list = CACBXHolidaySorted();
    NSInteger n = (NSInteger)list.count;

    // 主题 / 透明度：取「最近的一条」的设置，没有就用全局默认
    NSInteger theme = CACBXPopupThemeForEntry(n > 0 ? list[0][@"h"] : nil);
    CGFloat   alpha = CACBXFloatPref(@"CACBubblePanelOpacity", 0.92);
    if (n > 0) {
        NSDictionary *h0 = list[0][@"h"];
        if (h0[@"popupTheme"]) theme = [h0[@"popupTheme"] integerValue];
        if (h0[@"opacity"]) alpha = [h0[@"opacity"] floatValue];
    }
    if (theme < 0 || theme > 7) theme = 0;
    if (alpha < 0.35) alpha = 0.35;
    if (alpha > 1.0)  alpha = 1.0;

    CACBXPanelStyle ps = CACBXPanelStyleFor(theme);
    CGFloat cardW = MIN(320.0, sz.width - 40.0);
    CGFloat noteW = cardW - 62.0 - 20.0;

    UIControl *dim = [[UIControl alloc] initWithFrame:self.bounds];
    dim.backgroundColor = ps.dim ?: [UIColor colorWithWhite:0.0 alpha:0.45];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [dim addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:dim];
    self.dim = dim;

    NSMutableArray *rowHs = [NSMutableArray array];
    NSMutableArray *rowNoteHeights = [NSMutableArray array];
   NSMutableArray *rowNoteFs = [NSMutableArray array];
    CGFloat bodyH = 0;
    for (NSInteger i = 0; i < (NSInteger)list.count; i++) {
        BOOL exp = [_expandedNotes containsObject:@(i)];
        BOOL fold = NO; CGFloat noteH = 0;
        CGFloat rh = [self heightForItem:list[i] width:noteW expanded:exp
                               foldable:&fold noteHeight:&noteH];
        [rowHs addObject:@(rh)];
        [rowNoteHeights addObject:@(noteH)];
        [rowNoteFs addObject:@(fold)];
        bodyH += rh;
    }
    if (n == 0) bodyH = 88.0;

    CGFloat cardH = 58.0 + bodyH + 14.0;
    CGFloat maxH = sz.height - 120.0;
    BOOL scroll = (cardH > maxH);
    if (scroll) cardH = maxH;

    UIView *card = nil;
    if (ps.blur) {
        UIVisualEffectView *v = [[UIVisualEffectView alloc]
                                 initWithEffect:[UIBlurEffect effectWithStyle:ps.blurStyle]];
        card = v;
    } else {
        card = [[UIView alloc] init];
        card.backgroundColor = [(ps.bg ?: [UIColor blackColor]) colorWithAlphaComponent:alpha];
    }
    card.frame = CGRectMake((sz.width - cardW) / 2.0, (sz.height - cardH) / 2.0, cardW, cardH);
    card.layer.cornerRadius = ps.radius;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    if (ps.border && ps.borderWidth > 0) {
        card.layer.borderWidth = ps.borderWidth;
        card.layer.borderColor = ps.border.CGColor;
    }
    [self addSubview:card];
    self.card = card;

    UIView *host = [card isKindOfClass:[UIVisualEffectView class]]
                 ? ((UIVisualEffectView *)card).contentView : card;
    CACBXDecorateCardBackground(host, ps);

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(18, 18, cardW - 100, 24)];
    title.text = @"纪念日 / 考试";
    title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    title.textColor = ps.text ?: [UIColor whiteColor];
    [host addSubview:title];

    // 0.9.377：「＋」直达纪念日/考试管理页，形成「面板 → 添加 → 回面板」闭环
    UIButton *plus = [UIButton buttonWithType:UIButtonTypeSystem];
    plus.frame = CGRectMake(cardW - 80, 12, 32, 32);
    [plus setImage:[UIImage systemImageNamed:@"plus.circle.fill"] forState:UIControlStateNormal];
    plus.tintColor = ps.text ?: [UIColor whiteColor];
    plus.accessibilityIdentifier = @"holidayAdd";
    plus.exclusiveTouch = YES;
    [plus addTarget:self action:@selector(addHolidayTapped) forControlEvents:UIControlEventTouchUpInside];
    [host addSubview:plus];

    UIButton *x = [UIButton buttonWithType:UIButtonTypeSystem];
    x.frame = CGRectMake(cardW - 44, 12, 32, 32);
    [x setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    x.tintColor = ps.sub ?: [UIColor colorWithWhite:1.0 alpha:0.55];
    [x addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [host addSubview:x];

    UIView *body = nil;
    if (scroll) {
        UIScrollView *sv = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 50, cardW, cardH - 58)];
        sv.showsVerticalScrollIndicator = YES;
        sv.alwaysBounceVertical = YES;
        [host addSubview:sv];
        body = sv;
    } else {
        body = [[UIView alloc] initWithFrame:CGRectMake(0, 50, cardW, bodyH + 8)];
        [host addSubview:body];
    }

    if (n == 0) {
        UILabel *empty = [[UILabel alloc] initWithFrame:CGRectMake(18, 8, cardW - 36, 70)];
        empty.numberOfLines = 0;
        empty.textAlignment = NSTextAlignmentCenter;
        empty.font = [UIFont systemFontOfSize:13];
        empty.textColor = ps.weak ?: [UIColor colorWithWhite:1.0 alpha:0.6];
        empty.text = @"还没有纪念日 / 考试\n点右上角「＋」添加，或在胶囊设置里管理";
        [body addSubview:empty];
        return;
    }

    CGFloat y = 0;
    for (NSInteger i = 0; i < n; i++) {
        NSDictionary *item = list[i];
        NSDictionary *h = item[@"h"];
        NSInteger days = [item[@"days"] integerValue];
        CGFloat rowH = [rowHs[i] doubleValue];
        BOOL today = (days == 0);
        BOOL past  = (days < 0);

        UIView *row = [[UIView alloc] initWithFrame:CGRectMake(0, y, cardW, rowH)];
        row.userInteractionEnabled = YES;
        row.tag = i;
        // ★ 0.9.377：默认 cancelsTouchesInView=YES 会吃掉「展开全文」按钮的点击 → 点不到。
        //   关掉它，让按钮先收到 TouchUpInside；rowTapped 里再按坐标避开按钮区。
        UITapGestureRecognizer *rowTap = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                                action:@selector(rowTapped:)];
        rowTap.cancelsTouchesInView = NO;
        rowTap.delegate = (id<UIGestureRecognizerDelegate>)self;
        [row addGestureRecognizer:rowTap];
        [body addSubview:row];

        NSString *sym = nil; UIColor *tint = nil;
        CACBXCategory(h, h[@"name"], &sym, &tint);   // 多彩分类图标

        UIView *circle = [[UIView alloc] initWithFrame:CGRectMake(16, 14, 36, 36)];
        circle.backgroundColor = [tint colorWithAlphaComponent:0.20];
        circle.layer.cornerRadius = 18.0;
        circle.layer.cornerCurve = kCACornerCurveContinuous;
        [row addSubview:circle];

        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:sym]];
        iv.frame = CGRectMake(10, 10, 16, 16);
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.tintColor = tint;
        [circle addSubview:iv];

        // 彩带标签
        NSString *tag = CACBXTagOf(h);
        UIColor *tagColor = CACBXTagColor(tag);
        UIImage *rib = CACBXRibbonImage(tag, tagColor);
        UIImageView *ribView = [[UIImageView alloc] initWithImage:rib];
        ribView.frame = CGRectMake(62, 14, rib.size.width, rib.size.height);
        [row addSubview:ribView];

        BOOL rowAlarm = CACBXAlarmOn(h);
        CGFloat nameRightPad = 78.0 + (rowAlarm ? 24.0 : 0.0);
        UILabel *name = [[UILabel alloc] initWithFrame:CGRectMake(62 + rib.size.width + 6.0, 12,
                                                                  cardW - (62 + rib.size.width + 6.0) - nameRightPad, 18)];
        name.text = h[@"name"];
        name.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        name.textColor = today ? [UIColor systemRedColor] : (ps.text ?: [UIColor whiteColor]);
        name.lineBreakMode = NSLineBreakByTruncatingTail;
        [row addSubview:name];
        if (rowAlarm) {
            UIImageView *bellIV = [[UIImageView alloc]
                initWithImage:[UIImage systemImageNamed:@"bell.fill"]];
            bellIV.frame = CGRectMake(cardW - nameRightPad + 2.0, 14, 16, 16);
            bellIV.contentMode = UIViewContentModeScaleAspectFit;
            bellIV.tintColor = [UIColor systemYellowColor];
            [row addSubview:bellIV];
        }

        // 日期 + 类型
        NSDate *dt = item[@"date"];
        NSString *dateStr = [CACBXShowFmt() stringFromDate:dt];
        NSString *type = [h[@"type"] isKindOfClass:[NSString class]] ? h[@"type"] : @"";
        NSString *sub = dateStr;
        if ([type isEqualToString:@"考试"] && [h[@"rangeEnd"] isKindOfClass:[NSString class]]) {
            NSDate *ed = [CACBXDayFmt() dateFromString:h[@"rangeEnd"]];
            if (ed) sub = [NSString stringWithFormat:@"%@ - %@", dateStr, [CACBXShowFmt() stringFromDate:ed]];
        }
        if ([h[@"yearly"] boolValue] && ![type isEqualToString:@"考试"]) {
            sub = [sub stringByAppendingString:@" · 每年"];
        }
        UILabel *detail = [[UILabel alloc] initWithFrame:CGRectMake(62, 33, cardW - 62 - 78, 16)];
        detail.text = sub;
        detail.font = [UIFont systemFontOfSize:11.5];
        detail.textColor = ps.sub ?: [UIColor colorWithWhite:1.0 alpha:0.55];
        detail.lineBreakMode = NSLineBreakByTruncatingTail;
        [row addSubview:detail];

        // 备注：默认折叠到 2 行，点「展开全文」看全部（不触发进入子卡片）
        NSString *note = [h[@"note"] isKindOfClass:[NSString class]] ? h[@"note"] : nil;
        if (note.length) {
            BOOL fold = i < (NSInteger)rowNoteFs.count ? [rowNoteFs[i] boolValue] : NO;
            BOOL exp  = [_expandedNotes containsObject:@(i)];
            CGFloat noteH = i < (NSInteger)rowNoteHeights.count
                          ? [rowNoteHeights[i] doubleValue] : (rowH - 58.0);
            UILabel *noteLab = [[UILabel alloc] initWithFrame:CGRectMake(62, 52, noteW, noteH)];
            noteLab.numberOfLines = exp || !fold ? 0 : 2;
            noteLab.text = note;
            noteLab.font = [UIFont systemFontOfSize:12.5];
            noteLab.textColor = ps.sub ?: [UIColor colorWithWhite:1.0 alpha:0.72];
            [row addSubview:noteLab];

            if (fold) {
                UIButton *more = [UIButton buttonWithType:UIButtonTypeSystem];
                more.frame = CGRectMake(62, 52 + noteH + 1.0, 92.0, 20.0);
                more.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
                [more setTitle:(exp ? @"收起 ▴" : @"展开全文 ▾") forState:UIControlStateNormal];
                more.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
                [more setTitleColor:(ps.text ?: [UIColor whiteColor]) forState:UIControlStateNormal];
                more.tag = i;
                more.accessibilityIdentifier = @"noteToggle";   // rowTapped 据此避让
                more.exclusiveTouch = YES;
                [more addTarget:self action:@selector(toggleNote:) forControlEvents:UIControlEventTouchUpInside];
                [row addSubview:more];
            }
        }

        // 天数
        UILabel *num = [[UILabel alloc] initWithFrame:CGRectMake(cardW - 86, 14, 70, 24)];
        num.textAlignment = NSTextAlignmentRight;
        num.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
        num.textColor = today ? [UIColor systemRedColor]
                             : (past ? (ps.sub ?: [UIColor colorWithWhite:1.0 alpha:0.55]) : tagColor);
        num.text = today ? @"今天" : [NSString stringWithFormat:@"%ld", (long)(past ? -days : days)];
        [row addSubview:num];

        if (!today) {
            UILabel *unit = [[UILabel alloc] initWithFrame:CGRectMake(cardW - 86, 36, 70, 14)];
            unit.textAlignment = NSTextAlignmentRight;
            unit.font = [UIFont systemFontOfSize:10.5];
            unit.textColor = ps.weak ?: [UIColor colorWithWhite:1.0 alpha:0.45];
            unit.text = past ? @"天前" : @"天后";
            [row addSubview:unit];
        }

        if (i < n - 1) {
            UIView *line = [[UIView alloc] initWithFrame:CGRectMake(62, rowH - 0.5, cardW - 78, 0.5)];
            line.backgroundColor = ps.sep ?: [UIColor colorWithWhite:1.0 alpha:0.10];
            [row addSubview:line];
        }

        y += rowH;
    }

    if (scroll) {
        ((UIScrollView *)body).contentSize = CGSizeMake(cardW, bodyH + 8);
    }
}

/// 「＋」：先收面板，再打开设置页里的纪念日/考试管理（避免面板挡住 Preferences）
- (void)addHolidayTapped {
    [self close];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.22 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        CACBXOpenHolidays();
    });
}

- (void)toggleNote:(UIButton *)sender {
    if (!_expandedNotes) _expandedNotes = [NSMutableSet set];
    NSNumber *key = @(sender.tag);
    if ([_expandedNotes containsObject:key]) [_expandedNotes removeObject:key];
    else [_expandedNotes addObject:key];
    // 就地重建面板：行数变了，整张卡片高度要跟着变
    for (UIView *v in [self.subviews copy]) [v removeFromSuperview];
    [self buildUI];
}

/// 手势代理：点在「展开全文」按钮上时不让 rowTap 触发（双保险，配合 cancelsTouchesInView=NO）
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    UIView *v = touch.view;
    while (v) {
        if ([v isKindOfClass:[UIButton class]] &&
            [[v accessibilityIdentifier] isEqualToString:@"noteToggle"]) return NO;
        v = v.superview;
    }
    return YES;
}

/// 点某一条 → 单条大卡片（子卡片，本条记录详情）
- (void)rowTapped:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    NSArray *list = CACBXHolidaySorted();
    NSInteger i = g.view.tag;
    if (i < 0 || i >= (NSInteger)list.count) return;

    // 兜底：若落点在「展开全文」按钮矩形内，交给按钮，不进详情
    CGPoint p = [g locationInView:g.view];
    for (UIView *sub in g.view.subviews) {
        if ([sub isKindOfClass:[UIButton class]] &&
            [[sub accessibilityIdentifier] isEqualToString:@"noteToggle"] &&
            CGRectContainsPoint(CGRectInset(sub.frame, -4, -6), p)) return;
    }

    [CACBXHolidayDetail presentEntry:list[i] inWindow:self.window ?: gCACBXPanelWin];
}

- (void)close {
    CACBXHolidayPanel *me = self;
    gCACBXPanel = nil;
    // 面板关闭时若详情还开着，一起收掉详情窗口（避免残留透明窗口挡桌面）
    [CACBXHolidayDetail dismissAnimated:NO];
    [UIView animateWithDuration:0.16 animations:^{
        me.alpha = 0.0;
        me.card.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(BOOL finished) {
        (void)finished;
        [me removeFromSuperview];
        if (gCACBXPanelOwnWin && gCACBXPanelWin) {
            gCACBXPanelWin.hidden = YES;
            gCACBXPanelWin.userInteractionEnabled = NO;
            gCACBXPanelWin = nil;
        }
        gCACBXPanelOwnWin = NO;
    }];
}

@end

/// 沿气泡轮廓流动的七色渐变描边。
///
/// 做法：一个**正方形**的 conic 渐变层，套一层 CAShapeLayer 当 mask
/// （mask 的 path 就是气泡轮廓的描边线）。旋转渐变层 → 颜色沿轮廓流动。
/// 两个关键点：
///   · mask 挂在 self.layer 上、渐变层是**子层** —— 这样转的是渐变，轮廓不动；
///   · 渐变层必须比气泡对角线还大，否则转到 45° 时四角会露出空白，边框断成几截。
@interface CACBXRainbowView : UIView
@property (nonatomic, strong) CAGradientLayer *grad;
@property (nonatomic, strong) CAShapeLayer  *ring;
@property (nonatomic, assign) CGFloat lineWidth;
@property (nonatomic, assign) CGFloat speed;        // 转一圈几秒
@property (nonatomic, assign) NSInteger mode;       // 0=全局流动 1=一段流动 2=虚线框 3=虚线段
@property (nonatomic, assign) BOOL reverse;         // 反向流动
@property (nonatomic, assign) CGFloat arrowX;       // 箭头中心 x（来自 DIBubbleView.arrowX，不是居中！）
@end

@implementation CACBXRainbowView {
    CGFloat _appliedSpeed;
    NSInteger _appliedMode;
    BOOL _appliedReverse;
    CGFloat _perimeter;                             // 轮廓周长（一段流动的虚线间隔）
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        _lineWidth = 2.5;
        _speed     = 3.0;

        _grad = [CAGradientLayer layer];
        if (@available(iOS 12.0, *)) _grad.type = kCAGradientLayerConic;
        _grad.startPoint = CGPointMake(0.5, 0.5);
        _grad.endPoint   = CGPointMake(0.5, 0.0);

        NSArray *hex = @[@"FF3B30", @"FF9500", @"FFCC00", @"34C759",
                         @"00C7BE", @"007AFF", @"AF52DE", @"FF3B30"];
        NSMutableArray *cs = [NSMutableArray array];
        for (NSString *hx in hex) {
            unsigned int v = 0;
            [[NSScanner scannerWithString:hx] scanHexInt:&v];
            [cs addObject:(id)[UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                                              green:((v >> 8)  & 0xFF) / 255.0
                                               blue:( v        & 0xFF) / 255.0
                                              alpha:1.0].CGColor];
        }
        _grad.colors = cs;
        [self.layer addSublayer:_grad];

        _ring = [CAShapeLayer layer];
        _ring.fillColor   = [UIColor clearColor].CGColor;
        _ring.strokeColor = [UIColor whiteColor].CGColor;
        _ring.lineWidth   = _lineWidth;
        _ring.lineCap     = kCALineCapRound;
        _ring.lineJoin    = kCALineJoinRound;
        self.layer.mask   = _ring;
    }
    return self;
}

/// 路径总长：直线精确，曲线按 24 段折线采样（误差 < 0.3%）。
/// ★ 必须用真实路径长度当虚线周期，否则「一段流动」相位回绕时会跳一下。
typedef struct {
    CGPoint prev;
    CGPoint start;
    CGFloat len;
    BOOL    has;
} CACBXPathLenCtx;

static void CACBXPathLenApplier(void *info, const CGPathElement *el) {
    CACBXPathLenCtx *c = (CACBXPathLenCtx *)info;
    CGPoint p0 = c->prev;
    CGPoint p1 = CGPointZero, p2 = CGPointZero, p3 = CGPointZero;
    NSInteger kind = 0;   // 1=直线 2=二次 3=三次 0=移动/闭合

    switch (el->type) {
        case kCGPathElementMoveToPoint:
            c->prev = c->start = el->points[0];
            c->has  = YES;
            return;
        case kCGPathElementCloseSubpath:
            p0 = c->prev; p3 = c->start; kind = 1;
            break;
        case kCGPathElementAddLineToPoint:
            p3 = el->points[0]; kind = 1;
            break;
        case kCGPathElementAddQuadCurveToPoint:
            p1 = el->points[0]; p3 = el->points[1]; kind = 2;
            break;
        case kCGPathElementAddCurveToPoint:
            p1 = el->points[0]; p2 = el->points[1]; p3 = el->points[2]; kind = 3;
            break;
        default:
            return;
    }

    if (!c->has) { c->prev = p3; return; }

    const NSInteger N = 24;
    CGPoint last = p0;
    for (NSInteger i = 1; i <= N; i++) {
        CGFloat t = (CGFloat)i / (CGFloat)N, u = 1.0 - t;
        CGPoint q;
        if (kind == 1) {
            q = CGPointMake(u * p0.x + t * p3.x, u * p0.y + t * p3.y);
        } else if (kind == 2) {
            q.x = u * u * p0.x + 2.0 * u * t * p1.x + t * t * p3.x;
            q.y = u * u * p0.y + 2.0 * u * t * p1.y + t * t * p3.y;
        } else {
            q.x = u*u*u*p0.x + 3.0*u*u*t*p1.x + 3.0*u*t*t*p2.x + t*t*t*p3.x;
            q.y = u*u*u*p0.y + 3.0*u*u*t*p1.y + 3.0*u*t*t*p2.y + t*t*t*p3.y;
        }
        c->len += hypot(q.x - last.x, q.y - last.y);
        last = q;
    }
    c->prev = p3;
}

static CGFloat CACBXPathLength(CGPathRef path) {
    if (!path) return 0.0;
    CACBXPathLenCtx ctx = { .prev = CGPointZero, .start = CGPointZero, .len = 0.0, .has = NO };
    CGPathApply(path, &ctx, CACBXPathLenApplier);
    return ctx.len;
}

/// 重算轮廓 + 渐变尺寸（气泡尺寸一变就得调）
///
/// ★ 0.9.365：几何完全对齐 DIBubbleView 的真实蒙版，不再拍脑袋估值：
///   · 卡片主体从 y=9 开始（上面 9pt 是箭头区），圆角 14（continuous）；
///   · 箭头在 arrowX 处（跟着时间文字走，实测 84，**不是居中**），半宽 6、底边 y≈10；
///   · 旧代码把箭头画在正中间、圆角取 22 —— 这就是「顶部几何外围不对」。
- (void)refreshGeometry {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (w < 20 || h < 20) return;

    CGFloat lw      = self.lineWidth;
    CGFloat inset   = lw / 2.0 + 0.5;
    CGFloat bodyTop = 9.0;                 // kDIArrowHeight / cardMask.origin.y
    CGFloat rr      = 14.0 - inset;        // kDIBubbleCardRadius
    if (rr < 2.0) rr = 2.0;

    CGFloat minX = inset, maxX = w - inset;
    CGFloat minY = bodyTop + inset, maxY = h - inset;
    if (maxY - minY < 8.0) return;

    // 箭头中心：跟真实值走，并夹在圆角之外，避免路径自交
    CGFloat cx = self.arrowX;
    if (!(cx > 1.0)) cx = w / 2.0;
    CGFloat aw = 6.0;                      // kDIArrowHalfWidth
    CGFloat lo = minX + rr + aw + 2.0;
    CGFloat hi = maxX - rr - aw - 2.0;
    if (lo > hi) cx = (minX + maxX) / 2.0;
    else         cx = MIN(MAX(cx, lo), hi);

    _ring.frame = self.bounds;

    // ---- 虚线框（静态）：只框「卡片主体」，和 cardMask 严丝合缝
    if (_mode == 2) {
        UIBezierPath *bp =
            [UIBezierPath bezierPathWithRoundedRect:CGRectMake(inset, bodyTop + inset,
                                                               w - 2 * inset,
                                                               h - bodyTop - 2 * inset)
                                       cornerRadius:rr];
        _ring.path  = bp.CGPath;
        _perimeter  = CACBXPathLength(_ring.path);
        if (_perimeter < 40.0) _perimeter = 40.0;
        CGFloat dg = sqrt(w * w + h * h) + 6.0;
        _grad.frame = CGRectMake((w - dg) / 2.0, (h - dg) / 2.0, dg, dg);
        return;
    }

    // ---- 流动描边：轮廓 = 卡片主体 + 顶部真实位置的箭头
    //   起点放在【底边中点】：虚线相位在起点回绕，底部接缝最不显眼，顶部永远连贯。
    CGFloat tipY = inset + 0.4;
    CGMutablePathRef p = CGPathCreateMutable();
    CGPathMoveToPoint(p, NULL, cx, maxY);
    CGPathAddLineToPoint(p, NULL, maxX - rr, maxY);
    CGPathAddArcToPoint(p, NULL, maxX, maxY, maxX, maxY - rr, rr);
    CGPathAddLineToPoint(p, NULL, maxX, minY + rr);
    CGPathAddArcToPoint(p, NULL, maxX, minY, maxX - rr, minY, rr);
    CGPathAddLineToPoint(p, NULL, cx + aw, minY);          // 顶边 → 箭头右底
    CGPathAddLineToPoint(p, NULL, cx + 0.7, tipY);         // 箭头右斜边
    CGPathAddQuadCurveToPoint(p, NULL, cx, tipY - 1.1, cx - 0.7, tipY);  // 圆润箭尖
    CGPathAddLineToPoint(p, NULL, cx - aw, minY);          // 箭头左斜边
    CGPathAddLineToPoint(p, NULL, minX + rr, minY);        // 顶边 → 左上圆角
    CGPathAddArcToPoint(p, NULL, minX, minY, minX, minY + rr, rr);
    CGPathAddLineToPoint(p, NULL, minX, maxY - rr);
    CGPathAddArcToPoint(p, NULL, minX, maxY, minX + rr, maxY, rr);
    CGPathAddLineToPoint(p, NULL, cx, maxY);
    CGPathCloseSubpath(p);

    _ring.path = p;
    _perimeter = CACBXPathLength(p);
    CGPathRelease(p);
    if (_perimeter < 40.0) _perimeter = 40.0;

    CGFloat diag = sqrt(w * w + h * h) + 6.0;
    _grad.frame = CGRectMake((w - diag) / 2.0, (h - diag) / 2.0, diag, diag);
}

- (void)startSpinning {
    if (_speed < 0.4) _speed = 0.4;
    // 参数没变就别重启动画（每帧 remove/add 会让边框颜色"跳"一下）
    BOOL running = ([_grad animationForKey:@"spin"] || [_ring animationForKey:@"flow"]);
    if (running && fabs(_appliedSpeed - _speed) < 0.01 &&
        _appliedMode == _mode && _appliedReverse == _reverse) return;
    _appliedSpeed   = _speed;
    _appliedMode    = _mode;
    _appliedReverse = _reverse;

    [_grad removeAnimationForKey:@"spin"];
    [_ring removeAnimationForKey:@"flow"];

    if (_mode == 2) {
        // 虚线框：静态虚线段，颜色仍来自底层 conic 渐变（所以是七彩虚线）
        _ring.lineDashPattern = @[@7.0, @5.0];
        return;
    }

    // ★ 0.9.365：「虚线段」= 多段短虚线整体流动（和「一段流动」的长光带区分开）
    if (_mode == 3) {
        CGFloat per = _perimeter > 20.0 ? _perimeter : 20.0;
        CGFloat seg = 6.0, gap = 6.0;             // 每段 6pt，间隔 6pt
        _ring.lineDashPattern = @[@(seg), @(gap)];
        // 相位必须走「整数个图案周期」才能无缝回绕；按比例换算时长，速度看着一致
        CGFloat pattern = seg + gap;
        NSInteger k = (NSInteger)floor(per / pattern);
        if (k < 1) k = 1;
        CGFloat by  = k * pattern;
        CGFloat dur = _speed * (by / per);
        if (dur < 0.3) dur = 0.3;
        CABasicAnimation *f = [CABasicAnimation animationWithKeyPath:@"lineDashPhase"];
        f.fromValue = @(0.0);
        f.byValue   = @((_reverse ? 1.0 : -1.0) * by);
        f.duration  = dur;
        f.repeatCount = HUGE_VALF;
        f.removedOnCompletion = NO;
        [_ring addAnimation:f forKey:@"flow"];
        return;
    }

    if (_mode == 1) {
        // ★ 0.9.350「一段流动」：渐变**不转**，用虚线把轮廓只露出一段，
        //   让 lineDashPhase 匀速推进 = 一段光沿边框跑。之前没读这个开关，
        //   所以选了「一段」仍然是整圈渐变在转（全局流动）。
        CGFloat per = _perimeter > 10.0 ? _perimeter : 10.0;
        CGFloat seg = per * 0.30;                 // 一段约占三成周长
        // ★ 0.9.362：周期必须**正好等于周长**（seg + gap = per），
        //   这样整圈永远只有一段、且匀速无缝循环；旧写法 gap 也取了整周长，
        //   周期变成 1.3 倍 → 相位回绕时顶部会跳一下 / 断一下。
        _ring.lineDashPattern = @[@(seg), @(MAX(1.0, per - seg))];
        CABasicAnimation *f = [CABasicAnimation animationWithKeyPath:@"lineDashPhase"];
        f.fromValue = @(0.0);
        f.byValue   = @((_reverse ? 1.0 : -1.0) * per);
        f.duration  = _speed;
        f.repeatCount = HUGE_VALF;
        f.removedOnCompletion = NO;
        [_ring addAnimation:f forKey:@"flow"];
    } else {
        // 全局流动：整圈 conic 渐变绕中心旋转（反向 = 逆时针）
        _ring.lineDashPattern = nil;
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        a.fromValue = @(0.0);
        a.toValue   = @((_reverse ? -1.0 : 1.0) * M_PI * 2.0);
        a.duration  = _speed;
        a.repeatCount = HUGE_VALF;
        a.removedOnCompletion = NO;
        [_grad addAnimation:a forKey:@"spin"];
    }
}

@end

static const void *kCACBXRainbowKey = &kCACBXRainbowKey;

/// 每次布局都调一次：开关变了就挂/摘，尺寸变了就重算轮廓。
static void CACBXUpdateRainbow(UIView *bubble) {
    BOOL on = CACBXBoolPref(@"CACRainbowEnabled", NO);
    CACBXRainbowView *rv = objc_getAssociatedObject(bubble, kCACBXRainbowKey);

    if (!on) {
        if (rv) {
            [rv removeFromSuperview];
            objc_setAssociatedObject(bubble, kCACBXRainbowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CACBXLog(@"跑马灯边框已移除");
        }
        return;
    }

    if (!rv) {
        rv = [[CACBXRainbowView alloc] initWithFrame:bubble.bounds];
        rv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(bubble, kCACBXRainbowKey, rv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [bubble addSubview:rv];
        CACBXLog(@"跑马灯边框已挂载 %.0fx%.0f", bubble.bounds.size.width, bubble.bounds.size.height);
    }
    if (!CGRectEqualToRect(rv.frame, bubble.bounds)) rv.frame = bubble.bounds;

    CGFloat sp = CACBXFloatPref(@"CACRainbowSpeed", 3.0);
    if (sp < 0.6)  sp = 3.0;
    if (sp > 20.0) sp = 20.0;
    rv.speed = sp;
    // ★ 0.9.350：这两个开关之前根本没读 —— 「一段流动」不生效的原因
    // ★ 0.9.363：新增「虚线框」主题（style=2），老用户没有这个键时沿用 CACRainbowMode
    CGFloat stylePref = CACBXFloatPref(@"CACRainbowStyle", -1.0);
    rv.mode = (stylePref >= 0.0) ? (NSInteger)stylePref
                                 : (NSInteger)CACBXFloatPref(@"CACRainbowMode", 0.0);
    rv.reverse = CACBXBoolPref(@"CACRainbowReverse", YES);
    // ★ 0.9.365：箭头不在正中间，跟着 DIBubbleView.arrowX 走，否则顶部几何对不上
    id ax = CACBXValue(bubble, @"arrowX");
    if ([ax isKindOfClass:[NSNumber class]]) rv.arrowX = [ax doubleValue];
    [rv refreshGeometry];
    [rv startSpinning];
}

/// 调试用：把当前最高层窗口渲染成 PNG（/tmp/cac_shot.png），
/// 用于无截图工具时验证彩带 / 红字 / 描边。
static void CACBXDebugSnapshotCallback(CFNotificationCenterRef center, void *observer,
                                       CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *w = gCACBXPanelWin ?: gCACBXHostWindow;
        if (!w) w = [UIApplication sharedApplication].windows.firstObject;
        if (!w) return;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:w.bounds.size];
        UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [w.layer renderInContext:ctx.CGContext];
        }];
        NSData *png = UIImagePNGRepresentation(img);
        [png writeToFile:@"/tmp/cac_shot.png" atomically:YES];
        CACBXLog(@"调试：截图 %@ %.0fx%.0f bytes=%lu",
                 NSStringFromClass([w class]), w.bounds.size.width, w.bounds.size.height,
                 (unsigned long)png.length);
    });
}

#pragma mark - 调试：无触摸注入时直接弹气泡

/// DateInfo 的 handleTap: 只认「state == Ended」的手势，真手势造不出来，
/// 这里给个假手势，只为让那行判断通过。
@interface CACBXDebugGesture : UIGestureRecognizer
@end
@implementation CACBXDebugGesture
- (UIGestureRecognizerState)state { return UIGestureRecognizerStateEnded; }
@end


/// 调试用：直接弹「单条详情子卡片」（第一条）
static void CACBXDebugDetailCallback(CFNotificationCenterRef center, void *observer,
                                     CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSArray *list = CACBXHolidaySorted();
        UIWindow *w = gCACBXPanelWin ?: gCACBXHostWindow;
        if (!w) w = [UIApplication sharedApplication].windows.firstObject;
        if (list.count == 0) { CACBXLog(@"调试详情：没有数据"); return; }
        [CACBXHolidayDetail presentEntry:list.firstObject inWindow:w];
        [CACBXHolidayDetail renderPreviewToPath:@"/tmp/cac_detail.png"];
        CACBXLog(@"调试详情：已弹出 %@", list.firstObject[@"h"][@"name"]);
    });
}

static void CACBXDebugBubbleCallback(CFNotificationCenterRef center, void *observer,
                                     CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            // 用 dlsym 取：DateInfo.dylib 的符号不在本 dylib 的链接表里
            void (*setEnabled)(BOOL) = (void (*)(BOOL))dlsym(RTLD_DEFAULT, "DISetStatusBarHotspotEnabled");
            if (setEnabled) setEnabled(YES);
            Class cls = NSClassFromString(@"DIClockTapTarget");
            if (!cls) { CACBXLog(@"调试气泡：找不到 DIClockTapTarget"); return; }
            id target = [[cls alloc] init];
            SEL sel = NSSelectorFromString(@"handleTap:");
            if (![target respondsToSelector:sel]) { CACBXLog(@"调试气泡：没有 handleTap:"); return; }
            CACBXDebugGesture *g = [[CACBXDebugGesture alloc] initWithTarget:nil action:NULL];
            ((void (*)(id, SEL, id))objc_msgSend)(target, sel, g);
            CACBXLog(@"调试气泡：已触发");
        } @catch (NSException *e) {
            CACBXLog(@"调试气泡异常 %@", e.reason);
        }
    });
}

/// 调试用：post com.dev.callassiststatusbar.DebugHolidayPanel 直接弹面板，
/// 方便在无法点屏幕时验证渲染 / 主题 / 备注换行。
static void CACBXDebugPanelCallback(CFNotificationCenterRef center, void *observer,
                                    CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *w = gCACBXHostWindow;
        if (!w) w = [UIApplication sharedApplication].windows.firstObject;
        CACBXLog(@"调试：手动弹纪念日面板 win=%@", w ? NSStringFromClass([w class]) : @"nil");
        [CACBXHolidayPanel presentInWindow:w];
    });
}

#pragma mark - 多城市轮播

static __weak id gCACBXWeatherProvider = nil;
static IMP      gCACBXOrigWPInit = NULL;
static IMP      gCACBXOrigWPSnapshotSet = NULL;
static NSTimeInterval gCACBXLastRotate = 0;
static NSInteger      gCACBXCityIdx = 0;

/// 原版自己会创建 DIWeatherProvider（没有 sharedInstance），
/// 我们只在它 init 的时候记一个弱引用，不接管它的生命周期。
static id CACBXWPInit(id self, SEL _cmd) {
    id out = gCACBXOrigWPInit ? ((id (*)(id, SEL))gCACBXOrigWPInit)(self, _cmd) : self;
    gCACBXWeatherProvider = out ?: self;
    return out;
}

/// 兜底捕获：provider 每次写 latestSnapshot 都会经过这里，顺手记下实例。
static void CACBXWPSnapshotSet(id self, SEL _cmd, id snap) {
    if (self) gCACBXWeatherProvider = self;
    if (gCACBXOrigWPSnapshotSet) {
        ((void (*)(id, SEL, id))gCACBXOrigWPSnapshotSet)(self, _cmd, snap);
    }
}

/// ★ 可重试：两个 dylib 加载顺序不保证，DIWeatherProvider 晚加载时首次 hook 会失败，
///   所以每秒 tick 都重试。
static BOOL CACBXInstallProviderHook(void) {
    Class wp = NSClassFromString(@"DIWeatherProvider");
    if (!wp) return NO;
    if (!gCACBXOrigWPInit) {
        Method m = class_getInstanceMethod(wp, @selector(init));
        if (m && method_getImplementation(m) != (IMP)CACBXWPInit) {
            gCACBXOrigWPInit = method_setImplementation(m, (IMP)CACBXWPInit);
            CACBXLog(@"多城市：已挂 DIWeatherProvider init");
        }
    }
    if (!gCACBXOrigWPSnapshotSet) {
        Method m = class_getInstanceMethod(wp, NSSelectorFromString(@"setLatestSnapshot:"));
        if (m && method_getImplementation(m) != (IMP)CACBXWPSnapshotSet) {
            gCACBXOrigWPSnapshotSet = method_setImplementation(m, (IMP)CACBXWPSnapshotSet);
            CACBXLog(@"多城市：已挂 setLatestSnapshot:");
        }
    }
    return (gCACBXOrigWPInit != NULL);
}

static NSArray<NSString *> *CACBXCityList(void) {
    NSMutableArray *a = [NSMutableArray array];
    NSString *main = CACBXStrPref(@"WeatherCity");
    if (main.length) [a addObject:main];
    NSString *second = CACBXStrPref(@"CACSecondCity");
    if (second.length && ![second isEqualToString:main]) [a addObject:second];
    return a;
}

/// 每秒 tick 一次：气泡在屏上 + 开关打开 + 配了第二城市，才按间隔切城市。
/// 气泡一收起就把计时清零，下次打开重新从主城市开始数。
static void CACBXTickCityRotation(void) {
    CACBXInstallProviderHook();   // 每秒重试补 hook
    if (!CACBXBoolPref(@"CACMultiCityEnabled", NO)) {
        gCACBXLastRotate = 0;
        gCACBXCityIdx = 0;
        if (gCACBXActiveCity.length) {   // 从第二城市切回主城市，缓存同样要失效
            gCACBXActiveCity = nil;
            CACBXWeatherCityChanged(CACBXStrPref(@"WeatherCity") ?: @"");
        }
        return;
    }
    NSArray<NSString *> *cities = CACBXCityList();
    if (cities.count < 2) { gCACBXLastRotate = 0; return; }

    UIView *bubble = gCACBXBubble;
    if (!bubble || bubble.window == nil) { gCACBXLastRotate = 0; return; }

    CGFloat iv = CACBXFloatPref(@"CACMultiCityInterval", 10.0);
    if (iv < 3)   iv = 3;
    if (iv > 300) iv = 300;

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (gCACBXLastRotate < 1) { gCACBXLastRotate = now; return; }
    if (now - gCACBXLastRotate < iv) return;
    gCACBXLastRotate = now;

    id wp = gCACBXWeatherProvider;
    SEL sel = NSSelectorFromString(@"geocodeAndRefreshCity:reason:");
    if (!wp || ![wp respondsToSelector:sel]) {
        CACBXLog(@"多城市：还没拿到 DIWeatherProvider（先打开一次气泡）");
        return;
    }
    gCACBXCityIdx = (gCACBXCityIdx + 1) % (NSInteger)cities.count;
    NSString *city = cities[(NSUInteger)gCACBXCityIdx];
    @try {
        ((void (*)(id, SEL, id, id))objc_msgSend)(wp, sel, city, @"cac-rotation");
        CACBXLog(@"多城市轮播 → %@", city);
    } @catch (NSException *e) {
        CACBXLog(@"多城市轮播异常 %@", e.reason);
    }
    // ★ 0.9.377：原生天气切换了，我们自己的日出/穿衣也必须跟着换城市重拉
    CACBXWeatherCityChanged(city);
}


#pragma mark - 打开胶囊设置

static void CACBXOpenCapsuleSettings(void) {
    // ★ 0.9.348：主通道 = Darwin 通知。Preferences 进程只要活着（或随后被 URL 唤醒），
    //   它的 CACRootListController +load 监听会直接 push「快捷时间胶囊」配置页。
    //   这比 App-Prefs:root=<中文> 可靠得多 —— 后者在真机上经常返回 ok=1 却不进根页。
    CACBXLog(@"长按卡片 → 发 Darwin 通知打开胶囊页");
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.dev.callassiststatusbar.OpenDateInfo"),
                                         NULL, NULL, YES);

    // 标记文件：Preferences 冷启动时根页 viewDidLoad/viewWillAppear 兜底检查（90s 有效）
    NSString *flag = @"/var/mobile/Library/Preferences/cac_auto_open_dateinfo.flag";
    [@"1" writeToFile:flag atomically:YES encoding:NSUTF8StringEncoding error:nil];

    // 辅助：打开设置根页（★ 中文 root 绝不能 percent-encode）
    NSString *root = @"顶栏时间Assit";
    NSString *str = [NSString stringWithFormat:@"App-Prefs:root=%@", root];
    NSURL *url = [NSURL URLWithString:str];
    if (url) {
        Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
        id ws = nil;
        if (wsCls && [wsCls respondsToSelector:@selector(defaultWorkspace)]) {
            ws = ((id (*)(id, SEL))objc_msgSend)(wsCls, @selector(defaultWorkspace));
        }
        BOOL opened = NO;
        if (ws && [ws respondsToSelector:@selector(openURL:withOptions:)]) {
            @try {
                opened = ((BOOL (*)(id, SEL, id, id))objc_msgSend)(ws,
                                    @selector(openURL:withOptions:), url, @{});
            } @catch (NSException *e) { opened = NO; }
        }
        CACBXLog(@"打开设置 url=%@ ok=%d", str, (int)opened);
    }
}

/// 0.9.377：面板「＋ 添加纪念日 / 考试」→ 打开设置并 push 纪念日管理页
static void CACBXOpenHolidays(void) {
    CACBXLog(@"纪念日面板 ＋ → 发通知打开纪念日管理页");
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.dev.callassiststatusbar.OpenHolidays"),
                                         NULL, NULL, YES);
    NSString *root = @"顶栏时间Assit";
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"App-Prefs:root=%@", root]];
    if (url) {
        Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
        id ws = (wsCls && [wsCls respondsToSelector:@selector(defaultWorkspace)])
              ? ((id (*)(id, SEL))objc_msgSend)(wsCls, @selector(defaultWorkspace)) : nil;
        if (ws && [ws respondsToSelector:@selector(openURL:withOptions:)]) {
            @try { ((BOOL (*)(id, SEL, id, id))objc_msgSend)(ws, @selector(openURL:withOptions:), url, @{}); }
            @catch (NSException *e) { (void)e; }
        }
    }
}

#pragma mark - 长按手势

@interface CACBXGestureTarget : NSObject
@end

@implementation CACBXGestureTarget

- (void)onLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    CACBXLog(@"气泡长按触发");
    UIView *bubble = gCACBXBubble;
    if (bubble && [bubble respondsToSelector:@selector(dismissAnimatedWithCompletion:)]) {
        @try {
            ((void (*)(id, SEL, id))objc_msgSend)(bubble,
                                                  @selector(dismissAnimatedWithCompletion:), nil);
        } @catch (NSException *e) {}
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        CACBXOpenCapsuleSettings();
    });
}

/// 点「节日」行 → 弹详情；点「油价」行 → 强制刷新。
/// ★ 手势必须挂在气泡本身：原生 contentView.userInteractionEnabled=NO，挂行上收不到点击。
- (void)onHolidayRowTap:(UITapGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateEnded) return;
    UIView *bubble = gr.view;
    if (!bubble) return;
    // ★ 0.9.362：原生「点一下收起」可能先把气泡移出窗口，此时 bubble.window == nil。
    //   用布局时记下的宿主窗口兜底，否则面板会因为「没有可用窗口」静默不弹。
    UIWindow *win = bubble.window ?: gr.view.window ?: gCACBXHostWindow;
    id st = objc_getAssociatedObject(bubble, kCACBXStateKey);
    CGPoint p = [gr locationInView:bubble];

    // 0.9.379：点「时间行」→ 弹万年历（开关控制）。时间行 = timeLabel（日期行下面那行）
    if (CACBXCalendarOn()) {
        UIView *tl = CACBXValue(bubble, @"timeLabel");
        if ([tl isKindOfClass:[UIView class]]) {
            CGRect tr = [tl convertRect:tl.bounds toView:bubble];
            if (CGRectContainsPoint(CGRectInset(tr, -12, -8), p)) {
                CACBXLog(@"时间行被点击 → 弹万年历");
                [CACBXCalendarView present];
                return;
            }
        }
        // 日期行也能点开万年历
        UIView *dl = CACBXValue(bubble, @"dateLabel");
        if ([dl isKindOfClass:[UIView class]]) {
            CGRect dr = [dl convertRect:dl.bounds toView:bubble];
            if (CGRectContainsPoint(CGRectInset(dr, -12, -8), p)) {
                CACBXLog(@"日期行被点击 → 弹万年历");
                [CACBXCalendarView present];
                return;
            }
        }
    }

    // 节日行命中
    UIView *row = [st isKindOfClass:[NSObject class]] ? [st valueForKey:@"holidayRow"] : nil;
    BOOL onHoliday = NO;
    CGRect r = CGRectZero;
    if ([row isKindOfClass:[UIView class]] && !row.hidden) {
        r = [row convertRect:row.bounds toView:bubble];
        onHoliday = CGRectContainsPoint(CGRectInset(r, -10, -6), p);
    }
    if (!onHoliday) {
        // 油价行命中 → 强制刷新
        UIView *oilRow = [st isKindOfClass:[NSObject class]] ? [st valueForKey:@"oilTitleRow"] : nil;
        UIView *oilPrice = [st isKindOfClass:[NSObject class]] ? [st valueForKey:@"oilPriceRow"] : nil;
        for (UIView *target in @[oilRow ?: [UIView new], oilPrice ?: [UIView new]]) {
            if (target.hidden) continue;
            CGRect tr = [target convertRect:target.bounds toView:bubble];
            if (CGRectContainsPoint(CGRectInset(tr, -10, -4), p)) {
                CACBXLog(@"油价行被点击 → 强制刷新");
                gCACBXOilFetched = NO;
                gCACBXOilAt = 0;
                CACBXScheduleOilFetch(YES);
                return;
            }
        }
        return;
    }
    if (!win) return;
    CACBXLog(@"节日行被点击 p=%@ r=%@", NSStringFromCGPoint(p), NSStringFromCGRect(r));
    [CACBXHolidayPanel presentInWindow:win];
}

@end

static CACBXGestureTarget *gCACBXGestureTarget = nil;

static const void *kCACBXGestureKey = &kCACBXGestureKey;

static void CACBXAttachLongPress(UIView *bubble) {
    if (!bubble || bubble.window == nil) return;
    if (!gCACBXGestureTarget) gCACBXGestureTarget = [[CACBXGestureTarget alloc] init];

    // ★ 0.9.362：点「纪念日行 / 油价行」的手势**不再依赖长按开关**。
    //   之前关掉「长按卡片打开设置」后整个函数提前 return，点纪念日毫无反应。
    static const void *kCACBXTapKey = &kCACBXTapKey;
    if (!objc_getAssociatedObject(bubble, kCACBXTapKey)) {
        UITapGestureRecognizer *tap =
            [[UITapGestureRecognizer alloc] initWithTarget:gCACBXGestureTarget
                                                    action:@selector(onHolidayRowTap:)];
        tap.cancelsTouchesInView = NO;
        [bubble addGestureRecognizer:tap];
        objc_setAssociatedObject(bubble, kCACBXTapKey, tap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    if (CACBXBoolPref(@"CACLongPressSettings", YES) &&
        !objc_getAssociatedObject(bubble, kCACBXGestureKey)) {
        UILongPressGestureRecognizer *gr =
            [[UILongPressGestureRecognizer alloc] initWithTarget:gCACBXGestureTarget
                                                         action:@selector(onLongPress:)];
        gr.minimumPressDuration = 0.55;
        gr.cancelsTouchesInView = NO;      // 不要吃掉原生的「点一下 / 上滑收起」
        gr.delaysTouchesBegan = NO;
        [bubble addGestureRecognizer:gr];
        objc_setAssociatedObject(bubble, kCACBXGestureKey, gr, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    gCACBXBubble = bubble;
    CACBXLog(@"手势已挂到 %@ frame=%@",
             NSStringFromClass([bubble class]), NSStringFromCGRect(bubble.frame));
}

#pragma mark - 行视图

@interface CACBXState : NSObject
@property (nonatomic, strong) UIView *container;
@property (nonatomic, strong) UIView *nicknameRow;   // 0.9.379 个性名称（时间卡片顶部）
@property (nonatomic, strong) UILabel *nicknameLabel;
@property (nonatomic, strong) UIView *sunRow;
@property (nonatomic, strong) UILabel *sunLabel;
@property (nonatomic, strong) UIImageView *sunIcon;
@property (nonatomic, strong) UIView *dressRow;
@property (nonatomic, strong) UILabel *dressLabel;
@property (nonatomic, strong) UIImageView *dressIcon;
@property (nonatomic, strong) UIView *deviceRow;
@property (nonatomic, strong) UILabel *deviceLabel;
@property (nonatomic, strong) UIImageView *deviceIcon;
@property (nonatomic, strong) UIView *holidayRow;
@property (nonatomic, strong) UILabel *holidayLabel;
@property (nonatomic, strong) UIImageView *holidayIcon;
@property (nonatomic, strong) UIView *sepRow;
@property (nonatomic, strong) UIView *oilTitleRow;
@property (nonatomic, strong) UIImageView *oilIcon;
@property (nonatomic, strong) UILabel *oilTitleLabel;
@property (nonatomic, strong) UILabel *oilDateLabel;
@property (nonatomic, strong) UILabel *oilChangeLabel;
@property (nonatomic, strong) UIImageView *oilRefreshIcon;
@property (nonatomic, strong) UIView *oilPriceRow;
@property (nonatomic, strong) NSArray<UILabel *> *oilPriceLabels;
// 0.9.380 充电信息两行 + 动画行（仅在充电时显示，放在机型行下方）
@property (nonatomic, strong) UIView *chargePowerRow;
@property (nonatomic, strong) UILabel *chargePowerLabel;
@property (nonatomic, strong) UIView *chargeRemainRow;
@property (nonatomic, strong) UILabel *chargeRemainLabel;
@property (nonatomic, strong) UIView *chargeCurveRow;
@property (nonatomic, strong) NSMapTable<UIView *, NSNumber *> *applied;
@property (nonatomic, strong) NSMapTable<UIView *, NSNumber *> *lastSetY;
@property (nonatomic) BOOL built;
@property (nonatomic) BOOL colorLogged;
@end

@implementation CACBXState
- (instancetype)init {
    if ((self = [super init])) {
        _applied = [NSMapTable mapTableWithKeyOptions:(NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality)
                                         valueOptions:NSPointerFunctionsStrongMemory];
        _lastSetY = [NSMapTable mapTableWithKeyOptions:(NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality)
                                          valueOptions:NSPointerFunctionsStrongMemory];
    }
    return self;
}
@end

static UIView *CACBXMakeRow(NSString *symbol, UIColor *tint,
                            UILabel **outLabel, UIImageView **outIcon) {
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(12, 0, 178, kCACBXRowH - 1)];
    row.backgroundColor = [UIColor clearColor];

    UIImage *img = [UIImage systemImageNamed:symbol];
    UIImageView *icon = [[UIImageView alloc] initWithImage:img];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = tint;
    icon.frame = CGRectMake(0, 1.75, 12, 12);
    [row addSubview:icon];

    UILabel *lab = [[UILabel alloc] initWithFrame:CGRectMake(15, 0, 163, kCACBXRowH - 1)];
    lab.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightRegular];
    lab.textColor = [UIColor labelColor];
    lab.numberOfLines = 1;
    lab.lineBreakMode = NSLineBreakByTruncatingTail;
    [row addSubview:lab];

    if (outLabel) *outLabel = lab;
    if (outIcon)  *outIcon = icon;
    return row;
}


static const void *kCACBXOrigTintKey = &kCACBXOrigTintKey;
static void CACBXColorizeToolIcons(CACBXState *st, UIView *card) {
    if (![card isKindOfClass:[UIView class]]) return;
    static NSArray *names = nil, *colors = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[@"chargingIcon", @"batteryIcon", @"btIcon", @"cpuIcon", @"memIcon",
                  @"storageIcon", @"thermalIcon", @"ipIcon", @"stepsIcon", @"uptimeIcon"];
        colors = @[[UIColor systemOrangeColor], [UIColor systemGreenColor], [UIColor systemBlueColor],
                   [UIColor systemPurpleColor], [UIColor systemPinkColor], [UIColor systemTealColor],
                   [UIColor systemRedColor], [UIColor systemIndigoColor], [UIColor systemYellowColor],
                   [UIColor systemBrownColor]];
    });
    BOOL on = CACBXColorOn();
    BOOL log = !st.colorLogged;
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        UIImageView *iv = CACBXValue(card, names[i]);
        if (![iv isKindOfClass:[UIImageView class]]) continue;
        id saved = objc_getAssociatedObject(iv, kCACBXOrigTintKey);
        if (!saved) {
            objc_setAssociatedObject(iv, kCACBXOrigTintKey, iv.tintColor ?: [NSNull null],
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            saved = objc_getAssociatedObject(iv, kCACBXOrigTintKey);
        }
        if (on) {
            if (iv.image && iv.image.renderingMode != UIImageRenderingModeAlwaysTemplate) {
                iv.image = [iv.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            }
            iv.tintColor = colors[i];
        } else {
            iv.tintColor = [saved isKindOfClass:[UIColor class]] ? saved : nil;
        }
        if (log) CACBXLog(@"工具图标 %@ tint=%@ mode=%ld",
                          names[i], iv.tintColor, (long)(iv.image ? iv.image.renderingMode : -1));
    }
    if (log) st.colorLogged = YES;
}

/// 油价标题行：💧 浙江油价 ↻   12.10 预计 ↑0.01（右侧两枚 label + 刷新图标）
/// 设计成一行 UIView，点击整行强制刷新（挂气泡上的手势按坐标命中）。
static UIView *CACBXMakeOilTitleRow(CACBXState *st) {
    // ★ 0.9.348：按参考图 —— 水滴【实心】；省名 + ↻刷新靠左；
    //   右侧「12.10 预计 ↑0.01」三段都完整可见（之前涨跌被挤没）。
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(12, 0, 206, 20)];
    row.backgroundColor = [UIColor clearColor];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"drop.fill"]];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = CACBXColorOn() ? [UIColor systemOrangeColor] : [UIColor secondaryLabelColor];
    icon.frame = CGRectMake(0, 3, 13, 13);
    [row addSubview:icon];
    st.oilIcon = icon;

    // 省名：紧跟水滴，宽度按「省名油价」自适应（最多 3 字省名 + 油价 = 5 字）
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 0, 46, 20)];
    title.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightRegular];
    title.textColor = [UIColor secondaryLabelColor];
    title.numberOfLines = 1;
    title.lineBreakMode = NSLineBreakByTruncatingTail;
    [row addSubview:title];
    st.oilTitleLabel = title;

    // ★ 刷新图标紧靠省名（参考图：浙江油价↻）
    UIImageView *refresh = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.clockwise"]];
    refresh.contentMode = UIViewContentModeScaleAspectFit;
    refresh.tintColor = [UIColor secondaryLabelColor];
    refresh.frame = CGRectMake(66, 4, 11, 11);
    [row addSubview:refresh];
    st.oilRefreshIcon = refresh;

    // 右侧：日期 + 「预计」 + 涨跌，整体右对齐，三段都不截断
    UILabel *date = [[UILabel alloc] initWithFrame:CGRectMake(92, 0, 48, 20)];
    date.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightRegular];
    date.textColor = [UIColor secondaryLabelColor];
    date.textAlignment = NSTextAlignmentRight;
    date.numberOfLines = 1;
    date.adjustsFontSizeToFitWidth = YES;
    date.minimumScaleFactor = 0.85;
    [row addSubview:date];
    st.oilDateLabel = date;

    UILabel *chg = [[UILabel alloc] initWithFrame:CGRectMake(140, 0, 38, 20)];
    chg.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightSemibold];
    chg.textAlignment = NSTextAlignmentRight;
    chg.numberOfLines = 1;
    chg.adjustsFontSizeToFitWidth = YES;
    chg.minimumScaleFactor = 0.8;
    [row addSubview:chg];
    st.oilChangeLabel = chg;

    return row;
}

/// 油价四价行：92# / 95# / 98# / 0#（标签 9pt + 数值 12pt 竖排，等宽 4 列）
static UIView *CACBXMakeOilPriceRow(CACBXState *st) {
    // ★ 0.9.350：金额字号 19 → 15（用户反馈太大），行高 38 → 30；
    //   标签 12 → 10.5，四列仍然等宽居中。
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(12, 0, 178, 30)];
    row.backgroundColor = [UIColor clearColor];
    NSArray *tags = @[@"92#", @"95#", @"98#", @"0#"];
    NSMutableArray *labs = [NSMutableArray array];
    CGFloat colW = 178.0 / 4.0;
    for (NSInteger i = 0; i < 4; i++) {
        UILabel *tag = [[UILabel alloc] initWithFrame:CGRectMake(i * colW, 0, colW, 12)];
        tag.text = tags[i];
        tag.font = [UIFont systemFontOfSize:10.0 weight:UIFontWeightRegular];
        tag.textColor = [UIColor secondaryLabelColor];
        tag.textAlignment = NSTextAlignmentCenter;
        [row addSubview:tag];

        UILabel *val = [[UILabel alloc] initWithFrame:CGRectMake(i * colW - 2, 11, colW + 4, 19)];
        val.text = @"--";
        val.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
        val.textColor = [UIColor labelColor];
        val.textAlignment = NSTextAlignmentCenter;
        val.adjustsFontSizeToFitWidth = YES;
        val.minimumScaleFactor = 0.82;
        [row addSubview:val];
        [labs addObject:val];
    }
    st.oilPriceLabels = [labs copy];
    return row;
}

/// 把缓存的油价写进 UI（无数据全部显示 --）
static void CACBXRefreshOilUI(CACBXState *st) {
    if (!st || !st.oilTitleRow) return;
    CACBXLoadOilCache();
    NSDictionary *o = gCACBXOil;
    NSString *prov = CACBXOilProvince();   // ★ 偏好优先，选完立刻显示新省份

    // ★ 0.9.348：新数据源全省缓存，按当前省份取一行
    NSDictionary *provs = [o[@"provinces"] isKindOfClass:[NSDictionary class]] ? o[@"provinces"] : nil;
    NSDictionary *one = nil;
    if (provs) {
        one = provs[prov];
        if (!one) {
            // 偏好是「云南」，接口返回「云南省」→ 补「省/市/自治区」后缀再找
            for (NSString *suf in @[@"省", @"市", @"自治区", @"壮族自治区", @"回族自治区", @"维吾尔自治区"]) {
                NSDictionary *t = provs[[prov stringByAppendingString:suf]];
                if (t) { one = t; break; }
            }
        }
        if (!one) {
            // 再退一步：省名互相包含（内蒙古 / 内蒙古自治区）
            for (NSString *k in provs) {
                if ([k rangeOfString:prov].location != NSNotFound ||
                    [prov rangeOfString:k].location != NSNotFound) { one = provs[k]; break; }
            }
        }
    }
    // 兼容旧缓存结构（0.9.347 及以前：顶层直接 n92/n95...）
    if (!one && o[@"n92"]) one = o;

    // ★ 0.9.365：不再显示「油价省份（…）」四个字（右侧日期/涨跌被挤掉），只留省名
    st.oilTitleLabel.text = prov;

    // 参考图：右侧「12.10 预计 ↑0.01」——日期取下次调价（新接口没有就取数据日期）
    NSString *when = nil;
    if ([one[@"next"] isKindOfClass:[NSString class]]) when = CACBXOilNextDate(one[@"next"]);
    if (!when && [one[@"date"] isKindOfClass:[NSString class]]) {
        NSArray *parts = [one[@"date"] componentsSeparatedByString:@"-"];
        if (parts.count >= 3) when = [NSString stringWithFormat:@"%@.%@", parts[1], parts[2]];
    }
    if (!when && [o[@"next"] isKindOfClass:[NSString class]]) when = CACBXOilNextDate(o[@"next"]);
    st.oilDateLabel.text = when ? [NSString stringWithFormat:@"%@ 预计", when] : @"";

    NSString *chg = [one[@"change"] isKindOfClass:[NSString class]] ? one[@"change"] : nil;
    if (!chg && [o[@"change"] isKindOfClass:[NSString class]]) chg = o[@"change"];
    st.oilChangeLabel.text = chg ?: @"";
    st.oilChangeLabel.textColor = [chg hasPrefix:@"↑"] ? [UIColor systemRedColor]
                                                       : [UIColor systemGreenColor];

    NSArray *keys = @[@"n92", @"n95", @"n98", @"n0"];
    for (NSInteger i = 0; i < 4 && i < st.oilPriceLabels.count; i++) {
        UILabel *lab = st.oilPriceLabels[i];
        id v = one[keys[i]];
        lab.text = [v isKindOfClass:[NSNumber class]]
                 ? [NSString stringWithFormat:@"%.2f", [v doubleValue]] : @"--";
    }
    st.oilIcon.tintColor = CACBXColorOn() ? [UIColor systemOrangeColor] : [UIColor secondaryLabelColor];
}

/// 节日行富文本刷新：只在「最近一条 / 是否当天 / 条数 / 标签」变化时重建，
/// 避免每次布局都重画彩带图（那会让 CPU 白烧）。
static void CACBXRefreshHolidayRow(CACBXState *st) {
    if (!st.holidayRow || !st.holidayLabel || st.holidayRow.hidden) return;
    NSArray *list = CACBXHolidaySorted();
    BOOL today = (list.count > 0 && [list[0][@"days"] integerValue] <= 0);
    NSString *first = list.count ? (list[0][@"h"][@"name"] ?: @"") : @"";
    NSString *tag   = list.count ? CACBXTagOf(list[0][@"h"]) : @"";
    NSString *sig = [NSString stringWithFormat:@"%d|%lu|%@|%@", today,
                     (unsigned long)list.count, first, tag];

    static const void *kSigKey = &kSigKey;
    NSString *old = objc_getAssociatedObject(st.holidayLabel, kSigKey);
    if ([old isEqualToString:sig]) return;
    objc_setAssociatedObject(st.holidayLabel, kSigKey, sig, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    st.holidayLabel.attributedText = CACBXHolidayRowAttr(today);
}

static void CACBXBuildRows(CACBXState *st, UIView *container) {
    if (st.built) return;
    st.container = container;

    UIColor *tintSun    = CACBXColorOn() ? [UIColor systemOrangeColor] : [UIColor secondaryLabelColor];
    UIColor *tintDress  = CACBXColorOn() ? [UIColor systemTealColor]   : [UIColor secondaryLabelColor];
    UIColor *tintDevice = CACBXColorOn() ? [UIColor systemIndigoColor] : [UIColor secondaryLabelColor];

    UILabel *sunLab = nil, *dressLab = nil, *devLab = nil;
    UIImageView *sunIcon = nil, *dressIcon = nil, *devIcon = nil;

    // 0.9.379 个性名称行：时间卡片最顶部，居中大字
    st.nicknameRow = [[UIView alloc] initWithFrame:CGRectMake(12, 0, 178, kCACBXRowH - 1)];
    st.nicknameRow.backgroundColor = [UIColor clearColor];
    UILabel *nk = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 178, kCACBXRowH - 1)];
    nk.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    nk.textColor = CACBXColorOn() ? [UIColor systemPinkColor] : [UIColor labelColor];
    nk.textAlignment = NSTextAlignmentCenter;
    nk.text = CACBXNickname();
    [st.nicknameRow addSubview:nk];
    st.nicknameLabel = nk;
    [container addSubview:st.nicknameRow];

    st.sunRow = CACBXMakeRow(@"sunrise.fill", tintSun, &sunLab, &sunIcon);
    st.sunLabel = sunLab;
    st.sunIcon = sunIcon;
    st.sunLabel.text = CACBXSunLine();
    [container addSubview:st.sunRow];

    st.dressRow = CACBXMakeRow(@"tshirt.fill", tintDress, &dressLab, &dressIcon);
    st.dressLabel = dressLab;
    st.dressIcon = dressIcon;
    st.dressLabel.text = CACBXDressLine();
    [container addSubview:st.dressRow];

    st.deviceRow = CACBXMakeRow(@"iphone", tintDevice, &devLab, &devIcon);
    st.deviceLabel = devLab;
    st.deviceIcon = devIcon;
    st.deviceLabel.text = CACBXDeviceLine();
    [container addSubview:st.deviceRow];

    // ---- 0.9.380 充电信息（充电中 / 预计充满 / 小动画）----
    //   排布在机型行下方；只在 IOKit 采样到正在充电时出现。
    UILabel *cpLab = nil; UIImageView *cpIcon = nil;
    st.chargePowerRow = CACBXMakeRow(@"bolt.fill",
        CACBXColorOn() ? [UIColor systemYellowColor] : [UIColor secondaryLabelColor],
        &cpLab, &cpIcon);
    st.chargePowerLabel = cpLab;
    [container addSubview:st.chargePowerRow];

    UILabel *crLab = nil; UIImageView *crIcon = nil;
    st.chargeRemainRow = CACBXMakeRow(@"clock.fill",
        CACBXColorOn() ? [UIColor systemGreenColor] : [UIColor secondaryLabelColor],
        &crLab, &crIcon);
    st.chargeRemainLabel = crLab;
    [container addSubview:st.chargeRemainRow];

    st.chargeCurveRow = [[UIView alloc] initWithFrame:CGRectMake(12, 0, 178, 26)];
    st.chargeCurveRow.backgroundColor = [UIColor clearColor];
    [container addSubview:st.chargeCurveRow];

    // 自定义节日（卡片最后一行，点一下弹详情卡片）
    NSString *hsym = nil; UIColor *htint = nil;
    CACBXHolidayIcon(nil, &hsym, &htint);
    UILabel *holLab = nil; UIImageView *holIcon = nil;
    st.holidayRow = CACBXMakeRow(hsym, htint, &holLab, &holIcon);
    st.holidayLabel = holLab;
    st.holidayIcon = holIcon;
    st.holidayLabel.attributedText = CACBXHolidayRowAttr(CACBXHolidayIsToday());
    st.holidayLabel.numberOfLines = 1;
    st.holidayLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [container addSubview:st.holidayRow];

    // 分隔线（开关控制）：纪念日 / 机型在上，分隔线在中间，油价在下
    st.sepRow = [[UIView alloc] initWithFrame:CGRectMake(12, 0, 178, 0.5)];
    st.sepRow.backgroundColor = [UIColor colorWithWhite:0.85 alpha:1.0];  // 统一浅灰
    st.sepRow.hidden = !CACBXSepOn();
    [container addSubview:st.sepRow];

    st.oilTitleRow = CACBXMakeOilTitleRow(st);
    [container addSubview:st.oilTitleRow];
    st.oilPriceRow = CACBXMakeOilPriceRow(st);
    [container addSubview:st.oilPriceRow];
    CACBXRefreshOilUI(st);

    // 节日行的手势不挂在这里 —— 行的 superview（原生 contentView）通常
    // userInteractionEnabled=NO，挂上去永远收不到点击。统一挂在气泡上，
    // 由 onHolidayRowTap: 用坐标判断（见 CACBXAttachLongPress）。

    st.nicknameRow.hidden    = !(CACBXNicknameOn() && CACBXNickname().length);
    st.nicknameLabel.text    = CACBXNickname();
    st.deviceRow.hidden      = !CACBXDeviceOn();
    st.sunRow.hidden         = !CACBXSunOn();
    st.dressRow.hidden       = !CACBXDressOn();
    st.holidayRow.hidden     = !CACBXHolidayOn();
    st.sepRow.hidden         = !CACBXSepOn();
    st.oilTitleRow.hidden    = !CACBXOilOn();
    st.oilPriceRow.hidden    = !CACBXOilOn();
    BOOL chargeVisible = CACBXChargeOn() && gCACBXChargeIsCharging;
    st.chargePowerRow.hidden = !chargeVisible;
    st.chargeRemainRow.hidden= !chargeVisible;
    st.chargeCurveRow.hidden = !chargeVisible;

    st.built = YES;
    CACBXLog(@"行已创建：sun=%@ dress=%@ device=%@ charge=%@ totalExtra=%.1f",
             st.sunRow.hidden ? @"off" : @"on",
             st.dressRow.hidden ? @"off" : @"on",
             st.deviceRow.hidden ? @"off" : @"on",
             st.chargePowerRow.hidden ? @"off" : @"on",
             CACBXTotalExtra());
}

/// 0.9.380：只在充电时刷新两行文案 + 一个小动画；拔电后立即收起整组
static void CACBXRefreshChargeUI(CACBXState *st) {
    if (!st || !st.chargePowerRow) return;
    BOOL visible = CACBXChargeOn() && gCACBXChargeIsCharging;
    st.chargePowerRow.hidden  = !visible;
    st.chargeRemainRow.hidden = !visible;
    st.chargeCurveRow.hidden  = !visible;
    if (!visible) return;

    st.chargePowerLabel.text = [NSString stringWithFormat:@"充电中 · %.1fW  %.2fA",
                                gCACBXChargeNowWatts, gCACBXChargeNowAmps];
    NSString *remain = CACBXChargeRemainText();
    if ([remain isEqualToString:@"已充满"]) {
        st.chargeRemainLabel.text = @"已充满";
    } else {
        st.chargeRemainLabel.text = remain.length
            ? [@"预计充满 · " stringByAppendingString:remain] : @"充电中";
    }

    CACBXChargeAnimView *anim = (CACBXChargeAnimView *)[st.chargeCurveRow viewWithTag:91001];
    if (![anim isKindOfClass:[CACBXChargeAnimView class]]) {
        anim = [[CACBXChargeAnimView alloc] initWithFrame:st.chargeCurveRow.bounds];
        anim.tag = 91001;
        anim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [st.chargeCurveRow addSubview:anim];
    }
    anim.style = CACBXChargeAnimStyle();
}

#pragma mark - 布局

/// ★ 0.9.342：原生在切城市时会**重排整块内容**（实测分隔线 205 → 173、
///   预报行 213 → 181、工具卡 274.5 → 242.5）。此时旧的 applied=32 会把
///   「原生新基线」误当成「我们已偏移后的位置」，日出/穿衣行就被排到
///   137/153，和雨情行 153.5 重叠 —— 这就是多城市堆叠的根因。
///   办法：记住上一轮我们实际写下去的 y；这一轮发现 frame 变了，就认定
///   原生重写过，把 applied 清零、以当前 frame 为新基线。
static void CACBXSyncBase(CACBXState *st, UIView *v) {
    if (!v) return;
    NSNumber *last = [st.lastSetY objectForKey:v];
    if (last && fabs(v.frame.origin.y - last.doubleValue) > 0.5) {
        [st.applied setObject:@(0) forKey:v];
    }
}
static void CACBXMarkSet(CACBXState *st, UIView *v) {
    if (v) [st.lastSetY setObject:@(v.frame.origin.y) forKey:v];
}

/// 天气行：定位图标上色 + 城市名跟随设置。
/// 原生 `_cityLabel.text = DIWeatherCity()` 只在「天气数据回来」那一刻写一次，
/// 而且用的可能是定位城市 —— 改了设置要等下一次成功刷新才变，看着就是「不跟随」。
/// 这里在每次布局时对齐一次（不动文本以外的东西，避免和原生打架）。
static void CACBXFixWeatherRow(UIView *bubble) {
    UIImageView *pin = CACBXValue(bubble, @"locationPinView");
    if ([pin isKindOfClass:[UIImageView class]]) {
        UIColor *want = CACBXColorOn() ? [UIColor systemTealColor]
                                       : [UIColor secondaryLabelColor];
        if (![pin.tintColor isEqual:want]) pin.tintColor = want;
    }

    UILabel *city = CACBXValue(bubble, @"cityLabel");
    if (![city isKindOfClass:[UILabel class]]) return;

    NSString *want = nil;
    if (CACBXBoolPref(@"CACMultiCityEnabled", NO)) {
        NSArray<NSString *> *l = CACBXCityList();
        if (l.count > 1) {
            NSInteger i = gCACBXCityIdx % (NSInteger)l.count;
            if (i < 0) i = 0;
            want = l[(NSUInteger)i];
        }
    }
    if (want.length == 0) want = CACBXStrPref(@"WeatherCity");
    if (want.length == 0) return;

    if (![city.text isEqualToString:want]) {
        city.text = want;
        // 原生按「旧文案」量过宽度，换成长名字会被截断 —— 这里补一次
        CGFloat maxW = MAX(44.0, city.superview.bounds.size.width - 94.0);
        CGSize fit = [city sizeThatFits:CGSizeMake(maxW, 16.0)];
        CGRect f = city.frame;
        f.size.width = MIN(MAX(f.size.width, ceil(fit.width)), maxW);
        city.frame = f;
        CACBXLog(@"天气行城市 → %@ (w=%.0f)", want, f.size.width);
    }
}

static void CACBXApplyLayout(UIView *bubble) {
    CACBXState *st = objc_getAssociatedObject(bubble, kCACBXStateKey);
    if (!st) {
        st = [[CACBXState alloc] init];
        objc_setAssociatedObject(bubble, kCACBXStateKey, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    UIView *dateLabel = CACBXValue(bubble, @"dateLabel");
    UIView *container = [dateLabel isKindOfClass:[UIView class]] ? dateLabel.superview
                                                                : CACBXValue(bubble, @"contentView");
    if (![container isKindOfClass:[UIView class]]) return;
    if (!CGSizeEqualToSize(container.bounds.size, CGSizeZero) && container.bounds.size.width < 100) return;

    if (bubble.window) gCACBXHostWindow = bubble.window;
    CACBXBuildRows(st, container);

    // 原生天气趋势行（「未来1小时降雨提醒」开关）：位置由我们排，见下面的 top 行块
    UILabel *trend = CACBXValue(bubble, @"weatherTrendLabel");
    NSString *trendTxt = nil;
    if ([trend isKindOfClass:[UILabel class]]) {
        trendTxt = trend.text ?: trend.attributedText.string;
    }
    BOOL showTrend = CACBXRainOn() && trendTxt.length > 0;
    if ([trend isKindOfClass:[UILabel class]]) {
        trend.hidden = !showTrend;
        trend.numberOfLines = 1;
    }

    UIView *sep     = CACBXValue(bubble, @"forecastSeparator");
    UIView *card    = CACBXValue(bubble, @"systemToolsCard");
    if (![sep isKindOfClass:[UIView class]]) return;
    CACBXSyncBase(st, sep);
    CACBXSyncBase(st, card);
    CACBXColorizeToolIcons(st, card);

    // ★★ 幂等关键：sep / card 自己也在被下移的集合里，如果直接读 frame，
    //   第二轮拿到的是「已偏移」的值，顶部两行会一路往下漂（实测第 2 轮
    //   sun 从 sep 上方 36pt 跑到下方）。所以一律用 base 值（当前 y - 已应用偏移）。
    NSNumber *sepAp = [st.applied objectForKey:sep];
    CGFloat sepY  = sep.frame.origin.y - (sepAp ? sepAp.doubleValue : 0.0);
    CGFloat shift = CACBXTopRows();

    // 设置页开关即时生效：行显隐跟随偏好
    // 0.9.379：个性名称 —— 每次布局都刷新显隐/文本（首次 build 后改开关也要立刻生效）
    BOOL nickNow = CACBXNicknameOn() && CACBXNickname().length > 0;
    st.nicknameRow.hidden = !nickNow;
    st.nicknameLabel.text = CACBXNickname();
    st.holidayRow.hidden  = !CACBXHolidayOn();
    st.deviceRow.hidden   = !CACBXDeviceOn();
    st.sunRow.hidden      = !CACBXSunOn();
    st.dressRow.hidden    = !CACBXDressOn();
    st.sepRow.hidden      = !CACBXSepOn();
    st.oilTitleRow.hidden = !CACBXOilOn();
    st.oilPriceRow.hidden = !CACBXOilOn();

    // 节日行文字随偏好变化（设置里加/删节日后立刻反映；当天变红）
    CACBXRefreshHolidayRow(st);

    // ---- 0.9.385 个性名称：顶部整块（日期/时间/节日胶囊/天气）统一下移 16pt，
    //   名称放在原来日期那一行，不再挤在 y=1 被气泡顶部圆角/箭头裁掉。
    //   关闭时整块回到原位，其他行自动上移（高度也少 16pt）。
    BOOL nickOn = !st.nicknameRow.hidden;
    CGFloat nickShift = nickOn ? (CGFloat)kCACBXRowH : 0.0;
    CGFloat dateBaseY = 2.0;
    {
        UIView *dl = CACBXValue(bubble, @"dateLabel");
        if ([dl isKindOfClass:[UIView class]]) {
            CACBXSyncBase(st, dl);
            NSNumber *ap = [st.applied objectForKey:dl];
            dateBaseY = dl.frame.origin.y - (ap ? ap.doubleValue : 0.0);
        }
        for (UIView *s in [container.subviews copy]) {
            if (s == st.nicknameRow || s == st.sunRow || s == st.dressRow ||
                s == st.deviceRow || s == st.holidayRow || s == st.sepRow ||
                s == st.oilTitleRow || s == st.oilPriceRow ||
                s == st.chargePowerRow || s == st.chargeRemainRow || s == st.chargeCurveRow) continue;
            CACBXSyncBase(st, s);
            NSNumber *ap = [st.applied objectForKey:s];
            CGFloat baseY = s.frame.origin.y - (ap ? ap.doubleValue : 0.0);
            if (!(baseY < sepY - 0.6)) continue;      // 只处理分隔线以上的原生顶部块
            CGFloat want = nickShift;
            if (fabs(s.frame.origin.y - (baseY + want)) > 0.01) {
                CGRect f = s.frame; f.origin.y = baseY + want; s.frame = f;
            }
            [st.applied setObject:@(want) forKey:s];
            CACBXMarkSet(st, s);
        }
    }
    if (nickOn) {
        st.nicknameRow.frame = CGRectMake(12, dateBaseY, 178, kCACBXRowH - 1);
        CACBXMarkSet(st, st.nicknameRow);
    }

    // ---- 顶部行块（三天预报上方）：日出日落 → 穿衣
    //   ★ 雨情行（weatherTrendLabel）不在这里排：原版会把它放进
    //     「天气块底 → 分隔线」之间那条空隙里，位置刚好在日出日落行上面。
    CGFloat y = sepY - 4 + nickShift;
    if (!st.sunRow.hidden) {
        st.sunRow.frame = CGRectMake(12, y, 178, kCACBXRowH - 1);
        CACBXMarkSet(st, st.sunRow);
        y += kCACBXRowH;
    }
    if (!st.dressRow.hidden) {
        st.dressRow.frame = CGRectMake(12, y, 178, kCACBXRowH - 1);
        CACBXMarkSet(st, st.dressRow);
        y += kCACBXRowH;
    }


    // ---- 整体下移（以 sep 为界，之后的所有内容）
    //   card 也在被偏移的集合里 → 同样取 base，否则 row3Y 每轮累加。
    CGFloat cardBaseBottom = 0;
    if ([card isKindOfClass:[UIView class]]) {
        NSNumber *cap = [st.applied objectForKey:card];
        cardBaseBottom = CGRectGetMaxY(card.frame) - (cap ? cap.doubleValue : 0.0);
    }

    for (UIView *s in [container.subviews copy]) {
        if (s == st.sunRow || s == st.dressRow || s == st.deviceRow ||
            s == st.holidayRow || s == st.sepRow || s == st.oilTitleRow ||
            s == st.oilPriceRow || s == trend) continue;

        CACBXSyncBase(st, s);
        NSNumber *ap = [st.applied objectForKey:s];
        CGFloat baseY = s.frame.origin.y - (ap ? ap.doubleValue : 0.0);
        if (baseY < sepY - 0.6) continue;          // 顶部块已按昵称偏移处理
        CGFloat want  = 0;

        if (baseY >= sepY - 0.6) {
            if (baseY <= cardBaseBottom + 1 && cardBaseBottom > 0) {
                want = shift;                       // 中段：预报 / 更新行 / 工具卡
            }
        }
        CGFloat ty = baseY + want;
        if (fabs(s.frame.origin.y - ty) > 0.01) {
            CGRect f = s.frame;
            f.origin.y = ty;
            s.frame = f;
        }
        [st.applied setObject:@(want) forKey:s];
        CACBXMarkSet(st, s);
    }

    // ---- 底部（0.9.346）：工具卡最后一行「运行」→ 纪念日 → 机型 → 分隔线 → 油价 → 网速条
    //   全部紧跟工具卡往下排，不贴气泡底；网速底栏仍钉回原版 71pt 贴底。
    //   ★ 行序（用户指定）：纪念日在运行底下，机型在纪念日下，分隔线下展示汽油价格。
    CGFloat bottom = container.bounds.size.height;
    CGFloat cardBottom = cardBaseBottom + shift;
    CGFloat yBottom = cardBottom + 2.0;
    // 0.9.380：必须先定显隐再排布，否则拔电后仍会按旧可见状态占一行高度。
    BOOL chargeVisible = CACBXChargeOn() && gCACBXChargeIsCharging;
    st.chargePowerRow.hidden  = !chargeVisible;
    st.chargeRemainRow.hidden = !chargeVisible;
    st.chargeCurveRow.hidden  = !chargeVisible;
    NSArray<UIView *> *tailRows = @[st.holidayRow ?: [UIView new], st.deviceRow ?: [UIView new],
                                    st.chargePowerRow ?: [UIView new], st.chargeRemainRow ?: [UIView new],
                                    st.chargeCurveRow ?: [UIView new],
                                    st.sepRow ?: [UIView new], st.oilTitleRow ?: [UIView new],
                                    st.oilPriceRow ?: [UIView new]];
    for (UIView *r in tailRows) {
        if (r.hidden) continue;
        CGFloat h = (r == st.oilPriceRow) ? 30.0
                  : (r == st.oilTitleRow) ? 20.0
                  : (r == st.chargeCurveRow) ? 26.0
                  : (r == st.sepRow) ? 0.5 : kCACBXRowH - 1;
        if (r == st.sepRow) yBottom += 2.0;
        r.frame = CGRectMake(12, yBottom, 178, h);
        CACBXMarkSet(st, r);
        yBottom += h + (r == st.oilPriceRow ? 0.0 : 1.0);
    }
    if (!st.oilTitleRow.hidden) CACBXRefreshOilUI(st);
    if (chargeVisible) CACBXRefreshChargeUI(st);

    // ★ 网速条按原版：71pt 磨砂底栏贴气泡底，文字在底栏上沿 +4（参考图居中大字，
    //   这里字色/字号仍由 DateInfo 原生控制，不接管，避免每次刷新被覆盖）。
    UIView *band = CACBXValue(bubble, @"speedBand");
    UIView *speedLabel = CACBXValue(bubble, @"speedLabel");
    if ([band isKindOfClass:[UIView class]]) {
        // ★ 0.9.350：底栏 71 → 30，贴气泡底；文字放上沿 +5，紧贴上一行油价。
        band.frame = CGRectMake(band.frame.origin.x, bottom - 24.0,
                                band.frame.size.width, 24.0);
        [st.applied setObject:@(0) forKey:band];
    }
    // ★ 0.9.350：网速条字号 14 → 12，行高 18 → 16，不再居中留一大片空白。
    //   原生 DateInfo 每次刷新都会重写 speedLabel 的 text/attributedText，
    //   这里在每次布局时重新设置字体/颜色/对齐（不是改文本，避免被覆盖）。
    if ([speedLabel isKindOfClass:[UILabel class]]) {
        UILabel *sl = (UILabel *)speedLabel;
        sl.font = [UIFont systemFontOfSize:10.0 weight:UIFontWeightRegular];
        sl.textColor = [UIColor secondaryLabelColor];
        sl.textAlignment = NSTextAlignmentCenter;
        sl.numberOfLines = 1;
        sl.lineBreakMode = NSLineBreakByTruncatingTail;
        CGFloat bw = band ? band.frame.size.width : container.bounds.size.width;
        CGFloat bx = band ? band.frame.origin.x : 0.0;
        CGFloat lh = 14.0;
        CGFloat ly = 5.0;                       // 贴底栏上沿，紧接油价行
        CGFloat y = ([sl superview] == band) ? ly : ((band ? band.frame.origin.y : 0.0) + ly);
        sl.frame = CGRectMake(bx, y, bw, lh);
    }

    // 天气行：定位图标上色 + 城市名跟随设置
    CACBXFixWeatherRow(bubble);

    // 跑马灯边框：开关/尺寸变了在这里同步（描边不参与布局，纯装饰）
    CACBXUpdateRainbow(bubble);

    // ---- 诊断：容器里每个子视图的真实位置（3 秒一次，用来定位「堆叠」到底是谁压谁）
    // ★ 0.9.348：所有行分隔线统一浅灰，并受「行分隔线」开关控制。
    //   原生分隔线是高度 ≤1pt 的 UIView（含系统工具卡内部的），逐条找出来统一处理。
    @try {
        UIColor *sepColor = [UIColor colorWithWhite:0.85 alpha:1.0];  // 统一浅灰
        BOOL sepOn = CACBXSepOn();
        for (UIView *v in container.subviews) {
            if (v == st.sepRow || v.hidden) continue;
            CGFloat h = v.frame.size.height;
            if (h > 0 && h <= 1.1 && v.subviews.count == 0 &&
                [v isKindOfClass:[UIView class]] && ![v isKindOfClass:[UILabel class]]) {
                v.backgroundColor = sepColor;
                v.alpha = 1.0;
                v.hidden = !sepOn;
            }
        }
        // 工具卡内部的分隔线（递归一层）
        for (UIView *card in container.subviews) {
            if (![card isKindOfClass:[UIView class]]) continue;
            for (UIView *v in card.subviews) {
                CGFloat h = v.frame.size.height;
                if (h > 0 && h <= 1.1 && v.subviews.count == 0 &&
                    ![v isKindOfClass:[UILabel class]] && ![v isKindOfClass:[UIImageView class]]) {
                    v.backgroundColor = sepColor;
                    v.alpha = 1.0;
                    v.hidden = !sepOn;
                }
            }
        }
    } @catch (NSException *e) {}

    static NSTimeInterval lastTree = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (bubble.window && now - lastTree > 3.0) {
        lastTree = now;
        NSMutableString *t = [NSMutableString stringWithFormat:@"== 树 sepBase=%.1f shift=%.1f ==\n", sepY, shift];
        NSInteger i = 0;
        for (UIView *s in container.subviews) {
            NSString *txt = @"";
            if ([s isKindOfClass:[UILabel class]]) {
                NSString *v2 = ((UILabel *)s).text;
                txt = v2.length > 26 ? [v2 substringToIndex:26] : (v2 ?: @"");
            }
            [t appendFormat:@"[%02ld] %@ f=%@ h=%d a=%.2f %@\n",
             (long)i++, NSStringFromClass([s class]), NSStringFromCGRect(s.frame),
             s.hidden ? 1 : 0, s.alpha, txt];
        }
        CACBXLog(@"%@", t);
    }
}

#pragma mark - hooks

/// 0.9.377：气泡上岛 —— 把整张卡片水平居中到屏幕中线，箭头也随之指向灵动岛。
/// 只改 left / arrowCenterX，top 沿用原生值，避免破坏原生的触摸命中与动画锚点。
static void CACBXPlaceHook(id self, SEL _cmd, double left, double top, double centerX) {
    if (CACBXIslandBubbleOn()) {
        UIView *v = (UIView *)self;
        CGSize sz = ((CGSize (*)(id, SEL))objc_msgSend)(self, NSSelectorFromString(@"activeSize"));
        CGFloat sw = v.window ? v.window.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
        if (sz.width > 40.0 && sw > sz.width + 20.0) {
            left = (sw - sz.width) / 2.0;
            centerX = sz.width / 2.0;
        }
        CACBXLog(@"上岛定位 left=%.1f top=%.1f arrow=%.1f", left, top, centerX);
    }
    ((void (*)(id, SEL, double, double, double))gCACBXOrigPlace)(self, _cmd, left, top, centerX);
}

/// 0.9.377：双击显示 —— 第一次点只记时间，0.45s 内第二次才放行给原生 toggle。
/// 单击模式完全透传，行为和原版一致。
static void CACBXClockTapHook(id self, SEL _cmd, id recognizer) {
    if (CACBXTapMode() == 1 && [recognizer isKindOfClass:[UIGestureRecognizer class]]) {
        NSInteger state = (NSInteger)((NSInteger (*)(id, SEL))objc_msgSend)(
            recognizer, @selector(state));
        if (state != UIGestureRecognizerStateEnded) return;

        static NSTimeInterval sLastTap = 0;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (sLastTap > 0 && now - sLastTap <= 0.45) {
            sLastTap = 0;
            CACBXLog(@"双击触发：放行");
            if (gCACBXOrigClockTap) ((void (*)(id, SEL, id))gCACBXOrigClockTap)(self, _cmd, recognizer);
            return;
        }
        sLastTap = now;
        CACBXLog(@"双击模式：已记第一次点击，等待第二次");
        return;
    }
    if (gCACBXOrigClockTap) ((void (*)(id, SEL, id))gCACBXOrigClockTap)(self, _cmd, recognizer);
}

static void CACBXLayoutSubviews(id self, SEL _cmd) {
    if (gCACBXOrigLayout) ((void (*)(id, SEL))gCACBXOrigLayout)(self, _cmd);
    UIView *v = (UIView *)self;
    @try { CACBXApplyLayout(v); } @catch (NSException *e) {
        CACBXLog(@"布局异常 %@", e.reason);
    }
    CACBXAttachLongPress(v);

    SEL pres = NSSelectorFromString(@"presentAnimated");
    if ([v respondsToSelector:pres] && v.window != nil) {
        CACBXScheduleFetch();
    }

    if (gCACBXDumpCount >= 2) return;
    if (v.window == nil) return;
    if (v.bounds.size.width < 100 || v.bounds.size.height < 100) return;
    gCACBXDumpCount++;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (v.window == nil) return;
        NSMutableString *out = [NSMutableString string];
        [out appendFormat:@"===== 布局复核 #%ld =====\n", (long)gCACBXDumpCount];
        [out appendFormat:@"frame=%@ bounds=%@\n",
         NSStringFromCGRect(v.frame), NSStringFromCGRect(v.bounds)];
        CACBXState *st = objc_getAssociatedObject(v, kCACBXStateKey);
        [out appendFormat:@"sun=%@ dress=%@ device=%@ holiday=%@\n",
         st.sunRow ? NSStringFromCGRect(st.sunRow.frame) : @"-",
         st.dressRow ? NSStringFromCGRect(st.dressRow.frame) : @"-",
         st.deviceRow ? NSStringFromCGRect(st.deviceRow.frame) : @"-",
         (st.holidayRow && !st.holidayRow.hidden) ? NSStringFromCGRect(st.holidayRow.frame) : @"hidden"];
        UIView *card = CACBXValue(v, @"systemToolsCard");
        UIView *band = CACBXValue(v, @"speedBand");
        UIView *sep  = CACBXValue(v, @"forecastSeparator");
        UIView *sl = CACBXValue(v, @"speedLabel");
        [out appendFormat:@"sep=%.1f card=%@ band=%@ label=%@ labelSuper=%@\n",
         sep ? sep.frame.origin.y : -1,
         card ? NSStringFromCGRect(card.frame) : @"?",
         band ? NSStringFromCGRect(band.frame) : @"?",
         sl ? NSStringFromCGRect(sl.frame) : @"?",
         sl ? NSStringFromClass([sl superview].class) : @"?"];
        [out appendFormat:@"text: sun=%@ | dress=%@ | dev=%@\n",
         st.sunLabel.text ?: @"-", st.dressLabel.text ?: @"-", st.deviceLabel.text ?: @"-"];
        // ★ 只查 preferredSize（我们 hook 的那个）；activeSize 内部会 tail-call
        //   回 preferredSize，这里再调一次只会污染日志，没有价值。
        SEL sPS = NSSelectorFromString(@"preferredSize");
        CGSize ps = ((CGSize (*)(id, SEL))objc_msgSend)(v, sPS);
        [out appendFormat:@"preferred=%.1f delta=%.1f\n", ps.height, CACBXTotalExtra()];
        CACBXLog(@"%@", out);
    });
}

// 重入兜底：万一原实现内部又绕回 preferredSize（activeSize 是 tail-call 回来的），
// 第二次进入时直接返回上次算好的尺寸，绝不再进原实现 —— 否则就是 511 层递归注销。
static __thread int gCACBXSizeDepth = 0;
static __thread CGSize gCACBXSizeCache = {0, 0};
static __thread BOOL gCACBXSizeCached = NO;

static CGSize CACBXPreferredSize(id self, SEL _cmd) {
    // ★★ 0.9.329：这个 hook 里【绝对不能】调用 activeSize / activeCardHeight。
    //   真机崩溃栈（SpringBoard-2026-12-08-094714.ips）是 511 层同一返回地址的
    //   自我递归 → 栈溢出 SIGSEGV → 设备注销。原因是原版 activeSize 的
    //   实现末尾是 tail-call（`b 0x2e420`，不压栈帧），最终又回到 preferredSize；
    //   0.9.328 在这里显式调了 gCACBXOrigActiveSize，于是
    //   preferredSize → activeSize → preferredSize → … 无限循环。
    //   尺寸真源就是 preferredSize 本身（0.9.325 实测加它就变高），
    //   所以：只加一次 delta，其余 getter 一律不 hook。
    if (gCACBXSizeDepth > 0) {
        return gCACBXSizeCached ? gCACBXSizeCache : CGSizeMake(178.0, 320.0);
    }
    gCACBXSizeDepth++;
    CGSize s = ((CGSize (*)(id, SEL))gCACBXOrigPreferredSize)(self, _cmd);
    s.height += CACBXTotalExtra();
    gCACBXSizeCache = s;
    gCACBXSizeCached = YES;
    gCACBXSizeDepth--;
    return s;
}

/// ★ 0.9.339：原生这份「雨情行额外高度」不要了 —— 雨情行的位置和高度都由我们接管
///   （CACBXTotalExtra 里加了 kCACBXRowH），再让原生加一次就会多出一行空白。
static CGFloat CACBXWeatherTrendExtraHeight(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    return 0;
}

#pragma mark - 安装

/// 设置页开关变化 → 立刻清偏好缓存并重排（上岛/触发方式/城市都要即时生效）
static void CACBXPrefsChangedCallback(CFNotificationCenterRef center, void *observer,
                                      CFStringRef name, const void *object,
                                      CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    CACBXPrefsFlush();
    dispatch_async(dispatch_get_main_queue(), ^{
        CACBXPostRowsChanged();
    });
}

static void CACBXTryInstall(void) {
    if (gCACBXInstalled) return;

    Class cls = NSClassFromString(@"DIBubbleView");
    if (!cls) return;

    Method mLayout = class_getInstanceMethod(cls, @selector(layoutSubviews));
    Method mPS = class_getInstanceMethod(cls, NSSelectorFromString(@"preferredSize"));
    if (!mLayout || !mPS) return;

    // ★ 防重复安装：万一本函数被调用两次，method_setImplementation 会把
    //   上一次装进去的 hook 当成「原实现」存下来 → 自我递归。这里先看当前 IMP。
    IMP curPS = method_getImplementation(mPS);
    if (curPS == (IMP)CACBXPreferredSize) { gCACBXInstalled = YES; return; }

    gCACBXOrigLayout        = method_setImplementation(mLayout, (IMP)CACBXLayoutSubviews);
    gCACBXOrigPreferredSize = method_setImplementation(mPS, (IMP)CACBXPreferredSize);

    // 0.9.377：上岛居中 + 单击/双击触发
    Method mPlace = class_getInstanceMethod(cls, NSSelectorFromString(@"placeWithLeft:top:arrowCenterX:"));
    if (mPlace && method_getImplementation(mPlace) != (IMP)CACBXPlaceHook) {
        gCACBXOrigPlace = method_setImplementation(mPlace, (IMP)CACBXPlaceHook);
    }
    Class tapCls = NSClassFromString(@"DIClockTapTarget");
    if (!tapCls) {
        // 0.9.388：类名兜底 —— 在运行时里找带 handleTap: 的 DI* 点击目标类
        int count = objc_getClassList(NULL, 0);
        if (count > 0) {
            Class *all = (Class *)malloc(sizeof(Class) * (size_t)count);
            if (all) {
                count = objc_getClassList(all, count);
                for (int i = 0; i < count; i++) {
                    Class cc = all[i];
                    const char *nm = class_getName(cc);
                    if (!nm) continue;
                    if (strncmp(nm, "DI", 2) != 0) continue;
                    if (class_getInstanceMethod(cc, NSSelectorFromString(@"handleTap:")) &&
                        strstr(nm, "Tap") != NULL) {
                        tapCls = cc;
                        CACBXLog(@"触发方式：兜底找到点击类 %s", nm);
                        break;
                    }
                }
                free(all);
            }
        }
    }
    Method mTap = tapCls ? class_getInstanceMethod(tapCls, NSSelectorFromString(@"handleTap:")) : NULL;
    if (mTap && method_getImplementation(mTap) != (IMP)CACBXClockTapHook) {
        gCACBXOrigClockTap = method_setImplementation(mTap, (IMP)CACBXClockTapHook);
    } else if (!mTap) {
        CACBXLog(@"警告：未找到 DIClockTapTarget，双击触发不可用");
    }

    // activeSize / activeCardHeight 一律不 hook（会与 preferredSize 互相递归）。

    Method mTE = class_getInstanceMethod(cls, NSSelectorFromString(@"weatherTrendExtraHeight"));
    if (mTE) gCACBXOrigTrendExtra = method_setImplementation(mTE, (IMP)CACBXWeatherTrendExtraHeight);

    if (!gCACBXOrigLayout || !gCACBXOrigPreferredSize) return;

    // 多城市轮播：原版没有 sharedInstance，只能在 init / setLatestSnapshot: 时记引用。
    // 这里先试一次，没成也不打紧 —— 每秒 tick 会继续重试。
    CACBXInstallProviderHook();

    static BOOL tickStarted = NO;
    if (!tickStarted) {
        tickStarted = YES;
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
            @try { CACBXTickCityRotation(); } @catch (NSException *e) {}
            // 0.9.380：每秒采样充电状态；插入/拔电瞬间让气泡重新计算高度
            @try {
                BOOL wasCharging = gCACBXChargeIsCharging;
                CACBXSampleChargeOnce();
                if (wasCharging != gCACBXChargeIsCharging) {
                    [gCACBXBubble setNeedsLayout];
                    [gCACBXBubble.superview setNeedsLayout];
                }
                if (CACBXChargeOn() && gCACBXBubble && gCACBXBubble.window) {
                    CACBXState *cs = objc_getAssociatedObject(gCACBXBubble, kCACBXStateKey);
                    if (cs) CACBXRefreshChargeUI(cs);
                }
            } @catch (NSException *e) {}
        }];
        CACBXSampleChargeOnce();   // 立刻采一次，避免首屏全是 0
    }

    gCACBXInstalled = YES;
    CACBXLog(@"%d 胶囊扩展 hook 已安装 extra=%.0f", getpid(), CACBXTotalExtra());
    CACBXScheduleFetch();
    CACBXScheduleOilFetch(NO);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                    CACBXOilRefreshCallback,
                                    CFSTR("com.dev.callassiststatusbar.RefreshOil"),
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                    CACBXDebugPanelCallback,
                                    CFSTR("com.dev.callassiststatusbar.DebugHolidayPanel"),
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                    CACBXDebugSnapshotCallback,
                                    CFSTR("com.dev.callassiststatusbar.DebugSnapshot"),
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                    CACBXDebugBubbleCallback,
                                    CFSTR("com.dev.callassiststatusbar.DebugBubble"),
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                    CACBXDebugDetailCallback,
                                    CFSTR("com.dev.callassiststatusbar.DebugHolidayDetail"),
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                    CACBXPrefsChangedCallback,
                                    CFSTR("com.zhuifeng.dateinfo/Changed"),
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
}

static void CACBXRetry(NSInteger attempt) {
    CACBXTryInstall();
    if (gCACBXInstalled || attempt >= 40) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        CACBXRetry(attempt + 1);
    });
}

void CACBubbleExtraInstallWhenReady(void) {
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    if (![bid isEqualToString:@"com.apple.springboard"]) return;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        CACBXRetry(0);
    });
}


#pragma mark - ★ 0.9.350：油价省份选择（改到 dylib 内实现）

// 之前这段在 CACPrefs.bundle 里，而入口 plist 属于 DateInfoPrefs.bundle：
// Preferences 按 detail=类名 跨 bundle 解析，解析不到就「点了没反应」。
// 现在入口 plist 改成 action=，方法由本 dylib 提供（dylib 注入了 Preferences），
// 类解析与 bundle 归属都不再是问题。

static NSArray<NSString *> *CACBXProvinceNames(void) {
    static NSArray *list = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        list = @[@"北京", @"天津", @"河北", @"山西", @"内蒙古", @"辽宁", @"吉林", @"黑龙江",
                 @"上海", @"江苏", @"浙江", @"安徽", @"福建", @"江西", @"山东", @"河南",
                 @"湖北", @"湖南", @"广东", @"广西", @"海南", @"重庆", @"四川", @"贵州",
                 @"云南", @"西藏", @"陕西", @"甘肃", @"青海", @"宁夏", @"新疆"];
    });
    return list;
}

static NSString *CACBXProvinceCurrentName(void) {
    CFPreferencesAppSynchronize(CFSTR("com.zhuifeng.dateinfo"));
    CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("CACOilProvince"),
                                                    CFSTR("com.zhuifeng.dateinfo"));
    NSString *p = (__bridge NSString *)v;
    if (v) CFRelease(v);
    return ([p isKindOfClass:[NSString class]] && p.length) ? p : @"浙江";
}

static void CACBXProvinceStore(NSString *prov) {
    if (!prov.length) return;
    CFPreferencesSetAppValue(CFSTR("CACOilProvince"),
                             (__bridge CFPropertyListRef)prov,
                             CFSTR("com.zhuifeng.dateinfo"));
    CFPreferencesAppSynchronize(CFSTR("com.zhuifeng.dateinfo"));
    CACBXPrefsFlush();
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.dev.callassiststatusbar.RefreshOil"),
                                         NULL, NULL, YES);
    CACBXLog(@"油价省份已保存：%@", prov);
}

@interface CACBXProvinceVC : UITableViewController <UISearchBarDelegate>
@property (nonatomic, copy) NSArray<NSString *> *shown;
@end

@implementation CACBXProvinceVC

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        self.title = @"选择油价省份";
        _shown = CACBXProvinceNames();
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UISearchBar *bar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 48)];
    bar.placeholder = @"搜索省份";
    bar.delegate = self;
    bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.tableView.tableHeaderView = bar;
    self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)searchText {
    (void)bar;
    NSString *q = searchText ?: @"";
    if (!q.length) {
        self.shown = CACBXProvinceNames();
    } else {
        NSMutableArray *a = [NSMutableArray array];
        for (NSString *p in CACBXProvinceNames()) {
            if ([p rangeOfString:q].location != NSNotFound) [a addObject:p];
        }
        self.shown = [a copy];
    }
    [self.tableView reloadData];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)bar { [bar resignFirstResponder]; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    (void)tv; (void)section;
    return (NSInteger)self.shown.count;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"cacProvCell";
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:cid];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
    if (ip.row < 0 || ip.row >= (NSInteger)self.shown.count) return c;
    NSString *p = self.shown[(NSUInteger)ip.row];
    c.textLabel.text = p;
    c.accessoryType = [p isEqualToString:CACBXProvinceCurrentName()]
                    ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.row < 0 || ip.row >= (NSInteger)self.shown.count) return;
    CACBXProvinceStore(self.shown[(NSUInteger)ip.row]);
    [self.tableView reloadData];
    if (self.navigationController.viewControllers.count > 1) {
        [self.navigationController popViewControllerAnimated:YES];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

@end

/// 入口 plist 是 action=cacOpenOilProvincePicker:，由 DIRootListController 接单。
/// 用 NSObject 分类挂方法，避免编译期依赖 DateInfoPrefs.bundle 里的私有类。
@interface NSObject (CACOilProvinceEntry)
- (void)cacOpenOilProvincePicker:(id)specifier;
@end

@implementation NSObject (CACOilProvinceEntry)

- (void)cacOpenOilProvincePicker:(id)specifier {
    (void)specifier;
    @try {
        if (![self isKindOfClass:[UIViewController class]]) return;
        UIViewController *host = (UIViewController *)self;
        CACBXProvinceVC *vc = [[CACBXProvinceVC alloc] init];
        if (host.navigationController) {
            [host.navigationController pushViewController:vc animated:YES];
        } else {
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
            [host presentViewController:nav animated:YES completion:nil];
        }
        CACBXLog(@"打开油价省份选择页 当前=%@", CACBXProvinceCurrentName());
    } @catch (NSException *e) {
        CACBXLog(@"打开省份页异常 %@", e.reason);
    }
}

@end
