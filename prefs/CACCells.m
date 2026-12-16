//
//  CACCells.m
//  CallAssist 状态栏与图标 —— 原版风格自定义 cell
//

#import "CACCells.h"
#import "../src/CACWeatherTemplates.h"   // ★ v0.9.75：模板库缩略图路径
#import "CACFormatEditor.h"
#import "../src/CACLayoutPresets.h"   // ★ v0.9.16：布局键 / 布局记忆（与 dylib 共用同一份表）
#import <math.h>
#import <notify.h>   // ★ v0.9.134：notifyd state 通道

NSString *const CACPrefsDomain = @"com.dev.callassiststatusbar";
NSString *const CACPrefsNotify = @"com.dev.callassiststatusbar/prefs";

#pragma mark - 偏好读写（自带，不依赖 PSSpecifier 私有存取器）

id CACCellReadValue(PSSpecifier *sp) {
    if (!sp) return nil;
    NSString *key = [sp propertyForKey:@"key"];
    if ([key isKindOfClass:[NSString class]] && key.length > 0) {
        CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)CACPrefsDomain);
        if (v) return (__bridge_transfer id)v;
    }
    return [sp propertyForKey:@"default"];
}

/// ★ v0.9.141：把整个偏好域导出到插件可读的镜像文件。
///
/// 为什么必须是「整个域」而不是只写当前这个 key：MobilePhone 读不到
/// CFPreferences，插件侧只能靠这份文件；只写一个键的话，其它键会缺失
/// 而回落到默认值（表现就是"改了 A，B 又变回去了"）。
/// 写法：先写临时文件再 rename，避免 App 读到半截 plist。
static void CACCellDumpMirror(void) {
    @try {
        CFPropertyListRef all = CFPreferencesCopyMultiple(NULL,
                                                          (__bridge CFStringRef)CACPrefsDomain,
                                                          kCFPreferencesCurrentUser,
                                                          kCFPreferencesAnyHost);
        NSDictionary *d = all ? (__bridge_transfer NSDictionary *)all : nil;
        if (d.count == 0) return;

        NSString *dir = @"/var/jb/usr/share/callassist";
        NSFileManager *fm = [NSFileManager defaultManager];
        if (![fm fileExistsAtPath:dir]) [fm createDirectoryAtPath:dir
                                      withIntermediateDirectories:YES
                                                       attributes:nil
                                                            error:NULL];
        NSString *tmp = [dir stringByAppendingPathComponent:@".prefs.plist.tmp"];
        NSString *dst = [dir stringByAppendingPathComponent:@"prefs.plist"];
        if ([d writeToFile:tmp atomically:YES]) {
            [fm removeItemAtPath:dst error:NULL];
            [fm moveItemAtPath:tmp toPath:dst error:NULL];
        }
    } @catch (NSException *e) {}
}

/// ★ v0.9.295：对外暴露的镜像导出（通用排序页写值后调用）
void CACDumpPrefsMirror(void) { CACCellDumpMirror(); }

void CACCellWriteValue(PSSpecifier *sp, id value) {
    if (!sp) return;
    NSString *key = [sp propertyForKey:@"key"];
    if (![key isKindOfClass:[NSString class]] || key.length == 0) return;
    if (value == nil) value = @"";
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)value,
                             (__bridge CFStringRef)CACPrefsDomain);
    // ★ v0.9.202：录音 Tab 有 recManage（集成录音管理）/ recTabEnable（旧名）两条历史键，
    //   现在表里只留 recManage 一个开关；旧键同步写，避免老配置把新开关拽回关闭。
    //   必须在 DumpMirror 之前写，镜像里两个键都要有，MobilePhone 才读得到。
    if ([key isEqualToString:@"recManage"] || [key isEqualToString:@"recTabEnable"]) {
        NSString *other = [key isEqualToString:@"recManage"] ? @"recTabEnable" : @"recManage";
        CFPreferencesSetAppValue((__bridge CFStringRef)other,
                                 (__bridge CFPropertyListRef)value,
                                 (__bridge CFStringRef)CACPrefsDomain);
    }
    CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
    CACCellDumpMirror();                     // ★ v0.9.141 见下
    // ★ v0.9.134：Darwin 通知的 userInfo 不跨进程（dylib 收到恒为 NULL，真机实锤）。
    //   t9Enable 改走 notifyd state 传值：state 按「通知名」存在 notifyd 进程里，
    //   任何进程 register_check 拿 token 即可读写 —— 这是 dylib 实际读取的真值通道
    //   （魔数 0xCAC91334 在高 32 位，须与 CACT9.m 一致）。token 常驻不注销。
    if ([key isEqualToString:@"t9Enable"]) {
        static int sT9StateToken = -1;
        if (sT9StateToken < 0 &&
            notify_register_check("com.dev.callassiststatusbar.t9state", &sT9StateToken) != NOTIFY_STATUS_OK) {
            sT9StateToken = -1;
        }
        if (sT9StateToken >= 0) {
            BOOL on = [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : NO;
            uint32_t rc = notify_set_state(sT9StateToken, (0xCAC91334ULL << 32) | (uint64_t)(on ? 1u : 0u));
            if (rc != NOTIFY_STATUS_OK)
                NSLog(@"[CAC] t9 state write FAIL rc=%u (SpringBoard 会在同一条通知里兜底重写)", rc);
        }
    }
    // ★ v0.9.131：把本次改动随通知带出去。跨进程 userInfo 不会被投递（见上），
    //   但同进程内的监听者（如本 bundle 的 cell 刷新）仍需要它触发。
    NSDictionary *info = @{@"key": key, @"value": value};
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)CACPrefsNotify,
                                         NULL, (__bridge CFDictionaryRef)info, true);
}

NSString *CACCellSubtitle(PSSpecifier *sp) {
    id s = [sp propertyForKey:@"subtitle"];
    if ([s isKindOfClass:[NSString class]] && ((NSString *)s).length > 0) return s;
    return nil;
}

#pragma mark - 布局记忆（v0.9.16）

/// 当前选中的格式号（timeFormat）
static NSInteger CACCellCurrentFormatIndex(void) {
    NSInteger idx = 4;
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)@"timeFormat",
                                                    (__bridge CFStringRef)CACPrefsDomain);
    if (v) idx = (NSInteger)[(__bridge_transfer id)v integerValue];
    if (idx < 0 || idx > 13) idx = 4;
    return idx;
}

/// 用户手改某个布局键 → 把「当前 6 个布局键的完整快照」记进 timeLayout_<当前格式>。
///
/// 为什么要整份快照：只记一个键的话，切到别的格式（会写那套推荐布局）再切回来，
/// 其余 5 个键就变成别的格式的值了。整份快照 + 切回来整份还原 = 用户怎么调就怎么在。
static void CACCellRememberLayoutSnapshot(void) {
    @try {
        NSMutableDictionary *snap = [NSMutableDictionary dictionary];
        for (NSString *k in CACLayoutKeys()) {
            CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)k,
                                                            (__bridge CFStringRef)CACPrefsDomain);
            if (v) snap[k] = (__bridge_transfer id)v;
        }
        if (snap.count == 0) return;
        CFPreferencesSetAppValue(
            (__bridge CFStringRef)CACLayoutMemoryKey(CACCellCurrentFormatIndex()),
            (__bridge CFPropertyListRef)snap,
            (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
    } @catch (NSException *e) {}
}

/// 某个 key 是不是布局键（行距 / 位置上下 / 位置左右 / 宽度 / 高度 / 对齐）
static BOOL CACCellIsLayoutKey(id key) {
    if (![key isKindOfClass:[NSString class]]) return NO;
    return [CACLayoutKeys() containsObject:(NSString *)key];
}

/// 偏好变更通知：dylib 切格式时会把该格式的布局写回这几个键，
/// 页面上的数字必须跟着变，否则用户会以为「点了没生效」。
static void CACCellPrefsNotifyCallback(CFNotificationCenterRef center,
                                       void *observer,
                                       CFStringRef name,
                                       const void *object,
                                       CFDictionaryRef userInfo) {
    id cell = (__bridge id)observer;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [(CACCellBase *)cell cacPrefsChanged]; } @catch (NSException *e) {}
    });
}

#pragma mark - 行高

// cellClass 可能是 NSString（plist 里写的）或 Class（PreferenceLoader 转换后）
static NSString *CACCellClassName(PSSpecifier *sp) {
    id c = [sp propertyForKey:@"cellClass"];
    if ([c isKindOfClass:[NSString class]]) return c;
    if (c) return NSStringFromClass((Class)c);
    return nil;
}

// 段数很多（≥6）时不再用可滑动的 UISegmentedControl，而改用【按钮网格】，
// 每行固定 6 个、多余换行（格式一~十三 + 无格式 = 14 项 → 6+6+2 三行）。
static NSInteger CACSegmentGridCount(NSArray *titles) {
    return [titles isKindOfClass:[NSArray class]] ? (NSInteger)titles.count : 0;
}
static BOOL CACSegmentIsGrid(NSArray *titles) {
    return CACSegmentGridCount(titles) >= 6;
}
// 网格每行固定 6 个（用户要求：格式一~十三 + 无格式 = 14 项 → 6+6+2 三行换行显示）
// ★ v0.9.73：允许 specifier 用 gridPerRow 覆盖（天气 10 款模板 → 5 列 × 2 行，按钮更宽、名字不挤）
static NSInteger CACSegmentGridPerRow(NSArray *titles) {
    (void)titles;
    return 6;
}
static NSInteger CACSegmentGridPerRowWith(NSArray *titles, NSInteger override) {
    if (override >= 2 && override <= 8) return override;
    return CACSegmentGridPerRow(titles);
}

static BOOL CACCellClassIs(PSSpecifier *sp, NSString *name) {
    NSString *n = CACCellClassName(sp);
    if (!n) return NO;
    if ([n isEqualToString:name]) return YES;

    // 兼容原版类名（ZSPSSwitchCell 等），便于直接复用原版 plist
    static NSDictionary<NSString *, NSString *> *alias;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        alias = @{
            @"CACSwitchCell":  @"ZSPSSwitchCell",
            @"CACSliderCell":  @"ZSSliderCell",
            @"CACStepperCell": @"ZSEditTextCell",
            @"CACEditorCell":  @"ZSCallAssistCell",
        };
    });
    NSString *other = alias[name];
    return (other != nil) && [n isEqualToString:other];
}

// ★ v0.9.77：**两套键名都要认**。
//
//   背景：面板 plist 是双写的 —— `items`（原版格式，键名 validTitles / validValues）
//   和 `PreferenceSpecifiers`（Settings 格式，键名 Titles / Values）。
//   到底走哪一份随 iOS / 越狱环境而异，而我们的自定义 cell 以前只认 items 那套键名。
//   于是走镜像路径时：cell 类被正确实例化了（cellClass 透传过去了），
//   但 `validTitles` 读不到 → 一个按钮/一张卡片都建不出来 → **整行纯白**。
//   这里统一提供「先 items 键、再镜像键」的取值口，杜绝这类「类对了、数据没了」。
// ★ v0.9.78：**兜底到 bundle 里的 plist 文件本身**。
//
//   v0.9.77 只做了「两套键名都认」，真机上依然拿不到数据 —— 说明问题不在键名，
//   而在**框架根本没把这些自定义键交给 PSSpecifier**。判断依据很硬：
//   同一个 specifier 上 `cellClass` 是读得到的（否则我们的 cell 不会被实例化），
//   而 `validTitles` 读不到。Preferences 的 loader 只保证透传它认识的键。
//
//   CACControllers 里的折叠分组早就因为这个坑改成「直接读 bundle plist」了
//   （见 `cacCollapsibleMeta` 的注释：「不依赖 loader 是否透传自定义键」），
//   这里把同一套办法搬到 cell 侧：按 specifier 的 key 反查 plist 条目。
static NSDictionary *CACSpecPlistItem(PSSpecifier *sp) {
    NSString *key = nil;
    @try { key = [sp propertyForKey:@"key"]; } @catch (NSException *e) {}
    if (![key isKindOfClass:[NSString class]] || key.length == 0) return nil;

    static NSMutableDictionary<NSString *, id> *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; });

    @synchronized (cache) {
        id hit = cache[key];
        if (hit) return ([hit isKindOfClass:[NSNull class]] ? nil : (NSDictionary *)hit);
    }

    NSDictionary *found = nil;
    @try {
        Class cls = NSClassFromString(@"CACCellBase");
        NSBundle *b = cls ? [NSBundle bundleForClass:cls] : nil;
        NSString *dir = [b bundlePath];
        if (dir.length) {
            NSArray *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL];
            for (NSString *n in names) {
                if (![[n pathExtension] isEqualToString:@"plist"]) continue;
                NSDictionary *pl = [NSDictionary dictionaryWithContentsOfFile:
                                    [dir stringByAppendingPathComponent:n]];
                if (![pl isKindOfClass:[NSDictionary class]]) continue;
                NSArray *arr = pl[@"items"];
                if (![arr isKindOfClass:[NSArray class]]) arr = pl[@"PreferenceSpecifiers"];
                if (![arr isKindOfClass:[NSArray class]]) continue;
                for (NSDictionary *it in arr) {
                    if (![it isKindOfClass:[NSDictionary class]]) continue;
                    id k = it[@"key"] ?: it[@"Key"];
                    if ([k isKindOfClass:[NSString class]] && [k isEqualToString:key]) {
                        found = it;
                        break;
                    }
                }
                if (found) break;
            }
        }
    } @catch (NSException *e) {}

    @synchronized (cache) { cache[key] = found ?: (id)[NSNull null]; }
    return found;
}

