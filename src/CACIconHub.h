//
//  CACIconHub.h
//  CallAssistStatusBar v2
//
//  状态栏「系统图标条」的**单一来源**：图标定义表 + 状态判定 + 布局计算。
//
//  ★ 为什么要有这个文件（v0.9.17 重构）
//    旧实现有两个结构性毛病，导致「闹钟 / 方向锁 / VPN 根本不显示」和
//    「只有回桌面才看得见，进 App 就没」：
//      ① 素材名拼错：System/ 目录里的素材叫 `Alarm.png`，
//         而加载器统一按 `Black_Alarm.png` / `Color_Alarm.png` 找 → 永远 nil。
//      ② 状态来源错：靠**遍历状态栏视图树**找「系统当前可见的 item view」再照着重画。
//         系统没画（或视图树形态变了 / 在 App 进程里拿不到）时，我们也就画不出来。
//    现在改成：
//      · 状态优先读 `_UIStatusBarData` 的 entry（`alarmEntry` / `vpnEntry` /
//        `rotationLockEntry` / `locationEntry` / `quietModeEntry` / `bluetoothEntry` …），
//        视图树只做兜底 —— 与「系统这一帧画没画」彻底解耦；
//      · 素材按真实文件名加载；
//      · 布局是纯函数，可以在宿主机/模拟器里直接断言（见 §6.46 / §6.49）。
//
//  ★ 设备事实（模拟器 iOS 16.4 实测，见 analysis 记录）
//    · `_UIStatusBarData` 有 39 个 entry 属性，全部继承 `_UIStatusBarDataEntry`，
//      该基类有 `enabled`（getter `isEnabled`）→ **统一用 enabled 判断开关**。
//    · `existingEntryKeys`（NSSet）给出「这一帧真的存在的 entry」→ 用它区分
//      「系统明确告诉你它是关的」与「系统压根没提供这个键」。
//    · 刘海几何不用猜：`_UIStatusBar.visualProvider`（`_UIStatusBarVisualProvider_FixedSplit`
//      及其子类）实现了 `-notchSize`（CGSize）与 `-notchRect`（CGRect）。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <math.h>
#include <stdlib.h>

NS_ASSUME_NONNULL_BEGIN

/// 一个系统图标的完整定义（**唯一真源**：偏好键、素材、颜色、数据来源、默认值都在这里）
typedef struct CACIconDef {
    const char *ident;      ///< 规范标识（「已绘制」上报给 CACIconFilter 用的键）
    const char *hideKey;    ///< 偏好键：开 = 把系统那个图标藏掉、且**不**重画
    const char *showKey;    ///< 偏好键：关 = 不显示；开 = 在我们的图标条里画出来（彩色）
    const char *asset;      ///< System/ 下的素材文件名，NULL = 只藏不画
    uint32_t    color;      ///< 彩色图标的颜色 0xRRGGBB
    const char *entryKey;   ///< _UIStatusBarData 的 entry 名，NULL = 没有对应 entry
    const char *mode;       ///< 判定方式："bool" | "location" | "headphone" | "volume" | "battery" | "temp"
    const char *kws;        ///< 视图树兜底的 identifier 关键字（',' 分隔）
    BOOL        defaultOn;  ///< ★ showKey **没写过**时的默认值。必须与面板 plist 的
                            ///<   DefaultValue 一致 —— 由 tools/linticon.py 在打包前核对。
                            ///<   以前代码里写死 `def:YES`、面板里写 `false`，两边各说各话：
                            ///<   面板显示「关」而代码当「开」，是「开关状态与图标不一致」的经典来源。
    const char *symbol;     ///< ★ v0.9.21：**素材加载不到时的 SF Symbol 兜底**（多个候选用 ',' 分隔，
                            ///<   NULL = 没有兜底）。为什么需要它：
                            ///<   素材在主题目录里，而主题目录**可能整个找不到**（以前路径写死成
                            ///<   非 rootless 的 /Library/...，本包却装在 /var/jb/...）——
                            ///<   那种情况下「显示闹钟图标」打开后**什么都画不出来**，且毫无提示。
                            ///<   有了它，素材缺失时改用系统自带符号画，功能不会变成「开关失灵」。
                            ///<   SF Symbol 是矢量的，缩放到任意尺寸都不糊，颜色由 tintColor 决定。
    BOOL        small;      ///< ★ v0.9.22：是不是「**小图标**」（指示类：闹钟 / 静音 / 锁定 /
                            ///<   蓝牙 / 定位 / VPN / 专注 / 耳机 / 音量）。用户原话：
                            ///<   「小图标如闹钟、耳机电量图标小一些」——
                            ///<   这些指示图标在原版状态栏里本来就比 电量 / 温度 **小一圈**，
                            ///<   旧实现把它们全按「图标高度」画成一样大，于是看着又粗又挤。
                            ///<   高度倍率取面板的 iconSmallScale（默认 0.78）。
                            ///<   电池 / 温度（程序化）**不属于**小图标：它们要和原版电量同尺寸。
} CACIconDef;

/// 图标条里会出现哪些图标、按什么顺序排（左上角从左到右）
static inline const CACIconDef *CACIconDefs(void) {
    static const CACIconDef kDefs[] = {
        // ident            hideKey                  showKey                     asset                      color      entryKey             mode          kws                            defaultOn  symbol（素材缺失时的 SF Symbol 兜底）          small（指示类小图标）
        // ★ v0.9.20 默认值口径（用户反馈「开关开了却看不到」的收口）：
        //   默认只开「用户点名要的」+「他截图里出现的」：闹钟 / 方向锁 / VPN / 蓝牙 / 电池 / 温度。
        //   其余（定位 / 勿扰 / 耳机 / 静音 / 音量）默认**关** —— 它们是「状态型」，
        //   常显反而误导（没戴耳机却画个耳机），要用的人打开就一定生效（见 CACIconShouldDraw）。
        // ★ v0.9.21：**每一行都补了 symbol 兜底**。原因见结构体里 symbol 的注释 ——
        //   主题目录一旦找不到（rootless 路径写错就会这样），以前整条图标条是「静默空白」，
        //   现在退化成系统符号照画，用户至少能看到「开关起了作用」。
        // ★ v0.9.22：追加第 11 列 `small`（**只能往末尾追加**，中间插列会让所有老列号串位）。
        //   9 个指示类图标 = YES（按 iconSmallScale 缩一圈），电池 / 温度 = NO。
        { "location",  "HideLocationIcon",     "isShowSystemlocation",       "Location.png",    0x2E9BFF,  "locationEntry",     "location",  "location",                     NO,  "location.fill,location",             YES },
        { "alarm",     "HideAlarmIcon",        "isShowSystemAlarmIcon",      "Alarm.png",       0xFF9F0A,  "alarmEntry",        "bool",      "alarm",                        YES, "alarm.fill,alarm",                   YES },
        { "rotlock",   "HideRotationLockIcon", "isShowSystemLockIcon",       "RotationLock.png",0xFF453A,  "rotationLockEntry", "bool",      "rotationlock,orientationlock",  YES, "lock.rotation,lock.fill,lock",       YES },
        { "vpn",       "HideVPNIcon",          "isShowSystemVPNIcon",        "VPN.png",         0x30D158,  "vpnEntry",          "bool",      "vpn",                          YES, "lock.shield.fill,shield.fill",       YES },
        { "focus",     "HideFocusIcon",        "isShowSystemQuietIcon",      "QuietMode.png",   0xBF5AF2,  "quietModeEntry",    "bool",      "focus,quiet,donot",            NO,  "moon.fill,moon",                     YES },
        { "bluetooth", "HideBluetoothIcon",    "isShowSystemBluetoothIcon",  "Bluetooth.png",   0x0A84FF,  "bluetoothEntry",    "bool",      "bluetooth",                    YES, "bolt.horizontal.fill,bolt.horizontal", YES },
        { "headphone", "HideHeadphoneIcon",    "isShowSystemHeadphones",     "BTHeadphones.png",0x30D158,  "bluetoothEntry",    "headphone", "headphone,headset",            NO,  "headphones",                         YES },
        { "mute",      "HideMuteIcon",         "isShowSystemMuteIcon",       "Mute.png",        0xFF9F0A,  NULL,                "bool",      "mute",                         NO,  "speaker.slash.fill,speaker.slash",   YES },
        // ★ v0.9.70：颜色由 0xFFFFFF 改成**青蓝** —— 用户反馈「开启彩色模式不是彩色的」。
        //   白色在深底/浅底状态栏上跟「随系统」档几乎一样，看不出「彩色」这个开关起了作用。
        { "volume",    NULL,                   "isShowSystemVolume",         "Volume.png",      0x64D2FF,  "volumeEntry",       "volume",    "volume",                       NO,  "speaker.wave.2.fill,speaker.wave.2", YES },

        // ★ v0.9.18 新增：电池 / 温度。
        //   这两个**没有素材文件**（asset = NULL），由 CACIconThemeView 用 Core Graphics
        //   现画：电池 = 圆角框 + 按电量填充 + 可选百分比；温度 = 温度计 + 「41.4°」文字。
        //   所以它们**不能**进「素材必须存在」那条断言，也不能走素材加载路径
        //   （判定统一用 CACIconIsProcedural()）。
        //   两者的 entryKey 只为 CACIconFilter 服务：电池挂在 `batteryEntry` 上，
        //   这样我们画了电池图标时系统原件会同步让位，不会出现两个电量。
        //   ★ v0.9.27：small 由 NO 改成 **YES** —— 用户要求「电池 / 温度与其它图标大小统一、
        //   排在图标行最末」。于是让它们跟指示类图标一起按 iconSmallScale 缩放，整行尺寸一致
        //   （以前固定 1.0，比小图标大一圈，图标一多就像被「覆盖」）。
        { "battery",   "HideBatteryIcon",      "isShowSystemBatteryIcon",    NULL,              0x34C759,  "batteryEntry",      "battery",   "battery",                      YES, NULL,                                 YES },
        { "temp",      NULL,                   "isShowSystemTempIcon",       NULL,              0xFF9F0A,  NULL,                "temp",      "temperature",                  YES, NULL,                                 YES },

        { NULL, NULL, NULL, NULL, 0, NULL, NULL, NULL, NO, NULL, NO },   // ★ 哨兵：CACIconDefCount() 靠它数行，别删
    };
    return kDefs;
}

