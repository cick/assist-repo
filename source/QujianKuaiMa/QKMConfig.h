//
//  QKMConfig.h — 取件快码 Assit / Author: AssitDev
//  App 与 SpringBoard tweak 共用的入口定义、偏好读写与共享数据路径。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSString *const QKMPrefsDomain;
/// 版本号只在这里写一次，日志 / 设置页 / 状态回写全部引用它
FOUNDATION_EXPORT NSString *const QKMVersionString;
FOUNDATION_EXPORT NSString *const QKMAppScheme;
FOUNDATION_EXPORT NSString *const QKMPrefsDarwinNotification;
/// 3.5.0：同一进程内的「偏好已变」通知（NSNotificationCenter）。
/// 跨进程仍然走上面的 Darwin 通知；App 自己改完开关要立刻反映到界面，
/// 靠本进程内同步广播最可靠（不依赖 Darwin 的异步投递）。
FOUNDATION_EXPORT NSString *const QKMPrefsLocalNotification;
FOUNDATION_EXPORT NSString *const QKMCodesDarwinNotification;
FOUNDATION_EXPORT NSString *const QKMForceMountDarwinNotification;
FOUNDATION_EXPORT NSString *const QKMTestDarwinNotification;

// 取件码记录字典的键
FOUNDATION_EXPORT NSString *const QKMKeyID;
FOUNDATION_EXPORT NSString *const QKMKeyCode;
FOUNDATION_EXPORT NSString *const QKMKeyStation;
FOUNDATION_EXPORT NSString *const QKMKeyCategory;
FOUNDATION_EXPORT NSString *const QKMKeyAddress;
FOUNDATION_EXPORT NSString *const QKMKeyRaw;
FOUNDATION_EXPORT NSString *const QKMKeyDate;
FOUNDATION_EXPORT NSString *const QKMKeyExpire;
/// @YES 表示 expire 是从原文里明确读到的；缺省 / @NO 表示只有一个猜测值（不该拿来显示倒计时）
FOUNDATION_EXPORT NSString *const QKMKeyExpireOK;
FOUNDATION_EXPORT NSString *const QKMKeyDone;
FOUNDATION_EXPORT NSString *const QKMKeySource;
/// 3.5.1：记录类型。缺省 / "code" = 正常取件码；"reminder" = 只收到「有快递待取」的提醒，
/// 通知正文里没有码（菜鸟 / 丰巢 / 支付宝的推送大多如此）。这种卡片照样待在取清单里，
/// 点一下直接跳去对应 App 看码，不会再出现「5 条提醒却一条都看不到」。
FOUNDATION_EXPORT NSString *const QKMKeyKind;
/// 提醒卡片的一行说明（原通知标题，如「丰巢: 取件通知」）
FOUNDATION_EXPORT NSString *const QKMKeyHint;
/// 合并过的提醒条数（同一波推送合成一张卡）
FOUNDATION_EXPORT NSString *const QKMKeyHits;
/// 3.5.2：从丰巢订单详情页捞回来的字段（有码的卡片也会补上这些）
FOUNDATION_EXPORT NSString *const QKMKeyLocker;    // 柜机名称
FOUNDATION_EXPORT NSString *const QKMKeySlot;      // 格口位置
FOUNDATION_EXPORT NSString *const QKMKeyWaybill;   // 运单编号
FOUNDATION_EXPORT NSString *const QKMKeyInTime;    // 入柜时间
FOUNDATION_EXPORT NSString *const QKMKeyStaffPhone;// 派件员


@interface QKMEntry : NSObject
@property (nonatomic, copy, readonly) NSString *key;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *subtitle;
@property (nonatomic, copy, readonly) NSString *badge;
@property (nonatomic, strong, readonly) UIColor *badgeColor;
@property (nonatomic, copy, readonly) NSString *defaultURL;
@property (nonatomic, copy, readonly) NSString *webURL;
@property (nonatomic, assign, readonly) BOOL identity;
@end

