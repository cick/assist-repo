//
//  QKMConfig.m — 取件快码 Assit / Author: AssitDev
//

#import "QKMConfig.h"

NSString *const QKMPrefsDomain                 = @"com.assitdev.qujiankuaima";
NSString *const QKMVersionString               = @"3.5.7";
NSString *const QKMAppScheme                  = @"qujiankuaima://";
NSString *const QKMPrefsDarwinNotification    = @"com.assitdev.qujiankuaima.prefsChanged";
NSString *const QKMPrefsLocalNotification     = @"QKMConfigPrefsDidChangeLocal";
NSString *const QKMCodesDarwinNotification    = @"com.assitdev.qujiankuaima.codesChanged";
NSString *const QKMForceMountDarwinNotification = @"com.assitdev.qujiankuaima.forceMount";
NSString *const QKMTestDarwinNotification     = @"com.assitdev.qujiankuaima.testIngest";

NSString *const QKMKeyID       = @"id";
NSString *const QKMKeyCode     = @"code";
NSString *const QKMKeyStation  = @"station";
NSString *const QKMKeyCategory = @"category";
NSString *const QKMKeyAddress  = @"address";
NSString *const QKMKeyRaw      = @"raw";
NSString *const QKMKeyDate     = @"date";
NSString *const QKMKeyExpire   = @"expire";
// 3.4.3：这条记录的到期时间是不是短信里「明说」的。
// 以前不管有没有写，都会按业态塞一个 36/72 小时的猜测值，
// 结果卡片右侧会出现一个和原文毫无关系的倒计时（「超 24h」+「明天 14 点前」自相矛盾）。
NSString *const QKMKeyExpireOK = @"expireExplicit";
NSString *const QKMKeyDone     = @"done";
NSString *const QKMKeySource   = @"source";
NSString *const QKMKeyKind     = @"kind";
NSString *const QKMKeyHint     = @"hint";
NSString *const QKMKeyHits     = @"hits";
NSString *const QKMKeyLocker   = @"locker";
NSString *const QKMKeySlot     = @"slot";
NSString *const QKMKeyWaybill  = @"waybill";
NSString *const QKMKeyInTime   = @"inTime";
NSString *const QKMKeyStaffPhone = @"staffPhone";

static UIColor *QKMRGB(CGFloat r, CGFloat g, CGFloat b) {
    return [UIColor colorWithRed:r/255.0 green:g/255.0 blue:b/255.0 alpha:1.0];
}

@interface QKMEntry ()
@property (nonatomic, copy, readwrite) NSString *key;
@property (nonatomic, copy, readwrite) NSString *title;
@property (nonatomic, copy, readwrite) NSString *subtitle;
@property (nonatomic, copy, readwrite) NSString *badge;
@property (nonatomic, strong, readwrite) UIColor *badgeColor;
@property (nonatomic, copy, readwrite) NSString *defaultURL;
@property (nonatomic, copy, readwrite) NSString *webURL;
@property (nonatomic, assign, readwrite) BOOL identity;
@end

@implementation QKMEntry
@end

static QKMEntry *QKMMake(BOOL identity, NSString *key, NSString *title, NSString *subtitle,
                         NSString *badge, UIColor *color, NSString *url, NSString *web) {
    QKMEntry *e = [[QKMEntry alloc] init];
    e.identity   = identity;
    e.key        = key;
    e.title      = title;
    e.subtitle   = subtitle;
    e.badge      = badge;
    e.badgeColor = color;
    e.defaultURL = url;
    e.webURL     = web;
    return e;
}

static NSUserDefaults *_qkmDefaults = nil;

static NSUserDefaults *QKMDefaults(void) {
    @synchronized([QKMConfig class]) {
        if (!_qkmDefaults) {
            _qkmDefaults = [[NSUserDefaults alloc] initWithSuiteName:QKMPrefsDomain];
            [_qkmDefaults registerDefaults:@{
                @"masterEnabled"  : @YES,
                @"bubbleEnabled"  : @YES,
                @"autoCapture"    : @YES,
                @"bannerEnabled"  : @YES,
                @"keepDays"       : @7,
                @"bubbleOpacity"  : @0.92,
                @"customKeywords" : @"",
                @"themeMode"      : @2,
                @"floatMenu"      : @YES,
                @"hiveAuto"       : @YES
            }];
            // 3.2.1：默认深链整体换了一版（丰巢 fcbox → hiveconsumer 等）。
            // 若用户之前保存过自定义 url_*，会盖住新默认值，这里做一次性清理。
            if ([_qkmDefaults integerForKey:@"linksRev"] < 321) {
                for (NSString *k in [[_qkmDefaults dictionaryRepresentation] allKeys]) {
                    if ([k hasPrefix:@"url_"]) [_qkmDefaults removeObjectForKey:k];
                }
                [_qkmDefaults setInteger:321 forKey:@"linksRev"];
                [_qkmDefaults synchronize];
            }
        }
        return _qkmDefaults;
    }
}

@implementation QKMConfig

