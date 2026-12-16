//
//  QKMParser.m — 取件快码 Assit / Author: AssitDev
//
//  ── 3.4.0 解析流水线 ──
//  真实世界的取件码不只有「取件码759003」这一种写法，常见形态：
//    多段连字符  8-3-2015 / 5-5-9-13 / 2-3-05025 / 109-6-4006   （菜鸟、兔喜、妈妈驿站）
//    字母段      A88123 / H-01485 / D4-7048                     （中邮、邻里驿站）
//    纯数字      470812 / 72778                                 （丰巢、速递易）
//    凭引导      请凭0614-056取件 / 凭0202-0047到                 （申通、邮政）
//  所以这里改成四层：
//    ① 归一化     全角→半角、各种破折号→'-'
//    ② 负样本板   手机号 / 掩码号 / 尾号 / 格口号里的数字 / 验证码 / 运单号 / 日期时间
//                 先算成「禁区」，后面任何一层都不许在这些位置上取值
//    ③ 两条锚点   关键词锚点（取件码…）+ 凭引导锚点（凭 XXX 取件）
//    ④ 兜底评分   特征词 + 动作词 + 码形，≥3 分才采纳；避免包裹静默消失
//  仍然不联网、不读取其它 App 数据。
//

#import "QKMParser.h"
#import "QKMConfig.h"

#pragma mark - 词表

/// 强关键词：命中即认为它后面跟着的是取件码
static NSArray<NSString *> *QKMStrongKeywords(void) {
    static NSArray *k;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        k = @[@"取件码", @"取货码", @"取餐码", @"提货码", @"取件编号", @"取货编号",
              @"快递码", @"开箱码", @"货架号", @"架号", @"格口号", @"柜号",
              @"取件凭证", @"凭证码", @"取件口令", @"自提码", @"提货编号",
              @"取件号", @"取餐号", @"取件序号", @"货位号", @"取件密码"];
    });
    return k;
}

/// 弱关键词：只有在明确的取件语境里才启用（「验证码」永远不在此列）
static NSArray<NSString *> *QKMWeakKeywords(void) {
    static NSArray *k;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        k = @[@"取件", @"取餐", @"取货", @"待取", @"口令", @"编号", @"货位"];
    });
    return k;
}

/// 特征词：说明这段文字确实在讲「有个包裹要取」
static NSArray<NSString *> *QKMContextWords(void) {
    static NSArray *k;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        k = @[@"取件", @"取餐", @"取货", @"提货", @"驿站", @"快递", @"包裹", @"快递柜",
              @"智能柜", @"柜机", @"货架", @"自提", @"外卖", @"投递", @"派送", @"配送",
              @"菜鸟", @"丰巢", @"到店", @"门店", @"代收", @"存放", @"暂存", @"凭"];
    });
    return k;
}

/// 动作词：请 / 凭 / 到 / 出示 …（弱证据，只加分不决定）
static NSArray<NSString *> *QKMActionWords(void) {
    static NSArray *k;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        k = @[@"请", @"凭", @"到", @"至", @"前往", @"出示", @"领取", @"扫码", @"开柜",
              @"入柜", @"已放", @"已到", @"送达", @"取", @"拿"];
    });
    return k;
}

/// 负样本词：出现在码附近就说明这个数字不是取件码
static NSArray<NSString *> *QKMNegativeWords(void) {
    static NSArray *k;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        k = @[@"尾号", @"验证码", @"校验码", @"动态码", @"激活码", @"短信码", @"语音码",
              @"手机", @"电话", @"联系方式", @"分机", @"虚拟号",
              @"运单", @"订单", @"单号", @"流水号", @"交易号", @"发票", @"序号",
              @"有效期", @"截止", @"日期", @"时间",
              @"流量", @"话费", @"余额", @"套餐", @"账单", @"欠费", @"积分",
              @"优惠", @"活动", @"退订", @"回复", @"客服"];
    });
    return k;
}

static NSDictionary<NSString *, NSString *> *QKMSectionMap(void) {
    static NSDictionary *m;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        m = @{@"com.apple.MobileSMS": @"短信",
              @"com.tencent.xin": @"微信",
              @"com.cainiao.wireless": @"菜鸟",
              // 3.5.1：真机实际包名是 cnwireless / hiveconsumer，
              // 之前只写了 wireless，导致菜鸟与丰巢的推送被记成原始 bundle id。
              @"com.cainiao.cnwireless": @"菜鸟",
              @"com.fcbox.hiveconsumer": @"丰巢",
              @"com.fcbox.consumer": @"丰巢",
              @"com.tencent.qq": @"QQ",
              @"com.alipay.iphoneclient": @"支付宝",
              @"com.meituan.imeituan": @"美团",
              @"com.eleme": @"饿了么",
              // 3.5.6：包裹提醒也常从这些 App 里弹出来，别把原始 bundle id 摆到卡面上
              @"com.xunmeng.pinduoduo": @"拼多多",
              @"com.taobao.taobao4iphone": @"淘宝",
              @"com.jingdong.appmall": @"京东",
              @"com.ss.iphone.ugc": @"抖音",
              @"com.xingin.xhs": @"小红书"};
    });
    return m;
}

