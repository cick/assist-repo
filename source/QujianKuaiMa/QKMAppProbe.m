//
//  QKMAppProbe.m — 取件快码 Assit / Author: AssitDev
//
//  3.5.2：跑在「丰巢 / 菜鸟」进程内的取件信息采集器。
//
//  为什么需要它：
//    菜鸟 / 丰巢 / 支付宝的「待取件」推送正文里没有取件码，只有「您有 1 个快递
//    到丰巢柜啦」。要拿到「江南公寓1栋西面丰巢柜 / 格口 第7行 / 取件码 2703 1002 /
//    申通快递 / 运单号 / 入柜时间」，只有两条路：
//      ① 读 App 自己解析出来的 JSON（订单详情接口的返回值）；
//      ② 读订单详情页上的 UILabel 文本。
//    这个模块两条都做：网络 JSON 一进来就记一份，界面上的文字按需 dump 一份，
//    两边都能喂给 SpringBoard 侧落盘、给 App 展示。
//
//  控制方式（跨进程，不走文件）：
//    SpringBoard 发固定名字的 Darwin 通知 → 本模块在丰巢进程里执行对应动作。
//      com.assitdev.qkm.act.dump    → 把当前界面所有文字 + 坐标写进 sandbox
//      com.assitdev.qkm.act.orders  → 点「我的订单 / 订单」
//      com.assitdev.qkm.act.pickup  → 点「待取件 / 待取」
//      com.assitdev.qkm.act.first   → 点第一张卡片
//      com.assitdev.qkm.act.detail  → 解析当前页并回传取件信息
//      com.assitdev.qkm.act.back    → 返回上一级
//    SpringBoard 用 MCM 拿到本 App 的容器路径，直接把 dump / JSON 日志读走。
//
//  安全性：
//    · 不 hook App 自己的任何业务方法，只挂 NSJSONSerialization 的解析入口
//      （纯观察，不改返回值），不会像 3.4.8 的 swizzle 那样和 Aspects 打架。
//    · JSON 采集只留「像取件信息」的那一小段，且文件有大小上限。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "QKMConfig.h"

static id (*qkm_origJSON)(id, SEL, NSData *, NSJSONReadingOptions, NSError **);
static BOOL qkm_hooked = NO;

/// 探针跑在哪个 App 里。丰巢 / 菜鸟各是一个沙盒，日志文件名可以一样，
/// 但排查时要知道这条记录是哪边写出来的。
static NSString *gQKMBid = nil;
static BOOL QKMIsCainiao(void) {
    return [gQKMBid rangeOfString:@"cainiao"].location != NSNotFound;
}

#pragma mark - 输出目录（自己的沙盒，SpringBoard 通过 MCM 来读）

static NSString *QKMPDir(void) {
    static NSString *dir;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *c = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory,
                                                           NSUserDomainMask, YES) firstObject];
        dir = [c stringByAppendingPathComponent:@"qkm_probe"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                                 withIntermediateDirectories:YES attributes:nil error:nil];
    });
    return dir;
}

