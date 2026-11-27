//
//  CACT9.m
//  CallAssistStatusBar v2
//
//  T9 拼音搜号（实现说明见 CACT9.h）。
//
//  ── v0.9.115 重写要点 ───────────────────────────────────────────────────────
//  上一版（0.9.114）只有一个「姓名 1/20」的标签，用户反馈：
//    · 输入一个 9 命中 20 人，只能一个一个点，**根本看不到列表**
//    · 输完拼音只显示「人名」，看不到这个人**对应的手机号**
//
//  这一版改成两层界面：
//    ① 候选条（LCD 与数字键盘之间的空隙里）：姓名 + 手机号 + 「20 个 ›」，
//       点击展开完整列表。这一条**不遮任何按键**，可以继续输数字。
//    ② 候选列表（覆盖数字键盘区域，可滚动、可点选）：每行「姓名 / 号码」，
//       点一行就把号码填进输入框，**真正能拨给这个人**。
//
//  ── 设计取舍 ────────────────────────────────────────────────────────────────
//  1) **不拦截输入**。没有 hook `phonePad:keyDown:` 去改数字，只补显示、
//     只在用户主动点选候选时替换输入框文本。功能坏了最多「搜不到人」，不影响拨号。
//  2) **系统优先**。`_contactLabel` 已有系统填的姓名（真的存过这个号码）→ 让位。
//  3) **索引离线建**。通讯录遍历 + 拼音转换放后台串行队列，只建一次；
//     匹配在主线程做（584 条 < 2ms）。
//  4) 只在 MobilePhone 进程生效。
//

#import "CACT9.h"
#import "CACPrefs.h"
#import <Contacts/Contacts.h>
#import <UIKit/UIKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreTelephony/CTTelephonyNetworkInfo.h>
#import <CoreTelephony/CTCarrier.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <fcntl.h>
#import <sys/time.h>
#import <stdarg.h>
#import <unistd.h>
#import <notify.h>   // ★ v0.9.134：notifyd state 通道（沙盒内唯一可信的总开关传值方式）

#pragma mark - 诊断日志（裸 fd，不走 NSLog，不加锁）

static void T9Log(const char *fmt, ...) {
    static int fd = -2;
    if (fd == -2) {
        NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-t9.log"];
        fd = open([p fileSystemRepresentation], O_WRONLY | O_CREAT | O_APPEND, 0644);
    }
    if (fd < 0) return;

    char buf[600];
    struct timeval tv;
    gettimeofday(&tv, NULL);
    int n = snprintf(buf, sizeof(buf), "%ld.%03d ", (long)tv.tv_sec, (int)(tv.tv_usec / 1000));
    if (n < 0 || n > (int)sizeof(buf) - 4) return;

    va_list ap;
    va_start(ap, fmt);
    int m = vsnprintf(buf + n, sizeof(buf) - (size_t)n - 2, fmt, ap);
    va_end(ap);
    if (m > 0) n += m;
    if (n > (int)sizeof(buf) - 2) n = (int)sizeof(buf) - 2;
    buf[n++] = '\n';
    if (write(fd, buf, (size_t)n) < 0) { /* 忽略 */ }
}

#pragma mark - 数据模型

@interface CACT9Phone : NSObject
@property (nonatomic, copy) NSString *number;   // 纯数字（去掉空格 / 括号 / 横线）
@property (nonatomic, copy) NSString *label;    // 手机 / 工作 / 住宅
@end
@implementation CACT9Phone
@end

@interface CACT9Entry : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *t9Initials;   // 姓名拼音首字母 → T9 数字串
@property (nonatomic, copy) NSString *t9Full;       // 姓名全拼       → T9 数字串
@property (nonatomic, copy) NSArray<CACT9Phone *> *phones;
@end
@implementation CACT9Entry
@end

/// 一条可点的候选（= 一个「联系人 × 一个号码」）
@interface CACT9Hit : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *number;
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *area;     // ★ v0.9.136 归属地（"江苏 南京 移动"）
@property (nonatomic, assign) NSInteger score;
@property (nonatomic, assign) BOOL service;   // ★ v0.9.198：内置服务号码行（显示「号码 名称」，第二行不再重复号码）
@end
@implementation CACT9Hit
@end

#pragma mark - 索引

static NSArray<CACT9Entry *> *gT9Index = nil;      // 只整体替换，不原地改
static BOOL gT9Building = NO;
static NSTimeInterval gT9LastBuild = 0;

#pragma mark - 拼音 / T9 转换

/// 汉字 → 带声调拼音 → 去声调小写拼音（"张三" → "zhang san"）
static NSString *CACT9Pinyin(NSString *s) {
    if (s.length == 0) return @"";
    NSMutableString *m = [s mutableCopy];
    // 这两步是公开 API（CoreFoundation），不需要任何第三方拼音表
    CFStringTransform((__bridge CFMutableStringRef)m, NULL, kCFStringTransformMandarinLatin, NO);
    CFStringTransform((__bridge CFMutableStringRef)m, NULL, kCFStringTransformStripDiacritics, NO);
    return [m lowercaseString];
}

/// "zhang san" → "zs"
static NSString *CACT9Initials(NSString *pinyin) {
    NSMutableString *o = [NSMutableString string];
    for (NSString *w in [pinyin componentsSeparatedByString:@" "]) {
        if (w.length) [o appendString:[w substringToIndex:1]];
    }
    return o;
}

/// 字母 → 电话按键数字（非字母返回 0）
static char CACT9DigitForChar(unichar c) {
    if (c >= 'a' && c <= 'c') return '2';
    if (c >= 'd' && c <= 'f') return '3';
    if (c >= 'g' && c <= 'i') return '4';
    if (c >= 'j' && c <= 'l') return '5';
    if (c >= 'm' && c <= 'o') return '6';
    if (c >= 'p' && c <= 's') return '7';
    if (c >= 't' && c <= 'v') return '8';
    if (c >= 'w' && c <= 'z') return '9';
    return 0;
}

/// 任意字符串 → 只保留字母对应的 T9 数字串
static NSString *CACT9Digits(NSString *s) {
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        char d = CACT9DigitForChar([s characterAtIndex:i]);
        if (d) [o appendFormat:@"%c", d];
    }
    return o;
}

/// 只保留 0-9（号码归一化）
static NSString *CACT9NumberDigits(NSString *s) {
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c >= '0' && c <= '9') [o appendFormat:@"%C", c];
    }
    return o;
}

/// ★ v0.9.116：从输入框原文里取出「纯数字」。
///
///   iPhone 的拨号框会自己给长数字插格式：`94264726` 打成 `9426 4726`、
///   `13800138000` 打成 `138 0013 8000`，双卡时还会出现 `(10) 88` 这种前缀。
///   旧代码直接拿 text 逐位判「是不是 2~9」，**只要有一个空格就整串作废**，
///   于是「输入完整拼音（8 位以上）不出现联系人」—— 这就是那个 bug 的根因。
///
///   现在先把非数字全部剥掉再判，格式怎么插都不影响匹配。
static NSString *CACT9CleanDigits(NSString *raw) {
    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) return @"";
    NSMutableString *o = [NSMutableString stringWithCapacity:raw.length];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar c = [raw characterAtIndex:i];
        if (c >= '0' && c <= '9') [o appendFormat:@"%C", c];
    }
    return o;
}

/// 11 位手机号显示成 138 0013 8000，其它原样
/// ★ v0.9.120：设置里「系统号码格式」关掉就原样输出（连着的一串）
static NSString *CACT9PrettyNumber(NSString *n) {
    if (![CACPrefs boolForKey:@"t9SystemNumberFormat" def:YES]) return n ?: @"";
    if (n.length == 11 && [n characterAtIndex:0] == '1') {
        return [NSString stringWithFormat:@"%@ %@ %@",
                [n substringWithRange:NSMakeRange(0, 3)],
                [n substringWithRange:NSMakeRange(3, 4)],
                [n substringWithRange:NSMakeRange(7, 4)]];
    }
    return n ?: @"";
}

#pragma mark - 例外号码

/// 面板里「例外号码」是一行文本（逗号 / 空格 / 换行分隔），命中的号码不参与 T9
static NSArray<NSString *> *CACT9Exceptions(void) {
    NSString *raw = [CACPrefs stringForKey:@"t9Exceptions" def:@""];
    if (raw.length == 0) return @[];
    NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@",，;； \t\r\n"];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *p in [raw componentsSeparatedByCharactersInSet:sep]) {
        NSString *d = CACT9NumberDigits(p);
        if (d.length >= 4) [out addObject:d];
    }
    return out;
}

/// 「优先显示号码」：完整匹配时排到最前面（比如 110 / 120 / 95555）
static NSArray<NSString *> *CACT9PriorityNumbers(void) {
    NSString *raw = [CACPrefs stringForKey:@"t9PriorityNumbers" def:@"110,120,119,114,122,911"];
    if (raw.length == 0) return @[];
    NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@",，;； \t\r\n"];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *p in [raw componentsSeparatedByCharactersInSet:sep]) {
        NSString *d = CACT9NumberDigits(p);
        if (d.length >= 3) [out addObject:d];
    }
    return out;
}

#pragma mark - 建索引

static void CACT9BuildIndexAsync(void) {
    if (gT9Building) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - gT9LastBuild < 20.0) return;      // 20s 内不重复建
    gT9Building = YES;
    gT9LastBuild = now;
    T9Log("[build] kickoff");

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableArray<CACT9Entry *> *list = [NSMutableArray array];
        __block NSUInteger total = 0;
        __block NSUInteger skipped = 0;
        __block NSString *firstErr = nil;

        @try {
            CNContactStore *store = [[CNContactStore alloc] init];
            CNAuthorizationStatus st = [CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts];
            T9Log("[build] auth=%ld (0=undetermined 1=restricted 2=denied 3=authorized)", (long)st);
            if (st == CNAuthorizationStatusNotDetermined) {
                [store requestAccessForEntityType:CNEntityTypeContacts
                                completionHandler:^(BOOL granted, NSError *e) {
                    if (granted) { gT9LastBuild = 0; CACT9BuildIndexAsync(); }
                }];
                gT9Building = NO;
                return;
            }
            if (st != CNAuthorizationStatusAuthorized) {
                gT9Building = NO;
                return;
            }

            NSArray *keys = @[CNContactGivenNameKey, CNContactFamilyNameKey,
                              CNContactMiddleNameKey, CNContactNicknameKey,
                              CNContactOrganizationNameKey, CNContactPhoneNumbersKey];
            CNContactFetchRequest *req = [[CNContactFetchRequest alloc] initWithKeysToFetch:keys];
            req.sortOrder = CNContactSortOrderUserDefault;

            NSError *ferr = nil;
            [store enumerateContactsWithFetchRequest:req error:&ferr
                                          usingBlock:^(CNContact *c, BOOL *stop) {
                (void)stop;
                total++;
                @try {
                    // ★ 不用 CNContactFormatter：它对 keysToFetch 要求极严，少一个键就抛
                    //   CNContactPropertyNotFetchedException，一条就能打断整个枚举。
                    NSString *fam = c.familyName ?: @"";
                    NSString *giv = c.givenName ?: @"";
                    NSString *name = nil;
                    if (fam.length || giv.length) name = [fam stringByAppendingString:giv];
                    if (name.length == 0) name = c.middleName;
                    if (name.length == 0) name = c.nickname;
                    if (name.length == 0) name = c.organizationName;
                    if (name.length == 0) { skipped++; return; }

                    // ★ v0.9.115：连号码一起收进来。没有号码的联系人直接跳过 ——
                    //   T9 的终点是「拨出去」，没有号码的条目选中了也没用。
                    NSMutableArray<CACT9Phone *> *phones = [NSMutableArray array];
                    NSMutableSet<NSString *> *seenNum = [NSMutableSet set];
                    for (CNLabeledValue<CNPhoneNumber *> *lv in c.phoneNumbers) {
                        NSString *raw = lv.value.stringValue;
                        NSString *d = CACT9NumberDigits(raw);
                        if (d.length < 5) continue;
                        if ([seenNum containsObject:d]) continue;
                        [seenNum addObject:d];

                        CACT9Phone *p = [CACT9Phone new];
                        p.number = d;
                        NSString *lab = lv.label;
                        if ([lab hasPrefix:@"_$!<"]) {
                            // _$!<Mobile>!$_ → Mobile
                            NSRange r = NSMakeRange(4, lab.length > 8 ? lab.length - 8 : 0);
                            lab = [lab substringWithRange:r];
                        }
                        p.label = [CNLabeledValue localizedStringForLabel:lab] ?: @"";
                        [phones addObject:p];
                        if (phones.count >= 4) break;
                    }
                    if (phones.count == 0) { skipped++; return; }

                    NSString *py = CACT9Pinyin(name);
                    if (py.length == 0) { skipped++; return; }

                    CACT9Entry *e = [CACT9Entry new];
                    e.name = name;
                    e.t9Initials = CACT9Digits(CACT9Initials(py));
                    e.t9Full     = CACT9Digits([py stringByReplacingOccurrencesOfString:@" " withString:@""]);
                    e.phones     = phones;
                    if (e.t9Initials.length || e.t9Full.length) [list addObject:e];
                    else skipped++;
                } @catch (NSException *ex) {
                    skipped++;
                    if (!firstErr) firstErr = ex.reason ?: ex.name;
                }
            }];
            if (ferr && !firstErr) firstErr = ferr.localizedDescription;
        } @catch (NSException *e) {
            // 通讯录读失败就当没有索引，功能静默不生效
            if (!firstErr) firstErr = e.reason ?: e.name;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            gT9Index = list;          // 整体替换，读侧永远看到一致快照
            gT9Building = NO;
            T9Log("[build] done contacts=%lu total=%lu skipped=%lu err=%s",
                  (unsigned long)list.count, (unsigned long)total,
                  (unsigned long)skipped, firstErr.UTF8String ?: "(none)");
            for (NSUInteger i = 0; i < list.count && i < 3; i++) {
                CACT9Entry *e = list[i];
                T9Log("[build] sample name=%s ini=%s full=%s num=%s",
                      e.name.UTF8String ?: "?", e.t9Initials.UTF8String ?: "?",
                      e.t9Full.UTF8String ?: "?",
                      e.phones.firstObject.number.UTF8String ?: "?");
            }
        });
    });
}

void CACT9ReloadIndex(void) {
    gT9LastBuild = 0;
    CACT9BuildIndexAsync();
}

#pragma mark - 匹配

/// ★ v0.9.121：**任何纯数字都允许查询**。
///   旧版这里要求每一位都在 2~9，而手机号必然含 1（138…）和 0，
///   于是用户一输数字整串就被判为「不是 T9 查询」，候选条根本不出现 ——
///   这就是「输入数字没有电话关联」的根因。
///   姓名（T9）串本来就不可能含 0/1，所以放宽后不会误匹配姓名。
static BOOL CACT9IsDigits(NSString *digits) {
    if (![digits isKindOfClass:[NSString class]] || digits.length == 0) return NO;
    for (NSUInteger i = 0; i < digits.length; i++) {
        unichar c = [digits characterAtIndex:i];
        if (c < '0' || c > '9') return NO;
    }
    return YES;
}

NSString *CACPhoneAreaForNumber(NSString *number); // ★ v0.9.144 导出给 CACCallArea 模块复用（定义见下）

/// ★ v0.9.199：没有内置名称的号码，按号段给一个中性标签（只描述号段属性，不猜具体企业）。
static NSString *CACT9NumberTag(NSString *digits) {
    if (digits.length < 5) return nil;
    if ([digits hasPrefix:@"400"] || [digits hasPrefix:@"800"]) return @"企业热线";
    if ([digits hasPrefix:@"95"] && digits.length == 5)          return @"服务热线";
    if ([digits hasPrefix:@"0"])                                 return @"固话";
    return nil;
}

/// ★ v0.9.198：内置常见服务号码 → 名称。
///   目的：拨 10086 这种号码时，不该被「通讯录里某个人号码恰好包含 10086」抢走。
static NSString *CACT9ServiceName(NSString *digits) {
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            @"10086": @"中国移动", @"1008611": @"移动话费查询", @"10080": @"移动投诉",
            @"10010": @"中国联通", @"10019": @"联通查询", @"10015": @"联通投诉",
            @"10000": @"中国电信", @"10001": @"电信百事通", @"10005": @"电信投诉",
            @"12306": @"铁路客服", @"95306": @"铁路货运",
            @"95588": @"工商银行", @"95533": @"建设银行", @"95555": @"招商银行",
            @"95566": @"中国银行", @"95559": @"交通银行", @"95599": @"农业银行",
            @"95561": @"兴业银行", @"95568": @"民生银行", @"95508": @"广发银行",
            @"95528": @"浦发银行", @"95558": @"中信银行", @"95577": @"华夏银行",
            @"95595": @"光大银行", @"95580": @"邮储银行", @"95516": @"中国银联",
            @"95511": @"平安保险", @"95518": @"人保财险", @"95519": @"中国人寿",
            @"11185": @"中国邮政", @"95598": @"国家电网", @"12345": @"市民热线",
            @"12315": @"消费者投诉", @"12321": @"垃圾信息举报", @"96110": @"反诈专线",
            @"12110": @"短信报警", @"12308": @"外交部领保", @"12328": @"交通服务",
            @"110": @"报警", @"119": @"火警", @"120": @"急救", @"122": @"交通事故",
            @"114": @"号码查询", @"112": @"紧急呼叫",
        };
    });
    return map[digits];
}

/// 返回按匹配度排序的候选（联系人 × 号码）。空数组 = 没有命中。
static NSArray<CACT9Hit *> *CACT9Hits(NSString *digits) {
    if (!CACT9IsDigits(digits)) return @[];
    NSArray<CACT9Entry *> *idx = gT9Index;
    if (idx.count == 0) return @[];

    BOOL useFull     = [CACPrefs boolForKey:@"t9MatchFull" def:YES];
    BOOL useContains = [CACPrefs boolForKey:@"t9MatchContains" def:YES];
    BOOL useNumber   = [CACPrefs boolForKey:@"t9MatchNumber" def:YES];
    NSInteger maxCnt = [CACPrefs intForKey:@"t9MaxCands" def:20];
    if (maxCnt < 1) maxCnt = 1;
    if (maxCnt > 200) maxCnt = 200;

    NSArray<NSString *> *exceptions = CACT9Exceptions();
    NSArray<NSString *> *prio       = CACT9PriorityNumbers();

    NSMutableArray<NSArray *> *scored = [NSMutableArray array];   // @[ @(score), entry ]

    for (CACT9Entry *e in idx) {
        NSInteger score = 0;

        if ([e.t9Initials isEqualToString:digits])      score = 100;
        else if ([e.t9Initials hasPrefix:digits])       score = 90 - (NSInteger)(e.t9Initials.length - digits.length);
        else if (useFull && [e.t9Full isEqualToString:digits])   score = 80;
        else if (useFull && [e.t9Full hasPrefix:digits])         score = 70 - (NSInteger)(e.t9Full.length - digits.length);
        // 「包含」只在输入够长时才算，否则 2~3 位数字会把半个通讯录都拉进来
        else if (useContains && digits.length >= 3 && e.t9Initials.length &&
                 [e.t9Initials containsString:digits])           score = 50;
        else if (useContains && useFull && digits.length >= 4 && e.t9Full.length &&
                 [e.t9Full containsString:digits])               score = 40;

        // ★ v0.9.116：安卓拨号盘的做法 —— 输入的这串数字**同时**当号码参与匹配。
        //   输 138 就先出 138xxxx 那些号，跟 T9 结果排在同一个列表里，
        //   而不是「有字母就只按姓名搜、号码完全搜不到」。
        //   优先级压在姓名匹配之后（60），姓名命中仍然排在前面。
        // ★ v0.9.121：门槛从 3 位降到 2 位 —— 输「13」「138」都能先列出对应号码的人
        if (score <= 0 && useNumber && digits.length >= 2) {
            for (CACT9Phone *p in e.phones) {
                if ([p.number isEqualToString:digits])          { score = 66; break; }
                if ([p.number hasSuffix:digits])                { score = 62; break; }
                if ([p.number rangeOfString:digits].location != NSNotFound) { score = 58; break; }
            }
        }

        if (score <= 0) continue;

        // ★ v0.9.120：完整命中「优先显示号码」时直接顶到最前（110 / 120 / 95555…）
        if (prio.count) {
            for (CACT9Phone *p in e.phones) {
                if ([p.number isEqualToString:digits] && [prio containsObject:digits]) {
                    score = MAX(score, 110);
                    break;
                }
            }
        }

        [scored addObject:@[ @(score), e ]];
    }
    // ★ v0.9.199：没有任何联系人命中时，号码本身也要能作为候选出现
    //   （400 企业热线、未存过的外地号码都走这条路，否则列表是空的）
    if (scored.count == 0) {
        if (digits.length >= 4) {
            CACT9Hit *h = [CACT9Hit new];
            NSString *svc = CACT9ServiceName(digits);
            if (svc.length) {
                h.name = [NSString stringWithFormat:@"%@ %@", digits, svc];
            } else {
                h.name = digits;
                NSString *tag = CACT9NumberTag(digits);
                if (tag.length) h.name = [NSString stringWithFormat:@"%@ %@", digits, tag];
            }
            h.number = digits;
            h.service = YES;
            h.score = 999;
            return @[ h ];
        }
        return @[];
    }

    [scored sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSInteger sa = [a[0] integerValue], sb = [b[0] integerValue];
        if (sa != sb) return (sa > sb) ? NSOrderedAscending : NSOrderedDescending;
        return [((CACT9Entry *)a[1]).name compare:((CACT9Entry *)b[1]).name];
    }];

    NSMutableArray<CACT9Hit *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSArray *pair in scored) {
        CACT9Entry *e = pair[1];
        for (CACT9Phone *p in e.phones) {
            BOOL excluded = NO;
            for (NSString *ex in exceptions) {
                if ([p.number hasSuffix:ex]) { excluded = YES; break; }
            }
            if (excluded) continue;

            NSString *key = [e.name stringByAppendingFormat:@"|%@", p.number];
            if ([seen containsObject:key]) continue;
            [seen addObject:key];

            CACT9Hit *h = [CACT9Hit new];
            h.name   = e.name;
            h.number = p.number;
            h.label  = p.label;
            h.area   = CACPhoneAreaForNumber(p.number);   // ★ v0.9.136 归属地
            h.score  = [pair[0] integerValue];
            [out addObject:h];
            if ((NSInteger)out.count >= maxCnt) return out;
        }
    }

    // ★ v0.9.199 修正排序规则（0.9.198 的「号码永远置顶」把姓名匹配挤下去了，输全拼只见数字）：
    //   ① 服务号（10086/10010/…）：号码行置顶，并剔掉「号码只是包含这串数字」的弱匹配联系人
    //      —— 这正是拨 10086 却打给通讯录好友的原因（58 分那条）；
    //   ② 姓名命中（全拼/首字母/包含，score ≥ 70）：联系人优先，**不插号码行**；
    //   ③ 只有号码匹配、没人名：号码行置顶，避免按后缀误拨到别人；
    //   ④ 通讯录里正好有这个号（完全相等）：显示人名即可，拨打对象是同一个号。
    NSString *svcName = CACT9ServiceName(digits);
    if (svcName.length) {
        NSMutableArray<CACT9Hit *> *keep = [NSMutableArray array];
        for (CACT9Hit *h in out) {
            BOOL weakNumber = (h.score < 70) &&
                              !([CACT9NumberDigits(h.number) isEqualToString:digits]);
            if (!weakNumber) [keep addObject:h];
        }
        CACT9Hit *sh = [CACT9Hit new];
        sh.name    = [NSString stringWithFormat:@"%@ %@", digits, svcName];
        sh.number  = digits;
        sh.service = YES;
        sh.score   = 999;
        [keep insertObject:sh atIndex:0];
        while ((NSInteger)keep.count > maxCnt) [keep removeLastObject];
        return keep;
    }

    BOOL nameHit = NO, exact = NO;
    for (CACT9Hit *h in out) {
        if (h.score >= 70) nameHit = YES;
        if ([CACT9NumberDigits(h.number) isEqualToString:digits]) exact = YES;
    }
    if (digits.length >= 4 && !nameHit && !exact) {
        CACT9Hit *sh = [CACT9Hit new];
        NSString *tag = CACT9NumberTag(digits);
        sh.name    = tag.length ? [NSString stringWithFormat:@"%@ %@", digits, tag] : digits;
        sh.number  = digits;
        sh.service = YES;
        sh.score   = 999;
        [out insertObject:sh atIndex:0];
        if ((NSInteger)out.count > maxCnt) [out removeLastObject];
    }
    return out;
}