/// 3.5.6：来源的对外文案（C 实现，@implementation 里有同名类方法包装对外）。
/// bundle id（com.xs.fm 这类）换成「通知」，认识的包名换成 App 名；
/// 「支付宝 + com.xunmeng.pinduoduo」这种合并来源逐段处理。
static NSString *QKMFriendlySource(NSString *s) {
    NSString *t = [s stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (!t.length) return @"";
    if ([t containsString:@"+"]) {
        NSMutableArray *parts = [NSMutableArray array];
        for (NSString *p in [t componentsSeparatedByString:@"+"]) {
            NSString *one = QKMFriendlySource(p);
            if (one.length && ![parts containsObject:one]) [parts addObject:one];
        }
        return [parts componentsJoinedByString:@" + "];
    }
    NSString *mapped = QKMSectionMap()[t];
    if (mapped.length) return mapped;
    // 一段调试来源不对外显示
    if ([t isEqualToString:@"USB调试"] || [t isEqualToString:@"USB 调试"] ||
        [t isEqualToString:@"电脑导入"] || [t isEqualToString:@"调试"]) return @"";
    // 剩下带点的多半是没认出来的 bundle id，别把原始包名摆到卡面上
    if ([t containsString:@"."] && [t rangeOfString:@" "].location == NSNotFound) return @"通知";
    return t;
}

// 归类表：优先级从高到低；同一优先级里名字越长越精确
static NSArray<NSDictionary *> *QKMStationRules(void) {
    static NSArray *rules;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        rules = @[
            // 驿站 / 快递柜品牌（最高优先级）
            @{@"m":@"菜鸟驿站",   @"n":@"菜鸟驿站",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"菜鸟裹裹",   @"n":@"菜鸟驿站",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"欢猫驿站",   @"n":@"欢猫驿站",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"妈妈驿站",   @"n":@"妈妈驿站",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"兔喜快递超市",@"n":@"兔喜快递超市", @"c":@"驿站",   @"p":@5},
            @{@"m":@"兔喜驿站",   @"n":@"兔喜快递超市", @"c":@"驿站",   @"p":@5},
            @{@"m":@"快宝驿站",   @"n":@"快宝驿站",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"多多驿站",   @"n":@"多多驿站",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"熊猫快收",   @"n":@"熊猫快收",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"小麦公社",   @"n":@"小麦公社",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"驿收发",     @"n":@"驿收发",       @"c":@"驿站",   @"p":@5},
            @{@"m":@"邻里驿站",   @"n":@"邻里驿站",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"小兵驿站",   @"n":@"小兵驿站",     @"c":@"驿站",   @"p":@5},
            @{@"m":@"格格货栈",   @"n":@"格格货栈",     @"c":@"快递柜", @"p":@5},
            @{@"m":@"日日顺",     @"n":@"日日顺",       @"c":@"驿站",   @"p":@5},
            @{@"m":@"近邻宝",     @"n":@"近邻宝",       @"c":@"快递柜", @"p":@5},
            @{@"m":@"速递易",     @"n":@"速递易",       @"c":@"快递柜", @"p":@5},
            @{@"m":@"中邮速递易", @"n":@"中邮速递易",   @"c":@"快递柜", @"p":@5},
            @{@"m":@"丰巢",       @"n":@"丰巢快递柜",   @"c":@"快递柜", @"p":@5},
            @{@"m":@"蜜罐",       @"n":@"蜜罐快递柜",   @"c":@"快递柜", @"p":@5},
            @{@"m":@"云柜",       @"n":@"云柜",         @"c":@"快递柜", @"p":@5},
            @{@"m":@"智能柜",     @"n":@"智能柜",       @"c":@"快递柜", @"p":@4},
            @{@"m":@"快递柜",     @"n":@"快递柜",       @"c":@"快递柜", @"p":@4},
            @{@"m":@"兔喜",       @"n":@"兔喜快递超市", @"c":@"驿站",   @"p":@4},
            @{@"m":@"快宝",       @"n":@"快宝驿站",     @"c":@"驿站",   @"p":@4},
            @{@"m":@"菜鸟",       @"n":@"菜鸟驿站",     @"c":@"驿站",   @"p":@4},
            // 外卖
            @{@"m":@"美团外卖",   @"n":@"美团外卖",     @"c":@"外卖",   @"p":@4},
            @{@"m":@"饿了么",     @"n":@"饿了么",       @"c":@"外卖",   @"p":@4},
            @{@"m":@"美团",       @"n":@"美团",         @"c":@"外卖",   @"p":@4},
            // 各家快递
            @{@"m":@"中通快递",   @"n":@"中通快递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"圆通速递",   @"n":@"圆通速递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"申通快递",   @"n":@"申通快递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"韵达快递",   @"n":@"韵达快递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"极兔速递",   @"n":@"极兔速递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"顺丰速运",   @"n":@"顺丰速运",     @"c":@"快递",   @"p":@3},
            @{@"m":@"京东物流",   @"n":@"京东物流",     @"c":@"快递",   @"p":@3},
            @{@"m":@"德邦快递",   @"n":@"德邦快递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"百世快递",   @"n":@"百世快递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"中国邮政",   @"n":@"中国邮政",     @"c":@"快递",   @"p":@3},
            @{@"m":@"中通",       @"n":@"中通快递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"圆通",       @"n":@"圆通速递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"申通",       @"n":@"申通快递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"韵达",       @"n":@"韵达快递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"极兔",       @"n":@"极兔速递",     @"c":@"快递",   @"p":@3},
            @{@"m":@"邮政",       @"n":@"中国邮政",     @"c":@"快递",   @"p":@3},
            @{@"m":@"EMS",        @"n":@"EMS",          @"c":@"快递",   @"p":@3},
            @{@"m":@"京东",       @"n":@"京东物流",     @"c":@"快递",   @"p":@3},
            @{@"m":@"顺丰",       @"n":@"顺丰速运",     @"c":@"快递",   @"p":@3},
            @{@"m":@"德邦",       @"n":@"德邦快递",     @"c":@"快递",   @"p":@3},
            // 泛称
            @{@"m":@"快递超市",   @"n":@"快递超市",     @"c":@"驿站",   @"p":@2},
            @{@"m":@"驿站",       @"n":@"驿站",         @"c":@"驿站",   @"p":@2},
            @{@"m":@"自提点",     @"n":@"自提点",       @"c":@"驿站",   @"p":@2},
        ];
    });
    return rules;
}

#pragma mark - 文本归一

static NSString *QKMNormalizeText(NSString *text) {
    NSMutableString *s = [text mutableCopy];
    // 全角数字 / 字母 → 半角
    for (unichar c = 0xFF10; c <= 0xFF19; c++) {
        [s replaceOccurrencesOfString:[NSString stringWithCharacters:&c length:1]
                           withString:[NSString stringWithFormat:@"%d", c - 0xFF10]
                              options:0 range:NSMakeRange(0, s.length)];
    }
    for (unichar c = 0xFF21; c <= 0xFF3A; c++) {
        unichar lower = c + 0x20;   // 全角小写
        [s replaceOccurrencesOfString:[NSString stringWithCharacters:&c length:1]
                           withString:[NSString stringWithFormat:@"%c", (char)(c - 0xFF21 + 'A')]
                              options:0 range:NSMakeRange(0, s.length)];
        [s replaceOccurrencesOfString:[NSString stringWithCharacters:&lower length:1]
                           withString:[NSString stringWithFormat:@"%c", (char)(c - 0xFF21 + 'a')]
                              options:0 range:NSMakeRange(0, s.length)];
    }
    NSArray *dashes = @[@"–", @"—", @"－", @"﹣", @"‐", @"‑", @"‒", @"〜", @"~", @"－"];
    for (NSString *d in dashes) [s replaceOccurrencesOfString:d withString:@"-" options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"：" withString:@":" options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"　" withString:@" " options:0 range:NSMakeRange(0, s.length)];
    return s;
}