static void QKMWriteFile(NSString *name, NSString *text) {
    if (!text) return;
    [text writeToFile:[QKMPDir() stringByAppendingPathComponent:name]
           atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

static void QKMAppendFile(NSString *name, NSString *text) {
    if (!text) return;
    NSString *p = [QKMPDir() stringByAppendingPathComponent:name];
    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:p error:nil];
    if ([attr fileSize] > 400 * 1024)
        [[NSFileManager defaultManager] removeItemAtPath:p error:nil];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
    if (!fh) { [text writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil]; return; }
    @try {
        [fh seekToEndOfFile];
        [fh writeData:[text dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    } @catch (__unused NSException *e) {}
}

#pragma mark - JSON 采集

static BOOL QKMLooksLikeParcel(NSString *s) {
    if (s.length < 8) return NO;
    static NSArray *kws;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        kws = @[@"pickup", @"Pickup", @"取件码", @"取件", @"express", @"Express",
                @"waybill", @"Waybill", @"柜", @"格口", @"boxName", @"slot",
                @"deliveryCode", @"deliverCode", @"parcel", @"Parcel", @"station",
                @"courier", @"快递"];
    });
    for (NSString *k in kws) if ([s rangeOfString:k].location != NSNotFound) return YES;
    return NO;
}

#pragma mark - 从接口 JSON 里直读取件详情（3.5.3）

//  3.5.2 靠「点界面」找取件码，真机上不稳：丰巢订单页的分页、筛选按钮、加载占位
//  都会让点击落空。其实 App 自己拿到的接口 JSON 里字段是全的（取件码 / 柜机 /
//  格口 / 快递公司 / 运单号 / 派件员 / 入柜时间 / 存放秒数），直接从 JSON 里捞
//  又快又准，界面只当兜底。

static void QKMPublishDetail(NSDictionary *d);   // 定义在后面

static NSString *QKMJSONStr(id v) {
    if ([v isKindOfClass:[NSString class]]) return (NSString *)v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    return nil;
}

static NSString *QKMJSONPick(NSDictionary *d, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        NSString *s = QKMJSONStr(d[k]);
        s = [s stringByTrimmingCharactersInSet:
             [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (s.length) return s;
    }
    return nil;
}

static NSString *QKMDigitsOf(NSString *s) {
    if (!s.length) return nil;
    NSCharacterSet *keep = [NSCharacterSet decimalDigitCharacterSet];
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ([keep characterIsMember:c]) [out appendFormat:@"%C", c];
    }
    return out.length ? out : nil;
}

/// 「27031002」→「2703 1002」：和用户在丰巢柜机上看到的写法一致
static NSString *QKMCodeDisplayOf(NSString *code) {
    NSString *digits = QKMDigitsOf(code);
    if (digits.length == 8)
        return [NSString stringWithFormat:@"%@ %@",
                [digits substringToIndex:4], [digits substringFromIndex:4]];
    return code;
}

/// 「2026-11-13T19:33:26.000+08:00」→「2026-11-13 19:33:26」
static NSString *QKMCleanTimeText(NSString *s) {
    if (!s.length) return nil;
    NSString *t = [s stringByReplacingOccurrencesOfString:@"T" withString:@" "];
    if (![t isKindOfClass:[NSString class]]) return nil;
    NSRange r = [t rangeOfString:@"20\\d{2}-\\d{1,2}-\\d{1,2} \\d{1,2}:\\d{2}(:\\d{2})?"
                         options:NSRegularExpressionSearch];
    if (r.location == NSNotFound) return nil;
    return [t substringWithRange:r];
}

static NSString *QKMKeepTextOf(id v) {
    if (![v isKindOfClass:[NSNumber class]] && ![v isKindOfClass:[NSString class]]) return nil;
    NSInteger sec = [v integerValue];
    if (sec <= 0) return nil;
    NSInteger h = sec / 3600, m = (sec % 3600) / 60;
    if (h > 0) return [NSString stringWithFormat:@"%ld小时%ld分钟", (long)h, (long)m];
    return [NSString stringWithFormat:@"%ld分钟", (long)m];
}

/// 递归扫一遍 JSON：谁身上同时有「取件码 + 运单号 / 快递公司」，谁就是包裹节点。
/// 柜机名 / 格口位置 / 存放时长这些在父层，往下传（ctx）。
static void QKMScanParcelJSON(id o, NSMutableArray *out, NSDictionary *ctx, NSInteger depth) {
    if (!o || depth > 14 || out.count >= 8) return;
    if ([o isKindOfClass:[NSArray class]]) {
        for (id v in (NSArray *)o) QKMScanParcelJSON(v, out, ctx, depth + 1);
        return;
    }
    if (![o isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *d = (NSDictionary *)o;

    NSMutableDictionary *c = ctx ? [ctx mutableCopy] : [NSMutableDictionary dictionary];
    NSString *addr = QKMJSONPick(d, @[@"address", @"cabinetAddress", @"deviceAddress",
                                      @"stationName", @"siteName", @"cabinetName",
                                      @"enclosureName", @"deliveryAddress"]);
    if (addr.length && ![addr hasPrefix:@"http"]) c[@"locker"] = addr;
    // 「柜机屏幕右1柜 第7行」在两种接口里的键名不一样：
    // 详情接口放在 boxes[].location，首页待取列表放在 boxLocation。
    NSString *loc = QKMJSONPick(d, @[@"location", @"boxLocation", @"cellLocation",
                                     @"boxName", @"gridName", @"slotName",
                                     @"positionName", @"boxPosition", @"gridNo",
                                     @"boxPositionDesc"]);
    if (loc.length) c[@"slot"] = loc;
    NSString *keep = QKMKeepTextOf(d[@"storeSeconds"] ?: d[@"storageSeconds"]);
    if (keep.length) c[@"keep"] = keep;

    NSString *code = QKMJSONPick(d, @[@"code", @"pickupCode", @"pickCode", @"takeCode",
                                      @"deliveryCode", @"fetchCode", @"pickupNo",
                                      @"pickupCodeDisplay"]);
    NSString *wb = QKMJSONPick(d, @[@"expressId", @"waybill", @"waybillNo", @"mailNo",
                                    @"trackingNumber", @"expressNo", @"billCode"]);
    NSString *carrier = QKMJSONPick(d, @[@"companyName", @"expressCompany", @"company",
                                         @"carrier", @"courierCompany"]);
    NSString *status = QKMJSONPick(d, @[@"pickStatusDesc", @"boxStatusDesc", @"statusDesc",
                                        @"pickStatus"]);
    BOOL taken = status.length && [status rangeOfString:@"已取"].location != NSNotFound;

    NSString *digits = QKMDigitsOf(code);
    // 4~8 位纯数字：丰巢是 8 位（27031002），菜鸟驿站的货架码带横杠（8-3-2015）。
    // 接口顶层的 "code":"030100000" 是状态码，它没有运单号 / 快递公司，会被下面的
    // 第二个条件挡掉。
    BOOL codeOK = (digits.length >= 4 && digits.length <= 8);
    if (codeOK && !taken && (wb.length || carrier.length)) {
        NSMutableDictionary *r = [NSMutableDictionary dictionary];
        r[@"code"] = digits;
        r[@"codeDisplay"] = QKMCodeDisplayOf(code);
        if (c[@"locker"]) r[@"locker"] = c[@"locker"];
        if (c[@"slot"]) r[@"slot"] = c[@"slot"];
        if (c[@"keep"]) r[@"keep"] = c[@"keep"];
        if (carrier.length) r[@"carrier"] = carrier;
        if (wb.length) r[@"waybill"] = wb;
        NSString *phone = QKMJSONPick(d, @[@"staffMobile", @"courierMobile", @"staffPhone",
                                           @"deliveryMobile", @"courierPhone"]);
        if (phone.length) r[@"staffPhone"] = phone;
        NSString *t = QKMCleanTimeText(QKMJSONPick(d, @[@"sendTm", @"inTime", @"storeTime",
                                                       @"inboundTime", @"putTime"]));
        if (t.length) r[@"inTime"] = t;
        r[@"src"] = @"json";
        [out addObject:r];
        return;    // 命中包裹节点，不再往里钻
    }
    for (id k in d) QKMScanParcelJSON(d[k], out, c, depth + 1);
}

/// 同一单 90 秒内不重复回填（列表页每次刷新都会把同一份 JSON 再送一遍）
static NSTimeInterval qkmLastJSONHit = 0;

static void QKMPublishJSONDetails(NSArray<NSDictionary *> *list) {
    if (!list.count) return;
    static NSMutableDictionary *seen;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ seen = [NSMutableDictionary dictionary]; });
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    for (NSDictionary *d in list) {
        NSString *sig = [NSString stringWithFormat:@"%@|%@|%@",
                         d[@"code"] ?: @"", d[@"waybill"] ?: @"", d[@"locker"] ?: @""];
        NSTimeInterval at = [seen[sig] doubleValue];
        if (at > 0 && now - at < 90) continue;
        seen[sig] = @(now);
        qkmLastJSONHit = now;
        QKMAppendFile(@"act.log", [NSString stringWithFormat:
            @"\n--- JSON 命中（%lu 条里的 1 条）---\n%@",
            (unsigned long)list.count, [d description]]);
        QKMWriteFile(@"locker_json.txt", [d description]);
        QKMPublishDetail(d);
    }
    if (seen.count > 60) [seen removeAllObjects];
}

static void QKMNoteJSONObject(id obj) {
    if (!obj) return;
    @try {
        NSString *s = nil;
        if ([NSJSONSerialization isValidJSONObject:obj]) {
            NSData *d = [NSJSONSerialization dataWithJSONObject:obj options:0 error:nil];
            s = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
        } else if ([obj isKindOfClass:[NSDictionary class]] || [obj isKindOfClass:[NSArray class]]) {
            s = [obj description];
        }
        if (s.length < 8 || !QKMLooksLikeParcel(s)) return;

        // ① 先把能用的字段直接捞出来回填（不等用户点任何按钮）
        NSMutableArray *hits = [NSMutableArray array];
        QKMScanParcelJSON(obj, hits, nil, 0);
        if (hits.count) QKMPublishJSONDetails(hits);

        // ② 再留一份原始记录，方便出问题的时候对着看
        if (s.length > 6000) s = [s substringToIndex:6000];
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"HH:mm:ss";
        QKMAppendFile(@"hive_json.log",
            [NSString stringWithFormat:@"\n===== %@ =====\n%@\n", [f stringFromDate:[NSDate date]], s]);
    } @catch (__unused NSException *e) {}
}

static id QKMHookJSON(id self, SEL _cmd, NSData *data, NSJSONReadingOptions opt, NSError **err) {
    id obj = qkm_origJSON ? qkm_origJSON(self, _cmd, data, opt, err) : nil;
    if (obj) QKMNoteJSONObject(obj);
    return obj;
}

static void QKMInstallJSONHook(void) {
    if (qkm_hooked) return;
    qkm_hooked = YES;
    Class cls = objc_getClass("NSJSONSerialization");
    SEL sel = @selector(JSONObjectWithData:options:error:);
    Method m = class_getClassMethod(cls, sel);
    if (!m) return;
    qkm_origJSON = (id (*)(id, SEL, NSData *, NSJSONReadingOptions, NSError **))
                   method_getImplementation(m);
    method_setImplementation(m, (IMP)QKMHookJSON);
}

#pragma mark - 界面文字采集

static NSString *QKMViewText(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return [(UILabel *)v text];
    if ([v isKindOfClass:[UIButton class]])
        return [(UIButton *)v titleForState:UIControlStateNormal];
    if ([v isKindOfClass:[UITextField class]]) return [(UITextField *)v text];
    if ([v isKindOfClass:[UITextView class]]) return [(UITextView *)v text];
    // 丰巢的订单信息行（快递公司 / 运单编号 / 派件员 / 入柜时间）用的是 YYLabel
    // 这类自定义视图，不是 UILabel 子类，只能按 KVC 摸一遍 text / attributedText。
    @try {
        id at = [v valueForKey:@"attributedText"];
        if ([at isKindOfClass:[NSAttributedString class]] && [at length])
            return [at string];
    } @catch (__unused NSException *e) {}
    @try {
        id t = [v valueForKey:@"text"];
        if ([t isKindOfClass:[NSString class]] && [t length]) return t;
    } @catch (__unused NSException *e) {}
    return nil;
}

static void QKMCollect(UIView *v, UIView *root, NSMutableArray *out, NSInteger depth) {
    if (depth > 30 || !v || v.hidden || v.alpha < 0.05) return;
    NSString *t = QKMViewText(v);
    if (t.length) {
        CGRect r = [v convertRect:v.bounds toView:root];
        [out addObject:@{ @"t": t,
                          @"x": @(r.origin.x), @"y": @(r.origin.y),
                          @"w": @(r.size.width), @"h": @(r.size.height),
                          @"c": NSStringFromClass([v class]) }];
    }
    for (UIView *s in v.subviews) QKMCollect(s, root, out, depth + 1);
}

static UIViewController *QKMTopVC(void) {
    UIWindow *win = nil;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if (w.isKeyWindow) { win = w; break; }
    }
    if (!win) win = [UIApplication sharedApplication].keyWindow;
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    if ([vc isKindOfClass:[UINavigationController class]])
        vc = [(UINavigationController *)vc topViewController];
    if ([vc isKindOfClass:[UITabBarController class]])
        vc = [(UITabBarController *)vc selectedViewController];
    return vc;
}

