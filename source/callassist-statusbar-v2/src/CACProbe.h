//
//  CACProbe.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.28：系统「功能状态」探针 —— 「跟随系统状态自动显隐」的最后一块拼图。
//
//  ── 为什么需要它（真机截图的结论）────────────────────────────────────────────
//  在这之前，「跟随系统」只有两路依据：
//    ① `_UIStatusBarData` 的 entry（需要宿主状态栏 data 可读）；
//    ② 状态栏视图树里的 item view 关键字（需要宿主子树里有系统原件）。
//  第三方 App 里这两路都可能拿不到；那时旧口径是「一路都拿不到 → 一律画」——
//  于是「跟随系统」等于没开。
//
//  但「蓝牙开没开 / 闹钟设没设 / 耳机接没接 / 音量多大」这些**本来就是可以
//  直接问系统**的，跟状态栏读不读得到毫无关系：
//    · 蓝牙   → `BluetoothManager.connectedDevices`（进程里**已有**这个类时）／音频路由兜底
//    · 耳机电量 → 同上，`BluetoothDevice.batteryLevel*`
//    · 耳机   → `AVAudioSession.currentRoute.outputs` 的 portType（公开 API）
//    · 音量   → `AVAudioSession.outputVolume`（公开 API）
//    · 闹钟   → `AlarmManager/MTAlarmManager.alarms` 里有没有 enabled 的
//    · 方向锁 → `SBOrientationLockManager`
//    · VPN    → `NEVPNManager.connection.status`
//  本文件把这些封装成「三态探针」：1 = 在用 / 0 = 确定不在用 / -1 = 问不到。
//
//  ── 设计约束 ──────────────────────────────────────────────────────────────
//  · ★ v0.9.29 安全整改：**彻底不用 `dlopen`**。
//    上一版为了让探针在任何进程都能用，会主动 dlopen 私有框架（Celestial / MediaExperience /
//    BluetoothManager / MobileTimer / NetworkExtension…）。真机上随即出现
//    「点开设置（com.apple.Preferences）直接闪退」，而这类崩溃是**信号级**的，
//    `@try` 根本抓不到 —— 把一个进程**本来没加载**的私有框架硬塞进去，是这批风险里最大的一条。
//    现在改为：**只认进程里本来就已经注册的类**（`NSClassFromString`）。
//      - 在 SpringBoard（状态栏图标真正显示的地方）这些框架本来就在 → 功能 1:1 保留；
//      - 在别的进程里取不到 → 老老实实回「问不到」，退回 entry / 视图树那条链。
//    「值不值得为一个图标去加载别人的私有框架」的答案是**不值得**。
//  · 探针**只答有把握的**：读不到就回 -1，绝不用「我没看见」冒充「系统没在用」——
//    这条口径与 CACIconInUse 完全一致（宁可多画，不可整条空白）。
//  · 每个探针单独 `@try` 包住（`CACProbeGuarded`）：一个探针抛异常不影响其余。
//  · 每个探针**每进程第一次执行**时前后各留一行痕（CACCrash.h）：
//    万一还有硬崩，日志最后一行就是「开始」却没等到「完成」的那个探针，直接点名，不用猜。
//  · 全部在主线程调用（cacTick 就是主线程）；结果由调用方按 0.5s 缓存。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#include <string.h>
#include <math.h>

#import "CACIconHub.h"
#import "CACCrash.h"        // ★ v0.9.29：探针留痕（崩溃现场定位）

NS_ASSUME_NONNULL_BEGIN

/// 三态：1 = 在用、0 = 确定不在用、-1 = 问不到（未知）
typedef NS_ENUM(NSInteger, CACTri) {
    CACTriUnknown = -1,
    CACTriOff     =  0,
    CACTriOn      =  1,
};

// ── 前置声明（下面几条互相引用：耳机要问路由、蓝牙要问路由兜底、路由读不到要问耳机电量）──
static inline NSArray<NSString *> *_Nullable CACProbeAudioPorts(void);
static inline BOOL      CACProbePortIsBluetooth(NSString *_Nullable t);
static inline BOOL      CACProbePortIsHeadphone(NSString *_Nullable t);
static inline NSInteger CACProbeHeadphonePct(NSString *_Nullable *_Nullable srcOut);
static inline NSString *CACProbeTriText(int8_t tri);   // 汇总处要用，定义在文件末尾

