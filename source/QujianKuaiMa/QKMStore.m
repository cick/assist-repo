//
//  QKMStore.m — Author: AssitDev
//  纯本机 plist 存储；不联网、不上传、不跨沙盒读取。
//

#import "QKMStore.h"
#import "QKMConfig.h"
#import "QKMParser.h"

@implementation QKMStore {
    NSMutableArray<NSDictionary *> *_records;
    NSString *_filePath;
}

+ (instancetype)shared {
    static QKMStore *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        _filePath = [QKMConfig codesFilePath];
        [self reload];
    }
    return self;
}

- (NSString *)filePath { return _filePath; }

- (void)reload {
    NSArray *loaded = [NSArray arrayWithContentsOfFile:_filePath];
    _records = [loaded isKindOfClass:[NSArray class]] ? [loaded mutableCopy] : [NSMutableArray array];
    [self sanitize];
}

/// 3.5.6：单条码记录按「码形标准」复检。把孤立的码丢回 codesFromText 完整流水线
/// （兜底层的裸码检查对任何合法码形都会放行），再比对归一化结果 ——
/// 「14pm16」这种时间 token 在新标准下任何一层都进不来。
- (BOOL)codePassesShape:(NSString *)code {
    NSString *want = [QKMParser normalizeCode:code];
    if (!want.length) return NO;
    for (NSString *c in [QKMParser codesFromText:code]) {
        if ([[QKMParser normalizeCode:c] isEqualToString:want]) return YES;
    }
    return NO;
}

/// 3.5.6：存量数据体检。老版本放进来、按新标准不该存在的记录在这里清掉：
///  ① 无码提醒：站点是「其它 / 支付宝」这类泛称、原文里也翻不到地点词的
///     （支付宝「待取件通知(8条)」）—— 抓不到码、没有详情可回填的纯噪声；
///  ② 自动抓取的码：码形不符合新标准的（时间 / 型号被当成码的）。
/// 用户亲手录的（手动 / 悬浮窗 / 扫码）永远不动。删了东西异步落盘一次；
/// 幂等 —— 下一轮 reload 清不出东西就不会再写盘。
- (void)sanitize {
    NSMutableArray *dead = [NSMutableArray array];
    for (NSDictionary *r in _records) {
        if (![r isKindOfClass:[NSDictionary class]]) { [dead addObject:r]; continue; }
        if ([[self class] isReminder:r]) {
            if ([r[QKMKeyDone] boolValue]) continue;
            NSString *sta = [r[QKMKeyStation] isKindOfClass:[NSString class]] ? r[QKMKeyStation] : @"";
            BOOL brandStation = sta.length &&
                ![[QKMParser stationFromText:sta section:@""] isEqualToString:@"其它"];
            if (brandStation) continue;
            NSString *raw = [r[QKMKeyRaw] isKindOfClass:[NSString class]] ? r[QKMKeyRaw] : @"";
            if ([QKMParser hasParcelPlaceContext:raw]) continue;
            [dead addObject:r];
            continue;
        }
        NSString *code = r[QKMKeyCode];
        if (![code isKindOfClass:[NSString class]] || !code.length) continue;
        NSString *src = [r[QKMKeySource] isKindOfClass:[NSString class]] ? r[QKMKeySource] : @"";
        if ([src isEqualToString:@"手动"] || [src isEqualToString:@"悬浮窗"] ||
            [src isEqualToString:@"扫码"]) continue;
        if ([self codePassesShape:code]) continue;
        [dead addObject:r];
    }
    if (!dead.count) return;
    [_records removeObjectsInArray:dead];
    [QKMConfig writeStatus:[NSString stringWithFormat:
        @"数据体检：清理 %lu 条无效记录（无地点提醒 / 码形不符）", (unsigned long)dead.count]];
    dispatch_async(dispatch_get_main_queue(), ^{ [self save]; });
}

- (NSArray<NSDictionary *> *)records {
    return [_records sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSDate *da = a[QKMKeyDate] ?: [NSDate distantPast];
        NSDate *db = b[QKMKeyDate] ?: [NSDate distantPast];
        return [db compare:da];
    }];
}

- (NSUInteger)pendingCount {
    NSUInteger n = 0;
    for (NSDictionary *r in _records) if (![r[QKMKeyDone] boolValue]) n++;
    return n;
}