static NSArray<NSDictionary *> *QKMNodes(void) {
    UIWindow *win = [UIApplication sharedApplication].keyWindow;
    if (!win) return @[];
    NSMutableArray *nodes = [NSMutableArray array];
    QKMCollect(win, win, nodes, 0);
    [nodes sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        CGFloat ay = [a[@"y"] doubleValue], by = [b[@"y"] doubleValue];
        if (fabs(ay - by) > 6) return ay < by ? NSOrderedAscending : NSOrderedDescending;
        CGFloat ax = [a[@"x"] doubleValue], bx = [b[@"x"] doubleValue];
        return ax < bx ? NSOrderedAscending : (ax > bx ? NSOrderedDescending : NSOrderedSame);
    }];
    return nodes;
}

static NSString *QKMDumpUI(void) {
    UIViewController *vc = QKMTopVC();
    UIWindow *win = [UIApplication sharedApplication].keyWindow;
    if (!win) return @"（窗口还没就绪）";
    NSArray *nodes = QKMNodes();
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"VC=%@ 窗口=%@ 节点=%lu\n",
        NSStringFromClass([vc class]), NSStringFromCGRect(win.bounds),
        (unsigned long)nodes.count];
    for (NSDictionary *n in nodes) {
        [s appendFormat:@"(%4.0f,%4.0f %3.0fx%-3.0f) %@ | %@\n",
            [n[@"x"] doubleValue], [n[@"y"] doubleValue],
            [n[@"w"] doubleValue], [n[@"h"] doubleValue], n[@"c"], n[@"t"]];
    }
    return s;
}

#pragma mark - 按文字点击

static UIControl *QKMTappableAncestor(UIView *v) {
    UIView *p = v;
    for (NSInteger i = 0; i < 16 && p; i++) {
        if ([p isKindOfClass:[UIControl class]] && p.isUserInteractionEnabled) return (UIControl *)p;
        p = p.superview;
    }
    return nil;
}

/// 手动触发一个 UITapGestureRecognizer 的 target/action。
/// UIKit 把 target 存在 _targets 私有数组里，每项是 UIGestureRecognizerTarget，
/// 它的 _target / _action 就是注册时的那一对。只读 + 直接调用，不改手势状态。
static BOOL QKMFireTapGesture(UIGestureRecognizer *gr) {
    @try {
        NSArray *ts = [gr valueForKey:@"_targets"];
        if (![ts isKindOfClass:[NSArray class]] || !ts.count) return NO;
        BOOL fired = NO;
        for (id t in ts) {
            id target = [t valueForKey:@"_target"];
            NSString *selName = [t valueForKey:@"_action"];
            SEL sel = NSSelectorFromString(selName);
            if (!target || !sel || ![target respondsToSelector:sel]) continue;
            NSMethodSignature *sig = [target methodSignatureForSelector:sel];
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setTarget:target];
            [inv setSelector:sel];
            if (sig.numberOfArguments > 2) {
                id arg = gr;
                [inv setArgument:&arg atIndex:2];
            }
            [inv invoke];
            fired = YES;
        }
        return fired;
    } @catch (__unused NSException *e) { return NO; }
}

