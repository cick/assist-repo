//
//  QKMTransit.m — 取件快码 Assit / Author: AssitDev
//
//  在途快递：单号来源 = 已抓到的短信 / 通知原文 + 用户手动添加。
//  轨迹查询走快递100 的公开网页接口（无需 key、无需登录）：
//    GET https://www.kuaidi100.com/query?type=<com>&postid=<num>&temp=<rand>
//  返回标准 JSON：{"message":"ok","state":"0..7","data":[{"time":"…","context":"…"}]}
//  查不到时 message 仍是 ok 但 data 里只有「查无结果」，此时保留上一条缓存。
//
//  隐私：所有请求只带运单号本身，不带手机号、不带设备标识；
//  轨迹只写本机 transit.plist，30 分钟才刷新一次，避免被接口限流。
//

#import "QKMTransit.h"
#import "QKMConfig.h"
#import "QKMStore.h"

NSString *const QKMTransitKeyNum       = @"num";
NSString *const QKMTransitKeyCom       = @"com";
NSString *const QKMTransitKeyComName   = @"comName";
NSString *const QKMTransitKeyState     = @"state";
NSString *const QKMTransitKeyStateText = @"stateText";
NSString *const QKMTransitKeyLatest    = @"latest";
NSString *const QKMTransitKeyLatestTime= @"latestTime";
NSString *const QKMTransitKeyUpdated   = @"updated";
NSString *const QKMTransitKeyTraces    = @"traces";
NSString *const QKMTransitKeyFrom      = @"from";
NSString *const QKMTransitKeyVerified  = @"verified";

static NSString *const kTransitFile   = @"transit.plist";
static NSString *const kTransitSwitch = @"transitEnabled";
static NSString *const kAutoPullKey   = @"transitAutoPull";
static NSString *const kPullKeyPrefix = @"transitPull.";
static NSString *const kScanStampKey  = @"transitScanStamp";
static NSString *const kPullMigrateKey = @"transitPullMigrate345";
static const NSTimeInterval kThrottle = 30 * 60.0;
static const NSTimeInterval kScanEvery = 10 * 60.0;   // App 扫描最短间隔
static const NSInteger kMaxItems      = 12;
static const NSInteger kMaxNewPerPull = 6;            // 一次最多新增几单，防止刷屏

#pragma mark - 3.4.4 支持的 App

static NSUserDefaults *QKMTransitDefaults(void);

/// 3.4.5：能自动拉单号的 App。不再只测淘宝 —— 主流电商 / 物流 App 全部覆盖，
/// 默认全部开启（用户可以单独关掉某一个，或用「全部关闭」一次关完）。
/// bundles 里放同一 App 的其它 Bundle ID（不同版本 / 极速版 / 改过名的），
/// 找不到主容器时挨个试，避免因为 Bundle ID 记不准就漏掉一个快递。
static NSArray<NSDictionary *> *QKMAppDefs(void) {
    static NSArray *a;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[
            @{ @"bundle": @"com.taobao.taobao4iphone", @"name": @"淘宝",   @"on": @YES,
               @"bundles": @[@"com.taobao.taobao4iphone", @"com.taobao.taobao"] },
            @{ @"bundle": @"com.taobao.tmall",         @"name": @"天猫",   @"on": @YES,
               @"bundles": @[@"com.taobao.tmall", @"com.taobao.tmall4iphone"] },
            @{ @"bundle": @"com.360buy.jdmobile",      @"name": @"京东",   @"on": @YES,
               @"bundles": @[@"com.360buy.jdmobile", @"com.jd.jdmobile"] },
            @{ @"bundle": @"com.xunmeng.pinduoduo",    @"name": @"拼多多", @"on": @YES,
               @"bundles": @[@"com.xunmeng.pinduoduo"] },
            @{ @"bundle": @"com.ss.iphone.ugc.Aweme",  @"name": @"抖音",   @"on": @YES,
               @"bundles": @[@"com.ss.iphone.ugc.Aweme", @"com.ss.iphone.ugc.Aweme.Lite"] },
            @{ @"bundle": @"com.jiangjia.gif",         @"name": @"快手",   @"on": @YES,
               @"bundles": @[@"com.jiangjia.gif", @"com.kuaishou.iphone", @"com.gifshow.Kwai"] },
            @{ @"bundle": @"com.xingin.discover",      @"name": @"小红书", @"on": @YES,
               @"bundles": @[@"com.xingin.discover"] },
            @{ @"bundle": @"com.taobao.fleamarket",    @"name": @"闲鱼",   @"on": @YES,
               @"bundles": @[@"com.taobao.fleamarket", @"com.taobao.idlefish"] },
            @{ @"bundle": @"com.tencent.xin",          @"name": @"微信",   @"on": @YES,
               @"bundles": @[@"com.tencent.xin"] },
            @{ @"bundle": @"com.alipay.iphoneclient",  @"name": @"支付宝", @"on": @YES,
               @"bundles": @[@"com.alipay.iphoneclient"] },
            @{ @"bundle": @"com.cainiao.wireless",     @"name": @"菜鸟",   @"on": @YES,
               @"bundles": @[@"com.cainiao.wireless", @"com.cainiao.iphone", @"com.cainiao.cn"] },
            @{ @"bundle": @"com.poizon.app",           @"name": @"得物",   @"on": @YES,
               @"bundles": @[@"com.poizon.app", @"com.siwuai.app", @"com.dewu.app"] },
            @{ @"bundle": @"com.vipshop.iphone",       @"name": @"唯品会", @"on": @YES,
               @"bundles": @[@"com.vipshop.iphone"] },
            @{ @"bundle": @"com.sfexpress.iphone",     @"name": @"顺丰",   @"on": @YES,
               @"bundles": @[@"com.sfexpress.iphone", @"com.sf-express.iphone"] },
            @{ @"bundle": @"com.suning.SuningEBuy",    @"name": @"苏宁",   @"on": @YES,
               @"bundles": @[@"com.suning.SuningEBuy"] },
        ];
    });
    return a;
}

/// 3.4.5 老版本升级：3.4.4 只默认开淘宝并把其它 App 写成了 NO，
/// 这里一次性把全部来源打开，用户之后手动关掉的仍会被尊重。
static void QKMMigratePullDefaults(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSUserDefaults *d = QKMTransitDefaults();
        if ([d objectForKey:kPullMigrateKey]) return;
        for (NSDictionary *def in QKMAppDefs()) {
            NSString *bid = def[@"bundle"];
            [d setBool:YES forKey:[kPullKeyPrefix stringByAppendingString:bid]];
        }
        [d setBool:YES forKey:kPullMigrateKey];
        [d synchronize];
    });
}