/// 3.1.5 起默认配置直接指向各家 App 内的「取件 / 待取 / 身份码」页面，
/// 不再只是打开 App 首页。URL 全部来自各家 App 的 scheme 深链：
///  · 淘宝：taobao:// 内含 tbopen + h5Url= 参数的 H5 跳转（末端驿站取件平台）
///  · 拼多多：pinduoduo://com.xunmeng.pinduoduo/ + 页面路径
/// 打开失败（App 未安装）时自动退回 webURL。
+ (NSArray<QKMEntry *> *)identityEntries {
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[
            // 3.2.1：h5Url 必须整体 URL 编码，明文 https:// 会被淘宝当普通网页而不是 App 内页面
            QKMMake(YES, @"id_taobao", @"淘宝身份码",   @"驿站扫码出示", @"淘", QKMRGB(255, 90, 20),
                    @"taobao://m.taobao.com/tbopen/index.html?h5Url=https%3A%2F%2Fpages-fast.m.taobao.com%2Fwow%2Fz%2Funiapp%2F1011717%2Flast-mile-fe%2Fend-collect-platform%2Fidentity-code%3Fx-ssr%3Dtrue"
                    @"||tbopen://m.taobao.com/tbopen/index.html?h5Url=https%3A%2F%2Fpages-fast.m.taobao.com%2Fwow%2Fz%2Funiapp%2F1011717%2Flast-mile-fe%2Fend-collect-platform%2Fidentity-code%3Fx-ssr%3Dtrue"
                    @"||taobao://",
                    @"https://pages-fast.m.taobao.com/wow/z/uniapp/1011717/last-mile-fe/end-collect-platform/identity-code?x-ssr=true"),
            QKMMake(YES, @"id_pdd",    @"拼多多身份码", @"驿站扫码出示", @"拼", QKMRGB(226, 46, 31),
                    @"pinduoduo://com.xunmeng.pinduoduo/mdkd/package?tab=ID_CODE&entry_source=11"
                    @"||pinduoduo://com.xunmeng.pinduoduo/https://m.pinduoduo.net/mdkd/identificationCode"
                    @"||pinduoduo://",
                    @"https://m.pinduoduo.net/mdkd/package?entry_source=18&extra_params=from_wx_jump%3D1&p_channel=0"),
            QKMMake(YES, @"id_cainiao", @"菜鸟身份码",  @"驿站扫码出示", @"菜", QKMRGB(0, 160, 233),
                    @"cainiao://desktop/station_code||cainiao://router/station_code||cainiao://station||cainiao://",
                    @"https://www.cainiao.com"),
            QKMMake(YES, @"id_jd",     @"京东身份码",   @"订单内查看",   @"京", QKMRGB(225, 37, 27),
                    @"openapp.jdmobile://||openjd://", @"https://m.jd.com"),
        ];
    });
    return a;
}

/// 扫码入口。3.2.1 用「真机 InstallationProxy 读到的 CFBundleURLTypes」校准过：
///   菜鸟真实 scheme = cainiao（com.cainiao.cnwireless）
///   丰巢真实 scheme = hiveconsumer（com.fcbox.hiveconsumer）—— 原来的 fcbox:// 根本不存在，
///   所以 3.2.0 之前点「丰巢扫码」必然失败。这里的候选链按「scheme 一定存在 → 路径逐条降级」排序。
+ (NSArray<QKMEntry *> *)scanEntries {
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[
            // 3.2.1：本机扫码（App 内摄像头，不依赖第三方深链）。
            // 悬浮窗里点它会拉起桌面 App 的扫码页；App 里点它直接开相机。
            QKMMake(NO, @"s_local",   @"本机扫码", @"摄像头扫柜机码", @"扫", QKMRGB(16, 185, 129),
                    @"qkm-scan://local", @""),
            // 3.4.6：真机 InstallationProxy 确认菜鸟 scheme 只有 cainiao，
            // 且 cainiao://desktop/station_code 是已验证能进「特定功能页」的路由格式。
            // 3.4.9 真机复核：菜鸟二进制里 cainiao:// 一共只有 7 条路由
            // （desktop/station_code、importsms、startapp/miniapp、ads 等），**没有扫码路由**；
            // 扫码页是内部 VC（CNGScanViewController / CNGQuickPickScanViewController），
            // 且该 App 阻止 tweak 注入，动态探针也抓不到。因此这里只保留「拉起 App」，
            // 需要扫码请用「本机扫码」。canOpenURL 对同一 scheme 下任何路径都返回 YES，
            // 靠「打开是否成功」判断真路径是不可靠的 —— 以 deeplink.cnf 覆盖为准。
            QKMMake(NO, @"s_cainiao", @"菜鸟扫码", @"菜鸟 · 扫一扫取件", @"菜", QKMRGB(0, 160, 233),
                    @"cainiao://desktop/scan||cainiao://desktop/scanCode||cainiao://desktop/saoma"
                    @"||cainiao://desktop/qrcode||cainiao://desktop/scan_qr"
                    @"||cainiao://scan||cainiao://qrcode||cainiao://scanCode||cainiao://sweep"
                    @"||cainiao://home/scan||cainiao://router/scan||cainiao://page/scan"
                    @"||cainiao://station||cainiao://",
                    @"https://www.cainiao.com"),
            // 3.4.9 真机抓到的真实路由：SSH root + 独立探针轮询顶层 VC，
            // 从 App 二进制里挖出 hiveconsumer://system/controlcenter/scan，
            // 连续 3/3 冷启动直达 HiveConsumer.HomeScanPickupViewController（真扫码页）。
            // 旧的一串 hiveconsumer://scan / qrcode / openScan 全是猜的，只打开首页。
            QKMMake(NO, @"s_fcbox",   @"丰巢扫码", @"柜机扫码取件",     @"丰", QKMRGB(0, 178, 106),
                    @"hiveconsumer://system/controlcenter/scan?source=controlCenter"
                    @"||hiveconsumer://system/controlcenter/scan"
                    @"||hiveconsumer://scan||hiveconsumer://qrcode||hiveconsumer://scanCode"
                    @"||hiveconsumer://sweep||hiveconsumer://openScan||fcapp://scan"
                    @"||hiveconsumer://sweepCode||hiveconsumer://page/scan"
                    @"||com.fcbox.hiveconsumer://scan||hiveconsumer://",
                    @"https://m.fcbox.com"),
        ];
    });
    return a;
}