static BOOL QKMTapNode(NSDictionary *n) {
    UIWindow *win = [UIApplication sharedApplication].keyWindow;
    CGPoint pt = CGPointMake([n[@"x"] doubleValue] + [n[@"w"] doubleValue] / 2.0,
                             [n[@"y"] doubleValue] + [n[@"h"] doubleValue] / 2.0);
    UIView *hit = [win hitTest:pt withEvent:nil];

    UIControl *ctl = QKMTappableAncestor(hit);
    if (ctl) { [ctl sendActionsForControlEvents:UIControlEventTouchUpInside]; return YES; }

    UIView *p = hit;
    for (NSInteger i = 0; i < 14 && p; i++) {
        if ([p isKindOfClass:[UITableViewCell class]]) {
            UIView *sv = p.superview;
            while (sv && ![sv isKindOfClass:[UITableView class]]) sv = sv.superview;
            UITableView *tv = (UITableView *)sv;
            NSIndexPath *ip = [tv indexPathForCell:(UITableViewCell *)p];
            id<UITableViewDelegate> d = tv.delegate;
            if (ip && [d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
                [d tableView:tv didSelectRowAtIndexPath:ip];
                return YES;
            }
        }
        if ([p isKindOfClass:[UICollectionViewCell class]]) {
            UIView *sv = p.superview;
            while (sv && ![sv isKindOfClass:[UICollectionView class]]) sv = sv.superview;
            UICollectionView *cv = (UICollectionView *)sv;
            NSIndexPath *ip = [cv indexPathForCell:(UICollectionViewCell *)p];
            id<UICollectionViewDelegate> d = cv.delegate;
            if (ip && [d respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) {
                [d collectionView:cv didSelectItemAtIndexPath:ip];
                return YES;
            }
        }
        p = p.superview;
    }

    // 3.5.6：抖音极速版的顶部 Tab / 卡片大多是「普通 UIView + UITapGestureRecognizer」，
    // 既不是 UIControl 也不是 cell，上面两条路都点不动。这里直接找到挂在它身上的
    // 单击手势，把 target/action 手动触发一次 —— 效果等同用户手指点上去。
    UIView *g = hit;
    for (NSInteger i = 0; i < 14 && g; i++) {
        for (UIGestureRecognizer *gr in g.gestureRecognizers) {
            if (![gr isKindOfClass:[UITapGestureRecognizer class]]) continue;
            if (gr.state == UIGestureRecognizerStateBegan ||
                gr.state == UIGestureRecognizerStateChanged) continue;
            if (QKMFireTapGesture(gr)) return YES;
        }
        g = g.superview;
    }
    return NO;
}

static BOOL QKMTapText(NSString *kw) {
    if (!kw.length) return NO;
    NSArray *nodes = QKMNodes();
    UIWindow *win = [UIApplication sharedApplication].keyWindow;
    CGRect screen = win.bounds;
    NSDictionary *best = nil;
    for (NSDictionary *n in nodes) {
        NSString *t = n[@"t"];
        if ([t rangeOfString:kw].location == NSNotFound) continue;
        // 丰巢的订单页是分页横滑的，屏幕外那几页的文字也在视图树里，
        // 不过滤就会去点 x=1042 的「暂无订单」这种点不到的东西。
        CGRect r = CGRectMake([n[@"x"] doubleValue], [n[@"y"] doubleValue],
                              [n[@"w"] doubleValue], [n[@"h"] doubleValue]);
        if (!CGRectIntersectsRect(r, screen)) continue;
        if (!best || t.length < [best[@"t"] length]) best = n;
    }
    if (!best) return NO;
    return QKMTapNode(best);
}

#pragma mark - 从当前页面文本里提取取件信息

static NSString *QKMMatch(NSArray<NSString *> *texts, NSString *pattern) {
    NSError *e = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                       options:0 error:&e];
    if (!re) return nil;
    for (NSString *t in texts) {
        NSRange r = [re rangeOfFirstMatchInString:t options:0 range:NSMakeRange(0, t.length)];
        if (r.location != NSNotFound) return [t substringWithRange:r];
    }
    return nil;
}

static NSString *QKMFirstLike(NSArray<NSString *> *texts, BOOL (^test)(NSString *)) {
    for (NSString *t in texts) if (test(t)) return t;
    return nil;
}

static NSDictionary *QKMExtractLockerDetail(NSArray<NSString *> *texts) {
    if (!texts.count) return nil;
    NSMutableDictionary *d = [NSMutableDictionary dictionary];

    // 取件码：丰巢是「取件码 2703 1002」这种 4+4，也可能是 6~8 位连写
    NSString *codeRaw = QKMMatch(texts, @"\\d{4}\\s+\\d{4}");
    if (!codeRaw) codeRaw = QKMMatch(texts, @"取件码[:：\\s]*\\d{4,8}");
    if (codeRaw) {
        NSString *digits = [[codeRaw componentsSeparatedByCharactersInSet:
            [[NSCharacterSet decimalDigitCharacterSet] invertedSet]] componentsJoinedByString:@""];
        if (digits.length >= 4 && digits.length <= 12) {
            d[@"code"] = digits;
            d[@"codeDisplay"] = [digits length] == 8
                ? [NSString stringWithFormat:@"%@ %@", [digits substringToIndex:4],
                                             [digits substringFromIndex:4]]
                : digits;
        }
    }

    NSString *waybill = QKMFirstLike(texts, ^BOOL(NSString *t) {
        NSString *u = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (u.length < 10 || u.length > 22) return NO;
        NSCharacterSet *non = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
        if ([u rangeOfCharacterFromSet:non].location != NSNotFound) return NO;
        if (u.length == 11 && [u hasPrefix:@"1"]) return NO;      // 手机号
        return YES;
    });
    if (waybill) d[@"waybill"] = waybill;

    NSString *phone = QKMMatch(texts, @"1[3-9]\\d{9}");
    if (phone) d[@"staffPhone"] = phone;

    // 快递公司：页面上的行是「快递公司：」+「申通快递」两个 YYLabel，
    // 所以要先按已知公司名匹配，再退化成「XX快递」，并排除掉标签本身。
    NSArray *brands = @[@"申通", @"中通", @"圆通", @"韵达", @"顺丰", @"极兔", @"京东",
                        @"邮政", @"EMS", @"德邦", @"百世", @"菜鸟", @"天天", @"优速",
                        @"丰网", @"宅急送", @"丹鸟", @"跨越"];
    for (NSString *t in texts) {
        if (t.length > 12) continue;
        if ([t hasSuffix:@"："] || [t hasSuffix:@":"]) continue;
        if ([t hasPrefix:@"快递公司"] || [t hasPrefix:@"快递单号"]) continue;
        for (NSString *b in brands) {
            if ([t rangeOfString:b].location != NSNotFound) { d[@"carrier"] = t; break; }
        }
        if (d[@"carrier"]) break;
    }
    if (!d[@"carrier"]) {
        for (NSString *t in texts) {
            if (t.length > 8 || [t hasSuffix:@"："]|| [t hasSuffix:@":"]) continue;
            if ([t hasPrefix:@"快递公司"]) continue;
            if ([t hasSuffix:@"快递"] || [t hasSuffix:@"速运"] || [t hasSuffix:@"物流"]) {
                d[@"carrier"] = t; break;
            }
        }
    }

    // 柜机名称：带「柜」但不是格口 / 附近柜机 / 分隔符
    NSString *locker = QKMFirstLike(texts, ^BOOL(NSString *t) {
        if (t.length < 4 || t.length > 40) return NO;
        if ([t rangeOfString:@"柜"].location == NSNotFound) return NO;
        if ([t rangeOfString:@"第"].location != NSNotFound) return NO;
        if ([t rangeOfString:@"格口"].location != NSNotFound) return NO;
        if ([t rangeOfString:@"附近"].location != NSNotFound) return NO;
        if ([t rangeOfString:@"｜"].location != NSNotFound) return NO;
        if ([t rangeOfString:@"|"].location != NSNotFound) return NO;
        return YES;
    });
    if (locker) d[@"locker"] = locker;

    // 格口位置：「格口位置 柜机屏幕右1柜 第7行」→ 去掉前缀只留位置
    NSString *slot = QKMFirstLike(texts, ^BOOL(NSString *t) {
        if (t.length < 3 || t.length > 40) return NO;
        if ([t rangeOfString:@"第"].location == NSNotFound) return NO;
        return ([t rangeOfString:@"行"].location != NSNotFound ||
                [t rangeOfString:@"柜"].location != NSNotFound ||
                [t rangeOfString:@"层"].location != NSNotFound);
    });
    if (slot) {
        for (NSString *p in @[@"格口位置：", @"格口位置:", @"格口位置", @"格口："])
            if ([slot hasPrefix:p]) { slot = [slot substringFromIndex:p.length]; break; }
        slot = [slot stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        d[@"slot"] = slot;
    }

    NSString *inTime = QKMMatch(texts, @"20\\d{2}[-/]\\d{1,2}[-/]\\d{1,2}\\s+\\d{1,2}:\\d{2}(:\\d{2})?");
    if (inTime) d[@"inTime"] = inTime;

    NSString *keep = QKMMatch(texts, @"\\d+\\s*小时\\s*\\d+\\s*分钟|\\d+\\s*分钟");
    if (keep) d[@"keep"] = keep;

    // 只有认出「取件码」或「运单号」才算真读到了订单详情。
    // 光有柜机名是不够的：中间的过渡页面也会出现「柜机屏幕 右侧」这类碎片文字，
    // 那种东西一旦写进记录，就会凭空多出一张错的卡片。
    if (!d[@"code"] && !d[@"waybill"]) return nil;
    d[@"at"] = @([[NSDate date] timeIntervalSince1970]);
    return d;
}

static void QKMPublishDetail(NSDictionary *d) {
    if (!d.count) return;
    // ① 自己的沙盒（SpringBoard 通过 MCM 容器路径来读，沙盒一定能写）
    [d writeToFile:[QKMPDir() stringByAppendingPathComponent:@"locker_detail.plist"]
        atomically:YES];
    // ② 共享目录（多半会被沙盒拦，拦了也不影响）
    NSString *p = [QKMConfig.sharedDir stringByAppendingPathComponent:@"locker_detail.plist"];
    [[NSFileManager defaultManager] createDirectoryAtPath:QKMConfig.sharedDir
                             withIntermediateDirectories:YES attributes:nil error:nil];
    [d writeToFile:p atomically:YES];
    QKMWriteFile(@"locker_detail.txt", [d description]);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.assitdev.qkm.lockerdetail"), NULL, NULL, true);
}

#pragma mark - 3.5.6 抖音极速版：直接把网页当文档读

//  抖音商城的「订单 / 物流详情」跑在 WKWebView 里（H5），订单 JSON 由网页自己
//  去请求，原生侧根本解析不到；菜鸟那种「挂 JSON 解析入口」的招在这里失效。
//  换个思路：不去猜接口，直接问网页 —— 找到当前 WKWebView，evaluateJavaScript
//  取 location.href / document.title / document.body.innerText。
//  物流详情页上的「运输中 / 快递公司 / 运单号 / 每一段轨迹」本来就是正文文字，
//  innerText 一行不落，比解析 HTML 稳。

@interface NSObject (QKMDYWeb)
- (void)evaluateJavaScript:(NSString *)js completionHandler:(void (^)(id, NSError *))h;
- (NSURL *)URL;
@end

static BOOL QKMDYMode(void) {
    return [gQKMBid rangeOfString:@"Aweme" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static BOOL QKMDYInteresting(NSString *s) {
    if (s.length < 6) return NO;
    static NSArray *kws;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        kws = @[@"运单", @"物流", @"快递", @"包裹", @"发货", @"运输中", @"待收货",
                @"waybill", @"express", @"logistics", @"shipping", @"trace"];
    });
    for (NSString *k in kws) if ([s rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound)
        return YES;
    return NO;
}

static void QKMDYFindWeb(UIView *v, NSMutableArray *out, NSInteger depth) {
    if (!v || depth > 40 || out.count > 8) return;
    Class wk = objc_getClass("WKWebView");
    if (wk && [v isKindOfClass:wk]) [out addObject:v];
    for (UIView *s in v.subviews) QKMDYFindWeb(s, out, depth + 1);
}

// 一次抓取：href / title / 正文（截断）
static NSString *const kQKMDYJS =
    @"(function(){try{var b=document.body?document.body.innerText:'';"
    @"return JSON.stringify({href:location.href,title:document.title,"
    @"text:(b||'').slice(0,14000)});}catch(e){return 'ERR:'+e;}})()";

static void QKMDYWebDump(void) {
    NSMutableArray *ws = [NSMutableArray array];
    for (UIWindow *w in [UIApplication sharedApplication].windows) QKMDYFindWeb(w, ws, 0);
    NSMutableString *head = [NSMutableString string];
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss";
    [head appendFormat:@"# 抖音网页抓取 %@ · WebView=%lu\n", [f stringFromDate:[NSDate date]],
                       (unsigned long)ws.count];
    if (!ws.count) {
        QKMWriteFile(@"dy_web.txt", [head stringByAppendingString:
            @"（当前界面没有 WKWebView —— 可能是原生页，或者还没进到订单/物流页）\n"]);
        QKMAppendFile(@"dy_act.log", @"\n--- webdump: 没有 WKWebView ---");
        return;
    }
    NSMutableArray *results = [NSMutableArray array];
    __block NSInteger left = (NSInteger)ws.count;
    for (id wv in ws) {
        @try {
            [wv evaluateJavaScript:kQKMDYJS completionHandler:^(id r, NSError *e) {
                NSString *s = [r isKindOfClass:[NSString class]] ? r : nil;
                if (!s.length) s = [NSString stringWithFormat:@"(空) err=%@", e.localizedDescription];
                [results addObject:s];
                if (--left > 0) return;
                NSMutableString *out = [head mutableCopy];
                NSInteger i = 0;
                for (NSString *one in results)
                    [out appendFormat:@"\n===== webview %ld =====\n%@\n", (long)i++, one];
                QKMWriteFile(@"dy_web.txt", out);
                QKMAppendFile(@"dy_act.log", [NSString stringWithFormat:
                    @"\n--- webdump: 写到 %lu 个 webview ---", (unsigned long)results.count]);
            }];
        } @catch (__unused NSException *e) { if (--left == 0) {} }
    }
}

// ── 观察原生 → 网页 的脚本推送（很多 H5 的数据是原生算好后 evaluateJavaScript 塞进去的）
static void (*qkmDYOrigEval)(id, SEL, NSString *, void (^)(id, NSError *));
static BOOL qkmDYHooked = NO;

static void QKMDYHookEval(id self, SEL _cmd, NSString *js, void (^h)(id, NSError *)) {
    @try {
        if (js.length > 8 && js.length < 400000 && QKMDYInteresting(js)) {
            NSString *cut = js.length > 4000 ? [js substringToIndex:4000] : js;
            QKMAppendFile(@"dy_js.log", [NSString stringWithFormat:@"\n---- %@ ----\n%@\n",
                                         [NSDate date], cut]);
        }
    } @catch (__unused NSException *e) {}
    if (qkmDYOrigEval) qkmDYOrigEval(self, _cmd, js, h);
}

static void (*qkmDYOrigLoadReq)(id, SEL, id);
static void QKMDYHookLoadReq(id self, SEL _cmd, id req) {
    @try {
        NSURL *u = [req respondsToSelector:@selector(URL)] ? [req URL] : nil;
        if (u.absoluteString.length) {
            NSString *s = u.absoluteString;
            QKMAppendFile(@"dy_url.log", [NSString stringWithFormat:@"%@ %@\n",
                [[NSDate date] description], s.length > 300 ? [s substringToIndex:300] : s]);
        }
    } @catch (__unused NSException *e) {}
    if (qkmDYOrigLoadReq) qkmDYOrigLoadReq(self, _cmd, req);
}

static void QKMDYInstallHooks(void) {
    if (qkmDYHooked) return;
    qkmDYHooked = YES;
    Class wk = objc_getClass("WKWebView");
    if (!wk) return;
    Method m = class_getInstanceMethod(wk, @selector(evaluateJavaScript:completionHandler:));
    if (m) {
        qkmDYOrigEval = (void (*)(id, SEL, NSString *, void (^)(id, NSError *)))
                        method_getImplementation(m);
        method_setImplementation(m, (IMP)QKMDYHookEval);
    }
    Method m2 = class_getInstanceMethod(wk, @selector(loadRequest:));
    if (m2) {
        qkmDYOrigLoadReq = (void (*)(id, SEL, id))method_getImplementation(m2);
        method_setImplementation(m2, (IMP)QKMDYHookLoadReq);
    }
}

static void QKMDYCollect(NSString *tag) {
    NSString *ui = QKMDumpUI();
    QKMWriteFile(@"dy_ui.txt", ui);      // 原生页（订单列表也可能是原生）走这条
    QKMAppendFile(@"dy_act.log", [NSString stringWithFormat:@"\n--- native dump(%@) 节点 %lu ---",
                                  tag, (unsigned long)[ui componentsSeparatedByString:@"\n"].count]);
    QKMDYWebDump();                      // 网页页（物流详情）走这条
}

#pragma mark - 动作

static void QKMActDump(NSString *tag) {
    NSString *dump = QKMDumpUI();
    QKMWriteFile(@"hive_ui.txt", dump);
    QKMAppendFile(@"act.log", [NSString stringWithFormat:@"\n--- dump(%@) ---\n%@", tag, dump]);
}

static void QKMActDetail(void) {
    NSArray *nodes = QKMNodes();
    NSMutableArray *texts = [NSMutableArray array];
    for (NSDictionary *n in nodes) [texts addObject:n[@"t"]];
    NSDictionary *d = QKMExtractLockerDetail(texts);
    QKMAppendFile(@"act.log", [NSString stringWithFormat:@"\n--- detail ---\n%@",
        d ? [d description] : @"（没认出来）"]);
    if (d) QKMPublishDetail(d);
}

static void QKMActTap(NSString *kw, NSString *tag) {
    BOOL ok = QKMTapText(kw);
    QKMAppendFile(@"act.log", [NSString stringWithFormat:@"\n--- tap %@(%@) → %@ ---",
        kw, tag, ok ? @"成功" : @"没找到"]);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ QKMActDump(tag); });
}

static void QKMActBack(void) {
    UIViewController *vc = QKMTopVC();
    if (vc.navigationController.viewControllers.count > 1) {
        [vc.navigationController popViewControllerAnimated:YES];
    } else if (vc.presentingViewController) {
        [vc dismissViewControllerAnimated:YES completion:nil];
    } else {
        UINavigationController *nav = vc.navigationController;
        [nav popViewControllerAnimated:YES];
    }
}

#pragma mark - 扫一扫入口探测（3.5.5）

static NSArray<NSString *> *QKMCurrentTexts(void);   // 定义在下面（屏幕内可见的文字）
static void QKMAfter(NSTimeInterval t, dispatch_block_t block);   // 定义在下面

/// 扫码页最硬的证据是相机预览层：进了「扫一扫」一定挂着 AVCaptureVideoPreviewLayer。
/// 比找文字可靠 —— 扫码页的文字各版本都不一样，相机层不会骗人。
static BOOL QKMCameraLive(void) {
    UIWindow *win = [UIApplication sharedApplication].keyWindow;
    if (!win) return NO;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:win];
    NSInteger guard = 0;
    while (stack.count && guard++ < 8000) {
        UIView *v = stack.lastObject;
        [stack removeLastObject];
        for (CALayer *l in v.layer.sublayers) {
            if ([NSStringFromClass([l class]) rangeOfString:@"Capture"].location != NSNotFound)
                return YES;
        }
        for (UIView *s in v.subviews) [stack addObject:s];
    }
    return NO;
}