static NSUserDefaults *QKMTransitDefaults(void) {
    static NSUserDefaults *d = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = [[NSUserDefaults alloc] initWithSuiteName:QKMPrefsDomain];
    });
    return d;
}

static NSMutableDictionary *QKMTransitStore(void) {
    NSString *p = [[QKMConfig sharedDir] stringByAppendingPathComponent:kTransitFile];
    id obj = [NSDictionary dictionaryWithContentsOfFile:p];
    NSMutableDictionary *store = [obj isKindOfClass:[NSDictionary class]]
        ? [obj mutableCopy] : [NSMutableDictionary dictionary];
    if (![store[@"list"] isKindOfClass:[NSArray class]]) store[@"list"] = [NSMutableArray array];
    else store[@"list"] = [store[@"list"] mutableCopy];
    return store;
}

static void QKMTransitSave(NSDictionary *store) {
    NSString *p = [[QKMConfig sharedDir] stringByAppendingPathComponent:kTransitFile];
    @try { [store writeToFile:p atomically:YES]; }
    @catch (__unused NSException *e) {}
}

/// 3.4.5：快递100 在「查不到 / 公司猜错 / 限流」时也会返回 state=2（疑难），
/// 卡片右上角就会莫名出现一个「异常」标签。只有轨迹正文里真的写了异常词才认，
/// 否则按运输中处理；正文写了「已签收」则一律按签收算。
static NSString *QKMEffectiveState(NSString *state, NSArray<NSDictionary *> *traces,
                                   NSString *latest) {
    if (![state isKindOfClass:[NSString class]] || !state.length) state = @"0";
    if ([latest containsString:@"已签收"] || [latest containsString:@"签收成功"]) return @"3";

    static NSArray *badWords;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        badWords = @[@"异常", @"疑难", @"滞留", @"问题件", @"拒收", @"退回",
                     @"无法投递", @"派送失败", @"延误", @"破损", @"丢失", @"地址不详"];
    });
    BOOL reallyBad = NO;
    for (NSDictionary *tr in traces) {
        NSString *ctx = tr[@"context"] ?: @"";
        for (NSString *w in badWords) {
            if ([ctx rangeOfString:w].location != NSNotFound) { reallyBad = YES; break; }
        }
        if (reallyBad) break;
    }
    if (!reallyBad && ([state isEqualToString:@"2"] || [state isEqualToString:@"4"] ||
                       [state isEqualToString:@"6"] || [state isEqualToString:@"7"] ||
                       [state isEqualToString:@"13"] || [state isEqualToString:@"14"])) {
        return @"0";
    }
    return state;
}

/// 轨迹全是「查无结果 / 暂无物流」这类占位文案时，视为这次没查到，保留旧缓存
static BOOL QKMAllPlaceholderTraces(NSArray<NSDictionary *> *traces) {
    if (!traces.count) return YES;
    NSArray *words = @[@"查无结果", @"暂无物流", @"暂无轨迹", @"暂无查询", @"单号不存在", @"请稍后"];
    for (NSDictionary *tr in traces) {
        NSString *ctx = tr[@"context"] ?: @"";
        BOOL placeholder = NO;
        for (NSString *w in words) {
            if ([ctx rangeOfString:w].location != NSNotFound) { placeholder = YES; break; }
        }
        if (!placeholder) return NO;
    }
    return YES;
}

@interface QKMTransit ()
/// 只在内部用的同步校验：真能查到轨迹才算一票真快递
+ (BOOL)verifyWaybill:(NSString *)num com:(NSString *)com;
@end

@implementation QKMTransit

#pragma mark - 开关

+ (BOOL)enabled {
    id v = [QKMTransitDefaults() objectForKey:kTransitSwitch];
    return v ? [QKMTransitDefaults() boolForKey:kTransitSwitch] : YES;
}

+ (void)setEnabled:(BOOL)on {
    [QKMTransitDefaults() setBool:on forKey:kTransitSwitch];
    [QKMTransitDefaults() synchronize];
}

#pragma mark - 读缓存

+ (NSArray<NSDictionary *> *)items {
    NSArray *list = QKMTransitStore()[@"list"];
    NSMutableArray *out = [NSMutableArray array];
    for (id it in list) if ([it isKindOfClass:[NSDictionary class]]) [out addObject:it];
    // 已签收的沉到最下面，其余按更新时间倒序
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        BOOL sa = [a[QKMTransitKeyState] isEqualToString:@"3"];
        BOOL sb = [b[QKMTransitKeyState] isEqualToString:@"3"];
        if (sa != sb) return sa ? NSOrderedDescending : NSOrderedAscending;
        NSDate *da = a[QKMTransitKeyUpdated], *db = b[QKMTransitKeyUpdated];
        if (![da isKindOfClass:[NSDate class]]) da = [NSDate distantPast];
        if (![db isKindOfClass:[NSDate class]]) db = [NSDate distantPast];
        return [db compare:da];
    }];
    return out;
}

+ (NSDate *)lastUpdated {
    id d = QKMTransitStore()[@"updated"];
    return [d isKindOfClass:[NSDate class]] ? d : nil;
}

#pragma mark - 单号识别

/// 公司代码 → 中文名
+ (NSString *)companyNameFor:(NSString *)com {
    static NSDictionary *map = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            @"shunfeng"      : @"顺丰速运",
            @"yuantong"      : @"圆通速递",
            @"zhongtong"     : @"中通快递",
            @"shentong"      : @"申通快递",
            @"yunda"         : @"韵达速递",
            @"jtexpress"     : @"极兔速递",
            @"jd"            : @"京东物流",
            @"ems"           : @"EMS",
            @"youzhengguonei": @"邮政快递包裹",
            @"debangwuliu"   : @"德邦快递",
            @"huitongkuaidi" : @"百世快递",
            @"tiantian"      : @"天天快递",
            @"upsen"         : @"UPS",
            @"zhaijisong"    : @"宅急送",
            @"kuayue"        : @"跨越速运",
            @"ane"           : @"安能物流",
        };
    });
    return map[com ?: @""] ?: (com.length ? com.uppercaseString : @"快递");
}