/// 表里有几条定义。
///
/// ★ v0.9.18 改成**扫哨兵**而不是写死数字：以前是 `return 9;`，新增一行忘了改这里
///   就会静默少算一条（新图标永远不显示，且编译期毫无提示）。这类「改一处忘另一处」
///   在本项目已经咬过人（§6.52 同一语义散两处），所以让它自洽。
static inline size_t CACIconDefCount(void) {
    const CACIconDef *d = CACIconDefs();
    size_t n = 0;
    while (d[n].ident) n++;
    return n;
}

/// 是不是「程序化绘制」的图标（没有素材文件，由代码画）
static inline BOOL CACIconIsProcedural(const CACIconDef *d) {
    if (!d || !d->mode) return NO;
    return strcmp(d->mode, "battery") == 0 || strcmp(d->mode, "temp") == 0;
}

/// 是不是「按行高缩放的小图标」。
/// ★ v0.9.22：指示类（闹钟 / 静音 / 锁定 / 蓝牙 / 定位 / VPN / 专注 / 耳机 / 音量）为 YES。
/// ★ v0.9.27：程序化图标（电池 / 温度）**也归入此列**（定义表 small 改成 YES）——
///   用户要求「电池 / 温度与其它图标大小统一、排在图标行最末」。以前它们固定 1.0，
///   比小图标大一圈，图标一多整行看着就像被「覆盖 / 错位」。
static inline BOOL CACIconIsSmall(const CACIconDef *d) {
    if (!d) return NO;
    return d->small;
}

/// 小图标缩放倍率的合法区间（面板步进器的 min/max 必须与它一致，见 linticon.py）。
static inline CGFloat CACSmallScaleClamp(CGFloat v) {
    if (!(v > 0.01) || !isfinite(v)) return 0.78;   // 没写过 / 非法 → 默认
    if (v < 0.50) return 0.50;
    if (v > 1.20) return 1.20;
    return v;
}

/// 某个图标在图标条里的**高度倍率**（1.0 = 与「图标高度」同高）
static inline CGFloat CACIconHeightFactor(const CACIconDef *d, CGFloat smallScale) {
    return CACIconIsSmall(d) ? CACSmallScaleClamp(smallScale) : 1.0;
}

/// 取某个 ident 在下标表里的位置，找不到返回 -1
static inline NSInteger CACIconIndexForIdent(NSString *ident) {
    const CACIconDef *d = CACIconDefs();
    for (size_t i = 0; i < CACIconDefCount(); i++) {
        if (ident && [ident isEqualToString:[NSString stringWithUTF8String:d[i].ident]]) return (NSInteger)i;
    }
    return -1;
}

/// 取某个 ident 的定义，找不到返回 NULL
static inline const CACIconDef *_Nullable CACIconDefForIdent(NSString *ident) {
    NSInteger i = CACIconIndexForIdent(ident);
    if (i < 0) return NULL;
    return &CACIconDefs()[(size_t)i];
}

/// 由 data entry 名反查 ident 下标（多个 ident 共用一个 entry 时取表里靠前的那个）
static inline NSInteger CACIconIndexForEntryKey(NSString *entryKey) {
    if (entryKey.length == 0) return -1;
    const CACIconDef *d = CACIconDefs();
    for (size_t i = 0; i < CACIconDefCount(); i++) {
        if (d[i].entryKey && [entryKey isEqualToString:[NSString stringWithUTF8String:d[i].entryKey]]) return (NSInteger)i;
    }
    return -1;
}

/// 关键字是否命中这条定义的 kws（逗号分隔）
static inline BOOL CACIconKeywordsHit(const CACIconDef *d, NSString *lower) {
    if (!d || !lower || lower.length == 0 || !d->kws) return NO;
    NSString *all = [NSString stringWithUTF8String:d->kws];
    for (NSString *kw in [all componentsSeparatedByString:@","]) {
        if (kw.length && [lower containsString:kw]) return YES;
    }
    return NO;
}

#pragma mark - 程序化图标的外观（纯函数，宿主机可断言）

/// 电池填充色：充电 = 绿；否则 ≤20% 红、≤40% 黄、其余绿。
static inline uint32_t CACBatteryFillColor(NSInteger pct, BOOL charging) {
    if (charging) return 0x30D158;
    if (pct <= 20) return 0xFF3B30;
    if (pct <= 40) return 0xFFD60A;
    return 0x34C759;
}

/// 温度分档色（℃）：读不到 = 灰、<35 绿、35~39.9 橙、≥40 红。
/// 13 Pro Max 边充边用时就在 40 ℃ 上下 → 正好是「要能一眼看出状态」的那一段。
static inline uint32_t CACTempColor(double t) {
    if (!(t > 0.5)) return 0x8E8E93;
    if (t < 35.0) return 0x30D158;
    if (t < 40.0) return 0xFF9F0A;
    return 0xFF3B30;
}