/// 依次尝试：specifier 上的每个键名 → bundle plist 里同 key 条目的每个键名
static NSArray *CACSpecArray(PSSpecifier *sp, NSArray<NSString *> *names) {
    if (!sp) return nil;
    for (NSString *n in names) {
        id v = nil;
        @try { v = [sp propertyForKey:n]; } @catch (NSException *e) {}
        if ([v isKindOfClass:[NSArray class]]) return (NSArray *)v;
    }
    NSDictionary *item = CACSpecPlistItem(sp);
    if (item) {
        for (NSString *n in names) {
            id v = item[n];
            if ([v isKindOfClass:[NSArray class]]) return (NSArray *)v;
        }
    }
    return nil;
}

static NSArray *CACSpecTitles(PSSpecifier *sp) {
    return CACSpecArray(sp, @[@"validTitles", @"Titles"]);
}

static NSArray *CACSpecValues(PSSpecifier *sp) {
    return CACSpecArray(sp, @[@"validValues", @"Values"]);
}

static NSArray *CACSpecSubs(PSSpecifier *sp) {
    return CACSpecArray(sp, @[@"validSubtitles", @"Subtitles"]);
}

/// ★ v0.9.100：读单个自定义属性（multi / height / gridPerRow 这类）。
///   和数组那套一样，specifier 上没有就回 bundle plist 里按 key 反查 ——
///   Preferences 的 loader 并不保证所有自定义键都会透传。
static id CACSpecProp(PSSpecifier *sp, NSString *name) {
    if (!sp || name.length == 0) return nil;
    id v = nil;
    @try { v = [sp propertyForKey:name]; } @catch (NSException *e) {}
    if (v) return v;
    NSDictionary *item = CACSpecPlistItem(sp);
    return [item isKindOfClass:[NSDictionary class]] ? item[name] : nil;
}

/// ★ v0.9.78：模板库的**最后一道兜底**。
///   13 款是产品定义（编号 0~12 与 dylib 的 `st` 一一对应），不是运行时数据 ——
///   就算 specifier 和 plist 两条路全断，也必须把 13 张卡片画出来。
///   这里刻意写成常量而不是「从 plist 现读」：兜底的意义就是不再依赖任何外部输入。
static NSArray<NSString *> *CACGalleryFallbackTitles(void) {
    // ★ v0.9.81：「黑白」(编号 9) 已删除，所以这里是 12 款，且**编号不连续**。
    return @[ @"经典", @"微标", @"胶囊", @"情报流", @"小组件", @"双栏", @"逐小时",
              @"大卡", @"极光", @"彩云", @"雷达", @"仪表", @"15天" ];
}

static NSArray<NSString *> *CACGalleryFallbackSubs(void) {
    return @[ @"文本渲染 · 支持格式代码", @"无底板 · 最省地方", @"单行玻璃 · 常驻",
              @"指标流 · 密度最高", @"中卡 · 四项指标", @"左温度 · 右 2×2",
              @"未来 8 小时走势", @"天空渐变大卡", @"极光 + 内嵌玻璃",
              @"夜空 + 六格玻璃", @"两小时降水雷达", @"湿度 / 空气 / 云量",
              @"15 天 · 单指左右滑动" ];
}

/// ★ v0.9.81：模板库的「卡片序号 → 真实模板编号」。
///   黑白删掉之后编号是 0~8、10~12，**序号和编号不再相等**；
///   再拿 index 当编号用，点第 10 张卡会写到 9（已删除的黑白）、缩略图也会张冠李戴。
static NSArray<NSNumber *> *CACGalleryFallbackValues(void) {
    return @[ @0, @1, @2, @3, @4, @5, @6, @7, @8, @10, @11, @12, @13 ];
}

#define CAC_TITLE_H     21.0
#define CAC_SWITCH_W    51.0
#define CAC_BTN         30.0
#define CAC_VAL_W       62.0

static CGFloat CACSubtitleWidth(void) {
    CGFloat w = [UIScreen mainScreen].bounds.size.width;
    if (w <= 0) w = 375.0;
    // 分组列表左右各留 ~20pt 外边距，再减去单元格内左右各 16pt、
    // 右侧开关 51pt + 10pt 间距 —— 宁可少算一点（行高算高些）也别把文字裁掉。
    CGFloat tw = w - 140.0;
    return (tw < 120.0) ? 120.0 : tw;
}

static CGFloat CACSubtitleHeight(NSString *sub) {
    if (![sub isKindOfClass:[NSString class]] || sub.length == 0) return 0.0;
    CGSize s = [sub boundingRectWithSize:CGSizeMake(CACSubtitleWidth(), CGFLOAT_MAX)
                                 options:NSStringDrawingUsesLineFragmentOrigin
                              attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:12.0] }
                                 context:nil].size;
    return ceil(s.height);
}

CGFloat CACCellHeightForSpecifier(PSSpecifier *sp) {
    if (!sp) return 44.0;

    if (CACCellClassIs(sp, @"CACEditorCell")) {
        id h = [sp propertyForKey:@"height"];
        CGFloat v = h ? [h floatValue] : 0;
        return (v > 44.0) ? v : 180.0;
    }
    if (CACCellClassIs(sp, @"CACSliderCell")) return 58.0;
    // ★ v0.9.202：星期颜色（标题 + 色块 / hex，一行）
    if (CACCellClassIs(sp, @"CACWeekColorCell")) return 60.0;
    if (CACCellClassIs(sp, @"CACRouteCell")) return 48.0;

    // ★ v0.9.80：文字配色（一排预设色块 + 当前效果条 + 自定义按钮）
    // ★ v0.9.82：配色格改成「纯色一排 + 渐变一排 + 预览/恢复默认」三段，行高要跟着加。
    if (CACCellClassIs(sp, @"CACColorStyleCell")) return 180.0;

    // ★ v0.9.75：模板库（两列 × 若干行，每格 104 图 + 32 文字）
    if (CACCellClassIs(sp, @"CACWeatherGalleryCell")) {
        NSInteger n = CACSegmentGridCount(CACSpecTitles(sp));
        // ★ v0.9.81：款数从 13 降到 12（黑白已删）。这里**按真实款数算行高**，
        //   不再硬编码 13 —— 否则 12 张卡会撑出 7 行的高度，底部多出一整块空白。
        //   取不到数据时用 12 兜底（cell 那边同样内置 12 款）。
        if (n < 1) n = 12;
        NSInteger rows = (n + 1) / 2;
        return 20.0 + (CGFloat)rows * 136.0 + (CGFloat)(rows - 1) * 10.0;
    }

    // ★ v0.9.100：多选行只有 4 个按钮（1 行 48pt），允许 specifier 用 height 直接指定，
    //   否则会被下面「最少 2 行」的规则撑成 88pt，底下多一大块空白。
    if (CACCellClassIs(sp, @"CACSegmentCell")) {
        id hh = CACSpecProp(sp, @"height");
        if (hh) return [hh floatValue];
    }

    // 按钮网格：行数 = ceil(项数/6)，行高 32、行距 8、上下留白 8
    if (CACCellClassIs(sp, @"CACSegmentCell") && CACSegmentIsGrid(CACSpecTitles(sp))) {
        NSInteger n = CACSegmentGridCount(CACSpecTitles(sp));
        NSInteger perRow = CACSegmentGridPerRowWith(nil, [[sp propertyForKey:@"gridPerRow"] integerValue]);
        NSInteger rows = (NSInteger)ceil((double)n / (double)perRow);
        if (rows < 2) rows = 2;
        return 8.0 + rows * 32.0 + (rows - 1) * 8.0 + 8.0;
    }

    BOOL tall = CACCellClassIs(sp, @"CACSwitchCell") || CACCellClassIs(sp, @"CACStepperCell");
    if (!tall) {
        id h = [sp propertyForKey:@"height"];
        if (h) return [h floatValue];
        return 44.0;
    }
    CGFloat h = 11.0 + CAC_TITLE_H + 11.0;
    NSString *sub = CACCellSubtitle(sp);
    if (sub) h += 3.0 + CACSubtitleHeight(sub);
    return (h < 44.0) ? 44.0 : h;
}

#pragma mark - 公共基类实现

@implementation CACCellBase {
    // ★ v0.9.79：框架先建 cell、后刷新是常态；init 传进来的 specifier 可能是「空壳」。
    //   这里把每一次拿到的 specifier 都记下来，取数统一走 -cacSpec。
    PSSpecifier *_cacSpec;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style
              reuseIdentifier:(NSString *)reuseIdentifier
                    specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier specifier:specifier];
    if (self) {
        _cacSpec = specifier;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        // ★ v0.9.16：监听偏好变更 —— 切格式时 dylib 会把布局写回，页面数字要跟着刷新。
        //   observer 传 self（不持有）→ dealloc 里必须注销，否则 cell 复用/销毁后回调野指针。
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        (__bridge const void *)(self),
                                        CACCellPrefsNotifyCallback,
                                        (__bridge CFStringRef)CACPrefsNotify,
                                        NULL,
                                        CFNotificationSuspensionBehaviorCoalesce);
        [self cacHideBuiltinLabels];
        @try { [self cacBuild]; } @catch (NSException *e) {}
        @try { [self cacApply]; } @catch (NSException *e) {}
    }
    return self;
}

- (void)dealloc {
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                       (__bridge const void *)(self),
                                       (__bridge CFStringRef)CACPrefsNotify,
                                       NULL);
}

/// 默认实现：只有绑定「布局键」的 cell 才需要跟着外部改写刷新
- (void)cacPrefsChanged {
    if (!CACCellIsLayoutKey([[self cacSpec] propertyForKey:@"key"])) return;
    @try { [self cacApply]; } @catch (NSException *e) {}
}

// ★ 关键：PSTableCell 会把 specifier 的 label 塞进它自带的 textLabel /
//   detailTextLabel。我们自己画的标题就叠在这两个上面 —— 这就是截图里的「重影」。
//   必须在每次布局时清空并隐藏；框架刷新 specifier 时会重新填值，所以不能只做一次。
- (void)cacHideBuiltinLabels {
    @try {
        self.textLabel.text = nil;
        self.textLabel.hidden = YES;
        self.detailTextLabel.text = nil;
        self.detailTextLabel.hidden = YES;
    } @catch (NSException *e) {}
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self cacHideBuiltinLabels];
}

/// ★ v0.9.79：**权威 specifier 一定来自这里**。
///   真机复现（v0.9.77 截图）：行高按 13 款算成了 1032pt，说明控制器侧那条 specifier
///   上数据是齐的；同一行里 cell 却一张卡片都建不出来 —— 唯一解释是 cell 在 init
///   阶段拿到的 specifier 还没有数据（或者干脆是 nil）。所以：
///     ① 记下每一次传来的 specifier；
///     ② 它跟建视图时用的不是同一个 → 通知子类重建。
- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    PSSpecifier *old = _cacSpec;
    if (specifier) _cacSpec = specifier;
    @try { [super refreshCellContentsWithSpecifier:specifier]; } @catch (NSException *e) {}
    if (specifier && specifier != old) {
        @try { [self cacSpecifierDidChange]; } @catch (NSException *e) {}
    }
    [self cacHideBuiltinLabels];
    @try { [self cacApply]; } @catch (NSException *e) {}
}