@interface QKMConfig : NSObject
+ (NSArray<QKMEntry *> *)identityEntries;
+ (NSArray<QKMEntry *> *)queryEntries;
/// 3.1.6：扫码模块（菜鸟扫一扫 / 丰巢柜机扫码）
+ (NSArray<QKMEntry *> *)scanEntries;
+ (NSArray<QKMEntry *> *)allEntries;

+ (NSString *)urlForEntry:(QKMEntry *)entry;
/// 默认值里用 || 分隔多个候选深链（前一个 App 未注册 scheme 时自动试下一个）
+ (NSArray<NSString *> *)candidateURLsForEntry:(QKMEntry *)entry;
+ (void)setCustomURL:(NSString *)url forEntry:(QKMEntry *)entry;
+ (void)resetAllCustomURLs;

// ── 3.3.0 入口排序 / 显示 ──
// group：identity（身份码）/ query（待取·查件）/ scan（扫码）
/// 已按用户拖动顺序排好、并过滤掉被关闭的入口；新入口自动补在末尾
+ (NSArray<QKMEntry *> *)entriesForGroup:(NSString *)group;
+ (NSArray<QKMEntry *> *)visibleAllEntries;
+ (QKMEntry *)entryForKey:(NSString *)key;
/// 拖动结束后提交某个分组的新顺序（传该分组当前可见的 key 列表）
+ (void)setOrder:(NSArray<NSString *> *)keys forGroup:(NSString *)group;
+ (void)resetOrder;
+ (BOOL)sortMode;                   // 排序开关：打开后可拖动卡片
+ (void)setSortMode:(BOOL)on;
+ (BOOL)entryHidden:(NSString *)key;
+ (void)setEntryHidden:(BOOL)hidden forKey:(NSString *)key;
+ (void)resetAllVisibility;

// 运行开关：App 内设置 / iOS 设置页 / SpringBoard tweak 三方共享
+ (BOOL)masterEnabled;              // 总开关
+ (void)setMasterEnabled:(BOOL)on;
+ (BOOL)bubbleEnabled;              // 桌面悬浮球
+ (void)setBubbleEnabled:(BOOL)on;
+ (BOOL)autoCapture;                // 通知自动抓码
+ (void)setAutoCapture:(BOOL)on;
+ (BOOL)bannerEnabled;              // 新码顶部横幅
+ (void)setBannerEnabled:(BOOL)on;
+ (NSInteger)keepDays;              // 保留天数
+ (void)setKeepDays:(NSInteger)d;
+ (CGFloat)bubbleOpacity;           // 悬浮球透明度 0.35~1.0
+ (void)setBubbleOpacity:(CGFloat)a;
+ (CGFloat)dockOpacity;             // 3.5.6 竖条霓虹悬浮透明度 0.35~1.0
+ (void)setDockOpacity:(CGFloat)a;
+ (NSString *)customKeywords;       // 自定义抓码关键词（逗号分隔）
+ (void)setCustomKeywords:(NSString *)s;

// 3.2.0 悬浮窗外观（只作用于悬浮窗与悬浮球，桌面 App 始终浅色）
+ (NSInteger)themeMode;             // 0 浅色 / 1 深色 / 2 跟随系统
+ (void)setThemeMode:(NSInteger)m;

// ── 3.5.0 设置页配色主题（只影响桌面 App 的设置页）──
// 0 翡翠（默认）/ 1 多巴胺 / 2 静夜
// 不同主题除了配色，设置页的板块顺序与卡片风格也会跟着变。
+ (NSInteger)uiTheme;
+ (void)setUITheme:(NSInteger)t;
+ (BOOL)floatMenuEnabled;           // 悬浮窗底部胶囊筛选条是否显示
+ (void)setFloatMenuEnabled:(BOOL)on;