static NSString *QKMCleanCode(NSString *raw) {
    NSCharacterSet *trim = [NSCharacterSet characterSetWithCharactersInString:
        @" \t\r\n:：,，.。;；!！、|/\\\"'()（）[]【】「」『』<>《》"];
    NSString *s = [raw stringByTrimmingCharactersInSet:trim];
    s = [s stringByReplacingOccurrencesOfString:@" " withString:@""];
    s = [s stringByReplacingOccurrencesOfString:@"\n" withString:@""];
    s = [s stringByReplacingOccurrencesOfString:@"\t" withString:@""];
    // 去掉货架号两端多余的连字符
    while ([s hasPrefix:@"-"] || [s hasSuffix:@"-"]) {
        if ([s hasPrefix:@"-"]) s = [s substringFromIndex:1];
        if ([s hasSuffix:@"-"]) s = [s substringToIndex:s.length - 1];
        if (!s.length) break;
    }
    return s;
}

#pragma mark - 码形判定

typedef NS_ENUM(NSInteger, QKMShape) {
    QKMShapeInvalid = 0,
    QKMShapeDigits,      // 470812 / 72778
    QKMShapeAlphaNum,    // A88123
    QKMShapeSegments,    // 8-3-2015 / A-7788 / D4-7048
};

static BOOL QKMIsDigits(NSString *s) {
    if (!s.length) return NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c < '0' || c > '9') return NO;
    }
    return YES;
}

/// 判定一个 token 是不是「像取件码」，并回码形。负样本（手机号 / 运单号 / 日期）在这里就出局。
static BOOL QKMInspect(NSString *raw, NSString **cleanOut, QKMShape *shapeOut) {
    NSString *code = QKMCleanCode(raw);
    if (cleanOut) *cleanOut = code;
    if (shapeOut) *shapeOut = QKMShapeInvalid;
    if (code.length < 3 || code.length > 18) return NO;

    static NSCharacterSet *allowed;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        allowed = [NSCharacterSet characterSetWithCharactersInString:
            @"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-"];
    });
    if ([code rangeOfCharacterFromSet:[allowed invertedSet]].location != NSNotFound) return NO;

    // 3.5.6：am / pm 是时间标记（真机截图里的「14pm16」就是「14pm 16点」一类的时间
    // 文本被当成了码）。出现在非开头的位置一律不认；AM1234 这种整段前导的仍放行。
    {
        NSString *low = [code lowercaseString];
        NSRange pm = [low rangeOfString:@"pm"];
        NSRange am = [low rangeOfString:@"am"];
        if ((pm.location != NSNotFound && pm.location > 0) ||
            (am.location != NSNotFound && am.location > 0)) return NO;
    }

    NSArray<NSString *> *segs = [code componentsSeparatedByString:@"-"];
    if (segs.count > 4) return NO;                 // 再多段基本是日期区间 / 运单号
    for (NSString *s in segs) if (!s.length) return NO;

    NSUInteger digits = 0;
    for (NSUInteger i = 0; i < code.length; i++) {
        unichar c = [code characterAtIndex:i];
        if (c >= '0' && c <= '9') digits++;
    }
    BOOL allDigits = (digits == code.length);

    if (segs.count == 1) {
        if (allDigits) {
            if (code.length < 4) return NO;        // 3 位太容易误报
            if (code.length > 9) return NO;        // 运单号 / 订单号 / 手机号
            // 10086 / 10010 / 95588 这类服务号
            if (code.length == 5 && ([code hasPrefix:@"10"] || [code hasPrefix:@"95"])) return NO;
            if (shapeOut) *shapeOut = QKMShapeDigits;
            return YES;
        }
        // 字母数字混合：只认「字母前导 + 数字」（A88123 / H01485）。
        // 3.5.6：数字开头、中间夹字母的 token（14pm16 / 2F30x…）是时间、型号、
        // 订单片段，不是取件码 —— 前导字母段之后必须全是数字。
        if (code.length < 4 || code.length > 12) return NO;
        if (digits == 0 || digits == code.length) return NO;
        NSUInteger leadLetters = 0;
        while (leadLetters < code.length) {
            unichar c = [code characterAtIndex:leadLetters];
            if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')) leadLetters++; else break;
        }
        if (leadLetters == 0 || leadLetters == code.length) return NO;
        for (NSUInteger i = leadLetters; i < code.length; i++) {
            unichar c = [code characterAtIndex:i];
            if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')) return NO;
        }
        // 快递单号：2~3 个字母 + 9 位以上数字（YT764306505052）
        if (leadLetters >= 2 && (code.length - leadLetters) >= 9) return NO;
        if (shapeOut) *shapeOut = QKMShapeAlphaNum;
        return YES;
    }

    // 多段：8-3-2015 / 5-5-9-13 / 2-3-05025 / 109-6-4006 / A-7788
    if (digits < 3) return NO;
    if (digits > 10) return NO;                    // 电话 / 运单号
    if (allDigits && digits > 9) return NO;        // 400-123-4567 这类客服电话
    for (NSString *s in segs) if (s.length > 6) return NO;

    // 年份-月-日（2024-06-15）不是货架号
    if (segs.count == 3) {
        NSString *a = segs[0], *b = segs[1], *c = segs[2];
        if (QKMIsDigits(a) && QKMIsDigits(b) && QKMIsDigits(c) && a.length == 4 &&
            ([a hasPrefix:@"19"] || [a hasPrefix:@"20"]) && b.length <= 2 && c.length <= 2) {
            NSInteger m = [b integerValue], d = [c integerValue];
            if (m >= 1 && m <= 12 && d >= 1 && d <= 31) return NO;
        }
    }
    if (shapeOut) *shapeOut = QKMShapeSegments;
    return YES;
}

#pragma mark - 负样本禁区

static BOOL QKMIntersects(NSRange r, NSArray<NSValue *> *list) {
    for (NSValue *v in list) {
        if (NSIntersectionRange(r, [v rangeValue]).length > 0) return YES;
    }
    return NO;
}