/// 只认主流快递。
/// 快递100 的 autonumber 对「像单号的数字」一律硬凑一个公司出来（淘宝订单号、
/// 京东订单号经常被认成 SUTENG / 速腾 这类小众公司），照着它入库就会在「在途」
/// 里冒出一条用户根本没有的快递，还带着别家的轨迹。这里列白名单，名单外的
/// 一律当没认出来，宁可显示「待识别」也不编一条假快递。
+ (BOOL)isTrustedCom:(NSString *)com {
    if (![com isKindOfClass:[NSString class]] || !com.length) return NO;
    static NSSet *ok = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ok = [NSSet setWithArray:@[
            @"shunfeng", @"yuantong", @"zhongtong", @"shentong", @"yunda",
            @"jtexpress", @"jd", @"ems", @"youzhengguonei", @"youzhengguoji",
            @"debangwuliu", @"huitongkuaidi", @"tiantian", @"ups", @"zhaijisong",
            @"kuayue", @"ane", @"shunfengkuaiyun", @"xinfengwuliu", @"zhongtongkuaiyun",
            @"shentongwuliu", @"yuantongkuaidi", @"cainiao", @"debangkuaidi",
        ]];
    });
    return [ok containsObject:com.lowercaseString];
}

+ (NSString *)companyForWaybill:(NSString *)num {
    if (!num.length) return nil;
    NSString *u = [num uppercaseString];
    // 字母前缀是各家自己规定的，可靠
    NSArray *pref = @[@"SF", @"YT", @"JD", @"JT", @"TT", @"DP", @"YD", @"EMS", @"ZJS", @"KYE", @"ANE"];
    NSArray *code = @[@"shunfeng", @"yuantong", @"jd", @"jtexpress", @"tiantian",
                      @"debangwuliu", @"yunda", @"ems", @"zhaijisong", @"kuayue", @"ane"];
    for (NSUInteger i = 0; i < pref.count; i++) {
        if ([u hasPrefix:pref[i]]) return code[i];
    }
    if ([u hasPrefix:@"1Z"]) return @"upsen";
    if ([u hasPrefix:@"CN"] || ([u hasPrefix:@"E"] && [u hasSuffix:@"CN"])) return @"ems";
    // 3.4.4：纯数字不再本地猜。
    // 申通 773/778、中通 75/78、韵达 43、圆通 YT… 的号段大面积重叠，
    // 之前 77 开头被回退成顺丰就是因为「猜」错了。归属一律交给联网识别。
    return nil;
}

/// 单号形状：只做「像不像」，不做「是哪家」。
+ (BOOL)looksLikeWaybill:(NSString *)s {
    if (s.length < 8 || s.length > 22) return NO;
    static NSRegularExpression *re = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:
             @"^(?:(?:1Z[0-9A-Za-z]{16})|(?:[A-Za-z]{2,4}[0-9]{9,16})|(?:[0-9]{12,16}))$"
             options:0 error:nil];
    });
    if (!re) return NO;
    return [re numberOfMatchesInString:s options:0 range:NSMakeRange(0, s.length)] == 1;
}


+ (NSArray<NSString *> *)waybillsInText:(NSString *)text {
    if (!text.length) return @[];
    // UPS 是 1Z + 16 位混合；其余是字母前缀 + 数字，或 12~16 位纯数字
    NSString *pattern = @"(?<![0-9A-Za-z])((?:1Z[0-9A-Za-z]{16})|(?:[A-Za-z]{2,4}[0-9]{9,16})|(?:[0-9]{12,16}))(?![0-9A-Za-z])";
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                       options:0 error:nil];
    if (!re) return @[];
    NSMutableArray *out = [NSMutableArray array];
    [re enumerateMatchesInString:text options:0 range:NSMakeRange(0, text.length)
                      usingBlock:^(NSTextCheckingResult *m, __unused NSMatchingFlags f, __unused BOOL *stop) {
        NSString *s = [[text substringWithRange:m.range] uppercaseString];
        // 只校验形状：12~16 位纯数字 / 字母+数字 / 1Z+16 位
        if (![self looksLikeWaybill:s]) return;
        if (![out containsObject:s]) [out addObject:s];
    }];
    return out;
}

+ (void)scanRecords {
    if (![self enabled]) return;
    NSMutableDictionary *store = QKMTransitStore();
    NSMutableArray *list = store[@"list"];
    NSMutableSet *known = [NSMutableSet set];
    for (NSDictionary *it in list) if (it[QKMTransitKeyNum]) [known addObject:it[QKMTransitKeyNum]];

    NSMutableArray *fresh = [NSMutableArray array];
    for (NSDictionary *r in [[QKMStore shared] records]) {
        NSString *raw = r[QKMKeyRaw];
        if (![raw isKindOfClass:[NSString class]]) raw = @"";
        NSString *head = r[QKMKeyStation] ?: @"";
        NSString *blob = [raw stringByAppendingString:head];
        for (NSString *num in [self waybillsInText:blob]) {
            if ([known containsObject:num]) continue;
            [known addObject:num];
            [fresh addObject:num];
        }
    }
    if (!fresh.count) return;

    // 3.4.6 回归修复：3.4.5 为了让「申通不再被猜成顺丰」，把纯数字号段猜测整个去掉了，
    // 这里却还留着 `if (!com) continue`，结果短信里的 13 位纯数字运单号一个都进不了在途。
    // 现在改成：先按「识别中」入库，再交给 autonumber 联网认公司，跟手动添加走同一条路。
    for (NSString *num in fresh) {
        NSString *com = [self companyForWaybill:num] ?: @"";
        [self insertWaybill:num com:com
                       name:com.length ? [self companyNameFor:com] : @"识别中"
                       from:@"短信" verified:com.length > 0];
        if (!com.length) {
            [self resolveCompany:num completion:^(NSString *c, NSString *name) {
                if (c.length) [self updateItem:num com:c name:name verified:YES];
            }];
        }
    }
}

+ (void)addWaybill:(NSString *)num {
    [self addWaybill:num from:@"手动"];
}

