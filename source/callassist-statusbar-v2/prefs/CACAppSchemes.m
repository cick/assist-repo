//
//  CACAppSchemes.m
//  「已装 App 的 URL Scheme」列表页（v0.9.48 新增，v0.9.49 改为后台枚举）
//
//  为什么需要这一页：
//    长按天气悬浮窗想打开第三方天气 App（典型：彩云天气），必须知道它注册的
//    URL Scheme。而 Scheme 各版本不一样、网上抄来的经常是错的
//    （`caiyunweather://weather` 就是一条：装在设备上的彩云根本没注册它，
//      openURL 静默失败 → 现象就是「点了没反应」）。
//    与其继续猜，不如把设备上真正装了哪些 App、各自声明了哪些 Scheme 直接列出来。
//
//  这一页做什么：
//    · 点整行 / 右侧「打开」 → 按 **bundle id** 拉起该 App（不依赖任何 Scheme 注册）
//    · 右侧「复制」          → 把该 App 的 URL Scheme 写进剪贴板，
//                              可直接粘到「长按打开目标 = 第三方天气」的 URL Scheme 框
//    · 读不到 Scheme 的 App   → 显示包名，「复制」退回复制包名（包名也能被长按直接用）
//
//  ★ v0.9.49：**枚举必须放后台线程**
//    上一版在 `-specifiers` 的取值路径里同步枚举了设备上全部 App（每个还探 4 个
//    selector、必要时读一次包内 Info.plist），几百个 App 全跑在主线程上 ——
//    Preferences.app 直接触发看门狗被系统杀掉，用户看到的就是「点进去就闪退」。
//    现在：主线程只做「读缓存 / 画占位」，慢活全部丢到全局队列，回来再 reload。
//
//  实现要点：
//    · LSApplicationWorkspace 全部走 NSClassFromString + objc_msgSend，
//      不硬链接私有框架、不 dlopen（设置 App 里本来就有这个类）。
//    · 枚举值取自「proxy 数组型属性 → proxy 的 info 字典 → 直接读 App 包内 Info.plist」
//      三路兜底，任一路成功即返回；到底哪一路成功会写进诊断日志。
//    · 行点击在控制器里接管（`tableView:didSelectRowAtIndexPath:`），
//      不走框架的「PSLinkCell → push detail」那条路（detail 为 nil 会崩）。
//    · 本页是**只读工具**，不写任何插件设置。
//

#import "CACCells.h"          // 顺带拿到 CACPrefsDomain / CACPrefsNotify
#import <objc/message.h>

#pragma mark - 诊断日志

/// 写到 /var/mobile/Library/Preferences/com.dev.callassiststatusbar.appschemes.log
/// （枚举命中情况 / 打开结果 / 复制结果；排查「这页列不出 Scheme」时看它）
/// 设置 App 沙箱可能不让写，所以退路是临时目录 —— 写不进去也绝不影响功能。
static void CACAppSchemeLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], msg];
        NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];

        NSArray<NSString *> *paths = @[
            @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.appschemes.log",
            [NSTemporaryDirectory() stringByAppendingPathComponent:@"callassist-appschemes.log"]
        ];
        for (NSString *path in paths) {
            if (!path) continue;
            NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
            if (fh) {
                @try { [fh seekToEndOfFile]; [fh writeData:data]; [fh closeFile]; return; }
                @catch (NSException *e) { @try { [fh closeFile]; } @catch (NSException *e2) {} }
            } else if ([data writeToFile:path atomically:NO]) {
                return;
            }
        }
    } @catch (NSException *e) {}
}

#pragma mark - LSApplicationWorkspace（私有框架，运行时取）

/// 懒加载并缓存 workspace 类（每进程一次）
static id CACAWWorkspace(void) {
    static id ws; static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class cls = NSClassFromString(@"LSApplicationWorkspace");
        if (!cls) return;
        SEL s = NSSelectorFromString(@"defaultWorkspace");
        if (![cls respondsToSelector:s]) return;
        ws = ((id (*)(id, SEL))objc_msgSend)((id)cls, s);
    });
    return ws;
}