#pragma mark - 私有框架的「温柔」取用

/// 取一个类：**只看进程里本来有没有**（★ v0.9.29：不再 dlopen）。
/// 多给几个路径的那版已删除 —— 主动往宿主进程里加载私有框架＝把宿主的命交给它，
/// 真机上「点开设置就闪退」就是这么来的（详见文件头）。
static inline Class _Nullable CACProbeClass(NSString *name) {
    if (![name isKindOfClass:[NSString class]] || name.length == 0) return nil;
    return NSClassFromString(name);
}

/// 给类发一个无参消息（取单例用）
static inline id _Nullable CACProbeSend0(Class _Nullable cls, NSString *selName) {
    if (!cls) return nil;
    SEL s = NSSelectorFromString(selName);
    if (![cls respondsToSelector:s]) return nil;
    @try { return ((id (*)(id, SEL))objc_msgSend)((id)cls, s); } @catch (NSException *e) {}
    return nil;
}

/// 给实例发一个返回 BOOL 的无参消息
static inline BOOL CACProbeBool(id _Nullable obj, NSString *selName, BOOL * _Nullable ok) {
    if (ok) *ok = NO;
    if (!obj) return NO;
    SEL s = NSSelectorFromString(selName);
    if (![obj respondsToSelector:s]) return NO;
    @try {
        BOOL r = ((BOOL (*)(id, SEL))objc_msgSend)(obj, s);
        if (ok) *ok = YES;
        return r;
    } @catch (NSException *e) {}
    return NO;
}

/// 给实例发一个返回 NSInteger 的无参消息
static inline NSInteger CACProbeInt(id _Nullable obj, NSString *selName, BOOL * _Nullable ok) {
    if (ok) *ok = NO;
    if (!obj) return 0;
    SEL s = NSSelectorFromString(selName);
    if (![obj respondsToSelector:s]) return 0;
    @try {
        NSInteger r = ((NSInteger (*)(id, SEL))objc_msgSend)(obj, s);
        if (ok) *ok = YES;
        return r;
    } @catch (NSException *e) {}
    return 0;
}

/// KVC 取值（挡 NSNull / 抛异常）
static inline id _Nullable CACProbeKV(id _Nullable obj, NSString *key) {
    if (!obj) return nil;
    @try {
        id v = [obj valueForKey:key];
        if ([v isKindOfClass:[NSNull class]]) return nil;
        return v;
    } @catch (NSException *e) {}
    return nil;
}

// ── ★ v0.9.29：探针留痕 + 单条探针的异常兜底 ─────────────────────────────────

/// 一个探针的入口签名（无参、返回三态）
typedef CACTri (^CACProbeBlock)(void);

/// 包住一个探针：抛异常也不外泄，按「问不到」处理。
/// 注意：**只能挡 ObjC 异常**；信号级崩溃（SIGSEGV/SIGILL…）由 CACCrash.h 记录现场。
static inline int8_t CACProbeGuarded(CACProbeBlock _Nullable b) {
    if (!b) return (int8_t)CACTriUnknown;
    @try { return (int8_t)b(); } @catch (NSException *e) { return (int8_t)CACTriUnknown; }
}

/// 「每进程第一次执行该探针」时才写一行痕 —— 低频、且足以定位硬崩点。
/// `slot` 由调用方给出（不同探针用不同槽位），返回 YES 表示这次写了。
static inline BOOL CACProbeTraceOnce(size_t slot, NSString *line) {
    static BOOL done[128];
    if (slot >= 128 || !line) return NO;
    if (done[slot]) return NO;
    done[slot] = YES;
    CACCrashNote(line);
    return YES;
}

#pragma mark - 蓝牙

/// `BluetoothManager` 单例（**进程里已有这个类**才可能取到；取不到返回 nil）。
/// 只试一次并缓存 —— 结果在这一版里不会变（类注册是不可逆的）。
static inline id _Nullable CACProbeBTManager(void) {
    static id cached = nil;
    static BOOL tried = NO;
    if (tried) return cached;
    tried = YES;
    @try {
        Class c = CACProbeClass(@"BluetoothManager");
        if (c) cached = CACProbeSend0(c, @"sharedInstance");
    } @catch (NSException *e) {}
    return cached;
}