- (PSSpecifier *)cacSpec {
    return _cacSpec ?: self.specifier;
}

- (void)cacSpecifierDidChange {}

- (void)cacBuild {}
- (void)cacApply {}

- (UILabel *)cacMakeLabel:(CGFloat)size color:(UIColor *)color {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.font = [UIFont systemFontOfSize:size];
    l.textColor = color;
    l.numberOfLines = 0;
    l.userInteractionEnabled = NO;
    [self.contentView addSubview:l];
    return l;
}

- (UIButton *)cacMakeStepButton:(NSString *)glyph {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.titleLabel.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightMedium];
    [b setTitle:glyph forState:UIControlStateNormal];
    b.layer.cornerRadius = 8.0;
    if ([UIColor respondsToSelector:@selector(tertiarySystemFillColor)]) {
        b.backgroundColor = [UIColor tertiarySystemFillColor];
    } else {
        b.backgroundColor = [UIColor colorWithWhite:0.85 alpha:1.0];
    }
    [self.contentView addSubview:b];
    return b;
}

@end

#pragma mark - 开关 + 副标题

@implementation CACSwitchCell {
    UILabel  *_title;
    UILabel  *_sub;
    UISwitch *_sw;
}

- (void)cacBuild {
    _title = [self cacMakeLabel:17.0 color:[UIColor labelColor]];
    _sub   = [self cacMakeLabel:12.0 color:[UIColor secondaryLabelColor]];
    _sw = [[UISwitch alloc] initWithFrame:CGRectZero];
    [_sw addTarget:self action:@selector(cacToggle:) forControlEvents:UIControlEventValueChanged];
    [self.contentView addSubview:_sw];
}

- (void)cacApply {
    _title.text = [[self cacSpec] propertyForKey:@"label"] ?: @"";
    if (_title.text.length == 0) _title.text = [[self cacSpec] propertyForKey:@"name"] ?: @"";
    _sub.text   = CACCellSubtitle([self cacSpec]);
    id v = CACCellReadValue([self cacSpec]);
    _sw.on = [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : NO;
    [self setNeedsLayout];
}

- (void)cacToggle:(UISwitch *)s {
    CACCellWriteValue([self cacSpec], @(s.isOn));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    CGFloat textW = W - 16.0 - 16.0 - CAC_SWITCH_W - 10.0;
    if (textW < 80.0) textW = 80.0;

    CGFloat y = 11.0;
    _title.frame = CGRectMake(16.0, y, textW, CAC_TITLE_H);
    y += CAC_TITLE_H;

    if (_sub.text.length > 0) {
        y += 3.0;
        CGSize sh = [_sub sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)];
        _sub.frame = CGRectMake(16.0, y, textW, sh.height);
        _sub.hidden = NO;
    } else {
        _sub.frame = CGRectZero;
        _sub.hidden = YES;
    }
    _sw.frame = CGRectMake(W - 16.0 - CAC_SWITCH_W, (H - 31.0) / 2.0, CAC_SWITCH_W, 31.0);
}

@end

#pragma mark - 滑块

@implementation CACSliderCell {
    UILabel  *_title;
    UILabel  *_val;
    UISlider *_slider;
    UIButton *_minus, *_plus;
    CGFloat   _step, _min, _max;
}

- (void)cacBuild {
    _title  = [self cacMakeLabel:17.0 color:[UIColor labelColor]];
    _title.numberOfLines = 1;
    _val    = [self cacMakeLabel:14.0 color:[UIColor secondaryLabelColor]];
    _val.numberOfLines = 1;
    _val.textAlignment = NSTextAlignmentRight;
    _slider = [[UISlider alloc] initWithFrame:CGRectZero];
    [_slider addTarget:self action:@selector(cacSlide:) forControlEvents:UIControlEventValueChanged];
    [self.contentView addSubview:_slider];
    _minus = [self cacMakeStepButton:@"−"];
    _plus  = [self cacMakeStepButton:@"＋"];
    [_minus addTarget:self action:@selector(cacStepDown:) forControlEvents:UIControlEventTouchUpInside];
    [_plus  addTarget:self action:@selector(cacStepUp:)   forControlEvents:UIControlEventTouchUpInside];
}

- (void)cacApply {
    PSSpecifier *sp = [self cacSpec];
    _title.text = [sp propertyForKey:@"label"] ?: @"";

    _step = 0.01;
    id sv = [sp propertyForKey:@"stepValue"];
    if (sv) _step = [sv doubleValue];
    _min = 0.0; _max = 1.0;
    // ★ v0.9.96：两套键名都要认。`PreferenceSpecifiers` 镜像里写的是
    //   MinimumValue / MaximumValue（Settings.bundle 的官方键名），
    //   只认小写 min/max 的话，走镜像那条路径时滑块会退化成 0…1。
    id mn = [sp propertyForKey:@"min"] ?: [sp propertyForKey:@"MinimumValue"];
    if (mn) _min = [mn doubleValue];
    id mx = [sp propertyForKey:@"max"] ?: [sp propertyForKey:@"MaximumValue"];
    if (mx) _max = [mx doubleValue];
    if (_max <= _min) { _min = 0.0; _max = 1.0; }

    _slider.minimumValue = _min;
    _slider.maximumValue = _max;

    id v = CACCellReadValue(sp);
    CGFloat cur = v ? [v doubleValue] : _min;
    if (cur < _min) cur = _min;
    if (cur > _max) cur = _max;
    _slider.value = cur;

    // ★ v0.9.57：整数尺度的滑块（如「背景不透明度 0~100」）显示整数更清楚；
    //   小数尺度的（如「时间整体缩放 0.2~3」）仍保持两位小数。
    BOOL asInt = [[sp propertyForKey:@"showInt"] boolValue];
    _val.text = [sp propertyForKey:@"showValue"] && ![sp propertyForKey:@"showValue"]
              ? nil : (asInt ? [NSString stringWithFormat:@"%.0f", cur]
                             : [NSString stringWithFormat:@"%.2f", cur]);

    [self setNeedsLayout];
}

- (void)cacWrite:(CGFloat)v {
    if (v < _min) v = _min;
    if (v > _max) v = _max;
    _slider.value = v;
    BOOL asInt = [[[self cacSpec] propertyForKey:@"showInt"] boolValue];
    _val.text = asInt ? [NSString stringWithFormat:@"%.0f", v]
                      : [NSString stringWithFormat:@"%.2f", v];
    CACCellWriteValue([self cacSpec], @(v));
}

- (void)cacSlide:(UISlider *)s  { [self cacWrite:s.value]; }
- (void)cacStepUp:(id)s         { [self cacWrite:_slider.value + _step]; }
- (void)cacStepDown:(id)s       { [self cacWrite:_slider.value - _step]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;

    [_title sizeToFit];
    CGFloat x = 16.0;
    _title.frame = CGRectMake(x, (H - CAC_TITLE_H) / 2.0, _title.bounds.size.width, CAC_TITLE_H);
    x += _title.bounds.size.width + 8.0;

    CGFloat valX  = W - 16.0 - CAC_VAL_W;
    CGFloat plusX = valX - 8.0 - CAC_BTN;
    _val.frame   = CGRectMake(valX, (H - 18.0) / 2.0, CAC_VAL_W, 18.0);
    _minus.frame = CGRectMake(x, (H - CAC_BTN) / 2.0, CAC_BTN, CAC_BTN);
    _plus.frame  = CGRectMake(plusX, (H - CAC_BTN) / 2.0, CAC_BTN, CAC_BTN);

    CGFloat sx = x + CAC_BTN + 8.0;
    CGFloat sw = plusX - 8.0 - sx;
    if (sw < 40.0) sw = 40.0;
    _slider.frame = CGRectMake(sx, (H - 31.0) / 2.0, sw, 31.0);
}

@end

#pragma mark - 数值步进

@implementation CACStepperCell {
    UILabel  *_title;
    UILabel  *_sub;
    UILabel  *_val;
    UIButton *_minus, *_plus;
    CGFloat   _step, _min, _max;
    BOOL      _isText;
    NSString *_strVal;
}

- (void)cacBuild {
    _title = [self cacMakeLabel:17.0 color:[UIColor labelColor]];
    _title.numberOfLines = 1;
    _sub   = [self cacMakeLabel:12.0 color:[UIColor secondaryLabelColor]];
    _val   = [self cacMakeLabel:16.0 color:[UIColor labelColor]];
    _val.numberOfLines = 1;
    _val.textAlignment = NSTextAlignmentRight;
    _minus = [self cacMakeStepButton:@"−"];
    _plus  = [self cacMakeStepButton:@"＋"];
    [_minus addTarget:self action:@selector(cacDown:) forControlEvents:UIControlEventTouchUpInside];
    [_plus  addTarget:self action:@selector(cacUp:)   forControlEvents:UIControlEventTouchUpInside];
}

- (void)cacApply {
    PSSpecifier *sp = [self cacSpec];
    _title.text = [sp propertyForKey:@"label"] ?: @"";
    _sub.text   = CACCellSubtitle(sp);

    _step = 1.0;
    id sv = [sp propertyForKey:@"stepValue"]; if (sv) _step = [sv doubleValue];
    if (_step <= 0) _step = 1.0;
    _min = -9999.0; _max = 9999.0;
    // ★ v0.9.96：两套键名都要认。`PreferenceSpecifiers` 镜像里写的是
    //   MinimumValue / MaximumValue（Settings.bundle 的官方键名），
    //   只认小写 min/max 的话，走镜像那条路径时滑块会退化成 0…1。
    id mn = [sp propertyForKey:@"min"] ?: [sp propertyForKey:@"MinimumValue"];
    if (mn) _min = [mn doubleValue];
    id mx = [sp propertyForKey:@"max"] ?: [sp propertyForKey:@"MaximumValue"];
    if (mx) _max = [mx doubleValue];

    id def = [sp propertyForKey:@"default"];
    _isText = [def isKindOfClass:[NSString class]];
    _strVal = nil;

    [self cacRefreshValueText];
    [self setNeedsLayout];
}

- (void)cacRefreshValueText {
    id v = CACCellReadValue([self cacSpec]);
    if (_isText) {
        _strVal = [v isKindOfClass:[NSString class]] ? v
                : ([v respondsToSelector:@selector(stringValue)] ? [v stringValue] : @"");
        _val.text = _strVal.length ? _strVal : @"";
    } else {
        _val.text = v ? [NSString stringWithFormat:@"%ld", (long)[v integerValue]] : @"0";
    }
}

- (void)cacDown:(id)s { [self cacBump:-1]; }
- (void)cacUp:(id)s   { [self cacBump: 1]; }