/// 把能帮助判断的线索都拼成一个串：无障碍标签 / 标识 / 文字 / 按钮标题 / 图片名。
/// 菜鸟首页那个「扫一扫」是个无字图标按钮，只有 accessibilityLabel 能认出来。
static NSString *QKMScanLabelOf(UIView *v) {
    NSMutableString *m = [NSMutableString string];
    @try {
        NSString *al = v.accessibilityLabel;
        if (al.length) [m appendString:al];
        NSString *ai = v.accessibilityIdentifier;
        if (ai.length) [m appendFormat:@" %@", ai];
    } @catch (__unused NSException *e) {}
    NSString *t = QKMViewText(v);
    if (t.length) [m appendFormat:@" %@", t];
    if ([v isKindOfClass:[UIButton class]]) {
        NSString *tt = [(UIButton *)v titleForState:UIControlStateNormal];
        if (tt.length) [m appendFormat:@" %@", tt];
    }
    if ([v isKindOfClass:[UIImageView class]]) {
        id img = [(UIImageView *)v image];
        if (img) {
            @try {
                NSString *n = [img valueForKey:@"_name"];
                if ([n isKindOfClass:[NSString class]] && n.length) [m appendFormat:@" %@", n];
            } @catch (__unused NSException *e) {}
        }
    }
    return m;
}