/// 已连接的蓝牙设备列表；**nil = 问不到**（≠ 空数组）
static inline NSArray *_Nullable CACProbeBTDevices(void) {
    id m = CACProbeBTManager();
    if (!m) return nil;
    id v = CACProbeKV(m, @"connectedDevices");
    if ([v isKindOfClass:[NSArray class]]) return (NSArray *)v;
    return nil;
}

/// 蓝牙是否「在用」= 有没有已连接的设备（系统的蓝牙图标就是按这个出的）。
/// ★ v0.9.29：先看**公开**的音频路由（进程通用），只有它读不到时才动私有类，
///   并且私有类只认「已加载」——不加载、不 dlopen。
static inline CACTri CACProbeBluetooth(void) {
    // ★ v0.9.69：**先问蓝牙开关本身**。系统状态栏的蓝牙图标是按「开关」出的
    //   （开着就常驻，连没连设备都显示）；旧口径只看「已连接设备 / 蓝牙音频路由」，
    //   于是「蓝牙开着但没连设备」被判不在用 → 开了「显示蓝牙图标」+「跟随系统」
    //   反而看不到。
    //
    // ★ v0.9.75：**改成先读 `powerState`**（真机反馈「蓝牙关掉了图标还在」）。
    //   旧实现按 `powered / isPowered / enabled / isEnabled` 逐个猜 ——
    //   而 `BluetoothManager` 上的 `enabled` 语义是「设备已启用」而不是电源开关，
    //   蓝牙关掉之后它**仍然可能是 YES**，于是探针一直报「在用」。
    //   `powerState` 是蓝牙栈自己的电源枚举：
    //       1 unknown / 2 resetting / 3 unsupported / 4 unauthorized
    //       5 poweredOff / 6 poweredOn
    //   只有 5 / 6 才下结论，其余（含读不到）继续往下用音频路由判断。
    id m = CACProbeBTManager();
    if (m) {
        BOOL ok = NO;
        NSInteger ps = CACProbeInt(m, @"powerState", &ok);
        if (!ok) {
            id v = CACProbeKV(m, @"powerState");
            if ([v respondsToSelector:@selector(integerValue)]) { ok = YES; ps = [v integerValue]; }
        }
        if (ok) {
            if (ps == 5) return CACTriOff;          // poweredOff —— 确定没开
            if (ps == 6) return CACTriOn;           // poweredOn
        }
        // 老系统没有 powerState 时才退回布尔属性（**不再看 enabled / isEnabled**）
        for (NSString *sel in @[@"powered", @"isPowered"]) {
            BOOL ok2 = NO;
            BOOL on = CACProbeBool(m, sel, &ok2);
            if (ok2) return on ? CACTriOn : CACTriOff;
        }
    }
    NSArray<NSString *> *ports = CACProbeAudioPorts();
    if (ports) {                                   // 公开 API 读到了 → 敢下结论
        for (NSString *p in ports) if (CACProbePortIsBluetooth(p)) return CACTriOn;
        return CACTriOff;                          // 没有蓝牙音频端口 = 系统那个图标也不出
    }
    NSArray *devs = CACProbeBTDevices();           // 路由读不到 → 再问设备列表（可能问不到）
    if (devs) return devs.count > 0 ? CACTriOn : CACTriOff;
    return CACTriUnknown;
}

#pragma mark - 音频路由（耳机 / 蓝牙音频）

/// 当前音频输出端口类型列表（`AVAudioSession.currentRoute.outputs[].portType`）；
/// nil = 问不到。**公开 API**，任何进程都能读。
static inline NSArray<NSString *> *_Nullable CACProbeAudioPorts(void) {
    @try {
        Class c = CACProbeClass(@"AVAudioSession");
        id inst = CACProbeSend0(c, @"sharedInstance");
        if (!inst) return nil;
        id route = CACProbeKV(inst, @"currentRoute");
        id outs  = CACProbeKV(route, @"outputs");
        if (![outs isKindOfClass:[NSArray class]]) return nil;
        NSMutableArray<NSString *> *types = [NSMutableArray array];
        for (id port in (NSArray *)outs) {
            id t = CACProbeKV(port, @"portType");
            if ([t isKindOfClass:[NSString class]] && [(NSString *)t length]) [types addObject:t];
        }
        return types;
    } @catch (NSException *e) {}
    return nil;
}

