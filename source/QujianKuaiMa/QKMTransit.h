//
//  QKMTransit.h — 取件快码 Assit / Author: AssitDev
//
//  在途快递：从已抓到的短信 / 通知原文里提取运单号，走公开查询接口取轨迹，
//  结果只缓存在本机 transit.plist。不登录、不申请任何系统权限、不上传设备信息。
//

#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString *const QKMTransitKeyNum;
FOUNDATION_EXPORT NSString *const QKMTransitKeyCom;
FOUNDATION_EXPORT NSString *const QKMTransitKeyComName;
FOUNDATION_EXPORT NSString *const QKMTransitKeyState;
FOUNDATION_EXPORT NSString *const QKMTransitKeyStateText;
FOUNDATION_EXPORT NSString *const QKMTransitKeyLatest;
FOUNDATION_EXPORT NSString *const QKMTransitKeyLatestTime;
FOUNDATION_EXPORT NSString *const QKMTransitKeyUpdated;
FOUNDATION_EXPORT NSString *const QKMTransitKeyTraces;
/// 3.4.4：这条单号是从哪个 App 拉到的（淘宝 / 手动 / 短信…）
FOUNDATION_EXPORT NSString *const QKMTransitKeyFrom;
/// 3.4.4：公司是否已被联网识别过（NO 时下次刷新手会自动再认一次）
FOUNDATION_EXPORT NSString *const QKMTransitKeyVerified;

@interface QKMTransit : NSObject

// 开关（默认开）
+ (BOOL)enabled;
+ (void)setEnabled:(BOOL)on;

#pragma mark - 3.4.4 自动从 App 拉单号

/// 分组总开关：关掉后哪个 App 都不再自动拉
+ (BOOL)autoPullEnabled;
+ (void)setAutoPullEnabled:(BOOL)on;

/// 支持的 App 列表：@[{@"bundle", @"name", @"on"}]
+ (NSArray<NSDictionary *> *)pullSources;
+ (BOOL)pullEnabledForBundle:(NSString *)bundle;
+ (void)setPullEnabled:(BOOL)on forBundle:(NSString *)bundle;
/// 3.4.5：一次把所有 App 的自动拉取全开 / 全关
+ (void)setAllPullEnabled:(BOOL)on;

/// 扫一遍已开启的 App，认出运单号并联网确认公司后入库（异步，回主线程）
+ (void)pullFromApps:(void (^)(NSInteger added))done;
/// 立刻扫（不受 10 分钟节流限制，用户点「立即刷新」时用）
+ (void)pullNow:(void (^)(NSInteger added))done;

/// 联网识别公司（快递100 autonumber），成功回调 com 代码 + 中文名
+ (void)resolveCompany:(NSString *)num completion:(void (^)(NSString *com, NSString *name))done;
/// 重新识别某条单号的公司并回写（面板里「重新识别」用）
+ (void)reverifyWaybill:(NSString *)num completion:(void (^)(NSString *name))done;

/// 单号形状校验（不联网）：用来在扫描阶段先筛掉订单号 / 手机号
+ (BOOL)looksLikeWaybill:(NSString *)s;

/// 扫某个 App 的数据容器（不联网，只读）。返回 @{root, hits, log, budget, note}
+ (NSDictionary *)scanBundle:(NSString *)bundle;

/// 调试：把这次扫描的过程写成人看得懂的文本（供 USB 调试通道回写）
+ (NSString *)diagnosePull;

/// 3.5.4：清掉「硬凑公司」写进来的假快递（接口猜出来的小众公司 + 没有真轨迹）
+ (NSInteger)pruneUnrecognized;
/// 3.5.4：公司是否属于主流快递白名单
+ (BOOL)isTrustedCom:(NSString *)com;

// 已缓存的在途列表（数组元素是上面那些键组成的字典，按更新时间倒序）
+ (NSArray<NSDictionary *> *)items;
+ (NSDate *)lastUpdated;

// 从取件记录原文里补齐运单号（不联网）
+ (void)scanRecords;

// 手动添加 / 移除
+ (void)addWaybill:(NSString *)num;
+ (void)removeWaybill:(NSString *)num;

// 30 分钟节流刷新；面板 / App 打开时调用即可
+ (void)refreshIfNeeded:(void (^)(BOOL changed))done;
// 强制刷新（下拉刷新 / 用户点「立即刷新」）
+ (void)refreshNow:(void (^)(NSInteger ok, NSInteger fail))done;
/// 3.4.5：只刷新一条运单（左滑「刷新轨迹」用），完成时回主线程
+ (void)refreshWaybill:(NSString *)num completion:(void (^)(BOOL ok))done;

// 状态码 → 中文
+ (NSString *)stateTextFor:(NSString *)state;

// 识别公司（本地规则，不联网）
+ (NSString *)companyForWaybill:(NSString *)num;
+ (NSString *)companyNameFor:(NSString *)com;

// 从一段文本里抽出运单号（返回去重后的数组）
+ (NSArray<NSString *> *)waybillsInText:(NSString *)text;

@end
