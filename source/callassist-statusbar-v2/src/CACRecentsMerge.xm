//
//  CACRecentsMerge.xm
//  最近通话「同号码跨时间归纳」 v0.9.230
//
//  参考文档：同号码跨时间通话归纳与录音详情实现.md
//  ★ 只做展示层归纳：不合并音频、不改 CallHistoryDB、不删系统记录。
//  ★ v0.9.230 关键改动：
//    0.9.226~229 是在 viewWillAppear 里把 `recentCalls` 换成过滤后的数组，
//    于是「系统一刷新列表（来电 / callhistoryd 推送）就退回 20 行，必须点进详情
//    再退出来才重新合并」；而且在系统的 performBatchUpdates 里 reloadData
//    会让表的行数和数据源对不上 → MobilePhone 两次 SIGABRT（_endCellAnimations）。
//    现在改成 **hook setRecentCalls:**：系统每次塞数据进来就当场过滤，模型永远
//    是过滤后的，行数天然一致，不再需要自己 reloadData，也不会再崩。
//    `summaries` 仍然是原生 CHRecentCall 对象（日期/时长/类型不会错位）。
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <math.h>
#import <sqlite3.h>
#import <Contacts/Contacts.h>
#import "CACPrefs.h"
#import "CACRecentsMerge.h"

static NSString *const kMREnabledKey = @"recentsMerge";
/// ★ v0.9.294：悬浮底栏开启时，「最近通话」面板是悬浮底栏自己的展示面，
///   只认悬浮底栏设置页里的开关；关掉悬浮底栏后才回到通话录音设置里的 recentsMerge。
static NSString *const kMRSuspendEnabledKey = @"suspendMergeRecents";

static const void *kMRFullKey     = &kMRFullKey;      // 系统给的完整 recentCalls
static const void *kMRFilteredKey = &kMRFilteredKey;  // 详情用的合并结果
static const void *kMRLastFilteredKey = &kMRLastFilteredKey; // 上一次写回系统的过滤结果

static __weak id gMRRecentsVC = nil;
static BOOL gMRBypass = NO;   // 开关切换时用于把完整列表写回去
static BOOL gMRInBatch = NO;  // 正在系统的 performBatchUpdates 里
static void CACMRReloadTable(id vc);
static void CACMREnsureFiltered(id vc);

#pragma mark - 日志

static void CACMRLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [merge] %@\n", [NSDate date], msg ?: @""];
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
        for (NSString *p in @[@"/var/mobile/Library/Preferences/cac_merge.log",
                              [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-merge.log"]]) {
            @try {
                NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
                if (fh) { [fh seekToEndOfFile]; [fh writeData:d]; [fh closeFile]; }
                else { [d writeToFile:p atomically:YES]; }
            } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}
}

static BOOL CACMREnabled(void) {
    if ([CACPrefs boolForKey:@"suspendBar" def:YES])
        return [CACPrefs boolForKey:kMRSuspendEnabledKey def:YES];
    return [CACPrefs boolForKey:kMREnabledKey def:YES];
}

#pragma mark - 取值工具（键名以真机实测为准）

static id CACMRValue(id obj, NSArray<NSString *> *keys) {
    if (!obj) return nil;
    for (NSString *k in keys) {
        @try {
            id v = [obj valueForKey:k];
            if (v && ![v isKindOfClass:[NSNull class]]) return v;
        } @catch (NSException *e) {}
    }
    return nil;
}

static NSString *CACMRDigitsOf(NSString *v);

static NSDate *CACMRDateOf(id occ) {
    id d = CACMRValue(occ, @[ @"kCHCallOccurrenceDateKey", @"date", @"callDate", @"startDate" ]);
    return [d isKindOfClass:[NSDate class]] ? (NSDate *)d : nil;
}

static NSArray *CACMROccurrencesOf(id call) {
    if (!call) return nil;
    id occs = nil;
    @try { occs = [call valueForKey:@"callOccurrences"]; } @catch (NSException *e) {}
    return [occs isKindOfClass:[NSArray class]] ? (NSArray *)occs : nil;
}

static NSDate *CACMRNewestDateOf(id call) {
    NSDate *best = CACMRDateOf(call);
    for (id o in CACMROccurrencesOf(call) ?: @[]) {
        NSDate *d = CACMRDateOf(o);
        if (!d) continue;
        if (!best || [d compare:best] == NSOrderedDescending) best = d;
    }
    return best;
}

static NSString *CACMRShortTime(NSDate *d) {
    if (![d isKindOfClass:[NSDate class]]) return @"?";
    static NSDateFormatter *f = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"MM-dd HH:mm:ss";
    });
    return [f stringFromDate:d];
}

static NSString *CACMRTextOfView(UIView *v) {
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:[UILabel class]]) {
        NSString *t = [(UILabel *)v text];
        if (t.length) [out addObject:t];
    }
    for (UIView *sub in v.subviews) {
        NSString *t = CACMRTextOfView(sub);
        if (t.length) [out addObject:t];
    }
    return [out componentsJoinedByString:@"|"];
}

/// 模型写完以后，强制在主线程把表刷一遍：
/// `setRecentCalls:` 有可能是在 PHRecentsController 的串行队列上被调用的，
/// 那样系统自己那次 reload 不保证落在主线程，屏幕上就会留着旧顺序的单元
/// —— 点第 1 行拿到的却是第 2 行的号（用户看到的「点 A 显示 B」）。
static NSArray *CACMRRecentCallsFromVC(id vc);

/// v0.9.248：系统的批量更新异常会把表留在「模型有 5 行、界面一行不画」的坏状态。
/// 这里做一次自检：行数对不上就整表重画。
static void CACMRHealTableIfEmpty(id vc) {
    if (!vc) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UITableView *tv = nil;
        @try { tv = [vc valueForKey:@"tableView"]; } @catch (NSException *e) {}
        if (![tv isKindOfClass:[UITableView class]]) return;
        NSArray *rc = CACMRRecentCallsFromVC(vc);
        NSInteger shown = 0;
        NSInteger sections = [tv numberOfSections];
        for (NSInteger i = 0; i < sections; i++) shown += [tv numberOfRowsInSection:i];
        NSInteger want = (NSInteger)rc.count;
        if (want > 0 && shown != want) {
            CACMRLog(@"空表自愈 显示 %ld 行 / 模型 %ld 行 → 整表刷新", (long)shown, (long)want);
            [tv reloadData];
        }
    });
}

__attribute__((unused)) static void CACMRReloadTableMain(id vc) {
    if (!vc) return;
    void (^blk)(void) = ^{
        UITableView *tv = nil;
        @try { tv = [vc valueForKey:@"tableView"]; } @catch (NSException *e) {}
        if ([tv isKindOfClass:[UITableView class]]) [tv reloadData];
    };
    // 一律异步丢回主队列：直接同步 reload 有可能正处在 setRecentCalls: 的调用栈里，
    // 会和系统自己的更新撞在一起。
    dispatch_async(dispatch_get_main_queue(), blk);
}

#pragma mark - 号码分组键

/// 只按「规范化 handle」分组，不按显示姓名/号码尾数模糊合并。
static NSString *CACMRGroupKey(id call) {
    if (!call) return nil;
    id handles = nil;
    @try { handles = [call valueForKey:@"remoteParticipantHandles"]; } @catch (NSException *e) {}
    if (!handles) @try { handles = [call valueForKey:@"handles"]; } @catch (NSException *e) {}
    if ([handles respondsToSelector:@selector(allObjects)]) handles = [handles allObjects];
    if (![handles isKindOfClass:[NSArray class]] || ![handles count]) return nil;

    NSMutableSet *distinct = [NSMutableSet set];
    for (id h in (NSArray *)handles) {
        NSString *v = nil;
        @try { v = [h valueForKey:@"normalizedValue"]; } @catch (NSException *e) {}
        if (![v isKindOfClass:[NSString class]] || !v.length)
            @try { v = [h valueForKey:@"value"]; } @catch (NSException *e) {}
        if (![v isKindOfClass:[NSString class]] || !v.length) continue;

        NSString *t = nil;
        @try { t = [h valueForKey:@"handleType"]; } @catch (NSException *e) {}
        if (![t isKindOfClass:[NSString class]] || !t.length)
            @try { t = [h valueForKey:@"type"]; } @catch (NSException *e) {}
        if (![t isKindOfClass:[NSString class]] || !t.length) t = @"-";

        // ★ v0.9.236：+86 86138… 138… 这几种写法要归到同一组，
        //   否则旧记录和新记录会被当成两个号码，详情只显示其中一通。
        NSMutableString *digits = [NSMutableString string];
        for (NSUInteger i = 0; i < v.length; i++) {
            unichar c = [v characterAtIndex:i];
            if (c >= '0' && c <= '9') [digits appendFormat:@"%C", c];
        }
        NSString *norm = v;
        if (digits.length >= 5) {
            if (digits.length == 13 && [digits hasPrefix:@"86"])
                norm = [digits substringFromIndex:2];
            else
                norm = digits;
        }
        [distinct addObject:[NSString stringWithFormat:@"%@:%@", t, norm]];
    }
    // 多个完全不同的 handle 不合并（避免把「同一联系人多个号码」误并）
    if (distinct.count != 1) return nil;
    return [distinct anyObject];
}

#pragma mark - 联系人归组（v0.9.288）