#pragma mark - 号码归属地（内置号段库）

/// 内置 `phone.dat`（xluohome/phonedata 公开格式，51 万条号段）：
///   [0..3] 版本     [4..7] 索引区起点（uint32 小端）
///   索引每条 9 字节：前 7 位前缀(uint32 小端) + 记录偏移(uint32 小端) + 运营商码(1)
///   记录内容："省|市|邮编|区号\0"
/// 安装位置：/usr/share/callassist/phone.dat（rootless 下自动落在 /var/jb 里）
static NSData *gCACPhoneDB = nil;
static BOOL gCACPhoneDBTried = NO;

static NSData *CACPhoneDB(void) {
    if (gCACPhoneDBTried) return gCACPhoneDB;
    gCACPhoneDBTried = YES;
    NSArray<NSString *> *paths = @[
        @"/var/jb/usr/share/callassist/phone.dat",
        @"/usr/share/callassist/phone.dat",
    ];
    for (NSString *p in paths) {
        NSError *err = nil;
        NSData *d = [NSData dataWithContentsOfFile:p
                                           options:NSDataReadingMappedIfSafe
                                             error:&err];
        T9Log("[area] open %s -> %lu bytes%s%s", p.UTF8String,
              (unsigned long)d.length,
              err ? " err=" : "",
              err ? err.localizedDescription.UTF8String : "");
        if (d.length > 4096) { gCACPhoneDB = d; break; }
    }
    if (!gCACPhoneDB) T9Log("[area] phone.dat NOT loadable -> 归属地全部为空");
    return gCACPhoneDB;
}

static uint32_t CACPU32(const uint8_t *b) {
    return (uint32_t)b[0] | ((uint32_t)b[1] << 8)
         | ((uint32_t)b[2] << 16) | ((uint32_t)b[3] << 24);
}

static NSString *CACCarrierName(uint8_t t) {
    switch (t) {
        case 1: return @"移动";
        case 2: return @"联通";
        case 3: return @"电信";
        case 4: return @"电信虚拟";
        case 5: return @"联通虚拟";
        case 6: return @"移动虚拟";
        case 7: return @"广电";
        case 8: return @"广电虚拟";
        default: return nil;
    }
}

/// 号码 → "江苏 南京 移动"；查不到返回 nil（绝不瞎猜）。
NSString *CACPhoneAreaForNumber(NSString *number) {
    NSString *digits = CACT9CleanDigits(number ?: @"");
    if (digits.length < 7) return nil;
    static int areaLog = 0;

    NSData *d = CACPhoneDB();
    if (!d) return nil;
    const uint8_t *b = (const uint8_t *)d.bytes;
    NSUInteger n = d.length;
    if (n < 16) return nil;

    uint32_t first = CACPU32(b + 4);
    if (first < 8 || (NSUInteger)first + 9 > n) return nil;

    int64_t v = 0;
    for (NSUInteger i = 0; i < 7; i++) {
        unichar c = [digits characterAtIndex:i];
        if (c < '0' || c > '9') return nil;
        v = v * 10 + (int64_t)(c - '0');
    }
    int32_t target = (int32_t)v;

    int32_t lo = 0;
    int32_t hi = (int32_t)((n - first) / 9) - 1;
    while (lo <= hi) {
        int32_t mid = lo + (hi - lo) / 2;
        NSUInteger off = first + (NSUInteger)mid * 9;
        int32_t cur = (int32_t)CACPU32(b + off);
        if (cur > target) { hi = mid - 1; continue; }
        if (cur < target) { lo = mid + 1; continue; }

        uint32_t ro = CACPU32(b + off + 4);
        uint8_t  ct = b[off + 8];
        if ((NSUInteger)ro >= n) return nil;

        NSUInteger e = ro;
        while (e < n && b[e] != 0) e++;
        NSString *rec = [[NSString alloc] initWithBytes:(b + ro)
                                                length:(e - ro)
                                              encoding:NSUTF8StringEncoding];
        if (rec.length == 0) return nil;
        NSArray<NSString *> *parts = [rec componentsSeparatedByString:@"|"];
        if (parts.count < 2) return nil;

        NSString *prov = parts[0];
        NSString *city = parts[1];
        NSString *isp  = CACCarrierName(ct);
        NSString *loc  = ([prov isEqualToString:city] || city.length == 0)
                       ? prov : [NSString stringWithFormat:@"%@%@", prov, city];
        NSString *out = (isp.length == 0) ? loc
                                         : [NSString stringWithFormat:@"%@ %@", loc, isp];
        if (areaLog++ < 30) T9Log("[area] %s -> %s", digits.UTF8String, out.UTF8String);
        return out;
    }
    if (areaLog++ < 30) T9Log("[area] %s -> (miss)", digits.UTF8String);
    return nil;
}

#pragma mark - 界面：候选条 + 候选列表

/// ★ v0.9.120：优先吃设置里的 `#RRGGBB`，没填才回落到旧的分段配色。
static UIColor *CACT9HexColor(NSString *hex) {
    if (![hex isKindOfClass:[NSString class]]) return nil;
    NSString *s = [hex stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (s.length != 6) return nil;
    unsigned int v = 0;
    NSScanner *sc = [NSScanner scannerWithString:s];
    if (![sc scanHexInt:&v]) return nil;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0
                           alpha:1.0];
}

static UIColor *CACT9HighlightColor(void) {
    UIColor *c = CACT9HexColor([CACPrefs stringForKey:@"t9HighlightColorHex" def:@""]);
    if (c) return c;
    switch ([CACPrefs intForKey:@"t9HighlightColor" def:0]) {
        case 1:  return [UIColor systemGreenColor];
        case 2:  return [UIColor systemOrangeColor];
        case 3:  return [UIColor systemRedColor];
        case 4:  return [UIColor systemPurpleColor];
        default: return [UIColor systemBlueColor];
    }
}

/// ★ v0.9.137：候选条改回「一条 + 点击下拉」。
///
/// v0.9.136 把前 3 名摊成横排卡片，占掉 66pt、把键盘往下压的空间也吃掉了；
/// 而绝大多数时候用户要的就是第一个人。现在：
///   · 条上只显示**最接近的那一个**：姓名 / 号码 / 归属地，高度 52pt；
///   · 点整条 → 从条下方拉出完整列表（可滚动、每行带归属地），点一行填入号码；
///   · 不点也能拨：绿色拨号键打的就是条上这个人（见 CACT9DialProvider）。
@interface CACT9Bar : UIView
@property (nonatomic, copy) NSArray<CACT9Hit *> *hits;
@property (nonatomic, assign) NSInteger selected;
@property (nonatomic, assign) BOOL showNumber;
@property (nonatomic, copy) void (^onPick)(NSInteger idx);
@property (nonatomic, copy) void (^onExpand)(void);
- (void)configureWithHits:(NSArray<CACT9Hit *> *)hits
                 selected:(NSInteger)sel
               showNumber:(BOOL)showNumber;
- (void)applySelection;
@end

@implementation CACT9Bar {
    UIVisualEffectView *_bg;
    UILabel *_nameLabel;
    UILabel *_numberLabel;
    UILabel *_areaLabel;
    UILabel *_countLabel;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.layer.cornerRadius = 13.0;
    self.layer.masksToBounds = YES;
    self.backgroundColor = [UIColor clearColor];

    _bg = [[UIVisualEffectView alloc]
           initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
    _bg.frame = self.bounds;
    _bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _bg.userInteractionEnabled = NO;
    [self addSubview:_bg];

    _nameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _nameLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
    _nameLabel.textColor = [UIColor labelColor];
    _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_nameLabel];

    _numberLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _numberLabel.font = [UIFont monospacedDigitSystemFontOfSize:12.0 weight:UIFontWeightRegular];
    _numberLabel.textColor = [UIColor secondaryLabelColor];
    _numberLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_numberLabel];

    _areaLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _areaLabel.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightRegular];
    _areaLabel.textColor = [UIColor tertiaryLabelColor];
    _areaLabel.textAlignment = NSTextAlignmentRight;
    _areaLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_areaLabel];

    _countLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _countLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium];
    _countLabel.textColor = [UIColor tertiaryLabelColor];
    _countLabel.textAlignment = NSTextAlignmentRight;
    [self addSubview:_countLabel];

    // 点整条 = 下拉完整列表（不再需要「先选中再拨」两步）
    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacTapped:)];
    [self addGestureRecognizer:tap];
    self.userInteractionEnabled = YES;
    return self;
}

- (void)cacTapped:(id)s {
    if (self.onExpand) self.onExpand();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _bg.frame = self.bounds;

    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    CGFloat rightW = 84.0;
    CGFloat textW = MAX(80.0, w - rightW - 24.0);

    // 两行主信息（姓名 / 号码），右上是归属地、右下是「N 个 ›」
    _nameLabel.frame   = CGRectMake(14.0, 5.0,  textW, 21.0);
    _numberLabel.frame = CGRectMake(14.0, 27.0, textW, 17.0);
    _areaLabel.frame   = CGRectMake(w - rightW - 8.0, 7.0, rightW, 15.0);
    _countLabel.frame  = CGRectMake(w - rightW - 8.0, 27.0, rightW, 16.0);

    if (h < 44.0) {   // 空间不够时只留一行
        _nameLabel.frame   = CGRectMake(14.0, 0.0, textW, h);
        _numberLabel.frame = CGRectZero;
        _areaLabel.frame   = CGRectMake(w - rightW - 8.0, 0.0, rightW, h);
        _countLabel.frame  = CGRectZero;
    }
}

- (void)applySelection {
    BOOL on = (self.selected == 0);
    UIColor *tint = CACT9HighlightColor();
    self.layer.borderWidth = on ? 1.2 : 0.0;
    self.layer.borderColor = on ? [tint colorWithAlphaComponent:0.75].CGColor : [UIColor clearColor].CGColor;
    _nameLabel.textColor = on ? tint : [UIColor labelColor];
}

- (void)configureWithHits:(NSArray<CACT9Hit *> *)hits
                 selected:(NSInteger)sel
               showNumber:(BOOL)showNumber {
    self.hits = [hits copy];
    self.selected = (sel == 0) ? 0 : 0;   // 只有一条，恒为第一个
    self.showNumber = showNumber;

    CACT9Hit *hit = hits.count ? hits[0] : nil;
    NSString *pretty = CACT9PrettyNumber(hit.number ?: @"");
    BOOL hasName = (hit.name.length > 0);

    _nameLabel.text = hasName ? hit.name : pretty;
    _nameLabel.hidden = (_nameLabel.text.length == 0);

    NSString *num = (showNumber && hasName) ? pretty : @"";
    if (hit.service) num = @"";          // ★ v0.9.198：服务号码行第一行已是「10086 中国移动」，不再重复
    if (!hasName) {
        // 没有姓名时号码已经顶在第一行，第二行让给「手机 / 工作」这类标签
        num = (showNumber && hit.label.length) ? hit.label : @"";
    }
    _numberLabel.text = num;
    _numberLabel.hidden = (num.length == 0);

    _areaLabel.text = hit.area ?: @"";
    _areaLabel.hidden = (_areaLabel.text.length == 0);

    if (hits.count > 1) {
        _countLabel.text = [NSString stringWithFormat:@"%lu 个 ›", (unsigned long)hits.count];
    } else {
        _countLabel.text = @"›";
    }
    _countLabel.hidden = (hits.count == 0);

    [self applySelection];
    [self setNeedsLayout];
}

@end

/// 候选列表：覆盖数字键盘，可滚动、可点选
@interface CACT9Panel : UIView <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, copy) NSArray<CACT9Hit *> *hits;
@property (nonatomic, assign) BOOL showNumber;
@property (nonatomic, copy) void (^onPick)(CACT9Hit *hit);
@property (nonatomic, copy) void (^onClose)(void);
@end

@implementation CACT9Panel {
    UIVisualEffectView *_bg;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.layer.cornerRadius = 18.0;
    self.layer.masksToBounds = YES;
    self.backgroundColor = [UIColor clearColor];

    _bg = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterial]];
    _bg.frame = self.bounds;
    _bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _bg.userInteractionEnabled = NO;
    [self addSubview:_bg];

    _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    _titleLabel.textColor = [UIColor secondaryLabelColor];
    [self addSubview:_titleLabel];

    _closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_closeButton setTitle:@"收起" forState:UIControlStateNormal];
    _closeButton.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
    [_closeButton addTarget:self action:@selector(cacCloseTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_closeButton];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.backgroundColor = [UIColor clearColor];
    _table.separatorColor = [UIColor separatorColor];
    _table.rowHeight = 58.0;
    _table.dataSource = self;
    _table.delegate = self;
    _table.keyboardDismissMode = UIScrollViewKeyboardDismissModeNone;
    if (@available(iOS 15.0, *)) _table.sectionHeaderTopPadding = 0.0;
    [self addSubview:_table];

    return self;
}

- (void)cacCloseTapped:(id)s {
    if (self.onClose) self.onClose();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds);
    _titleLabel.frame = CGRectMake(16.0, 0.0, w - 100.0, 42.0);
    _closeButton.frame = CGRectMake(w - 76.0, 0.0, 60.0, 42.0);
    _table.frame = CGRectMake(0.0, 42.0, w, CGRectGetHeight(self.bounds) - 42.0);
}

- (void)setHits:(NSArray<CACT9Hit *> *)hits {
    _hits = [hits copy];
    self.titleLabel.text = [NSString stringWithFormat:@"%lu 个匹配", (unsigned long)hits.count];
    [self.table reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.hits.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString * const kID = @"cacT9Cell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:kID];
        cell.backgroundColor = [UIColor clearColor];
        cell.textLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold];
        cell.textLabel.textColor = [UIColor labelColor];
        cell.detailTextLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightRegular];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)self.hits.count) return cell;

    CACT9Hit *h = self.hits[(NSUInteger)indexPath.row];
    cell.textLabel.text = h.name ?: @"";
    cell.textLabel.textColor = CACT9HighlightColor();
    if (self.showNumber && h.number.length && !h.service) {
        NSMutableArray *parts = [NSMutableArray array];
        [parts addObject:CACT9PrettyNumber(h.number)];
        if (h.label.length) [parts addObject:h.label];
        if (h.area.length)  [parts addObject:h.area];   // ★ v0.9.137：每行都带归属地
        cell.detailTextLabel.text = [parts componentsJoinedByString:@"  ·  "];
    } else {
        cell.detailTextLabel.text = h.label ?: @"";
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)self.hits.count) return;
    CACT9Hit *h = self.hits[(NSUInteger)indexPath.row];
    if (self.onPick) self.onPick(h);
}

@end

#pragma mark - 双卡（v0.9.116）

/// 读当前设备的在网 SIM 卡。
///
/// 用公开的 `CTTelephonyNetworkInfo.serviceSubscriberCellularProviders`：
/// iOS 12 起它的 key 就是 service id，双卡时会返回两条。这个属性在 iOS 16 标了
/// deprecated，但真机上仍然是**唯一不需要 entitlement 就能拿到多卡信息**的入口，
/// 所以照用（编译告警已在 Makefile 里关掉）。拿不到就返回空数组，功能静默不显示。
static NSArray<NSDictionary *> *CACT9SimSlots(void) {
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    @try {
        CTTelephonyNetworkInfo *info = [[CTTelephonyNetworkInfo alloc] init];
        NSDictionary *providers = [info serviceSubscriberCellularProviders];
        if ([providers isKindOfClass:[NSDictionary class]] && providers.count > 0) {
            NSArray *keys = [providers.allKeys sortedArrayUsingSelector:@selector(compare:)];
            for (NSString *k in keys) {
                CTCarrier *c = providers[k];
                NSString *name = nil;
                @try { name = [c carrierName]; } @catch (NSException *e) {}
                if (![name isKindOfClass:[NSString class]] || name.length == 0) name = @"";
                [out addObject:@{ @"id": k ?: @"", @"name": name }];
            }
        }
    } @catch (NSException *e) {}
    return out;
}

/// SIM 卡标签配色：主卡蓝、副卡绿（`t9SimColorful` 关掉时都走灰）
static UIColor *CACT9SimColor(NSInteger idx, BOOL colorful, BOOL selected) {
    if (!colorful) {
        return selected ? [UIColor systemGrayColor] : [UIColor tertiaryLabelColor];
    }
    UIColor *base = (idx == 0) ? [UIColor systemBlueColor] : [UIColor systemGreenColor];
    return selected ? base : [base colorWithAlphaComponent:0.45];
}

/// ★ v0.9.124：系统里的「呼叫卡」列表。
///
/// 真机取证（/var/mobile/Library/Preferences/com.apple.TelephonyUtilities.plist）：
/// `com.apple.coretelephony` 这个 provider 里挂着**两个 senderIdentity**，
/// 它们的 `localizedName` 就是设置里那张卡的标签（「商务」「个人」），
/// `UUID` 分别是 B89D… 与 FAB8…。
/// 所以：名字要取 senderIdentity 的，拨号也必须带上这个 UUID —— 只给 provider
/// 等于「不指定卡」，系统永远用默认卡（卡2 打出去还是卡1 的真正原因）。
static NSArray<NSDictionary *> *gT9Providers = nil;
/// 就算 senderIdentity 拿不到，也先把 coretelephony 这个 provider 抓住 ——
/// `TUDialRequest` 必须有 provider 才能拨号（这是「选了卡还是走卡1」的另一半原因）。
static id gT9TelephonyProvider = nil;

static NSString *CACT9StrProp(id obj, NSString *selName) {
    if (!obj) return nil;
    SEL sel = NSSelectorFromString(selName);
    if (![obj respondsToSelector:sel]) return nil;
    @try {
        id v = ((id (*)(id, SEL))objc_msgSend)(obj, sel);
        if ([v isKindOfClass:[NSString class]]) return v;
        if ([v isKindOfClass:[NSUUID class]]) return [(NSUUID *)v UUIDString];
        if ([v respondsToSelector:@selector(stringValue)]) {
            id sv = ((id (*)(id, SEL))objc_msgSend)(v, @selector(stringValue));
            if ([sv isKindOfClass:[NSString class]]) return sv;
        }
    } @catch (NSException *e) {}
    return nil;
}