/// from：这条单号哪来的（手动 / 淘宝 / 京东…）。入库时先写本地猜测，
/// 立刻再联网认一次公司——原来「申通被写成顺丰」就是本地猜错导致的。
+ (void)addWaybill:(NSString *)num from:(NSString *)from {
    NSString *clean = [[num stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
    if (clean.length < 8) return;
    for (NSDictionary *it in [self items]) {
        if ([it[QKMTransitKeyNum] isEqualToString:clean]) return;
    }
    NSString *com = [self companyForWaybill:clean] ?: @"";
    [self insertWaybill:clean com:com
                   name:com.length ? [self companyNameFor:com] : @"识别中"
                   from:(from.length ? from : @"手动")
               verified:com.length > 0];

    if (com.length) return;
    [self resolveCompany:clean completion:^(NSString *c, NSString *name) {
        if (!c.length) return;
        [self updateItem:clean com:c name:name verified:YES];
    }];
}

+ (void)insertWaybill:(NSString *)num com:(NSString *)com name:(NSString *)name
                 from:(NSString *)from verified:(BOOL)verified {
    if (num.length < 8) return;
    NSMutableDictionary *store = QKMTransitStore();
    NSMutableArray *list = store[@"list"];
    for (NSDictionary *it in list) if ([it[QKMTransitKeyNum] isEqualToString:num]) return;
    [list insertObject:[@{
        QKMTransitKeyNum     : num,
        QKMTransitKeyCom     : com ?: @"",
        QKMTransitKeyComName : name.length ? name : (com.length ? [self companyNameFor:com] : @"识别中"),
        QKMTransitKeyState   : @"",
        QKMTransitKeyStateText : @"待查询",
        QKMTransitKeyLatest  : @"",
        QKMTransitKeyLatestTime : @"",
        QKMTransitKeyUpdated : [NSDate date],
        QKMTransitKeyTraces  : @[],
        QKMTransitKeyFrom    : from.length ? from : @"手动",
        QKMTransitKeyVerified: @(verified),
    } mutableCopy] atIndex:0];
    while (list.count > (NSUInteger)kMaxItems) [list removeLastObject];
    store[@"list"] = list;
    QKMTransitSave(store);
}

/// 回写某条单号的公司信息
+ (void)reverifyWaybill:(NSString *)num completion:(void (^)(NSString *))done {
    NSString *clean = [num stringByTrimmingCharactersInSet:
                       [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!clean.length) { if (done) done(nil); return; }
    [self resolveCompany:clean completion:^(NSString *com, NSString *name) {
        if (!com.length) {
            // 认不出来就把 verified 清掉，下次刷新会再试
            [self updateItem:clean com:nil name:nil verified:NO];
            if (done) done(nil);
            return;
        }
        [self updateItem:clean com:com name:name verified:YES];
        if (done) done(name.length ? name : [self companyNameFor:com]);
    }];
}

+ (void)updateItem:(NSString *)num com:(NSString *)com name:(NSString *)name verified:(BOOL)verified {
    if (!num.length) return;
    NSMutableDictionary *store = QKMTransitStore();
    NSMutableArray *list = store[@"list"];
    BOOL hit = NO;
    for (NSUInteger i = 0; i < list.count; i++) {
        NSDictionary *it = list[i];
        if (![it[QKMTransitKeyNum] isEqualToString:num]) continue;
        NSMutableDictionary *d = [it mutableCopy];
        if (com.length) {
            d[QKMTransitKeyCom] = com;
            d[QKMTransitKeyComName] = name.length ? name : [self companyNameFor:com];
        }
        d[QKMTransitKeyVerified] = @(verified);
        list[i] = d;
        hit = YES;
        break;
    }
    if (!hit) return;
    store[@"list"] = list;
    QKMTransitSave(store);
}

+ (void)removeWaybill:(NSString *)num {
    if (!num.length) return;
    NSMutableDictionary *store = QKMTransitStore();
    NSMutableArray *list = store[@"list"];
    NSIndexSet *idx = [list indexesOfObjectsPassingTest:^BOOL(NSDictionary *it, __unused NSUInteger i, __unused BOOL *s) {
        return [it[QKMTransitKeyNum] isEqualToString:num];
    }];
    if (!idx.count) return;
    [list removeObjectsAtIndexes:idx];
    store[@"list"] = list;
    QKMTransitSave(store);
}

#pragma mark - 状态文案

+ (NSString *)stateTextFor:(NSString *)state {
    if (![state isKindOfClass:[NSString class]]) return @"在途";
    if ([state isEqualToString:@"0"]) return @"运输中";
    if ([state isEqualToString:@"1"]) return @"已揽收";
    if ([state isEqualToString:@"2"]) return @"运输异常";
    if ([state isEqualToString:@"3"]) return @"已签收";
    if ([state isEqualToString:@"4"]) return @"已退签";
    if ([state isEqualToString:@"5"]) return @"派送中";
    if ([state isEqualToString:@"6"]) return @"退回中";
    if ([state isEqualToString:@"7"]) return @"转投";
    if ([state isEqualToString:@"10"] || [state isEqualToString:@"11"] ||
        [state isEqualToString:@"12"] || [state isEqualToString:@"13"]) return @"清关中";
    if ([state isEqualToString:@"14"]) return @"拒签";
    return @"在途";
}

#pragma mark - 3.4.4 从 App 数据容器里扫运单号
//
//  思路：淘宝 / 京东 这些 App 会把「物流详情」缓存在自己的数据容器里
//  （Library/Preferences、Documents、Caches、WebKit 缓存…）。我们只读
//  这几个目录里体积不大的文本/SQLite 文件，用形状正则抓 12~16 位数字，
//  抓到的每个候选都交给快递100 的 autonumber 接口确认「是不是真运单号」，
//  确认通过才入库 —— 这样既不会把订单号/手机号写进来，也不会把公司认错。
//
//  只读；不改任何 App 数据；不联网上传原文（请求里只有单号本身）。

/// App 数据容器根目录。单元测试用 -DQKM_TEST_CONTAINER="…" 指到临时目录。
static NSString *QKMContainerRoot(void) {
#ifdef QKM_TEST_CONTAINER
    return [NSString stringWithUTF8String:QKM_TEST_CONTAINER];
#else
    return @"/var/mobile/Containers/Data/Application";
#endif
}

static NSString *QKMContainerForBundle(NSString *bid) {
    if (!bid.length) return nil;
    static NSMutableDictionary *map = nil;
    static NSDate *stamp = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ map = [NSMutableDictionary dictionary]; });

    @synchronized (map) {
        // 10 分钟内直接查表（包括「这个 App 没装」的 nil 结果），
        // 否则 15 个来源 × 每轮扫描会把容器目录枚举 15 次。
        if (stamp && -[stamp timeIntervalSinceNow] < 600) return map[bid];
    }

    NSString *base = QKMContainerRoot();
    NSArray *uuids = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:base error:nil];
    NSMutableDictionary *fresh = [NSMutableDictionary dictionary];
    for (NSString *u in uuids) {
        NSString *p = [base stringByAppendingPathComponent:u];
        NSString *meta = [p stringByAppendingPathComponent:
                          @".com.apple.mobile_container_manager.metadata.plist"];
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:meta];
        NSString *ident = d[@"MCMMetadataIdentifier"];
        if ([ident isKindOfClass:[NSString class]] && ident.length) fresh[ident] = p;
    }
    @synchronized (map) {
        [map removeAllObjects];
        [map addEntriesFromDictionary:fresh];
        stamp = [NSDate date];
    }
    return fresh[bid];
}