- (BOOL)save {
    NSError *err = nil;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:[self records]
        format:NSPropertyListBinaryFormat_v1_0 options:0 error:&err];
    BOOL ok = NO;
    if (data) ok = [data writeToFile:_filePath options:NSDataWritingAtomic error:&err];
    if (!ok) {
        [QKMConfig writeStatus:[NSString stringWithFormat:@"★ 写入失败 %@ : %@", _filePath, err.localizedDescription]];
    } else {
        [QKMConfig writeStatus:[NSString stringWithFormat:@"已保存 %lu 条 → %@", (unsigned long)_records.count, _filePath]];
    }
    [QKMConfig postCodesChanged];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"QKMRecordsChanged" object:nil];
    return ok;
}

/// 同一个码（忽略大小写 / 空格 / 全角）在 48 小时内只保留一条，不论来自短信还是通知
- (BOOL)hasDuplicateCode:(NSString *)code {
    NSString *key = [QKMParser normalizeCode:code];
    for (NSDictionary *r in _records) {
        if (![[QKMParser normalizeCode:r[QKMKeyCode] ?: @""] isEqualToString:key]) continue;
        NSDate *d = r[QKMKeyDate];
        NSTimeInterval age = d ? -[d timeIntervalSinceNow] : 0;
        if (![r[QKMKeyDone] boolValue] || age < 48 * 3600) return YES;
    }
    return NO;
}

- (NSInteger)ingestText:(NSString *)text section:(NSString *)section {
    return [self ingestText:text section:section source:nil force:NO];
}

+ (BOOL)isReminder:(NSDictionary *)record {
    if (![record isKindOfClass:[NSDictionary class]]) return NO;
    if ([record[QKMKeyKind] isEqualToString:@"reminder"]) return YES;
    NSString *code = record[QKMKeyCode];
    return ![code isKindOfClass:[NSString class]] || code.length == 0;
}

+ (NSString *)displayCodeForRecord:(NSDictionary *)record {
    if ([self isReminder:record]) return @"待取件";
    return record[QKMKeyCode] ?: @"—";
}