/// 先把「看得见但不该抓」的位置圈成禁区。命中禁区的 token 一律不取。
static NSArray<NSValue *> *QKMBlockedRanges(NSString *norm) {
    NSMutableArray *out = [NSMutableArray array];
    // 每条：正则 + 取第几个分组（0 = 整个匹配）
    NSArray *rules = @[
        @[@"1[3-9]\\d{9}", @0],                                   // 手机号
        @[@"\\d{3}[\\*＊xX×]{2,4}\\d{2,4}", @0],                   // 掩码号 138****5678
        @[@"尾号\\s*([0-9A-Za-z]{2,6})", @1],                      // 取尾号9100
        @[@"[A-Za-z]区\\s*(\\d{1,4})\\s*[格号]", @1],               // A区123格 里的 123
        @[@"(?:验证码|校验码|动态码|激活码|短信码|语音码)[^0-9A-Za-z]{0,6}([0-9A-Za-z]{4,8})", @1],
        @[@"\\d{4}\\s*年\\s*\\d{1,2}\\s*月\\s*\\d{1,2}\\s*[日号]?", @0],   // 2024年6月15日
        @[@"\\d{1,2}\\s*月\\s*\\d{1,2}\\s*[日号]", @0],                    // 6月15日
        @[@"\\d{1,2}[:：]\\d{2}", @0],                                     // 12:30 / 8:00
        @[@"\\d{1,2}\\s*点\\s*\\d{1,2}\\s*分?", @0],                        // 21点30分
    ];
    for (NSArray *rule in rules) {
        if (rule.count < 2) continue;
        NSString *pat = rule[0];
        NSInteger group = [rule[1] integerValue];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat
            options:0 error:nil];
        if (!re) continue;
        [re enumerateMatchesInString:norm options:0 range:NSMakeRange(0, norm.length)
                          usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags f, BOOL *stop) {
            NSRange r = m.range;
            if (group > 0 && group < (NSInteger)m.numberOfRanges) {
                NSRange g = [m rangeAtIndex:group];
                if (g.location != NSNotFound) r = g;
            }
            if (r.length) [out addObject:[NSValue valueWithRange:r]];
        }];
    }
    return out;
}

#pragma mark - token 扫描

static NSArray<NSValue *> *QKMTokenRanges(NSString *s, NSRange window) {
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:@"[0-9A-Za-z][0-9A-Za-z\\-]*"
             options:0 error:nil];
    });
    NSMutableArray *out = [NSMutableArray array];
    if (NSMaxRange(window) > s.length) return out;
    [re enumerateMatchesInString:s options:0 range:window
                      usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags f, BOOL *stop) {
        [out addObject:[NSValue valueWithRange:m.range]];
    }];
    return out;
}

#pragma mark - 锚点一：关键词

/// 弱关键词（取件 / 编号 / 口令…）本身也可能是通知标题的一部分，
/// 3.4.9：只准它吃紧随其后的 8 个字；原来 28 字会把整段无关正文里的数字都抓进来。
static BOOL QKMIsWeakKeyword(NSString *kw) {
    for (NSString *w in QKMWeakKeywords()) if ([w isEqualToString:kw]) return YES;
    return NO;
}

static NSArray<NSString *> *QKMAnchorByKeywords(NSString *norm, NSArray<NSString *> *keywords,
                                                NSArray<NSValue *> *blocked) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *kw in keywords) {
        if (!kw.length) continue;
        NSUInteger maxWin = QKMIsWeakKeyword(kw) ? 8 : 28;
        NSRange cursor = NSMakeRange(0, norm.length);
        while (cursor.length) {
            NSRange hit = [norm rangeOfString:kw options:NSCaseInsensitiveSearch range:cursor];
            if (hit.location == NSNotFound) break;
            NSUInteger start = NSMaxRange(hit);
            NSUInteger winLen = MIN(maxWin, norm.length - start);
            if (winLen > 2) {
                NSRange win = NSMakeRange(start, winLen);
                for (NSValue *v in QKMTokenRanges(norm, win)) {
                    NSRange tr = [v rangeValue];
                    if (QKMIntersects(tr, blocked)) continue;
                    NSString *token = [norm substringWithRange:tr];
                    if (QKMInspect(token, nil, NULL)) { [out addObject:token]; break; }
                }
            }
            NSUInteger next = NSMaxRange(hit);
            if (next >= norm.length) break;
            cursor = NSMakeRange(next, norm.length - next);
        }
    }
    return out;
}

#pragma mark - 锚点二：凭引导

/// 「凭」后面紧跟码，且码后 8 个字内出现 取 / 领 / 拿 / 到 / 柜 / 扫码 …
static NSArray<NSString *> *QKMAnchorByLead(NSString *norm, NSArray<NSValue *> *blocked) {
    NSMutableArray *out = [NSMutableArray array];
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:
              @"凭[^0-9A-Za-z]{0,4}([0-9A-Za-z][0-9A-Za-z\\-]{1,17})" options:0 error:nil];
    });
    NSArray *tailWords = @[@"取", @"领", @"拿", @"到", @"柜", @"扫码", @"前往", @"至", @"入", @"出"];
    [re enumerateMatchesInString:norm options:0 range:NSMakeRange(0, norm.length)
                      usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags f, BOOL *stop) {
        if (m.numberOfRanges < 2) return;
        NSRange r = [m rangeAtIndex:1];
        if (r.location == NSNotFound || QKMIntersects(r, blocked)) return;
        NSUInteger after = NSMaxRange(r);
        NSString *tail = after < norm.length
            ? [norm substringWithRange:NSMakeRange(after, MIN((NSUInteger)8, norm.length - after))]
            : @"";
        BOOL ok = NO;
        for (NSString *w in tailWords) if ([tail rangeOfString:w].location != NSNotFound) { ok = YES; break; }
        if (!ok) return;
        NSString *token = [norm substringWithRange:r];
        if (QKMInspect(token, nil, NULL)) [out addObject:token];
    }];
    return out;
}

#pragma mark - 兜底层：特征词 + 动作词 + 码形评分