/// ★ v0.9.125：provider API 拿不到时的最后一条路 —— 直接读系统的
/// `/var/mobile/Library/Preferences/com.apple.TelephonyUtilities.plist`。
///
/// 真机取证：`registeredProviders` 里有 4 段二进制，其中含 `com.apple.coretelephony`
/// 的那一段就是电话 provider，里面每个 senderIdentity 的样子是：
///   `00000000-...-00000000000N` + 号码 + `"cn"` + 「个人」 + 「个人」 + accountUUID + 运营商
/// 所以「UUID 后面第一段中文」就是设置里那张卡的名字（商务 / 个人）。
/// 这段代码只在 provider API 全失败时才会跑到。
/// ── protobuf 小工具 ──
///
/// 真机取证（`com.apple.TelephonyUtilities.plist` 的 `registeredProviders`）：
/// 每一段都是 **protobuf**（不是 NSKeyedArchiver），结构是
///   顶层：1 = provider 标识串，16 = senderIdentity 子消息
///   子消息：1 = senderIdentity UUID，3 = 卡名，5 = accountUUID，6 = 运营商
/// 关键点：卡名「商务」的 accountUUID 是 B89D941F…，「个人」是 FAB82FB4…，
/// 而 UUID 字段是 `00000000-0000-0000-0000-00000000000N` 这种占位值。
/// 老版本用正则抓第一个像 UUID 的串，抓到的正是占位值 —— 拿它去拨号，
/// 系统当然不认，于是「卡2 拨号」实际还是走卡1。
static BOOL CACPbVarint(const uint8_t *b, NSUInteger n, NSUInteger *i, uint64_t *out) {
    uint64_t v = 0;
    NSUInteger shift = 0;
    while (*i < n && shift < 64) {
        uint8_t c = b[(*i)++];
        v |= ((uint64_t)(c & 0x7F)) << shift;
        if ((c & 0x80) == 0) { if (out) *out = v; return YES; }
        shift += 7;
    }
    return NO;
}

static NSString *CACPbString(const uint8_t *b, NSUInteger len) {
    if (!b || len == 0) return nil;
    return [[NSString alloc] initWithBytes:b length:len encoding:NSUTF8StringEncoding];
}

/// provider API 拿不到卡时，直接解析系统 plist 里的 protobuf。
static NSArray<NSDictionary *> *CACT9ProvidersFromPlist(void) {
    static NSArray<NSDictionary *> *cached = nil;
    if (cached.count) return cached;

    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    @try {
        NSString *path = @"/var/mobile/Library/Preferences/com.apple.TelephonyUtilities.plist";
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:path];
        if (![d isKindOfClass:[NSDictionary class]]) return out;
        NSArray *rp = d[@"registeredProviders"];
        if (![rp isKindOfClass:[NSArray class]]) return out;

        for (id blob in rp) {
            if (![blob isKindOfClass:[NSData class]]) continue;

            const uint8_t *p = (const uint8_t *)[(NSData *)blob bytes];
            NSUInteger n = [(NSData *)blob length];
            NSUInteger i = 0;
            BOOL isTel = NO;
            NSMutableArray<NSDictionary *> *tmp = [NSMutableArray array];

            while (i < n) {
                uint64_t key = 0;
                if (!CACPbVarint(p, n, &i, &key)) break;
                uint32_t field = (uint32_t)(key >> 3);
                uint32_t wt    = (uint32_t)(key & 7);

                if (wt == 0) {                       // varint，跳过
                    uint64_t v = 0;
                    if (!CACPbVarint(p, n, &i, &v)) break;
                    continue;
                }
                if (wt == 5) { i += 4; continue; }   // fixed32
                if (wt == 1) { i += 8; continue; }   // fixed64
                if (wt != 2) break;

                uint64_t len64 = 0;
                if (!CACPbVarint(p, n, &i, &len64)) break;
                NSUInteger len = (NSUInteger)len64;
                if (i + len > n) break;

                if (field == 1) {
                    NSString *s0 = CACPbString(p + i, len);
                    if ([s0 isEqualToString:@"com.apple.coretelephony"]) isTel = YES;
                } else if (field == 16) {
                    const uint8_t *q = p + i;
                    NSUInteger qn = len, qi = 0;
                    NSString *uuid = nil, *name = nil, *acct = nil, *carrier = nil, *num = nil;

                    while (qi < qn) {
                        uint64_t k2 = 0;
                        if (!CACPbVarint(q, qn, &qi, &k2)) break;
                        uint32_t f2 = (uint32_t)(k2 >> 3);
                        uint32_t w2 = (uint32_t)(k2 & 7);
                        if (w2 == 0) {
                            uint64_t v2 = 0;
                            if (!CACPbVarint(q, qn, &qi, &v2)) break;
                            continue;
                        }
                        if (w2 == 5) { qi += 4; continue; }
                        if (w2 == 1) { qi += 8; continue; }
                        if (w2 != 2) break;

                        uint64_t l2 = 0;
                        if (!CACPbVarint(q, qn, &qi, &l2)) break;
                        NSUInteger ln2 = (NSUInteger)l2;
                        if (qi + ln2 > qn) break;

                        NSString *s2 = CACPbString(q + qi, ln2);
                        if (f2 == 1)      uuid = s2;
                        else if (f2 == 3) name = s2;
                        else if (f2 == 5) acct = s2;
                        else if (f2 == 6) carrier = s2;
                        else if (f2 == 2) {
                            // 号码子消息：字段 2 = 号码串
                            const uint8_t *r = q + qi;
                            NSUInteger rn = ln2, ri = 0;
                            while (ri < rn) {
                                uint64_t k3 = 0;
                                if (!CACPbVarint(r, rn, &ri, &k3)) break;
                                uint32_t f3 = (uint32_t)(k3 >> 3);
                                uint32_t w3 = (uint32_t)(k3 & 7);
                                if (w3 == 0) {
                                    uint64_t v3 = 0;
                                    if (!CACPbVarint(r, rn, &ri, &v3)) break;
                                    continue;
                                }
                                if (w3 == 5) { ri += 4; continue; }
                                if (w3 == 1) { ri += 8; continue; }
                                if (w3 != 2) break;
                                uint64_t l3 = 0;
                                if (!CACPbVarint(r, rn, &ri, &l3)) break;
                                NSUInteger ln3 = (NSUInteger)l3;
                                if (ri + ln3 > rn) break;
                                if (f3 == 2) num = CACPbString(r + ri, ln3);
                                ri += ln3;
                            }
                        }
                        qi += ln2;
                    }

                    if (uuid.length || acct.length) {
                        [tmp addObject:@{ @"name": name ?: @"", @"id": uuid ?: @"",
                                          @"acct": acct ?: @"", @"carrier": carrier ?: @"",
                                          @"num": num ?: @"" }];
                    }
                }
                i += len;
            }

            if (isTel) [out addObjectsFromArray:tmp];
        }

        [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [a[@"id"] compare:b[@"id"]];
        }];
    } @catch (NSException *e) {
        T9Log("[sim] plist fallback threw %s", e.reason.UTF8String ?: "?");
    }

    if (out.count) cached = [out copy];
    if (out.count) {
        T9Log("[sim] plist fallback -> %lu identities", (unsigned long)out.count);
        for (NSDictionary *e in out) {
            T9Log("[sim]   plist card %s uuid=%s account=%s carrier=%s",
                  [e[@"name"] UTF8String] ?: "?", [e[@"id"] UTF8String] ?: "?",
                  [e[@"acct"] UTF8String] ?: "?", [e[@"carrier"] UTF8String] ?: "?");
        }
    }
    return out;
}

static NSArray<NSDictionary *> *CACT9CallProviders(void) {
    if (gT9Providers.count) return gT9Providers;

    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    @try {
        Class pmc = NSClassFromString(@"TUCallProviderManager");
        id pm = nil;
        if (pmc) {
            SEL sh = NSSelectorFromString(@"sharedInstance");
            if ([pmc respondsToSelector:sh]) pm = ((id (*)(id, SEL))objc_msgSend)(pmc, sh);
            if (!pm) pm = [[pmc alloc] init];
        }

        // ★ v0.9.127：只认**电话** provider。
        //   以前把 FaceTime / 微信也收进来，结果同一张卡出现两三次（日志里 3 个条目），
        //   点第 2 颗按钮时拿到的还是同一个 senderIdentity。
        NSMutableArray *telProvs = [NSMutableArray array];
        if (pm) {
            id list = nil;
            for (NSString *sn in @[ @"telephonyProviders", @"providers" ]) {
                SEL sel = NSSelectorFromString(sn);
                if (![pm respondsToSelector:sel]) continue;
                id a = ((id (*)(id, SEL))objc_msgSend)(pm, sel);
                if ([a isKindOfClass:[NSArray class]] && [a count] > 0 && !list) list = a;
            }
            for (id one in list) {
                NSString *pid = CACT9StrProp(one, @"identifier") ?: @"";
                BOOL tel = [pid isEqualToString:@"com.apple.coretelephony"];
                SEL itp = NSSelectorFromString(@"isTelephonyProvider");
                if (!tel && [one respondsToSelector:itp]) tel = ((BOOL (*)(id, SEL))objc_msgSend)(one, itp);
                if (!tel) continue;
                [telProvs addObject:one];
            }
            if (telProvs.count == 0) {
                SEL tps = NSSelectorFromString(@"telephonyProvider");
                if ([pm respondsToSelector:tps]) {
                    id one = ((id (*)(id, SEL))objc_msgSend)(pm, tps);
                    if (one) [telProvs addObject:one];
                }
            }
            if (telProvs.count == 0) {
                SEL pw = NSSelectorFromString(@"providerWithIdentifier:");
                if ([pm respondsToSelector:pw]) {
                    id one = ((id (*)(id, SEL, id))objc_msgSend)(pm, pw, @"com.apple.coretelephony");
                    if (one) [telProvs addObject:one];
                }
            }
        }

        for (id one in telProvs) {
            if (!gT9TelephonyProvider) gT9TelephonyProvider = one;

            id rawSids = nil;
            SEL ssid = NSSelectorFromString(@"senderIdentities");
            if ([one respondsToSelector:ssid]) rawSids = ((id (*)(id, SEL))objc_msgSend)(one, ssid);

            NSArray *sids = nil;
            if ([rawSids isKindOfClass:[NSArray class]]) {
                sids = rawSids;
            } else if ([rawSids respondsToSelector:@selector(allObjects)]) {
                // 真机上是 `__NSOrderedSetSetProxy`，走 allObjects
                sids = [rawSids allObjects];
            } else if ([rawSids respondsToSelector:@selector(count)]) {
                NSMutableArray *tmp = [NSMutableArray array];
                NSUInteger c = [rawSids count];
                for (NSUInteger k = 0; k < c; k++) {
                    @try { [tmp addObject:[rawSids objectAtIndex:k]]; } @catch (NSException *e) { break; }
                }
                sids = tmp;
            }

            NSString *pid = CACT9StrProp(one, @"identifier") ?: @"?";
            T9Log("[sim] provider id=%s sids=%lu", pid.UTF8String ?: "?", (unsigned long)sids.count);

            for (id sid in sids) {
                NSString *name = CACT9StrProp(sid, @"localizedName") ?: @"";
                // ★ 真机：UUID 是 00000000-…-000N 的占位值，accountUUID 才是 B89D/FAB8 这种真 UUID。
                //   拨号两个都要（system 用 accountUUID 定位卡，用 UUID 定位 identity）。
                NSString *uuid = CACT9StrProp(sid, @"UUID") ?: @"";
                NSString *acct = CACT9StrProp(sid, @"accountUUID") ?: @"";
                if (uuid.length == 0 && acct.length == 0) continue;

                BOOL dup = NO;
                for (NSDictionary *e in out) {
                    if (uuid.length && [e[@"id"] isEqualToString:uuid]) { dup = YES; break; }
                    if (uuid.length == 0 && acct.length && [e[@"acct"] isEqualToString:acct]) { dup = YES; break; }
                }
                if (dup) continue;

                T9Log("[sim]   senderIdentity name=%s uuid=%s account=%s",
                      name.UTF8String ?: "?", uuid.UTF8String ?: "?", acct.UTF8String ?: "");
                [out addObject:@{ @"p": one, @"sid": sid, @"name": name,
                                  @"id": uuid, @"acct": acct }];
            }
        }

        // 占位 UUID 末尾是 1 / 2，按它排就是「卡1 在前」的顺序
        [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [a[@"id"] compare:b[@"id"]];
        }];

        if (out.count == 0 && pm) {
            unsigned int mc = 0;
            Method *ms = class_copyMethodList([pm class], &mc);
            NSMutableString *names = [NSMutableString string];
            for (unsigned int k = 0; k < mc && k < 36; k++) {
                [names appendFormat:@"%s ", sel_getName(method_getName(ms[k]))];
            }
            if (ms) free(ms);
            T9Log("[sim] pm methods: %s", names.UTF8String ?: "?");
        }
    } @catch (NSException *e) {
        T9Log("[sim] providers threw %s", e.reason.UTF8String ?: "?");
    }

    // ★ 空结果**不缓存**：provider 可能在拨号盘刚起来时还没注册好
    if (out.count == 0) {
        out = [CACT9ProvidersFromPlist() mutableCopy];
    }
    if (out.count) gT9Providers = [out copy];

    Class reqc = NSClassFromString(@"TUDialRequest");
    if (reqc) {
        T9Log("[sim] TUDialRequest uuid=%d acct=%d",
              [reqc instancesRespondToSelector:NSSelectorFromString(@"setLocalSenderIdentityUUID:")],
              [reqc instancesRespondToSelector:NSSelectorFromString(@"setLocalSenderIdentityAccountUUID:")]);
    }
    return gT9Providers;
}

/// ★ v0.9.118：键盘最下方左右两颗「卡1拨号 / 卡2拨号」。
///
/// v0.9.116 那版是「主卡 / 副卡」两个小胶囊，摆在 LCD 和键盘之间那点空隙里。
/// 用户要的是安卓双卡拨号盘的排布：**轮盘最下面，左边卡1、右边卡2**，
/// 所以这里改成两颗等宽的实色大按钮，压在系统原来那个单卡呼叫按钮的位置。
@interface CACT9SimBar : UIView
@property (nonatomic, copy) void (^onPick)(NSInteger idx);
/// 「卡1」后面跟的字：双卡拨号模式是「拨号」，选卡胶囊模式是空串
@property (nonatomic, copy) NSString *titleSuffix;
- (void)configureWithNames:(NSArray<NSString *> *)names selected:(NSInteger)sel colorful:(BOOL)colorful;
@end

@implementation CACT9SimBar {
    NSMutableArray<UIButton *> *_chips;
    NSArray<NSString *> *_names;
    NSInteger _sel;
    BOOL _colorful;
    NSString *_lastKey;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _chips = [NSMutableArray array];
    self.backgroundColor = [UIColor clearColor];
    return self;
}

- (void)configureWithNames:(NSArray<NSString *> *)names selected:(NSInteger)sel colorful:(BOOL)colorful {
    _names = [names copy];
    _sel = sel;
    _colorful = colorful;

    // ★ v0.9.119：**数量没变就只刷新样式，不重建按钮**。
    //   这个函数在每输入一个数字时都会被调一次，原来每次都 remove + alloc，
    //   真机上表现为按钮闪一下、点击也不跟手。现在稳态下等于零成本。
    if ((NSInteger)_chips.count != (NSInteger)names.count) {
        for (UIButton *b in _chips) [b removeFromSuperview];
        [_chips removeAllObjects];
    }

    for (NSInteger i = (NSInteger)_chips.count; i < (NSInteger)names.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = i;
        b.titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold];
        b.layer.cornerRadius = 14.0;
        b.layer.masksToBounds = YES;
        // 纯文字，不配图标：iOS 15 起 UIButton 默认走 UIButtonConfiguration，
        // imageEdgeInsets / titleEdgeInsets 全部失效（而且会 -Werror 报 deprecated）。
        [b addTarget:self action:@selector(cacChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:b];
        [_chips addObject:b];
    }
    [self cacApplyStyle];
    [self setNeedsLayout];
}

- (void)cacApplyStyle {
    NSString *key = [NSString stringWithFormat:@"%ld|%d|%d|%@|%@", (long)_sel, (int)_colorful,
                     (int)[CACPrefs boolForKey:@"t9Glass" def:NO],
                     [_names componentsJoinedByString:@","], _titleSuffix ?: @""];
    if (_lastKey && [key isEqualToString:_lastKey] && _chips.count == _names.count) return;
    _lastKey = key;

    for (NSInteger i = 0; i < (NSInteger)_chips.count; i++) {
        UIButton *b = _chips[(NSUInteger)i];
        BOOL sel = (i == _sel);
        NSString *name = (i < (NSInteger)_names.count) ? _names[(NSUInteger)i] : @"";
        if (name.length == 0) name = [NSString stringWithFormat:@"卡%ld", (long)(i + 1)];

        [b setTitle:[name stringByAppendingString:(_titleSuffix ?: @"")]
            forState:UIControlStateNormal];

        UIColor *c = CACT9SimColor(i, _colorful, YES);
        // ★ v0.9.148：液态玻璃模式下半透明化，普通模式保持原样
        BOOL glass = [CACPrefs boolForKey:@"t9Glass" def:NO];
        b.backgroundColor = sel ? [c colorWithAlphaComponent:(glass ? 0.94 : 1.0)]
                                : [c colorWithAlphaComponent:(glass ? 0.45 : 0.36)];
        b.layer.borderWidth = sel ? 0.0 : 1.2;
        b.layer.borderColor = [c colorWithAlphaComponent:0.85].CGColor;
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    }
}

- (void)cacChipTapped:(UIButton *)b {
    NSInteger idx = b.tag;
    _sel = idx;
    [self cacApplyStyle];
    if (self.onPick) self.onPick(idx);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    NSInteger n = (NSInteger)_chips.count;
    if (n <= 0) return;

    CGFloat gap = 10.0;
    CGFloat cw = (w - gap * (CGFloat)(n - 1)) / (CGFloat)n;
    for (NSInteger i = 0; i < n; i++) {
        UIButton *b = _chips[(NSUInteger)i];
        b.frame = CGRectMake((CGFloat)i * (cw + gap), 0.0, cw, h);
        // ★ v0.9.142：高度对齐原生绿键后（84pt），固定 14pt 圆角看着是个方块；
        //   改成随高度走的胶囊，观感与原生圆键一致。
        b.layer.cornerRadius = h / 2.0;
    }
}

@end

#pragma mark - 视图定位与显示

static CACT9Bar    *gT9Bar    = nil;
static CACT9Panel  *gT9Panel  = nil;
static CACT9SimBar *gT9SimBar = nil;      // ★ v0.9.116 双卡选卡条
static NSArray<NSDictionary *> *gT9SimSlots = nil;
static BOOL gT9SimChecked = NO;
static BOOL gT9LayingOutSim = NO;        // ★ v0.9.121 键盘 layoutSubviews 重入保护
static __weak UIView *gT9Pad = nil;      // ★ v0.9.122 当前的数字键盘（双卡按钮定位基准）
static __weak UIView *gT9SimHost = nil;  // ★ v0.9.125 双卡条真正挂在哪个视图上（VC.view）
static BOOL gT9ParentHooked = NO;        // ★ v0.9.122 键盘父视图的 layoutSubviews 只 hook 一次
static void (*gT9OrigParentLayout)(id, SEL) = NULL;
static NSInteger gT9SimSel = 0;
static NSInteger gT9PendingSim = -1;      // ★ v0.9.122 刚点了哪张卡（用于系统选卡弹窗）
static NSTimeInterval gT9PendingAt = 0;
static __weak UIView *gT9Host = nil;

static NSArray<CACT9Hit *> *gT9Hits = nil;
static NSArray<CACT9Hit *> *gT9ShownHits = nil;   // ★ v0.9.136 当前条上展示的候选（拨号键用）
static NSInteger gT9SelIndex = 0;                 // ★ v0.9.136 当前高亮的候选序号
static BOOL gT9BarShown = NO;                     // ★ v0.9.136 候选条是否可见
static NSString *gT9LastDigits = nil;      // 上一次的输入（变了才重算候选）
static NSString *gT9PickedNumber = nil;    // 刚点选填入的号码（不再当 T9 查询）
static __weak id gT9LastVC = nil;
static BOOL gT9PanelOpen = NO;
static BOOL gT9MasterCache = YES;   // ★ v0.9.131：总开关实时缓存，由通知带值即时更新

static void CACT9ApplyToLCD(id vc);
static void CACT9HideAll(void);

/// 屏幕上那块数字键盘（TPDialerNumberPad），用来确定「不遮挡」的边界
/// ★ v0.9.121：改成递归找（真机上它可能套在中间容器里，只扫一层会拿不到，
///   拿不到 pad 就不会建双卡按钮 —— 这也是「开关开了没反应」的一个来源）。
static UIView *CACT9FindPadIn(UIView *v, int depth) {
    if (!v || depth > 4) return nil;
    NSString *cn = NSStringFromClass([v class]);
    if ([cn containsString:@"NumberPad"] || [cn containsString:@"Keypad"] || [cn containsString:@"KeyPad"]) {
        return v;
    }
    for (UIView *sub in v.subviews) {
        UIView *r = CACT9FindPadIn(sub, depth + 1);
        if (r) return r;
    }
    return nil;
}

static UIView *CACT9FindPad(UIView *dialerView) {
    if (!dialerView) return nil;
    return CACT9FindPadIn(dialerView, 0);
}

static void CACT9LayoutBar(UIView *host, UIView *lcdView, UIView *pad) {
    if (!gT9Bar || !host) return;
    CGRect lcd = [lcdView convertRect:lcdView.bounds toView:host];
    CGFloat hostW = CGRectGetWidth(host.bounds);
    CGFloat w = MIN(345.0, hostW - 36.0);

    // LCD 底边 171，「添加号码」按钮略微探出到 185，所以再下移 14pt
    CGFloat y = CGRectGetMaxY(lcd) + 10.0;
    CGFloat h = 52.0;   // ★ v0.9.137：一条两行，比 3 卡片矮 14pt，键盘能再往下让

    if (pad) {
        CGRect pr = [pad convertRect:pad.bounds toView:host];
        CGFloat limit = CGRectGetMinY(pr) - 4.0;
        if (y + h > limit) y = limit - h;               // 压不到键盘
        if (y < CGRectGetMaxY(lcd) - h + 8.0) h = MAX(34.0, h - 8.0);
    }
    gT9Bar.frame = CGRectMake((hostW - w) / 2.0, y, w, h);
}