/// 温度文字（**nil = 读不到，调用方应直接跳过这个图标**，不要画成 0.0°）。
/// 只认 1~120 ℃ 这个物理合理区间；小数一位，带「°」，与原版 DW token 观感一致。
static inline NSString *_Nullable CACTempText(double t) {
    if (!(t > 0.5) || t > 120.0) return nil;
    return [NSString stringWithFormat:@"%.1f°", t];
}

#pragma mark - 状态判定

/// `_UIStatusBarData` 某个 entry 的读数：-1 = 未知（系统没提供该键），0 = 关，1 = 开。
/// 之所以要「未知」这一档：entry 为 nil 既可能是「关」，也可能是「系统这一版没有」。
static inline NSInteger CACEntryTri(id _Nullable data, const char *entryKey) {
    if (!data || !entryKey) return -1;
    @try {
        NSString *key = [NSString stringWithUTF8String:entryKey];
        id entry = nil;
        @try { entry = [data valueForKey:key]; } @catch (NSException *e) { entry = nil; }

        // 正向信号：entry 自己说 enabled = YES，那一定是「开」，不管别的。
        // 走 KVC 而不是指定选择器 —— 实测 `_UIStatusBarDataEntry` 的 property 是
        // `enabled`（G isEnabled，getter 叫 isEnabled），而替身类可能只实现 `enabled`；
        // KVC 两种都能命中，少一个「换个类就静默失效」的坑。
        if (entry) {
            @try {
                id v = [entry valueForKey:@"enabled"];
                if ([v respondsToSelector:@selector(boolValue)] && [v boolValue]) return 1;
            } @catch (NSException *e) {}
        }

        // 反向信号只有「系统明确给出了这个键」时才可信
        id keys = nil;
        @try { keys = [data valueForKey:@"existingEntryKeys"]; } @catch (NSException *e) { keys = nil; }
        if ([keys isKindOfClass:[NSSet class]]) {
            if ([(NSSet *)keys containsObject:key]) return 0;   // 在集合里但 enabled=NO → 权威的「关」
            return -1;                                          // 不在集合里 → 未知，交给视图树兜底
        }
        if (entry) return 0;    // 没有 existingEntryKeys 可用时，退回「entry 存在但没开 = 关」
    } @catch (NSException *e) {}
    return -1;
}

/// ★ v0.9.26：数据源（`_UIStatusBarData`）这一帧到底**可不可信**。
///
///   为什么必须有这一档（用户反馈「跟随系统状态自动显隐还是没生效」的根因）：
///     · v0.9.25 把「未知」一律当「在用」→ 于是只要数据源取不到 / 某个 entry 没登记，
///       每个图标都判「在用」→ 跟随系统一打开，**一个都不藏**，看起来就是「开关没反应」。
///     · 老实现（v0.9.24 及以前）把「未知」当「不在用」→ 数据源一取不到，整条空白。
///     · 两个极端都错，是因为「未知」被当成了一个答案。真正要分的是**两种不同的「未知」**：
///         ① 数据源**压根没读到**（data 为 nil / existingEntryKeys 不可读或为空）
///            → 我们什么都没看见，此时不该拿「没看见」当「系统没在用」→ 交回上层（画）。
///         ② 数据源**读到了**（existingEntryKeys 是一个非空集合），只是这个 entry
///            不在其中 → 系统在「知道自己在管什么」的前提下没登记它 = **真的没在用** → 不画。
///   判据取「existingEntryKeys 非空」而不是「非 nil」：空集多半是状态栏还没填数据的中间态，
///   把它当可信会在启动瞬间把所有图标清空 —— 那不是我们要的。
static inline BOOL CACDataUsable(id _Nullable data) {
    if (!data) return NO;
    @try {
        id keys = [data valueForKey:@"existingEntryKeys"];
        if ([keys isKindOfClass:[NSSet class]] && [(NSSet *)keys count] > 0) return YES;
    } @catch (NSException *e) {}
    return NO;
}