// ── 3.3.0 液态风格（Liquid Glass）──
// 只做视觉层：模糊 + 高光 + 描边，不请求任何系统权限。
+ (BOOL)liquidEnabled;              // 总开关
+ (void)setLiquidEnabled:(BOOL)on;
+ (BOOL)liquidFloat;                // 悬浮窗是否液态
+ (void)setLiquidFloat:(BOOL)on;
+ (BOOL)liquidApp;                  // 桌面 App 是否液态
+ (void)setLiquidApp:(BOOL)on;
+ (CGFloat)liquidStrength;          // 0.2~1.0 玻璃强度（底色 + 描边）
+ (void)setLiquidStrength:(CGFloat)v;
+ (CGFloat)liquidBlur;              // 0.2~1.0 模糊量
+ (void)setLiquidBlur:(CGFloat)v;
+ (CGFloat)liquidCorner;            // 12~32 圆角
+ (void)setLiquidCorner:(CGFloat)v;

// 3.5.2：待取提醒 → 自动进丰巢取订单详情（取件码 / 柜机 / 格口 / 运单号）
+ (BOOL)hiveAuto;
+ (void)setHiveAuto:(BOOL)on;
/// 按 Bundle ID 直接拉起 App（openURL 对空 host 的 scheme 会静默失败）
+ (BOOL)openAppWithBundleID:(NSString *)bid;

// ── 3.3.0 竖条霓虹悬浮（替代悬浮球，吸附屏幕边）──
+ (BOOL)dockEnabled;                // 打开后悬浮球隐藏，换成竖条
+ (void)setDockEnabled:(BOOL)on;
+ (NSInteger)dockNeon;              // 0~4 霓虹配色
+ (void)setDockNeon:(NSInteger)idx;
+ (NSInteger)dockSide;              // 0 左 / 1 右
+ (void)setDockSide:(NSInteger)side;
+ (CGFloat)dockY;                   // 0.12~0.88 竖直位置比例
+ (void)setDockY:(CGFloat)ratio;
/// 3.4.3：小竖条可以从小蓝条里「拖」到屏幕中间自由摆放。
/// dockFree = NO 时贴边吸附；YES 时停在 dockX/dockY 指定的位置。
+ (BOOL)dockFree;
+ (void)setDockFree:(BOOL)on;
+ (CGFloat)dockX;                   // 0.03~0.97 水平位置比例（自由摆放时用）
+ (void)setDockX:(CGFloat)ratio;

/// 3.5.1：无码提醒 → 打开对应 App 的候选 URL（按优先级）
+ (NSArray<NSString *> *)openCandidatesForStation:(NSString *)station source:(NSString *)source;

+ (void)postPrefsChanged;
+ (void)reloadFromDisk;

/// App 与 SpringBoard 共用的数据目录 / 文件
+ (NSString *)sharedDir;
+ (NSString *)codesFilePath;
+ (NSString *)installLogPath;
+ (NSString *)statusFilePath;       // AFC 可读的调试状态（本机 /var/mobile/Media 下）
+ (NSString *)statusDir;
+ (void)writeStatus:(NSString *)line;
+ (NSString *)readStatus;
+ (void)clearStatus;
+ (void)postCodesChanged;

+ (void)markInjected;
+ (BOOL)injectionDetected;

// 3.1.1 启动保护：AFC 可写的紧急降级标记 + 反复崩溃看门狗
// safe.txt 位于 /var/mobile/Media/Downloads/QujianKuaiMa/，Mac 可通过 USB 直接写入，
// 存在时 tweak 完全不挂窗口/不装钩子，保证 SpringBoard 一定能起来（无需终端命令）。
+ (NSString *)safeModeFilePath;
+ (BOOL)safeMode;
+ (void)setSafeMode:(BOOL)on;
/// 启动时 +1；90 秒内连续启动 >=3 次且未成功挂载 UI，就自动写 safe.txt 并返回 YES
+ (BOOL)noteBootAndShouldBail;
/// UI 成功挂载后调用，清空崩溃计数
+ (void)noteBootSuccess;
@end