- (void)cacBump:(NSInteger)dir {
    id v = CACCellReadValue([self cacSpec]);
    CGFloat cur;
    if (_isText) {
        cur = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0.0;
    } else {
        cur = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0.0;
    }
    CGFloat prev = cur;
    cur += dir * _step;
    // ★ v0.9.104：当前值低于下限时（例如「0 = 自动」的宽高键），
    //   往上一档直接落到下限 —— 否则用户要连按二十下才看到第一次变化。
    if (dir > 0 && prev < _min && cur < _min) cur = _min;
    if (cur < _min) cur = _min;
    if (cur > _max) cur = _max;

    BOOL integerish = (_step >= 1.0 && fabs(_step - round(_step)) < 0.0001);
    if (_isText) {
        NSString *s = integerish ? [NSString stringWithFormat:@"%ld", (long)llround(cur)]
                                 : [NSString stringWithFormat:@"%.2f", cur];
        _strVal = s;
        CACCellWriteValue([self cacSpec], s);
    } else {
        CACCellWriteValue([self cacSpec], @((NSInteger)llround(cur)));
    }

    // ★ v0.9.16：布局键（时间整体行距 / 位置上下 / 位置左右 / 宽高 / 对齐）改一下就
    //   把当前 6 个键的完整快照记进 timeLayout_<当前格式>。
    //   这样「切到别的格式再切回来」用户调好的值还在，不会被推荐布局覆盖。
    if (CACCellIsLayoutKey([[self cacSpec] propertyForKey:@"key"])) {
        CACCellRememberLayoutSnapshot();
    }

    [self cacRefreshValueText];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;

    CGFloat rightW = CAC_VAL_W + 6.0 + CAC_BTN + 6.0 + CAC_BTN;
    CGFloat textW  = W - 16.0 - 16.0 - rightW - 8.0;
    if (textW < 80.0) textW = 80.0;

    CGFloat y = 11.0;
    if (_sub.text.length > 0) {
        _title.frame = CGRectMake(16.0, y, textW, CAC_TITLE_H);
        y += CAC_TITLE_H + 2.0;
        CGSize sh = [_sub sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)];
        _sub.frame = CGRectMake(16.0, y, textW, sh.height);
        _sub.hidden = NO;
    } else {
        _sub.hidden = YES;
        _sub.frame = CGRectZero;
        _title.frame = CGRectMake(16.0, (H - CAC_TITLE_H) / 2.0, textW, CAC_TITLE_H);
    }

    CGFloat valX  = W - 16.0 - rightW;
    CGFloat minusX = valX + CAC_VAL_W + 6.0;
    CGFloat plusX  = minusX + CAC_BTN + 6.0;
    _val.frame   = CGRectMake(valX, (H - 20.0) / 2.0, CAC_VAL_W, 20.0);
    _minus.frame = CGRectMake(minusX, (H - CAC_BTN) / 2.0, CAC_BTN, CAC_BTN);
    _plus.frame  = CGRectMake(plusX,  (H - CAC_BTN) / 2.0, CAC_BTN, CAC_BTN);
}

@end

#pragma mark - 分段选择

@implementation CACSegmentCell {
    UIScrollView        *_scroll;      // 横向滚动容器（≤5 段）
    UISegmentedControl  *_seg;
    UIView              *_grid;        // 两行按钮网格容器（≥6 段）
    NSMutableArray<UIButton *> *_gridButtons;
    NSArray             *_values;       // 与 segment/按钮 下标一一对应的「真实值」
    BOOL                 _multi;        // ★ v0.9.100：多选模式（每个按钮 = 一个 bit）
    UILabel             *_hint;         // ★ v0.9.100：多选行的说明文字
}

- (void)cacBuild {
    _grid = [[UIView alloc] initWithFrame:CGRectZero];
    _grid.clipsToBounds = YES;
    _gridButtons = [NSMutableArray array];
    [self.contentView addSubview:_grid];

    _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    _scroll.showsHorizontalScrollIndicator = NO;
    _scroll.showsVerticalScrollIndicator   = NO;
    _scroll.alwaysBounceHorizontal = YES;
    _scroll.alwaysBounceVertical   = NO;
    [self.contentView addSubview:_scroll];

    _seg = [[UISegmentedControl alloc] initWithItems:@[]];
    [_seg addTarget:self action:@selector(cacChanged:)
   forControlEvents:UIControlEventValueChanged];
    [_scroll addSubview:_seg];

    _hint = [[UILabel alloc] initWithFrame:CGRectZero];
    _hint.font = [UIFont systemFontOfSize:12.0];
    if ([UIColor respondsToSelector:@selector(secondaryLabelColor)]) {
        _hint.textColor = [UIColor secondaryLabelColor];
    } else {
        _hint.textColor = [UIColor grayColor];
    }
    _hint.numberOfLines = 1;
    _hint.hidden = YES;
    [self.contentView addSubview:_hint];
}

// 找出当前选中的下标（下标 = _values 里的真实值顺序）
- (NSInteger)cacSelectedIndexForTitles:(NSArray *)titles {
    PSSpecifier *sp = [self cacSpec];
    id cur = CACCellReadValue(sp);
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        id v = _values ? _values[(NSUInteger)i] : @(i);
        if ([v isKindOfClass:[NSNumber class]] && [cur isKindOfClass:[NSNumber class]]) {
            if ([v integerValue] == [cur integerValue]) return i;
        } else if ([[v description] isEqualToString:[cur description]]) {
            return i;
        }
    }
    // ★ v0.9.149：t9SimPos 只剩 0(顶部) / 3(键盘)。旧值 1(中间) / 2(底部) 已下线，
    //   不匹配任何 validValue 时统一落到 index 0（顶部），与拨号盘归一化逻辑一致。
    return 0;
}

- (void)cacApply {
    PSSpecifier *sp = [self cacSpec];

    NSArray *titles = CACSpecTitles(sp);
    NSArray *values = CACSpecValues(sp);
    if (![titles isKindOfClass:[NSArray class]]) titles = @[];
    if (![values isKindOfClass:[NSArray class]] || values.count != titles.count) values = nil;
    _values = values;

    // ★ v0.9.100：多选模式 —— 每个按钮是一个「位」，点一下置位、再点清位，
    //   落盘的仍然是一个整数（位掩码）：1 心跳 / 2 波浪 / 4 霓虹 / 8 果冻。
    //   这样 dylib 侧只读一个 int，不用改协议，老配置也不受影响。
    _multi = [CACSpecProp(sp, @"multi") boolValue];
    _hint.text = _multi ? @"点一下选中，可同时叠加多个（与主题自带特效并行）" : nil;
    _hint.hidden = !_multi;
    NSInteger mask = _multi ? [CACCellReadValue(sp) integerValue] : 0;
    NSInteger sel = _multi ? -1 : [self cacSelectedIndexForTitles:titles];

    if (_multi || CACSegmentIsGrid(titles)) {
        // ── 两行按钮网格（≥6 段），如：格式一~八 + 无格式 ──
        _scroll.hidden = YES;
        _seg.hidden    = YES;
        _grid.hidden   = NO;

        // 重建按钮（数量变了才重建，避免每次刷新都新建）
        if ((NSInteger)_gridButtons.count != (NSInteger)titles.count) {
            for (UIButton *b in _gridButtons) [b removeFromSuperview];
            [_gridButtons removeAllObjects];
            for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
                id t = titles[(NSUInteger)i];
                NSString *title = [t isKindOfClass:[NSString class]] ? t : [t description];
                UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
                b.tag = i;
                b.layer.cornerRadius = 8.0;
                b.layer.borderWidth = 1.0;
                b.layer.borderColor = UIColor.separatorColor.CGColor;
                b.backgroundColor = UIColor.tertiarySystemFillColor;
                b.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
                [b setTitle:title forState:UIControlStateNormal];
                [b setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
                [b addTarget:self action:@selector(cacGridTap:)
            forControlEvents:UIControlEventTouchUpInside];
                // ★ 仅「格式」选择（key == timeFormat）支持长按弹出 DSL 编辑窗
                if ([[[self cacSpec] propertyForKey:@"key"] isEqualToString:@"timeFormat"]) {
                    UILongPressGestureRecognizer *lp =
                        [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                      action:@selector(cacGridLongPress:)];
                    lp.minimumPressDuration = 0.6;
                    lp.cancelsTouchesInView = YES;   // 长按一旦触发，不再走 tap 选中
                    [b addGestureRecognizer:lp];
                }
                [_grid addSubview:b];
                [_gridButtons addObject:b];
            }
        }
        // 刷新高亮（多选按位判断）
        for (UIButton *b in _gridButtons) {
            if (_multi) {
                [self cacStyleGridButton:b selected:((mask & [self cacBitForTag:b.tag]) != 0)];
            } else {
                [self cacStyleGridButton:b selected:(b.tag == sel)];
            }
        }

    } else {
        // ── 原有分段控件（≤5 段）──
        _scroll.hidden = NO;
        _seg.hidden    = NO;
        _grid.hidden   = YES;

        if (_seg.numberOfSegments != (NSInteger)titles.count) {
            [_seg removeAllSegments];
            for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
                id t = titles[(NSUInteger)i];
                [_seg insertSegmentWithTitle:([t isKindOfClass:[NSString class]] ? t : [t description])
                                     atIndex:(NSUInteger)i
                                    animated:NO];
            }
        }
        CGFloat fontSize = (titles.count >= 5) ? 12.5 : 13.0;
        [_seg setTitleTextAttributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:fontSize] }
                            forState:UIControlStateNormal];
        if (sel >= _seg.numberOfSegments) sel = _seg.numberOfSegments - 1;
        if (sel >= 0) _seg.selectedSegmentIndex = sel;
    }

    [self setNeedsLayout];
}

// 按钮选中态：选中的用深色底白字，未选中的用浅底
- (void)cacStyleGridButton:(UIButton *)b selected:(BOOL)selected {
    if (selected) {
        UIColor *tint = [UIColor systemBlueColor];
        b.backgroundColor = tint;
        b.layer.borderColor = tint.CGColor;
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    } else {
        b.backgroundColor = UIColor.tertiarySystemFillColor;
        b.layer.borderColor = UIColor.separatorColor.CGColor;
        [b setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
    }
}

- (void)cacChanged:(UISegmentedControl *)s {
    NSInteger i = s.selectedSegmentIndex;
    [self cacCommitIndex:i];
}

/// 第 tag 个按钮对应的 bit（取不到真实值时退化成 1<<tag）
- (NSInteger)cacBitForTag:(NSInteger)tag {
    if (_values && tag >= 0 && tag < (NSInteger)_values.count)
        return [_values[(NSUInteger)tag] integerValue];
    if (tag < 0 || tag > 30) return 0;
    return (1 << tag);
}

- (void)cacGridTap:(UIButton *)b {
    if (_multi) {
        PSSpecifier *sp = [self cacSpec];
        NSInteger mask = [CACCellReadValue(sp) integerValue];
        NSInteger bit  = [self cacBitForTag:b.tag];
        if (bit <= 0) return;
        mask = (mask & bit) ? (mask & ~bit) : (mask | bit);
        CACCellWriteValue(sp, @(mask));
        [self cacStyleGridButton:b selected:((mask & bit) != 0)];
        return;
    }
    for (UIButton *other in _gridButtons) {
        [self cacStyleGridButton:other selected:(other == b)];
    }
    [self cacCommitIndex:b.tag];
}

- (void)cacCommitIndex:(NSInteger)i {
    if (i < 0) return;
    if (_values && i < (NSInteger)_values.count) {
        CACCellWriteValue([self cacSpec], _values[(NSUInteger)i]);
    } else {
        CACCellWriteValue([self cacSpec], @(i));
    }
}

/// 长按格式按钮 → 弹出带动画的 DSL 编辑窗（保存写 timeFormatDSL_<idx>，关闭不保存）
- (void)cacGridLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (![[[self cacSpec] propertyForKey:@"key"] isEqualToString:@"timeFormat"]) return;
    if (![g.view isKindOfClass:[UIButton class]]) return;

    // ★ v0.9.53：按钮 tag 是「行位置」，不是「格式值」。
    //   显示顺序（plist validTitles）与取值（validValues）自 v0.9.52 起已不同，
    //   必须用本行对应的真实值打开编辑器，否则会出现「长按格式十五却打开无格式」的反错。
    NSInteger row = ((UIButton *)g.view).tag;
    NSInteger idx = (_values && row < (NSInteger)_values.count) ? [_values[row] integerValue] : row;
    CACFormatEditorController *ed = [[CACFormatEditorController alloc] initWithFormatIndex:idx];

    // 沿响应者链找到所在的设置列表控制器来 present —— 不依赖 PSSpecifier 私有 API，
    // 也不会触发 -Werror（keyWindow 在 iOS13 后已废弃）。
    UIResponder *r = self;
    UIViewController *vc = nil;
    while (r) {
        if ([r isKindOfClass:[UIViewController class]]) { vc = (UIViewController *)r; break; }
        r = r.nextResponder;
    }
    if (!vc) vc = self.window.rootViewController;   // UIWindow.rootViewController 未废弃
    if (vc) [vc presentViewController:ed animated:NO completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;

    if (!_grid.hidden) {
        // ── 两行按钮网格排版 ──
        _scroll.frame = CGRectZero;
        // ★ v0.9.100：多选行上方留 21pt 放说明文字
        CGFloat top = 0.0;
        if (_multi && _hint && !_hint.hidden) {
            top = 21.0;
            _hint.frame = CGRectMake(16.0, 3.0, W - 32.0, 16.0);
        }
        _grid.frame = CGRectMake(0, top, W, H - top);
        NSInteger n = (NSInteger)_gridButtons.count;
        if (n <= 0) return;
        NSInteger perRow = CACSegmentGridPerRowWith(_gridButtons,
                                                   [CACSpecProp([self cacSpec], @"gridPerRow") integerValue]);
        NSInteger rows = (NSInteger)ceil((double)n / (double)perRow);
        if (rows < 1) rows = 1;

        CGFloat gapR = 8.0, gapC = 8.0;
        CGFloat padX = 8.0, padY = 8.0;
        // ★ 左右各留 padX（原来只减了 1 份，最后一列会贴到右边缘）
        CGFloat btnH = 32.0, btnW = (W - padX * 2.0 - (CGFloat)(perRow - 1) * gapC) / (CGFloat)perRow;
        if (btnW < 50.0) btnW = 50.0;

        for (NSInteger i = 0; i < n; i++) {
            NSInteger r = i / perRow;
            NSInteger c = i % perRow;
            CGFloat bW = btnW;
            // 最后一行可能不满：左对齐，宽还是均分列宽
            CGFloat x = gapC + (CGFloat)c * (btnW + gapC);
            CGFloat y = padY + (CGFloat)r * (btnH + gapR);
            UIButton *b = _gridButtons[(NSUInteger)i];
            b.frame = CGRectMake(x, y, bW, btnH);
        }
        return;
    }

    // scrollView 铺满内容区（左右留 16pt）
    CGFloat h = 32.0;
    if (H > 4.0 && h > H - 8.0) h = H - 8.0;
    _scroll.frame = CGRectMake(16.0, (H - h) / 2.0, W - 32.0, h);

    NSInteger n = _seg.numberOfSegments;
    if (n <= 0) { _seg.frame = CGRectZero; return; }

    CGFloat perSegW = (_scroll.bounds.size.width / n);
    if (perSegW < 60.0) perSegW = 60.0;
    CGFloat segW = perSegW * n;

    _seg.frame = CGRectMake(0, 0, segW, h);
    for (NSInteger i = 0; i < n; i++) {
        [_seg setWidth:perSegW forSegmentAtIndex:(NSUInteger)i];
    }

    _scroll.contentSize = CGSizeMake(segW, h);
}

@end

#pragma mark - 深色多行编辑框

@implementation CACEditorCell {
    UITextView *_tv;
}

- (void)cacBuild {
    _tv = [[UITextView alloc] initWithFrame:CGRectZero];
    _tv.delegate = self;
    _tv.font = [UIFont monospacedSystemFontOfSize:14.0 weight:UIFontWeightRegular];
    _tv.textColor = [UIColor colorWithWhite:0.96 alpha:1.0];
    _tv.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1.0];
    _tv.layer.cornerRadius = 10.0;
    _tv.textContainerInset = UIEdgeInsetsMake(10.0, 10.0, 10.0, 10.0);
    _tv.autocorrectionType = UITextAutocorrectionTypeNo;
    _tv.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _tv.spellCheckingType = UITextSpellCheckingTypeNo;
    _tv.keyboardType = UIKeyboardTypeDefault;
    _tv.returnKeyType = UIReturnKeyDefault;
    [self.contentView addSubview:_tv];

    // 键盘上方加一条「完成」，否则多行编辑框不好收键盘
    UIToolbar *bar = [[UIToolbar alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    bar.items = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace
                                                      target:nil action:nil],
        [[UIBarButtonItem alloc] initWithTitle:@"完成"
                                         style:UIBarButtonItemStyleDone
                                        target:self
                                        action:@selector(cacDone)]
    ];
    [bar sizeToFit];
    _tv.inputAccessoryView = bar;
}