/// 该条目当前是否「正在使用中」（= 应该出现在图标条里）
///
///   data       : `_UIStatusBarData`，可为 nil
///   visibleKw  : 视图树里找到的 identifier/类名（小写），兜底用；可为 nil
///   probes     : ★ v0.9.28：系统功能状态探针（索引 = 定义表下标；1 在用 / 0 不在用 / -1 未知）。
///                长度需 ≥ CACIconDefCount()，可为 NULL（= 全未知，退回老口径）。
///                见 CACProbe.h —— 它是「跟随系统」最硬的一路数据源：蓝牙有没有连、
///                闹钟有没有设、耳机接没接、音量大不大，这些**根本不需要状态栏**。
static inline BOOL CACIconInUse(size_t idx, id _Nullable data,
                                NSSet<NSString *> *_Nullable visibleKw,
                                NSSet<NSString *> *_Nullable liveEntries,
                                const int8_t *_Nullable probes) {
    const CACIconDef *d = CACIconDefs();
    if (idx >= CACIconDefCount() || !d) return NO;
    const CACIconDef *def = &d[idx];

    BOOL entrySaysOn = NO;
    BOOL entryAuthoritative = NO;

    if (def->entryKey) {
        NSInteger tri = CACEntryTri(data, def->entryKey);
        if (tri == 1) { entrySaysOn = YES; entryAuthoritative = YES; }
        else if (tri == 0) {
            // ★ v0.9.70：闹钟这条回到「**entry 的关为准**」，但留一个例外。
            //
            //   经过两轮真机反馈，事实是两边都不能一概而论：
            //     · v0.9.68 及以前：把 alarmEntry 的「关」当权威 → 用户「闹钟开着也不显示图标」；
            //     · v0.9.69：反过来完全不信「关」→ 用户「闹钟全关却一直显示图标」（本轮反馈）。
            //   正确的口径：
            //     ① 探针（AlarmManager / MTAlarmManager）在上游已经先跑过 —— 它能给
            //        「确定在用 / 确定不在用」时，根本走不到这里；
            //     ② 走到这里 = 探针**问不到**（该进程没加载 MobileTimer）→ 这时唯一
            //        还能参考的就是 alarmEntry 与视图树：
            //          · 系统视图树里确实有闹钟项 → 系统自己在画 → 画；
            //          · 否则按 alarmEntry 的「关」处理 → 不画。
            //   这样「闹钟全关」不会再出现幽灵图标；而「闹钟开着」只要系统愿意画
            //   （视图树里有），我们照样跟着画。
            BOOL isAlarm = (def->entryKey && strcmp(def->entryKey, "alarmEntry") == 0);
            if (!isAlarm) {
                entryAuthoritative = YES;
            } else {
                BOOL viewShows = NO;
                NSSet<NSString *> *vk = visibleKw ?: [NSSet set];
                for (NSString *kw in vk) {
                    if (kw.length && CACIconKeywordsHit(def, kw)) { viewShows = YES; break; }
                }
                if (viewShows) entrySaysOn = YES;      // 系统正在画 → 跟着画
                else           entryAuthoritative = YES; // 否则以 entry 的「关」为准
            }
        }
    }

    // 程序化图标（电池 / 温度）是**常驻**的：只要开关打开就该在。
    //
    // ★ 这里绝不能退回「看 entry 的 enabled」：系统在「不显示电量百分比」那一档
    //   也会把 batteryEntry 的 enabled 置 NO，拿它判「系统在不在用电池」必然误判，
    //   用户看到的就是「电池图标死活不显示」。温度更是压根没有对应 entry。
    if (CACIconIsProcedural(def)) return YES;

    // ★ v0.9.76：**「data 说关」是硬闸门，压过 live 记录与探针**。
    //
    //   真机日志（tree-SpringBoard.txt 2026-10-23 02:01）暴露的漏洞：
    //   `liveEntries` 的每条记录有 **60 秒**寿命，而系统只在「状态变化时」才会
    //   拿 item 问一遍 `canEnableDisplayItem:fromData:`。用户关掉蓝牙 / 闹钟之后，
    //   「开」的记录还能活到 60 秒 —— 这 60 秒里我们照画，系统那边早就把它藏了，
    //   用户看到的就是「关掉了图标还在」。探针同理：MTAlarmManager /
    //   BluetoothManager 读的都是缓存。
    //
    //   而 `_UIStatusBarData` 的 `entry.enabled` 是**系统这一帧真正喂给 item 的数据**，
    //   它说关就是关。v0.9.74 只把它用在「闹钟」一条上，蓝牙 / 方向锁 / VPN / 专注
    //   会踩同一个坑，所以提到最前面，对**所有 bool 型定义**统一生效。
    //   只挡「权威的关」：tri == -1（可信数据里根本没这个 key）不挡，避免误杀。
    if (def->entryKey && (!def->mode || strcmp(def->mode, "bool") == 0) &&
        CACDataUsable(data) && CACEntryTri(data, def->entryKey) == 0) {
        return NO;
    }

    // ★ v0.9.75：**「系统这一刻自己要画什么」= 第一判据**（双向，不再只补「在」）。
    //
    //   来源：`canEnableDisplayItem:fromData:` 钩子（CACIconFilter 里采集）。
    //   系统每次刷新状态栏都会拿着**它自己的 data** 把每个 indicator item 问一遍，
    //   我们把这句「要不要显示」先记下来，再决定要不要藏 —— 这是整条判定链里
    //   唯一直接来自系统渲染决策的信号。
    //
    //   为什么要压过 entry / 探针（两轮真机反馈的根因）：
    //     · `alarmEntry.enabled` 有时在「闹钟全关」之后仍是 YES（系统数据滞后）；
    //     · `MTAlarmManager.alarms` / `BluetoothManager` 更是缓存 ——
    //       在「时钟」里关掉闹钟、控制中心关掉蓝牙之后仍会报「在用」，
    //       旧版探针优先时就会画出幽灵图标（v0.9.73 / v0.9.74 都没修掉）。
    //   现在：系统说画 → 画；系统这一轮问了 >=3 个 item 却独独没问它 → 不画。
    //   集合为空（一个 item 都没问过）说明钩子没生效 / 不是状态栏进程 → 跳过，
    //   继续走老链路，绝不会因此把图标全藏掉。
    if (liveEntries.count >= 3 && def->entryKey &&
        (!def->mode || strcmp(def->mode, "bool") == 0)) {
        NSString *ek = [NSString stringWithUTF8String:def->entryKey];
        if (ek) {
            if ([liveEntries containsObject:ek]) return YES;
            return NO;                                  // 系统没画它 → 我们也不画
        }
    }

    // ★ v0.9.74：闹钟「系统状态栏数据可信时，以它为准」—— 压过探针的误报。
    //
    //   用户反馈（原话）：「系统并没有开启闹钟，随系统启动的时候顶部图标居然有」。
    //   根因：SpringBoard 里的 `MTAlarmManager.alarms` 是**缓存**，
    //   在「时钟」里关掉闹钟后它不一定马上刷新；探针读到旧的 `isEnabled=YES`
    //   → 返回 1 → 下面探针分支直接 return YES → 幽灵闹钟图标。
    //   而 `_UIStatusBarData.alarmEntry` 是系统**这一刻**要不要画闹钟图标的状态：
    //   本进程能读到 data（CACDataUsable）时，它就是权威，探针只作兜底。
    //   两个方向都收口：它说没有 → 不画；它说有 → 画（不会被探针的 0 误杀）。
    if (def->entryKey && strcmp(def->entryKey, "alarmEntry") == 0 && CACDataUsable(data)) {
        NSInteger t = CACEntryTri(data, def->entryKey);
        // 1 = 系统这一刻确实要显示闹钟；0 = 明确关着；-1 = 可信数据里根本没这个键
        // （= 系统没在管闹钟）—— 后两种都不画。只有「明确开着」才画。
        return (t == 1) ? YES : NO;
    }

    // ★ v0.9.28：**先问系统功能状态探针** —— 有定论就直接用它，不再依赖状态栏。
    //
    //   为什么把它排在 entry / 视图树之前（真机根因）：
    //     前两路都建立在「本进程能读到状态栏」这个前提上，第三方 App 里经常不成立；
    //     而「蓝牙连没连 / 闹钟设没设 / 耳机接没接 / 音量多大」是**系统级事实**，
    //     通过 BluetoothManager / AlarmManager / AVAudioSession 在任何进程都能直接问到，
    //     且它是「系统这一刻到底在用什么」的**真身**（不是间接推断）。
    //   1 = 探针确认在用 → 画；0 = 探针确认不在用 → 不画；-1 = 问不到 → 落到下面那条链。
    //   探针只答有把握的（见 CACProbe.h 的口径），所以这一档不会有「猜错」的风险。
    // ★ v0.9.75：探针的「在用」不再直接 return YES。
    //   它读的是 MTAlarmManager / BluetoothManager 的**缓存**，用户刚关掉闹钟 / 蓝牙时
    //   仍可能报「在用」—— 这一句曾经把 entry 的权威「关」也一起盖掉，
    //   用户看到的就是「全部关了图标还在」。现在：
    //     · 「确定不在用」仍是最强的否定信号 → 直接不画；
    //     · 「确定在用」只在下面三路都拿不到结论时才采信（见函数末尾）。
    if (probes && probes[idx] == 0) return NO;

    // 特殊形态
    if (def->mode && strcmp(def->mode, "location") == 0) {
        // 定位有两种表现：locationEntry（箭头）与 backgroundActivity type 12/13（胶囊）
        if (entrySaysOn) return YES;
        @try {
            id ba = [data valueForKey:@"backgroundActivityEntry"];
            if (ba) {
                id t = [ba valueForKey:@"type"];
                if ([t respondsToSelector:@selector(integerValue)]) {
                    NSInteger ty = [t integerValue];
                    if (ty == 12 || ty == 13) return YES;
                }
            }
        } @catch (NSException *e) {}
    } else if (def->mode && strcmp(def->mode, "headphone") == 0) {
        // 耳机：蓝牙 entry 里带 batteryEntry（耳机自带电量）才算接了耳机
        @try {
            id bt = [data valueForKey:@"bluetoothEntry"];
            if (bt && [bt valueForKey:@"batteryEntry"]) return YES;
        } @catch (NSException *e) {}
    } else if (def->mode && strcmp(def->mode, "volume") == 0) {
        @try {
            id vv = [data valueForKey:@"volumeEntry"];
            if (vv) {
                id rv = [vv valueForKey:@"rawValue"];
                if ([rv respondsToSelector:@selector(integerValue)] && [rv integerValue] != 0) return YES;
            }
        } @catch (NSException *e) {}
    }

    // 通用 entry 的 enabled 只对 "bool" / "location" 两类定义有决策权：
    // 耳机看的是 bluetoothEntry.batteryEntry、音量看的是 volumeEntry.rawValue，
    // 「蓝牙开着」绝不等于「耳机图标该出现」—— 这条被单测抓住过一次。
    if (entrySaysOn && (!def->mode || strcmp(def->mode, "bool") == 0 ||
                        strcmp(def->mode, "location") == 0)) return YES;

    // 视图树兜底：entry 没有权威结论时，信视图树
    //
    // ★ v0.9.27：把「视图树可读」提升成**双向前提**（不再只是「命中才算在用」）。
    //   为什么必须这样（用户日志里的真机根因）：
    //     第三方 App（日志里是 Fila）**压根拿不到 `_UIStatusBarData`** ——
    //     `existingEntryKeys` 永远是空，于是每条 entry 都判「未知」；
    //     而 v0.9.26 的口径是「数据源不可信 → 未知一律当在用 → 画」，
    //     结果「跟随系统」**一个都藏不住**，用户看到的就是「开关还是没反应」。
    //     但此时系统的状态栏**视图树是好的**（signal / wifi / battery / 各指示器 item view 都在），
    //     它才是「系统这一刻到底在用什么」的权威来源：
    //       · 命中某条 definition 的关键字 → 系统在用 → 画；
    //       · 视图树可读却没命中 → 系统没在用 → 不画（由下方 return 一起判）。
    //     只有「视图树也完全读不到（一个 item view 都没有）」时才退回「画」，避免整条空白。
    //   注意：程序化图标（电池 / 温度）在上面早就 return YES，不受此影响。
    BOOL viewUsable = (visibleKw != nil && visibleKw.count > 0);
    if (!entryAuthoritative && viewUsable) {
        for (NSString *kw in visibleKw) {
            if (kw.length && CACIconKeywordsHit(def, kw)) return YES;
        }
    }

    // ★ v0.9.25：「未知」当「在用」处理 —— 即**只有拿到权威的「关」才不画**。
    //
    //   用户反馈（原话）：「跟随系统状态自动显隐没生效…测试的时候蓝牙和闹钟我都打开了，
    //   实际这个开关打开不显示」。根因就是这里原来 `return NO`：
    //   数据源（`_UIStatusBar` 的 data）在**某些进程 / 某些机型**上取不到，
    //   此时每一条 entry 都返回 -1（未知），于是每一个图标都被判成「系统没在用」——
    //   跟随系统一打开，整条图标条就是**空白**，用户看到的就是「这个开关打开不显示」。
    //
    //   为什么「未知 → 画」是对的：
    //     · 权威的「关」在上面已经判过了（`existingEntryKeys` 里有这个键但 enabled=NO，
    //       例如没设闹钟时 alarmEntry 就是这个形态）→ 那才是真的不该画；
    //     · 「未知」只代表**我们没读到数据**，不代表系统没在用。此时正确的默认值应该是
    //       「用户在面板里打开了这个图标」这条唯一确定的事实（由 CACIconShouldDraw 保证）。
    //     · 反过来的代价是不对称的：错画一个 = 多一个小图标（用户自己开的开关）；
    //       漏画 = 「开关没反应 / 图标不见了」，是本项目被反馈最多的一类问题。
    //
    //   注意：程序化图标（电池 / 温度）在上面就已经 return YES，不受这里影响；
    //   「隐藏系统图标」组（hideKey）的优先级也仍然在更上游，永远压得住这里。
    //
    // ★ v0.9.26：把「未知」再拆成两种（用户反馈「跟随系统还是没生效」的收口）——
    //   v0.9.25 把「未知」一律当「在用」，结果数据源一旦不给某条目，跟随系统就**一个都藏不住**
    //   （看起来跟没开一样）。正确口径：
    //     · 数据源可信（existingEntryKeys 非空）→ 系统「知道自己在管什么」却没登记这个条目
    //       = 真的没在用 → **不画**；
    //     · 数据源不可信（压根没读到）→ 我们什么都没看见，不能拿「没看见」当「系统没在用」
    //       → 交回上层（画），避免整条空白。
    //   即：**只有「权威的关」或「可信数据源下的缺席」才不画**，其余一律画。
    // ★ v0.9.27：再加一档 `viewUsable` —— 视图树可读＝系统「知道自己在管什么」，
    //   此时它没登记这个条目 = 真的没在用 → 不画。
    //   三个「可信」来源任取其一：权威 entry / 可信 data / 可读视图树。
    //   三者都拿不到 = 我们什么都没看见 → 画（宁可多画，不可整条空白）。
    // ★ v0.9.75：把「有可信来源」与「完全无信息」彻底分开：
    //   · entry / data / 视图树任一可信，且它们的结论都是「没在用」→ 不画；
    //   · 三路全拿不到 → 只剩探针，听探针的；
    //   · 探针也问不到 → 画（宁可多画，不可整条空白）。
    BOOL anyTrusted = (entryAuthoritative || CACDataUsable(data) || viewUsable);
    if (anyTrusted) return NO;
    if (probes) {
        int8_t pr = probes[idx];
        if (pr == 1) return YES;
        if (pr == 0) return NO;
    }
    return YES;
}