+ (NSArray<QKMEntry *> *)queryEntries {
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[
            QKMMake(NO, @"q_taobao",   @"淘宝待取",   @"我的订单·待收包裹", @"淘", QKMRGB(255, 90, 20),
                    @"taobao://m.taobao.com/tbopen/index.html?h5Url=https%3A%2F%2Fh5.m.taobao.com%2Fmlapp%2Folist.html"
                    @"||tbopen://m.taobao.com/tbopen/index.html?h5Url=https%3A%2F%2Fh5.m.taobao.com%2Fmlapp%2Folist.html"
                    @"||taobao://",
                    @"https://h5.m.taobao.com/mlapp/olist.html"),
            QKMMake(NO, @"q_pdd",      @"拼多多待取", @"待取件助手",       @"拼", QKMRGB(226, 46, 31),
                    @"pinduoduo://com.xunmeng.pinduoduo/psnl_goods_help.html?_t_module_name=assistant_pickup"
                    @"||pinduoduo://com.xunmeng.pinduoduo/mdkd/package"
                    @"||pinduoduo://",
                    @"https://m.pinduoduo.net/mdkd/package?entry_source=18&extra_params=from_wx_jump%3D1&p_channel=0"),
            QKMMake(NO, @"q_jd",       @"京东待取",   @"订单物流",         @"京", QKMRGB(225, 37, 27),
                    @"openjd://virtual?params=%7B%22category%22%3A%22jump%22%2C%22des%22%3A%22orderlist%22%7D"
                    @"||openapp.jdmobile://virtual?params=%7B%22category%22%3A%22jump%22%2C%22des%22%3A%22orderList%22%7D"
                    @"||openapp.jdmobile://",
                    @"https://order.jd.com/center/list.action"),
            // 正版 snssdk1128 与极速版 snssdk2329 拆成两条，各自独立配置、独立显示
            QKMMake(NO, @"q_douyin",   @"抖音待取",   @"商城订单·物流",     @"抖", QKMRGB(28, 28, 30),
                    @"snssdk1128://ecom_order_list||snssdk1128://mall/order/list"
                    @"||snssdk1128://wallet||snssdk1128://",
                    @"https://www.douyin.com"),
            QKMMake(NO, @"q_douyin_lite", @"抖音极速版", @"商城订单·物流",   @"抖", QKMRGB(48, 48, 52),
                    @"snssdk2329://ecom_order_list||snssdk2329://mall/order/list"
                    @"||snssdk2329://wallet||snssdk2329://",
                    @"https://www.douyin.com"),
            QKMMake(NO, @"q_xhs",      @"小红书待取", @"订单·物流",         @"红", QKMRGB(255, 36, 66),
                    @"xhsdiscover://rn/order/list||xhsdiscover://order/list"
                    @"||xhsdiscover://rn/goods/order/list||xhsdiscover://",
                    @"https://www.xiaohongshu.com"),
            QKMMake(NO, @"q_kuaishou", @"快手待取",   @"订单物流",         @"快", QKMRGB(255, 105, 30),
                    @"kwai://||ksnebula://", @"https://www.kuaishou.com"),
            QKMMake(NO, @"q_dewu",     @"得物待取",   @"订单物流",         @"得", QKMRGB(28, 28, 30),
                    @"dewuapp://m.dewu.com/router/order/buyer/orderList?tabId=0||dewuapp://||dewu://",
                    @"https://m.dewu.com"),
            QKMMake(NO, @"q_meituan",  @"美团取餐",   @"订单·取餐码",      @"美", QKMRGB(255, 200, 0),
                    @"imeituan://www.meituan.com", @"https://i.meituan.com"),
            QKMMake(NO, @"q_eleme",    @"饿了么取餐", @"订单·取餐码",      @"饿", QKMRGB(0, 145, 255),
                    @"eleme://", @"https://www.ele.me"),
        ];
    });
    return a;
}