- (void)cacApply {
    NSString *cur = @"";
    id v = CACCellReadValue([self cacSpec]);
    if ([v isKindOfClass:[NSString class]]) cur = v;
    else if ([v respondsToSelector:@selector(stringValue)]) cur = [v stringValue];

    NSString *ph = [[self cacSpec] propertyForKey:@"placeholder"];
    if (![_tv.text isEqualToString:cur]) _tv.text = cur;

    if ([ph isKindOfClass:[NSString class]] && ph.length > 0) {
        // 用 textView 无 placeholder 支持，做个极简提示：仅在为空时显示灰色提示文案
        // 为避免与用户输入冲突，这里不注入占位文本，只在 accessibility 上标注
        _tv.accessibilityHint = ph;
    }
    [self setNeedsLayout];
}

- (void)cacDone { [_tv resignFirstResponder]; }

- (void)textViewDidChange:(UITextView *)tv {
    NSString *cur = @"";
    id v = CACCellReadValue([self cacSpec]);
    if ([v isKindOfClass:[NSString class]]) cur = v;
    else if ([v respondsToSelector:@selector(stringValue)]) cur = [v stringValue];
    if ([cur isEqualToString:tv.text]) return;
    CACCellWriteValue([self cacSpec], tv.text ?: @"");
}

- (void)textViewDidEndEditing:(UITextView *)tv {
    CACCellWriteValue([self cacSpec], tv.text ?: @"");
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    _tv.frame = CGRectMake(16.0, 8.0, W - 32.0, H - 16.0);
}

@end

#pragma mark - ★ v0.9.75：天气模板库（缩略图网格）

/// 模板库 cell：两列卡片，每张卡片就是该模板的**真实渲染缩略图**。
///
/// 缩略图由 dylib（SpringBoard 进程）用同一套 `cacTplDraw:` + 固定示例数据画好、
/// 写到共享目录（见 src/CACWeatherTemplates.h 的 `CACWeatherThumbPath`）。
/// 设置面板只负责读文件 —— 所以「库里看到的」就是「桌面上会出现的」，1:1。
@implementation CACWeatherGalleryCell {
    UILabel                       *_emptyLabel;
    NSMutableArray<UIControl *>   *_tiles;
    NSMutableArray<UIImageView *> *_imageViews;
    NSMutableArray<UILabel *>     *_names;
    NSMutableArray<UILabel *>     *_descs;
    NSMutableArray<UILabel *>     *_loading;
    NSMutableArray<NSNumber *>    *_values;    // ★ v0.9.81：每张卡片对应的真实模板编号
    NSInteger                      _count;
}

- (void)cacBuild {
    _tiles      = [NSMutableArray array];
    _values     = [NSMutableArray array];
    _imageViews = [NSMutableArray array];
    _names      = [NSMutableArray array];
    _descs      = [NSMutableArray array];
    _loading    = [NSMutableArray array];

    // ★ v0.9.78：**模板库不再依赖 specifier 是否带数据**。
    //   13 款是产品定义（编号 0~12 与 dylib 一一对应），任何一个环节取不到，
    //   都退回内置表 —— 用户要的是「看得到 13 款可以选」，不是「看到一句数据缺失」。
    NSArray *titles = CACSpecTitles([self cacSpec]);
    NSArray *subs   = CACSpecSubs([self cacSpec]);
    if (![titles isKindOfClass:[NSArray class]] || titles.count == 0) {
        titles = CACGalleryFallbackTitles();
    }
    if (![subs isKindOfClass:[NSArray class]] || subs.count == 0) {
        subs = CACGalleryFallbackSubs();
    }
    _count = (NSInteger)titles.count;

    // ★ v0.9.81：编号来源（specifier → 内置表），并**统一转成 NSNumber**。
    //   镜像里的 `Values` 是字符串，这里一次转干净，后面选中态 / 点击 / 缩略图全用它。
    NSArray *rawVals = CACSpecValues([self cacSpec]);
    if (![rawVals isKindOfClass:[NSArray class]] || rawVals.count != (NSUInteger)_count) {
        rawVals = CACGalleryFallbackValues();
    }
    for (NSInteger i = 0; i < _count; i++) {
        NSNumber *n = @(i);
        if (i < (NSInteger)rawVals.count) {
            id r = rawVals[i];
            if ([r respondsToSelector:@selector(integerValue)]) n = @([r integerValue]);
        }
        [_values addObject:n];
    }
    if (_values.count != (NSUInteger)_count) {
        _count = (NSInteger)_values.count;
    }

    UIColor *line = [UIColor separatorColor];
    for (NSInteger i = 0; i < _count; i++) {
        UIControl *t = [[UIControl alloc] initWithFrame:CGRectZero];
        t.tag = i;
        t.layer.cornerRadius = 12.0;
        t.layer.borderWidth  = 1.0;
        t.layer.borderColor  = line.CGColor;
        t.clipsToBounds = YES;
        [t addTarget:self action:@selector(cacTapTile:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:t];
        [_tiles addObject:t];

        UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.userInteractionEnabled = NO;
        [t addSubview:iv];
        [_imageViews addObject:iv];

        UILabel *nm = [[UILabel alloc] initWithFrame:CGRectZero];
        nm.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        nm.textColor = [UIColor labelColor];
        nm.textAlignment = NSTextAlignmentCenter;
        nm.userInteractionEnabled = NO;
        [t addSubview:nm];
        [_names addObject:nm];

        UILabel *ds = [[UILabel alloc] initWithFrame:CGRectZero];
        ds.font = [UIFont systemFontOfSize:9.0 weight:UIFontWeightRegular];
        ds.textColor = [UIColor secondaryLabelColor];
        ds.textAlignment = NSTextAlignmentCenter;
        ds.numberOfLines = 1;
        ds.userInteractionEnabled = NO;
        [t addSubview:ds];
        [_descs addObject:ds];

        UILabel *ld = [[UILabel alloc] initWithFrame:CGRectZero];
        ld.font = [UIFont systemFontOfSize:10.0];
        ld.textColor = [UIColor tertiaryLabelColor];
        ld.textAlignment = NSTextAlignmentCenter;
        ld.numberOfLines = 2;
        ld.text = @"预览生成中\n稍后重新进入";
        ld.hidden = YES;
        ld.userInteractionEnabled = NO;
        [t addSubview:ld];
        [_loading addObject:ld];

        NSString *name = ([titles[i] isKindOfClass:[NSString class]] ? titles[i] : @"");
        nm.text = name;
        if ([subs isKindOfClass:[NSArray class]] && i < (NSInteger)subs.count &&
            [subs[i] isKindOfClass:[NSString class]]) {
            ds.text = subs[i];
        }
    }
}

- (void)cacApply {
    id v = CACCellReadValue([self cacSpec]);
    NSInteger sel = 2;                                  // 和 dylib 的新装默认一致
    if ([v respondsToSelector:@selector(integerValue)]) sel = [v integerValue];

    UIColor *accent = self.tintColor ?: [UIColor systemBlueColor];
    for (NSInteger i = 0; i < _count; i++) {
        UIControl *t = _tiles[i];
        // ★ v0.9.81：用真实模板编号比较（编号有断档，不能拿序号当编号）
        NSInteger tplNo = (i < (NSInteger)_values.count) ? [_values[i] integerValue] : i;
        BOOL on = (tplNo == sel);

        t.layer.borderWidth = on ? 2.0 : 1.0;
        t.layer.borderColor = (on ? accent : [UIColor separatorColor]).CGColor;
        t.backgroundColor = on ? [accent colorWithAlphaComponent:0.10]
                               : [UIColor secondarySystemGroupedBackgroundColor];

        NSString *path = CACWeatherThumbPath(tplNo);    // 0 → nil（经典没有缩略图）
        UIImage *img = path ? [UIImage imageWithContentsOfFile:path] : nil;
        _imageViews[i].image = img;
        _loading[i].hidden = (img != nil) || (i == 0);

        UILabel *nm = _names[i];
        nm.textColor = on ? accent : [UIColor labelColor];

        if (i == 0) {
            // 经典 = 旧版文本渲染，没有卡片外观，用一段说明代替缩略图
            _loading[i].hidden = YES;
            _imageViews[i].image = nil;
            nm.text = @"经典（文本渲染）";
        }
    }
}

- (void)cacTapTile:(UIControl *)sender {
    NSInteger idx = sender.tag;
    // ★ v0.9.81：写的是**真实模板编号**（`_values` 已统一成 NSNumber），不是卡片序号。
    id v = (idx < (NSInteger)_values.count) ? _values[idx] : @(idx);
    CACCellWriteValue([self cacSpec], v);
    @try { [self cacApply]; } @catch (NSException *e) {}
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    if (W < 60.0) W = self.bounds.size.width;   // ★ v0.9.77：contentView 还没布局完时用自身宽度兜底

    if (_count == 0) {
        _emptyLabel.frame = CGRectMake(16.0, 12.0, W - 32.0, 56.0);
        return;
    }
    if (W < 60.0) return;

    CGFloat pad  = 10.0;
    CGFloat gap  = 10.0;
    CGFloat tileW = (W - pad * 2.0 - gap) / 2.0;
    CGFloat imgH  = 104.0;
    CGFloat tileH = imgH + 32.0;

    for (NSInteger i = 0; i < _count; i++) {
        NSInteger col = i % 2, row = i / 2;
        UIControl *t = _tiles[i];
        t.frame = CGRectMake(pad + (CGFloat)col * (tileW + gap),
                             pad + (CGFloat)row * (tileH + gap), tileW, tileH);
        _imageViews[i].frame = CGRectMake(4.0, 4.0, tileW - 8.0, imgH - 8.0);
        _loading[i].frame    = CGRectMake(8.0, 24.0, tileW - 16.0, imgH - 40.0);
        _names[i].frame      = CGRectMake(6.0, imgH - 2.0, tileW - 12.0, 16.0);
        _descs[i].frame      = CGRectMake(6.0, imgH + 14.0, tileW - 12.0, 13.0);
    }
}

@end

#pragma mark - ★ v0.9.80 / v0.9.82：天气文字配色（纯色 + 渐变 + 调色盘）

//  用户要求（v0.9.80）：字体颜色可自选，可选多巴胺配色、也可选渐变色，默认给几个好看的渐变。
//  用户要求（v0.9.82）：① 也要能选**单个纯色**；② 加「恢复默认」按钮；
//                      ③ 原来的多巴胺几组太浅，要更深更浓的配色。
//  实现上**完全复用** dylib 已经支持的 `weatherTextColor` 字符串格式：
//      "#ffffff"                     → 纯色
//      "#ff9a00,#ffd76e,#ffffff"     → 逐字渐变（2 色起）
//  这样不用改渲染链路，也不会出现「设置里能选、悬浮窗不认」的两套逻辑。

/// 纯色（单色）预设 —— 8 个，都是压深色卡片也够亮、够清楚的色
static NSArray<NSArray<NSString *> *> *CACColorFlatPresets(void) {
    static NSArray *a = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[
            @[ @"白",   @"#ffffff" ],
            @[ @"暖白", @"#f0f4ff" ],
            @[ @"金",   @"#ffcf4d" ],
            @[ @"橙",   @"#ff9f1c" ],
            @[ @"玫红", @"#ff5d8f" ],
            @[ @"天青", @"#4fd2ff" ],
            @[ @"薄荷", @"#43e6b4" ],
            @[ @"湖紫", @"#b39dff" ],
        ];
    });
    return a;
}