/// 这一帧到底画不画某个图标（**纯函数**，v0.9.20 新增；可在宿主机/模拟器断言）
///
/// ★ 为什么需要它（用户连续两轮反馈「开关开了却看不到」的根因）
///   v0.9.17/18 里「显示 XXX 图标」只是**允许**显示，最终还要过 `CACIconInUse` ——
///   也就是「系统这一帧在不在用这个功能」。于是用户打开「显示闹钟图标」，
///   只要**没设闹钟**（`alarmEntry` 没来 / 不在 `existingEntryKeys` 里、视图树里也没有
///   闹钟 item），这个开关就等于没开。用户的预期是「**开关打开 = 图标条里就该有它**」，
///   这才是「显示」二字最直白的语义。
///
///   followSystem == NO （面板「跟随系统状态」关）→ 显示开关就是唯一依据：开了就画。
///   followSystem == YES（面板「跟随系统状态」开）  → 走 `CACIconInUse`：
///        **只有「权威的关」「可信数据源下的缺席」「可读视图树下的缺席」三者之一才不画**，
///        其余（含三种信号全取不到）都画（宁可多画，不可整条空白）。
///        见 `CACIconInUse` 末尾 v0.9.25 / v0.9.26 / v0.9.27 / v0.9.28 四段注释 ——
///        v0.9.25 修「未知→不画 导致整条空白」，v0.9.26 收口「未知→画 导致藏不住」，
///        v0.9.27 再把「视图树」提升为双向前提（第三方 App 拿不到 data 时靠它生效），
///        ★ v0.9.28 新增**系统功能状态探针**（`probes`，见 CACProbe.h）：蓝牙连没连、
///        闹钟设没设、耳机接没接、音量多大 —— 直接问系统，不再依赖状态栏可不可读。
///
/// 注意：**「隐藏」组的优先级不在这里**，而是它的上游 `cacSystemIconAllowed:`
/// （hideKey 开 = 直接不画，先于本函数）。所以「隐藏」永远压得住「显示」。
static inline BOOL CACIconShouldDraw(size_t idx, id _Nullable data,
                                     NSSet<NSString *> *_Nullable visibleKw,
                                     NSSet<NSString *> *_Nullable liveEntries,
                                     BOOL followSystem,
                                     const int8_t *_Nullable probes) {
    const CACIconDef *d = CACIconDefs();
    if (idx >= CACIconDefCount() || !d) return NO;
    const CACIconDef *def = &d[idx];
    if (!def->showKey) return NO;            // 没有 showKey = 只藏不画的条目，永不画

    // 程序化图标（电池 / 温度）**常驻**：只要开关开着就该在。
    // 系统在「不显示电量百分比」那一档也会把 batteryEntry.enabled 置 NO，拿它判
    // 「在不在用」必然误判；温度更是压根没有对应 entry。
    if (CACIconIsProcedural(def)) return YES;

    if (!followSystem) return YES;           // ★ 显示开关 = 唯一依据

    return CACIconInUse(idx, data, visibleKw, liveEntries, probes);
}

/// showKey 的**代码侧默认值**（与面板 plist 的 DefaultValue 必须一致，由 linticon.py 核对）
static inline BOOL CACIconDefaultOn(const CACIconDef *d) {
    return (d && d->showKey) ? d->defaultOn : NO;
}

/// 这条定义有没有 SF Symbol 兜底（素材缺失时用）
static inline BOOL CACIconHasSymbol(const CACIconDef *d) {
    return (d && d->symbol && d->symbol[0]) ? YES : NO;
}