- (BOOL)ingestReminderText:(NSString *)text title:(NSString *)title section:(NSString *)section {
    if (![QKMConfig masterEnabled] || ![QKMConfig autoCapture]) return NO;
    NSDictionary *rem = [QKMParser reminderFromText:text title:title section:section];
    if (!rem) return NO;
    [self reload];

    NSDate *now = [NSDate date];
    // 3.5.6：同一批包裹常被几个 App 各推一遍（菜鸟驿站 / 支付宝里的丰巢 / 拼多多…）。
    // 合并规则改成「按站点归堆」：
    //   · 站点相同（丰巢 & 丰巢）→ 12 小时内都算同一拨，合成一张卡，来源累加；
    //   · 新提醒站点是泛称（其它 / 快递）→ 30 分钟内折进最近一张卡（说不清在哪，
    //     大概率就是刚那张卡说的这批件）；
    //   · 站点不同且都具体（丰巢 & 菜鸟驿站）→ 各归各的卡 —— 包裹在两个地方，
    //     合成一张「丰巢快递柜」卡反而把菜鸟的件藏起来了。
    NSString *newSta = rem[QKMKeyStation] ?: @"";
    BOOL newVague = !newSta.length || [newSta isEqualToString:@"其它"] ||
                    [newSta isEqualToString:@"快递"] || [newSta isEqualToString:@"取件"];
    NSInteger hit = -1, hitAny = -1;
    for (NSUInteger i = 0; i < _records.count; i++) {
        NSDictionary *r = _records[i];
        if (![[self class] isReminder:r]) continue;
        if ([r[QKMKeyDone] boolValue]) continue;
        NSDate *d = r[QKMKeyDate];
        if (![d isKindOfClass:[NSDate class]]) continue;
        NSTimeInterval age = [now timeIntervalSinceDate:d];
        if (age > 12 * 3600) continue;              // 12 小时前的旧提醒不再归堆

        NSString *oldSta = r[QKMKeyStation] ?: @"";
        BOOL oldVague = !oldSta.length || [oldSta isEqualToString:@"其它"] ||
                        [oldSta isEqualToString:@"快递"] || [oldSta isEqualToString:@"取件"];
        if (!newVague && !oldVague && [oldSta isEqualToString:newSta]) { hit = (NSInteger)i; break; }
        if ((newVague || oldVague) && age <= 30 * 60 && hitAny < 0) hitAny = (NSInteger)i;
    }
    if (hit < 0) hit = hitAny;
    if (hit >= 0) {
        NSMutableDictionary *m = [_records[hit] mutableCopy];
        m[QKMKeyDate] = now;
        m[QKMKeyHits] = @([m[QKMKeyHits] integerValue] + 1);
        NSString *oldSrc = m[QKMKeySource] ?: @"";
        NSString *newSrc = rem[QKMKeySource] ?: @"";
        if (newSrc.length && ![oldSrc containsString:newSrc]) {
            m[QKMKeySource] = oldSrc.length ? [oldSrc stringByAppendingFormat:@" + %@", newSrc] : newSrc;
        }
        // 补充更具体的驿站名（例如先到的「支付宝」后来被「丰巢快递柜」补上）。
        // 3.5.3：反过来的情况更常见 —— 卡片已经回填了「江南公寓1栋西面丰巢柜」，
        // 又来一条笼统的「丰巢快递柜」推送，把具体柜机名冲掉了。只允许「更具体」
        // 的那一个获胜：旧的为空 / 其它 / 快递，或者新名字更长。
        NSString *sta = rem[QKMKeyStation];
        NSString *oldSta2 = m[QKMKeyStation];
        BOOL oldVague2 = !oldSta2.length || [oldSta2 isEqualToString:@"其它"] ||
                         [oldSta2 isEqualToString:@"快递"] || [oldSta2 isEqualToString:@"取件"];
        if ([sta length] && ![sta isEqualToString:@"其它"] &&
            (oldVague2 || sta.length > oldSta2.length)) {
            m[QKMKeyStation] = sta;
        }
        _records[hit] = m;
        [self save];
        [QKMConfig writeStatus:[NSString stringWithFormat:
            @"提醒合并 · %@ · 累计 %@ 条 · 来源 %@ · 未含取件码",
            m[QKMKeyStation] ?: @"快递", m[QKMKeyHits] ?: @1, m[QKMKeySource] ?: @""]];
        // 3.5.3：合并也算「这条提醒处理过了」。以前这里返回 NO，导致「同一波推送
        // 几分钟后来第二条」时 Tweak 认为没发生提醒，连自动取详情都不触发 ——
        // 用户看到的现象就是「一堆通知，一个取件码也没拿到」。
        return YES;
    }

    [_records addObject:rem];
    [self prune];
    if (![self save]) {
        [self reload];
        return NO;
    }
    [QKMConfig writeStatus:[NSString stringWithFormat:
        @"收到待取提醒（正文无码）· %@ · %@", rem[QKMKeyStation] ?: @"快递", rem[QKMKeyHint] ?: @""]];
    return YES;
}

- (NSInteger)ingestText:(NSString *)text section:(NSString *)section
                  source:(NSString *)source force:(BOOL)force {
    if (!force && (![QKMConfig masterEnabled] || ![QKMConfig autoCapture])) return 0;
    if (!text.length) return 0;
    [self reload];   // 拿到另一进程刚做的改动，避免跨进程覆盖

    NSArray *parsed = [QKMParser recordsFromText:text section:section];
    if (!parsed.count) return 0;
    NSString *src = source ?: (section.length ? section : @"通知");

    NSInteger added = 0;
    NSMutableArray *newOnes = [NSMutableArray array];
    for (NSDictionary *r in parsed) {
        if ([self hasDuplicateCode:r[QKMKeyCode]]) continue;
        NSMutableDictionary *m = [r mutableCopy];
        if (source.length) m[QKMKeySource] = source;
        [_records addObject:m];
        [newOnes addObject:m];
        added++;
    }
    if (!added) {
        [QKMConfig writeStatus:[NSString stringWithFormat:@"抓码去重：%@ 已存在", [parsed.firstObject[QKMKeyCode] description]]];
        return 0;
    }
    [self prune];
    if (![self save]) {
        [self reload];
        return 0;   // 写盘失败不当成「添加成功」，UI 会明确提示
    }
    [QKMConfig writeStatus:[NSString stringWithFormat:@"抓到 %ld 条 · %@ · 来源=%@",
        (long)added, [newOnes.firstObject[QKMKeyCode] description], src]];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"QKMRecordsChanged"
        object:nil userInfo:@{@"added": newOnes}];
    return added;
}