/// 渐变预设 —— 8 组。★ v0.9.82 整组重做：旧的「日出/樱花/冰蓝」末端接近白色，
/// 压在深色卡上像褪色；现在两端都提饱和度与亮度，多巴胺那组也换成高饱和版本。
static NSArray<NSArray<NSString *> *> *CACColorGradPresets(void) {
    static NSArray *a = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = @[
            @[ @"极光",   @"#00e5c0,#2f8dff,#a855f7" ],
            @[ @"日落",   @"#ffb703,#ff6b35,#ff2d55" ],
            @[ @"深海",   @"#00d4ff,#0a84ff,#4b2ecc" ],
            @[ @"霓虹",   @"#ff2d95,#ff8a00,#ffe600" ],
            @[ @"多巴胺", @"#ff2d55,#ff9500,#ffd60a,#2ee86a,#00c7ff" ],
            @[ @"薄荷",   @"#00f5a0,#00d9f5,#2f8dff" ],
            @[ @"紫霞",   @"#e879f9,#a855f7,#6366f1" ],
            @[ @"烈焰",   @"#ffd166,#ff7a18,#ff3b30" ],
        ];
    });
    return a;
}

/// "#a,#b" → 颜色数组（只用于**画预览**，解析失败就用白色兜底）
static NSArray<UIColor *> *CACColorPreviewStops(NSString *raw) {
    NSMutableArray<UIColor *> *out = [NSMutableArray array];
    NSArray *parts = [raw componentsSeparatedByString:@","];
    for (NSString *p in parts) {
        NSString *t = [p stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (t.length == 0) continue;
        if ([t hasPrefix:@"#"]) t = [t substringFromIndex:1];
        if (t.length == 3) {
            t = [NSString stringWithFormat:@"%c%c%c%c%c%c",
                 [t characterAtIndex:0], [t characterAtIndex:0],
                 [t characterAtIndex:1], [t characterAtIndex:1],
                 [t characterAtIndex:2], [t characterAtIndex:2]];
        }
        if (t.length != 6) continue;
        unsigned int v = 0;
        if (![[NSScanner scannerWithString:t] scanHexInt:&v]) continue;
        [out addObject:[UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                                       green:((v >> 8)  & 0xFF) / 255.0
                                        blue:(v & 0xFF) / 255.0
                                       alpha:1.0]];
    }
    if (out.count == 0) [out addObject:[UIColor whiteColor]];
    return out;
}

static NSString *CACColorHex(UIColor *c) {
    CGFloat r = 1, g = 1, b = 1, a = 1;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) return @"#ffffff";
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (int)lround(r * 255.0), (int)lround(g * 255.0), (int)lround(b * 255.0)];
}

/// 找到最顶层的 VC（设置进程里用它 present 系统调色盘）
static UIViewController *CACTopViewController(void) {
    UIWindow *key = nil;
    @try {
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                if (w.isKeyWindow) { key = w; break; }
            }
            if (key) break;
        }
    } @catch (NSException *e) {}
    // 没有 key window（理论上不会发生在设置进程）就放弃 present，绝不回落到已废弃的
    // UIApplication.windows —— Theos 默认 -Werror，deprecated 会直接让编译失败。
    UIViewController *vc = key.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

@interface CACColorStyleCell () <UIColorPickerViewControllerDelegate>
@end

@implementation CACColorStyleCell {
    NSMutableArray<UIControl *> *_flatChips;   // 纯色（tag 0..7）
    NSMutableArray<UIControl *> *_gradChips;   // 渐变（tag 100..107）
    NSMutableArray<UILabel *>   *_flatNames;   // 纯色色块下方的名字
    NSMutableArray<UILabel *>   *_gradNames;
    UILabel                     *_flatTitle;
    UILabel                     *_gradTitle;
    UIView                      *_currentBar;
    UILabel                     *_valueLabel;
    NSInteger                    _pickSlot;    // 0 = 起点，1 = 终点
}

- (void)cacBuild {
    _flatChips = [NSMutableArray array];
    _gradChips = [NSMutableArray array];
    _flatNames = [NSMutableArray array];
    _gradNames = [NSMutableArray array];

    _flatTitle = [self cacMakeTitle:@"纯色（单色）"];
    _gradTitle = [self cacMakeTitle:@"渐变（更深更浓）"];

    [self cacBuildChips:_flatChips names:_flatNames presets:CACColorFlatPresets() tagBase:0   round:YES];
    [self cacBuildChips:_gradChips names:_gradNames presets:CACColorGradPresets() tagBase:100 round:NO];

    // 当前效果条（用 dylib 同一套渐变规则画的近似预览）
    _currentBar = [[UIView alloc] initWithFrame:CGRectZero];
    _currentBar.layer.cornerRadius = 7.0;
    _currentBar.clipsToBounds = YES;
    _currentBar.layer.borderWidth = 1.0;
    _currentBar.layer.borderColor = [UIColor separatorColor].CGColor;
    [self.contentView addSubview:_currentBar];

    _valueLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _valueLabel.font = [UIFont monospacedSystemFontOfSize:9.0 weight:UIFontWeightRegular];
    _valueLabel.textColor = [UIColor secondaryLabelColor];
    _valueLabel.textAlignment = NSTextAlignmentLeft;
    [self.contentView addSubview:_valueLabel];

    // ★ v0.9.82：恢复默认（白色）—— 独立按钮，比塞进 actionSheet 里好找
    UIButton *reset = [UIButton buttonWithType:UIButtonTypeSystem];
    [reset setTitle:@"恢复默认" forState:UIControlStateNormal];
    reset.titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    reset.layer.cornerRadius = 8.0;
    reset.layer.borderWidth = 1.0;
    reset.layer.borderColor = [UIColor separatorColor].CGColor;
    [reset addTarget:self action:@selector(cacTapReset:) forControlEvents:UIControlEventTouchUpInside];
    reset.tag = 902;
    [self.contentView addSubview:reset];

    UIButton *custom = [UIButton buttonWithType:UIButtonTypeSystem];
    [custom setTitle:@"自定义…" forState:UIControlStateNormal];
    custom.titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    custom.layer.cornerRadius = 8.0;
    custom.layer.borderWidth = 1.0;
    custom.layer.borderColor = [UIColor separatorColor].CGColor;
    [custom addTarget:self action:@selector(cacTapCustom:) forControlEvents:UIControlEventTouchUpInside];
    custom.tag = 901;
    [self.contentView addSubview:custom];
}

- (UILabel *)cacMakeTitle:(NSString *)t {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.text = t;
    l.font = [UIFont systemFontOfSize:10.0 weight:UIFontWeightMedium];
    l.textColor = [UIColor secondaryLabelColor];
    [self.contentView addSubview:l];
    return l;
}

/// 一排色块。纯色画圆、渐变画圆角方 —— 形状本身就是「单色 / 渐变」的说明书。
- (void)cacBuildChips:(NSMutableArray<UIControl *> *)arr
                names:(NSMutableArray<UILabel *> *)names
              presets:(NSArray<NSArray<NSString *> *> *)presets
               tagBase:(NSInteger)base
                 round:(BOOL)round {
    for (NSInteger i = 0; i < (NSInteger)presets.count; i++) {
        UIControl *c = [[UIControl alloc] initWithFrame:CGRectZero];
        c.tag = base + i;
        c.layer.cornerRadius = round ? 15.0 : 8.0;
        c.layer.borderWidth  = 1.0;
        c.layer.borderColor  = [UIColor separatorColor].CGColor;
        c.clipsToBounds = YES;
        [c addTarget:self action:@selector(cacTapPreset:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:c];
        [arr addObject:c];

        NSArray<UIColor *> *stops = CACColorPreviewStops(presets[i][1]);
        if (stops.count == 1) {
            // ★ 单色直接铺 backgroundColor：CAGradientLayer 只有一个色标时行为各版本不一致
            c.backgroundColor = stops[0];
        } else {
            CAGradientLayer *g = [CAGradientLayer layer];
            NSMutableArray *cols = [NSMutableArray array];
            for (UIColor *col in stops) [cols addObject:(id)col.CGColor];
            g.colors = cols;
            g.startPoint = CGPointMake(0, 0);
            g.endPoint   = CGPointMake(1, 1);
            g.cornerRadius = round ? 14.0 : 7.0;
            [c.layer addSublayer:g];
            g.name = @"g";
        }

        UILabel *n = [[UILabel alloc] initWithFrame:CGRectZero];
        n.text = presets[i][0];
        n.font = [UIFont systemFontOfSize:8.5 weight:UIFontWeightMedium];
        n.textColor = [UIColor secondaryLabelColor];
        n.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:n];   // ★ 放 contentView：放色块里会被 clipsToBounds 裁掉
        [names addObject:n];
    }
}