#pragma mark - 主题目录 / 随系统配色（纯函数，宿主机可断言）

/// 绝对路径规范化：去首尾空白、补前导 `/`、解析 `..` 与重复斜杠。
static inline NSString *CACPathNormalize(NSString *_Nullable p) {
    if (![p isKindOfClass:[NSString class]]) return @"";
    NSString *t = [p stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length == 0) return @"";
    if (![t isAbsolutePath]) t = [@"/" stringByAppendingString:t];
    return [t stringByStandardizingPath];
}

/// 主题目录的**候选路径**（按优先级排列）。纯函数 —— 可以在模拟器里断言顺序。
///
/// ★ 为什么需要这个函数（这是本轮真正修的那个 bug）
///   主题路径以前**写死** `/Library/PreferenceBundles/CACPrefs.bundle/theme`，
///   那是「传统越狱」的位置；而本包是 **rootless deb**（pack.sh 装到 `/var/jb/...`）。
///   于是设备上那个目录根本不存在 → `cacThemeImage:` 永远返回 nil →
///   **所有走素材的图标（闹钟 / 方向锁 / 静音 / 定位 / VPN / 蓝牙 …）一个都画不出来**，
///   表现就是用户说的「显示闹钟图标开着，左上角什么都没有」。
///   更糟的是它**编译期毫无提示、模拟器复现不了** —— 只有真机 + 真安装才炸。
///
///   现在按「用户填的 → 自动补 /var/jb → 两个默认根 → 按 dylib 自身位置推导」依次试，
///   谁真的存在就用谁（探测在调用方，用 NSFileManager）。
///   最后那条（dylib 位置推导）最硬：dylib 就在
///   `<jailbreak root>/Library/MobileSubstrate/DynamicLibraries/`，
///   往上一级就是同一个根，**不管越狱怎么改路径都不会错**。
///
///   userPath : 面板「当前主题路径」里用户填的值，可为 nil / 空
///   dylibDir : 本 dylib 所在目录（调用方用 dladdr 取），可为 nil
static inline NSArray<NSString *> *CACThemePathCandidates(NSString *_Nullable userPath,
                                                          NSString *_Nullable dylibDir) {
    NSString *rel = @"Library/PreferenceBundles/CACPrefs.bundle/theme";
    NSMutableArray<NSString *> *out = [NSMutableArray array];

    void (^add)(NSString *) = ^(NSString *p) {
        NSString *n = CACPathNormalize(p);
        if (n.length && ![out containsObject:n]) [out addObject:n];
    };

    // ① 用户自己填的（最高优先级：填了就必须尊重）
    NSString *u = CACPathNormalize(userPath);
    if (u.length) {
        add(u);
        // 填的是「非 rootless 写法」时自动补前缀再试 —— 老面板的占位符
        // 就是 /Library/...，很多人的主题路径是照那个填的。
        if (![u hasPrefix:@"/var/jb/"]) add([@"/var/jb" stringByAppendingString:u]);
    }

    // ② 两个根的默认位置
    add([@"/var/jb" stringByAppendingPathComponent:rel]);   // rootless（Dopamine / palera1n rootless）
    add([@"/"      stringByAppendingPathComponent:rel]);    // 传统 rootful

    // ③ 由 dylib 自身位置推导（最可靠）
    NSString *dd = CACPathNormalize(dylibDir);
    if (dd.length) {
        add([dd stringByAppendingPathComponent:@"../../PreferenceBundles/CACPrefs.bundle/theme"]);
    }
    return out;
}

/// 「彩色图标」关掉时（= 随系统）图标该用什么颜色。
///   style : 0 = 未知、1 = 亮色内容（深色底 → 白图标）、2 = 暗色内容（浅色底 → 黑图标）
///
/// ★ 为什么必须要这个：以前关掉「彩色图标」是把 `tintColor` 置 nil，
///   让它按素材自带的颜色画（素材是浅灰 216）。在**深色状态栏**上看着还行，
///   但真正要的是「和系统图标一个颜色」——深底白、浅底黑。用户的原话：
///   「彩色图标打开就显示彩色，不打开就随系统显示」。
static inline uint32_t CACMonochromeHex(NSInteger style) {
    return (style == 2) ? 0x000000 : 0xFFFFFF;
}

#pragma mark - 布局

static inline CGFloat CACClampF(CGFloat v, CGFloat lo, CGFloat hi) {
    if (hi < lo) return lo;
    return v < lo ? lo : (v > hi ? hi : v);
}

/// 图标条布局（**纯函数**，可在宿主机直接断言）。
///
/// ★ v0.9.22 从「9 个位置参数」改成结构体入参。原因：本轮要新增
///   「每个图标各自的高度倍率」与「左右安全内缩」，参数一下子到 11 个，
///   位置传参极容易串位（本项目已经因为「同语义两处实现」栽过跟头）。
///   结构体带字段名，调用点读起来也自解释。
typedef struct CACIconBarSpec {
    NSInteger zone;       ///< 1 = 左侧, 2 = 中间, 3 = 右侧
    CGFloat   barH;       ///< 图标高度（pt）—— **最大那个图标**的高度，
                          ///<   小图标再乘各自的高度倍率
    CGFloat   gap;        ///< 图标间距（pt）
    CGFloat   ox, oy;     ///< 用户微调（左右 / 上下，正值 = 右 / 下）
    CGSize    bounds;     ///< 容器尺寸（= 状态栏视图 bounds）
    CGRect    notchRect;  ///< 刘海矩形（**不需避让时传 CGRectZero**）；
                          ///<   坐标系与容器一致，原点在容器左上角
    NSInteger vAlign;     ///< 垂直锚点：0 = 顶部、1 = 居中、2 = 底部
    CGFloat   leftInset;  ///< ★ 左边缘安全内缩（0 = 未知，用默认 1pt）。
                          ///<   由「系统自己那几个状态栏图标」实测得到 —— 见
                          ///<   CACIconThemeView 的 cacSystemClusterInsets:。
                          ///<   为什么必须测：iPhone 的屏幕四角是**圆角**，
                          ///<   y≈8pt 那一行上，x < 约 21pt 的地方**在屏幕之外**
                          ///<   （被圆角切掉）。把图标贴到 x=1 会有一半画在屏幕外，
                          ///<   用户看到的就是「图标缺了一块 / 根本看不见」。
                          ///<   系统原图标的内缩天然躲开了圆角，直接沿用最稳。
    CGFloat   rightInset; ///< ★ 右边缘安全内缩（0 = 未知，用默认 1pt）；右侧「参考原版位置」用它
} CACIconBarSpec;

/// 与容器边缘的最小间距（leftInset / rightInset 为 0 时的兜底值）
static inline CGFloat CACIconBarEdgeFallback(void) { return 6.0; }

/// 按「定义表下标」列表生成高度倍率数组（与 aspects 一一对应）。
/// 调用方只管把这一帧要画的图标是**哪几条定义**报进来，倍率口径只在这里定一次。
static inline NSArray<NSNumber *> *CACIconHeightFactors(NSArray<NSNumber *> *defIndexes,
                                                        CGFloat smallScale) {
    NSMutableArray<NSNumber *> *out = [NSMutableArray arrayWithCapacity:defIndexes.count];
    const CACIconDef *defs = CACIconDefs();
    size_t cnt = CACIconDefCount();
    for (NSNumber *num in defIndexes) {
        NSInteger i = num.integerValue;
        const CACIconDef *d = (i >= 0 && (size_t)i < cnt) ? &defs[(size_t)i] : NULL;
        [out addObject:@(CACIconHeightFactor(d, smallScale))];
    }
    return out;
}