- (BOOL)addManualCode:(NSString *)code station:(NSString *)station
                  raw:(NSString *)raw source:(NSString *)source {
    NSString *c = [code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!c.length) return NO;
    [self reload];
    if ([self hasDuplicateCode:c]) return NO;
    NSDictionary *r = @{
        QKMKeyID       : [[NSUUID UUID] UUIDString],
        QKMKeyCode     : c,
        QKMKeyStation  : station.length ? station : @"手动添加",
        QKMKeyCategory : @"手动",
        QKMKeyAddress  : @"",
        QKMKeyRaw      : raw ?: @"",
        QKMKeyDate     : [NSDate date],
        QKMKeyDone     : @NO,
        QKMKeySource   : source ?: @"手动"
    };
    [_records addObject:r];
    [self prune];
    if (![self save]) {
        [self reload];
        return NO;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:@"QKMRecordsChanged"
        object:nil userInfo:@{@"added": @[r]}];
    return YES;
}

/// 3.5.2：丰巢订单详情页捞回来的真实取件信息，补进「待取件」那张卡。
/// 有码了就把 kind 从 reminder 改回 code，卡片直接显示取件码 + 柜机 + 格口。
- (BOOL)mergeLockerDetail:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]]) return NO;
    NSString *code    = [d[@"code"] isKindOfClass:[NSString class]] ? d[@"code"] : nil;
    // 丰巢页面上显示的是「2703 1002」，带空格的写法更贴近用户看到的原文
    if ([d[@"codeDisplay"] isKindOfClass:[NSString class]] && [d[@"codeDisplay"] length])
        code = d[@"codeDisplay"];
    NSString *locker  = [d[@"locker"] isKindOfClass:[NSString class]] ? d[@"locker"] : nil;
    NSString *slot    = [d[@"slot"] isKindOfClass:[NSString class]] ? d[@"slot"] : nil;
    NSString *carrier = [d[@"carrier"] isKindOfClass:[NSString class]] ? d[@"carrier"] : nil;
    NSString *waybill = [d[@"waybill"] isKindOfClass:[NSString class]] ? d[@"waybill"] : nil;
    NSString *inTime  = [d[@"inTime"] isKindOfClass:[NSString class]] ? d[@"inTime"] : nil;
    NSString *phone   = [d[@"staffPhone"] isKindOfClass:[NSString class]] ? d[@"staffPhone"] : nil;
    // 3.5.6：运单号按快递短信标准过一遍（12~16 位数字 / 2~4 字母前缀+数字 / 1Z…），
    // 去空格统一成大写。详情接口里混进来的其它数字（订单号、时间戳之类）不再写进卡片。
    if (waybill.length) {
        NSString *clean = [[waybill stringByReplacingOccurrencesOfString:@" " withString:@""]
                           uppercaseString];
        if (![QKMParser looksLikeWaybill:clean]) {
            [QKMConfig writeStatus:[NSString stringWithFormat:
                @"丰巢详情运单号不符标准，丢弃：%@", waybill]];
            waybill = nil;
        } else {
            waybill = clean;
        }
    }
    if (!code.length && !locker.length && !waybill.length) return NO;

    [self reload];
    NSDate *now = [NSDate date];

    // ① 先找同一取件码 / 同一运单号
    // ② 再找 3 小时内最近一条「待取件」提醒卡
    NSInteger hit = -1;
    for (NSInteger i = 0; i < (NSInteger)_records.count; i++) {
        NSDictionary *r = _records[i];
        if (code.length && [[QKMParser normalizeCode:r[QKMKeyCode] ?: @""]
                             isEqualToString:[QKMParser normalizeCode:code]]) { hit = i; break; }
        if (waybill.length && [r[QKMKeyWaybill] isEqualToString:waybill]) { hit = i; break; }
    }
    if (hit < 0) {
        for (NSInteger i = 0; i < (NSInteger)_records.count; i++) {
            NSDictionary *r = _records[i];
            if (![[self class] isReminder:r]) continue;
            if ([r[QKMKeyDone] boolValue]) continue;
            NSDate *dt = r[QKMKeyDate];
            if ([dt isKindOfClass:[NSDate class]] && [now timeIntervalSinceDate:dt] > 3 * 3600) continue;
            hit = i;
            break;
        }
    }

    if (hit >= 0) {
        NSMutableDictionary *m = [_records[hit] mutableCopy];
        if (code.length)     { m[QKMKeyCode] = code; m[QKMKeyKind] = @"code"; }
        if (locker.length)   { m[QKMKeyLocker] = locker; m[QKMKeyStation] = locker; }
        if (slot.length)       m[QKMKeySlot] = slot;
        if (waybill.length)    m[QKMKeyWaybill] = waybill;
        if (inTime.length)     m[QKMKeyInTime] = inTime;
        if (phone.length)      m[QKMKeyStaffPhone] = phone;
        if (carrier.length)    m[QKMKeyCategory] = carrier;
        if (![m[QKMKeySource] length]) m[QKMKeySource] = @"丰巢";
        m[QKMKeyAddress] = slot.length ? slot : (m[QKMKeyAddress] ?: @"");
        _records[hit] = m;
        [self save];
        [QKMConfig writeStatus:[NSString stringWithFormat:
            @"丰巢详情已回填 · 码=%@ · %@ · %@", code ?: @"—", locker ?: @"—", slot ?: @"—"]];
        return YES;
    }

    if (!code.length) return NO;   // 没有码又没有对应卡片，补一条也没意义
    NSDictionary *r = @{
        QKMKeyID       : [[NSUUID UUID] UUIDString],
        QKMKeyCode     : code,
        QKMKeyStation  : locker.length ? locker : @"丰巢快递柜",
        QKMKeyCategory : carrier.length ? carrier : @"包裹",
        QKMKeyAddress  : slot ?: @"",
        QKMKeyRaw      : @"丰巢订单详情",
        QKMKeyDate     : now,
        QKMKeyDone     : @NO,
        QKMKeySource   : @"丰巢",
        QKMKeyLocker   : locker ?: @"",
        QKMKeySlot     : slot ?: @"",
        QKMKeyWaybill  : waybill ?: @"",
        QKMKeyInTime   : inTime ?: @""
    };
    [_records addObject:r];
    [self prune];
    if (![self save]) { [self reload]; return NO; }
    [QKMConfig writeStatus:[NSString stringWithFormat:@"丰巢详情新增取件码 %@ · %@", code, locker ?: @""]];
    return YES;
}