static id CACAWCall(id obj, NSString *selName) {
    SEL s = NSSelectorFromString(selName);
    if (!obj || ![obj respondsToSelector:s]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(obj, s);
}

static NSString *CACAWStr(id obj, NSString *selName) {
    id v = CACAWCall(obj, selName);
    return [v isKindOfClass:[NSString class]] ? (NSString *)v : nil;
}

/// 已装 App 的全部 proxy（`allInstalledApplications` 与 `allApplications` 两代 API 都取，
/// 兼容 iOS 版本差异；两边重复的靠调用方按 bundle id 去重）
static NSArray *CACAWAllApps(void) {
    id w = CACAWWorkspace();
    if (!w) return nil;
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *name in @[@"allInstalledApplications", @"allApplications"]) {
        id arr = CACAWCall(w, name);
        if ([arr isKindOfClass:[NSArray class]] && [(NSArray *)arr count])
            [out addObjectsFromArray:(NSArray *)arr];
    }
    return out.count ? out : nil;
}

/// 按 bundle id 拉起 App（不依赖 Scheme 注册）
static BOOL CACAWOpenBundleID(NSString *bid) {
    if (![bid isKindOfClass:[NSString class]] || bid.length == 0) return NO;
    id w = CACAWWorkspace();
    if (!w) return NO;
    @try {
        SEL s1 = NSSelectorFromString(@"openApplicationWithBundleID:");
        if ([w respondsToSelector:s1] && ((BOOL (*)(id, SEL, id))objc_msgSend)(w, s1, bid)) return YES;

        // 老/新系统上的另一条路；它不返回结果，调用成功即当成功
        SEL s2 = NSSelectorFromString(@"launchApplicationWithIdentifier:suspended:");
        if ([w respondsToSelector:s2]) {
            ((void (*)(id, SEL, id, BOOL))objc_msgSend)(w, s2, bid, NO);
            return YES;
        }
    } @catch (NSException *e) {}
    return NO;
}

#pragma mark - 挖 URL Scheme

/// 从任意「Info.plist 形态」的字典里取 CFBundleURLSchemes
static NSArray<NSString *> *CACAWSchemesFromInfo(id info) {
    if (![info isKindOfClass:[NSDictionary class]]) return nil;
    id types = ((NSDictionary *)info)[@"CFBundleURLTypes"];
    if (![types isKindOfClass:[NSArray class]]) return nil;

    NSMutableArray *out = [NSMutableArray array];
    for (id t in (NSArray *)types) {
        if (![t isKindOfClass:[NSDictionary class]]) continue;
        id ss = ((NSDictionary *)t)[@"CFBundleURLSchemes"];
        if (![ss isKindOfClass:[NSArray class]]) continue;
        for (id s in (NSArray *)ss) {
            if ([s isKindOfClass:[NSString class]] && [(NSString *)s length] && ![out containsObject:s])
                [out addObject:s];
        }
    }
    return out.count ? out : nil;
}

/// 三路兜底取一个 App 注册的 URL Scheme
static NSArray<NSString *> *CACAWSchemes(id p) {
    @try {
        // ① proxy 直接给的数组型属性（不同系统叫法不同，能中的那个就用）
        for (NSString *sel in @[@"URLSchemes", @"claimedURLSchemes",
                                @"schemes", @"CFBundleURLSchemes"]) {
            id v = CACAWCall(p, sel);
            if (![v isKindOfClass:[NSArray class]]) continue;
            NSMutableArray *out = [NSMutableArray array];
            for (id x in (NSArray *)v)
                if ([x isKindOfClass:[NSString class]] && [(NSString *)x length]) [out addObject:x];
            if (out.count) return out;
        }

        // ② proxy 上的 info 字典 / CFBundleURLTypes
        for (NSString *sel in @[@"infoDictionary", @"_infoDictionary", @"appInfo",
                                @"bundleInfoDictionary", @"_bundleInfoDictionary",
                                @"CFBundleURLTypes"]) {
            NSArray *r = CACAWSchemesFromInfo(CACAWCall(p, sel));
            if (r.count) return r;
        }

        // ③ 直接读 App 包里的 Info.plist（沙箱允许时最靠得住）
        id u = CACAWCall(p, @"bundleURL");
        if ([u isKindOfClass:[NSURL class]]) {
            NSString *pl = [[(NSURL *)u path] stringByAppendingPathComponent:@"Info.plist"];
            NSArray *r = CACAWSchemesFromInfo([NSDictionary dictionaryWithContentsOfFile:pl]);
            if (r.count) return r;
        }
    } @catch (NSException *e) {}
    return nil;
}