/// 一个矩形是否与刘海相交（刘海无效时恒为 NO）
static inline BOOL CACRectHitsNotch(CGRect r, CGRect notch) {
    if (notch.size.width <= 1 || notch.size.height <= 1) return NO;
    if (r.size.width <= 0.5 || r.size.height <= 0.5) return NO;
    return CGRectIntersectsRect(r, notch);
}

/// 图标条布局（**纯函数**，可在宿主机直接断言）。
///
///   aspects : 每个图标的宽高比（宽/高），顺序 = 从左到右
///   factors : 每个图标的高度倍率（与 aspects 等长；nil = 全 1.0）。
///             ★ v0.9.22：小图标（闹钟 / 静音 / 锁定…）按此缩小，
///             整行的「行中心」对齐，所以小图标不会顶到行外。
///   spec    : 其余参数（见 CACIconBarSpec）
///
/// 返回 NSArray<NSValue *>（每个装一个 CGRect），与 aspects 一一对应。
///
/// ★ v0.9.22 三条硬保证（对应本轮用户反馈的三件事）：
///   ① **绝不与刘海相交**：任何图标的最终矩形一旦压到刘海矩形，就被挪到
///      刘海下方；下方装不下就挪到刘海旁边的空白区。这是「设置中间位置被刘海
///      遮挡」的根治点 —— 旧实现只在「中间」分支里试了一次躲闪，且拿不到
///      刘海尺寸时就是死中心，正好压在刘海上。
///   ② **两侧贴边**：左侧贴左上角、右侧贴右上角，内缩用系统原图标实测值，
///      躲开屏幕圆角（旧实现固定 6pt，既不够「贴角」也未必躲得开圆角）。
///   ③ **放不下就整体缩小**：可用横向空间（刘海在时是刘海单侧的空白区）不够时
///      等比缩小整行，而不是画到屏幕外或钻到刘海底下。
static inline NSArray<NSValue *> *CACIconBarFrames(NSArray<NSNumber *> *aspects,
                                                   NSArray<NSNumber *> *_Nullable factors,
                                                   CACIconBarSpec spec) {
    NSMutableArray<NSValue *> *out = [NSMutableArray array];
    NSUInteger n = aspects.count;
    CGSize bounds = spec.bounds;
    if (n == 0 || bounds.width <= 1 || bounds.height <= 1) return out;

    const CGFloat kTopMargin = 1.0;
    CGFloat W = bounds.width, H = bounds.height;
    NSInteger zone = spec.zone;
    if (zone < 1 || zone > 3) zone = 1;

    CGFloat barH = CACClampF(spec.barH, 6.0, 40.0);
    barH = fmin(barH, fmax(H - 2.0, 4.0));      // 绝不高出容器，否则必然看不见
    CGFloat gap  = CACClampF(spec.gap, 0.0, 20.0);

    // 每个图标的宽高比 + 高度倍率
    const CGFloat kMinFactor = 0.30, kMaxFactor = 1.50;
    NSMutableArray<NSNumber *> *asp2 = [NSMutableArray arrayWithCapacity:n];
    NSMutableArray<NSNumber *> *fac2 = [NSMutableArray arrayWithCapacity:n];
    for (NSUInteger i = 0; i < n; i++) {
        CGFloat asp = aspects[i].doubleValue;
        if (!(asp > 0.05) || !isfinite(asp)) asp = 1.0;
        if (asp > 4.0) asp = 4.0;
        [asp2 addObject:@(asp)];

        CGFloat f = 1.0;
        if (factors && i < factors.count) {
            CGFloat v = factors[i].doubleValue;
            if (isfinite(v) && v > 0.01) f = CACClampF(v, kMinFactor, kMaxFactor);
        }
        [fac2 addObject:@(f)];
    }

    // ── 可用横向空间 ──
    // 左右两侧的内缩：0 表示「没测到」，用兜底值（贴边但躲开屏幕圆角）
    CGFloat li = (spec.leftInset > 0.5) ? fmin(spec.leftInset, W * 0.35) : CACIconBarEdgeFallback();
    CGFloat ri = (spec.rightInset > 0.5) ? fmin(spec.rightInset, W * 0.35) : CACIconBarEdgeFallback();

    BOOL notchOK = (spec.notchRect.size.width > 1.0 && spec.notchRect.size.height > 1.0);
    CGRect notch = notchOK ? spec.notchRect : CGRectZero;
    // 刘海可能比容器还高（.provider 拿到的坐标空间偶尔有偏差）→ 夹到容器里
    if (notchOK) {
        CGFloat nx = CACClampF(notch.origin.x, 0.0, W);
        CGFloat nw = CACClampF(notch.size.width, 0.0, W - nx);
        CGFloat nh = CACClampF(notch.size.height, 0.0, H);
        notch = CGRectMake(nx, fmax(notch.origin.y, 0.0), nw, nh);
        notchOK = (notch.size.width > 1.0 && notch.size.height > 1.0);
    }

    // 某一侧可用的横向区间（躲开刘海）
    CGFloat spanL0 = li, spanL1 = W - ri;
    if (notchOK) {
        if (zone == 1)      spanL1 = fmin(spanL1, CGRectGetMinX(notch) - 2.0);
        else if (zone == 3) spanL0 = fmax(spanL0, CGRectGetMaxX(notch) + 2.0);
    }
    CGFloat availW = fmax(spanL1 - spanL0, 8.0);

    // 「总宽 = Σ(宽高比 × 各自高度) + 间距」。超宽时等比缩小 barH（宁可小，也不能画到屏幕外）
    CGFloat unitW = 0;                       // Σ(aspect × factor)，乘 barH 就是图标总宽
    for (NSUInteger i = 0; i < n; i++) unitW += asp2[i].doubleValue * fac2[i].doubleValue;
    CGFloat gaps = gap * (CGFloat)(n - 1);

    if (unitW * barH + gaps > availW && unitW > 0) {
        CGFloat allowed = fmax(availW - gaps, 8.0);
        CGFloat newH = allowed / unitW;
        if (newH < barH) barH = fmax(newH, 4.0);
    }

    CGFloat iconW = 0;
    for (NSUInteger i = 0; i < n; i++) iconW += asp2[i].doubleValue * fac2[i].doubleValue * barH;
    CGFloat total = iconW + gaps;

    // ── 纵向锚点：整行按「最大图标」定锚，各图标再以行中心对齐 ──
    //   （小图标不能顶到行顶，否则看起来像「浮高了一截」）
    CGFloat rowCenterY;
    if (spec.vAlign == 0)      rowCenterY = kTopMargin + barH / 2.0;      // 顶部
    else if (spec.vAlign == 2) rowCenterY = H - kTopMargin - barH / 2.0;  // 底部
    else                       rowCenterY = H / 2.0;                      // 居中

    // ── 横向起点 ──
    CGFloat x0;
    if (zone == 1) {
        x0 = spanL0 + spec.ox;                                   // 左侧：贴左上角
    } else if (zone == 3) {
        x0 = spanL1 - total + spec.ox;                           // 右侧：贴右上角（参考原版内缩）
    } else {
        x0 = (W - total) / 2.0 + spec.ox;                        // 中间
        if (notchOK) {
            // 中间 = 刘海上。想「居中」只能往下让：① 下方放得下就整体下移
            //（真·居中，用户选的还是「中间」）；② 下方太矮 → 把整行缩小到能塞进去；
            //③ 刘海太高（缩到最小也塞不下）→ 退到刘海两侧的空白区，选更宽的一侧。
            CGFloat below  = CGRectGetMaxY(notch) + 2.0;
            CGFloat room   = H - below;
            if (room < barH) {
                if (room >= 8.0 && unitW > 0) {                  // ② 缩到刚好塞得下
                    barH = fmax(room, 8.0);
                    iconW = 0;
                    for (NSUInteger i = 0; i < n; i++)
                        iconW += asp2[i].doubleValue * fac2[i].doubleValue * barH;
                    total = iconW + gaps;
                }
                if (room < barH) {                               // ③ 换到空白区
                    CGFloat lSpan = CGRectGetMinX(notch) - 2.0 - li;
                    CGFloat rSpan = (W - ri) - (CGRectGetMaxX(notch) + 2.0);
                    if (rSpan > lSpan + 0.5 && rSpan >= total) {
                        x0 = CGRectGetMaxX(notch) + 2.0 + (rSpan - total) / 2.0 + spec.ox;
                    } else {
                        x0 = li + (fmax(lSpan, 0.0) - total) / 2.0 + spec.ox;
                    }
                } else {
                    x0 = (W - total) / 2.0 + spec.ox;            // 缩过之后重新居中
                }
            }
        }
    }

    // ── 容器内兜底 ──
    if (total + 2.0 <= W) x0 = CACClampF(x0, 1.0, W - total - 1.0);
    else                  x0 = 1.0;

    // ★ v0.9.26：「刘海避让」**整行一起挪**，绝不再逐图标挪 —— 逐图标挪正是「两排图标」的根因。
    //
    //   用户反馈（原话）：「开启 中间区域避让刘海 会出现俩排图标」。
    //   旧实现按**单个图标**判「有没有压到刘海」：压到的那个被单独下移到刘海下方、
    //   没压到的还留在原高度 —— 同一行当场被劈成上下两排。
    //
    //   改成**行级**决策：先用整行的外接矩形（总宽 × 最大图标高）判一次是否与刘海相交，
    //   一旦相交就整行一起动 —— 全程只改「一个 y 附加偏移 yExtra + 一个 x 起点 x0」，
    //   所有图标共享同一行心 → **必然只有一排**：
    //     ① 下方放得下 → 整行下移到刘海下方（保留水平位置，最贴近用户选的区域）；
    //     ② 下方放不下 → 整行平移到刘海两侧更宽的一侧；
    //     ③ 侧边仍放不下 → 整行等比缩小到能塞进该侧（宁可小，也不能压刘海 / 出屏幕）。
    CGFloat yExtra = 0;
    if (CACRectHitsNotch(CGRectMake(x0, rowCenterY - barH / 2.0 + spec.oy, total, barH), notch)) {
        CGFloat below = CGRectGetMaxY(notch) + 2.0;
        if (below + barH <= H) {
            // ① 整行下移到刘海下方
            yExtra = below - (rowCenterY - barH / 2.0 + spec.oy);
        } else {
            // ② 整行平移到「更宽的那一侧」的空白区
            CGFloat lSpan = CGRectGetMinX(notch) - 2.0 - li;
            CGFloat rSpan = (W - ri) - (CGRectGetMaxX(notch) + 2.0);
            BOOL toRight = (rSpan >= lSpan);
            CGFloat sideW = fmax(toRight ? rSpan : lSpan, 8.0);
            // ③ 侧边放不下 → 整行等比缩小（沿用上面「超宽就缩高度」的口径）
            if (total > sideW && unitW > 0) {
                CGFloat allowed = fmax(sideW - gaps, 8.0);
                CGFloat newH = allowed / unitW;
                if (newH < barH) {
                    barH = fmax(newH, 4.0);
                    CGFloat nIconW = 0;
                    for (NSUInteger i = 0; i < n; i++)
                        nIconW += asp2[i].doubleValue * fac2[i].doubleValue * barH;
                    total = nIconW + gaps;
                }
            }
            if (toRight) x0 = CGRectGetMaxX(notch) + 2.0 + fmax((rSpan - total) / 2.0, 0.0);
            else         x0 = li + fmax((lSpan - total) / 2.0, 0.0);
            yExtra = 0;
        }
        if (total + 2.0 <= W) x0 = CACClampF(x0, 1.0, W - total - 1.0);
        else                  x0 = 1.0;
    }

    // ── 逐图标出帧（**同一行**：y 对整行完全一致，只有 x 在递增）──
    CGFloat x = x0;
    for (NSUInteger i = 0; i < n; i++) {
        CGFloat h = barH * fac2[i].doubleValue;
        CGFloat w = asp2[i].doubleValue * h;
        CGFloat y = rowCenterY - h / 2.0 + spec.oy + yExtra;
        y = CACClampF(y, 0.0, fmax(H - h, 0.0));
        [out addObject:[NSValue valueWithCGRect:CGRectMake(x, y, w, h)]];
        x += w + gap;
    }
    return out;
}