- (void)cacApply {
    NSString *raw = CACCellReadValue([self cacSpec]);
    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) raw = @"#ffffff";
    _valueLabel.text = raw;

    NSArray<UIColor *> *stops = CACColorPreviewStops(raw);
    [_currentBar.layer.sublayers makeObjectsPerformSelector:@selector(removeFromSuperlayer)];
    if (stops.count == 1) {
        _currentBar.backgroundColor = stops[0];
    } else {
        _currentBar.backgroundColor = [UIColor clearColor];
        CAGradientLayer *g = [CAGradientLayer layer];
        NSMutableArray *cols = [NSMutableArray array];
        for (UIColor *c in stops) [cols addObject:(id)c.CGColor];
        g.colors = cols;
        g.startPoint = CGPointMake(0, 0.5);
        g.endPoint   = CGPointMake(1, 0.5);
        g.frame = _currentBar.bounds;
        [_currentBar.layer addSublayer:g];
    }
    [_currentBar setNeedsLayout];

    // 命中哪个预设（纯色 / 渐变分开比，字符串完全相等才算，避免「差不多」误高亮）
    BOOL single = (stops.count == 1);
    NSArray *flat = CACColorFlatPresets();
    NSArray *grad = CACColorGradPresets();
    NSInteger flatSel = -1, gradSel = -1;
    if (single) {
        for (NSInteger i = 0; i < (NSInteger)flat.count; i++) {
            if ([flat[i][1] caseInsensitiveCompare:raw] == NSOrderedSame) { flatSel = i; break; }
        }
    } else {
        for (NSInteger i = 0; i < (NSInteger)grad.count; i++) {
            if ([grad[i][1] caseInsensitiveCompare:raw] == NSOrderedSame) { gradSel = i; break; }
        }
    }

    UIColor *accent = self.tintColor ?: [UIColor systemBlueColor];
    for (NSInteger i = 0; i < (NSInteger)_flatChips.count; i++) {
        UIControl *c = _flatChips[i];
        BOOL on = (i == flatSel);
        c.layer.borderWidth = on ? 3.0 : 1.0;
        c.layer.borderColor = (on ? accent : [UIColor separatorColor]).CGColor;
    }
    for (NSInteger i = 0; i < (NSInteger)_gradChips.count; i++) {
        UIControl *c = _gradChips[i];
        BOOL on = (i == gradSel);
        c.layer.borderWidth = on ? 3.0 : 1.0;
        c.layer.borderColor = (on ? accent : [UIColor separatorColor]).CGColor;
    }
}

- (void)cacTapPreset:(UIControl *)sender {
    NSInteger tag = sender.tag;
    NSString *v = nil;
    if (tag >= 100) {
        NSArray *g = CACColorGradPresets();
        NSInteger i = tag - 100;
        if (i >= 0 && i < (NSInteger)g.count) v = g[(NSUInteger)i][1];
    } else {
        NSArray *f = CACColorFlatPresets();
        if (tag >= 0 && tag < (NSInteger)f.count) v = f[(NSUInteger)tag][1];
    }
    if (!v) return;
    CACCellWriteValue([self cacSpec], v);
    @try { [self cacApply]; } @catch (NSException *e) {}
}

/// ★ v0.9.82：恢复默认文字颜色（白色）
- (void)cacTapReset:(UIButton *)sender {
    (void)sender;
    CACCellWriteValue([self cacSpec], @"#ffffff");
    @try { [self cacApply]; } @catch (NSException *e) {}
}