/// 主 Bundle ID 找不到时，按同一 App 的别名再找一遍（不同版本 / 极速版）
static NSString *QKMContainerForAnyBundle(NSString *bid) {
    NSString *p = QKMContainerForBundle(bid);
    if (p) return p;
    for (NSDictionary *d in QKMAppDefs()) {
        if (![d[@"bundle"] isEqualToString:bid]) continue;
        for (NSString *alt in d[@"bundles"] ?: @[]) {
            p = QKMContainerForBundle(alt);
            if (p) return p;
        }
        break;
    }
    return nil;
}

static const NSUInteger kScanBudget  = 24 * 1024 * 1024;   // 一次最多读 24MB
static const NSUInteger kScanMaxFile = 4 * 1024 * 1024;    // 单文件上限（淘宝的库一般 1~3MB）

static BOOL QKMSkipExtension(NSString *ext) {
    static NSSet *skip = nil;
    static dispatch_once_t o;
    dispatch_once(&o, ^{
        skip = [NSSet setWithArray:@[@"png", @"jpg", @"jpeg", @"gif", @"webp", @"heic", @"heif",
            @"mp4", @"mov", @"m4v", @"m4a", @"mp3", @"caf", @"aac", @"wav",
            @"ttf", @"otf", @"woff", @"woff2", @"zip", @"ipa", @"deb", @"dmg", @"car",
            @"pem", @"cer", @"crt", @"p12", @"dylib", @"so", @"a", @"nib",
            @"db-shm", @"sqlite-shm", @"db-journal", @"sqlite-journal", @"wal", @"plist.bak"]];
    });
    return [skip containsObject:ext.lowercaseString];
}

static void QKMScanTree(NSString *dir, NSInteger depth,
                        NSMutableArray *hits, NSUInteger *budget, NSMutableArray *log) {
    if (depth > 4 || *budget == 0) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *names = [fm contentsOfDirectoryAtPath:dir error:nil];
    if (!names.count) return;

    for (NSString *n in names) {
        if (*budget == 0) return;
        NSString *p = [dir stringByAppendingPathComponent:n];
        NSDictionary *attr = [fm attributesOfItemAtPath:p error:nil];
        NSString *type = attr[NSFileType];
        if ([type isEqualToString:NSFileTypeDirectory]) {
            QKMScanTree(p, depth + 1, hits, budget, log);
            continue;
        }
        if (![type isEqualToString:NSFileTypeRegular]) continue;
        if (QKMSkipExtension(p.pathExtension)) continue;

        unsigned long long size = [attr[NSFileSize] unsignedLongLongValue];
        if (size == 0 || size > kScanMaxFile || size > *budget) continue;

        NSData *data = [NSData dataWithContentsOfFile:p options:NSDataReadingMappedIfSafe error:nil];
        if (!data.length) continue;
        *budget -= MIN(*budget, (NSUInteger)data.length);

        NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (!text) text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
        if (!text.length) continue;

        NSArray *nums = [QKMTransit waybillsInText:text];
        if (nums.count) {
            for (NSString *num in nums) if (![hits containsObject:num]) [hits addObject:num];
            [log addObject:[NSString stringWithFormat:@"  %@ · %lluB · %lu 个候选",
                            [p substringFromIndex:MIN(p.length, dir.length)], size,
                            (unsigned long)nums.count]];
        }
    }
}

/// 扫一个 App；返回 @{root, hits, log, budget, note}
+ (NSDictionary *)scanBundle:(NSString *)bid {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSString *root = QKMContainerForAnyBundle(bid);
    out[@"root"] = root ?: @"（未找到容器）";
    NSMutableArray *hits = [NSMutableArray array];
    NSMutableArray *log  = [NSMutableArray array];
    if (!root) {
        out[@"hits"] = hits;
        out[@"log"]  = log;
        out[@"note"] = @"没找到数据容器：这个 App 可能没装，或容器元数据读不到";
        out[@"budget"] = @0;
        return out;
    }
    NSArray *subs = @[@"Documents", @"Library/Preferences", @"Library/Caches",
                      @"Library/Application Support", @"Library/Cookies", @"tmp"];
    NSUInteger budget = kScanBudget;
    for (NSString *s in subs) {
        NSString *d = [root stringByAppendingPathComponent:s];
        if (![[NSFileManager defaultManager] fileExistsAtPath:d]) continue;
        QKMScanTree(d, 0, hits, &budget, log);
    }
    out[@"hits"] = hits;
    out[@"log"] = log;
    out[@"budget"] = @(kScanBudget - budget);
    return out;
}

+ (BOOL)autoPullEnabled {
    id v = [QKMTransitDefaults() objectForKey:kAutoPullKey];
    return v ? [QKMTransitDefaults() boolForKey:kAutoPullKey] : YES;
}

+ (void)setAutoPullEnabled:(BOOL)on {
    [QKMTransitDefaults() setBool:on forKey:kAutoPullKey];
    [QKMTransitDefaults() synchronize];
}

+ (NSArray<NSDictionary *> *)pullSources {
    QKMMigratePullDefaults();
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *d in QKMAppDefs()) {
        NSString *bid = d[@"bundle"];
        [out addObject:@{
            @"bundle": bid,
            @"name":   d[@"name"] ?: @"App",
            @"on":     @([self pullEnabledForBundle:bid]),
        }];
    }
    return out;
}

+ (BOOL)pullEnabledForBundle:(NSString *)bundle {
    if (!bundle.length) return NO;
    QKMMigratePullDefaults();
    NSString *key = [kPullKeyPrefix stringByAppendingString:bundle];
    id v = [QKMTransitDefaults() objectForKey:key];
    if (v) return [QKMTransitDefaults() boolForKey:key];
    for (NSDictionary *d in QKMAppDefs()) {
        if ([d[@"bundle"] isEqualToString:bundle]) return [d[@"on"] boolValue];
    }
    return NO;
}

+ (void)setPullEnabled:(BOOL)on forBundle:(NSString *)bundle {
    if (!bundle.length) return;
    NSString *key = [kPullKeyPrefix stringByAppendingString:bundle];
    [QKMTransitDefaults() setBool:on forKey:key];
    [QKMTransitDefaults() synchronize];
}