#pragma mark - 枚举成行数据

/// 单行最多显示多少个 Scheme（避免一行被塞爆）
static NSString *CACAWJoinedSchemes(NSArray<NSString *> *ss) {
    if (ss.count <= 4) return [ss componentsJoinedByString:@"  |  "];
    NSArray *head = [ss subarrayWithRange:NSMakeRange(0, 4)];
    return [NSString stringWithFormat:@"%@  |  ……（共 %lu 个）",
            [head componentsJoinedByString:@"  |  "], (unsigned long)ss.count];
}

/// ★ 慢活本体：枚举全部已装 App（**只能在后台队列调用**）。
/// 返回 [{ name, bid, schemes[], sys }]，第三方 App 在前、系统 App 在后，各自按名称排。
static NSArray<NSDictionary *> *CACAppRowsBuild(void) {
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet   *seen = [NSMutableSet set];

    for (id p in CACAWAllApps()) {
        @try {
            NSString *bid = CACAWStr(p, @"bundleIdentifier");
            if (bid.length == 0 || [seen containsObject:bid]) continue;
            [seen addObject:bid];

            // ★ itemName 便宜、localizedName 要做本地化查询（真机上很慢）—— 便宜的先取
            NSString *name = CACAWStr(p, @"itemName");
            if (name.length == 0) name = CACAWStr(p, @"localizedName");
            if (name.length == 0) name = bid;

            NSArray *ss = CACAWSchemes(p);
            [out addObject:@{ @"name": name, @"bid": bid,
                              @"schemes": ss ?: @[],
                              @"sys": @([bid hasPrefix:@"com.apple."]) }];
        } @catch (NSException *e) {}
    }

    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        BOOL sa = [a[@"sys"] boolValue], sb = [b[@"sys"] boolValue];
        if (sa != sb) return sa ? NSOrderedDescending : NSOrderedAscending;
        return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
    }];

    NSUInteger withScheme = 0;
    for (NSDictionary *a in out) if ([(NSArray *)a[@"schemes"] count]) withScheme++;

    NSMutableString *head = [NSMutableString stringWithFormat:
        @"[enum] 共 %lu 个 App，%lu 个读到 URL Scheme",
        (unsigned long)out.count, (unsigned long)withScheme];
    NSUInteger shown = 0;
    for (NSDictionary *a in out) {
        if ([(NSArray *)a[@"schemes"] count] == 0) continue;
        [head appendFormat:@" | %@=%@", a[@"name"],
             [(NSArray *)a[@"schemes"] componentsJoinedByString:@","]];
        if (++shown >= 3) break;
    }
    if (out.count > 0 && withScheme == 0) [head appendString:@" | !! 三路兜底全没命中，Scheme 拿不到"];
    CACAppSchemeLog(@"%@", head);

    return out;
}

/// 枚举结果缓存（**只在主线程读写**）。nil = 还没建好。
static NSArray<NSDictionary *> *gCACRows    = nil;
static BOOL                      gCACBuilding = NO;

/// 「只显示有 URL Scheme 的 App」开关（默认开）
static BOOL CACAppOnlyWithScheme(void) {
    @try {
        id v = (__bridge_transfer id)CFPreferencesCopyAppValue(
            (__bridge CFStringRef)@"cacAppSchemeOnlyWithScheme",
            (__bridge CFStringRef)CACPrefsDomain);
        if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v boolValue];
    } @catch (NSException *e) {}
    return YES;
}

#pragma mark - 自定义 cell：名称 + 详情 + 右侧 [打开][复制]

@interface CACAppSchemeCell : PSTableCell
@end

/// 私有方法的**前置声明**：下面这些方法在调用点之后才定义，
/// 声明一下才不会被 -Werror 的「instance method not found」卡住。
@interface CACAppSchemeCell ()
- (void)cacBuild;
- (UIButton *)cacMakeButton:(NSString *)title;
- (void)cacApplyText;
- (void)cacFlash:(UIButton *)b text:(NSString *)t;
@end