/// 一个 CHRecentCall 上所有 handle 的原始值。
/// 微信/第三方 VoIP 的 handle 是业务 ID（如 zhaojuan772886768），不是电话号码，
/// 所以「同号码」永远分不到一组，用户就会看到同一个人两行（微信一行、电话一行）。
static NSArray<NSString *> *CACMRHandleValues(id call) {
    if (!call) return @[];
    id handles = nil;
    @try { handles = [call valueForKey:@"remoteParticipantHandles"]; } @catch (NSException *e) {}
    if (!handles) @try { handles = [call valueForKey:@"handles"]; } @catch (NSException *e) {}
    if ([handles respondsToSelector:@selector(allObjects)]) handles = [handles allObjects];
    if (![handles isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (id h in (NSArray *)handles) {
        NSString *v = nil;
        @try { v = [h valueForKey:@"normalizedValue"]; } @catch (NSException *e) {}
        if (![v isKindOfClass:[NSString class]] || !v.length)
            @try { v = [h valueForKey:@"value"]; } @catch (NSException *e) {}
        if ([v isKindOfClass:[NSString class]] && v.length && ![out containsObject:v]) [out addObject:v];
    }
    return out;
}

/// 系统已经算好的显示名（通讯录匹配结果）；取不到就 nil。
static NSString *CACMRNameOf(id call) {
    id v = CACMRValue(call, @[ @"name", @"displayName", @"contactName", @"cachedName" ]);
    if (![v isKindOfClass:[NSString class]]) return nil;
    NSString *t = [v stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return t.length ? t : nil;
}

static BOOL CACMRAllDigits(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || !s.length) return NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c >= '0' && c <= '9') continue;
        if (c == '+' || c == '-' || c == ' ' || c == '(' || c == ')') continue;
        return NO;
    }
    return YES;
}

/// 微信 / 第三方 VoIP：服务商标识不是苹果电话栈，或 handle 不是号码。
static BOOL CACMRIsVoIP(id call) {
    NSString *svc = nil;
    @try { svc = [call valueForKey:@"serviceProvider"]; } @catch (NSException *e) {}
    if (![svc isKindOfClass:[NSString class]] || !svc.length)
        svc = CACMRValue(call, @[ @"kCHCallOccurrenceServiceProviderKey" ]);
    if ([svc isKindOfClass:[NSString class]] && svc.length) {
        if ([svc containsString:@"Telephony"] || [svc containsString:@"apple"]) return NO;
        return YES;
    }
    // 没服务商字段：handle 里没有任何号码 → 当作 VoIP
    for (NSString *v in CACMRHandleValues(call)) {
        if (CACMRAllDigits(v) && CACMRDigitsOf(v).length >= 5) return NO;
    }
    return YES;
}

static NSSet<NSString *> *CACMRContactIDsForCall(id call, BOOL voip, NSString *name);

/// 归组：同号码一组；VoIP 行允许按「同一个显示名」并到已有的电话组里。
/// 只允许 VoIP 参与按名字合并 —— 两个不同号码的同名联系人不会被并掉。
static NSMutableArray<NSMutableDictionary *> *CACMRBuildGroups(NSArray *calls) {
    NSMutableArray *groups = [NSMutableArray array];
    for (id c in calls) {
        NSString *hk = CACMRGroupKey(c);
        NSString *nm = CACMRNameOf(c);
        BOOL voip = CACMRIsVoIP(c);
        NSSet *cids = CACMRContactIDsForCall(c, voip, nm);
        if (voip) {
            static NSInteger sVoipLog = 0;
            if (sVoipLog < 8) {
                sVoipLog++;
                CACMRLog(@"VoIP 行 num=%@ name=%@ cids=%lu",
                         [CACMRHandleValues(c) firstObject] ?: @"?", nm ?: @"-",
                         (unsigned long)cids.count);
            }
        }
        NSMutableDictionary *hit = nil;
        for (NSMutableDictionary *g in groups) {
            NSSet *keys = g[@"keys"];
            if (hk.length && [keys containsObject:hk]) { hit = g; break; }
            // ① 通讯录身份相交（最可靠）：微信行的名字命中同一个人，
            //    而这个人正好拥有电话行的号码 → 同一个人。
            //    ★ 两个方向都要判：微信行可能排在电话行后面（列表按时间倒序），
            //      只判「当前行是 VoIP」的话，先建组的那条永远等不到合并。
            BOOL gvoip = [g[@"voip"] boolValue];
            if (cids.count && [g[@"cids"] intersectsSet:cids] && (voip || gvoip)) {
                static NSInteger sContactMergeLog = 0;
                if (sContactMergeLog < 12) {
                    sContactMergeLog++;
                    NSMutableSet *common = [(NSSet *)g[@"cids"] mutableCopy];
                    [common intersectSet:cids];
                    CACMRLog(@"按联系人合并：%@(%d) ↔ %@(%d) 共同联系人=%lu",
                             nm ?: @"?", (int)voip, g[@"name"] ?: @"?", (int)gvoip,
                             (unsigned long)common.count);
                }
                hit = g; break;
            }
            // ② 索引还没建好时的兜底：同一显示名 + 其中一条是 VoIP
            NSString *gn = g[@"name"];
            if (nm.length && gn.length && [gn isEqualToString:nm]
                && (voip || [g[@"voip"] boolValue])) { hit = g; break; }
        }
        if (!hit) {
            hit = [@{
                @"keys"  : [NSMutableSet set],
                @"calls" : [NSMutableArray array],
                @"cids"  : [NSMutableSet set],
                @"voip"  : @(voip),
            } mutableCopy];
            [groups addObject:hit];
        }
        if (hk.length) [hit[@"keys"] addObject:hk];
        if (voip) hit[@"voip"] = @YES;
        if (nm.length && !hit[@"name"]) hit[@"name"] = nm;
        if (cids.count) {
            NSMutableSet *all = hit[@"cids"];
            if (!all) { all = [NSMutableSet set]; hit[@"cids"] = all; }
            [all unionSet:cids];
        }
        [hit[@"calls"] addObject:c];
    }
    return groups;
}

#pragma mark - 通讯录索引（按「人」归组）

// 号码后 9 位 → 联系人 identifier 集合；姓名 → identifier 集合。
// 电话行和微信行都要落到「同一个人」上，只靠名字不可靠：
// 真机上 18233581661 同时存在于「媳妇 / Amazing / 娟 赵」三张卡片里，
// 系统给 CHRecentCall.name 的是别的名字（日志里是「亲爱」），名字永远对不上。
static NSDictionary<NSString *, NSSet<NSString *> *> *gMRCIdsByDigits = nil;
static NSDictionary<NSString *, NSSet<NSString *> *> *gMRCIdsByName   = nil;
static BOOL gMRCIndexLoading = NO;
static BOOL gMRCIndexReady   = NO;

static NSString *CACMRNameKey(NSString *s) {
    if (![s isKindOfClass:[NSString class]]) return nil;
    NSMutableString *d = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == ' ' || c == '\t' || c == '\n' || c == '-') continue;
        [d appendFormat:@"%C", c];
    }
    return d.length ? d : nil;
}

static NSString *CACMRDigitsTail(NSString *v) {
    NSString *d = CACMRDigitsOf(v);
    if (d.length < 7) return nil;
    return d.length > 9 ? [d substringFromIndex:d.length - 9] : d;
}

static void CACMRAddToMap(NSMutableDictionary *map, NSString *key, NSString *cid) {
    if (!key.length || !cid.length) return;
    NSMutableSet *set = map[key];
    if (!set) { set = [NSMutableSet set]; map[key] = set; }
    [set addObject:cid];
}

/// 后台构建一次（1943 张卡片实测 < 200ms）。失败就保持空表，退回按名字匹配。
static void CACMRLoadContactsIndex(void) {
    if (gMRCIndexReady || gMRCIndexLoading) return;
    gMRCIndexLoading = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableDictionary *byDigits = [NSMutableDictionary dictionary];
        NSMutableDictionary *byName   = [NSMutableDictionary dictionary];
        @try {
            CNContactStore *store = [CNContactStore new];
            NSArray *keys = @[ CNContactIdentifierKey, CNContactGivenNameKey,
                               CNContactMiddleNameKey, CNContactFamilyNameKey,
                               CNContactNicknameKey, CNContactOrganizationNameKey,
                               CNContactPhoneNumbersKey ];
            CNContactFetchRequest *req = [[CNContactFetchRequest alloc] initWithKeysToFetch:keys];
            req.mutableObjects = NO;
            [store enumerateContactsWithFetchRequest:req error:NULL
                                          usingBlock:^(CNContact *c, BOOL *stop) {
                (void)stop;
                NSString *cid = c.identifier;
                if (!cid.length) return;
                for (CNLabeledValue<CNPhoneNumber *> *p in c.phoneNumbers) {
                    CACMRAddToMap(byDigits, CACMRDigitsTail(p.value.stringValue), cid);
                }
                // 姓名各种拼法都挂上：列表里显示的可能是「媳妇」「娟 赵」「赵娟」
                NSArray *parts = @[ c.givenName ?: @"", c.middleName ?: @"", c.familyName ?: @"" ];
                NSMutableString *full = [NSMutableString string];
                for (NSString *x in parts) if (x.length) [full appendString:x];
                for (NSString *n in @[ full, c.nickname ?: @"", c.organizationName ?: @"" ]) {
                    CACMRAddToMap(byName, CACMRNameKey(n), cid);
                }
                if (c.familyName.length && c.givenName.length) {
                    CACMRAddToMap(byName, CACMRNameKey([NSString stringWithFormat:@"%@%@",
                                                        c.familyName, c.givenName]), cid);
                }
            }];
        } @catch (NSException *e) {
            CACMRLog(@"通讯录索引失败 %@", e.reason ?: @"?");
        }
        gMRCIdsByDigits = byDigits.count ? byDigits : nil;
        gMRCIdsByName   = byName.count ? byName : nil;
        gMRCIndexReady  = YES;
        gMRCIndexLoading = NO;
        CACMRLog(@"通讯录索引就绪 号码=%lu 姓名=%lu",
                 (unsigned long)byDigits.count, (unsigned long)byName.count);
        dispatch_async(dispatch_get_main_queue(), ^{
            id vc = gMRRecentsVC;
            if (!vc) return;
            CACMREnsureFiltered(vc);
            CACMRReloadTable(vc);
        });
    });
}