static NSInteger QKMScoreToken(NSString *norm, NSRange tr, QKMShape shape, BOOL textHasStrong) {
    NSInteger score = (shape == QKMShapeInvalid) ? 0 : 2;   // 码形本身就是证据

    NSUInteger pad = 16, narrow = 8;
    NSUInteger lo = tr.location > pad ? tr.location - pad : 0;
    NSUInteger hi = MIN(norm.length, NSMaxRange(tr) + pad);
    NSString *win = [norm substringWithRange:NSMakeRange(lo, hi - lo)];

    NSUInteger nlo = tr.location > narrow ? tr.location - narrow : 0;
    NSUInteger nhi = MIN(norm.length, NSMaxRange(tr) + narrow);
    NSString *near = [norm substringWithRange:NSMakeRange(nlo, nhi - nlo)];

    for (NSString *w in QKMNegativeWords()) {
        if ([near rangeOfString:w].location != NSNotFound) return -99;
    }
    for (NSString *w in QKMContextWords()) {
        if ([win rangeOfString:w].location != NSNotFound) { score += 2; break; }
    }
    for (NSString *w in QKMActionWords()) {
        if ([win rangeOfString:w].location != NSNotFound) { score += 1; break; }
    }
    if (textHasStrong) score += 1;
    return score;
}