@implementation CACAppSchemeCell {
    UIButton *_openBtn;
    UIButton *_copyBtn;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style
              reuseIdentifier:(NSString *)reuseIdentifier
                    specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:UITableViewCellStyleSubtitle
                reuseIdentifier:reuseIdentifier
                      specifier:specifier];
    if (self) [self cacBuild];
    return self;
}

- (void)cacBuild {
    _openBtn = [self cacMakeButton:@"打开"];
    _copyBtn = [self cacMakeButton:@"复制"];
    [_openBtn addTarget:self action:@selector(cacOpenTapped:)
       forControlEvents:UIControlEventTouchUpInside];
    [_copyBtn addTarget:self action:@selector(cacCopyTapped:)
       forControlEvents:UIControlEventTouchUpInside];

    // 右侧两个按钮：容器固定宽度，和「打开天气 App」那两个按钮一个路子
    UIView *acc = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 136, 32)];
    _openBtn.frame = CGRectMake(0,   0, 64, 32);
    _copyBtn.frame = CGRectMake(72,  0, 64, 32);
    [acc addSubview:_openBtn];
    [acc addSubview:_copyBtn];
    self.accessoryView = acc;

    self.selectionStyle = UITableViewCellSelectionStyleDefault;
    self.textLabel.numberOfLines = 1;
    self.detailTextLabel.numberOfLines = 2;
    self.detailTextLabel.font = [UIFont systemFontOfSize:11];
    self.detailTextLabel.textColor = [UIColor secondaryLabelColor];
}

- (UIButton *)cacMakeButton:(NSString *)title {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    b.layer.cornerRadius = 6.0;
    b.layer.borderWidth = 1.0;
    b.layer.borderColor = [UIColor systemBlueColor].CGColor;
    return b;
}

- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    @try { [super refreshCellContentsWithSpecifier:specifier]; } @catch (NSException *e) {}
    [self cacApplyText];
}

/// ★ 两个点都要写：`refreshCellContentsWithSpecifier:` **和** `layoutSubviews`。
///   PSTableCell 会在刷新时按 specifier 的 label/detail/subtitle 重填内置 label
///   （本工程 CACCellBase 就是因此要把它们藏掉），只写一次会被框架覆盖成空白。
- (void)layoutSubviews {
    [super layoutSubviews];
    [self cacApplyText];
}

- (void)cacApplyText {
    @try {
        PSSpecifier *specifier = self.specifier;
        NSString *name = [specifier propertyForKey:@"cacName"];
        NSString *bid  = [specifier propertyForKey:@"cacBundleID"];
        NSString *sch  = [specifier propertyForKey:@"cacScheme"];

        self.selectionStyle = UITableViewCellSelectionStyleDefault;
        self.textLabel.text = name.length ? name : bid;

        NSMutableString *d = [NSMutableString string];
        if ([sch isKindOfClass:[NSString class]] && sch.length) {
            [d appendFormat:@"URL Scheme：%@", sch];
        } else {
            [d appendString:@"未读到 URL Scheme（右侧「复制」将复制包名）"];
        }
        if ([bid isKindOfClass:[NSString class]] && bid.length) [d appendFormat:@"\n%@", bid];
        self.detailTextLabel.text = d;
    } @catch (NSException *e) {}
}

/// 点「打开」→ 按包名拉起
- (void)cacOpenTapped:(UIButton *)b {
    @try {
        NSString *bid = [self.specifier propertyForKey:@"cacBundleID"];
        BOOL ok = CACAWOpenBundleID(bid);
        CACAppSchemeLog(@"[open] %@ -> %@", bid, ok ? @"OK" : @"失败");
        if (!ok) [self cacFlash:b text:@"失败"];
    } @catch (NSException *e) {}
}