/// 端口类型是不是「蓝牙音频」（A2DP / HFP / LE / 车机）
static inline BOOL CACProbePortIsBluetooth(NSString *_Nullable t) {
    if (![t isKindOfClass:[NSString class]] || t.length == 0) return NO;
    if ([t containsString:@"Bluetooth"]) return YES;
    if ([t isEqualToString:@"CarAudio"]) return YES;
    return NO;
}

/// 端口类型是不是「耳机类」（有线耳机 / 蓝牙音频）
static inline BOOL CACProbePortIsHeadphone(NSString *_Nullable t) {
    if (![t isKindOfClass:[NSString class]] || t.length == 0) return NO;
    if (CACProbePortIsBluetooth(t)) return YES;
    if ([t containsString:@"Headphone"]) return YES;
    if ([t containsString:@"Headset"])   return YES;
    return NO;
}

/// 耳机是否接上了。**以音频路由为准**（这正是系统耳机图标的口径）；
/// 路由问不到时退一步看「蓝牙设备里有没有带电池的」，再问不到就回未知。
static inline CACTri CACProbeHeadphone(void) {
    NSArray<NSString *> *ports = CACProbeAudioPorts();
    if (ports) {
        for (NSString *p in ports) if (CACProbePortIsHeadphone(p)) return CACTriOn;
        return CACTriOff;
    }
    if (CACProbeHeadphonePct(NULL) >= 0) return CACTriOn;
    return CACTriUnknown;
}

/// 蓝牙耳机电量百分比；**-1 = 读不到**（不显示数字，也绝不显示 0%）
static inline NSInteger CACProbeHeadphonePct(NSString * _Nullable *_Nullable srcOut) {
    NSArray *devs = CACProbeBTDevices();
    if (!devs || devs.count == 0) return -1;
    NSInteger best = -1;
    @try {
        for (id d in devs) {
            // 不同机型 / 不同 iOS：电量可能挂在好几个键上（整体 / 左耳 / 右耳 / 充电盒）
            for (NSString *key in @[@"batteryLevel", @"batteryLevelLeft", @"batteryLevelRight",
                                    @"batteryLevelSingle", @"batteryLevelCase"]) {
                id v = CACProbeKV(d, key);
                if (![v respondsToSelector:@selector(doubleValue)]) continue;
                double raw = [v doubleValue];
                NSInteger p = -1;
                if (raw > 0.005 && raw <= 1.0)       p = (NSInteger)lround(raw * 100.0);  // 0~1 比值
                else if (raw > 1.0 && raw <= 100.0)  p = (NSInteger)lround(raw);           // 已是百分数
                if (p > best) best = p;
            }
            if (best > 0) break;   // 第一个有电量的设备就是它（状态栏也只显示一个）
        }
    } @catch (NSException *e) {}
    if (best >= 0 && srcOut) *srcOut = @"蓝牙设备";
    return best;
}

#pragma mark - 音量