+ (void)setAllPullEnabled:(BOOL)on {
    QKMMigratePullDefaults();
    NSUserDefaults *d = QKMTransitDefaults();
    for (NSDictionary *def in QKMAppDefs()) {
        [d setBool:on forKey:[kPullKeyPrefix stringByAppendingString:def[@"bundle"]]];
    }
    [d synchronize];
}

+ (void)pullFromApps:(void (^)(NSInteger))done {
    [self pullFromApps:NO done:done];
}

+ (void)pullNow:(void (^)(NSInteger))done {
    [self pullFromApps:YES done:done];
}

+ (void)pullFromApps:(BOOL)force done:(void (^)(NSInteger))done {
    if (![self enabled] || ![self autoPullEnabled]) { if (done) done(0); return; }

    // 同一时间只跑一轮扫描（面板、App、后台定时器都可能同时触发）
    static BOOL scanning = NO;
    @synchronized ([QKMTransit class]) {
        if (scanning) { if (done) done(0); return; }
        scanning = YES;
    }

    id last = [QKMTransitDefaults() objectForKey:kScanStampKey];
    if (!force && [last isKindOfClass:[NSDate class]] && -[last timeIntervalSinceNow] < kScanEvery) {
        @synchronized ([QKMTransit class]) { scanning = NO; }
        if (done) done(0);
        return;
    }

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSMutableSet *known = [NSMutableSet set];
        for (NSDictionary *it in [self items]) {
            if ([it[QKMTransitKeyNum] isKindOfClass:[NSString class]])
                [known addObject:it[QKMTransitKeyNum]];
        }

        NSMutableArray *cand = [NSMutableArray array];
        for (NSDictionary *def in QKMAppDefs()) {
            NSString *bid = def[@"bundle"];
            if (![self pullEnabledForBundle:bid]) continue;
            NSDictionary *rep = [self scanBundle:bid];
            for (NSString *num in rep[@"hits"]) {
                if ([known containsObject:num]) continue;
                BOOL dup = NO;
                for (NSDictionary *c in cand) if ([c[@"num"] isEqualToString:num]) { dup = YES; break; }
                if (dup) continue;
                [cand addObject:@{ @"num": num, @"from": def[@"name"] ?: @"App" }];
                if (cand.count >= (NSUInteger)(kMaxNewPerPull * 3)) break;
            }
        }

        NSInteger added = 0;
        for (NSDictionary *c in cand) {
            if (added >= kMaxNewPerPull) break;
            NSString *num = c[@"num"];
            __block NSString *com = nil, *name = nil;
            dispatch_semaphore_t sem = dispatch_semaphore_create(0);
            [self resolveCompany:num completion:^(NSString *cc, NSString *nn) {
                com = cc; name = nn; dispatch_semaphore_signal(sem);
            }];
            dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)));
            if (!com.length) continue;                 // 不是真运单号，丢掉
            if (![self isTrustedCom:com]) continue;    // 小众 / 硬凑的公司，丢掉
            // 3.5.4：公司认对了也还得真查得到轨迹才入库。以前只要 autonumber
            // 回个公司就写进去，结果 App 里的订单号被凑成「速腾快递」挂在在途页，
            // 点开还是别的件的轨迹。
            if (![self verifyWaybill:num com:com]) continue;
            [self insertWaybill:num com:com name:name from:c[@"from"] verified:YES];
            added++;
            [NSThread sleepForTimeInterval:0.25];
        }

        [QKMTransitDefaults() setObject:[NSDate date] forKey:kScanStampKey];
        [QKMTransitDefaults() synchronize];
        @synchronized ([QKMTransit class]) { scanning = NO; }
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(added); });
    });
}

+ (NSString *)diagnosePull {
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"在途总开关=%d · 自动拉取=%d\n", [self enabled], [self autoPullEnabled]];
    for (NSDictionary *def in QKMAppDefs()) {
        NSString *bid = def[@"bundle"];
        NSDictionary *rep = [self scanBundle:bid];
        NSArray *hits = rep[@"hits"];
        NSArray *log = rep[@"log"];
        [s appendFormat:@"\n【%@】%@\n  开关=%d\n  容器=%@\n  已读=%d 字节\n  候选 %lu 个：%@\n",
            def[@"name"], bid, [self pullEnabledForBundle:bid], rep[@"root"],
            [rep[@"budget"] intValue], (unsigned long)hits.count,
            hits.count ? [hits componentsJoinedByString:@", "] : @"（无）"];
        NSString *note = rep[@"note"];
        if (note.length) [s appendFormat:@"  %@\n", note];
        for (NSUInteger i = 0; i < MIN(log.count, 10); i++) [s appendFormat:@"%@\n", log[i]];
    }
    return s;
}

#pragma mark - 3.4.4 联网识别公司（快递100 autonumber）

+ (void)resolveCompany:(NSString *)num completion:(void (^)(NSString *, NSString *))done {
    NSString *clean = [num stringByTrimmingCharactersInSet:
                       [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length < 8) { if (done) done(nil, nil); return; }

    NSString *enc = [clean stringByAddingPercentEncodingWithAllowedCharacters:
                     [NSCharacterSet alphanumericCharacterSet]] ?: clean;
    NSString *url = [NSString stringWithFormat:
        @"https://www.kuaidi100.com/autonumber/autoComNum?resultv2=1&text=%@", enc];

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    req.timeoutInterval = 10;
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 16_3 like Mac OS X) "
                   @"AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.3 Mobile/15E148 Safari/604.1"
        forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"https://www.kuaidi100.com/" forHTTPHeaderField:@"Referer"];
    [req setValue:@"application/json, text/javascript, */*; q=0.01" forHTTPHeaderField:@"Accept"];

    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, __unused NSURLResponse *resp, __unused NSError *err) {
        NSString *com = nil, *name = nil;
        if (data.length) {
            id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                id cc = obj[@"comCode"];
                if ([cc isKindOfClass:[NSString class]] && [cc length]) com = cc;
                id arr = obj[@"auto"];
                if (!com.length && [arr isKindOfClass:[NSArray class]] && [arr count]) {
                    id first = [arr firstObject];
                    if ([first isKindOfClass:[NSDictionary class]]) {
                        id c2 = first[@"comCode"];
                        if ([c2 isKindOfClass:[NSString class]] && [c2 length]) com = c2;
                        id n2 = first[@"name"];
                        if ([n2 isKindOfClass:[NSString class]] && [n2 length]) name = n2;
                    }
                }
            }
        }
        // 3.5.4：接口给的「看着像单号的数字」都会硬凑一个公司，名单外的一律不认，
        // 否则「在途」里会凭空多出 SUTENG速腾快递 这类用户根本没有的件。
        if (com.length && ![self isTrustedCom:com]) { com = nil; name = nil; }
        if (done) done(com, name);
    }];
    [t resume];
}

