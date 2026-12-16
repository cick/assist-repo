//
//  QKMStore.h — 取件快码 Assit / Author: AssitDev
//  纯本机 plist 存储，App 与 SpringBoard 共享一份数据；不联网、不上传。
//
#import <Foundation/Foundation.h>

@interface QKMStore : NSObject
+ (instancetype)shared;
- (void)reload;                                   // 从磁盘重新读取
- (NSArray<NSDictionary *> *)records;            // 按时间倒序
- (NSUInteger)pendingCount;
- (NSString *)filePath;

/// 通知抓码（受总开关 / 抓码开关约束）；返回新增条数
- (NSInteger)ingestText:(NSString *)text section:(NSString *)section;
/// 3.5.1：通知里没有码、但确实是「有快递待取」的提醒，落一条无码记录。
/// 同一波推送（30 分钟内）只会有一张卡，不会一次冒出 5 条。
/// 返回 YES = 新建了卡片；NO = 合并进已有卡片 / 不构成提醒。
- (BOOL)ingestReminderText:(NSString *)text title:(NSString *)title section:(NSString *)section;
/// 这条记录是不是「无码提醒」
+ (BOOL)isReminder:(NSDictionary *)record;
/// 展示用的码位文字（提醒记录返回「待取件」）
+ (NSString *)displayCodeForRecord:(NSDictionary *)record;
/// 手动 / 剪贴板抓码（不受抓码开关约束）；返回新增条数
- (NSInteger)ingestText:(NSString *)text section:(NSString *)section
                  source:(NSString *)source force:(BOOL)force;
/// 直接按一条码落盘，返回是否真的新增（NO = 重复）
- (BOOL)addManualCode:(NSString *)code station:(NSString *)station
                  raw:(NSString *)raw source:(NSString *)source;

/// 3.5.2：把丰巢订单详情页捞到的真实信息（取件码 / 柜机 / 格口 / 运单号 / 入柜时间）
/// 合并进「待取件」那张卡；没有对应卡片时按码新建一条。返回 YES = 有改动
- (BOOL)mergeLockerDetail:(NSDictionary *)detail;

- (void)setDone:(BOOL)done forID:(NSString *)rid;- (void)removeID:(NSString *)rid;
- (void)clearDone;
- (void)prune;
@end