static NSSet<NSString *> *CACMRContactIDsForCall(id call, BOOL voip, NSString *name) {
    if (!gMRCIndexReady) return nil;
    NSMutableSet *out = [NSMutableSet set];
    for (NSString *h in CACMRHandleValues(call)) {
        NSString *tail = CACMRDigitsTail(h);
        if (!tail) continue;
        NSSet *s = gMRCIdsByDigits[tail];
        if (s) [out unionSet:s];
    }
    if (voip) {
        NSString *nk = CACMRNameKey(name);
        NSSet *s = nk ? gMRCIdsByName[nk] : nil;
        if (s) [out unionSet:s];
    }
    return out.count ? out : nil;
}

/// 指针身份比较（CHRecentCall 的 isEqual 不可靠）
static BOOL CACMRContainsIdentical(NSArray *arr, id obj) {
    for (id x in arr) if (x == obj) return YES;
    return NO;
}

#pragma mark - 全量通话记录（只读 CallHistoryDB）

// 这些实现排在文件后面（增量合并 / 详情注入 两节），这里先声明。
static NSDate *CACMRNewestDateOf(id call);
static NSString *CACMRUUIDOf(id call);
static NSArray *CACMRMergedCalls(id vc, id call);
static void RBReadBoolValueLocal(id obj, NSString *key, BOOL *out);
static id CACMRFindRecentsVC(void);
static void CACMRForceRefresh(id vc);

static NSObject *gMRMapLock = nil;
static NSObject *CACMRMapLock(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ gMRMapLock = [NSObject new]; });
    return gMRMapLock;
}

/// ★ v0.9.242：详情页「只显示一行」的根因（真机 frida 实测）：
///   `PHRecentCallDetailsView` 的行来自 `_recentCall.callOccurrences`
///   （每行一个 occurrence 字典），**不是** `summaries`。
///   我们以前只把 summaries 塞成 N 通，视图照样只按 _recentCall 的 1 个
///   occurrence 建 1 行 —— 所以用户点进去只看到最新那一通。
///   现在：进详情前把 `_recentCall` 换成副本，并把它的 callOccurrences
///   换成「这个号码的全部记录（数据库 + 内存里还没落库的）」，
///   原生视图就会一次性把每一通都画出来（含未接/已取消/接通/录音）。
static NSString *const kCACMRDBPath = @"/var/mobile/Library/CallHistoryDB/CallHistory.storedata";

static NSString *CACMRHandleValue(id call) {
    if (!call) return nil;
    id handles = nil;
    @try { handles = [call valueForKey:@"remoteParticipantHandles"]; } @catch (NSException *e) {}
    if ([handles respondsToSelector:@selector(allObjects)]) handles = [handles allObjects];
    if (![handles isKindOfClass:[NSArray class]] || ![(NSArray *)handles count]) return nil;
    id h = [(NSArray *)handles firstObject];
    NSString *v = nil;
    @try { v = [h valueForKey:@"normalizedValue"]; } @catch (NSException *e) {}
    if (![v isKindOfClass:[NSString class]] || !v.length)
        @try { v = [h valueForKey:@"value"]; } @catch (NSException *e) {}
    return [v isKindOfClass:[NSString class]] ? v : nil;
}

/// 库里最新一条的时间（诊断列表是否落后于数据库）
static NSDate *CACMRDBNewestDate(void) {
    sqlite3 *db = NULL;
    NSDate *out = nil;
    if (sqlite3_open_v2(kCACMRDBPath.UTF8String, &db, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) {
        if (db) sqlite3_close(db);
        return nil;
    }
    sqlite3_busy_timeout(db, 300);
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(db, "SELECT MAX(ZDATE) FROM ZCALLRECORD", -1, &st, NULL) == SQLITE_OK) {
        if (sqlite3_step(st) == SQLITE_ROW) {
            double t = sqlite3_column_double(st, 0);
            if (t > 0) out = [NSDate dateWithTimeIntervalSinceReferenceDate:t];
        }
        sqlite3_finalize(st);
    }
    sqlite3_close(db);
    return out;
}

static NSString *CACMRDigitsOf(NSString *v) {
    if (![v isKindOfClass:[NSString class]]) return nil;
    NSMutableString *d = [NSMutableString string];
    for (NSUInteger i = 0; i < v.length; i++) {
        unichar c = [v characterAtIndex:i];
        if (c >= '0' && c <= '9') [d appendFormat:@"%C", c];
    }
    // ★ v0.9.249：阈值从 13 降到 12。本地固话 02566834941 只有 11 位，
    //   加上国家码是 12 位（+862566834941），原来卡在 >=13 → 86 没被剥掉，
    //   查库时拿 862566834941 去比对，一条都命中不了。
    if (d.length >= 12 && [d hasPrefix:@"0086"]) d = [[d substringFromIndex:4] mutableCopy];
    else if (d.length >= 12 && [d hasPrefix:@"86"]) d = [[d substringFromIndex:2] mutableCopy];
    return d.length >= 3 ? d : nil;
}

/// 号码归一（只用于「这条记录是不是这个号码」的判定）：
/// 去非数字 → 去 0086 / 86 国家码 → 去前导 0。
/// CallKit 给的是 +862137514426，库里存的是 02137514426，
/// 只有归一后比较才能对上。
static NSString *CACMRCanonNumber(NSString *v) {
    if (![v isKindOfClass:[NSString class]] || v.length == 0) return @"";
    NSMutableString *d = [NSMutableString string];
    for (NSUInteger i = 0; i < v.length; i++) {
        unichar c = [v characterAtIndex:i];
        if (c >= '0' && c <= '9') [d appendFormat:@"%C", c];
    }
    if ([d hasPrefix:@"0086"] && d.length > 4) [d deleteCharactersInRange:NSMakeRange(0, 4)];
    else if ([d hasPrefix:@"86"] && d.length >= 12) [d deleteCharactersInRange:NSMakeRange(0, 2)];
    if ([d hasPrefix:@"0"] && d.length > 2) [d deleteCharactersInRange:NSMakeRange(0, 1)];
    return d;
}

static BOOL CACMRNumberSame(NSString *a, NSString *b) {
    NSString *ca = CACMRCanonNumber(a), *cb = CACMRCanonNumber(b);
    if (ca.length < 5 || cb.length < 5) return NO;
    if ([ca isEqualToString:cb]) return YES;
    // 归一后还不等（例如一方多存了局号前缀），只认后 9 位，避免误配短号
    if (ca.length >= 9 && cb.length >= 9) {
        return [[ca substringFromIndex:ca.length - 9] isEqualToString:
                [cb substringFromIndex:cb.length - 9]];
    }
    return NO;
}

/// 号码是否属于这组（含 +86 / 前导 0 等写法差异）。
/// ★ 只在「两边都是纯号码」时才做归一比较：VoIP 的业务 ID 里也带数字，
///   拿后 9 位去比会把 zhaojuan772886768 误配成某个号码。
static BOOL CACMRAddressMatches(NSString *addr, NSArray<NSString *> *handles) {
    if (![addr isKindOfClass:[NSString class]] || !addr.length) return NO;
    for (NSString *h in handles) {
        if (![h isKindOfClass:[NSString class]] || !h.length) continue;
        if ([addr caseInsensitiveCompare:h] == NSOrderedSame) return YES;
        if (CACMRAllDigits(addr) && CACMRAllDigits(h) && CACMRNumberSame(addr, h)) return YES;
    }
    return NO;
}