/// 同步查一次轨迹：只有真拿到轨迹才算「这是一票真快递」。
/// 用于自动拉单号入库前的最后一道闸门。
+ (BOOL)verifyWaybill:(NSString *)num com:(NSString *)com {
    if (!num.length || !com.length) return NO;
    __block BOOL ok = NO;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [self tryQuery:num coms:@[com] index:0 best:nil completion:^(NSDictionary *r) {
        ok = (r != nil);
        dispatch_semaphore_signal(sem);
    }];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(13 * NSEC_PER_SEC)));
    return ok;
}

/// 3.5.4：把历史上被「硬凑公司」写进来的假快递清掉。
/// 真机上的实例：淘宝里一个 12 位订单号被认成 suteng，在途页就多出一条
/// 「SUTENG速腾快递」，点开还是别人家在哈尔滨的 29 条轨迹。
/// 规则：不是手动 / 短信 / 扫码头来的，且公司不在白名单里 —— 直接删。
/// 白名单外的少数小公司（优速、速腾…）真要跟踪，用户手动加单号即可。
+ (NSInteger)pruneUnrecognized {
    NSMutableDictionary *store = QKMTransitStore();
    NSArray *list = store[@"list"];
    if (![list isKindOfClass:[NSArray class]] || !list.count) return 0;
    NSMutableArray *keep = [NSMutableArray array];
    NSInteger dropped = 0;
    for (NSDictionary *it in list) {
        if (![it isKindOfClass:[NSDictionary class]]) continue;
        NSString *com = it[QKMTransitKeyCom];
        NSString *from = it[QKMTransitKeyFrom] ?: @"";
        BOOL manual = ([from isEqualToString:@"手动"] || [from isEqualToString:@"短信"] ||
                       [from isEqualToString:@"剪贴板"] || [from isEqualToString:@"扫码"]);
        if (!manual && ![self isTrustedCom:com]) { dropped++; continue; }
        [keep addObject:it];
    }
    if (dropped) {
        store[@"list"] = keep;
        QKMTransitSave(store);
    }
    return dropped;
}

#pragma mark - 查询

+ (void)refreshIfNeeded:(void (^)(BOOL))done {
    if (![self enabled]) { if (done) done(NO); return; }
    [self scanRecords];
    NSDate *last = [self lastUpdated];
    if (last && -[last timeIntervalSinceNow] < kThrottle && [self items].count) {
        if (done) done(NO);
        return;
    }
    [self refreshNow:^(NSInteger ok, __unused NSInteger fail) {
        if (done) done(ok > 0);
    }];
}

+ (void)refreshNow:(void (^)(NSInteger, NSInteger))done {
    if (![self enabled]) { if (done) done(0, 0); return; }
    // 3.5.4：刷新前先清掉历史遗留的「硬凑公司」假快递
    [self pruneUnrecognized];
    // 顺序：先从 App 兜一遍单号 → 把没认过公司的认准 → 再查轨迹
    [self pullFromApps:^(__unused NSInteger added) {
        [self refineCompanies:^{
            [self fetchAll:done];
        }];
    }];
}

/// 3.4.5：只刷新一条运单（左滑「刷新轨迹」/ 弹窗里点刷新），不打扰其它单号
+ (void)refreshWaybill:(NSString *)num completion:(void (^)(BOOL ok))done {
    if (!num.length) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(NO); });
        return;
    }
    NSDictionary *cur = nil;
    for (NSDictionary *it in [self items]) {
        if ([it[QKMTransitKeyNum] isEqualToString:num]) { cur = it; break; }
    }
    if (!cur) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(NO); });
        return;
    }
    NSString *com = [cur[QKMTransitKeyCom] isKindOfClass:[NSString class]] ? cur[QKMTransitKeyCom] : @"";
    BOOL verified = [cur[QKMTransitKeyVerified] boolValue];

    [self fetchOne:num com:com verified:verified completion:^(NSDictionary *result) {
        BOOL ok = NO;
        if (result) {
            NSMutableDictionary *store = QKMTransitStore();
            NSMutableArray *list = store[@"list"];
            NSUInteger idx = [list indexOfObjectPassingTest:
                ^BOOL(NSDictionary *x, __unused NSUInteger j, __unused BOOL *s) {
                    return [x[QKMTransitKeyNum] isEqualToString:num];
                }];
            if (idx != NSNotFound) {
                NSMutableDictionary *merged = [list[idx] mutableCopy];
                [merged addEntriesFromDictionary:result];
                [list replaceObjectAtIndex:idx withObject:merged];
                store[@"list"] = list;
                store[@"updated"] = [NSDate date];
                QKMTransitSave(store);
                ok = YES;
            }
        }
        BOOL finalOk = ok;
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(finalOk); });
    }];
}

/// 老数据（手动加的、以前本地猜错公司的）在这里统一联网重认一次。
/// 认过就写 verified=YES，以后不再重复请求。
+ (void)refineCompanies:(void (^)(void))done {
    NSArray *snapshot = [self items];
    NSMutableArray *todo = [NSMutableArray array];
    for (NSDictionary *it in snapshot) {
        if ([it[QKMTransitKeyVerified] boolValue]) continue;
        if (![it[QKMTransitKeyNum] isKindOfClass:[NSString class]]) continue;
        [todo addObject:it[QKMTransitKeyNum]];
    }
    if (!todo.count) { if (done) done(); return; }

    NSArray *nums = [todo copy];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        for (NSString *num in nums) {
            __block NSString *com = nil, *name = nil;
            dispatch_semaphore_t sem = dispatch_semaphore_create(0);
            [self resolveCompany:num completion:^(NSString *c, NSString *n) {
                com = c; name = n; dispatch_semaphore_signal(sem);
            }];
            dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)));
            if (com.length) [self updateItem:num com:com name:name verified:YES];
            else [self updateItem:num com:nil name:nil verified:NO];
            [NSThread sleepForTimeInterval:0.2];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(); });
    });
}

