//
//  QKMParser.h — 取件快码 Assit / Author: AssitDev
//  本机正则解析：只处理传入的一段文本，不联网、不读取其它 App 数据。
//
#import <Foundation/Foundation.h>

@interface QKMParser : NSObject
/// 从一段短信 / 通知文本里解析出若干条取件码记录（已去重，未落盘）
+ (NSArray<NSDictionary *> *)recordsFromText:(NSString *)text section:(NSString *)section;
/// 3.5.1：「有快递待取，但通知正文里没有码」的提醒。
/// 菜鸟 / 丰巢 / 支付宝的推送基本都属于这种（「您有1个快递到丰巢柜啦！」），
/// 以前这类提醒会被整条丢掉，用户只觉得「收到一堆提示，插件一条都没抓到」。
/// 命中返回一条不含 code 的记录（kind=reminder），否则返回 nil。
+ (NSDictionary *)reminderFromText:(NSString *)text title:(NSString *)title section:(NSString *)section;
/// 只取码，用于剪贴板 / 手动输入的快速识别
/// 支持：8-3-2015 / 5-5-9-13 / A88123 / H-01485 / D4-7048 / 470812 / 凭0614-056取件
+ (NSArray<NSString *> *)codesFromText:(NSString *)text;
/// 归类：菜鸟 / 丰巢 / 各快递 / 美团 / 饿了么 / 其它
+ (NSString *)stationFromText:(NSString *)text section:(NSString *)section;
+ (NSString *)categoryFromText:(NSString *)text section:(NSString *)section;
/// 归一化：去空格、全角转半角、大写，用于跨来源去重
+ (NSString *)normalizeCode:(NSString *)code;
/// 3.5.6：来源的对外文案 —— bundle id（com.xs.fm 这类）换成「通知」，
/// 认识的包名换成 App 名（拼多多 / 淘宝 / 京东 / 抖音 / 小红书…），
/// 「支付宝 + com.xunmeng.pinduoduo」这种合并来源逐段处理
+ (NSString *)friendlySource:(NSString *)s;
/// 3.5.6：快递运单号标准（与在途 QKMTransit.looksLikeWaybill 同一套，参照各家短信格式）：
/// 12~16 位纯数字 / 2~4 个字母前缀 + 9~16 位数字 / 1Z + 16 位。
/// 详情接口 / 通知里捞到的「运单号」入库前都要过这一关，防止把别的数字当单号。
+ (BOOL)looksLikeWaybill:(NSString *)s;
/// 3.5.6：无码提醒的准入门槛 —— 文本里必须能看出包裹「在哪」（具体驿站 / 柜机 /
/// 货架品牌词）。支付宝「待取件通知」这类只有泛词的推送不再生成卡片。
+ (BOOL)hasParcelPlaceContext:(NSString *)text;

// ── 3.4.0 到期时间（本机推算，不联网）──
/// 从原文里读「今日21点前 / 24小时内 / 3天内 / X月X日」，读不到按业态给保守默认值
+ (NSDate *)deadlineFromText:(NSString *)text capturedAt:(NSDate *)date category:(NSString *)category;
/// 只认原文明确写了的到期时间，没写返回 nil（3.4.3：卡片倒计时不再用猜测值）
+ (NSDate *)explicitDeadlineFromText:(NSString *)text capturedAt:(NSDate *)date category:(NSString *)category;
/// 原文没注明到期时间时返回 nil —— 调用方据此隐藏倒计时
+ (NSDate *)deadlineForRecord:(NSDictionary *)record;
/// 「还剩 5 小时」/「今天 21 点前」/「已超 2 小时」；已取或原文没写到期时间 → 空串
+ (NSString *)deadlineTextForRecord:(NSDictionary *)record;
/// 2 小时内到期 / 已超时 → 需要高亮
+ (BOOL)isRecordUrgent:(NSDictionary *)record;
@end