/// 系统当前输出音量百分比；**-1 = 读不到**。与状态栏无关，任何进程都能读。
/// ★ v0.9.29：只保留**公开** `AVAudioSession.outputVolume`。
///   上一版先走私有 `AVSystemController -getVolume:forCategory:`（还带 dlopen），
///   但两者取到的是同一个值 —— 为这点收益去碰私有框架不值。
static inline NSInteger CACProbeVolumePct(NSString * _Nullable *_Nullable srcOut) {
    // ★ v0.9.74：先问 `AVSystemController`（**只认进程里已注册的类，不 dlopen**）。
    //   为什么必须加这一路（用户反馈「滑动音量，数值不跟着变」）：
    //   `AVAudioSession.outputVolume` 在**没有活动音频会话**时返回的是缓存值 —— SpringBoard
    //   里恰好常年没有活动会话，于是它永远报一个旧数字。而 AVSystemController 是音量真正的
    //   持有者，`getVolume:forCategory:` 拿到的就是当下这个值。
    //   在 SpringBoard 里这个类本来就在（mediaserverd 客户端），其它进程没有就自动跳过。
    @try {
        Class avsc = CACProbeClass(@"AVSystemController");
        id inst = CACProbeSend0(avsc, @"sharedAVSystemController");
        SEL sel = NSSelectorFromString(@"getVolume:forCategory:");
        if (inst && [inst respondsToSelector:sel]) {
            for (NSString *cat in @[@"Audio/Video", @"Ringtone"]) {
                float f = -1.0f;
                BOOL ok = NO;
                @try {
                    ok = ((BOOL (*)(id, SEL, float *, id))objc_msgSend)(inst, sel, &f, cat);
                } @catch (NSException *e) { ok = NO; }
                if (ok && f >= 0.0f && f <= 1.001f) {
                    if (srcOut) *srcOut = @"AVSystemController";
                    return (NSInteger)lround(f * 100.0);
                }
            }
        }
    } @catch (NSException *e) {}

    @try {
        Class ac = CACProbeClass(@"AVAudioSession");
        id inst = CACProbeSend0(ac, @"sharedInstance");
        id v = CACProbeKV(inst, @"outputVolume");
        if ([v respondsToSelector:@selector(floatValue)]) {
            float f = [v floatValue];
            if (f >= 0 && f <= 1.001) {
                if (srcOut) *srcOut = @"AVAudioSession";
                return (NSInteger)lround(f * 100.0);
            }
        }
    } @catch (NSException *e) {}
    return -1;
}

#pragma mark - 闹钟 / 方向锁 / VPN

/// 有没有「已开启」的闹钟（系统的闹钟图标就是这么来的）。
/// 拿不到闹钟列表 → 未知；拿到了就敢下结论（空 / 全关 = 确定没有）。
static inline CACTri CACProbeAlarm(void) {
    Class cls = CACProbeClass(@"AlarmManager");
    if (!cls) cls = CACProbeClass(@"MTAlarmManager");
    if (!cls) return CACTriUnknown;

    id mgr = CACProbeSend0(cls, @"sharedManager");
    if (!mgr) mgr = CACProbeSend0(cls, @"sharedInstance");
    if (!mgr) return CACTriUnknown;

    // ★ v0.9.69：不同 iOS 版本上列表属性名不一致（alarms / activeAlarms / enabledAlarms），
    //   逐个试，读到哪个算哪个。
    id alarms = nil;
    for (NSString *k in @[@"alarms", @"activeAlarms", @"enabledAlarms", @"scheduledAlarms"]) {
        id v = CACProbeKV(mgr, k);
        if ([v isKindOfClass:[NSArray class]]) { alarms = v; break; }
    }
    if (![alarms isKindOfClass:[NSArray class]]) return CACTriUnknown;

    // 注意：**读不出来 ≠ 没开**。列表里有闹钟却一个 enabled 都读不到时，只能回「未知」——
    // 否则「跟随系统」会把用户的闹钟图标永久藏掉（那是本项目最不能犯的错）。
    BOOL anyReadable = NO;
    for (id a in (NSArray *)alarms) {
        BOOL ok = NO;
        BOOL on = CACProbeBool(a, @"isEnabled", &ok);
        if (!ok) on = CACProbeBool(a, @"enabled", &ok);
        if (!ok) {                                   // 也可能是 NSNumber（KVC 兜底）
            id v = CACProbeKV(a, @"enabled");
            if ([v respondsToSelector:@selector(boolValue)]) { ok = YES; on = [v boolValue]; }
        }
        if (ok) { anyReadable = YES; if (on) return CACTriOn; }
    }
    if (!anyReadable && [(NSArray *)alarms count] > 0) return CACTriUnknown;
    return CACTriOff;                                 // 空列表 / 全部明确关着 → 确定没有
}