static void CACT9LayoutPanel(UIView *host, UIView *pad) {
    if (!gT9Panel || !host) return;
    CGRect hb = host.bounds;
    // ★ v0.9.137：从候选条下沿展开（下拉的手感），底边贴住键盘底边
    CGFloat top = (gT9Bar && !gT9Bar.hidden) ? (CGRectGetMaxY(gT9Bar.frame) + 6.0)
                                             : hb.size.height * 0.30;
    CGFloat bottom;
    if (pad) {
        bottom = CGRectGetMaxY([pad convertRect:pad.bounds toView:host]);
    } else {
        bottom = hb.size.height * 0.78;
    }
    if (bottom - top < 150.0) {   // 空间不够（键盘没找到）→ 回到覆盖键盘的默认位置
        top = hb.size.height * 0.28;
        bottom = hb.size.height * 0.80;
    }
    gT9Panel.frame = CGRectMake(20.0, top, hb.size.width - 40.0, bottom - top - 4.0);
}

static void CACT9HideAll(void) {
    gT9Bar.hidden  = YES;
    gT9Panel.hidden = YES;
    gT9PanelOpen = NO;
}

/// ★ v0.9.118：刷新键盘底部那两颗「卡1拨号 / 卡2拨号」。
///
/// 只在「设置里开启」且「真的检测到 2 张以上 SIM」时才建视图 ——
/// 单卡机型、或者 CoreTelephony 拿不到列表时，这条永远不出现，
/// 拨号盘保持系统原样（不要出现一条空白的、没用的横条）。
static __weak UIControl *gT9CallControl = nil;   // 系统那颗呼叫按钮（用来代点）
static __weak UIControl *gT9HiddenCall   = nil;  // 被我们藏起来的系统呼叫按钮
static BOOL gT9TreeDumped = NO;

/// 一次性把键盘子树打出来 —— 用来看系统呼叫按钮到底叫什么、在哪一层。
static void CACT9DumpTree(UIView *v, int depth) {
    if (!v || depth > 6) return;
    NSString *cls = NSStringFromClass([v class]);
    NSString *al = nil;
    @try { al = v.accessibilityLabel; } @catch (NSException *e) {}
    T9Log("[tree]%*s%s %.0f,%.0f %.0fx%.0f%s%s", depth * 2, "",
          cls.UTF8String ?: "?",
          v.frame.origin.x, v.frame.origin.y, v.frame.size.width, v.frame.size.height,
          al.length ? " lab=" : "", al.length ? al.UTF8String : "");
    for (UIView *sub in v.subviews) CACT9DumpTree(sub, depth + 1);
}

/// ★ v0.9.122：系统那颗绿色「呼叫」键到底怎么认。
///
/// v0.9.121 用「类名里既有 Dial 又有 Button」去匹配，结果数字键
/// `PHHandsetDialerNumberPadButton` 完全符合 —— 于是真机上：
///   · 被藏起来的是数字「0」键，双卡按钮顶到了 `*0#` 那一行；
///   · 真正的绿色呼叫键（它是键盘的**兄弟视图**，不在键盘里面）压根没被找到。
/// 现在先把数字键明确排除，再看类名 / 无障碍标签，最后用几何位置兜底。
static BOOL CACT9IsNumberPadKey(UIView *v) {
    NSString *low = [[NSStringFromClass([v class]) lowercaseString] copy];
    return [low containsString:@"numberpadbutton"] || [low containsString:@"numberpadkey"];
}

static BOOL CACT9LooksLikeDial(UIView *v) {
    if (!v || CACT9IsNumberPadKey(v)) return NO;
    NSString *low = [NSStringFromClass([v class]) lowercaseString];
    if ([low containsString:@"call"] || [low containsString:@"dial"]) return YES;

    NSString *al = nil;
    @try { al = v.accessibilityLabel; } @catch (NSException *e) {}
    if (al.length) {
        NSString *l = [al lowercaseString];
        if ([al rangeOfString:@"呼叫"].location != NSNotFound) return YES;
        if ([al rangeOfString:@"拨号"].location != NSNotFound) return YES;
        if ([l containsString:@"call"] || [l containsString:@"dial"]) return YES;
    }
    return NO;
}

static void CACT9CollectControls(UIView *v, int depth, NSMutableArray<UIView *> *out) {
    if (!v || depth > 10) return;
    if ([v isKindOfClass:[UIControl class]] && !v.hidden && v.alpha > 0.05) [out addObject:v];
    for (UIView *s in v.subviews) CACT9CollectControls(s, depth + 1, out);
}

/// 在 `host` 里找「键盘正下方那颗圆形呼叫键」。
/// `padRect` 是键盘在 host 坐标里的矩形，用来把搜索区域限制在键盘底边那一带，
/// 否则会抓到顶部 LCD 里的按钮、或者底部 tab bar。
static UIControl *CACT9FindDialControl(UIView *host, CGRect padRect) {
    if (!host) return nil;
    BOOL hasPad = !CGRectIsEmpty(padRect);
    CGFloat padCX = hasPad ? CGRectGetMidX(padRect) : CGRectGetMidX(host.bounds);
    CGFloat padBottom = hasPad ? CGRectGetMaxY(padRect) : CGRectGetMaxY(host.bounds) - 150.0;

    NSMutableArray<UIView *> *cs = [NSMutableArray array];
    CACT9CollectControls(host, 0, cs);

    UIControl *best = nil;
    CGFloat bestScore = -1e9;
    for (UIView *one in cs) {
        CGRect r = [one convertRect:one.bounds toView:host];
        CGFloat w = CGRectGetWidth(r), h = CGRectGetHeight(r);
        if (w < 44.0 || h < 44.0 || w > 120.0 || h > 120.0) continue;    // 呼叫键是个大圆
        CGFloat cx = CGRectGetMidX(r), cy = CGRectGetMidY(r);
        if (fabs(cx - padCX) > 60.0) continue;                           // 必须水平居中
        if (cy < padBottom - 30.0 || cy > padBottom + 130.0) continue;    // 键盘底边那一带

        CGFloat score = 0.0;
        if (CACT9LooksLikeDial(one)) score += 100.0;
        score -= fabs(w - h) * 0.4;                                      // 越接近正方形越像圆键
        score -= fabs(cy - (padBottom + h * 0.5)) * 0.15;                // 越贴近键盘越好
        if (score > bestScore) { bestScore = score; best = (UIControl *)one; }
    }
    if (best) {
        T9Log("[sim] dial control %s %.0fx%.0f looks=%d",
              NSStringFromClass([best class]).UTF8String ?: "?",
              CGRectGetWidth(best.bounds), CGRectGetHeight(best.bounds), CACT9LooksLikeDial(best));
    }
    return best;
}

static BOOL CACT9SwizzleAny(Class cls, NSString *name, IMP newImp, IMP *outOld);
static void CACT9ParentLayoutHook(id self, SEL _cmd);

/// ★ v0.9.136：隐藏拨号盘顶部那两颗系统 SIM 胶囊（TPPillView）。
///
/// 只要底部已经是「商务拨号 / 个人拨号」两颗大按钮，顶部再挂一条「个人 个人」
/// 就是纯重复：既占高度，又让人以为有两个地方要选。这里按类名 + 位置双重判定，
/// 只隐藏「在号码区上方」的那几个，别的地方（最近通话的筛选条）不动。
static void CACHideTopSimPills(UIView *root, UIView *lcd) {
    if (!root || !lcd) return;
    CGRect lcdRect = [lcd convertRect:lcd.bounds toView:root];
    // 真机实测：LCD 自己是 42,0 345x171，顶部那两颗 SIM 胶囊就在 LCD **内部**上半段
    // （y≈60~90），所以判定线取 LCD 高度的 62%，不能取 LCD 顶边。
    CGFloat limitY = CGRectGetMinY(lcdRect) + CGRectGetHeight(lcdRect) * 0.62;

    // ★ 诊断：第一次先把 LCD 上方那一片的视图树打出来（只打一次）
    static BOOL gPillDumped = NO;
    if (!gPillDumped) {
        gPillDumped = YES;
        T9Log("[pill] lcd=%.0f,%.0f %.0fx%.0f limitY=%.0f root=%s",
              lcdRect.origin.x, lcdRect.origin.y,
              CGRectGetWidth(lcdRect), CGRectGetHeight(lcdRect), limitY,
              NSStringFromClass([root class]).UTF8String ?: "?");
        NSMutableArray<UIView *> *st = [NSMutableArray arrayWithObject:root];
        NSInteger g = 0;
        while (st.count && g++ < 3000) {
            UIView *v = st.lastObject; [st removeLastObject];
            CGRect r = [v convertRect:v.bounds toView:root];
            if (CGRectGetMaxY(r) <= limitY && CGRectGetHeight(r) > 4.0) {
                NSString *al = nil;
                @try { al = v.accessibilityLabel; } @catch (NSException *e) {}
                T9Log("[pill-tree] %s %.0f,%.0f %.0fx%.0f%s%s",
                      NSStringFromClass([v class]).UTF8String ?: "?",
                      r.origin.x, r.origin.y, CGRectGetWidth(r), CGRectGetHeight(r),
                      al.length ? " lab=" : "", al.length ? al.UTF8String : "");
            }
            for (UIView *x in v.subviews) [st addObject:x];
        }
    }

    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    NSInteger guard = 0;
    while (stack.count && guard++ < 6000) {
        UIView *v = stack.lastObject;
        [stack removeLastObject];

        NSString *cn = NSStringFromClass([v class]);
        BOOL isPill = ([cn rangeOfString:@"PillView"].location != NSNotFound) ||
                      ([cn rangeOfString:@"SenderIdentity"].location != NSNotFound);
        if (isPill) {
            CGRect r = [v convertRect:v.bounds toView:root];
            if (CGRectGetMaxY(r) <= limitY && CGRectGetHeight(r) < 120.0) {
                if (!v.hidden) {
                    v.hidden = YES;
                    T9Log("[pill] hid %s %.0f,%.0f %.0fx%.0f",
                          cn.UTF8String ?: "?",
                          r.origin.x, r.origin.y, CGRectGetWidth(r), CGRectGetHeight(r));

                    // 真机：这颗 pill 只是一行里的一个单元，旁边通常还挂着一个未选中的
                    // 卡名文字。父容器足够小（就是这一整条选卡栏）时整条一起收掉，
                    // 否则会剩下一个孤零零的「个人」看起来更像 bug。
                    UIView *sv = v.superview;
                    if (sv && sv != root) {
                        CGRect sr = [sv convertRect:sv.bounds toView:root];
                        CGFloat sw = CGRectGetWidth(sr), sh = CGRectGetHeight(sr);
                        if (sw > 60.0 && sw < 300.0 && sh > 20.0 && sh < 90.0) {
                            sv.hidden = YES;
                            T9Log("[pill] hid parent %s %.0f,%.0f %.0fx%.0f",
                                  NSStringFromClass([sv class]).UTF8String ?: "?",
                                  sr.origin.x, sr.origin.y, sw, sh);
                        }
                    }
                }
            }
            continue;   // 不再往下钻，避免误伤 pill 里的标签
        }
        for (UIView *s in v.subviews) [stack addObject:s];
    }
}

/// 把两颗「卡N拨号」摆到系统呼叫键的位置上（左右各一半），并藏掉那颗绿键。
/// ★ v0.9.148：数字键盘最左一列的左边缘（parent 坐标）。找不到返回 -1。
///   用户反馈：双卡按钮比数字键整体更靠左，绿键位置跟原生对不上。
static void CACT9ScanPadLeft(UIView *v, UIView *parent, int d, CGFloat *minX, int *found) {
    if (!v || d > 6) return;
    if (CACT9IsNumberPadKey(v) && !v.hidden && v.alpha > 0.05) {
        CGRect r = [v convertRect:v.bounds toView:parent];
        if (CGRectGetWidth(r) > 20.0) {
            (*found)++;
            if (CGRectGetMinX(r) < *minX) *minX = CGRectGetMinX(r);
        }
    }
    for (UIView *sub in v.subviews) CACT9ScanPadLeft(sub, parent, d + 1, minX, found);
}

static CGFloat CACT9PadLeftEdge(UIView *pad, UIView *parent) {
    if (!pad || !parent) return -1.0;
    CGFloat minX = CGFLOAT_MAX;
    int found = 0;
    CACT9ScanPadLeft(pad, parent, 0, &minX, &found);
    return found ? minX : -1.0;
}

static void CACT9PlaceSimBar(UIView *pad, UIView *host) {
    if (!pad || !host || !gT9SimBar) return;
    // ★ v0.9.125：坐标基准从「键盘父视图」换成 **VC.view**。
    //   真机日志 `bar 12,678 367x66 (pad 345x400 in PHHandsetDialerView)` 说明
    //   按钮已经建出来了、也能点（日志里有 pick=1），但 `PHHandsetDialerView`
    //   的 bounds 只有键盘那么高 —— y=678 落在它外面，被裁掉/画到屏幕外，
    //   所以用户眼里「底部一点变化都没有」。VC.view 是全屏的（日志 host=428x926），
    //   候选条挂在这一层一直显示正常，双卡条跟着来即可。
    UIView *parent = host;
    if (gT9SimBar.superview != parent) {
        [gT9SimBar removeFromSuperview];
        [parent addSubview:gT9SimBar];
    }
    gT9Pad = pad;
    gT9SimHost = host;

    // 父视图每次重排都可能把呼叫键放回来 —— hook 一次，之后每次布局都补一遍
    if (!gT9ParentHooked) {
        gT9ParentHooked = YES;
        // 父视图如果是裸 UIView，绝不能去换 UIView 的 layoutSubviews（全 App 一起遭殃）
        BOOL ok = NO;
        if ([parent class] != [UIView class]) {
            ok = CACT9SwizzleAny([parent class], @"layoutSubviews",
                                 (IMP)CACT9ParentLayoutHook, (IMP *)&gT9OrigParentLayout);
        }
        T9Log("[sim] parent hook %s = %d", NSStringFromClass([parent class]).UTF8String ?: "?", ok);
    }

    CGRect pr = [pad convertRect:pad.bounds toView:parent];

    UIControl *call = nil;
    // ★ 真机上那颗绿色键的类名是 `PHBottomBarButton`，既没有 call 也没有 dial，
    //   只能靠几何位置认出来；而它一旦被我们藏起来，下一轮搜索（只收可见控件）
    //   就再也找不到 —— 所以「自己藏过的那颗」必须直接认账，否则每次重排
    //   按钮都会跳一下（真机上就是先贴在呼叫键上、又被挪到键盘底下）。
    // ★ v0.9.125：绿键 `PHBottomBarButton` 并不在 VC.view 的子树里
    //   （新日志 `bar ... in UIView` + 没有任何 `hid system call button`，
    //   就是「整棵树里都找不到呼叫键」的实证）。改从键盘所在的 window 里搜，
    //   找到后再换算回 host 坐标。
    UIView *root = pad.window ?: host;
    CGRect rootPr = (root == host) ? pr : [pad convertRect:pad.bounds toView:root];

    BOOL known = (gT9CallControl && gT9CallControl.window == host.window &&
                  (CACT9LooksLikeDial(gT9CallControl) || gT9CallControl == gT9HiddenCall));
    if (known) {
        call = gT9CallControl;
    } else {
        call = CACT9FindDialControl(root, rootPr);
        gT9CallControl = call;
    }

    // ★ v0.9.142：默认就按原生绿键的实际高度来（iPhone 13 PM 3x 截图实测 253px = 84.3pt）。
    //   用户对照图：原生绿键 253px，我们的双卡条只有 200px —— 矮了一整截。
    CGFloat h = 84.0;
    CGFloat cy = 0.0;
    CGFloat hCall = 0.0;    // 系统绿键高度（原生基准）
    CGFloat hRow = 0.0;     // 同一行删除键高度
    CGFloat leftLimit = 12.0;
    // ★ v0.9.148：左边对齐数字键的实际起点（原生键盘左右留白一致）
    CGFloat padLeft = CACT9PadLeftEdge(pad, parent);
    if (padLeft > 0.0 && padLeft < CGRectGetMidX(pr)) leftLimit = padLeft;
    CGFloat rightLimit = CGRectGetMaxX(pr) - 8.0;
    CGFloat rowMidY = 0.0;              // ★ v0.9.125：删除键那一行的中心
    BOOL    hasRow = NO;

    if (call) {
        CGRect cr = [call convertRect:call.bounds toView:parent];
        cy = CGRectGetMidY(cr);
        // ★ v0.9.141：高度对齐原生绿键那一行（真机 84pt）。原来封顶 66pt，
        //   两个卡按钮比系统绿键矮一截，视觉上"凹"进去。
        hCall = CGRectGetHeight(cr);
        h = MIN(120.0, MAX(54.0, hCall));

        // ★ v0.9.123：右边那颗「删除」和呼叫键同一行、同一种 PHBottomBarButton。
        //   我们的条原来铺满整行，正好把删除键压住 —— 输错了删不掉就是这个原因。
        //   右边界让到删除键左边，按钮变窄一点也不挡操作。
        UIView *sibHost = call.superview ?: root;
        for (UIView *sib in sibHost.subviews) {
            if (sib == call || ![sib isKindOfClass:[UIControl class]]) continue;
            if (sib.hidden || sib.alpha < 0.05) continue;
            CGRect r = [sib convertRect:sib.bounds toView:parent];
            CGFloat sw = CGRectGetWidth(r), sh = CGRectGetHeight(r);
            if (sw < 40.0 || sw > 130.0 || sh < 40.0 || sh > 130.0) continue;
            if (fabs(CGRectGetMidY(r) - cy) > 48.0) continue;
            if (CGRectGetMinX(r) < CGRectGetMaxX(cr) + 4.0) continue;
            CGFloat cut = CGRectGetMinX(r) - 8.0;
            if (cut < rightLimit) {
                rightLimit = cut;
                // 同一行的兄弟键（删除）才是位置基准：呼叫键和删除键常常差十几 pt，
                // 各用各的算，按钮就会比绿键高出一截。
                rowMidY = CGRectGetMidY(r);
                hasRow = YES;
                hRow = sh;
                // ★ 取「绿键 / 删除键」里更高的那个，且不减 4pt —— 目标是与原生完全等高。
                h = MAX(h, MIN(120.0, MAX(54.0, hRow)));
                T9Log("[sim] keep clear of %s at %.0f,%.0f %.0fx%.0f",
                      NSStringFromClass([sib class]).UTF8String ?: "?",
                      r.origin.x, r.origin.y, sw, sh);
            }
        }
        if (hasRow) cy = rowMidY;
        if (!call.hidden) {
            call.hidden = YES;
            gT9HiddenCall = call;
            T9Log("[sim] hid system call button %s", NSStringFromClass([call class]).UTF8String ?: "?");
        }
    } else {
        // 没找到也别装死：贴在键盘正下方，至少能点
        cy = CGRectGetMaxY(pr) + h / 2.0 + 6.0;
        T9Log("[sim] call control NOT found, bar under pad");
    }

    CGFloat w = rightLimit - leftLimit;
    if (w < 200.0) { leftLimit = 8.0; w = CGRectGetWidth(pr) - 16.0; }
    CGFloat cx = leftLimit + w / 2.0;

    gT9SimBar.frame = CGRectMake(round(cx - w / 2.0), round(cy - h / 2.0), round(w), round(h));
    // ★ v0.9.148：真机上外层已经 85pt 高，内部两颗按钮却还停在 44pt（旧值），
    //   表现为按钮浮在通话键上方、压不住它。这里强制同步一次布局。
    [gT9SimBar setNeedsLayout];
    [gT9SimBar layoutIfNeeded];
    gT9SimBar.hidden = NO;
    [parent bringSubviewToFront:gT9SimBar];

    // 顶部系统 SIM 胶囊与底部双卡按钮重复 → 每次都补一刀（系统重排会把它放回来）
    @try {
        id lcd = nil;
        id vc = gT9LastVC;
        if (vc) {
            id dv = [vc valueForKey:@"_dialerView"];
            lcd = [dv valueForKey:@"_lcdView"];
        }
        if ([lcd isKindOfClass:[UIView class]]) CACHideTopSimPills(parent, (UIView *)lcd);
    } @catch (NSException *e) {}

    static CGRect lastLog = {{0.0, 0.0}, {0.0, 0.0}};
    if (!CGRectEqualToRect(lastLog, gT9SimBar.frame)) {
        lastLog = gT9SimBar.frame;
        CGRect wr = [gT9SimBar convertRect:gT9SimBar.bounds toView:nil];
        T9Log("[sim] bar %.0f,%.0f %.0fx%.0f (pad %.0fx%.0f in %s) win=%.0f,%.0f hid=%d alpha=%.2f",
              gT9SimBar.frame.origin.x, gT9SimBar.frame.origin.y,
              CGRectGetWidth(gT9SimBar.frame), CGRectGetHeight(gT9SimBar.frame),
              CGRectGetWidth(pad.bounds), CGRectGetHeight(pad.bounds),
              NSStringFromClass([parent class]).UTF8String ?: "?",
              wr.origin.x, wr.origin.y, gT9SimBar.hidden, gT9SimBar.alpha);
        T9Log("[sim] bar height=%.1f callH=%.1f rowH=%.1f", h, hCall, hRow);
    }
}