+ (NSArray<QKMEntry *> *)allEntries {
    return [[[self identityEntries] arrayByAddingObjectsFromArray:[self queryEntries]]
            arrayByAddingObjectsFromArray:[self scanEntries]];
}

+ (NSString *)customKeyFor:(QKMEntry *)entry { return [@"url_" stringByAppendingString:entry.key]; }

+ (NSString *)urlForEntry:(QKMEntry *)entry {
    // 3.4.6 真机深链闭环 / 3.4.9 已落地：官方没公开扫码路径，靠 SSH root + 探针在真机上抓。
    // 抓到后把 /var/mobile/Media/Downloads/QujianKuaiMa/deeplink.cnf（plist）写进去即可，
    // 格式 {"s_cainiao":"cainiao://…","s_fcbox":"hiveconsumer://…"}，无需重新打包就生效。
    // 3.4.9 设备已写入 s_fcbox = hiveconsumer://system/controlcenter/scan?source=controlCenter，
    // 同时把这个值提升为默认首选，删掉 cnf 也不会退回旧的错误候选链。
    // 文件在 /var/mobile/Media 下，Mac 可用 AFC 直接写；每次调用都重读，改完立刻生效。
    NSDictionary *ov = [NSDictionary dictionaryWithContentsOfFile:
        @"/var/mobile/Media/Downloads/QujianKuaiMa/deeplink.cnf"];
    NSString *v = ov[entry.key];
    if ([v isKindOfClass:[NSString class]] && v.length) return v;
    NSString *custom = [QKMDefaults() stringForKey:[self customKeyFor:entry]];
    return custom.length ? custom : entry.defaultURL;
}

/// 把 "a||b||c" 拆成候选数组；自定义值同样支持 || 写法
+ (NSArray<NSString *> *)candidateURLsForEntry:(QKMEntry *)entry {
    NSString *raw = [self urlForEntry:entry] ?: @"";
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *p in [raw componentsSeparatedByString:@"||"]) {
        NSString *u = [p stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (u.length) [out addObject:u];
    }
    return out;
}