static NSArray<NSString *> *QKMScoredFallback(NSString *norm, NSArray<NSString *> *accepted,
                                              NSArray<NSValue *> *blocked) {
    NSMutableArray *out = [NSMutableArray array];
    BOOL textHasStrong = NO;
    for (NSString *k in QKMStrongKeywords()) {
        if ([norm rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) {
            textHasStrong = YES; break;
        }
    }
    // 3.4.9 真机误报修复：通知里「请 / 到 / 取 / 拿 / 签到 / 申请」这类弱动作词太常见，
    // 单独 +1 分就能把基础 2 分推过 3 分门槛，于是把「2026年」「601398.SH」
    // 「赚6371番茄」「涨到5122」「限量3000份」里的普通数字全收成了取件码。
    // 因此纯数字码必须满足：它自己前后 16 字的窗口里真的有取件语境词。
    // 注意不能只看全文 —— 通知标题只要带「取件通知」四个字，就会把整条无关正文
    // 里的数字全放进来（真机 __NOTIFY__ 端到端验证踩过这个坑）。
    // 强码形（字母数字混合 / 多段连字符）不受此限制：5-5-9-13 / A88123 仍照抓。
    for (NSValue *v in QKMTokenRanges(norm, NSMakeRange(0, norm.length))) {
        NSRange tr = [v rangeValue];
        if (QKMIntersects(tr, blocked)) continue;
        NSString *clean = nil;
        QKMShape shape = QKMShapeInvalid;
        if (!QKMInspect([norm substringWithRange:tr], &clean, &shape)) continue;

        // 已经抓到的码（含子串）不再重抓：A88231 抓到了就不再收 88231
        BOOL dup = NO;
        for (NSString *a in accepted) {
            if ([a rangeOfString:clean options:NSCaseInsensitiveSearch].location != NSNotFound) {
                dup = YES; break;
            }
        }
        if (dup) continue;

        // 纯数字：语境证据必须就在码附近，全文别处有「取件」不算数
        if (shape == QKMShapeDigits) {
            NSUInteger lo = tr.location > 8 ? tr.location - 8 : 0;
            NSUInteger hi = MIN(norm.length, NSMaxRange(tr) + 8);
            NSString *win = [norm substringWithRange:NSMakeRange(lo, hi - lo)];
            BOOL nearContext = NO;
            for (NSString *w in QKMContextWords()) {
                if ([win rangeOfString:w].location != NSNotFound) { nearContext = YES; break; }
            }
            if (!nearContext) {
                for (NSString *k in QKMStrongKeywords()) {
                    if ([win rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) {
                        nearContext = YES; break;
                    }
                }
            }
            if (!nearContext) continue;
        }
        if (QKMScoreToken(norm, tr, shape, textHasStrong) >= 3) [out addObject:clean];
    }
    return out;
}

#pragma mark - 主题

@implementation QKMParser

+ (NSString *)normalizeCode:(NSString *)code {
    NSString *s = [[QKMNormalizeText(code ?: @"") uppercaseString]
        stringByReplacingOccurrencesOfString:@" " withString:@""];
    return s;
}

/// 3.5.6：来源的对外文案 —— bundle id 换成「通知」/ App 名，合并来源逐段处理
+ (NSString *)friendlySource:(NSString *)s {
    return QKMFriendlySource(s);
}

+ (NSArray<NSString *> *)codesFromText:(NSString *)text {
    if (!text.length) return @[];
    NSString *norm = QKMNormalizeText(text);
    BOOL hasContext = NO;
    for (NSString *w in QKMContextWords()) {
        if ([norm rangeOfString:w].location != NSNotFound) { hasContext = YES; break; }
    }

    NSMutableArray<NSString *> *keywords = [QKMStrongKeywords() mutableCopy];
    if (hasContext) [keywords addObjectsFromArray:QKMWeakKeywords()];
    NSString *custom = [QKMConfig customKeywords] ?: @"";
    for (NSString *part in [custom componentsSeparatedByCharactersInSet:
        [NSCharacterSet characterSetWithCharactersInString:@",，、;； \n\t"]]) {
        NSString *k = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (k.length >= 2 && k.length <= 12) [keywords addObject:k];
    }

    NSArray<NSValue *> *blocked = QKMBlockedRanges(norm);
    NSMutableArray *codes = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    void (^add)(NSArray *) = ^(NSArray *arr) {
        for (NSString *c in arr) {
            NSString *key = [self normalizeCode:c];
            if (!key.length || [seen containsObject:key]) continue;
            [seen addObject:key];
            [codes addObject:c];
        }
    };

    // ③-1 关键词锚点（取件码 / 货架号 / 取餐码 …）
    add(QKMAnchorByKeywords(norm, keywords, blocked));
    // ③-2 凭引导锚点（请凭0614-056取件 / 凭0202-0047到）
    add(QKMAnchorByLead(norm, blocked));
    // ④ 兜底评分 3.4.6：只在「两条锚点一个都没抓到」或「原文明确说有多个包裹」时才补。
    //    原来无条件兜底会把「取件码470812，货架5-5-9-13」里的货架位置号也当成第二个取件码，
    //    真机模拟短信验证确认了这一点。单独出现 5-5-9-13 时仍然照抓（此时 codes 为空）。
    BOOL multiParcel = NO;
    for (NSString *w in @[@"另有", @"还有", @"以及", @"第二个", @"第2个", @"共2件",
                          @"共3件", @"两件", @"两个包裹", @"另一件", @"两单"]) {
        if ([norm rangeOfString:w].location != NSNotFound) { multiParcel = YES; break; }
    }
    if (!codes.count || multiParcel) add(QKMScoredFallback(norm, codes, blocked));

    // ⑤ 手动 / 扫码：整段本身就是一个码
    if (!codes.count) {
        NSString *bare = QKMCleanCode(norm);
        if (QKMInspect(bare, nil, NULL)) [codes addObject:bare];
    }

    // ⑥ 3.4.6 子串去重：只要一个码被另一个更长的码完整包含，就丢掉短的那个。
    //    这是针对真机上出现的「8-3-2015 与 8-3-2 同时入库」这类半截码的兜底防线，
    //    无论半截码来自哪一层（含调试通道读到半截文本），都不会再落进 plist。
    NSArray *byLen = [codes sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSUInteger la = [self normalizeCode:a].length, lb = [self normalizeCode:b].length;
        return la > lb ? NSOrderedAscending : (la < lb ? NSOrderedDescending : NSOrderedSame);
    }];
    NSMutableArray *final = [NSMutableArray array];
    for (NSString *c in byLen) {
        NSString *k = [self normalizeCode:c];
        BOOL covered = NO;
        for (NSString *f in final) {
            if ([[self normalizeCode:f] rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) {
                covered = YES; break;
            }
        }
        if (!covered) [final addObject:c];
    }
    return final;
}

#pragma mark - 归类

+ (NSString *)stationFromText:(NSString *)text section:(NSString *)section {
    NSString *norm = QKMNormalizeText(text ?: @"");
    NSDictionary *best = nil;
    NSUInteger bestLen = 0;
    NSInteger bestP = -1;
    for (NSDictionary *r in QKMStationRules()) {
        NSString *m = r[@"m"];
        if ([norm rangeOfString:m options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
        NSInteger p = [r[@"p"] integerValue];
        NSUInteger len = m.length;
        if (p > bestP || (p == bestP && len > bestLen)) { best = r; bestP = p; bestLen = len; }
    }
    if (best) return best[@"n"];
    NSString *sec = QKMSectionMap()[section];
    if (sec.length) return sec;
    return @"其它";
}

+ (NSString *)categoryFromText:(NSString *)text section:(NSString *)section {
    NSString *norm = QKMNormalizeText(text ?: @"");
    NSDictionary *best = nil;
    NSUInteger bestLen = 0;
    NSInteger bestP = -1;
    for (NSDictionary *r in QKMStationRules()) {
        NSString *m = r[@"m"];
        if ([norm rangeOfString:m options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
        NSInteger p = [r[@"p"] integerValue];
        NSUInteger len = m.length;
        if (p > bestP || (p == bestP && len > bestLen)) { best = r; bestP = p; bestLen = len; }
    }
    return best[@"c"] ?: @"其它";
}

static NSString *QKMLocationFromText(NSString *text) {
    NSString *norm = QKMNormalizeText(text ?: @"");
    NSArray *pats = @[
        @"(?:取件地址|取货地址|地址|位于|请至|请到|到)[:：\\s]*([^\\s，,。；;]{4,50})"
    ];
    for (NSString *p in pats) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:p options:0 error:nil];
        NSTextCheckingResult *m = [re firstMatchInString:norm options:0 range:NSMakeRange(0, norm.length)];
        if (m && m.numberOfRanges > 1) {
            NSString *a = [norm substringWithRange:[m rangeAtIndex:1]];
            NSRange cut = [a rangeOfString:@"取您的"];
            if (cut.location != NSNotFound) a = [a substringToIndex:cut.location];
            cut = [a rangeOfString:@"取件"];
            if (cut.location != NSNotFound && cut.location > 4) a = [a substringToIndex:cut.location];
            if (a.length > 40) a = [a substringToIndex:40];
            return a;
        }
    }
    return @"";
}

#pragma mark - 到期时间（本机推算，不联网）

static NSDate *QKMDateFromMatch(NSString *norm, NSString *pattern, NSInteger hourGroup,
                                NSInteger minuteGroup, NSDate *dayStart, NSInteger dayOffset) {
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern
        options:0 error:nil];
    if (!re) return nil;
    NSTextCheckingResult *m = [re firstMatchInString:norm options:0 range:NSMakeRange(0, norm.length)];
    if (!m) return nil;
    NSInteger hour = 21, minute = 0;
    if (hourGroup > 0 && hourGroup < (NSInteger)m.numberOfRanges) {
        NSRange r = [m rangeAtIndex:hourGroup];
        if (r.location != NSNotFound) hour = [[norm substringWithRange:r] integerValue];
    }
    if (minuteGroup > 0 && minuteGroup < (NSInteger)m.numberOfRanges) {
        NSRange r = [m rangeAtIndex:minuteGroup];
        if (r.location != NSNotFound) minute = [[norm substringWithRange:r] integerValue];
    }
    if (hour < 0 || hour > 23) hour = 21;
    if (minute < 0 || minute > 59) minute = 0;
    return [dayStart dateByAddingTimeInterval:dayOffset * 86400 + hour * 3600 + minute * 60];
}

/// 只认「原文里真的写了」的到期时间：24 小时内 / 3 天内 / 今天 21 点前 / 明天 12 点前 / 6 月 15 日。
/// 没写就返回 nil —— 卡片右侧的倒计时只用这个结果，绝不拿猜测值糊弄人。
+ (NSDate *)explicitDeadlineFromText:(NSString *)text capturedAt:(NSDate *)date category:(NSString *)category {
    NSString *norm = QKMNormalizeText(text ?: @"");
    NSDate *base = [date isKindOfClass:[NSDate class]] ? date : [NSDate date];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *dayStart = [cal startOfDayForDate:base];

    // 「24 小时内」「48h 内」
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"(\\d{1,3})\\s*(?:个)?\\s*小时\\s*(?:内|之内)" options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:norm options:0 range:NSMakeRange(0, norm.length)];
    if (m) {
        NSInteger h = [[norm substringWithRange:[m rangeAtIndex:1]] integerValue];
        if (h > 0 && h <= 240) return [base dateByAddingTimeInterval:h * 3600.0];
    }
    // 「3 天内」
    re = [NSRegularExpression regularExpressionWithPattern:
        @"(\\d{1,2})\\s*天\\s*(?:内|之内)" options:0 error:nil];
    m = [re firstMatchInString:norm options:0 range:NSMakeRange(0, norm.length)];
    if (m) {
        NSInteger d = [[norm substringWithRange:[m rangeAtIndex:1]] integerValue];
        if (d > 0 && d <= 30) return [base dateByAddingTimeInterval:d * 86400.0];
    }
    // 「今天 21 点前」「今晚 21:30 前」
    NSDate *d = QKMDateFromMatch(norm, @"(?:今天|今日|今晚|当天)\\s*(\\d{1,2})\\s*(?:点|:|时)\\s*(\\d{1,2})?",
                                 1, 2, dayStart, 0);
    if (d) return d;
    // 「明天 12 点前」
    d = QKMDateFromMatch(norm, @"(?:明天|明日|次日)\\s*(\\d{1,2})\\s*(?:点|:|时)\\s*(\\d{1,2})?",
                         1, 2, dayStart, 1);
    if (d) return d;
    // 「6 月 15 日 21 点前」
    re = [NSRegularExpression regularExpressionWithPattern:
        @"(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*[日号]\\s*(?:(\\d{1,2})\\s*(?:点|时))?" options:0 error:nil];
    m = [re firstMatchInString:norm options:0 range:NSMakeRange(0, norm.length)];
    if (m) {
        NSInteger mon = [[norm substringWithRange:[m rangeAtIndex:1]] integerValue];
        NSInteger day = [[norm substringWithRange:[m rangeAtIndex:2]] integerValue];
        NSInteger hour = 21;
        NSRange hr = [m rangeAtIndex:3];
        if (hr.location != NSNotFound) hour = [[norm substringWithRange:hr] integerValue];
        NSDateComponents *c = [[NSDateComponents alloc] init];
        c.month = mon; c.day = day; c.hour = hour;
        NSDate *cand = [cal dateFromComponents:c];
        if (cand) {
            // 跨年：算出来的日子已经过去两个月以上，就当成明年
            if ([cand timeIntervalSinceDate:base] < -60 * 86400) {
                c.year = [cal component:NSCalendarUnitYear fromDate:base] + 1;
                NSDate *next = [cal dateFromComponents:c];
                if (next) cand = next;
            }
            return cand;
        }
    }

    // 这里不再兜底：没写到期时间就是「不知道」，由调用方决定怎么显示
    return nil;
}

+ (NSDate *)deadlineFromText:(NSString *)text capturedAt:(NSDate *)date category:(NSString *)category {
    NSDate *explicitDate = [self explicitDeadlineFromText:text capturedAt:date category:category];
    if (explicitDate) return explicitDate;

    // 短信里没写，就按业态给个保守值：柜机最紧、外卖最快。
    // 这个值只用于排序 / 紧急度判断，不参与「还剩 X 小时」的展示。
    NSDate *base = [date isKindOfClass:[NSDate class]] ? date : [NSDate date];
    if ([category isEqualToString:@"快递柜"]) return [base dateByAddingTimeInterval:36 * 3600.0];
    if ([category isEqualToString:@"外卖"])   return [base dateByAddingTimeInterval:2 * 3600.0];
    return [base dateByAddingTimeInterval:72 * 3600.0];
}

+ (NSDate *)deadlineForRecord:(NSDictionary *)r {
    if ([r[QKMKeyExpireOK] boolValue]) {
        id stored = r[QKMKeyExpire];
        if ([stored isKindOfClass:[NSDate class]]) return stored;
    }
    // 老记录（3.4.2 及以前）没有 expireExplicit 标记，其中的 expire 可能只是猜测值，
    // 所以这里重新按原文解析一次：解析不出来就返回 nil，卡片右侧不显示倒计时。
    NSDate *date = [r[QKMKeyDate] isKindOfClass:[NSDate class]] ? r[QKMKeyDate] : [NSDate date];
    NSString *cat = r[QKMKeyCategory] ?: @"";
    return [self explicitDeadlineFromText:r[QKMKeyRaw] ?: @"" capturedAt:date category:cat];
}

+ (NSString *)deadlineTextForRecord:(NSDictionary *)r {
    if ([r[QKMKeyDone] boolValue]) return @"";
    NSDate *expire = [self deadlineForRecord:r];
    if (!expire) return @"";
    NSTimeInterval left = [expire timeIntervalSinceNow];
    NSCalendar *cal = [NSCalendar currentCalendar];

    if (left <= 0) {
        NSTimeInterval over = -left;
        if (over < 3600) return @"已超时";
        if (over < 86400) return [NSString stringWithFormat:@"已超 %ld 小时", (long)(over / 3600)];
        return [NSString stringWithFormat:@"已超 %ld 天", (long)(over / 86400)];
    }
    if (left < 3600) return @"还剩不到 1 小时";
    if (left < 6 * 3600) return [NSString stringWithFormat:@"还剩 %ld 小时", (long)(left / 3600)];

    NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth |
        NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute) fromDate:expire];
    NSDate *today = [cal startOfDayForDate:[NSDate date]];
    NSDate *expireDay = [cal startOfDayForDate:expire];
    NSTimeInterval dayDiff = [expireDay timeIntervalSinceDate:today] / 86400.0;

    // 整点只写「14 点前」，带零头就写「14:30 前」，别把 14:59 说成 14 点
    NSString *clock = c.minute > 0
        ? [NSString stringWithFormat:@"%ld:%02ld", (long)c.hour, (long)c.minute]
        : [NSString stringWithFormat:@"%ld 点", (long)c.hour];

    if (dayDiff < 1) return [NSString stringWithFormat:@"今天 %@前", clock];
    if (dayDiff < 2) return [NSString stringWithFormat:@"明天 %@前", clock];
    if (left < 72 * 3600) return [NSString stringWithFormat:@"还剩 %ld 小时", (long)(left / 3600)];
    return [NSString stringWithFormat:@"还剩 %ld 天", (long)(left / 86400)];
}