#pragma mark - v0.9.148 液态玻璃 / 号码旁通讯录小图标

static const NSInteger kCACGlassTag = 0x9AC1;
static char kCACOrigBgImgKey;
static char kCACOrigDiscColorKey;      // ★ v0.9.150 圆键本体的原背景色
static char kCACOrigDiscAlphaKey;      // ★ v0.9.154 圆键本体原 alpha（系统常设成 0.x，会把玻璃整体冲淡）
static const NSInteger kCACGlassRimTag = 0x9AC4;    // ★ v0.9.152 内圈玻璃厚度边
static const NSInteger kCACBadgeTag = 0x9AC2;
static CNContactStore *gCACT9ContactStore = nil;

static BOOL CACT9GlassOn(void) {
    return [CACPrefs boolForKey:@"t9Glass" def:NO];
}

static CGFloat CACT9GlassAlpha(void) {
    CGFloat a = [CACPrefs floatForKey:@"t9GlassAlpha" def:0.35];
    if (!(a > 0.02)) a = 0.35;
    return (CGFloat)MAX(0.10, MIN(0.90, a));
}

/// ★ v0.9.148：气泡按压反馈（仿 iOS 26 键盘：按下微缩 + 高光变亮）
@interface CACT9KeyPress : NSObject
+ (instancetype)shared;
- (void)onPress:(UILongPressGestureRecognizer *)g;
@end

@implementation CACT9KeyPress
+ (instancetype)shared {
    static CACT9KeyPress *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [CACT9KeyPress new]; });
    return s;
}
- (void)onPress:(UILongPressGestureRecognizer *)g {
    UIView *key = g.view;
    if (!key) return;
    BOOL down = (g.state == UIGestureRecognizerStateBegan);
    CGFloat a = CACT9GlassAlpha();
    CALayer *ball = nil;
    for (CALayer *l in key.layer.sublayers) {
        if ([l.name isEqualToString:@"cacGlassBall"]) { ball = l; break; }
    }
    // 「通透度」值越大 → 灰雾越淡（越透）；按下时提亮，像气泡被按瘪
    CGFloat upA   = 0.30 - a * 0.16;
    CGFloat downA = MIN(0.85, upA + 0.22);
    UIColor *bgUp   = [UIColor colorWithWhite:0.52 alpha:upA];
    UIColor *bgDown = [UIColor colorWithWhite:0.90 alpha:downA];
    CGFloat sc = down ? 0.94 : 1.0;
    [UIView animateWithDuration:(down ? 0.09 : 0.22)
                          delay:0.0
                        options:(UIViewAnimationOptionBeginFromCurrentState |
                                 UIViewAnimationOptionCurveEaseOut)
                     animations:^{
        key.transform = CGAffineTransformMakeScale(sc, sc);
        if (ball) {
            ball.backgroundColor = (down ? bgDown : bgUp).CGColor;
            ball.borderColor = [UIColor colorWithWhite:1.0
                                                 alpha:(down ? 0.98 : 0.95)].CGColor;
        }
    } completion:nil];
}
@end