+ (void)setCustomURL:(NSString *)url forEntry:(QKMEntry *)entry {
    NSString *v = [url stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (v.length) [QKMDefaults() setObject:v forKey:[self customKeyFor:entry]];
    else [QKMDefaults() removeObjectForKey:[self customKeyFor:entry]];
    [QKMDefaults() synchronize];
}

+ (void)resetAllCustomURLs {
    for (QKMEntry *e in [self allEntries]) [QKMDefaults() removeObjectForKey:[self customKeyFor:e]];
    [QKMDefaults() synchronize];
}

#pragma mark - 3.3.0 排序 / 显示

static NSArray<QKMEntry *> *QKMGroupEntries(NSString *group) {
    if ([group isEqualToString:@"identity"]) return [QKMConfig identityEntries];
    if ([group isEqualToString:@"scan"])     return [QKMConfig scanEntries];
    return [QKMConfig queryEntries];
}

+ (QKMEntry *)entryForKey:(NSString *)key {
    if (!key.length) return nil;
    for (QKMEntry *e in [self allEntries]) if ([e.key isEqualToString:key]) return e;
    return nil;
}

/// 顺序规则：先按用户拖动保存的 key 顺序挑；剩下（新版本新增的入口）按默认顺序补在末尾。
+ (NSArray<QKMEntry *> *)entriesForGroup:(NSString *)group {
    NSArray<QKMEntry *> *defaults = QKMGroupEntries(group);
    NSArray *saved = [QKMDefaults() arrayForKey:[@"order_" stringByAppendingString:group]];
    NSMutableArray<QKMEntry *> *out = [NSMutableArray array];
    NSMutableSet *used = [NSMutableSet set];

    for (id k in saved) {
        if (![k isKindOfClass:[NSString class]] || [used containsObject:k]) continue;
        for (QKMEntry *e in defaults) {
            if ([e.key isEqualToString:k]) {
                [out addObject:e];
                [used addObject:k];
                break;
            }
        }
    }
    for (QKMEntry *e in defaults) {
        if ([used containsObject:e.key]) continue;
        [out addObject:e];      // 新增入口自动补在末尾
    }

    NSMutableArray<QKMEntry *> *visible = [NSMutableArray array];
    for (QKMEntry *e in out) if (![self entryHidden:e.key]) [visible addObject:e];
    return visible;
}

+ (NSArray<QKMEntry *> *)visibleAllEntries {
    NSMutableArray *a = [NSMutableArray array];
    [a addObjectsFromArray:[self entriesForGroup:@"identity"]];
    [a addObjectsFromArray:[self entriesForGroup:@"query"]];
    [a addObjectsFromArray:[self entriesForGroup:@"scan"]];
    return a;
}

+ (void)setOrder:(NSArray<NSString *> *)keys forGroup:(NSString *)group {
    if (!group.length) return;
    NSMutableArray *clean = [NSMutableArray array];
    for (id k in keys) {
        if ([k isKindOfClass:[NSString class]] && ![clean containsObject:k]) [clean addObject:k];
    }
    // 被隐藏的入口也要留在顺序表里，重新打开时位置不乱
    for (QKMEntry *e in QKMGroupEntries(group))
        if (![clean containsObject:e.key]) [clean addObject:e.key];

    [QKMDefaults() setObject:clean forKey:[@"order_" stringByAppendingString:group]];
    [QKMDefaults() synchronize];
}

+ (void)resetOrder {
    for (NSString *g in @[@"identity", @"query", @"scan"])
        [QKMDefaults() removeObjectForKey:[@"order_" stringByAppendingString:g]];
    [QKMDefaults() synchronize];
}

+ (BOOL)sortMode {
    id v = [QKMDefaults() objectForKey:@"sortMode"];
    return v ? [v boolValue] : NO;
}
+ (void)setSortMode:(BOOL)on {
    [QKMDefaults() setBool:on forKey:@"sortMode"]; [QKMDefaults() synchronize];
}

+ (BOOL)entryHidden:(NSString *)key {
    if (!key.length) return NO;
    return [[QKMDefaults() arrayForKey:@"entryHidden"] containsObject:key];
}
+ (void)setEntryHidden:(BOOL)hidden forKey:(NSString *)key {
    if (!key.length) return;
    NSMutableArray *a = [[QKMDefaults() arrayForKey:@"entryHidden"] mutableCopy] ?: [NSMutableArray array];
    if (hidden) { if (![a containsObject:key]) [a addObject:key]; }
    else [a removeObject:key];
    [QKMDefaults() setObject:a forKey:@"entryHidden"];
    [QKMDefaults() synchronize];
}
+ (void)resetAllVisibility {
    [QKMDefaults() removeObjectForKey:@"entryHidden"];
    [QKMDefaults() synchronize];
}

#pragma mark - 偏好

+ (BOOL)masterEnabled { return [QKMDefaults() boolForKey:@"masterEnabled"]; }
+ (void)setMasterEnabled:(BOOL)on {
    [QKMDefaults() setBool:on forKey:@"masterEnabled"]; [QKMDefaults() synchronize];
}
+ (BOOL)bubbleEnabled { return [QKMDefaults() boolForKey:@"bubbleEnabled"]; }
+ (void)setBubbleEnabled:(BOOL)on {
    [QKMDefaults() setBool:on forKey:@"bubbleEnabled"]; [QKMDefaults() synchronize];
}
+ (BOOL)autoCapture { return [QKMDefaults() boolForKey:@"autoCapture"]; }
+ (void)setAutoCapture:(BOOL)on {
    [QKMDefaults() setBool:on forKey:@"autoCapture"]; [QKMDefaults() synchronize];
}
+ (BOOL)bannerEnabled { return [QKMDefaults() boolForKey:@"bannerEnabled"]; }
+ (void)setBannerEnabled:(BOOL)on {
    [QKMDefaults() setBool:on forKey:@"bannerEnabled"]; [QKMDefaults() synchronize];
}
+ (NSInteger)keepDays {
    NSInteger d = [QKMDefaults() integerForKey:@"keepDays"];
    return d > 0 ? MIN(d, 90) : 7;
}
+ (void)setKeepDays:(NSInteger)d {
    [QKMDefaults() setInteger:MAX(1, MIN(d, 90)) forKey:@"keepDays"]; [QKMDefaults() synchronize];
}
+ (CGFloat)bubbleOpacity {
    CGFloat a = [QKMDefaults() doubleForKey:@"bubbleOpacity"];
    if (a < 0.35 || a > 1.0) return 0.92;
    return a;
}
+ (void)setBubbleOpacity:(CGFloat)a {
    [QKMDefaults() setDouble:MAX(0.35, MIN(1.0, a)) forKey:@"bubbleOpacity"];
    [QKMDefaults() synchronize];
}
// 3.5.6：竖条霓虹悬浮自己的透明度 —— 悬浮球和竖条是两种形态，用户想调的往往不一样
+ (CGFloat)dockOpacity {
    CGFloat a = [QKMDefaults() doubleForKey:@"dockOpacity"];
    if (a < 0.35 || a > 1.0) return 0.92;
    return a;
}
+ (void)setDockOpacity:(CGFloat)a {
    [QKMDefaults() setDouble:MAX(0.35, MIN(1.0, a)) forKey:@"dockOpacity"];
    [QKMDefaults() synchronize];
}
+ (NSString *)customKeywords { return [QKMDefaults() stringForKey:@"customKeywords"] ?: @""; }
+ (void)setCustomKeywords:(NSString *)s {
    [QKMDefaults() setObject:(s ?: @"") forKey:@"customKeywords"]; [QKMDefaults() synchronize];
}

+ (NSInteger)themeMode {
    // 用 objectForKey 判空：registerDefaults 已给 @2，但用户手动存过 0 也要能读到 0
    id v = [QKMDefaults() objectForKey:@"themeMode"];
    NSInteger m = [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 2;
    return (m == 0 || m == 1 || m == 2) ? m : 2;
}
+ (void)setThemeMode:(NSInteger)m {
    [QKMDefaults() setInteger:(m == 0 || m == 1) ? m : 2 forKey:@"themeMode"];
    [QKMDefaults() synchronize];
}

// ── 3.5.0 设置页配色主题 ──
+ (NSInteger)uiTheme {
    id v = [QKMDefaults() objectForKey:@"uiTheme"];
    NSInteger i = v ? [v integerValue] : 0;
    return (i >= 0 && i <= 2) ? i : 0;
}
+ (void)setUITheme:(NSInteger)t {
    [QKMDefaults() setInteger:(t >= 0 && t <= 2) ? t : 0 forKey:@"uiTheme"];
    [QKMDefaults() synchronize];
}
+ (BOOL)floatMenuEnabled {
    id v = [QKMDefaults() objectForKey:@"floatMenu"];
    if (!v) return YES;
    return [v boolValue];
}
+ (void)setFloatMenuEnabled:(BOOL)on {
    [QKMDefaults() setBool:on forKey:@"floatMenu"]; [QKMDefaults() synchronize];
}

#pragma mark - 3.3.0 液态风格 / 竖条霓虹

static BOOL QKMBoolPref(NSString *key, BOOL dflt) {
    id v = [QKMDefaults() objectForKey:key];
    return v ? [v boolValue] : dflt;
}
static void QKMSetBoolPref(NSString *key, BOOL on) {
    [QKMDefaults() setBool:on forKey:key]; [QKMDefaults() synchronize];
}
static CGFloat QKMDoublePref(NSString *key, CGFloat dflt, CGFloat lo, CGFloat hi) {
    id v = [QKMDefaults() objectForKey:key];
    if (!v) return dflt;
    CGFloat d = [v doubleValue];
    return (d < lo || d > hi) ? dflt : d;
}

+ (BOOL)liquidEnabled  { return QKMBoolPref(@"liquidEnabled", NO); }
+ (void)setLiquidEnabled:(BOOL)on { QKMSetBoolPref(@"liquidEnabled", on); }
+ (BOOL)liquidFloat    { return QKMBoolPref(@"liquidFloat", YES); }
+ (void)setLiquidFloat:(BOOL)on { QKMSetBoolPref(@"liquidFloat", on); }
+ (BOOL)liquidApp      { return QKMBoolPref(@"liquidApp", YES); }
+ (void)setLiquidApp:(BOOL)on { QKMSetBoolPref(@"liquidApp", on); }

// 3.5.2：收到「待取件」提醒后，自动进丰巢把订单详情的取件码 / 柜机 / 格口取回来
// 3.5.2：按 Bundle ID 直接拉起 App。
// openURL 在 SpringBoard 里对「空 host 的 scheme」（hiveconsumer://）经常静默失败，
// 真机验证过：日志说拉起了、进程却没有。走 LSApplicationWorkspace 更稳。
+ (BOOL)openAppWithBundleID:(NSString *)bid {
    if (!bid.length) return NO;
    @try {
        Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
        id ws = [wsCls performSelector:NSSelectorFromString(@"defaultWorkspace")];
        SEL op = NSSelectorFromString(@"openApplicationWithBundleID:");
        if (ws && [ws respondsToSelector:op]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            [ws performSelector:op withObject:bid];
#pragma clang diagnostic pop
            return YES;
        }
    } @catch (__unused NSException *e) {}
    return NO;
}

+ (BOOL)hiveAuto       { return QKMBoolPref(@"hiveAuto", YES); }
+ (void)setHiveAuto:(BOOL)on { QKMSetBoolPref(@"hiveAuto", on); }

+ (CGFloat)liquidStrength { return QKMDoublePref(@"liquidStrength", 0.62, 0.15, 1.0); }
+ (void)setLiquidStrength:(CGFloat)v {
    [QKMDefaults() setDouble:MAX(0.15, MIN(1.0, v)) forKey:@"liquidStrength"];
    [QKMDefaults() synchronize];
}
+ (CGFloat)liquidBlur { return QKMDoublePref(@"liquidBlur", 0.78, 0.15, 1.0); }
+ (void)setLiquidBlur:(CGFloat)v {
    [QKMDefaults() setDouble:MAX(0.15, MIN(1.0, v)) forKey:@"liquidBlur"];
    [QKMDefaults() synchronize];
}
+ (CGFloat)liquidCorner { return QKMDoublePref(@"liquidCorner", 22, 8, 34); }
+ (void)setLiquidCorner:(CGFloat)v {
    [QKMDefaults() setDouble:MAX(8, MIN(34, v)) forKey:@"liquidCorner"];
    [QKMDefaults() synchronize];
}

+ (BOOL)dockEnabled { return QKMBoolPref(@"dockEnabled", NO); }
+ (void)setDockEnabled:(BOOL)on { QKMSetBoolPref(@"dockEnabled", on); }
+ (NSInteger)dockNeon {
    id v = [QKMDefaults() objectForKey:@"dockNeon"];
    NSInteger i = v ? [v integerValue] : 0;
    return (i >= 0 && i <= 4) ? i : 0;
}
+ (void)setDockNeon:(NSInteger)idx {
    [QKMDefaults() setInteger:(idx >= 0 && idx <= 4) ? idx : 0 forKey:@"dockNeon"];
    [QKMDefaults() synchronize];
}
+ (NSInteger)dockSide {
    id v = [QKMDefaults() objectForKey:@"dockSide"];
    NSInteger i = v ? [v integerValue] : 1;
    return (i == 0 || i == 1) ? i : 1;
}
+ (void)setDockSide:(NSInteger)side {
    [QKMDefaults() setInteger:(side == 0) ? 0 : 1 forKey:@"dockSide"];
    [QKMDefaults() synchronize];
}
+ (CGFloat)dockY { return QKMDoublePref(@"dockY", 0.45, 0.10, 0.90); }
+ (void)setDockY:(CGFloat)ratio {
    [QKMDefaults() setDouble:MAX(0.10, MIN(0.90, ratio)) forKey:@"dockY"];
    [QKMDefaults() synchronize];
}

+ (BOOL)dockFree { return QKMBoolPref(@"dockFree", NO); }
+ (void)setDockFree:(BOOL)on { QKMSetBoolPref(@"dockFree", on); }
+ (CGFloat)dockX { return QKMDoublePref(@"dockX", 0.5, 0.03, 0.97); }
+ (void)setDockX:(CGFloat)ratio {
    [QKMDefaults() setDouble:MAX(0.03, MIN(0.97, ratio)) forKey:@"dockX"];
    [QKMDefaults() synchronize];
}

/// 3.5.1：无码提醒卡片点一下要「跳去能看码的 App」。
/// 先在来源 App（支付宝 / 微信 / 菜鸟 / 丰巢）里找，再按驿站品牌兜底。
/// 返回值按优先级排好，调用方依次尝试；最后一条是网页兜底。
+ (NSArray<NSString *> *)openCandidatesForStation:(NSString *)station source:(NSString *)source {
    NSMutableArray *out = [NSMutableArray array];
    void (^add)(NSString *) = ^(NSString *s) {
        if (s.length && ![out containsObject:s]) [out addObject:s];
    };
    NSString *src = source ?: @"";
    NSString *st = station ?: @"";

    if ([src containsString:@"支付宝"])      add(@"alipay://");
    if ([src containsString:@"微信"])        add(@"weixin://");
    if ([src containsString:@"菜鸟"])        add(@"cainiao://");
    if ([src containsString:@"丰巢"])        add(@"hiveconsumer://");
    if ([src containsString:@"美团"])        add(@"imeituan://");
    if ([src containsString:@"饿了么"])      add(@"eleme://");

    if ([st containsString:@"丰巢"] || [st containsString:@"蜜罐"] ||
        [st containsString:@"云柜"] || [st containsString:@"快递柜"]) {
        add(@"hiveconsumer://"); add(@"cainiao://");
    } else if ([st containsString:@"菜鸟"] || [st containsString:@"驿站"] ||
               [st containsString:@"兔喜"] || [st containsString:@"妈妈"]) {
        add(@"cainiao://");
    } else if ([st containsString:@"美团"])  { add(@"imeituan://");
    } else if ([st containsString:@"饿了么"]) { add(@"eleme://"); }

    add(@"cainiao://");
    add(@"alipay://");
    return out;
}

+ (void)postPrefsChanged {
    // 3.5.0：先发进程内通知 —— App 里点开关后，设置页 / 首页 / TabBar / 悬浮菜单
    // 必须当场跟着变，不能等 Darwin 通知绕一圈（那还要等下一个 runloop）。
    // 所有 UI 观察者都要求主线程，后台调用先切主线程，避免一边改界面一边读盘。
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self postPrefsChanged]; });
        return;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:QKMPrefsLocalNotification object:nil];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)QKMPrefsDarwinNotification, NULL, NULL, true);
}