/// 点「复制」→ 有 Scheme 复制 Scheme，没有就复制包名
- (void)cacCopyTapped:(UIButton *)b {
    @try {
        id s = [self.specifier propertyForKey:@"cacScheme"];
        if (![s isKindOfClass:[NSString class]] || [(NSString *)s length] == 0)
            s = [self.specifier propertyForKey:@"cacBundleID"];
        if (![s isKindOfClass:[NSString class]] || [(NSString *)s length] == 0) return;

        [UIPasteboard generalPasteboard].string = (NSString *)s;
        CACAppSchemeLog(@"[copy] %@", s);
        [self cacFlash:b text:@"已复制"];
    } @catch (NSException *e) {}
}

/// 按钮文案闪一下再还原（比弹 alert 轻，不打断）
- (void)cacFlash:(UIButton *)b text:(NSString *)t {
    if (!b) return;
    NSString *old = [b titleForState:UIControlStateNormal];
    [b setTitle:t forState:UIControlStateNormal];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @try { [b setTitle:old forState:UIControlStateNormal]; } @catch (NSException *e) {}
    });
}

@end

#pragma mark - 列表控制器（不读 plist，行全部由枚举结果现搭）

@interface CACAppSchemeListController : PSListController
@end

@interface CACAppSchemeListController ()
- (NSArray *)cacBuildSpecifiers;
- (void)cacKickEnumerationIfNeeded;
- (void)cacRebuild;
@end

@implementation CACAppSchemeListController {
    NSArray *_cacBuilt;      // 建好的 specifier 数组（开关一变就置 nil 重建）
}

- (void)viewDidLoad {
    @try { [super viewDidLoad]; } @catch (NSException *e) {}
    self.title = @"已装 App 的 URL Scheme";
    [self cacKickEnumerationIfNeeded];
}

/// ★ 不复用父类缓存：本页的行是现算的，父类 ivar 必须和我们自己的缓存同步写。
- (NSArray *)specifiers {
    if (_cacBuilt) return _cacBuilt;
    NSArray *built = [self cacBuildSpecifiers];
    if (![built isKindOfClass:[NSArray class]]) built = @[];
    _cacBuilt = built;
    @try { [self setValue:built forKey:@"specifiers"]; } @catch (NSException *e) {}
    return built;
}

/// 后台枚举（几百个 App，真机上要好几秒）——**绝不能挡在主线程上**，
/// 否则 Preferences.app 会被看门狗杀掉，用户看到的就是「点进去就闪退」。
- (void)cacKickEnumerationIfNeeded {
    if (gCACRows || gCACBuilding) return;
    gCACBuilding = YES;
    CACAppSchemeLog(@"[enum] 开始后台枚举已装 App…");

    __weak CACAppSchemeListController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *rows = CACAppRowsBuild();          // 慢活全在这里
        dispatch_async(dispatch_get_main_queue(), ^{
            gCACRows     = rows;
            gCACBuilding = NO;
            CACAppSchemeListController *s = weakSelf;
            if (s) [s cacRebuild];
        });
    });
}

/// 丢掉旧缓存并重画（主线程）
- (void)cacRebuild {
    _cacBuilt = nil;
    @try { [self setValue:nil forKey:@"specifiers"]; } @catch (NSException *e) {}
    if (self.isViewLoaded) { @try { [self reloadSpecifiers]; } @catch (NSException *e) {} }
}