/// 按「有多像扫一扫」排序的候选控件。分数越高越可能是入口：
///   扫一扫(100) > 扫码/扫描(80) > scan 标识(70) > 单个「扫」字(45)
static NSArray<NSDictionary *> *QKMScanCandidates(void) {
    UIWindow *win = [UIApplication sharedApplication].keyWindow;
    if (!win) return @[];
    CGRect screen = win.bounds;
    NSMutableArray *out = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithObject:win];
    NSInteger guard = 0;
    while (stack.count && guard++ < 8000) {
        UIView *v = stack.lastObject;
        [stack removeLastObject];
        if (v.hidden || v.alpha < 0.05) continue;
        for (UIView *s in v.subviews) [stack addObject:s];

        NSString *lab = QKMScanLabelOf(v);
        if (!lab.length) continue;
        NSInteger score = 0;
        if ([lab rangeOfString:@"扫一扫"].location != NSNotFound) score = 100;
        else if ([lab rangeOfString:@"扫码"].location != NSNotFound ||
                 [lab rangeOfString:@"扫描"].location != NSNotFound) score = 80;
        else if ([lab.lowercaseString rangeOfString:@"scan"].location != NSNotFound) score = 70;
        else if ([lab rangeOfString:@"扫"].location != NSNotFound) score = 45;
        if (!score) continue;

        CGRect r = [v convertRect:v.bounds toView:win];
        if (r.size.width < 12 || r.size.height < 12) continue;
        if (!CGRectIntersectsRect(r, screen)) continue;   // 屏幕外的不算
        [out addObject:@{ @"v": v, @"s": @(score),
                          @"r": [NSString stringWithFormat:@"(%.0f,%.0f %.0fx%.0f)",
                                 r.origin.x, r.origin.y, r.size.width, r.size.height],
                          @"l": lab }];
    }
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSInteger sa = [a[@"s"] integerValue], sb = [b[@"s"] integerValue];
        if (sa == sb) return NSOrderedSame;
        return sa > sb ? NSOrderedAscending : NSOrderedDescending;
    }];
    return out;
}