- (void)cacTapCustom:(UIButton *)sender {
    (void)sender;
    NSString *raw = CACCellReadValue([self cacSpec]);
    NSArray<UIColor *> *stops = CACColorPreviewStops(raw);

    UIAlertController *sheet =
        [UIAlertController alertControllerWithTitle:@"自定义文字配色"
                                            message:@"选两个颜色是渐变，选一个就是纯色"
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"选起点颜色" style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *a) {
        [self cacPickColorAtIndex:0];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"选终点颜色" style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *a) {
        [self cacPickColorAtIndex:1];
    }]];
    // ★ v0.9.82：单色入口（把当前起点色收成一个纯色）
    [sheet addAction:[UIAlertAction actionWithTitle:@"只用起点颜色（纯色）" style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *a) {
        NSString *hex = CACColorHex(stops.firstObject ?: [UIColor whiteColor]);
        CACCellWriteValue([self cacSpec], hex);
        @try { [self cacApply]; } @catch (NSException *e) {}
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"恢复默认（白色）" style:UIAlertActionStyleDestructive
                                           handler:^(UIAlertAction *a) {
        CACCellWriteValue([self cacSpec], @"#ffffff");
        @try { [self cacApply]; } @catch (NSException *e) {}
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    // iPad 上 actionSheet 必须有锚点，否则直接崩
    sheet.popoverPresentationController.sourceView = self;
    sheet.popoverPresentationController.sourceRect = self.bounds;

    UIViewController *host = CACTopViewController();
    [host presentViewController:sheet animated:YES completion:nil];
}

- (void)cacPickColorAtIndex:(NSInteger)idx {
    if (@available(iOS 14.0, *)) {
        _pickSlot = idx;
        UIColorPickerViewController *pk = [[UIColorPickerViewController alloc] init];
        pk.delegate = self;
        pk.supportsAlpha = NO;
        NSString *raw = CACCellReadValue([self cacSpec]);
        NSArray<UIColor *> *stops = CACColorPreviewStops(raw);
        if (idx < (NSInteger)stops.count) pk.selectedColor = stops[(NSUInteger)idx];
        UIViewController *host = CACTopViewController();
        [host presentViewController:pk animated:YES completion:nil];
    }
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController
                                      continuously:(BOOL)continuously {
    // 拖动过程中就实时生效（用户能一边滑一边看悬浮窗效果）
    NSString *raw = CACCellReadValue([self cacSpec]);
    NSArray<UIColor *> *stops = CACColorPreviewStops(raw);
    NSString *picked = CACColorHex(viewController.selectedColor);

    NSMutableArray<NSString *> *hexes = [NSMutableArray array];
    for (UIColor *c in stops) [hexes addObject:CACColorHex(c)];
    while ((NSInteger)hexes.count <= _pickSlot) [hexes addObject:@"#ffffff"];
    hexes[(NSUInteger)_pickSlot] = picked;
    if (hexes.count > 2) {
        // 自定义一律收敛成两色：起点 / 终点。多色预设请用上面的预设条。
        if (_pickSlot == 0) hexes = [@[ hexes[0], hexes.lastObject ] mutableCopy];
        else                hexes = [@[ hexes.firstObject, picked ] mutableCopy];
    }
    NSString *val = [hexes componentsJoinedByString:@","];
    CACCellWriteValue([self cacSpec], val);
    @try { [self cacApply]; } @catch (NSException *e) {}
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController {
    [self colorPickerViewControllerDidSelectColor:viewController continuously:NO];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    if (W < 60.0) W = self.bounds.size.width;
    if (W < 60.0) return;

    CGFloat pad = 16.0, gap = 6.0;
    CGFloat chipH = 30.0, nameH = 12.0;

    // ── 第一段：纯色 ──
    NSInteger n = (NSInteger)_flatChips.count;
    if (n < 1) return;
    CGFloat chipW = (W - pad * 2.0 - gap * (CGFloat)(n - 1)) / (CGFloat)n;
    if (chipW < 22.0) chipW = 22.0;
    _flatTitle.frame = CGRectMake(pad, 7.0, W - pad * 2.0, 12.0);
    CGFloat y1 = 21.0;
    for (NSInteger i = 0; i < n; i++) {
        UIControl *c = _flatChips[i];
        c.frame = CGRectMake(pad + (chipW + gap) * (CGFloat)i, y1, chipW, chipH);
        for (CALayer *l in c.layer.sublayers) {
            if ([l.name isEqualToString:@"g"]) l.frame = c.bounds;
        }
    }
    for (NSInteger i = 0; i < n && i < (NSInteger)_flatNames.count; i++) {
        _flatNames[i].frame = CGRectMake(pad + (chipW + gap) * (CGFloat)i,
                                         y1 + chipH + 1.0, chipW, nameH);
    }

    // ── 第二段：渐变 ──
    NSInteger m = (NSInteger)_gradChips.count;
    CGFloat y2Title = y1 + chipH + nameH + 6.0;
    _gradTitle.frame = CGRectMake(pad, y2Title, W - pad * 2.0, 12.0);
    CGFloat y2 = y2Title + 14.0;
    CGFloat gw = (W - pad * 2.0 - gap * (CGFloat)(MAX(m, 1) - 1)) / (CGFloat)MAX(m, 1);
    if (gw < 22.0) gw = 22.0;
    for (NSInteger i = 0; i < m; i++) {
        UIControl *c = _gradChips[i];
        c.frame = CGRectMake(pad + (gw + gap) * (CGFloat)i, y2, gw, chipH);
        for (CALayer *l in c.layer.sublayers) {
            if ([l.name isEqualToString:@"g"]) l.frame = c.bounds;
        }
    }
    for (NSInteger i = 0; i < m && i < (NSInteger)_gradNames.count; i++) {
        _gradNames[i].frame = CGRectMake(pad + (gw + gap) * (CGFloat)i,
                                         y2 + chipH + 1.0, gw, nameH);
    }

    // ── 第三段：当前效果 + 恢复默认 + 自定义 ──
    CGFloat y3 = y2 + chipH + nameH + 6.0;
    CGFloat btnW = 78.0;
    _currentBar.frame = CGRectMake(pad, y3, W - pad * 2.0 - btnW * 2.0 - 12.0, 26.0);
    if (_currentBar.layer.sublayers.count)
        _currentBar.layer.sublayers.firstObject.frame = _currentBar.bounds;
    _valueLabel.frame = CGRectMake(pad, y3 + 29.0, W - pad * 2.0, 12.0);

    UIButton *reset  = (UIButton *)[self.contentView viewWithTag:902];
    UIButton *custom = (UIButton *)[self.contentView viewWithTag:901];
    reset.frame  = CGRectMake(W - pad - btnW, y3, btnW, 26.0);
    custom.frame = CGRectMake(W - pad - btnW * 2.0 - 6.0, y3, btnW, 26.0);
}

@end


#pragma mark - 根页图标卡片（v0.9.116）

// 用户给的原版首页样式：浅灰背景 + 一张张白色圆角卡片，
// 左边一个彩色圆角方块里放白色图标，中间标题，右边灰色 chevron。
// 这里是这条样式的最小实现，全部用系统色 + SF Symbols，不打包任何图片资源：
//   · 浅色模式卡片纯白、深色模式自动变 #1C1C1E（secondarySystemGroupedBackgroundColor）
//   · 图标底色由 specifier 的 cacTint 决定（red/orange/green/teal/blue/indigo/purple/pink/gray）
//   · 同一个类兼顾「开关行」：specifier 带 cacSwitch=YES 时把 chevron 换成 UISwitch

static UIColor *CACIconTint(id name) {
    if (![name isKindOfClass:[NSString class]]) return [UIColor systemBlueColor];
    NSString *s = name;
    if ([s isEqualToString:@"red"])    return [UIColor systemRedColor];
    if ([s isEqualToString:@"orange"]) return [UIColor systemOrangeColor];
    if ([s isEqualToString:@"green"])  return [UIColor systemGreenColor];
    if ([s isEqualToString:@"teal"])   return [UIColor systemTealColor];
    if ([s isEqualToString:@"blue"])   return [UIColor systemBlueColor];
    if ([s isEqualToString:@"indigo"]) return [UIColor systemIndigoColor];
    if ([s isEqualToString:@"purple"]) return [UIColor systemPurpleColor];
    if ([s isEqualToString:@"pink"])   return [UIColor systemPinkColor];
    if ([s isEqualToString:@"yellow"]) return [UIColor systemYellowColor];
    if ([s isEqualToString:@"gray"])   return [UIColor systemGrayColor];
    return [UIColor systemBlueColor];
}

@implementation CACIconCell {
    UIView      *_card;
    UIView      *_iconWrap;
    UIImageView *_iconView;
    UILabel     *_title;
    UILabel     *_sub;
    UIImageView *_chevron;
    UISwitch    *_sw;
}

// ★ v0.9.118：PSLinkCell 会自己再画一个 disclosure indicator，
//   和卡片里那个 chevron 叠成了「两个箭头」。
//   这里把系统的那个强制成 None —— 注意**绝对不能**同样拦 setAccessoryView:，
//   开关行的 UISwitch 就是走 accessoryView 来的，拦了整个开关会消失。
- (void)setAccessoryType:(UITableViewCellAccessoryType)accessoryType {
    [super setAccessoryType:UITableViewCellAccessoryNone];
}

- (void)cacBuild {
    self.backgroundColor = [UIColor clearColor];
    self.contentView.backgroundColor = [UIColor clearColor];

    // ★ 必须给一个透明的 selectedBackgroundView：默认那层灰会把整张卡片盖住，
    //   看上去就是「卡片被切掉了」。高亮改由下面 setSelected: 改卡片底色实现。
    self.selectionStyle = UITableViewCellSelectionStyleDefault;
    UIView *sel = [[UIView alloc] initWithFrame:CGRectZero];
    sel.backgroundColor = [UIColor clearColor];
    self.selectedBackgroundView = sel;

    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.layer.cornerRadius  = 14.0;
    _card.layer.masksToBounds = YES;
    _card.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    [self.contentView addSubview:_card];

    _iconWrap = [[UIView alloc] initWithFrame:CGRectZero];
    _iconWrap.layer.cornerRadius  = 10.5;
    _iconWrap.layer.masksToBounds = YES;
    [_card addSubview:_iconWrap];

    _iconView = [[UIImageView alloc] initWithFrame:CGRectZero];
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.tintColor = [UIColor systemBlueColor];   // 具体色在 cacApply 里按 cacTint 覆盖
    [_iconWrap addSubview:_iconView];

    _title = [[UILabel alloc] initWithFrame:CGRectZero];
    _title.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightRegular];
    _title.textColor = [UIColor labelColor];
    _title.numberOfLines = 1;
    _title.lineBreakMode = NSLineBreakByTruncatingTail;
    [_card addSubview:_title];

    _sub = [[UILabel alloc] initWithFrame:CGRectZero];
    _sub.font = [UIFont systemFontOfSize:12.0];
    _sub.textColor = [UIColor secondaryLabelColor];
    _sub.numberOfLines = 1;
    _sub.lineBreakMode = NSLineBreakByTruncatingTail;
    [_card addSubview:_sub];

    self.accessoryType = UITableViewCellAccessoryNone;
    _chevron = [[UIImageView alloc] initWithFrame:CGRectZero];
    _chevron.contentMode = UIViewContentModeScaleAspectFit;
    _chevron.tintColor = [UIColor tertiaryLabelColor];
    if (@available(iOS 13.0, *)) {
        _chevron.image = [UIImage systemImageNamed:@"chevron.right"
                                 withConfiguration:[UIImageSymbolConfiguration
                                                     configurationWithPointSize:13.0
                                                                         weight:UIImageSymbolWeightSemibold]];
    }
    [_card addSubview:_chevron];

    _sw = [[UISwitch alloc] initWithFrame:CGRectZero];
    [_sw addTarget:self action:@selector(cacToggle:) forControlEvents:UIControlEventValueChanged];
    _sw.hidden = YES;
    [_card addSubview:_sw];
}

- (void)cacApply {
    PSSpecifier *sp = [self cacSpec];

    // ★ 一律走 CACSpecProp：Preferences 的 loader 不保证把自定义键透传给
    //   PSSpecifier，拿不到时它还会回 bundle plist 里按 key 反查一次。
    id label = CACSpecProp(sp, @"label");
    if (![label isKindOfClass:[NSString class]] || [(NSString *)label length] == 0) {
        label = CACSpecProp(sp, @"Title");
    }
    _title.text = [label isKindOfClass:[NSString class]] ? label : @"";

    id sub = CACSpecProp(sp, @"subtitle");
    _sub.text = [sub isKindOfClass:[NSString class]] ? sub : nil;

    id iconName = CACSpecProp(sp, @"cacIcon");
    if (![iconName isKindOfClass:[NSString class]] || [(NSString *)iconName length] == 0) {
        iconName = @"circle.fill";
    }
    UIImage *img = nil;
    if (@available(iOS 13.0, *)) {
        img = [UIImage systemImageNamed:iconName
                      withConfiguration:[UIImageSymbolConfiguration
                                          configurationWithPointSize:19.0
                                                              weight:UIImageSymbolWeightSemibold]];
    }
    _iconView.image = img;
    // ★ v0.9.117：对齐原版「电话助手」首页的观感 —— 图标底是**同色浅底**，
    //   图标本身是**实色**，而不是「彩色实底 + 白色图标」。
    //   浅底用同色 0.15 alpha，深色模式下同样成立（卡片本身是深灰，浅色块依然可辨）。
    UIColor *tint = CACIconTint(CACSpecProp(sp, @"cacTint"));
    _iconWrap.backgroundColor = [tint colorWithAlphaComponent:0.15];
    _iconView.tintColor = tint;

    BOOL isSwitch = [CACSpecProp(sp, @"cacSwitch") boolValue];
    _sw.hidden      = !isSwitch;
    _chevron.hidden = isSwitch;
    if (isSwitch) {
        id v = CACCellReadValue(sp);
        _sw.on = [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : NO;
    }
    [self setNeedsLayout];
}

- (void)cacToggle:(UISwitch *)s {
    CACCellWriteValue([self cacSpec], @(s.isOn));
}

- (void)setSelected:(BOOL)selected animated:(BOOL)animated {
    [super setSelected:selected animated:animated];
    UIColor *want = selected ? [UIColor tertiarySystemGroupedBackgroundColor]
                             : [UIColor secondarySystemGroupedBackgroundColor];
    if (animated) {
        [UIView animateWithDuration:0.15 animations:^{ _card.backgroundColor = want; }];
    } else {
        _card.backgroundColor = want;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    CGFloat hInset = 20.0;      // 卡片左右外边距（原版比系统分组列表更靠内）
    CGFloat vInset = 5.5;       // 上下各 5.5 → 相邻卡片之间 11pt 空隙
    _card.frame = CGRectMake(hInset, vInset,
                             MAX(0.0, W - hInset * 2.0),
                             MAX(0.0, H - vInset * 2.0));

    CGFloat cw = CGRectGetWidth(_card.bounds);
    CGFloat ch = CGRectGetHeight(_card.bounds);

    CGFloat iw = 40.0;
    _iconWrap.frame = CGRectMake(15.0, (ch - iw) / 2.0, iw, iw);
    _iconView.frame = CGRectMake(10.0, 10.0, iw - 20.0, iw - 20.0);

    CGFloat rightPad = _sw.hidden ? 28.0 : 68.0;
    CGFloat tx = 15.0 + iw + 14.0;
    CGFloat tw = cw - tx - rightPad;
    if (tw < 60.0) tw = 60.0;

    if (_sub.text.length > 0) {
        _title.frame = CGRectMake(tx, ch / 2.0 - 20.0, tw, 22.0);
        _sub.frame   = CGRectMake(tx, ch / 2.0 + 2.0,  tw, 16.0);
    } else {
        _title.frame = CGRectMake(tx, (ch - 24.0) / 2.0, tw, 24.0);
        _sub.frame   = CGRectZero;
    }

    if (!_sw.hidden) {
        _sw.frame = CGRectMake(cw - 14.0 - CAC_SWITCH_W, (ch - 31.0) / 2.0, CAC_SWITCH_W, 31.0);
    }
    _chevron.frame = CGRectMake(cw - 15.0 - 12.0, (ch - 15.0) / 2.0, 12.0, 15.0);
}

@end

#pragma mark - 星期几颜色（v0.9.202）

/// 录音列表里「周一」这类文字的颜色。表里只存一个 `#RRGGBB`，
/// 点整行弹系统调色盘；拖动时实时写回 + 广播，电话 App 的录音列表会跟着换色。
@interface CACWeekColorCell () <UIColorPickerViewControllerDelegate>
@end

@implementation CACRouteCell {
    UILabel            *_title;
    UISegmentedControl *_seg;
    NSArray            *_values;
}

- (void)cacBuild {
    _title = [self cacMakeLabel:16.0 color:[UIColor labelColor]];
    _seg = [[UISegmentedControl alloc] initWithItems:@[]];
    [_seg addTarget:self action:@selector(cacRouteChanged:)
   forControlEvents:UIControlEventValueChanged];
    [self.contentView addSubview:_seg];
}

- (void)cacApply {
    PSSpecifier *sp = [self cacSpec];
    _title.text = [sp propertyForKey:@"label"] ?: @"";

    NSArray *titles = CACSpecTitles(sp);
    NSArray *values = CACSpecValues(sp);
    if (![titles isKindOfClass:[NSArray class]]) titles = @[];
    if (![values isKindOfClass:[NSArray class]] || values.count != titles.count) values = nil;
    _values = values;

    if (_seg.numberOfSegments != (NSInteger)titles.count) {
        [_seg removeAllSegments];
        for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
            id t = titles[(NSUInteger)i];
            [_seg insertSegmentWithTitle:([t isKindOfClass:[NSString class]] ? t : [t description])
                                 atIndex:(NSUInteger)i animated:NO];
        }
    }
    [_seg setTitleTextAttributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:13.0] }
                         forState:UIControlStateNormal];

    NSInteger sel = 0;
    id cur = CACCellReadValue(sp);
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        id v = _values ? _values[(NSUInteger)i] : @(i);
        if ([[v description] isEqualToString:[cur description]]) { sel = i; break; }
    }
    if (sel < _seg.numberOfSegments) _seg.selectedSegmentIndex = sel;
    [self setNeedsLayout];
}

- (void)cacRouteChanged:(UISegmentedControl *)s {
    NSInteger i = s.selectedSegmentIndex;
    id v = (_values && i < (NSInteger)_values.count) ? _values[(NSUInteger)i] : @(i);
    CACCellWriteValue([self cacSpec], v);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    if (W < 100.0) W = self.bounds.size.width;
    if (W < 100.0) return;
    CGFloat pad = 16.0;
    CGFloat segW = MIN(220.0, W * 0.56);
    _seg.frame = CGRectMake(W - pad - segW, (H - 32.0) / 2.0, segW, 32.0);
    _title.frame = CGRectMake(pad, 0, W - segW - pad * 2.0 - 8.0, H);
}

@end

@implementation CACWeekColorCell {
    UILabel *_title;
    UILabel *_val;
    UIView  *_swatch;
}

- (void)cacBuild {
    _title = [self cacMakeLabel:16.0 color:[UIColor labelColor]];
    _val   = [self cacMakeLabel:12.0 color:[UIColor secondaryLabelColor]];
    _val.font = [UIFont monospacedSystemFontOfSize:11.0 weight:UIFontWeightRegular];

    _swatch = [[UIView alloc] initWithFrame:CGRectZero];
    _swatch.layer.cornerRadius = 7.0;
    _swatch.layer.borderWidth  = 1.0;
    _swatch.layer.borderColor  = [UIColor separatorColor].CGColor;
    _swatch.clipsToBounds = YES;
    _swatch.userInteractionEnabled = NO;
    [self.contentView addSubview:_swatch];

    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacTapColor:)];
    [self.contentView addGestureRecognizer:tap];
}

- (NSString *)cacHex {
    id v = CACCellReadValue([self cacSpec]);
    if ([v isKindOfClass:[NSString class]] && ((NSString *)v).length > 0) return v;
    return @"#ff9f0a";
}

- (void)cacApply {
    _title.text = [[self cacSpec] propertyForKey:@"label"] ?: @"星期文字颜色";
    NSString *hex = [self cacHex];
    _val.text = [hex uppercaseString];
    _swatch.backgroundColor = CACColorPreviewStops(hex).firstObject ?: [UIColor systemOrangeColor];
    [self setNeedsLayout];
}

- (void)cacTapColor:(id)sender {
    (void)sender;
    if (@available(iOS 14.0, *)) {
        UIColorPickerViewController *pk = [[UIColorPickerViewController alloc] init];
        pk.delegate = self;
        pk.supportsAlpha = NO;
        pk.selectedColor = CACColorPreviewStops([self cacHex]).firstObject ?: [UIColor systemOrangeColor];
        [CACTopViewController() presentViewController:pk animated:YES completion:nil];
    }
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController
                                    continuously:(BOOL)continuously {
    (void)continuously;
    CACCellWriteValue([self cacSpec], CACColorHex(viewController.selectedColor));
    @try { [self cacApply]; } @catch (NSException *e) {}
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController {
    [self colorPickerViewControllerDidSelectColor:viewController continuously:NO];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    CGFloat H = self.contentView.bounds.size.height;
    if (W < 60.0) W = self.bounds.size.width;
    if (W < 60.0) return;

    CGFloat sw = 30.0, pad = 16.0;
    _swatch.frame = CGRectMake(W - pad - sw, (H - sw) / 2.0, sw, sw);
    CGFloat tw = W - pad * 2.0 - sw - 12.0;
    _title.frame = CGRectMake(pad, 10.0, tw, 22.0);
    _val.frame   = CGRectMake(pad, 32.0, tw, 16.0);
}

@end