+ (void)reloadFromDisk {
    CFPreferencesAppSynchronize((__bridge CFStringRef)QKMPrefsDomain);
    @synchronized([QKMConfig class]) { _qkmDefaults = nil; }
}

#pragma mark - 路径

static NSString *_qkmSharedDir = nil;

+ (NSString *)sharedDir {
    @synchronized([QKMConfig class]) {
        if (_qkmSharedDir) return _qkmSharedDir;
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray *candidates = @[
            @"/var/mobile/Library/Application Support/QujianKuaiMa",
            [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/QujianKuaiMa"],
            [NSTemporaryDirectory() stringByAppendingPathComponent:@"QujianKuaiMa"]
        ];
        for (NSString *p in candidates) {
            NSError *err = nil;
            if ([fm createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:&err]) {
                NSString *probe = [p stringByAppendingPathComponent:@".write_test"];
                if ([@"ok" writeToFile:probe atomically:YES encoding:NSUTF8StringEncoding error:nil]) {
                    [fm removeItemAtPath:probe error:nil];
                    _qkmSharedDir = p;
                    return p;
                }
            }
        }
        _qkmSharedDir = candidates[0];
        return _qkmSharedDir;
    }
}

+ (NSString *)codesFilePath   { return [[self sharedDir] stringByAppendingPathComponent:@"codes.plist"]; }
+ (NSString *)installLogPath  { return [[self sharedDir] stringByAppendingPathComponent:@"install.log"]; }

/// 这个目录位于 /var/mobile/Media 下，能被 USB AFC 读到，用于本机实时调试；
/// 只写调试状态，不写取件码正文。
static NSString *_qkmStatusDir = nil;

+ (NSString *)statusDir {
    if (_qkmStatusDir) return _qkmStatusDir;
    NSString *p = @"/var/mobile/Media/Downloads/QujianKuaiMa";
    [[NSFileManager defaultManager] createDirectoryAtPath:p
                           withIntermediateDirectories:YES attributes:nil error:nil];
    _qkmStatusDir = p;
    return p;
}
+ (NSString *)statusFilePath { return [[self statusDir] stringByAppendingPathComponent:@"status.txt"]; }

/// 3.1.1：改成纯追加，不再每次「读全文 + 拼串 + 原子重写」，
/// 避免 SpringBoard 主线程因频繁同步 I/O 被拖慢。
+ (void)writeStatus:(NSString *)line {
    @synchronized([QKMConfig class]) {
        @try {
            NSString *p = [self statusFilePath];
            NSFileManager *fm = [NSFileManager defaultManager];
            if (![fm fileExistsAtPath:p]) [fm createFileAtPath:p contents:nil attributes:nil];
            NSDictionary *attr = [fm attributesOfItemAtPath:p error:nil];
            if ([[attr objectForKey:NSFileSize] unsignedLongLongValue] > 65536) {
                NSString *tail = [NSString stringWithContentsOfFile:p
                    encoding:NSUTF8StringEncoding error:nil] ?: @"";
                if (tail.length > 20000) tail = [tail substringFromIndex:tail.length - 20000];
                [tail writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
            }
            NSDateFormatter *f = [[NSDateFormatter alloc] init];
            f.dateFormat = @"MM-dd HH:mm:ss";
            NSString *entry = [NSString stringWithFormat:@"[%@] %@\n",
                [f stringFromDate:[NSDate date]], line ?: @""];
            NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
            if (fh) {
                [fh seekToEndOfFile];
                [fh writeData:[entry dataUsingEncoding:NSUTF8StringEncoding]];
                [fh closeFile];
            }
        } @catch (__unused NSException *e) {}
    }
}
+ (NSString *)readStatus {
    return [NSString stringWithContentsOfFile:[self statusFilePath]
                                     encoding:NSUTF8StringEncoding error:nil] ?: @"";
}
+ (void)clearStatus { [@"" writeToFile:[self statusFilePath] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }

#pragma mark - 3.1.1 启动保护

+ (NSString *)safeModeFilePath {
    return [[self statusDir] stringByAppendingPathComponent:@"safe.txt"];
}
+ (BOOL)safeMode {
    return [[NSFileManager defaultManager] fileExistsAtPath:[self safeModeFilePath]];
}
+ (void)setSafeMode:(BOOL)on {
    NSString *p = [self safeModeFilePath];
    if (on) [@"1" writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
    else [[NSFileManager defaultManager] removeItemAtPath:p error:nil];
}
+ (NSString *)bootFilePath {
    return [[self statusDir] stringByAppendingPathComponent:@"boot.txt"];
}
/// 启动时累加；只有「没走到 noteBootSuccess」的异常重启才会连续累加。
+ (BOOL)noteBootAndShouldBail {
    @try {
        NSString *p = [self bootFilePath];
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        NSString *s = [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:nil];
        NSInteger count = 0;
        NSTimeInterval first = now;
        NSArray *a = [s componentsSeparatedByString:@"|"];
        if (a.count == 2) { count = [a[0] integerValue]; first = [a[1] doubleValue]; }
        if (first <= 0 || now < first || now - first > 90) { count = 0; first = now; }
        count += 1;
        [[NSString stringWithFormat:@"%ld|%.0f", (long)count, first]
            writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
        if (count >= 3) {
            [self setSafeMode:YES];
            [self writeStatus:[NSString stringWithFormat:
                @"★ 90 秒内连续启动 %ld 次未完成挂载，自动进入安全模式（桌面优先；升级修复版后删掉 safe.txt 即恢复）",
                (long)count]];
            return YES;
        }
    } @catch (__unused NSException *e) {}
    return NO;
}
+ (void)noteBootSuccess {
    [[NSFileManager defaultManager] removeItemAtPath:[self bootFilePath] error:nil];
}

+ (void)postCodesChanged {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)QKMCodesDarwinNotification, NULL, NULL, true);
}

+ (void)markInjected {
    NSString *s = [NSString stringWithFormat:@"%.0f", [[NSDate date] timeIntervalSince1970]];
    [s writeToFile:[[self sharedDir] stringByAppendingPathComponent:@"injected.txt"]
        atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [self writeStatus:[NSString stringWithFormat:@"tweak 已注入 · 进程=%@ · 数据目录=%@",
        [[NSProcessInfo processInfo] processName], [self sharedDir]]];
}

+ (BOOL)injectionDetected {
    NSString *p = [[self sharedDir] stringByAppendingPathComponent:@"injected.txt"];
    NSString *s = [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:nil];
    if (!s.length) return NO;
    NSTimeInterval t = [s doubleValue];
    return t > 0 && ([[NSDate date] timeIntervalSince1970] - t) < 86400;
}

@end