/// 给一颗数字键套「液态玻璃」：半透明底 + 镜面高光 + 玻璃厚度边。
/// ★ v0.9.150：真机树里每颗键是 PHHandsetDialerNumberPadButton(115x100)，
///   里面那颗 85x85 的 UIView 才是用户看到的灰圆。灰圆本身不透明，
///   玻璃层放在它**下面**等于被完全挡死 —— 之前只看到「灰球 + 一圈白边」，
///   一点液态感都没有。现在直接把这颗圆做成玻璃。
static void CACT9GlassifyKey(UIView *key) {
    if (!key) return;
    UIButton *btn0 = [key isKindOfClass:[UIButton class]] ? (UIButton *)key : nil;
    UIView *old = [key viewWithTag:kCACGlassTag];

    // 找「可见圆」：键里面积最大、接近正方形的那颗子视图
    UIView *disc = nil;
    CGFloat bestArea = 0.0;
    for (UIView *sv in key.subviews) {
        if (sv.tag == kCACGlassTag) continue;
        CGFloat w = CGRectGetWidth(sv.bounds), h = CGRectGetHeight(sv.bounds);
        if (w < 24.0 || h < 24.0) continue;
        CGFloat ratio = w / MAX(1.0, h);
        if (ratio < 0.78 || ratio > 1.28) continue;
        if (w * h > bestArea) { bestArea = w * h; disc = sv; }
    }

    if (!CACT9GlassOn()) {
        if (old) [old removeFromSuperview];
        UIImage *orig = objc_getAssociatedObject(key, &kCACOrigBgImgKey);
        if (btn0 && orig) [btn0 setBackgroundImage:orig forState:UIControlStateNormal];
        if (disc) {
            id oc = objc_getAssociatedObject(key, &kCACOrigDiscColorKey);
            if (oc) disc.backgroundColor = (UIColor *)oc;
            id oa = objc_getAssociatedObject(key, &kCACOrigDiscAlphaKey);
            if (oa) disc.alpha = [oa doubleValue];
            disc.layer.borderWidth = 0.0;
            disc.layer.shadowOpacity = 0.0;
            for (CALayer *l in [disc.layer.sublayers copy]) {
                if (l.name.length && [l.name hasPrefix:@"cacGlass"]) [l removeFromSuperlayer];
            }
            [[disc viewWithTag:kCACGlassRimTag] removeFromSuperview];
            for (CALayer *bl in [key.layer.sublayers copy]) {
                if ([bl.name isEqualToString:@"cacGlassBall"]) [bl removeFromSuperlayer];
            }
            disc.hidden = NO;
            disc.tag = 0;
        }
        for (UIGestureRecognizer *gr in [key.gestureRecognizers copy]) {
            if ([gr.name isEqualToString:@"cacGlassPress"]) [key removeGestureRecognizer:gr];
        }
        key.transform = CGAffineTransformIdentity;
        key.layer.shadowOpacity = 0.0;
        return;
    }

    // 按压手势只加一次
    BOOL hasPress = NO;
    for (UIGestureRecognizer *gr0 in key.gestureRecognizers) {
        if ([gr0.name isEqualToString:@"cacGlassPress"]) { hasPress = YES; break; }
    }
    if (!hasPress) {
        UILongPressGestureRecognizer *pr =
            [[UILongPressGestureRecognizer alloc] initWithTarget:[CACT9KeyPress shared]
                                                          action:@selector(onPress:)];
        pr.name = @"cacGlassPress";
        pr.minimumPressDuration = 0.0;
        pr.allowableMovement = 40.0;
        pr.cancelsTouchesInView = NO;
        pr.delaysTouchesEnded = NO;
        [key addGestureRecognizer:pr];
    }

    CGFloat a = CACT9GlassAlpha();   // 0.10 ~ 0.90（设置里的通透度滑块）

    if (disc) {
        if (!objc_getAssociatedObject(key, &kCACOrigDiscColorKey)) {
            objc_setAssociatedObject(key, &kCACOrigDiscColorKey,
                                     disc.backgroundColor ?: (id)[UIColor clearColor],
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (!objc_getAssociatedObject(key, &kCACOrigDiscAlphaKey)) {
            objc_setAssociatedObject(key, &kCACOrigDiscAlphaKey,
                                     @(disc.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // ★ v0.9.154：系统给这颗圆设了 alpha < 1（真机实测），我们叠的颜色会被整体冲淡
        //   —— 灰球看着像 #F2F2F2、高光/描边全看不见，就是这个原因。
        disc.alpha = 1.0;
        static int gDiscLog = 0;
        if (gDiscLog < 3) {
            gDiscLog++;
            T9Log("[glass] disc %s alpha→1 bg=%s frame=%.0fx%.0f",
                  NSStringFromClass([disc class]).UTF8String ?: "?",
                  disc.backgroundColor.description.UTF8String ?: "-",
                  CGRectGetWidth(disc.bounds), CGRectGetHeight(disc.bounds));
        }
        // ★ v0.9.156：subview 版自绘球会被系统在下次 layout 时清掉（0.9.155 真机：球直接没了），
        //   改用 CALayer 画在 button.layer 最底层 —— 系统只重排 subviews，不动我们的 layer。
        disc.hidden = YES;

        CALayer *ball = nil;
        for (CALayer *l in key.layer.sublayers) {
            if ([l.name isEqualToString:@"cacGlassBall"]) { ball = l; break; }
        }
        if (!ball) {
            ball = [CALayer layer];
            ball.name = @"cacGlassBall";

            CAGradientLayer *h1 = [CAGradientLayer layer];
            h1.name = @"cacGlassHL";
            [ball addSublayer:h1];

            CAGradientLayer *h2 = [CAGradientLayer layer];
            h2.name = @"cacGlassGlow";
            h2.type = kCAGradientLayerRadial;
            [ball addSublayer:h2];

            CAGradientLayer *spec = [CAGradientLayer layer];
            spec.name = @"cacGlassSpec";
            spec.type = kCAGradientLayerRadial;
            spec.colors = @[(id)[UIColor colorWithWhite:1.0 alpha:0.62].CGColor,
                            (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor];
            spec.locations = @[@0.0, @1.0];
            spec.startPoint = CGPointMake(0.5, 0.5);
            spec.endPoint = CGPointMake(1.0, 1.0);
            [ball addSublayer:spec];

            CALayer *rim = [CALayer layer];
            rim.name = @"cacGlassRim";
            rim.backgroundColor = [UIColor clearColor].CGColor;
            rim.borderWidth = 1.0;
            [ball addSublayer:rim];

            [key.layer insertSublayer:ball atIndex:0];
        }
        ball.frame = disc.frame;
        CGFloat side = MIN(CGRectGetWidth(ball.bounds), CGRectGetHeight(ball.bounds));
        ball.cornerRadius = side / 2.0;
        ball.masksToBounds = NO;
        ball.backgroundColor = [UIColor colorWithWhite:0.52 alpha:(0.30 - a * 0.16)].CGColor;
        ball.borderWidth = 1.2;
        ball.borderColor = [UIColor colorWithWhite:1.0 alpha:0.95].CGColor;
        ball.shadowColor = [UIColor colorWithWhite:0.0 alpha:1.0].CGColor;
        ball.shadowOpacity = 0.14;
        ball.shadowRadius = 5.0;
        ball.shadowOffset = CGSizeMake(0.0, 2.5);
        ball.shadowPath = [UIBezierPath bezierPathWithOvalInRect:ball.bounds].CGPath;

        CAGradientLayer *hl = nil;
        CAGradientLayer *glow = nil;
        CALayer *rimL = nil;
        for (CALayer *l in ball.sublayers) {
            if ([l.name isEqualToString:@"cacGlassHL"]) hl = (CAGradientLayer *)l;
            if ([l.name isEqualToString:@"cacGlassGlow"]) glow = (CAGradientLayer *)l;
            if ([l.name isEqualToString:@"cacGlassRim"]) rimL = l;
        }
        if (hl) {
            hl.frame = ball.bounds;
            hl.colors = @[(id)[UIColor colorWithWhite:1.0 alpha:0.95].CGColor,
                          (id)[UIColor colorWithWhite:1.0 alpha:0.55].CGColor,
                          (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
                          (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
                          (id)[UIColor colorWithWhite:1.0 alpha:0.30].CGColor];
            hl.locations = @[@0.0, @0.18, @0.52, @0.80, @1.0];
            hl.startPoint = CGPointMake(0.5, 0.0);
            hl.endPoint = CGPointMake(0.5, 1.0);
            hl.cornerRadius = side / 2.0;
            hl.masksToBounds = YES;
        }
        if (glow) {
            glow.frame = ball.bounds;
            glow.colors = @[(id)[UIColor clearColor].CGColor,
                            (id)[UIColor clearColor].CGColor,
                            (id)[UIColor colorWithWhite:1.0 alpha:0.26].CGColor];
            glow.locations = @[@0.0, @0.70, @1.0];
            glow.startPoint = CGPointMake(0.5, 0.40);
            glow.endPoint = CGPointMake(1.02, 1.02);
            glow.cornerRadius = side / 2.0;
            glow.masksToBounds = YES;
        }
        CAGradientLayer *spec = nil;
        for (CALayer *l in ball.sublayers) {
            if ([l.name isEqualToString:@"cacGlassSpec"]) { spec = (CAGradientLayer *)l; break; }
        }
        if (spec) {
            // 左上角一团柔和的「窗户反光」——玻璃感的灵魂，纯渐变球看不出材质
            spec.frame = CGRectMake(side * 0.12, side * 0.05, side * 0.62, side * 0.50);
        }
        if (rimL) {
            rimL.frame = CGRectInset(ball.bounds, 1.2, 1.2);
            rimL.cornerRadius = MAX(0.0, side / 2.0 - 1.2);
            rimL.borderColor = [UIColor colorWithWhite:1.0 alpha:0.72].CGColor;
        }
        return;
        return;
    }

    // —— 兜底：找不到圆底（其它机型）时，仍用「键上覆盖层」 ——
    if (!old && btn0) {
        UIImage *img = [btn0 backgroundImageForState:UIControlStateNormal];
        if (img) {
            objc_setAssociatedObject(key, &kCACOrigBgImgKey, img, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [btn0 setBackgroundImage:nil forState:UIControlStateNormal];
            [btn0 setBackgroundImage:nil forState:UIControlStateHighlighted];
        }
    }
    if (!old) {
        UIView *g = [[UIView alloc] initWithFrame:CGRectZero];
        g.tag = kCACGlassTag;
        g.userInteractionEnabled = NO;
        g.backgroundColor = [UIColor clearColor];
        g.layer.borderWidth = 0.8;
        g.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.55].CGColor;
        g.clipsToBounds = YES;
        [key addSubview:g];
        CAGradientLayer *hl = [CAGradientLayer layer];
        hl.name = @"cacGlassHL";
        hl.colors = @[(id)[UIColor colorWithWhite:1.0 alpha:0.70].CGColor,
                      (id)[UIColor colorWithWhite:1.0 alpha:0.10].CGColor,
                      (id)[UIColor clearColor].CGColor];
        hl.locations = @[@0.0, @0.42, @1.0];
        hl.startPoint = CGPointMake(0.2, 0.0);
        hl.endPoint = CGPointMake(0.8, 1.0);
        [g.layer addSublayer:hl];
        old = g;
    }
    CGFloat cellW = CGRectGetWidth(key.bounds), cellH = CGRectGetHeight(key.bounds);
    CGFloat side = MIN(cellW, cellH) * 0.86;
    old.frame = CGRectMake(round((cellW - side) / 2.0), round((cellH - side) / 2.0), round(side), round(side));
    old.layer.cornerRadius = side / 2.0;
    old.backgroundColor = [UIColor colorWithWhite:0.52 alpha:(0.30 - a * 0.16)];
    for (CALayer *l in old.layer.sublayers) {
        if ([l.name isEqualToString:@"cacGlassHL"]) l.frame = old.bounds;
    }
}

/// 遍历数字键盘，逐个套玻璃 / 还原
static void CACT9ScanGlass(UIView *v, int d, int *count) {
    if (!v || d > 6) return;
    if (CACT9IsNumberPadKey(v)) { CACT9GlassifyKey(v); (*count)++; }
    for (UIView *sub in v.subviews) CACT9ScanGlass(sub, d + 1, count);
}

static void CACT9ApplyGlass(UIView *pad) {
    if (!pad) return;
    int n = 0;
    CACT9ScanGlass(pad, 0, &n);
    static int lastN = -1;
    static int lastOn = -1;
    int on = (int)CACT9GlassOn();
    if (n != lastN || on != lastOn) {
        lastN = n; lastOn = on;
        T9Log("[glass] keys=%d on=%d alpha=%.2f", n, on, (double)CACT9GlassAlpha());
    }
}

/// 通讯录里这个号码的缩略头像；取不到返回 nil
static UIImage *CACT9ContactThumb(NSString *number) {
    if (number.length < 3) return nil;
    @try {
        if (!gCACT9ContactStore) gCACT9ContactStore = [CNContactStore new];
        CNPhoneNumber *pn = [CNPhoneNumber phoneNumberWithStringValue:number];
        NSPredicate *pred = [CNContact predicateForContactsMatchingPhoneNumber:pn];
        NSArray<CNContact *> *cs = [gCACT9ContactStore unifiedContactsMatchingPredicate:pred
                                                                          keysToFetch:@[CNContactThumbnailImageDataKey,
                                                                                        CNContactImageDataKey]
                                                                                error:NULL];
        for (CNContact *c in cs) {
            NSData *d = c.thumbnailImageData ?: c.imageData;
            if (d.length) return [UIImage imageWithData:d];
        }
    } @catch (NSException *e) {}
    return nil;
}

static void CACT9HideContactBadge(UIView *lcd) {
    if (!lcd) return;
    UIView *b = [lcd viewWithTag:kCACBadgeTag];
    if (b) b.hidden = YES;
}

/// 在大号码左侧挂一个小圆头像（没有头像就用「人像」符号），仿 iOS 26 拨号盘
static void CACT9UpdateContactBadge(UIView *lcd, UITextField *tf, NSString *number) {
    if (!lcd || !tf) return;
    if (![CACPrefs boolForKey:@"t9ContactBadge" def:YES]) { CACT9HideContactBadge(lcd); return; }
    if (number.length < 3) { CACT9HideContactBadge(lcd); return; }

    UIImageView *v = (UIImageView *)[lcd viewWithTag:kCACBadgeTag];
    if (!v) {
        v = [[UIImageView alloc] initWithFrame:CGRectZero];
        v.tag = kCACBadgeTag;
        v.contentMode = UIViewContentModeScaleAspectFill;
        v.userInteractionEnabled = NO;
        v.layer.masksToBounds = YES;
        v.clipsToBounds = YES;
        [lcd addSubview:v];
    }
    UIImage *img = CACT9ContactThumb(number);
    if (img) {
        v.image = img;
        v.tintColor = nil;
        v.backgroundColor = [UIColor clearColor];
        v.layer.borderWidth = 0.0;
    } else {
        UIImageSymbolConfiguration *cfg =
            [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightRegular];
        v.image = [[UIImage systemImageNamed:@"person.crop.circle" withConfiguration:cfg]
                   imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        v.tintColor = [UIColor secondaryLabelColor];
        v.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.22];
        v.layer.borderWidth = 0.6;
        v.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.35].CGColor;
    }

    CGRect tr = tf.frame;
    if (tf.superview && tf.superview != lcd) {
        @try { tr = [tf.superview convertRect:tf.frame toView:lcd]; } @catch (NSException *e) {}
    }
    if (CGRectGetWidth(tr) < 1.0) tr = lcd.bounds;
    CGSize ts = CGSizeZero;
    @try { ts = [tf sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGRectGetHeight(tr))]; } @catch (NSException *e) {}
    CGFloat textW = MIN(ts.width, CGRectGetWidth(tr));
    if (!(textW > 0.0)) textW = CGRectGetWidth(tr) * 0.6;
    CGFloat sz = 24.0;
    CGFloat left = CGRectGetMidX(tr) - textW / 2.0;
    CGFloat x = left - sz - 14.0;
    if (x < 4.0) x = 4.0;
    v.frame = CGRectMake(round(x), round(CGRectGetMidY(tr) - sz / 2.0), sz, sz);
    v.layer.cornerRadius = sz / 2.0;
    v.hidden = NO;
}

// ★ v0.9.143：整块下移功能已**撤掉** —— 拨号键盘回到 iOS 原生位置。
//
//   0.9.137~0.9.142 那套「整块落到 tab bar 上方 + 上方补白色底板」的做法，
//   连同 CACT9BottomLimit / CACT9EnsureBackdrop / gT9Shift* 一起删除：
//   只要**不去改 dialer.frame**，它就是系统原生布局；
//   双卡按钮也因为拿系统绿键那一行的几何，正好落在原生绿键的位置上，高度也是 84pt。
//   （用户 2026-11-08：「默认拨号键盘你没有给我恢复为 iOS 默认键盘位置」。）

/// 键盘父视图重排后补一刀：系统会把 hidden 重置、也可能把呼叫键摆回来。
static void CACT9ParentLayoutHook(id self, SEL _cmd) {
    if (gT9OrigParentLayout) gT9OrigParentLayout(self, _cmd);

    UIView *pv = (UIView *)self;
    if (!gT9SimBar || gT9SimBar.superview != pv) return;
    if (gT9LayingOutSim) return;
    UIView *pad = gT9Pad;
    if (!pad || gT9SimHost != pv) return;

    gT9LayingOutSim = YES;
    CACT9PlaceSimBar(pad, pv);
    gT9LayingOutSim = NO;
}

/// ★ v0.9.121：开关「要不要显示双卡按钮」。
///
/// 这里踩过一个很隐蔽的坑：设置页 plist 里这两个开关的 `default` 都是 **True**
/// （所以界面上看着是打开的），但用户不去点它时 UserDefaults 里**根本没有这个键**，
/// 插件读到 nil 就用了 `def:NO` —— 于是一路判定为「关」，按钮永远不出现。
/// 现在读取默认值与 plist 保持一致，并兼容「彩色标签」开关也当作开启了双卡界面。
/// ★ v0.9.125：拨号键盘总开关，**运行时**生效。
///   以前只在 `CACT9Install` 里读一次，关掉后必须重新拉起电话 App 才有反应。
/// ★ v0.9.131：改读实时缓存 gT9MasterCache（由通知带值即时刷新，进盘时再校准一次）。
static BOOL CACT9MasterOn(void) {
    return gT9MasterCache;
}

/// ★ v0.9.131：设置面板切换总开关时，prefs 会随通知把最新值带过来，立即更新缓存，
///   不必等 cfprefsd 缓存刷新，切换瞬间即可生效。
// ─────────────────────────────────────────────────────────────────────────────
// ★ v0.9.134：总开关「notifyd state」传值通道。
//
//   之前两条路在真机（iOS 16.3.1, MobilePhone 沙盒）上全被堵死：
//     ① Darwin 通知的 userInfo —— 苹果根本不跨进程投递，接收方拿到恒为 NULL，
//        所以 v0.9.131~133 靠「通知带值」的整条链路从来没生效过；
//     ② CFPreferences / 绝对路径 plist —— [diag] 实锤 cfv 恒回退默认、dfv_abs=(no/abs)。
//
//   notifyd 的 state 是按「通知名」存在 notifyd 进程里的 64 位整数，
//   任何进程 notify_register_check 拿到 token 后都能读写，App 沙盒不拦。
//   高 32 位放魔数：区分「从未写过」和「写的是 0」（notifyd 重启/整机重启后 state 归零）。
//   播种：SpringBoard 的 %ctor（它读得到该 CFPreferences 域）开机写一次；
//   实时：设置面板每次切换由 CACCellWriteValue 直接改写 state。
#define CAC_T9_STATE_NAME   "com.dev.callassiststatusbar.t9state"
#define CAC_T9_STATE_MAGIC  0xCAC91334ULL

static uint64_t CACT9StateEncode(BOOL on) { return (CAC_T9_STATE_MAGIC << 32) | (on ? 1u : 0u); }

/// 解码。魔数对不上（从未写过 / notifyd 重启归零）→ *ok=NO，调用方回退容器缓存。
static BOOL CACT9StateDecode(uint64_t s, BOOL *ok) {
    if ((s >> 32) != CAC_T9_STATE_MAGIC) { if (ok) *ok = NO; return YES; }
    if (ok) *ok = YES;
    return (s & 1u) != 0;
}

/// 任意进程实时同步：读 notifyd state → 更新缓存 → 顺手写本进程容器缓存（兜底跨重启）。
/// ★ token 常驻（注册一次、进程活着就持有）：不反复注册/注销，state 永有客户端引用。
void CACT9SyncMasterFromState(void) {
    static int sStateToken = -1;
    if (sStateToken < 0) {
        if (notify_register_check(CAC_T9_STATE_NAME, &sStateToken) != NOTIFY_STATUS_OK) {
            sStateToken = -1;
            return;
        }
    }
    uint64_t s = 0;
    if (notify_get_state(sStateToken, &s) != NOTIFY_STATUS_OK) return;
    BOOL ok = NO;
    BOOL on = CACT9StateDecode(s, &ok);
    if (ok) {
        if (gT9MasterCache != on)
            T9Log("[master] state sync -> %d (proc=%s)", on ? 1 : 0,
                  [[[NSProcessInfo processInfo] processName] UTF8String]);
        CACT9SetMaster(on);
        @try {   // 容器内缓存：state 丢失（重启）时的冷启动兜底
            NSString *cp = [NSHomeDirectory() stringByAppendingPathComponent:
                            @"Library/Preferences/cac_t9_master.plist"];
            [@{@"t9Enable": @(on)} writeToFile:cp atomically:YES];
        } @catch (NSException *e) {}
    }
}

/// ★ v0.9.134：把 CFPreferences 里的 t9Enable 真值写进 notifyd state。
///   只在 SpringBoard 调用（Tweak.x 已按进程把关）：它读得到该域真值（状态栏功能就靠它），
///   App 进程读不到 —— 绝不能让 App 进程拿默认值把 state 覆盖成 YES。
///   ★ token 常驻不 cancel：SB 是常驻进程，state 永远有客户端引用
///     （Settings 短暂写完退出也不怕被回收）。
void CACT9SeedMasterState(void) {
    static int sSeedToken = -1;
    BOOL on = [CACPrefs boolForKey:@"t9Enable" def:YES];
    if (sSeedToken < 0) {
        uint32_t rc = notify_register_check(CAC_T9_STATE_NAME, &sSeedToken);
        if (rc != NOTIFY_STATUS_OK) {
            sSeedToken = -1;
            T9Log("[master] seed register FAIL rc=%u", rc);
            return;
        }
    }
    uint32_t rcSet = notify_set_state(sSeedToken, CACT9StateEncode(on));
    T9Log("[master] seed from SpringBoard -> %d (rcSet=%u)", on ? 1 : 0, rcSet);

    // ★ v0.9.141：顺手把整个偏好域导出成镜像 —— SpringBoard 是少数**读得到**
    //   CFPreferences 的进程；MobilePhone 读不到，只能吃这份文件。
    //   这样用户哪怕还没进设置面板点过任何开关，装机重启后镜像也是完整的。
    @try {
        CFPropertyListRef all = CFPreferencesCopyMultiple(NULL,
                                                          CFSTR("com.dev.callassiststatusbar"),
                                                          kCFPreferencesCurrentUser,
                                                          kCFPreferencesAnyHost);
        NSDictionary *d = all ? (__bridge_transfer NSDictionary *)all : nil;
        if (d.count > 0) {
            NSString *dir = @"/var/jb/usr/share/callassist";
            NSFileManager *fm = [NSFileManager defaultManager];
            if (![fm fileExistsAtPath:dir]) {
                [fm createDirectoryAtPath:dir withIntermediateDirectories:YES
                               attributes:nil error:NULL];
            }
            NSString *tmp = [dir stringByAppendingPathComponent:@".prefs.plist.tmp"];
            NSString *dst = [dir stringByAppendingPathComponent:@"prefs.plist"];
            if ([d writeToFile:tmp atomically:YES]) {
                [fm removeItemAtPath:dst error:NULL];
                [fm moveItemAtPath:tmp toPath:dst error:NULL];
                T9Log("[prefs] mirror dumped keys=%lu", (unsigned long)d.count);
            }
        }
    } @catch (NSException *e) {}
}

void CACT9SetMaster(BOOL on) {
    gT9MasterCache = on;
    T9Log("[master] CACT9SetMaster -> %d (proc=%s)", on,
          [[[NSProcessInfo processInfo] processName] UTF8String]);
}

static BOOL CACT9SimWanted(void) {
    // ★ v0.9.127：总开关关掉 → 双卡按钮也必须消失（用户要的是「纯原生」）
    if (!CACT9MasterOn()) return NO;
    BOOL picker   = [CACPrefs boolForKey:@"t9SimPicker"   def:YES];
    BOOL colorful = [CACPrefs boolForKey:@"t9SimColorful" def:YES];

    static BOOL logged = NO;
    if (!logged) {
        logged = YES;
        T9Log("[sim] want picker=%d colorful=%d pos=%ld (defaults in plist are YES)",
              picker, colorful, (long)[CACPrefs intForKey:@"t9SimPos" def:3]);
    }
    // ★ v0.9.141：只认「开启双卡拨打」。
    //   原来写成 picker || colorful —— colorful 默认 YES，于是把开关关掉后按钮照样在，
    //   用户看到的就是「这个开关根本没用」。彩色只决定配色，不决定出现。
    (void)colorful;
    return picker;
}

/// ★ v0.9.122：双卡点「卡N拨号」后，系统会问「用哪张卡拨打」。
/// 这里在 0.65s 后看一眼最上层有没有这种选择框，有就把对应那一项点掉。
/// 只在**我们自己刚点过按钮**（3 秒内）才动手，普通拨号完全不受影响。
static NSString *gT9PendingSimName = nil;   // ★ v0.9.135：本次拨号想用哪张卡（按卡名，不按序号）

static void CACT9TryAutoPickSim(void) {
    if (gT9PendingSim < 0 && gT9PendingSimName.length == 0) return;
    if ([NSDate timeIntervalSinceReferenceDate] - gT9PendingAt > 3.0) {
        gT9PendingSim = -1; gT9PendingSimName = nil; return;
    }

    UIApplication *app = [UIApplication sharedApplication];
    UIWindow *win = nil;
    for (UIWindow *w in app.windows) { if (w.isKeyWindow) { win = w; break; } }
    UIViewController *top = win.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;

    if (![top isKindOfClass:[UIAlertController class]]) {
        T9Log("[sim] no sim alert (top=%s)", NSStringFromClass([top class]).UTF8String ?: "?");
        gT9PendingSim = -1; gT9PendingSimName = nil;
        return;
    }
    UIAlertController *ac = (UIAlertController *)top;
    NSArray<UIAlertAction *> *acts = ac.actions;
    if (acts.count < 2) { gT9PendingSim = -1; gT9PendingSimName = nil; return; }

    // ★ v0.9.135：按**卡名**匹配，绝不拿「按钮序号」当 action 序号。
    //   真机：按钮按 UUID 排（商务=0、个人=1），系统弹窗顺序常相反、末尾还有「取消」，
    //   老逻辑 acts[idx] 会把商务点成个人 —— 通话记录就记到错的卡上。
    NSArray<NSDictionary *> *provs = CACT9CallProviders();
    NSMutableArray<UIAlertAction *> *cands = [NSMutableArray array];
    for (UIAlertAction *a in acts) {
        NSString *t = a.title ?: @"";
        if (t.length == 0) continue;
        if ([t containsString:@"取消"] || [t containsString:@"Cancel"] || [t containsString:@"无法拨号"]) continue;

        BOOL isCard = NO;
        for (NSDictionary *e in provs) {
            NSString *nm = e[@"name"];
            if (![nm isKindOfClass:[NSString class]] || nm.length == 0) continue;
            if ([t containsString:nm] || [nm containsString:t]) { isCard = YES; break; }
        }
        if (!isCard &&
            ([t containsString:@"卡"] || [t containsString:@"主号"] || [t containsString:@"副号"] ||
             [t containsString:@"号码"] || [t containsString:@"SIM"] || [t containsString:@"sim"])) {
            isCard = YES;
        }
        if (isCard) [cands addObject:a];
    }
    if (cands.count < 2) {
        T9Log("[sim] alert not a sim chooser (%lu actions)", (unsigned long)acts.count);
        gT9PendingSim = -1; gT9PendingSimName = nil;
        return;
    }

    UIAlertAction *act = nil;
    NSString *want = gT9PendingSimName;
    if (want.length) {
        for (UIAlertAction *a in cands) {
            NSString *t = a.title ?: @"";
            if ([t containsString:want] || [want containsString:t]) { act = a; break; }
        }
    }
    if (!act) {
        NSInteger idx = MIN(MAX(gT9PendingSim, 0), (NSInteger)cands.count - 1);
        act = cands[(NSUInteger)idx];
        T9Log("[sim] auto pick by idx #%ld/%lu", (long)idx, (unsigned long)cands.count);
    }
    T9Log("[sim] auto pick want=%s -> %s", want.UTF8String ?: "?", (act.title ?: @"?").UTF8String ?: "?");
    gT9PendingSim = -1; gT9PendingSimName = nil;

    id handler = nil;
    @try { handler = [act valueForKey:@"handler"]; } @catch (NSException *e) {}
    if (handler) {
        void (^blk)(UIAlertAction *) = handler;
        blk(act);
    }
    [ac dismissViewControllerAnimated:YES completion:nil];
}

/// ★ v0.9.124：用「指定的那张卡」拨号。
///
/// 关键是「卡身份」：只传 provider 等于没指定卡，通话记录永远算在默认卡上。
/// 依次尝试：① `performCallActionForCallProvider:video:senderIdentity:`（系统绿键内部入口）；
/// ② TUDialRequest（UUID + accountUUID）→ TUCallCenter；
/// ③ 拨号盘自己的 `_callButtonPressedActionWithSenderIdentity:`；
/// ④ `_callButtonPressedActionWithCallProvider:`；⑤ 最后才点系统绿键（只能走默认卡）。
static void CACT9DialProvider(NSInteger idx) {
    NSArray<NSDictionary *> *provs = CACT9CallProviders();
    NSDictionary *ent = (idx >= 0 && idx < (NSInteger)provs.count) ? provs[(NSUInteger)idx] : nil;
    id provider = ent[@"p"] ?: gT9TelephonyProvider;
    id sid      = ent[@"sid"];
    NSString *uuid = ent[@"id"];

    // 名字 / UUID 都没有时（provider API 全挂），plist 兜底还能给出 UUID
    if (uuid.length == 0) {
        NSArray<NSDictionary *> *pl = CACT9ProvidersFromPlist();
        if (idx >= 0 && idx < (NSInteger)pl.count) uuid = pl[(NSUInteger)idx][@"id"];
    }

    NSString *number = nil;
    @try {
        id dialer = [gT9LastVC valueForKey:@"_dialerView"];
        id lcd = [dialer valueForKey:@"_lcdView"];
        UITextField *tf = [lcd valueForKey:@"_numberTextField"];
        number = CACT9CleanDigits([tf text] ?: @"");
    } @catch (NSException *e) {}

    // ★ v0.9.136：候选条正在显示时，拨号键打的是**高亮那张卡片**的完整号码，
    //   而不是输入框里那串还没输完的数字（输 187 520 也能直接拨到 18752063760）。
    if (gT9BarShown && gT9SelIndex >= 0 && gT9SelIndex < (NSInteger)gT9ShownHits.count) {
        NSString *cn = gT9ShownHits[(NSUInteger)gT9SelIndex].number;
        if (cn.length >= 3) {
            T9Log("[sim] use highlighted cand #%ld → %s (input was %s)",
                  (long)gT9SelIndex, cn.UTF8String, number.UTF8String ?: "?");
            number = cn;
        }
    }

    T9Log("[sim] dial idx=%ld name=%s uuid=%s num=%s",
          (long)idx, [(ent[@"name"] ?: @"?") UTF8String], uuid.UTF8String ?: "?",
          number.UTF8String ?: "?");

    // ★ v0.9.127：先把「这张卡」的两种身份都取全。
    //   真机日志：senderIdentity.UUID = 00000000-…-0002（占位），
    //            senderIdentity.accountUUID = FAB82FB4-…（系统里真正的卡 UUID）。
    //   只塞 UUID 时 `uuidSet=1` 看着成功，实际落地还是默认卡 → 通话记录永远卡1。
    NSString *acct = ent[@"acct"];

    // 拨号器自己也记一份「当前选中的卡」：有些版本的系统动作读的是这个属性，
    // 而不是方法参数。KVC 写失败无所谓，包在 @try 里。
    if (sid) {
        @try { [gT9LastVC setValue:sid forKey:@"selectedSenderIdentity"]; } @catch (NSException *e) {}
    }

    // ①′ 系统自己的「指定卡拨号」入口。
    //   ★ v0.9.135：真机日志证明它会「正常返回但忽略 senderIdentity」，照样按默认卡拨出
    //   （商务拨号 → 通话记录记个人）。只要 TUDialRequest 可用且拿到 accountUUID，
    //   就跳过它，优先走能真正指定卡的那条路。
    BOOL canForceByRequest = (NSClassFromString(@"TUDialRequest") != nil &&
                              NSClassFromString(@"TUCallCenter") != nil &&
                              acct.length > 0);
    SEL pca = NSSelectorFromString(@"performCallActionForCallProvider:video:senderIdentity:");
    if (!canForceByRequest && provider && sid && number.length && pca) {
        NSMutableArray *hosts = [NSMutableArray array];
        if (gT9LastVC) [hosts addObject:gT9LastVC];
        @try {
            id dv = [gT9LastVC valueForKey:@"_dialerView"];
            if (dv) [hosts addObject:dv];
        } @catch (NSException *e) {}
        for (id t in hosts) {
            if (![t respondsToSelector:pca]) continue;
            @try {
                ((void (*)(id, SEL, id, BOOL, id))objc_msgSend)(t, pca, provider, NO, sid);
                NSString *cname = ent[@"name"] ?: @"?";
                T9Log("[sim] dialed via performCallAction sid=%s", cname.UTF8String ?: "?");
                gT9PendingSim = -1;
                return;
            } @catch (NSException *e) {
                T9Log("[sim] performCallAction threw %s", e.reason.UTF8String ?: "?");
            }
        }
    }

    // ① TUDialRequest +（UUID + accountUUID）→ TUCallCenter
    Class reqc = NSClassFromString(@"TUDialRequest");
    Class hc   = NSClassFromString(@"TUHandle");
    Class ccc  = NSClassFromString(@"TUCallCenter");
    if (provider && number.length && reqc && hc && ccc) {
        @try {
            SEL hi = NSSelectorFromString(@"initWithProvider:");
            id req = nil;
            if ([reqc instancesRespondToSelector:hi]) {
                req = ((id (*)(id, SEL, id))objc_msgSend)([reqc alloc], hi, provider);
            } else if ([reqc instancesRespondToSelector:@selector(init)]) {
                // 有些版本没有 initWithProvider:，先 init 再 setProvider:
                req = ((id (*)(id, SEL))objc_msgSend)([reqc alloc], @selector(init));
                SEL sp = NSSelectorFromString(@"setProvider:");
                if (req && provider && [req respondsToSelector:sp]) {
                    ((void (*)(id, SEL, id))objc_msgSend)(req, sp, provider);
                }
            }
            id handle = nil;
            SEL hh = NSSelectorFromString(@"handleWithDestinationID:");
            if ([hc respondsToSelector:hh]) handle = ((id (*)(id, SEL, id))objc_msgSend)(hc, hh, number);
            if (!handle) {
                SEL hi2 = NSSelectorFromString(@"initWithDestinationID:");
                if ([hc instancesRespondToSelector:hi2]) {
                    handle = ((id (*)(id, SEL, id))objc_msgSend)([hc alloc], hi2, number);
                }
            }

            if (req && handle) {
                SEL sh = NSSelectorFromString(@"setHandle:");
                SEL sv = NSSelectorFromString(@"setVideo:");
                SEL su = NSSelectorFromString(@"setLocalSenderIdentityUUID:");
                SEL sa = NSSelectorFromString(@"setLocalSenderIdentityAccountUUID:");
                if ([req respondsToSelector:sh]) ((void (*)(id, SEL, id))objc_msgSend)(req, sh, handle);
                if ([req respondsToSelector:sv]) ((void (*)(id, SEL, BOOL))objc_msgSend)(req, sv, NO);

                BOOL uuidSet = NO, acctSet = NO;
                if (uuid.length && [req respondsToSelector:su]) {
                    id u = [[NSUUID alloc] initWithUUIDString:uuid];
                    if (u) { ((void (*)(id, SEL, id))objc_msgSend)(req, su, u); uuidSet = YES; }
                }
                if (acct.length && [req respondsToSelector:sa]) {
                    id a = [[NSUUID alloc] initWithUUIDString:acct];
                    if (a) { ((void (*)(id, SEL, id))objc_msgSend)(req, sa, a); acctSet = YES; }
                }
                // 有些版本只认 senderIdentity 对象本身
                SEL ssi = NSSelectorFromString(@"setLocalSenderIdentity:");
                if (sid && [req respondsToSelector:ssi]) {
                    @try { ((void (*)(id, SEL, id))objc_msgSend)(req, ssi, sid); } @catch (NSException *e) {}
                }

                id center = nil;
                SEL si = NSSelectorFromString(@"sharedInstance");
                if ([ccc respondsToSelector:si]) center = ((id (*)(id, SEL))objc_msgSend)(ccc, si);
                SEL dw = NSSelectorFromString(@"dialWithRequest:");
                if (center && [center respondsToSelector:dw]) {
                    ((void (*)(id, SEL, id))objc_msgSend)(center, dw, req);
                    T9Log("[sim] dialed via TUCallCenter uuidSet=%d acctSet=%d acct=%s",
                          uuidSet, acctSet, acct.UTF8String ?: "?");
                    gT9PendingSim = -1;
                    return;
                }
            }
            T9Log("[sim] TUCallCenter unavailable (req=%d handle=%d)", req != nil, handle != nil);
        } @catch (NSException *e) {
            T9Log("[sim] TUCallCenter threw %s", e.reason.UTF8String ?: "?");
        }
    }

    // ② / ③ 拨号盘自己的入口
    NSMutableArray *targets = [NSMutableArray array];
    if (gT9LastVC) [targets addObject:gT9LastVC];
    @try {
        id dv = [gT9LastVC valueForKey:@"_dialerView"];
        if (dv) [targets addObject:dv];
    } @catch (NSException *e) {}

    SEL sidSel = NSSelectorFromString(@"_callButtonPressedActionWithSenderIdentity:");
    SEL pvSel  = NSSelectorFromString(@"_callButtonPressedActionWithCallProvider:");
    for (id t in targets) {
        if (sid && [t respondsToSelector:sidSel]) {
            @try {
                ((void (*)(id, SEL, id))objc_msgSend)(t, sidSel, sid);
                T9Log("[sim] dialed via %s senderIdentity", NSStringFromClass([t class]).UTF8String ?: "?");
                gT9PendingSim = -1;
                return;
            } @catch (NSException *e) {
                T9Log("[sim] sid action threw %s", e.reason.UTF8String ?: "?");
            }
        }
        if (provider && [t respondsToSelector:pvSel]) {
            @try {
                ((void (*)(id, SEL, id))objc_msgSend)(t, pvSel, provider);
                T9Log("[sim] dialed via %s provider", NSStringFromClass([t class]).UTF8String ?: "?");
                gT9PendingSim = -1;
                return;
            } @catch (NSException *e) {
                T9Log("[sim] provider action threw %s", e.reason.UTF8String ?: "?");
            }
        }
    }

    // ④ 退路：点系统呼叫键（走系统默认卡，至少能打通）
    UIControl *c = gT9CallControl;
    if (!c && gT9Pad) {
        UIView *rt = gT9Pad.window ?: gT9Pad.superview;
        c = CACT9FindDialControl(rt, [gT9Pad convertRect:gT9Pad.bounds toView:rt]);
        gT9CallControl = c;
    }
    if (c) {
        T9Log("[sim] fallback: tap system call button");
        gT9PendingSim = idx;
        gT9PendingSimName = ent[@"name"] ?: @"";   // ★ v0.9.135：按卡名选，别再按序号
        gT9PendingAt = [NSDate timeIntervalSinceReferenceDate];
        [c sendActionsForControlEvents:UIControlEventTouchUpInside];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.65 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ CACT9TryAutoPickSim(); });
    }
}

static void CACT9RefreshSimBar(UIView *host, UIView *lcdView, UIView *pad) {
    if (!host) return;

    BOOL want = CACT9SimWanted();

    // ★ v0.9.122：把 v0.9.121 误当成呼叫键藏掉的数字键（真机上是「0」）放回来。
    if (gT9HiddenCall && CACT9IsNumberPadKey(gT9HiddenCall)) {
        gT9HiddenCall.hidden = NO;
        gT9HiddenCall = nil;
        gT9CallControl = nil;
        T9Log("[sim] restored wrongly hidden number key");
    }

    if (!want) {
        if (gT9SimBar) gT9SimBar.hidden = YES;
        // 开关关掉 → 把系统那颗呼叫键放回来，否则拨号盘就没有拨号键了
        if (gT9HiddenCall) { gT9HiddenCall.hidden = NO; gT9HiddenCall = nil; }
        return;
    }

    if (!gT9SimChecked) {
        gT9SimChecked = YES;
        gT9SimSlots = CACT9SimSlots();
        T9Log("[sim] slots=%lu", (unsigned long)gT9SimSlots.count);
    }

    // ★ v0.9.149：只剩两种位置
    //   0 = 顶部选卡胶囊（贴在拨号框下方，点一下只切卡，不拨号）
    //   3 = 键盘双卡按钮（两颗「卡N拨号」，直接占用系统呼叫键那一行）
    NSInteger pos = [CACPrefs intForKey:@"t9SimPos" def:3];
    if (pos != 0 && pos != 3) pos = 0;   // 旧值 1/2（中间 / 底部选卡）已下线 → 归到顶部
    BOOL dialMode = (pos == 3);

    if (!gT9SimBar) {
        gT9SimBar = [[CACT9SimBar alloc] initWithFrame:CGRectZero];
        gT9SimBar.onPick = ^(NSInteger idx) {
            if (!CACT9MasterOn()) return;   // ★ v0.9.128：总开关关了就不响应
            gT9SimSel = idx;
            T9Log("[sim] pick=%ld", (long)idx);
            // 只有「键盘双卡按钮」模式才是「点一下直接拨」；
            // 顶部胶囊模式点一下只切当前卡。
            if ([CACPrefs intForKey:@"t9SimPos" def:3] != 3) return;

            CACT9DialProvider(idx);
        };
    }
    // ★ v0.9.122：双卡拨号模式挂到**键盘的父视图**上（绿色呼叫键就在那一层），
    //   这样既能盖住/替换呼叫键，又不会被键盘自己的排版挤走；
    //   选卡胶囊模式仍挂在页面上，贴在 LCD 与键盘之间的空隙里。
    UIView *barParent = host;
    if (gT9SimBar.superview != barParent) {
        [gT9SimBar removeFromSuperview];
        [barParent addSubview:gT9SimBar];
    }

    // 系统呼叫按钮：dial 模式下由 CACT9PlaceSimBar 统一藏（它每次重排都会确认一遍）
    if (!dialMode && gT9HiddenCall) {
        gT9HiddenCall.hidden = NO;
        gT9HiddenCall = nil;
    }

    if (!gT9TreeDumped && pad) {
        gT9TreeDumped = YES;
        T9Log("[tree] ---- pad ----");
        CACT9DumpTree(pad, 0);
        T9Log("[tree] ---- done ----");
    }

    // ★ v0.9.123：名字直接用系统里的卡标签（设置 → 蜂窝网络里看到的「商务」「个人」），
    //   拿不到才退回「卡1 / 卡2」。数量也以系统 provider 为准。
    NSArray<NSDictionary *> *provs = CACT9CallProviders();
    NSInteger slotCount = (NSInteger)provs.count;
    if (slotCount < 2) {
        // provider API 空 → 用 plist 里的卡名（商务 / 个人），仍然画两颗按钮
        NSArray<NSDictionary *> *pl = CACT9ProvidersFromPlist();
        if (pl.count >= 2) provs = pl;
        slotCount = MAX(2, MAX((NSInteger)provs.count, (NSInteger)gT9SimSlots.count));
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSInteger i = 0; i < slotCount; i++) {
        NSString *nm = (i < (NSInteger)provs.count) ? provs[(NSUInteger)i][@"name"] : @"";
        if (![nm isKindOfClass:[NSString class]] || nm.length == 0) {
            nm = [NSString stringWithFormat:@"卡%ld", (long)(i + 1)];
        }
        [names addObject:nm];
    }
    if (gT9SimSel >= (NSInteger)names.count) gT9SimSel = 0;

    gT9SimBar.titleSuffix = dialMode ? @"拨号" : @"";
    [gT9SimBar configureWithNames:names selected:gT9SimSel
                        colorful:[CACPrefs boolForKey:@"t9SimColorful" def:YES]];

    CGFloat hostW = CGRectGetWidth(host.bounds);
    CGRect lcd = [lcdView convertRect:lcdView.bounds toView:host];

    if (dialMode && pad) {
        CACT9PlaceSimBar(pad, host);
        return;
    }

    CGFloat h = 44.0;
    CGFloat w = MIN(260.0, hostW - 40.0);
    // ★ v0.9.149：只剩顶部胶囊（pos==3 已在上面 dialMode 分支里 return 了）
    CGFloat y = CGRectGetMaxY(lcd) + 8.0;
    gT9SimBar.frame = CGRectMake((hostW - w) / 2.0, y, w, h);

    gT9SimBar.hidden = NO;
    [host bringSubviewToFront:gT9SimBar];

    // ★ v0.9.150：顶部胶囊模式也要藏掉系统那条「主号」胶囊，
    //   否则一屏两条选卡（真机截图：顶部「主号 主号」+ 我们的胶囊）。
    @try { CACHideTopSimPills(host, lcdView); } @catch (NSException *e) {}
}

static void CACT9ApplyToLCD(id vc);   // ★ v0.9.136 前向声明（选完要刷新详情条）

/// 点选候选 → 把真实号码写进拨号框
static void CACT9PickHit(CACT9Hit *hit) {
    id vc = gT9LastVC;
    if (!vc || hit.number.length == 0) return;
    if (!CACT9MasterOn()) { CACT9HideAll(); return; }   // ★ v0.9.128：总开关关了就不填号

    id dialerView = nil, lcdView = nil, numberField = nil;
    @try {
        dialerView  = [vc valueForKey:@"_dialerView"];
        lcdView     = [dialerView valueForKey:@"_lcdView"];
        numberField = [lcdView valueForKey:@"_numberTextField"];
    } @catch (NSException *e) { return; }

    gT9PickedNumber = [hit.number copy];
    T9Log("[pick] name=%s num=%s", hit.name.UTF8String ?: "?", hit.number.UTF8String ?: "?");

    // ★ 走系统自己的 `setText:needsFormat:`，号码会被它正确格式化、
    //   内部状态（光标 / 删除键 / 名称查找）也跟着走，比自己写 text 稳。
    SEL s = NSSelectorFromString(@"setText:needsFormat:");
    if (lcdView && [lcdView respondsToSelector:s]) {
        ((void (*)(id, SEL, id, BOOL))objc_msgSend)(lcdView, s, hit.number, YES);
    } else if ([numberField isKindOfClass:[UITextField class]]) {
        [(UITextField *)numberField setText:hit.number];
        SEL un = NSSelectorFromString(@"_updateName");
        if ([vc respondsToSelector:un]) ((void (*)(id, SEL))objc_msgSend)(vc, un);
    }

    // ★ v0.9.136：选完不把条收掉 —— 用户要能看到「这个人 + 归属地」，
    //   而且拨号键要靠这条判断该打给谁。
    gT9LastDigits = nil;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { CACT9ApplyToLCD(vc); } @catch (NSException *e) {}
    });
}

static void CACT9ShowPanelForVC(id vc) {
    if (!CACT9MasterOn()) return;   // ★ v0.9.128：总开关关了就不开候选列表
    UIView *host = [vc viewIfLoaded];
    if (!host) return;
    id dialerView = nil;
    @try { dialerView = [vc valueForKey:@"_dialerView"]; } @catch (NSException *e) { return; }
    UIView *pad = CACT9FindPad(dialerView);
    CACT9LayoutPanel(host, pad);
    gT9Panel.hidden = NO;
    [host bringSubviewToFront:gT9Panel];
    gT9PanelOpen = YES;
}

/// ★ v0.9.125：总开关关掉时，把插件在拨号盘上留下的东西全部撤掉，
///   绿键放回来、候选条与双卡条全部隐藏 —— 用户看到的就是原生拨号键盘。
static void CACT9RestoreNative(void) {
    if (gT9Panel)  gT9Panel.hidden  = YES;
    if (gT9Bar)    gT9Bar.hidden    = YES;
    if (gT9SimBar) gT9SimBar.hidden = YES;
    if (gT9HiddenCall) { gT9HiddenCall.hidden = NO; gT9HiddenCall = nil; }
    // ★ v0.9.143：不再有「整块下移」，dialer.frame 全程保持系统原生值，这里无需复位。
    gT9CallControl = nil;
    gT9Hits = @[];
    gT9LastDigits = nil;
    gT9PanelOpen = NO;
}

/// ★ v0.9.128：设置里切换「总开关」时**实时**生效。
///   之前只有键盘重排 / 重新进拨号盘才会重新读开关，于是在设置里关掉开关、
///   再切回拨号盘，T9 候选还在 —— 看起来就像「开关没用」。
///   现在监听偏好通知，立刻对当前拨号盘重新套用：关 → 原生、开 → T9。
void CACT9HandlePrefsChanged(void) {
    id vc = gT9LastVC;
    if (!vc) return;                 // 当前不在拨号盘（或别的进程）→ 进盘时会自己读开关
    // ★ v0.9.128：偏好变更后立刻让本进程向 cfprefsd 重新同步，丢弃进程内旧缓存。
    //   否则 CFPreferences 的本地缓存还是「启动时没这个键 → 默认 YES」，
    //   关掉总开关后仍读到 YES —— 表现就是「设置里关了、拨号盘还显示双卡条」。
    CFPreferencesAppSynchronize(CFSTR("com.dev.callassiststatusbar"));
    // ★ v0.9.133：绝不再用 CFPreferences 重新校准！
    //   MobilePhone 沙盒读不到 com.dev.callassiststatusbar 域，boolForKey 永远回退默认 YES，
    //   会把通知带来的正确 OFF 值覆盖回 ON（这就是「设置里关了拨号盘还显示双卡条」的根因）。
    //   缓存已由 Tweak.x 通知回调（CACPrefsChangedCallback → CACT9SetMaster，带 userInfo 值）即时更新，直接信任。
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            if (!CACT9MasterOn()) {
                T9Log("[master] off → restore native");
                CACT9RestoreNative();
            } else {
                T9Log("[master] on → reapply T9");
                CACT9BuildIndexAsync();   // 确保索引最新
                // ★ 调试钩子（仅当 mirror 写了 t9DebugFill 才生效，发布前删除）
                NSString *dbg = [CACPrefs stringForKey:@"t9DebugFill" def:@""];
                if (dbg.length) {
                    @try {
                        id dv  = [vc valueForKey:@"_dialerView"];
                        id lc  = [dv valueForKey:@"_lcdView"];
                        UITextField *tf = [lc valueForKey:@"_numberTextField"];
                        tf.text = dbg;
                        [tf sendActionsForControlEvents:UIControlEventEditingChanged];
                        T9Log("[debug] fill %s", dbg.UTF8String);
                    } @catch (NSException *e) {}
                }
                CACT9ApplyToLCD(vc);
            }
        } @catch (NSException *e) {}
    });
}