/// 方向锁是否打开
static inline CACTri CACProbeRotationLock(void) {
    Class c = CACProbeClass(@"SBOrientationLockManager");
    id m = CACProbeSend0(c, @"sharedInstance");
    if (!m) return CACTriUnknown;
    for (NSString *sel in @[@"isUserLocked", @"lockOverrideEnabled", @"isLocked"]) {
        BOOL ok = NO;
        BOOL r = CACProbeBool(m, sel, &ok);
        if (ok) return r ? CACTriOn : CACTriOff;
    }
    return CACTriUnknown;
}

/// VPN 是否处于「已连接 / 正在连」—— 系统 VPN 图标的口径
static inline CACTri CACProbeVPN(void) {
    Class c = CACProbeClass(@"NEVPNManager");
    id m = CACProbeSend0(c, @"sharedManager");
    if (!m) return CACTriUnknown;
    id conn = CACProbeKV(m, @"connection");
    if (!conn) return CACTriUnknown;
    id st = CACProbeKV(conn, @"status");
    if (![st respondsToSelector:@selector(integerValue)]) return CACTriUnknown;
    // NEVPNStatus：0 invalid / 1 disconnected / 2 connecting / 3 connected / 4 reasserting / 5 disconnecting
    NSInteger s = [st integerValue];
    if (s == 2 || s == 3 || s == 4) return CACTriOn;
    if (s == 0 || s == 1 || s == 5) return CACTriOff;
    return CACTriUnknown;
}

#pragma mark - 汇总

/// 把「每个图标定义」的探针结论填进 out（长度必须 ≥ CACIconDefCount()）。
/// 没写到的条目保持 -1（未知）—— 那几条仍然走原有的 entry / 视图树那条链。
/// ★ v0.9.29：每条探针各自 `@try` + **每进程首次执行前后留痕**（定位硬崩点的唯一手段）。
static inline void CACProbesFill(int8_t * _Nullable out, size_t n) {
    if (!out) return;

    const CACIconDef *defs = CACIconDefs();
    size_t cnt = CACIconDefCount();
    for (size_t i = 0; i < n; i++) out[i] = (int8_t)CACTriUnknown;

    for (size_t i = 0; i < n && i < cnt; i++) {
        const char *ident = defs[i].ident;
        if (!ident) continue;

        // 留痕槽位：i*2 = 「开始」、i*2+1 = 「完成」（128 个槽位够 64 条定义）
        size_t slotBegin = i * 2, slotDone = i * 2 + 1;
        CACProbeTraceOnce(slotBegin, [NSString stringWithFormat:@"探针[%lu] %s 开始",
                                      (unsigned long)i, ident]);

        int8_t r = (int8_t)CACTriUnknown;
        if      (strcmp(ident, "bluetooth") == 0) r = CACProbeGuarded(^CACTri{ return CACProbeBluetooth(); });
        else if (strcmp(ident, "headphone") == 0) r = CACProbeGuarded(^CACTri{ return CACProbeHeadphone(); });
        else if (strcmp(ident, "alarm")     == 0) r = CACProbeGuarded(^CACTri{ return CACProbeAlarm(); });
        else if (strcmp(ident, "rotlock")   == 0) r = CACProbeGuarded(^CACTri{ return CACProbeRotationLock(); });
        else if (strcmp(ident, "vpn")       == 0) r = CACProbeGuarded(^CACTri{ return CACProbeVPN(); });
        else if (strcmp(ident, "volume")    == 0) {
            NSInteger v = CACProbeVolumePct(NULL);
            // ★ v0.9.69：读到就算在用（含 0）。音量和开关不一样——它恒有一个值，
            //   用户打开「显示音量图标」+「跟随系统」时，不能因为此刻音量为 0 就消失。
            r = (v < 0) ? (int8_t)CACTriUnknown : (int8_t)CACTriOn;
        }
        out[i] = r;

        CACProbeTraceOnce(slotDone, [NSString stringWithFormat:@"探针[%lu] %s 完成 = %@",
                                     (unsigned long)i, ident, CACProbeTriText(r)]);
    }
}

/// 三态 → 中文（诊断用）
static inline NSString *CACProbeTriText(int8_t tri) {
    return (tri == 1) ? @"在用" : (tri == 0 ? @"不在用" : @"问不到");
}

NS_ASSUME_NONNULL_END