/// 直接点一个 view：优先走它的 UIControl 祖先（能触到 touchUpInside），
/// 没有再拿中心点做 hitTest 找真正接手的控件。纯 UIImageView 图标点不动是常态，
/// 所以这里返回 NO 是有意义的信息，不是异常。
static BOOL QKMTapViewNow(UIView *v) {
    if (!v || !v.window) return NO;
    UIControl *ctl = QKMTappableAncestor(v);
    if (ctl) { [ctl sendActionsForControlEvents:UIControlEventTouchUpInside]; return YES; }
    UIWindow *win = [UIApplication sharedApplication].keyWindow;
    CGPoint pt = [v.superview convertPoint:v.center toView:win];
    UIView *hit = [win hitTest:pt withEvent:nil];
    ctl = QKMTappableAncestor(hit);
    if (ctl) { [ctl sendActionsForControlEvents:UIControlEventTouchUpInside]; return YES; }
    return NO;
}

/// 一次扫码探测的结论写盘：相机状态 + 当前页文本 + 完整视图树
static void QKMScanReport(NSString *tag, NSString *note) {
    BOOL live = QKMCameraLive();
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"\n===== scan(%@) · %@ =====\n相机=%@\n备注=%@\n",
        gQKMBid ?: @"?", tag, live ? @"已开（到了扫码页）" : @"没开", note ?: @""];
    NSArray *texts = QKMCurrentTexts();
    [s appendFormat:@"当前页文本：%@\n", [texts componentsJoinedByString:@" | "]];
    QKMWriteFile(@"scan_result.txt", s);
    QKMAppendFile(@"act.log", s);
    QKMWriteFile(@"hive_ui.txt", QKMDumpUI());
}

/// 只摸底、不点击：把候选和当前界面全写出来，供第一次接菜鸟时定位入口
static void QKMActProbe(void) {
    NSArray *cands = QKMScanCandidates();
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"\n===== probe · %@ =====\n相机=%@ 候选=%lu 个\n",
        gQKMBid ?: @"?", QKMCameraLive() ? @"开" : @"关", (unsigned long)cands.count];
    for (NSDictionary *c in cands)
        [s appendFormat:@"  [%@] %@ | %@\n", c[@"s"], c[@"r"], c[@"l"]];
    [s appendString:@"\n--- 当前界面 ---\n"];
    [s appendString:QKMDumpUI()];
    QKMWriteFile(@"scan_probe.txt", s);
    QKMAppendFile(@"act.log", s);
}

/// 走到扫码页：已经在就收工，不在就按候选点进去，再等 1.6 秒用相机层验收
static void QKMActScan(NSString *tag) {
    if (QKMCameraLive()) { QKMScanReport(tag, @"进来时相机就已经开着，不用点"); return; }

    NSArray *cands = QKMScanCandidates();
    NSMutableString *head = [NSMutableString string];
    [head appendFormat:@"\n--- scan(%@) 找入口 ---\n候选 %lu 个：",
        tag, (unsigned long)cands.count];
    for (NSDictionary *c in cands)
        [head appendFormat:@"\n   · [%@] %@ | %@", c[@"s"], c[@"r"], c[@"l"]];
    QKMAppendFile(@"act.log", head);

    if (!cands.count) { QKMScanReport(tag, @"整棵树里没有任何带「扫」的控件"); return; }

    NSDictionary *best = cands.firstObject;
    BOOL ok = QKMTapViewNow(best[@"v"]);
    QKMAppendFile(@"act.log", [NSString stringWithFormat:@"\n--- scan(%@) 点最高分「%@」→ %@ ---",
        tag, best[@"l"], ok ? @"已发送点击" : @"没找到可点的 UIControl"]);

    QKMAfter(1.6, ^{
        QKMScanReport(tag, ok ? @"点了最高分候选之后" : @"点了，但目标不是 UIControl");
    });
}

static NSArray<NSString *> *QKMCurrentTexts(void) {
    UIWindow *win = [UIApplication sharedApplication].keyWindow;
    CGRect screen = win.bounds;
    NSMutableArray *texts = [NSMutableArray array];
    for (NSDictionary *n in QKMNodes()) {
        CGRect r = CGRectMake([n[@"x"] doubleValue], [n[@"y"] doubleValue],
                              [n[@"w"] doubleValue], [n[@"h"] doubleValue]);
        if (!CGRectIntersectsRect(r, screen)) continue;   // 屏幕外（横滑的其它页）不算
        [texts addObject:n[@"t"]];
    }
    return texts;
}

static void QKMAfter(NSTimeInterval t, dispatch_block_t block) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), block);
}

static BOOL QKMTextsContain(NSArray<NSString *> *texts, NSString *kw) {
    for (NSString *t in texts) if ([t rangeOfString:kw].location != NSNotFound) return YES;
    return NO;
}