static void CACT9ApplyToLCD(id vc) {
    if (!vc) return;

    if (!CACT9MasterOn()) {
        gT9LastVC = vc;
        CACT9RestoreNative();
        return;
    }
    gT9LastVC = vc;

    UIView *host = [vc viewIfLoaded];       // 不触发 loadView（v0.9.108 崩溃的教训）
    if (!host) return;

    id dialerView = nil, lcdView = nil, contactLabel = nil, numberField = nil;
    @try {
        dialerView   = [vc valueForKey:@"_dialerView"];
        lcdView      = [dialerView valueForKey:@"_lcdView"];
        contactLabel = [lcdView valueForKey:@"_contactLabel"];
        numberField  = [lcdView valueForKey:@"_numberTextField"];
    } @catch (NSException *e) {
        return;
    }

    if (![lcdView isKindOfClass:[UIView class]] ||
        ![numberField isKindOfClass:[UITextField class]]) return;

    // ★ 先用 CACT9CleanDigits 剥掉系统插入的空格 / 括号，再判是不是 T9 查询。
    NSString *rawText = [(UITextField *)numberField text] ?: @"";
    NSString *digits  = CACT9CleanDigits(rawText);
    // ★ v0.9.136：t9Query 的判断并进下面的 digitsOK，这里不再单独算

    // ★ 双卡选卡条与 T9 命中无关：哪怕输入的是完整号码、没有任何姓名候选，
    //   只要开了选卡，键盘上方也应该能切卡。所以放在所有 T9 判断之前。
    UIView *padView = CACT9FindPad(dialerView);
    CACT9RefreshSimBar(host, (UIView *)lcdView, padView);
    CACT9ApplyGlass(padView);   // ★ v0.9.148 液态玻璃

    // ★ v0.9.136：候选与归属地统一入口。
    //   · 通讯录命中 → 最多 3 张卡片，当前项高亮，拨号键直接拨它
    //   · 没有命中但号码已够长 → 显示一条「号码 + 归属地」
    //   · 输入不足 2 位 → 全部隐藏
    NSString *sysText = nil;
    @try { sysText = [contactLabel text]; } @catch (NSException *e) { sysText = nil; }

    BOOL digitsOK = CACT9IsDigits(digits) && digits.length >= 2;
    if (!digitsOK) {
        static NSString *lastBlock = nil;
        NSString *bk = [NSString stringWithFormat:@"%@|%@", digits, sysText];
        if (![bk isEqualToString:lastBlock ?: @""]) {
            lastBlock = [bk copy];
            T9Log("[bar] blocked digits=%s sysText=%s",
                  digits.UTF8String ?: "?", sysText.UTF8String ?: "");
        }
        gT9Hits = @[];
        gT9ShownHits = @[];
        gT9SelIndex = 0;
        gT9LastDigits = nil;
        gT9BarShown = NO;
        if (gT9Panel) gT9Panel.hidden = YES;
        if (gT9Bar) gT9Bar.hidden = YES;
        gT9PanelOpen = NO;
        CACT9HideContactBadge((UIView *)lcdView);
        return;
    }

    if (![digits isEqualToString:gT9LastDigits ?: @""]) {
        gT9LastDigits = [digits copy];
        gT9Hits = CACT9Hits(digits);
        gT9SelIndex = 0;

        static int applyCount = 0;
        if (applyCount++ < 60) {
            T9Log("[apply] raw=%s digits=%s cands=%lu first=%s/%s area=%s",
                  rawText.UTF8String ?: "?",
                  digits.UTF8String ?: "?",
                  (unsigned long)gT9Hits.count,
                  gT9Hits.count ? gT9Hits[0].name.UTF8String : "(nil)",
                  gT9Hits.count ? gT9Hits[0].number.UTF8String : "(nil)",
                  gT9Hits.count ? (gT9Hits[0].area.UTF8String ?: "-") : "-");
        }
    }

    NSArray<CACT9Hit *> *shown = gT9Hits;
    if (shown.count == 0 && digits.length >= 7) {
        // 通讯录里没有这个人，但号码已经够长 → 至少把归属地显示出来
        CACT9Hit *h = [CACT9Hit new];
        h.name   = @"";
        h.number = digits;
        h.area   = CACPhoneAreaForNumber(digits);
        shown = @[h];
        gT9SelIndex = 0;
    }

    if (shown.count == 0) {
        gT9ShownHits = @[];
        gT9BarShown = NO;
        if (gT9Panel) gT9Panel.hidden = YES;
        if (gT9Bar) gT9Bar.hidden = YES;
        gT9PanelOpen = NO;
        return;
    }
    if (gT9SelIndex < 0 || gT9SelIndex >= (NSInteger)shown.count) gT9SelIndex = 0;
    gT9ShownHits = shown;
    gT9BarShown = YES;
    CACT9UpdateContactBadge((UIView *)lcdView, (UITextField *)numberField,
                            shown.firstObject.number ?: digits);

    BOOL showNumber = [CACPrefs boolForKey:@"t9ShowNumber" def:YES];

    // ── 候选条（一条摘要，点击下拉完整列表）──
    if (!gT9Bar) {
        gT9Bar = [[CACT9Bar alloc] initWithFrame:CGRectZero];
        gT9Bar.onExpand = ^{
            id v = gT9LastVC;
            if (v) { T9Log("[bar] tap open list"); CACT9ShowPanelForVC(v); }
        };
    }
    if (gT9Bar.superview != host) {
        [gT9Bar removeFromSuperview];
        [host addSubview:gT9Bar];
    }
    [gT9Bar configureWithHits:shown selected:gT9SelIndex showNumber:showNumber];
    CACT9LayoutBar(host, (UIView *)lcdView, CACT9FindPad(dialerView));
    gT9Bar.hidden = NO;
    gT9Bar.layer.zPosition = 500.0;
    [host bringSubviewToFront:gT9Bar];

    static NSString *lastShown = nil;
    if (![digits isEqualToString:lastShown ?: @""]) {
        lastShown = [digits copy];
        T9Log("[bar] show f=%.0f,%.0f %.0fx%.0f hidden=%d alpha=%.2f sup=%s win=%d host=%.0fx%.0f",
              gT9Bar.frame.origin.x, gT9Bar.frame.origin.y,
              CGRectGetWidth(gT9Bar.frame), CGRectGetHeight(gT9Bar.frame),
              gT9Bar.hidden, gT9Bar.alpha,
              NSStringFromClass([gT9Bar.superview class]).UTF8String ?: "nil",
              gT9Bar.window != nil,
              CGRectGetWidth(host.bounds), CGRectGetHeight(host.bounds));
    }

    // ── 候选列表（打开着就跟着刷新）──
    if (!gT9Panel) {
        gT9Panel = [[CACT9Panel alloc] initWithFrame:CGRectZero];
        gT9Panel.onPick = ^(CACT9Hit *hit) { CACT9PickHit(hit); };
        gT9Panel.onClose = ^{
            gT9Panel.hidden = YES;
            gT9PanelOpen = NO;
            T9Log("[panel] close");
        };
    }
    if (gT9Panel.superview != host) {
        [gT9Panel removeFromSuperview];
        [host addSubview:gT9Panel];
    }
    gT9Panel.showNumber = showNumber;
    gT9Panel.hits = gT9Hits;
    CACT9LayoutPanel(host, CACT9FindPad(dialerView));
    if (gT9PanelOpen) {
        gT9Panel.hidden = NO;
        [host bringSubviewToFront:gT9Panel];
    } else {
        gT9Panel.hidden = YES;
    }
}

#pragma mark - hook

static void (*gT9OrigPadLayout)(id, SEL) = NULL;

/// ★ v0.9.121：键盘每次重排后，把双卡按钮重新摆一次。
///   这条是「开关开了但底部还是一个呼叫键」的最终兜底：
///   不管 viewDidAppear 有没有被容器转发过来，只要键盘布局我们就一定在。
static void CACT9PadLayoutHook(id self, SEL _cmd) {
    if (gT9OrigPadLayout) gT9OrigPadLayout(self, _cmd);

    UIView *pad = (UIView *)self;
    if (!pad || gT9LayingOutSim) return;
    if (!CACT9MasterOn()) {
        // ★ v0.9.127：关掉总开关后不用等下一次敲键，键盘一重排就还原成原生
        CACT9RestoreNative();
        return;
    }
    if (!CACT9SimWanted()) return;

    gT9LayingOutSim = YES;

    UIView *hostNow = [gT9LastVC viewIfLoaded];
    if (gT9SimBar && hostNow && gT9SimBar.superview == hostNow) {
        CACT9PlaceSimBar(pad, hostNow);
        gT9LayingOutSim = NO;
        return;
    }

    // 还没建过（或挂在别处）→ 用最近的拨号盘 VC 完整刷一次
    id vc = gT9LastVC;
    if (!vc) { gT9LayingOutSim = NO; return; }

    UIView *host = nil;
    id lcd = nil;
    @try {
        host = [vc viewIfLoaded];
        id dialer = [vc valueForKey:@"_dialerView"];
        lcd = [dialer valueForKey:@"_lcdView"];
    } @catch (NSException *e) { host = nil; }

    if ([host isKindOfClass:[UIView class]] && [lcd isKindOfClass:[UIView class]]) {
        CACT9RefreshSimBar(host, (UIView *)lcd, pad);
        T9Log("[sim] built from pad layout (%.0fx%.0f)",
              CGRectGetWidth(pad.bounds), CGRectGetHeight(pad.bounds));
    }
    gT9LayingOutSim = NO;
}

static void (*gT9OrigUpdateName)(id, SEL) = NULL;