+ (void)fetchAll:(void (^)(NSInteger, NSInteger))done {
    [self scanRecords];

    NSMutableDictionary *store = QKMTransitStore();
    NSMutableArray *list = store[@"list"];
    if (!list.count) { if (done) done(0, 0); return; }

    __block NSInteger total = 0, okCount = 0, failCount = 0;
    for (NSDictionary *it in list) if (it[QKMTransitKeyNum]) total++;
    if (!total) { if (done) done(0, 0); return; }

    dispatch_group_t g = dispatch_group_create();
    dispatch_queue_t q = dispatch_queue_create("com.assitdev.qkm.transit", DISPATCH_QUEUE_SERIAL);
    NSObject *lock = [[NSObject alloc] init];

    for (NSUInteger i = 0; i < list.count; i++) {
        NSDictionary *it = list[i];
        NSString *num = it[QKMTransitKeyNum];
        if (!num.length) continue;
        NSString *com = it[QKMTransitKeyCom];
        if (!com.length) com = [self companyForWaybill:num] ?: @"";
        BOOL verified = [it[QKMTransitKeyVerified] boolValue];

        dispatch_group_enter(g);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * i * NSEC_PER_SEC)), q, ^{
            [self fetchOne:num com:com verified:verified completion:^(NSDictionary *result) {
                @synchronized (lock) {
                    if (result) {
                        NSUInteger idx = [list indexOfObjectPassingTest:^BOOL(NSDictionary *x, __unused NSUInteger j, __unused BOOL *s) {
                            return [x[QKMTransitKeyNum] isEqualToString:num];
                        }];
                        if (idx != NSNotFound) {
                            // 3.4.5：刷新只覆盖轨迹字段，来源(from)与公司已确认标记
                            // (verified) 必须留住，否则下一轮又会去盲试公司。
                            NSMutableDictionary *merged = [list[idx] mutableCopy];
                            [merged addEntriesFromDictionary:result];
                            [list replaceObjectAtIndex:idx withObject:merged];
                        }
                        okCount++;
                    } else {
                        failCount++;
                    }
                }
                dispatch_group_leave(g);
            }];
        });
    }

    dispatch_group_notify(g, dispatch_get_main_queue(), ^{
        @synchronized (lock) {
            NSMutableDictionary *save = QKMTransitStore();
            save[@"list"] = list;
            save[@"updated"] = [NSDate date];
            QKMTransitSave(save);
        }
        if (done) done(okCount, failCount);
    });
}

/// 单个查询；成功返回新的字典，失败返回 nil（保留旧缓存）
+ (void)fetchOne:(NSString *)num com:(NSString *)com verified:(BOOL)verified
      completion:(void (^)(NSDictionary *))done {
    if (!num.length) { if (done) done(nil); return; }
    if (!com.length) com = [self companyForWaybill:num] ?: @"";

    NSMutableArray *tries = [NSMutableArray array];
    if (com.length) [tries addObject:com];
    // 只有「没联网确认过公司」的时候才盲试其它家。
    // 认准过的单号再去别家试，只会把申通查成顺丰。
    if (!verified || !com.length) {
        for (NSString *c in @[@"shunfeng", @"yuantong", @"zhongtong", @"shentong",
                              @"yunda", @"jtexpress", @"jd", @"ems", @"youzhengguonei"]) {
            if (![tries containsObject:c]) [tries addObject:c];
        }
    }

    [self tryQuery:num coms:tries index:0 best:nil completion:done];
}

+ (void)tryQuery:(NSString *)num coms:(NSArray *)coms index:(NSUInteger)i
            best:(NSDictionary *)best completion:(void (^)(NSDictionary *))done {
    if (i >= coms.count || i >= 4) { if (done) done(best); return; }
    NSString *com = coms[i];
    double salt = (double)(arc4random_uniform(900000) + 100000) / 1000000.0;
    NSString *url = [NSString stringWithFormat:
        @"https://www.kuaidi100.com/query?type=%@&postid=%@&temp=%.6f&phone=",
        com, num, salt];

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    req.timeoutInterval = 12;
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 16_3 like Mac OS X) "
                   @"AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.3 Mobile/15E148 Safari/604.1"
        forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"https://www.kuaidi100.com/" forHTTPHeaderField:@"Referer"];
    [req setValue:@"application/json, text/javascript, */*; q=0.01" forHTTPHeaderField:@"Accept"];

    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSDictionary *parsed = nil;
        if (!err && data.length) {
            id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) parsed = [self normalize:obj num:num com:com];
        }
        if (parsed) { if (done) done(parsed); return; }
        // 这一家查不到（或限流），换下一家
        [self tryQuery:num coms:coms index:i + 1 best:best completion:done];
    }];
    [t resume];
}

+ (NSDictionary *)normalize:(NSDictionary *)json num:(NSString *)num com:(NSString *)com {
    id msg = json[@"message"];
    if (!([msg isKindOfClass:[NSString class]] && [msg isEqualToString:@"ok"])) return nil;

    NSArray *rows = json[@"data"];
    if (![rows isKindOfClass:[NSArray class]] || !rows.count) return nil;

    NSMutableArray *traces = [NSMutableArray array];
    NSString *latest = nil, *latestTime = nil;
    for (id r in rows) {
        if (![r isKindOfClass:[NSDictionary class]]) continue;
        NSString *ctx = r[@"context"] ?: @"";
        NSString *tm  = r[@"time"] ?: r[@"ftime"] ?: @"";
        if (!ctx.length) continue;
        [traces addObject:@{@"time": tm, @"context": ctx}];
        if (!latest) { latest = ctx; latestTime = tm; }
    }
    // 全是「查无结果 / 暂无物流」占位文案时算这次没查到，不覆盖旧缓存
    if (!latest.length || QKMAllPlaceholderTraces(traces)) return nil;

    id rawState = json[@"state"];
    NSString *raw = [rawState isKindOfClass:[NSString class]] ? rawState
                  : ([rawState isKindOfClass:[NSNumber class]] ? [rawState stringValue] : @"0");
    NSString *state = QKMEffectiveState(raw, traces, latest);
    // 已经认准过的公司不再被接口回显改写，避免「申通又被写成顺丰」
    NSString *realCom = com.length ? com
                      : ([json[@"com"] isKindOfClass:[NSString class]] ? json[@"com"] : @"");

    return @{
        QKMTransitKeyNum       : num,
        QKMTransitKeyCom       : realCom ?: @"",
        QKMTransitKeyComName   : [self companyNameFor:realCom],
        QKMTransitKeyState     : state,
        QKMTransitKeyStateText : [self stateTextFor:state],
        QKMTransitKeyLatest    : latest,
        QKMTransitKeyLatestTime: latestTime ?: @"",
        QKMTransitKeyUpdated   : [NSDate date],
        QKMTransitKeyTraces    : traces,
    };
}

@end