- (NSArray *)cacBuildSpecifiers {
    NSMutableArray *arr = [NSMutableArray array];
    @try {
        NSArray<NSDictionary *> *apps = gCACRows;

        PSSpecifier *g = [PSSpecifier groupSpecifierWithName:@"已装 App 的 URL Scheme"];
        if (!apps) {
            [g setProperty:@"正在后台枚举已装 App，请稍候……（枚举完本页会自动刷新）"
                    forKey:@"footerText"];
            [arr addObject:g];
            [self cacKickEnumerationIfNeeded];
            return arr;
        }

        NSUInteger withScheme = 0;
        for (NSDictionary *a in apps) if ([(NSArray *)a[@"schemes"] count]) withScheme++;

        [g setProperty:[NSString stringWithFormat:
            @"共 %lu 个 App，其中 %lu 个声明了 URL Scheme。\n"
             "点整行或右侧「打开」= 拉起该 App（按包名，不依赖 Scheme）；右侧「复制」= 把它的 URL Scheme "
             "复制到剪贴板，可直接粘到上一页的「第三方天气 URL Scheme」里。\n"
             "本页只用来查 Scheme，不改任何设置。",
            (unsigned long)apps.count, (unsigned long)withScheme]
                 forKey:@"footerText"];
        [arr addObject:g];

        PSSpecifier *sw = [PSSpecifier preferenceSpecifierNamed:@"只显示有 URL Scheme 的 App"
                                                         target:self
                                                            set:@selector(setPreferenceValue:specifier:)
                                                            get:@selector(readPreferenceValue:)
                                                         detail:nil
                                                           cell:6            // PSSwitchCell
                                                           edit:nil];
        [sw setProperty:@"cacAppSchemeOnlyWithScheme" forKey:@"key"];
        [sw setProperty:CACPrefsDomain forKey:@"defaults"];
        [sw setProperty:@YES forKey:@"default"];
        [arr addObject:sw];

        [arr addObject:[PSSpecifier groupSpecifierWithName:@""]];

        // 自定义 cell 类解析不到就别用，免得框架拿到 nil 类
        BOOL hasCellCls = (NSClassFromString(@"CACAppSchemeCell") != nil);

        NSUInteger cap = 0;
        BOOL only = CACAppOnlyWithScheme();
        for (NSDictionary *a in apps) {
            if (cap >= 400) break;                       // 兜底：极端机型上别把表撑爆
            NSArray *ss = a[@"schemes"];
            if (only && ss.count == 0) continue;
            cap++;

            PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:a[@"name"]
                                                             target:nil
                                                                set:nil
                                                                get:nil
                                                             detail:nil
                                                               cell:2
                                                               edit:nil];
            if (hasCellCls) [sp setProperty:@"CACAppSchemeCell" forKey:@"cellClass"];
            [sp setProperty:@94 forKey:@"height"];
            [sp setProperty:a[@"name"] forKey:@"cacName"];
            [sp setProperty:a[@"bid"]  forKey:@"cacBundleID"];
            if (ss.count) [sp setProperty:CACAWJoinedSchemes(ss) forKey:@"cacScheme"];
            [arr addObject:sp];
        }
        [arr addObject:[PSSpecifier groupSpecifierWithName:@""]];
    } @catch (NSException *e) {
        CACAppSchemeLog(@"[build] 建表异常：%@", e);
    }
    return arr;
}

#pragma mark 行点击：自己接管（**不要**让框架走「PSLinkCell → push detail」那条路，
#pragma mark 我们的 specifier 没有 detail 类，框架 push nil 会直接崩）

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    @try {
        NSArray *list = [self specifiers];
        if (indexPath.row < (NSInteger)list.count) {
            PSSpecifier *sp = list[indexPath.row];
            NSString *bid = [sp propertyForKey:@"cacBundleID"];
            if ([bid isKindOfClass:[NSString class]] && bid.length) {
                BOOL ok = CACAWOpenBundleID(bid);
                CACAppSchemeLog(@"[tap-open] %@ -> %@", bid, ok ? @"OK" : @"失败");
            }
        }
    } @catch (NSException *e) {}
    @try { [tableView deselectRowAtIndexPath:indexPath animated:YES]; } @catch (NSException *e) {}
}

#pragma mark 偏好读写（本页只用一个开关，仍强制走插件自己的 domain）

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    @try {
        NSString *key = [specifier propertyForKey:@"key"];
        if (![key isKindOfClass:[NSString class]] || key.length == 0) return @NO;
        id v = (__bridge_transfer id)CFPreferencesCopyAppValue(
            (__bridge CFStringRef)key, (__bridge CFStringRef)CACPrefsDomain);
        if (v == nil) v = [specifier propertyForKey:@"default"];
        return v ?: @NO;
    } @catch (NSException *e) { return @NO; }
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    @try {
        NSString *key = [specifier propertyForKey:@"key"];
        if (![key isKindOfClass:[NSString class]] || key.length == 0) return;
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)(value ?: @NO),
                                 (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);

        // 开关变了 → 整个列表要重筛（枚举结果本身还有缓存，不用重跑）
        [self cacRebuild];
    } @catch (NSException *e) {}
}

@end