/// 读库（只读）。传入整组的 handle（电话 + VoIP 业务 ID），一次扫出来。
/// 返回 @{date,duration,uuid,status,service,verification,number}
///
/// ★ v0.9.288：以前只按「当前这一行的号码」精确查询，于是「微信音频」和
///   「电话」虽然归成了一组，详情里却只看得到其中一种。现在按整组 handle 取，
///   合并行的详情才是完整的（用户要求：记录与录音都不能丢）。
static NSArray<NSDictionary *> *CACMRDBRecords(NSArray<NSString *> *handles) {
    if (!handles.count) return @[];
    sqlite3 *db = NULL;
    NSMutableArray *out = [NSMutableArray array];
    @try {
        if (sqlite3_open_v2(kCACMRDBPath.UTF8String, &db, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) {
            CACMRLog(@"详情读库失败：open %s", db ? sqlite3_errmsg(db) : "?");
            return @[];
        }
        sqlite3_busy_timeout(db, 400);
        const char *sql =
            "SELECT ZDATE,ZDURATION,ZORIGINATED,ZANSWERED,ZUNIQUE_ID,ZSERVICE_PROVIDER,"
            "ZCALLTYPE,ZVERIFICATIONSTATUS,ZADDRESS FROM ZCALLRECORD "
            "ORDER BY ZDATE DESC LIMIT 1200";
        sqlite3_stmt *st = NULL;
        if (sqlite3_prepare_v2(db, sql, -1, &st, NULL) != SQLITE_OK) {
            CACMRLog(@"详情读库 prepare 失败：%s", sqlite3_errmsg(db));
            return @[];
        }
        while (sqlite3_step(st) == SQLITE_ROW) {
            const char *addr = (const char *)sqlite3_column_text(st, 8);
            NSString *a = addr ? [NSString stringWithUTF8String:addr] : nil;
            if (!CACMRAddressMatches(a, handles)) continue;
            double t = sqlite3_column_double(st, 0);
            double dur = sqlite3_column_double(st, 1);
            int orig = sqlite3_column_int(st, 2);
            int ans = sqlite3_column_int(st, 3);
            const char *uid = (const char *)sqlite3_column_text(st, 4);
            const char *svc = (const char *)sqlite3_column_text(st, 5);
            int ctype = sqlite3_column_int(st, 6);
            int verif = sqlite3_column_int(st, 7);
            NSDate *date = [NSDate dateWithTimeIntervalSinceReferenceDate:t];
            // CHCallStatus：2=去电已接通 4=来电已接通 8=未接 16=已取消
            NSInteger status = 0;
            BOOL connected = (ans != 0) || (dur > 0.5);
            if (orig) status = connected ? 2 : 16;
            else      status = connected ? 4 : 8;
            NSString *uuid = uid ? [NSString stringWithUTF8String:uid] : nil;
            if (!uuid.length)
                uuid = [NSString stringWithFormat:@"cac-db-%@@%.0f", a ?: handles.firstObject, t];
            [out addObject:@{
                @"date": date,
                @"duration": @(dur),
                @"uuid": uuid,
                @"status": @(status),
                @"service": svc ? [NSString stringWithUTF8String:svc] : @"com.apple.Telephony",
                @"verification": @(verif),
                @"callType": @(ctype),
                @"number": a ?: (handles.firstObject ?: @""),
            }];
        }
        sqlite3_finalize(st);
    } @catch (NSException *e) {
        CACMRLog(@"详情读库异常 %@", e.reason ?: @"?");
    } @finally {
        if (db) sqlite3_close(db);
    }
    return out;
}

static NSMutableDictionary *gMRRecordByUUID = nil;

static void CACMRRememberRecords(NSArray<NSDictionary *> *rows) {
    @synchronized (CACMRMapLock()) {
        if (!gMRRecordByUUID) gMRRecordByUUID = [NSMutableDictionary dictionary];
        if (gMRRecordByUUID.count > 3000) [gMRRecordByUUID removeAllObjects];
        for (NSDictionary *r in rows) {
            NSString *u = r[@"uuid"];
            if ([u isKindOfClass:[NSString class]] && u.length) gMRRecordByUUID[u] = r;
        }
    }
}

/// 详情行（DB 记录）查询：给行内播放条按时间/号码找录音用。
NSDictionary *CACMRRecordForUUID(NSString *uuid) {
    if (![uuid isKindOfClass:[NSString class]] || !uuid.length) return nil;
    @synchronized (CACMRMapLock()) {
        return gMRRecordByUUID[uuid];
    }
}

/// ★ v0.9.297：按时间 + 号码查这条通话在库里的记录。
///   详情页只有一通电话时不会走合并，也就拿不到 occurrence uuid，原生行时长是空的。
NSDictionary *CACMRRecordForCall(id call) {
    if (!call) return nil;
    NSString *u = CACMRUUIDOf(call);
    NSDictionary *cached = CACMRRecordForUUID(u);
    if (cached) return cached;

    NSDate *d = CACMRNewestDateOf(call);
    NSString *num = CACMRHandleValue(call);
    if (![d isKindOfClass:[NSDate class]] || !num.length) return nil;

    NSArray *rows = CACMRDBRecords(@[ num ]);
    NSDictionary *best = nil;
    double bestDt = 90.0;                 // 与补名一致：±90s
    for (NSDictionary *r in rows) {
        NSDate *rd = r[@"date"];
        if (![rd isKindOfClass:[NSDate class]]) continue;
        double dt = fabs([rd timeIntervalSinceDate:d]);
        if (dt < bestDt) { bestDt = dt; best = r; }
    }
    if (best) CACMRRememberRecords(@[ best ]);
    return best;
}

/// occurrence 字典的键与真机 `_recentCall.callOccurrences[0]` 完全一致（frida 抓的 9 个键）。
static NSDictionary *CACMRDictFromRecord(NSDictionary *r) {
    return @{
        @"kCHCallOccurrenceDateKey": r[@"date"] ?: [NSDate date],
        @"kCHCallOccurrenceUniqueIdKey": r[@"uuid"] ?: [[NSUUID UUID] UUIDString],
        @"kCHCallOccurrenceDurationKey": r[@"duration"] ?: @0,
        @"kCHCallOccurrenceCallStatusKey": r[@"status"] ?: @0,
        @"kCHCallOccurrenceCallTypeKey": @([r[@"callType"] integerValue] > 0 ? [r[@"callType"] integerValue] : 1),
        @"kCHCallOccurrenceMediaTypeKey": @1,
        @"kCHCallOccurrenceTTYTypeKey": @0,
        @"kCHCallOccurrenceVerificationStatusKey": r[@"verification"] ?: @0,
        @"kCHCallOccurrenceServiceProviderKey": r[@"service"] ?: @"com.apple.Telephony",
    };
}

static void RBReadBoolValueLocal(id obj, NSString *key, BOOL *out) {
    if (!obj || !key.length || !out) return;
    id v = nil;
    @try { v = [obj valueForKey:key]; } @catch (NSException *e) { return; }
    if ([v isKindOfClass:[NSNumber class]]) *out = [(NSNumber *)v boolValue];
}

/// 内存里的 CHRecentCall（还没写进数据库 / 库读失败时的兜底）
static NSDictionary *CACMRDictFromCall(id c) {
    NSDate *d = CACMRNewestDateOf(c) ?: [NSDate date];
    double dur = 0;
    id dv = nil;
    @try { dv = [c valueForKey:@"duration"]; } @catch (NSException *e) {}
    if ([dv respondsToSelector:@selector(doubleValue)]) dur = [dv doubleValue];
    BOOL orig = NO, ans = NO;
    RBReadBoolValueLocal(c, @"mobileOriginated", &orig);
    if (!orig) RBReadBoolValueLocal(c, @"originated", &orig);
    RBReadBoolValueLocal(c, @"answered", &ans);
    NSInteger status = orig ? ((ans || dur > 0.5) ? 2 : 16) : ((ans || dur > 0.5) ? 4 : 8);
    return CACMRDictFromRecord(@{
        @"date": d,
        @"duration": @(dur),
        @"uuid": CACMRUUIDOf(c) ?: [[NSUUID UUID] UUIDString],
        @"status": @(status),
        @"callType": @1,
        @"verification": @0,
        @"service": @"com.apple.Telephony",
        @"number": CACMRHandleValue(c) ?: @"",
    });
}

static const void *kMRDetailOccKey = &kMRDetailOccKey;
static const void *kMRPreparedKey  = &kMRPreparedKey;
static const void *kMRRowCountKey  = &kMRRowCountKey;

/// 进详情前：把这一通换成「副本 + 全部 occurrence」。
/// 真机验证：视图行数 == callOccurrences 条数，改 summaries 无效。
static id CACMRPrepareDetailCall(id call, id detailsView) {
    if (!call || !CACMREnabled()) return call;
    @try {
        id vc = CACMRFindRecentsVC();
        NSArray *merged = CACMRMergedCalls(vc, call);
        NSString *raw = CACMRHandleValue(call);
        // ★ v0.9.288：把整组的 handle（电话 + 微信业务 ID）都拿去查库，
        //   合并行的详情才包含两种通话；否则「微信一行、电话一行」合起来后
        //   详情只剩其中一边，用户会觉得记录丢了。
        NSMutableArray<NSString *> *handles = [NSMutableArray array];
        if (raw.length) [handles addObject:raw];
        for (id c in merged ?: @[]) {
            for (NSString *h in CACMRHandleValues(c)) {
                if (![handles containsObject:h]) [handles addObject:h];
            }
        }
        NSArray *rows = CACMRDBRecords(handles);
        CACMRRememberRecords(rows);

        NSMutableArray *dicts = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        for (NSDictionary *r in rows) {
            [dicts addObject:CACMRDictFromRecord(r)];
            NSString *u = r[@"uuid"];
            if ([u isKindOfClass:[NSString class]]) [seen addObject:u];
        }
        for (id c in merged ?: @[]) {
            NSString *u = CACMRUUIDOf(c);
            if (u.length && [seen containsObject:u]) continue;
            [dicts addObject:CACMRDictFromCall(c)];
            if (u.length) [seen addObject:u];
        }
        if (dicts.count < 2) return call;

        [dicts sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            NSDate *da = a[@"kCHCallOccurrenceDateKey"], *db = b[@"kCHCallOccurrenceDateKey"];
            if (![da isKindOfClass:[NSDate class]]) return NSOrderedDescending;
            if (![db isKindOfClass:[NSDate class]]) return NSOrderedAscending;
            return [db compare:da];   // 新的在最上面
        }];

        id cp = [call copy];
        Ivar iv = class_getInstanceVariable([cp class], "_callOccurrences");
        if (!iv) iv = class_getInstanceVariable(object_getClass(cp), "_callOccurrences");
        if (!iv) { CACMRLog(@"详情预备：%@ 没有 _callOccurrences", NSStringFromClass([cp class])); return call; }
        object_setIvar(cp, iv, dicts);
        objc_setAssociatedObject(cp, kMRDetailOccKey, dicts, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(detailsView, kMRPreparedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(detailsView, kMRRowCountKey, @(dicts.count), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        // 一次性把「系统原生 occurrence」的真实结构打进日志：
        // 键名对不对、元素是字典还是对象，一看就知道，别再靠猜。
        static BOOL dumpedOcc = NO;
        if (!dumpedOcc) {
            dumpedOcc = YES;
            NSArray *orig = CACMROccurrencesOf(call);
            id o0 = orig.firstObject;
            NSString *keys = @"(not-a-dict)";
            if ([o0 isKindOfClass:[NSDictionary class]]) keys = [[(NSDictionary *)o0 allKeys] description];
            CACMRLog(@"原生 occurrence 结构 count=%lu class=%@ keys=%@ sample=%@",
                     (unsigned long)orig.count, o0 ? NSStringFromClass([o0 class]) : @"(nil)",
                     keys, o0 ?: @"(nil)");
        }

        CACMRLog(@"详情预备 %lu 行 num=%@ handles=%lu db=%lu merged=%lu",
                 (unsigned long)dicts.count, raw ?: @"?", (unsigned long)handles.count,
                 (unsigned long)rows.count, (unsigned long)(merged ? merged.count : 0));
        return cp;
    } @catch (NSException *e) {
        CACMRLog(@"详情预备异常 %@", e.reason ?: @"?");
        return call;
    }
}

#pragma mark - 数据源

static NSArray *CACMRRecentCallsFromVC(id vc) {
    id list = nil;
    @try { list = [vc valueForKey:@"recentCalls"]; } @catch (NSException *e) {}
    return [list isKindOfClass:[NSArray class]] ? (NSArray *)list : nil;
}

/// 系统原始（未过滤）列表：详情归纳必须用它，否则只剩每号码一行。
static NSArray *CACMRFullCalls(id vc) {
    id full = objc_getAssociatedObject(vc, kMRFullKey);
    if ([full isKindOfClass:[NSArray class]]) return (NSArray *)full;
    return CACMRRecentCallsFromVC(vc);
}

/// ★ v0.9.235：从窗口控制器里找最近通话页。
///   详情页可能不是从「最近通话」点进来的（例如通讯录卡片），
///   这时 gMRRecentsVC 可能是 nil，但 MPRecentsTableViewController 通常还在导航栈里。
static id CACMRFindRecentsVC(void) {
    id cached = gMRRecentsVC;
    if (cached) return cached;
    @try {
        UIApplication *app = [UIApplication sharedApplication];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        UIWindow *win = app.keyWindow ?: app.windows.firstObject;
#pragma clang diagnostic pop
        NSMutableArray *stack = [NSMutableArray array];
        if (win.rootViewController) [stack addObject:win.rootViewController];
        NSInteger guard = 0;
        while (stack.count && guard++ < 200) {
            UIViewController *vc = [stack firstObject];
            [stack removeObjectAtIndex:0];
            if ([NSStringFromClass([vc class]) isEqualToString:@"MPRecentsTableViewController"]) {
                gMRRecentsVC = vc;
                return vc;
            }
            if (vc.presentedViewController) [stack addObject:vc.presentedViewController];
            if ([vc isKindOfClass:[UINavigationController class]]) {
                UIViewController *top = [(UINavigationController *)vc topViewController];
                if (top) [stack addObject:top];
            }
            if ([vc isKindOfClass:[UITabBarController class]]) {
                UIViewController *sel = [(UITabBarController *)vc selectedViewController];
                if (sel) [stack addObject:sel];
            }
            for (UIViewController *c in vc.childViewControllers) [stack addObject:c];
        }
    } @catch (NSException *e) {
        CACMRLog(@"查找最近通话页异常 %@", e.reason ?: @"?");
    }
    return nil;
}

#pragma mark - 增量合并

/// 同一通电话的判定：同号码 + 时间相差 < 1 秒；拿不到号码时退回 UUID。
static NSString *CACMRUUIDOf(id call) {
    if (!call) return nil;
    for (NSString *k in @[ @"UUID", @"uniqueId", @"callUUID", @"identifier", @"uniqueIdentifier" ]) {
        id v = nil;
        @try { v = [call valueForKey:k]; } @catch (NSException *e) {}
        if (v && ![v isKindOfClass:[NSNull class]]) {
            NSString *s = [v isKindOfClass:[NSUUID class]] ? [(NSUUID *)v UUIDString] : [v description];
            if (s.length) return s;
        }
    }
    return nil;
}

static BOOL CACMRDateClose(NSDate *a, NSDate *b) {
    if (!a || !b) return NO;
    return fabs([a timeIntervalSinceDate:b]) < 1.0;
}

static BOOL CACMRCallSame(id a, id b) {
    if (!a || !b) return NO;
    if (a == b) return YES;
    // ★ v0.9.237：UUID 优先。系统重推同一通（同 UUID）才视为「同一条」，
    //   直接覆盖/跳过；两通不同 UUID 的通话，哪怕同号码、时间只差 1 秒，
    //   也是两通，不能被合并掉（否则新通话进不了列表，还显示上一通的时间）。
    NSString *ua = CACMRUUIDOf(a), *ub = CACMRUUIDOf(b);
    if (ua.length && ub.length) return [ua isEqualToString:ub];
    NSString *ka = CACMRGroupKey(a), *kb = CACMRGroupKey(b);
    if (ka.length && kb.length) {
        if (![ka isEqualToString:kb]) return NO;
        return CACMRDateClose(CACMRNewestDateOf(a), CACMRNewestDateOf(b));
    }
    return ua.length && ub.length && [ua isEqualToString:ub];
}

static NSUInteger CACMRIndexOfSame(NSArray *arr, id call) {
    for (NSUInteger i = 0; i < arr.count; i++) {
        if (CACMRCallSame(arr[i], call)) return i;
    }
    return NSNotFound;
}

static BOOL CACMRSameArray(NSArray *a, NSArray *b) {
    if (a == b) return YES;
    if (![a isKindOfClass:[NSArray class]] || ![b isKindOfClass:[NSArray class]]) return NO;
    if (a.count != b.count) return NO;
    for (NSUInteger i = 0; i < a.count; i++) {
        if (a[i] != b[i]) return NO;   // 只比对象指针，避免 CHRecentCall isEqual 不可靠
    }
    return YES;
}

/// 系统只塞了「新的一通」/一个小增量时，把它并回完整列表。
/// ★ 这是「打完电话自动刷新只剩最后一条」的根因修复：
///   以前直接 %orig(keep) 把系统模型换成了过滤后的短数组，
///   下一次 callhistoryd 推送如果只带新增的通话，列表就只剩这一条。
static NSArray *CACMRMergeDelta(NSArray *cached, NSArray *incoming) {
    NSMutableArray *out = [cached mutableCopy];
    for (id c in incoming) {
        NSUInteger idx = CACMRIndexOfSame(out, c);
        if (idx != NSNotFound) { out[idx] = c; continue; }
        NSDate *d = CACMRNewestDateOf(c) ?: [NSDate date];
        NSUInteger at = out.count;
        for (NSUInteger i = 0; i < out.count; i++) {
            NSDate *di = CACMRNewestDateOf(out[i]);
            if (di && [d compare:di] == NSOrderedDescending) { at = i; break; }
        }
        [out insertObject:c atIndex:at];
    }
    return out;
}

#pragma mark - 列表归纳

/// 诊断用：把每个分组的「显示名 / 号码 / 条数 / 是否 VoIP」打出来。
/// 合并有没有生效、微信行为什么没并进来，看这一行就够了。
static void CACMRDumpGroups(NSArray *calls, NSArray *keep) {
    static NSTimeInterval last = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - last < 10) return;
    last = now;
    NSMutableString *s = [NSMutableString string];
    for (NSDictionary *g in CACMRBuildGroups(calls)) {
        NSString *name = g[@"name"] ?: @"-";
        NSSet *keys = g[@"keys"];
        [s appendFormat:@"[%@ n=%lu voip=%d %@] ", name, (unsigned long)[g[@"calls"] count],
                       (int)[g[@"voip"] boolValue],
                       [[keys allObjects] componentsJoinedByString:@","]];
    }
    CACMRLog(@"分组明细 %lu 行 → %lu 行：%@", (unsigned long)calls.count,
             (unsigned long)keep.count, s);
}


/// 每组（同号码 / 同联系人的 VoIP 行）只留最新一通，其余顺序不变。
/// ★ v0.9.288：分组从「单看号码」升级为「号码 + 同名的 VoIP」，
///   解决微信音频来电和同一个人的电话各占一行、看起来没合并的问题。
static NSArray *CACMRPickedCalls(NSArray *calls, NSUInteger *removed) {
    if (![calls isKindOfClass:[NSArray class]] || calls.count == 0) return calls;
    NSArray *groups = CACMRBuildGroups(calls);

    NSMutableArray *best = [NSMutableArray array];
    for (NSDictionary *g in groups) {
        id bc = nil;
        NSDate *bd = nil;
        for (id c in g[@"calls"]) {
            NSDate *d = CACMRNewestDateOf(c);
            if (!d) continue;
            if (!bd || [d compare:bd] == NSOrderedDescending) { bd = d; bc = c; }
        }
        if (bc) [best addObject:bc];
    }

    NSMutableArray *out = [NSMutableArray arrayWithCapacity:best.count];
    for (id c in calls) {
        if (!CACMRContainsIdentical(best, c)) { if (removed) (*removed)++; continue; }
        [out addObject:c];
    }
    return out;
}

/// 兜底：万一 setRecentCalls: 钩子没生效（真机上看到的还是全量行），
/// 在页面出现后手动写一次过滤结果。已经过滤过时 removed==0，直接返回。
static void CACMREnsureFiltered(id vc) {
    if (!CACMREnabled() || !vc) return;
    NSArray *cur = CACMRRecentCallsFromVC(vc);
    if (![cur isKindOfClass:[NSArray class]]) return;

    id cachedObj = objc_getAssociatedObject(vc, kMRFullKey);
    NSArray *full = [cachedObj isKindOfClass:[NSArray class]] ? (NSArray *)cachedObj : cur;
    // ★ v0.9.237：系统刚拉到的数据（cur）比缓存多 → 用新数据。
    //   缓存可能是挂断前的旧全量；挂后台期间 callhistoryd 没推增量，
    //   回到前台后 VC.recentCalls 已经是新的，不能再拿旧缓存盖回去。
    if ([cur isKindOfClass:[NSArray class]] && [cachedObj isKindOfClass:[NSArray class]]
        && [cur count] > [(NSArray *)cachedObj count]) {
        full = cur;
    }
    if (![full isKindOfClass:[NSArray class]] || full.count < 2) return;

    NSUInteger removed = 0;
    NSArray *keep = CACMRPickedCalls(full, &removed);
    objc_setAssociatedObject(vc, kMRFullKey, full, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(vc, kMRLastFilteredKey, keep, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (removed == 0) return;
    // ★ v0.9.248：列表已经是归纳后的样子就什么都别做。
    //   以前这里每次都重新写一遍 recentCalls + reloadData（日志里刷屏的「兜底手动归纳」），
    //   写入时机一旦和系统的批量更新重叠，就会出现「单元显示旧顺序、点进去是新模型」。
    if (CACMRSameArray(cur, keep)) return;

    gMRBypass = YES;
    @try { [vc setValue:[keep mutableCopy] forKey:@"recentCalls"]; }
    @catch (NSException *e) { CACMRLog(@"兜底归纳异常 %@", e.reason ?: @"?"); }
    gMRBypass = NO;

    UITableView *tv = nil;
    @try { tv = [vc valueForKey:@"tableView"]; } @catch (NSException *e) {}
    if ([tv isKindOfClass:[UITableView class]]) [tv reloadData];
    CACMRLog(@"兜底手动归纳 %lu -> %lu 行", (unsigned long)full.count, (unsigned long)keep.count);
}

#pragma mark - 详情注入

/// ★ summaries 里放的是 **CHRecentCall 对象**（原生就是这么用的），
///   塞 occurrence 字典会让行里的日期/时长/类型全部错位。
static NSArray *CACMRMergedCalls(id vc, id call) {
    NSArray *calls = CACMRFullCalls(vc);
    if (![calls isKindOfClass:[NSArray class]] || !calls.count) return nil;

    // ★ v0.9.288：与列表用同一套分组（同号码 + 同名的 VoIP 归一组）。
    for (NSDictionary *g in CACMRBuildGroups(calls)) {
        NSArray *members = g[@"calls"];
        if (CACMRContainsIdentical(members, call)) {
            return members.count > 1 ? members : nil;
        }
    }
    return nil;
}

static void CACMRApplyMerged(id detailsView, id call) {
    if (!detailsView || !CACMREnabled()) return;
    @try {
        id vc = CACMRFindRecentsVC();
        NSArray *merged = CACMRMergedCalls(vc, call);
        if (!merged || merged.count <= 1) {
            objc_setAssociatedObject(detailsView, kMRFilteredKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
        BOOL prepared = [objc_getAssociatedObject(detailsView, kMRPreparedKey) boolValue];
        if (prepared) {
            // ★ v0.9.244（关键修复）：prepared 时 _recentCall.callOccurrences 已经是
            //   「这个号码的全部 N 行」，系统在 %orig 里按它建好了 N 行 + N 条 summaries。
            //   这里再塞 merged（只有列表里还剩的 4 通）会让 summaries.count 远小于行数：
            //   第 4 行之后的行取不到自己的 summary → 全部退回分组头那一条，
            //   于是时间、方向 tag、录音全串行（0.9.242/243 用户看到的就是这个）。
            //   所以此时**什么都不覆盖**，只清掉旧关联。
            objc_setAssociatedObject(detailsView, kMRFilteredKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSUInteger rows = [objc_getAssociatedObject(detailsView, kMRRowCountKey) unsignedIntegerValue];
            NSArray *occs = CACMROccurrencesOf(call);
            NSArray *sums = nil;
            @try { sums = [detailsView valueForKey:@"summaries"]; } @catch (NSException *e) {}
            CACMRLog(@"详情保持原生 summaries：预备 %lu 行 occs=%lu summaries=%lu",
                     (unsigned long)rows, (unsigned long)occs.count,
                     (unsigned long)([sums isKindOfClass:[NSArray class]] ? sums.count : 0));

            // ★ v0.9.246：刚点进详情时系统先只画出 1 行，过一会儿才展开全部。
            //   这里在布局稳定后检查一次：行数明显少于数据条数就立刻补一次布局，
            //   让「点进去就是全部」而不是等一下才出来。
            __weak id wdv = detailsView;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                UIView *dv = wdv;
                if (!dv) return;
                NSUInteger items = 0;
                for (UIView *v in dv.subviews) {
                    if ([NSStringFromClass([v class]) isEqualToString:@"PHRecentCallDetailsItemView"])
                        items++;
                }
                NSArray *ss = nil;
                @try { ss = [dv valueForKey:@"summaries"]; } @catch (NSException *e) {}
                NSUInteger want = [ss isKindOfClass:[NSArray class]] ? ss.count : 0;
                // v0.9.247：把这页真正画出来的行打出来，和「该显示什么」直接对账。
                NSMutableArray *dump = [NSMutableArray array];
                for (UIView *sv in dv.subviews) {
                    if (![NSStringFromClass([sv class]) isEqualToString:@"PHRecentCallDetailsItemView"]) continue;
                    NSString *t = @"?", *st = @"?", *dd = @"?", *uu = @"?";
                    @try { t = [sv valueForKey:@"timeLabel"] ?: @"?"; } @catch (NSException *e) {}
                    @try { st = [sv valueForKey:@"statusLabel"] ?: @"?"; } @catch (NSException *e) {}
                    @try { dd = [sv valueForKey:@"durationAndDataLabel"] ?: @"?"; } @catch (NSException *e) {}
                    @try { uu = [sv valueForKey:@"callUUID"] ?: @"?"; } @catch (NSException *e) {}
                    [dump addObject:[NSString stringWithFormat:@"[%@ %@ %@ %@]", t, st, dd,
                                     [uu length] > 8 ? [uu substringToIndex:8] : uu]];
                    if (dump.count >= 6) break;
                }
                id rc2 = nil;
                @try { rc2 = [dv valueForKey:@"recentCall"]; } @catch (NSException *e) {}
                CACMRLog(@"详情渲染 view=%p rows=%lu num=%@ 行=%@", dv,
                         (unsigned long)items, CACMRHandleValue(rc2) ?: @"?",
                         [dump componentsJoinedByString:@" "]);

                if (items < 2 && want > 1) {
                    [dv setNeedsLayout];
                    [dv layoutIfNeeded];
                    NSUInteger after = 0;
                    for (UIView *v in dv.subviews) {
                        if ([NSStringFromClass([v class]) isEqualToString:@"PHRecentCallDetailsItemView"])
                            after++;
                    }
                    CACMRLog(@"详情行数补齐 %lu -> %lu（期望 %lu）",
                             (unsigned long)items, (unsigned long)after, (unsigned long)want);
                }
            });
            return;
        }

        objc_setAssociatedObject(detailsView, kMRFilteredKey, merged, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if ([detailsView respondsToSelector:@selector(setSummaries:)])
            ((void (*)(id, SEL, id))objc_msgSend)(detailsView, @selector(setSummaries:), merged);
        else
            [detailsView setValue:merged forKey:@"summaries"];
        // setRecentCall: 是详情生成早期，此时重建行不会和已显示页面打架。
        if ([(id)detailsView respondsToSelector:@selector(reloadCallOccurences)])
            ((void (*)(id, SEL))objc_msgSend)((id)detailsView, @selector(reloadCallOccurences));

        NSMutableArray *desc = [NSMutableArray array];
        for (id c in merged) {
            NSDate *d = CACMRNewestDateOf(c);
            [desc addObject:[NSString stringWithFormat:@"%@/dur=%@",
                             d ?: @"?", [c valueForKey:@"duration"] ?: @"?"]];
        }
        CACMRLog(@"详情注入 %lu 通：%@", (unsigned long)merged.count,
                 [desc componentsJoinedByString:@" | "]);
    } @catch (NSException *e) {
        CACMRLog(@"详情注入异常 %@", e.reason ?: @"?");
    }
}

#pragma mark - Hooks

%hook MPRecentsTableViewController

/// ★ 在系统赋值时就过滤：之后每次列表刷新都会自动合并，不用再点进详情。
///
/// ★ v0.9.235：这里以前只要 calls.count < 2 就直接 %orig，
///   而 callhistoryd 在一次通话结束后经常只推「新的一通」（count == 1），
///   于是一次普通刷新就把整张列表替换成这一条 —— 用户看到的就是
///   「打完电话/同号码再来电，最近通话只剩最后一条」。
///   现在把增量并回 kMRFullKey 的完整列表，再统一做归纳。
- (void)setRecentCalls:(NSArray *)calls {
    if (gMRBypass) {
        %orig;
        return;
    }
    if (!CACMREnabled() || ![calls isKindOfClass:[NSArray class]]) {
        %orig;
        return;
    }

    id cachedObj = objc_getAssociatedObject(self, kMRFullKey);
    NSArray *cached = [cachedObj isKindOfClass:[NSArray class]] ? (NSArray *)cachedObj : nil;
    id lastFilteredObj = objc_getAssociatedObject(self, kMRLastFilteredKey);
    NSArray *lastFiltered = [lastFilteredObj isKindOfClass:[NSArray class]] ? (NSArray *)lastFilteredObj : nil;

    NSArray *incoming = calls;
    NSArray *full = incoming;

    if (cached.count) {
        if (CACMRSameArray(incoming, lastFiltered) && cached.count > incoming.count) {
            // 系统把我们刚写回去的过滤结果又塞了一次：模型保持完整列表，
            // 否则下一次归纳就只能在过滤后的短数组上做，越刷越少。
            full = cached;
            CACMRLog(@"系统回写过滤结果 %lu 行 → 保持完整 %lu 行",
                     (unsigned long)incoming.count, (unsigned long)cached.count);
        } else if (incoming.count < cached.count) {
            BOOL hasNew = NO;
            for (id c in incoming) {
                if (CACMRIndexOfSame(cached, c) == NSNotFound) { hasNew = YES; break; }
            }
            if (hasNew) {
                full = CACMRMergeDelta(cached, incoming);
                CACMRLog(@"增量合并 %lu + %lu -> %lu 行",
                         (unsigned long)cached.count, (unsigned long)incoming.count,
                         (unsigned long)full.count);
            } else if (incoming.count == 1) {
                // 系统把「已经在完整列表里的一条」又推了一次：
                // 这不是全量刷新，保留完整列表，避免整张列表缩成一行。
                full = cached;
                CACMRLog(@"单条已存在 → 保持完整 %lu 行", (unsigned long)cached.count);
            }
        }
    }

    objc_setAssociatedObject(self, kMRFullKey, full, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSUInteger removed = 0;
    NSArray *keep = CACMRPickedCalls(full, &removed);
    objc_setAssociatedObject(self, kMRLastFilteredKey, keep, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // ★ v0.9.248：系统做 insert/delete 时是按「未归纳的条数」算的，
    //   这时把模型换成归纳后的短数组，索引必然越界：
    //   `attempt to insert row 6 into section 0, but there are only 5 rows`。
    //   异常之后表格会停在「记着 N 行、界面一行不画」的坏状态（用户看到整页空白）。
    //   所以更新期间先原样交全量，等更新收尾再归纳 + 整表刷新。
    if (gMRInBatch) {
        // ★ 必须交回系统原本传进来的数组（incoming）：更新块里的 insert/delete
        //   是按它的条数算的，换成我们合并后的 full 同样会越界。
        CACMRLog(@"批量更新中 → 先交原始 %lu 行（合并后 %lu / 归纳后 %lu）",
                 (unsigned long)calls.count, (unsigned long)full.count,
                 (unsigned long)keep.count);
        %orig(calls);
        __weak id wself = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            id v = wself;
            if (!v) return;
            CACMREnsureFiltered(v);
            CACMRReloadTable(v);
        });
        return;
    }

    if (removed == 0) {
        %orig(full);
        return;
    }
    CACMRDumpGroups(full, keep);
    CACMRLog(@"列表归纳 %lu -> %lu 行", (unsigned long)full.count, (unsigned long)keep.count);
    %orig(keep);
}

/// v0.9.247：把「点了第几行 / 模型里是哪个号 / 单元上显示的是什么」一次性打全。
/// 「点 A 看到 B」时，这三者哪个不一致，一眼就能定位。
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    @try {
        NSArray *rc = CACMRRecentCallsFromVC(self);
        id c = (indexPath.row < rc.count) ? rc[indexPath.row] : nil;
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        CACMRLog(@"点击行 %ld/%lu 模型=%@|%@ 单元=%@",
                 (long)indexPath.row, (unsigned long)rc.count,
                 CACMRHandleValue(c) ?: @"?", CACMRShortTime(CACMRNewestDateOf(c)),
                 cell ? CACMRTextOfView(cell.contentView) : @"(no-cell)");
    } @catch (NSException *e) {}
    %orig;
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    gMRRecentsVC = self;
    // ★ v0.9.242：打完/接完电话回到「最近通话」立刻拉一次最新记录。
    //   以前只监听 UIApplicationDidBecomeActive，而通话结束回到 App 时
    //   App 一直是 active，通知不会再来 → 列表停在旧数据。
    CACMRForceRefresh(self);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    gMRRecentsVC = self;
    __weak id weakVC = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ CACMREnsureFiltered(weakVC); });
    CACMRHealTableIfEmpty(weakVC);
    // v0.9.245：tab 切换 / 从详情返回时 viewWillAppear 不一定触发，这里补一次。
    CACMRForceRefresh(self);
}

%end

%hook PHRecentCallDetailsView

- (void)setRecentCall:(id)call {
    // ★ v0.9.242：先把「这一通」换成带全部 occurrence 的副本，再交给系统建行。
    @try {
        CACMRLog(@"详情打开 view=%p num=%@ time=%@ occs=%lu",
                 self, CACMRHandleValue(call) ?: @"?",
                 CACMRShortTime(CACMRNewestDateOf(call)),
                 (unsigned long)(CACMROccurrencesOf(call).count));
    } @catch (NSException *e) {}
    // ★ v0.9.247：详情视图若被复用，上一通留下的 kMRPreparedKey / kMRRowCountKey
    //   会让这次「只有 1 条记录」的号码误走 prepared 分支（跳过重建）→ 页面还停在
    //   上一通的记录上，看起来就是「点 A 显示 B」。每次进来先清干净。
    objc_setAssociatedObject(self, kMRPreparedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, kMRRowCountKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    id use = call;
    @try { use = CACMRPrepareDetailCall(call, self); }
    @catch (NSException *e) { CACMRLog(@"详情预备外层异常 %@", e.reason ?: @"?"); }
    %orig(use);
    CACMRApplyMerged(self, call);
}

- (void)_replaceSubviews {
    %orig;
    // 系统重建行之后，把合并结果再挂回去（不在这里 reload，避免重叠）
    @try {
        NSArray *merged = objc_getAssociatedObject(self, kMRFilteredKey);
        // v0.9.244：prepared 的详情由系统按全部 occurrence 自建 summaries，
        // 这里再覆盖同样会把行数打回 4 条。
        BOOL prepared = [objc_getAssociatedObject(self, kMRPreparedKey) boolValue];
        if (!prepared && CACMREnabled() && [merged isKindOfClass:[NSArray class]]) {
            if ([(id)self respondsToSelector:@selector(setSummaries:)])
                ((void (*)(id, SEL, id))objc_msgSend)((id)self, @selector(setSummaries:), merged);
            else [(id)self setValue:merged forKey:@"summaries"];
        }
    } @catch (NSException *e) {}
}

%end

/// ★ 最近通话这张表禁止批量动画更新：模型已经被我们过滤过，系统再按「原始数组
///   的增删行数」做 insert/delete 就会撞上 `Invalid update: invalid number of
///   rows`（0.9.226~229 的两次 MobilePhone 崩溃就是这么来的）。直接整体 reload。
%hook UITableView

- (void)performBatchUpdates:(void (^)(void))updates completion:(void (^)(BOOL))completion {
    id ds = nil;
    @try { ds = self.dataSource; } @catch (NSException *e) {}
    BOOL recents = NO;
    if (ds) {
        NSString *cn = NSStringFromClass([ds class]);
        recents = [cn isEqualToString:@"MPRecentsTableViewController"];
    }
    if (!recents || !CACMREnabled()) {
        %orig;
        return;
    }
    // 更新块里通常会有 insertRows/deleteRows：我们的行数已经被归纳过，
    // 这些行数增量对不上就会抛「Invalid update」——包一层，最后统一 reload 重建。
    BOOL broke = NO;
    gMRInBatch = YES;
    @try {
        if (updates) updates();
    } @catch (NSException *e) {
        broke = YES;
        CACMRLog(@"批量更新内异常（已忽略）：%@", e.reason ?: @"?");
    }
    gMRInBatch = NO;
    // ★ v0.9.248：同步 reload 会和系统还没收尾的更新栈打架（exception 之后再写行数，
    //   表格会停在「记着 N 行、其实一行都不画」的坏状态，用户看到整页空白）。
    //   统一改成下一轮 runloop 整表刷新；出错时还必须补一次，防止停在中间态。
    dispatch_async(dispatch_get_main_queue(), ^{
        [self reloadData];
    });
    if (completion) completion(YES);
    if (broke) CACMRLog(@"批量更新已回滚为整表刷新");
}

%end

#pragma mark - 前台强制刷新（挂断后列表不刷新）

static id gMRActiveObserver = nil;
static NSTimeInterval gMRLastRefresh = 0;
static BOOL gMRRefreshRunning = NO;

/// 真正拉数据的是 `MPRecentsTableViewController.recentsController`（PHRecentsController）。
static id CACMRRecentsController(id vc) {
    if (!vc) return nil;
    for (NSString *k in @[ @"recentsController", @"_recentsController", @"dataSource" ]) {
        id c = nil;
        @try { c = [vc valueForKey:k]; } @catch (NSException *e) { c = nil; }
        if (c && ![c isKindOfClass:[NSNull class]]) return c;
    }
    return nil;
}

static void CACMRReloadTable(id vc) {
    if (!vc) return;
    UITableView *tv = nil;
    @try { tv = [vc valueForKey:@"tableView"]; } @catch (NSException *e) {}
    if ([tv isKindOfClass:[UITableView class]]) [tv reloadData];
}

/// 主动拉一次最新最近通话。
///
/// ★ v0.9.242（真机崩溃报告 MobilePhone-2026-11-26-162028 定位结果）：
///   0.9.241 在主线程直接调 `-fetchRecentCalls`，崩在 `dispatch_assert_queue`
///   （MobilePhone+692000）。反汇编确认该函数先取 `self.serialQueue` 再断言 ——
///   它要求 **在自己 controller 的串行队列** 上跑，跟主线程无关。
///   现在把调用 dispatch 到 serialQueue；拿不到队列就干脆不调
///   （宁可不刷新，也绝不让电话 App 崩）。
///   同时删掉 0.9.239 的「上次刷新崩溃 → 永久停用」标记：真机日志里
///   `上次主动刷新导致崩溃 → 已永久停用主动刷新` 就是刷新彻底失效的直接原因，
///   而那一次其实是手动 kill 进程，不是崩溃。
static void CACMRRefreshOnce(id vc) {
    if (!vc || gMRRefreshRunning) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - gMRLastRefresh < 0.7) return;
    gMRLastRefresh = now;
    gMRRefreshRunning = YES;

    id ctrl = CACMRRecentsController(vc);
    if (!ctrl) {
        CACMRLog(@"主动刷新：拿不到 recentsController");
        gMRRefreshRunning = NO;
        return;
    }

    void (^fetchBlock)(void) = ^{
        @try {
            SEL sel = @selector(fetchRecentCalls);
            if ([ctrl respondsToSelector:sel]) {
                ((void (*)(id, SEL))objc_msgSend)(ctrl, sel);
                CACMRLog(@"主动刷新：%@ -fetchRecentCalls", NSStringFromClass([ctrl class]));
            } else {
                CACMRLog(@"主动刷新：%@ 没有 fetchRecentCalls", NSStringFromClass([ctrl class]));
            }
        } @catch (NSException *e) {
            CACMRLog(@"主动刷新异常（已忽略）：%@", e.reason ?: @"?");
        }
    };

    id q = nil;
    @try { q = [ctrl valueForKey:@"serialQueue"]; } @catch (NSException *e) { q = nil; }
    NSString *qCls = q ? NSStringFromClass([q class]) : @"(nil)";
    if ([qCls hasPrefix:@"OS_dispatch_queue"]) {
        dispatch_async((dispatch_queue_t)q, fetchBlock);
        CACMRLog(@"主动刷新入队 queue=%@", qCls);
    } else {
        CACMRLog(@"主动刷新跳过：serialQueue=%@ 不可用", qCls);
    }

    __weak id weakVC = vc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.85 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        id v2 = weakVC;
        @try {
            if (v2) {
                CACMREnsureFiltered(v2);
                CACMRReloadTable(v2);
            }
        } @catch (NSException *e) {
            CACMRLog(@"刷新后重归纳异常（已忽略）：%@", e.reason ?: @"?");
        }
        @try {
            NSArray *cur = CACMRRecentCallsFromVC(v2);
            NSDate *listNewest = nil;
            for (id c in cur) {
                NSDate *d = CACMRNewestDateOf(c);
                if (d && (!listNewest || [d compare:listNewest] == NSOrderedDescending)) listNewest = d;
            }
            NSInteger shown = 0;
            UITableView *tv = nil;
            @try { tv = [v2 valueForKey:@"tableView"]; } @catch (NSException *e) {}
            if ([tv isKindOfClass:[UITableView class]]) {
                NSInteger secs = [tv numberOfSections];
                for (NSInteger i = 0; i < secs; i++) shown += [tv numberOfRowsInSection:i];
            }
            CACMRLog(@"刷新对账 列表最新=%@ 库最新=%@ 模型=%lu 显示=%ld",
                     CACMRShortTime(listNewest), CACMRShortTime(CACMRDBNewestDate()),
                     (unsigned long)cur.count, (long)shown);
        } @catch (NSException *e) {}
        gMRRefreshRunning = NO;
    });
}

/// ★ v0.9.245：微信语音 / 第三方 VoIP 挂断后，系统写 CallHistory 有延迟。
///   以前只在进页面那一瞬间拉一次（而且 App 一直在前台时 didBecomeActive 不再来），
///   必然在写入前读到旧数据 —— 用户表现为「必须把电话 App 从后台划掉重开才看得到」。
///   现在分三次拉：0.2s（立即）、1.9s（常见写入延迟）、3.6s（兜底）。
///   每次都是一次完整 fetch + 重归纳，物理上覆盖到系统写完的那一刻。
static void CACMRForceRefresh(id vc) {
    if (!vc || !CACMREnabled()) return;
    for (NSNumber *d in @[ @0.2, @1.9, @3.6 ]) {
        __weak id weakVC = vc;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)([d doubleValue] * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            CACMRRefreshOnce(weakVC);
        });
    }
}