/// ★ v0.9.22：把「视觉提供者给的刘海信息 / 安全区」归一成**一个刘海矩形**（纯函数）。
///
///   providerRect : `_UIStatusBar.visualProvider -notchRect`（拿不到传 CGRectZero）
///   providerSize : `_UIStatusBar.visualProvider -notchSize`（拿不到传 CGSizeZero）
///   bounds       : 状态栏容器尺寸
///   topInset     : 顶部安全区（状态栏自己的 safeAreaInsets.top，拿不到填 0）
///
/// 三级取值，**先拿到的先用**：
///   ① notchRect（带原点，最权威）
///   ② notchSize（只有尺寸 → 水平居中；刘海永远贴屏幕顶边，所以 y = 0）
///   ③ 都没有但 topInset ≥ 44（= 明确是刘海机型）→ 估算：
///      高 = min(topInset, 34)，宽 = min(屏宽 × 0.5, 320)
///      （0.5 是**保守值**：iPhone 13 Pro Max 实测刘海 ≈ 屏宽 × 0.49，
///        取大一点 ⇒ 空白区算得小一点 ⇒ 图标更不容易压到刘海）
///   ④ 否则返回 CGRectZero（= 不需要避让）
///
/// ★ 为什么必须有这层：用户报「设置中间位置时避让刘海看不到、被遮挡了」。
///   旧实现只认 notchSize，拿不到就整个退化成「死中心」→ 正中压在刘海上。
///   现在即使 provider 什么都不给，也能从安全区推出来。
static inline CGRect CACNotchRectResolve(CGRect providerRect,
                                          CGSize providerSize,
                                          CGSize bounds,
                                          CGFloat topInset) {
    CGFloat W = bounds.width, H = bounds.height;
    if (!(W > 1)) W = 390.0;                     // 容器还没布局好时的保守屏宽
    if (!(H > 1)) H = 47.0;

    // ① 带原点的矩形
    if (providerRect.size.width > 1.0 && providerRect.size.height > 1.0) {
        CGFloat x = CACClampF(providerRect.origin.x, 0.0, W);
        CGFloat w = CACClampF(providerRect.size.width, 0.0, W - x);
        CGFloat y = fmax(providerRect.origin.y, 0.0);
        CGFloat h = CACClampF(providerRect.size.height, 0.0, fmax(H - y, 1.0));
        if (w > 1.0 && h > 1.0) return CGRectMake(x, y, w, h);
    }

    // ② 只有尺寸 → 水平居中、贴顶
    if (providerSize.width > 1.0 && providerSize.height > 1.0) {
        CGFloat w = CACClampF(providerSize.width, 0.0, W);
        CGFloat h = CACClampF(providerSize.height, 0.0, H);
        if (w > 1.0 && h > 1.0) return CGRectMake((W - w) / 2.0, 0.0, w, h);
    }

    // ③ 有刘海机型但拿不到几何 → 估算（宁可算大，不能算小）
    if (topInset >= 44.0) {
        CGFloat h = fmin(topInset, 34.0);
        CGFloat w = fmin(W * 0.5, 320.0);
        if (w > 1.0 && h > 1.0) return CGRectMake((W - w) / 2.0, 0.0, w, h);
    }

    return CGRectZero;
}

NS_ASSUME_NONNULL_END