static void CACT9UpdateNameHook(id self, SEL _cmd) {
    static int hookCount = 0;
    if (hookCount++ < 20) T9Log("[hook] _updateName #%d orig=%d", hookCount, gT9OrigUpdateName != NULL);
    if (gT9OrigUpdateName) gT9OrigUpdateName(self, _cmd);

    // 必须让系统先把这一轮 UI 更新完，再补候选；
    // 直接在回调栈里改视图会被随后的布局覆盖（v0.9.108 的教训）。
    id vc = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { CACT9ApplyToLCD(vc); } @catch (NSException *e) {}
    });
}

static void (*gT9OrigViewDidLoad)(id, SEL) = NULL;

static void CACT9ViewDidLoadHook(id self, SEL _cmd) {
    if (gT9OrigViewDidLoad) gT9OrigViewDidLoad(self, _cmd);
    CACT9BuildIndexAsync();

    // ★ v0.9.121：进页面就把双卡按钮建好（以前要敲第一个数字才建）
    __weak id wvc = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        id vc = wvc;
        if (vc) @try { CACT9ApplyToLCD(vc); } @catch (NSException *e) {}
    });
}

#pragma mark - 按键振动

static void CACT9VibrateKey(void) {
    // ★ v0.9.121：plist 里这个开关默认是开的，读取默认值必须一致，否则「默认开着却不振」
    if (![CACPrefs boolForKey:@"t9KeyVibrate" def:YES]) return;
    NSInteger style = [CACPrefs intForKey:@"t9KeyVibrateStyle" def:0];
    UIImpactFeedbackStyle s = UIImpactFeedbackStyleLight;
    if (style == 1) s = UIImpactFeedbackStyleMedium;
    else if (style == 2) s = UIImpactFeedbackStyleHeavy;
    UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:s];
    [g prepare];
    [g impactOccurred];
}

/// `phonePad:appendString:playDTMFTone:` —— 每按一个数字走一次，正好一次振动
static void (*gT9OrigAppend)(id, SEL, id, id, BOOL) = NULL;

static void CACT9AppendHook(id self, SEL _cmd, id pad, id str, BOOL tone) {
    if (gT9OrigAppend) {
        if (!CACT9MasterOn()) { gT9OrigAppend(self, _cmd, pad, str, tone); return; }
        // ★ v0.9.120：设置里勾了「拨号按键禁音」就把 DTMF 音关掉，振动照旧
        BOOL play = [CACPrefs boolForKey:@"t9KeyMute" def:NO] ? NO : tone;
        gT9OrigAppend(self, _cmd, pad, str, play);
    }
    if (CACT9MasterOn()) CACT9VibrateKey();
}

/// `phonePadDeleteLastDigit:` —— 删除也振一下
static void (*gT9OrigDeleteDigit)(id, SEL, id) = NULL;

static void CACT9DeleteDigitHook(id self, SEL _cmd, id pad) {
    if (gT9OrigDeleteDigit) gT9OrigDeleteDigit(self, _cmd, pad);
    if (CACT9MasterOn()) CACT9VibrateKey();
}

static BOOL CACT9SwizzleOwn(Class cls, NSString *selName, IMP newImp, IMP *outOld) {
    if (!cls || !selName) return NO;
    SEL sel = NSSelectorFromString(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;

    unsigned int mc = 0;
    Method *ms = class_copyMethodList(cls, &mc);
    BOOL own = NO;
    for (unsigned int i = 0; i < mc; i++) {
        if (method_getName(ms[i]) == sel) { own = YES; break; }
    }
    if (ms) free(ms);
    if (!own) return NO;

    if (outOld) *outOld = method_getImplementation(m);
    class_replaceMethod(cls, sel, newImp, method_getTypeEncoding(m));
    return YES;
}

/// ★ v0.9.120：通用 swizzle —— 方法可能来自父类。
///   旧 `CACT9SwizzleOwn` 只换「本类自己实现」的，`viewDidAppear:` 在
///   DialerController 里，用旧函数会直接返回 NO，双卡按钮就永远装不上。
static BOOL CACT9SwizzleAny(Class cls, NSString *name, IMP newImp, IMP *outOld) {
    if (!cls) return NO;
    SEL sel = NSSelectorFromString(name);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    if (outOld) *outOld = method_getImplementation(m);
    class_replaceMethod(cls, sel, newImp, method_getTypeEncoding(m));
    return YES;
}

#pragma mark - v0.9.144 来电 / 去电 / 通话记录 归属地显示

/// 设计原则（真机安全第一，v0.9.144）：
///  1) **只追加、不替换**：label 文本被判定为纯号码且号段库命中，才在末尾拼 “ · 归属地”。
///     任何一步不满足就原样返回 —— 最坏只是“没显示”，绝不把系统姓名/标题改坏。
///  2) **幂等**：用 associated object 记住 label 的原始文本；系统复用 cell 重置文本后，
///     能识别新号码并重新追加，不会无限叠加后缀。
///  3) **不碰拨号盘**：拨号盘的候选条已有自己的归属地展示（CACT9ApplyToLCD），这里只管
///     通话记录 cell 与来电视图，两者互不干扰。
///  4) 全程 @try / @catch，任何异常都吞掉，不影响宿主 App。

static char kCACAreaOrigTextKey;

/// 从一个可能是“号码”的字符串里抽出纯数字；非号码返回 nil。
/// 只接受：可选 + 号、7~15 位数字、允许中间有 空格 - ( ) 。
static NSString *CACAreaParseNumber(NSString *text) {
    if (![text isKindOfClass:[NSString class]] || text.length < 6 || text.length > 24) return nil;
    NSMutableString *digits = [NSMutableString stringWithCapacity:text.length];
    NSInteger digitCount = 0;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c >= '0' && c <= '9') {
            [digits appendFormat:@"%C", c];
            digitCount++;
        } else if (c == '+' || c == '-' || c == '(' || c == ')' ||
                   c == ' ' || c == 0xA0 || c == '\t' || c == '.') {
            // 号码常见分隔符，跳过
        } else {
            return nil;   // 含中文/字母/其它符号 → 不是电话号码（是姓名/标题），别碰
        }
    }
    if (digitCount < 7 || digitCount > 15) return nil;
    // 必须有实际数字占比，避免把 "----" 之类当号码
    if ((double)digitCount / (double)text.length < 0.6) return nil;
    return digits;
}

/// 给一个 UILabel 追加归属地（幂等）。返回是否发生了改动。
static BOOL CACAreaDecorateLabel(UILabel *label, NSString *tag) {
    if (![label isKindOfClass:[UILabel class]]) return NO;
    NSString *cur = label.text;
    if (![cur isKindOfClass:[NSString class]] || cur.length == 0) return NO;
    // 已追加过：从后缀里剥出原始文本再判断（系统复用重置后 cur 会是新号码，走 else 分支）
    NSString *orig = objc_getAssociatedObject(label, &kCACAreaOrigTextKey);
    NSString *base = cur;
    if (orig && [cur hasPrefix:orig] && cur.length > orig.length) {
        base = orig;   // 保留原始号码，避免重复叠加
    }

    NSString *digits = CACAreaParseNumber(base);
    if (!digits) return NO;
    NSString *area = CACPhoneAreaForNumber(digits);
    if (!area.length) return NO;              // 号段库查不到 → 绝不动这个 label

    NSString *want = [NSString stringWithFormat:@"%@ · %@", base, area];
    if ([cur isEqualToString:want]) return NO;
    objc_setAssociatedObject(label, &kCACAreaOrigTextKey, base, OBJC_ASSOCIATION_COPY_NONATOMIC);
    label.text = want;

    static int sLog = 0;
    if (sLog++ < 25) T9Log("[area-ui] %s '%s' + '%s'", tag.UTF8String ?: "?",
                            base.UTF8String ?: "?", area.UTF8String ?: "?");
    return YES;
}

/// 递归扫描一个 view 树里的所有 UILabel，逐个尝试追加归属地。
/// maxLabels 防止极端层级把主线程拖慢；正常 cell 只有几个 label。
static void CACAreaScanView(UIView *root, NSString *tag, int maxLabels) {
    if (![root isKindOfClass:[UIView class]]) return;
    static int perCall = 0;
    perCall = 0;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count > 0 && perCall < maxLabels) {
        UIView *v = stack.lastObject;
        [stack removeLastObject];
        for (UIView *sub in v.subviews) [stack addObject:sub];
        if ([v isKindOfClass:[UILabel class]]) {
            perCall++;
            @try { CACAreaDecorateLabel((UILabel *)v, tag); } @catch (NSException *e) {}
        }
    }
}

#pragma mark - hook：通话记录列表

static id (*gCACOrigCellForRow)(id, SEL, id, id) = NULL;

/// tableView:cellForRowAtIndexPath: —— 拿到系统配置好的 cell 后，扫它的 contentView。
static id CACCallAreaCellHook(id self, SEL _cmd, id tableView, id indexPath) {
    id cell = gCACOrigCellForRow ? gCACOrigCellForRow(self, _cmd, tableView, indexPath) : nil;
    @try {
        if (!CACT9MasterOn()) return cell;
        if (![cell isKindOfClass:[UITableViewCell class]]) return cell;
        UIView *cv = ((UITableViewCell *)cell).contentView;
        static int sCellScan = 0;
        if (sCellScan++ < 8) T9Log("[area-ui] recent cell=%s cls=%s",
                                   NSStringFromClass([cell class]).UTF8String ?: "?",
                                   NSStringFromClass([cv class]).UTF8String ?: "?");
        // 延后一拍：系统可能在这之后才 setText，立即扫会被覆盖
        __weak UIView *wcv = cv;
        dispatch_async(dispatch_get_main_queue(), ^{
            @try { CACAreaScanView(wcv, @"recent", 24); } @catch (NSException *e) {}
        });
    } @catch (NSException *e) {}
    return cell;
}

#pragma mark - hook：来电 / 去电界面（v0.9.145 通知监听方案）

/// ★ v0.9.144 的教训：hook `PHAudioCallViewController` 的 viewDidAppear: /
///   callCenterCallStatusChangedNotification: 在这台 iOS 16.3.1 上完全没装上去
///   （真机 [area-ui] install appear=0 status=0）—— 这个类在系统里根本不存在。
/// v0.9.145 改为「监听通话通知 + 扫描 keyWindow」：不依赖任何私有类名，
/// 来电 / 去电 / 接通 / 结束 whichever 触发都扫一遍窗口里的号码 label。

/// 扫描所有窗口（含来电横幅 / 全屏通话界面），给纯号码 label 追加归属地。
static void CACAreaScanWindows(NSString *tag) {
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        NSArray *wins = nil;
        if (@available(iOS 13.0, *)) {
            NSMutableArray *ws = [NSMutableArray array];
            for (UIScene *sc in app.connectedScenes) {
                if ([sc isKindOfClass:[UIWindowScene class]] &&
                    sc.activationState == UISceneActivationStateForegroundActive) {
                    [ws addObjectsFromArray:((UIWindowScene *)sc).windows];
                }
            }
            wins = ws;
        } else {
            wins = app.windows;
        }
        for (UIWindow *w in wins) {
            if (w.hidden) continue;
            CACAreaScanView(w, tag, 120);
        }
    } @catch (NSException *e) {}
}

/// 通话通知回调：延迟几拍再扫（界面/label 是异步布局出来的）。
static void CACAreaOnCallEvent(NSString *ev) {
    if (!CACT9MasterOn()) return;
    // 节流：1 秒内多次通话通知只扫一轮，避免来电瞬间重复扫描拖慢界面
    static NSTimeInterval lastEv = 0;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (now - lastEv < 1.0) return;
    lastEv = now;
    static int evLog = 0;
    if (evLog++ < 30) T9Log("[area-ui] event %s", ev.UTF8String ?: "?");
    __weak NSString *wev = ev;
    for (int d = 0; d < 3; d++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.3 + d * 0.5) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try { CACAreaScanWindows(wev ?: @"call"); } @catch (NSException *e) {}
        });
    }
}

#pragma mark - 归属地安装（MobilePhone + InCallService 两进程都要装）

/// ★ v0.9.146：来电界面在独立的 InCallService.app 进程渲染（真机 ps 实锤 PID 独立），
///   之前 area 安装全在 `if (![pname isEqualToString:@"MobilePhone"]) return;` 之后，
///   InCallService 进程直接被挡在门外 → 来电界面号码 label 永远扫不到。
///   把「通知监听 + 窗口扫描」独立出来，两个进程都调用：
///     · MobilePhone 进程：通话记录 hook（tableView:cellForRowAtIndexPath:）+ 拨号联动
///     · InCallService 进程：来电/去电全屏界面扫描（通知触发扫 keyWindow）
static void CACAreaInstall(BOOL isMobilePhone) {
    // 通话记录列表 hook —— 只有 MobilePhone 进程有这个类
    if (isMobilePhone) {
        Class recVC = NSClassFromString(@"MPRecentsTableViewController");
        BOOL a1 = CACT9SwizzleAny(recVC, @"tableView:cellForRowAtIndexPath:",
                                  (IMP)CACCallAreaCellHook, (IMP *)&gCACOrigCellForRow);
        T9Log("[area-ui] install recents=%d (proc=mobile)", a1);
    }

    // 来电 / 去电 —— 通知监听（两进程都装）。用 defaultCenter + block，
    // 观察者常驻（installed 保证只走一次），不会重复。
    static int notifInstalled = 0;
    int didNotif = 0;
    if (!notifInstalled) {
        notifInstalled = 1;
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        NSArray<NSString *> *names = @[
            @"TUCallCenterCallStateDidChangeNotification",
            @"TUCallCenterCallStatusDidChangeNotification",
            @"TUCallCenterIncomingCallArrivedNotification",
            @"CTCallStateDidChangeNotification",
            @"CTCallCenterCallStateDidChangeNotification",
        ];
        for (NSString *nm in names) {
            [nc addObserverForName:nm object:nil queue:[NSOperationQueue mainQueue]
                        usingBlock:^(NSNotification *note) {
                CACAreaOnCallEvent(nm);
            }];
        }
        // ★ v0.9.162：删掉 addObserverForName:nil 宽口径监听 ——
        //   它把 CoreData/通讯录通知风暴里的每一条都丢到 mainQueue 扫视图树，
        //   冷启动时主线程被淹死 → MobilePhone scene-create watchdog (bug 509) 白屏。
        //   上面 5 个具名通知已覆盖标准来电/去电，私有通知名覆盖不到可接受。
        didNotif = 1;
    }
    T9Log("[area-ui] install notif=%d master=%d mobile=%d",
          didNotif, (int)CACT9MasterOn(), (int)isMobilePhone);
}

#pragma mark - 安装

/// ★ v0.9.120：拨号盘一出现就装双卡按钮。
///   之前只在 `_updateName` 里刷，用户不敲数字根本不会执行 —— 这就是
///   「开关打开了，拨号轮盘还是一个」的直接原因。
static void (*gT9OrigViewDidAppear)(id, SEL, BOOL) = NULL;
static void CACT9ViewDidAppearHook(id self, SEL _cmd, BOOL animated) {
    if (gT9OrigViewDidAppear) gT9OrigViewDidAppear(self, _cmd, animated);
    // ★ v0.9.128：回到拨号盘时先丢弃偏好缓存，确保读到最新的总开关状态
    //   （尤其是「在设置里关掉、再切回拨号盘」这种路径）。
    CFPreferencesAppSynchronize(CFSTR("com.dev.callassiststatusbar"));
    // ★ v0.9.133：不再用 CFPreferences 校准（沙盒内读不到，永远回退 YES）。
    //   缓存由 Tweak.x 通知回调实时维护，这里直接用它套用，保证「关→原生 / 开→T9」实时正确。
    __weak id wvc = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.40 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        id vc = wvc;
        if (vc) CACT9ApplyToLCD(vc);
    });
}

void CACT9Install(void) {
    static BOOL installed = NO;
    if (installed) return;

    NSString *pname = [[NSProcessInfo processInfo] processName];

    // ★ v0.9.133：冷启动读取总开关。
    //   根因：MobilePhone 沙盒禁止通过 CFPreferences 读 com.dev.callassiststatusbar 域
    //   （boolForKey 永远回退默认 YES），也读不到自己容器外的文件（NSHomeDirectory() 指向容器，
    //   而 CFPrefs 落盘在 /var/mobile/Library/Preferences/）。
    //   解决：直接读磁盘绝对路径绕过 cfprefsd 沙盒限制；再不行用「本进程容器内缓存」兜底
    //   （该缓存由通知回调 CACT9SetMaster 实时写入，见 Tweak.x）。
    // ★ v0.9.134：冷启动读取总开关 —— 顺序：notifyd state → 本进程容器缓存 → 默认开。
    //   真机 [diag] 实锤（v0.9.133）：MobilePhone 沙盒下 CFPreferences 读不到该域
    //   （cfv 恒回退默认），绝对路径 plist 也读不到（dfv_abs=(no/abs)）—— 两条死路。
    //   notifyd state 不受沙盒限制：设置面板每次切换实时改写；SpringBoard %ctor 开机播种；
    //   整机重启后 state 归零 → 由魔数识别 → 回退本进程容器缓存。
    uint64_t stRaw = 0;
    BOOL stOk = NO;
    {
        int token = 0;
        if (notify_register_check(CAC_T9_STATE_NAME, &token) == NOTIFY_STATUS_OK) {
            if (notify_get_state(token, &stRaw) == NOTIFY_STATUS_OK)
                CACT9StateDecode(stRaw, &stOk);   // 魔数对上才算「真的写过」
            notify_cancel(token);   // check token 的释放就是 cancel（notify.h 无 notify_release）
        }
    }
    BOOL diskMaster = YES;   // 默认开，与 plist 缺省一致
    NSString *stateDesc = @"(no-state)";
    if (stOk) {
        diskMaster = ((stRaw & 1u) != 0);
        stateDesc = (stRaw & 1u) ? @"1" : @"0";
    } else {
        NSString *containerPath = [NSHomeDirectory() stringByAppendingPathComponent:
                                   @"Library/Preferences/cac_t9_master.plist"];
        NSDictionary *cPlist = [NSDictionary dictionaryWithContentsOfFile:containerPath];
        if (cPlist && cPlist[@"t9Enable"] != nil) {
            diskMaster = [cPlist[@"t9Enable"] boolValue];
            stateDesc = [NSString stringWithFormat:@"cache:%@", cPlist[@"t9Enable"]];
        }
    }
    gT9MasterCache = diskMaster;

    // DIAG：cfv 在沙盒里是死路（恒回退默认），保留只为和 state 通道对照
    id cfv  = @([CACPrefs boolForKey:@"t9Enable" def:YES]);
    T9Log("[diag] proc=%s cfv=%s state=%s => master=%d",
          pname.UTF8String,
          [[cfv description] UTF8String],
          stateDesc.UTF8String,
          (int)diskMaster);

    BOOL enabled = diskMaster;
    Class kp = NSClassFromString(@"MPKeypadViewController");
    T9Log("[install] proc=%s enabled=%d kp=%d", pname.UTF8String ?: "?", enabled, kp != NULL);

    BOOL isMobile = [pname isEqualToString:@"MobilePhone"];
    BOOL isInCall = [pname isEqualToString:@"InCallService"];

    // ★ v0.9.146：归属地扫描在 MobilePhone + InCallService 两进程都装。
    //   来电界面归 InCallService 渲染，必须在它进程里装通知监听才扫得到。
    if (isMobile || isInCall) {
        CACAreaInstall(isMobile);
    }

    // ★ v0.9.125：即使开关是关的也照样挂钩子 —— 钩子里每次都会看总开关，
    //   关着就是纯原生。这样用户随时开/关都能立刻生效，不用重启电话 App。
    //   ★ 拨号盘 T9 只属于 MobilePhone；InCallService 到这里就结束（area 已装）。
    if (!isMobile) return;
    if (!kp) return;
    installed = YES;

    // MPKeypadViewController 自己重写了 _updateName（v0.9.109 实测 own=YES）
    BOOL o1 = CACT9SwizzleOwn(kp, @"_updateName", (IMP)CACT9UpdateNameHook, (IMP *)&gT9OrigUpdateName);
    BOOL o2 = CACT9SwizzleOwn(kp, @"viewDidLoad", (IMP)CACT9ViewDidLoadHook, (IMP *)&gT9OrigViewDidLoad);

    // 按键振动：这两个方法由 DialerController 实现（MPKeypadViewController 继承）
    Class dc = NSClassFromString(@"DialerController");
    BOOL o3 = CACT9SwizzleOwn(dc, @"phonePad:appendString:playDTMFTone:",
                              (IMP)CACT9AppendHook, (IMP *)&gT9OrigAppend);
    BOOL o4 = CACT9SwizzleOwn(dc, @"phonePadDeleteLastDigit:",
                              (IMP)CACT9DeleteDigitHook, (IMP *)&gT9OrigDeleteDigit);

    // 双卡按钮要「一进拨号盘就出现」，光靠 _updateName 不够（不敲数字就不触发）
    BOOL o5 = CACT9SwizzleAny(kp, @"viewDidAppear:",
                              (IMP)CACT9ViewDidAppearHook, (IMP *)&gT9OrigViewDidAppear);

    // ★ v0.9.121：键盘自己每次重排都会走这里 —— 双卡按钮跟随键盘，永不掉队
    Class np = NSClassFromString(@"TPDialerNumberPad");
    BOOL o6 = CACT9SwizzleAny(np, @"layoutSubviews",
                              (IMP)CACT9PadLayoutHook, (IMP *)&gT9OrigPadLayout);

    T9Log("[install] swizzle updateName=%d viewDidLoad=%d append=%d delete=%d appear=%d padLayout=%d",
          o1, o2, o3, o4, o5, o6);

    CACT9BuildIndexAsync();
}