#pragma mark - 对外入口

#ifdef __cplusplus
extern "C"
#endif
void CACRecentsMergeInstall(void) {
    static BOOL installed = NO;
    if (installed) return;
    installed = YES;
    NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"";
    if (![pname isEqualToString:@"MobilePhone"]) return;

    // ★ v0.9.242：清掉 0.9.239~241 的「崩溃保险」标记（见 CACMRForceRefresh 注释）。
    {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *tmp = NSTemporaryDirectory();
        for (NSString *n in @[ @"cac-mr-refresh.try", @"cac-mr-refresh.off" ]) {
            NSString *fp = [tmp stringByAppendingPathComponent:n];
            if ([fm fileExistsAtPath:fp]) [fm removeItemAtPath:fp error:nil];
        }
    }

    // 回到前台（含挂断后 InCallService 收起）主动拉一次最新最近通话。
    if (!gMRActiveObserver) {
        gMRActiveObserver = [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            id vc = gMRRecentsVC ?: CACMRFindRecentsVC();
            if (vc) CACMRForceRefresh(vc);
        }];
    }

    CACMRLoadContactsIndex();

    Class vcCls = NSClassFromString(@"MPRecentsTableViewController");
    Class detailsCls = NSClassFromString(@"PHRecentCallDetailsView");
    CACMRLog(@"INSTALLED pid=%d enabled=%d vc=%d details=%d setRecentCalls=%d rowsSel=%d cellSel=%d",
             getpid(), (int)CACMREnabled(), (int)(vcCls != nil), (int)(detailsCls != nil),
             (int)(vcCls && [vcCls instancesRespondToSelector:@selector(setRecentCalls:)]),
             (int)(vcCls && [vcCls instancesRespondToSelector:
                             @selector(tableView:numberOfRowsInSection:)]),
             (int)(vcCls && [vcCls instancesRespondToSelector:
                             @selector(tableView:cellForRowAtIndexPath:)]));
}

#ifdef __cplusplus
extern "C"
#endif
void CACRecentsMergeHandlePrefsChanged(void) {
    id vc = gMRRecentsVC;
    if (!vc) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        id full = objc_getAssociatedObject(vc, kMRFullKey);
        UITableView *tv = nil;
        @try { tv = [vc valueForKey:@"tableView"]; } @catch (NSException *e) {}
        if ([full isKindOfClass:[NSArray class]]) {
            // 先把完整列表原样写回（bypass 掉自己的过滤），再按当前开关重新赋值一次：
            // 关 → 保持原生；开 → 走 setRecentCalls: 钩子重新归纳。
            gMRBypass = YES;
            @try { [vc setValue:full forKey:@"recentCalls"]; } @catch (NSException *e) {}
            gMRBypass = NO;
            if (CACMREnabled())
                @try { [vc setValue:full forKey:@"recentCalls"]; } @catch (NSException *e) {}
        }
        if ([tv isKindOfClass:[UITableView class]]) [tv reloadData];
        CACMRLog(@"开关切换 enabled=%d 列表 %@", (int)CACMREnabled(),
                 CACMREnabled() ? @"重新归纳" : @"还原原生");
    });
}