+ (BOOL)isRecordUrgent:(NSDictionary *)r {
    if ([r[QKMKeyDone] boolValue]) return NO;
    NSDate *expire = [self deadlineForRecord:r];
    if (!expire) return NO;
    return [expire timeIntervalSinceNow] < 2 * 3600;
}

#pragma mark - 记录

+ (NSArray<NSDictionary *> *)recordsFromText:(NSString *)text section:(NSString *)section {
    NSArray *codes = [self codesFromText:text];
    if (!codes.count) return @[];

    NSString *station  = [self stationFromText:text section:section];
    NSString *category = [self categoryFromText:text section:section];
    NSString *address  = QKMLocationFromText(text) ?: @"";
    // 全文保留（plist 里可回看原文，最多 1200 字）
    NSString *raw = text.length > 1200 ? [text substringToIndex:1200] : (text ?: @"");
    NSDate *now = [NSDate date];
    NSString *source = QKMSectionMap()[section] ?: @"通知";
    NSDate *expire = [self explicitDeadlineFromText:text capturedAt:now category:category];

    NSMutableArray *out = [NSMutableArray array];
    for (NSString *code in codes) {
        NSMutableDictionary *rec = [@{
            QKMKeyID       : [[NSUUID UUID] UUIDString],
            QKMKeyCode     : code,
            QKMKeyStation  : station,
            QKMKeyCategory : category,
            QKMKeyAddress  : address,
            QKMKeyRaw      : raw,
            QKMKeyDate     : now,
            QKMKeyExpireOK : @(expire != nil),
            QKMKeyDone     : @NO,
            QKMKeySource   : source
        } mutableCopy];
        if (expire) rec[QKMKeyExpire] = expire;   // 只有原文写清楚了才存
        [out addObject:rec];
    }
    return out;
}