/// 真正的「自己找路」：看见取件码就收工；没看见就先点待取订单 / 待取件 / 订单 Tab，
/// 每一步都重新 dump 一遍再判断。比 SpringBoard 那边盲点一串坐标稳得多
/// （盲点会点进「柜机屏幕」示意图，那个页面只有格口没有码）。
static void QKMAutoHarvest(NSInteger depth) {
    static NSDictionary *partial = nil;
    if (depth == 0) partial = nil;

    // 0 层先看接口 JSON 有没有已经把码送到：丰巢一进订单页就会拉一次待取列表，
    // 那份 JSON 里的字段比界面上能看到的还全。拿到了就没必要再去点按钮
    // （真机上点「待取订单」经常只是在同一个页面上原地打转）。
    if (depth == 0 && qkmLastJSONHit > 0 &&
        [NSDate timeIntervalSinceReferenceDate] - qkmLastJSONHit < 120) {
        QKMAppendFile(@"act.log", @"\n--- harvest: 接口 JSON 已拿到取件码，跳过界面导航 ---");
        return;
    }

    if (depth > 6) {
        // 走到头还是没见到取件码：把拿到的部分字段（柜机 / 格口 / 运单号）先回填，
        // 卡片至少能显示「哪个柜、第几行、哪家快递」，码可以点卡片进 App 看。
        if (partial) {
            QKMAppendFile(@"act.log", [NSString stringWithFormat:
                @"\n--- harvest: 只有部分字段 ---\n%@", [partial description]]);
            QKMPublishDetail(partial);
        } else {
            QKMAppendFile(@"act.log", @"\n--- harvest: 层数到顶，放弃 ---");
            QKMActDump(@"harvest-fail");
        }
        return;
    }
    NSArray *texts = QKMCurrentTexts();
    NSDictionary *d = QKMExtractLockerDetail(texts);
    // 只有真的看到「取件码」才算收工；订单页的卡片上只有运单号 / 格口，
    // 拿到那些就停会得到一张没有码的卡片，所以还要继续往里点。
    if (d[@"code"]) {
        QKMAppendFile(@"act.log", [NSString stringWithFormat:
            @"\n--- harvest: 取到取件码（第 %ld 层）---\n%@", (long)depth, [d description]]);
        QKMPublishDetail(d);
        partial = nil;
        return;
    }
    if (d) partial = d;

    // ① 柜机屏幕示意图（只有格口没有码）：先退回去
    if (QKMTextsContain(texts, @"支持左右滑动和缩放") || QKMTextsContain(texts, @"点我取件")) {
        QKMAppendFile(@"act.log", @"\n--- harvest: 在柜机示意图，返回 ---");
        QKMActBack();
        QKMAfter(1.2, ^{ QKMAutoHarvest(depth + 1); });
        return;
    }

    // ② 订单页里的「待取订单」筛选（真的 UIButton，点了能进详情）
    if (QKMTextsContain(texts, @"待取订单")) {
        QKMAppendFile(@"act.log", @"\n--- harvest: 点「待取订单」 ---");
        QKMTapText(@"待取订单");
        QKMAfter(1.8, ^{ QKMAutoHarvest(depth + 1); });
        return;
    }

    // ③ 订单页顶部「取件(1)」分栏：丰巢会记住上次停在寄件还是取件，先切回取件
    for (NSString *t in texts) {
        if ([t hasPrefix:@"取件("] || [t hasPrefix:@"取件（"]) {
            QKMAppendFile(@"act.log", @"\n--- harvest: 切到「取件」分栏 ---");
            QKMTapText(t);
            QKMAfter(1.8, ^{ QKMAutoHarvest(depth + 1); });
            return;
        }
    }

    // ④ 已经在订单页但列表还没渲染出来：等一会儿再看，别再点一遍底部 Tab
    BOOL onOrders = QKMTextsContain(texts, @"全部订单");
    static NSInteger waits = 0;
    if (depth == 0) waits = 0;
    if (onOrders && waits < 4) {
        waits++;
        QKMAppendFile(@"act.log", [NSString stringWithFormat:
            @"\n--- harvest: 订单页还在加载，等第 %ld 次 ---", (long)waits]);
        QKMAfter(1.5, ^{ QKMAutoHarvest(depth); });   // 层数不变，只等
        return;
    }

    // ⑤ 底部「订单」Tab（UITabBarButton）。
    //    放在首页那张「待取件」大卡前面：大卡是自绘视图，没有 UIControl 祖先，
    //    点了不生效（真机验证过会原地打转），订单页里的按钮才是稳的。
    if (!onOrders && QKMTextsContain(texts, @"订单")) {
        QKMAppendFile(@"act.log", @"\n--- harvest: 点底部「订单」 ---");
        QKMTapText(@"订单");
        QKMAfter(2.2, ^{ QKMAutoHarvest(depth + 1); });
        return;
    }

    // ⑥ 首页 / 订单页上的待取件卡片（兜底）
    if (QKMTextsContain(texts, @"待取件")) {
        QKMAppendFile(@"act.log", @"\n--- harvest: 点「待取件」卡片 ---");
        QKMTapText(@"待取件");
        QKMAfter(1.8, ^{ QKMAutoHarvest(depth + 1); });
        return;
    }

    QKMAppendFile(@"act.log", @"\n--- harvest: 没找到入口，放弃 ---");
    QKMActDump(@"harvest-nowhere");
}

static void QKMHandleAction(CFNotificationCenterRef c, void *o, CFStringRef name,
                            const void *obj, CFDictionaryRef info) {
    NSString *n = (__bridge NSString *)name;
    if (![n hasPrefix:@"com.assitdev.qkm.act."]) return;
    NSString *act = [n substringFromIndex:@"com.assitdev.qkm.act.".length];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @autoreleasepool {
            if ([act isEqualToString:@"dytap"]) {
                NSString *kw = [NSString stringWithContentsOfFile:
                    [QKMPDir() stringByAppendingPathComponent:@"dy_cmd.txt"]
                    encoding:NSUTF8StringEncoding error:nil];
                kw = [kw stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                BOOL ok = QKMTapText(kw);
                QKMAppendFile(@"dy_act.log", [NSString stringWithFormat:
                    @"\n--- dytap 「%@」 → %@ ---", kw, ok ? @"已点" : @"没找到"]);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ QKMDYCollect(@"after-tap"); });
            }
            else if ([act isEqualToString:@"dydump"])  QKMDYCollect(@"manual");
            else if ([act isEqualToString:@"dyui"])   QKMDYCollect(@"ui");
            else if ([act isEqualToString:@"dump"])   QKMActDump(@"manual");
            else if ([act isEqualToString:@"detail"]) QKMActDetail();
            else if ([act isEqualToString:@"harvest"]) QKMAutoHarvest(0);
            else if ([act isEqualToString:@"back"])   QKMActBack();
            else if ([act isEqualToString:@"orders"]) QKMActTap(@"订单", @"orders");
            else if ([act isEqualToString:@"pickup"]) QKMActTap(@"待取", @"pickup");
            else if ([act isEqualToString:@"first"])  QKMActTap(@"柜", @"first");
            else if ([act isEqualToString:@"mine"])   QKMActTap(@"我的", @"mine");
            else if ([act isEqualToString:@"home"])   QKMActTap(@"首页", @"home");
            else if ([act isEqualToString:@"probe"])  QKMActProbe();
            else if ([act isEqualToString:@"scan"])   QKMActScan(@"manual");
            else if ([act isEqualToString:@"scanall"]) {
                QKMActDump(@"scanall");
                QKMActDetail();
            }
        }
    });
}

#pragma mark - 入口

void QKMAppProbeInit(NSString *bundleID) {
    static BOOL inited = NO;
    if (inited) return;
    inited = YES;
    gQKMBid = [bundleID copy];

    QKMInstallJSONHook();
    if (QKMDYMode()) QKMDYInstallHooks();

    // 固定名字逐个注册（Darwin center 只对具名通知可靠回调，NULL 观察会丢）
    CFNotificationCenterRef nc = CFNotificationCenterGetDarwinNotifyCenter();
    NSArray *acts = @[@"dump", @"detail", @"back", @"orders", @"pickup",
                      @"first", @"mine", @"home", @"scanall", @"harvest",
                      @"probe", @"scan", @"dydump", @"dyui", @"dytap"];
    for (NSString *a in acts) {
        NSString *nm = [@"com.assitdev.qkm.act." stringByAppendingString:a];
        CFNotificationCenterAddObserver(nc, NULL, QKMHandleAction,
            (__bridge CFStringRef)nm, NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        NSString *boot = [NSString stringWithFormat:@"探针已进 %@ · %@\n", bundleID,
                          [[NSDate date] description]];
        QKMWriteFile(QKMDYMode() ? @"dy_boot.txt" : @"hive_boot.txt", boot);
        QKMAppendFile(@"act.log", [NSString stringWithFormat:
            @"\n=== 探针启动 %@ · %@ ===\n", bundleID, [[NSDate date] description]]);
        if (QKMDYMode()) QKMAppendFile(@"dy_act.log", boot);
    });
}