- (void)setDone:(BOOL)done forID:(NSString *)rid {    [self reload];
    for (NSUInteger i = 0; i < _records.count; i++) {
        NSDictionary *r = _records[i];
        if ([r[QKMKeyID] isEqualToString:rid]) {
            NSMutableDictionary *m = [r mutableCopy];
            m[QKMKeyDone] = @(done);
            _records[i] = m;
            break;
        }
    }
    [self save];
}

- (void)removeID:(NSString *)rid {
    [self reload];
    NSMutableIndexSet *idx = [NSMutableIndexSet indexSet];
    [_records enumerateObjectsUsingBlock:^(NSDictionary *r, NSUInteger i, BOOL *stop) {
        if ([r[QKMKeyID] isEqualToString:rid]) [idx addIndex:i];
    }];
    [_records removeObjectsAtIndexes:idx];
    [self save];
}

- (void)clearDone {
    [self reload];
    NSMutableIndexSet *idx = [NSMutableIndexSet indexSet];
    [_records enumerateObjectsUsingBlock:^(NSDictionary *r, NSUInteger i, BOOL *stop) {
        if ([r[QKMKeyDone] boolValue]) [idx addIndex:i];
    }];
    [_records removeObjectsAtIndexes:idx];
    [self save];
}

- (void)prune {
    NSInteger days = [QKMConfig keepDays];
    NSTimeInterval ttl = MAX(days, 1) * 24 * 3600;
    NSDate *cutoff = [NSDate dateWithTimeIntervalSinceNow:-ttl];
    NSMutableIndexSet *idx = [NSMutableIndexSet indexSet];
    [_records enumerateObjectsUsingBlock:^(NSDictionary *r, NSUInteger i, BOOL *stop) {
        NSDate *d = r[QKMKeyDate];
        if (![d isKindOfClass:[NSDate class]] || [d compare:cutoff] == NSOrderedAscending) [idx addIndex:i];
    }];
    [_records removeObjectsAtIndexes:idx];
    if (_records.count > 300) {
        NSArray *sorted = [self records];
        [_records setArray:[sorted subarrayWithRange:NSMakeRange(0, 300)]];
    }
}

@end