#pragma mark - 到件语境 / 运单号标准（3.5.6）

/// 提醒准入：文本里必须能看出包裹「在哪」。支付宝那种「待取件通知」推送只有泛词、
/// 没有任何驿站 / 柜机信息，抓不到码也没有详情可回填，8 条合并起来就是一张乱卡。
+ (BOOL)hasParcelPlaceContext:(NSString *)text {
    NSString *norm = QKMNormalizeText(text ?: @"");
    if (!norm.length) return NO;
    NSArray *places = @[@"丰巢", @"菜鸟", @"驿站", @"快递柜", @"智能柜", @"快递超市",
                        @"柜机", @"速递易", @"云柜", @"兔喜", @"妈妈驿站", @"多多驿站",
                        @"近邻宝", @"格格货栈", @"蜜罐", @"自提柜", @"自提点", @"货架",
                        @"代收点", @"快递点", @"包裹柜", @"外卖柜", @"取餐柜"];
    for (NSString *w in places) {
        if ([norm rangeOfString:w].location != NSNotFound) return YES;
    }
    return NO;
}

/// 快递运单号标准（与 QKMTransit.looksLikeWaybill 同一套，参照各家快递短信格式）：
///  ① 12~16 位纯数字（申通 773… / 中通 78… / 圆通…）
///  ② 2~4 个字母前缀 + 9~16 位数字（SF… YT… JD… JT…）
///  ③ 1Z + 16 位（UPS）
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

+ (NSDictionary *)reminderFromText:(NSString *)text title:(NSString *)title section:(NSString *)section {
    NSString *body = text ?: @"";
    NSString *head = title ?: @"";
    NSString *all = body.length ? (head.length ? [head stringByAppendingFormat:@"\n%@", body] : body) : head;
    if (!all.length) return nil;
    if (all.length > 300) return nil;      // 提醒都很短，长文基本是公众号 / 群聊

    NSString *norm = QKMNormalizeText(all);
    // 噪声：聊天与广告一律不当成取件提醒
    for (NSString *w in @[@"红包", @"优惠券", @"秒杀", @"折扣", @"群", @"撤回", @"拍了拍",
                          @"[图片]", @"[链接]", @"[视频]", @"邀请有礼", @"直播间", @"广告"])
        if ([norm rangeOfString:w].location != NSNotFound) return nil;

    // 打分而不是「命中一个词就算」：标题里带「取件通知」的骚扰推送（社保 / 股票 / 短剧）
    // 正文与快递无关，只会有 1 个信号；真的到件提醒至少有 2 个不同信号。
    NSArray *signals = @[@"取件码", @"取件通知", @"取件提醒", @"待取件", @"待领取",
                         @"到柜", @"入柜", @"已放入", @"已存入", @"已投递",
                         @"快递", @"包裹", @"丰巢", @"菜鸟", @"驿站", @"快递柜",
                         @"智能柜", @"派送", @"投递", @"物流", @"到件"];
    NSInteger score = 0;
    NSMutableArray *hit = [NSMutableArray array];
    for (NSString *w in signals) {
        if ([norm rangeOfString:w].location == NSNotFound) continue;
        if ([hit containsObject:w]) continue;
        [hit addObject:w];
        score++;
    }
    if (score < 2) return nil;

    // 3.5.6：只有泛词（待取件通知 / 快递 / 包裹）没有具体地点的提醒不入库。
    // 没有驿站 / 柜机就抓不到码、也没有详情可回填，只会变成待取列表里
    // 「支付宝 · 待取件(8条)」这种用户根本用不上的乱卡。
    // 例外：推送本身就是菜鸟 / 丰巢 App 发的 —— 自动取详情就是去这两个 App，
    // 来源足够明确，没有地点词也放行。
    NSString *secName = QKMSectionMap()[section] ?: @"";
    BOOL parcelApp = [secName isEqualToString:@"菜鸟"] || [secName isEqualToString:@"丰巢"];
    if (!parcelApp && ![self hasParcelPlaceContext:norm]) return nil;

    NSString *hint = [head stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    if (!hint.length) hint = [norm stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    if (hint.length > 26) hint = [[hint substringToIndex:26] stringByAppendingString:@"…"];

    return @{
        QKMKeyID       : [[NSUUID UUID] UUIDString],
        QKMKeyCode     : @"",
        QKMKeyKind     : @"reminder",
        QKMKeyStation  : [self stationFromText:norm section:section] ?: @"快递",
        QKMKeyCategory : [self categoryFromText:norm section:section] ?: @"包裹",
        QKMKeyAddress  : QKMLocationFromText(all) ?: @"",
        QKMKeyRaw      : all.length > 600 ? [all substringToIndex:600] : all,
        QKMKeyDate     : [NSDate date],
        QKMKeyDone     : @NO,
        // 3.5.6：来源走对外文案 —— 拼多多 / 淘宝这些包名换成 App 名，
        // 不认识的 bundle id 直接记「通知」，别把 com.xs.fm 摆到卡面上
        QKMKeySource   : QKMFriendlySource(QKMSectionMap()[section] ?: (section.length ? section : @"通知")),
        QKMKeyHint     : hint,
        QKMKeyHits     : @1
    };
}

@end
