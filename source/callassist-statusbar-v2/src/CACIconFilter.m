//
//  CACIconFilter.m
//  CallAssistStatusBar v2
//

#import "CACIconFilter.h"
#import "CACStatusItemGeometry.h"   // ★ v0.9.106：单 item 位置 / 缩放
#import "CACPrefs.h"
#import "CACIconHub.h"      // ★ v0.9.17：图标定义 / 状态判定 / 布局的唯一真源
#import <objc/runtime.h>   // ★ v0.9.16：item 级钩子要 class_getInstanceMethod / class_addMethod

@interface CACIconFilter ()
// ★ 显式声明：下面那几个 C 函数（item 级钩子）里会发这些消息，
//   而实现写在 @implementation 靠后的位置 —— 不声明的话 clang 会报
//   「instance method not found」（theos 默认 -Werror）。
- (BOOL)shouldHideKeyword:(NSString *)kw;
- (NSString *)cacIdentifierOf:(UIView *)view;
- (void)cacRebuildHideSets;
// ★ v0.9.75：采集「系统自己要画什么」（见 shouldSuppressItem:withData:）
- (void)cacNoteLiveEntry:(NSString *)key on:(BOOL)on;
@end

@implementation CACIconFilter {
    NSSet<NSString *> *_iconKeywords;      // 生效的图标关键字（= 偏好关键字 ∪ 本帧绘制项的）
    NSSet<NSString *> *_prefKeywords;      // 只由偏好算出来的关键字
    NSSet<NSString *> *_prefHideIdents;    // 偏好要求精确藏掉的 ident（show 关 / hide 开）
    NSSet<NSString *> *_hideIdents;        // 生效的 ident 集合（= 偏好 ∪ 本帧绘制）
    NSSet<NSString *> *_drawnIdents;       // 图标条本帧实际画了哪些（= 本帧各宿主的**并集**）
    NSMutableSet<NSString *> *_frameDrawn; // ★ v0.9.25：本帧累加中的并集（beginFrame 起、commitFrame 止）
    BOOL               _frameActive;       // ★ v0.9.25：是否处在「一帧之内」
    BOOL               _wantHideSysTime;   // 偏好层：允许隐藏原机时间
    NSHashTable<UIView *> *_hiddenViews;   // 我们隐藏过的全部视图（弱引用）
    NSHashTable<UIView *> *_timeViews;     // 其中属于「原机时间」的视图
    BOOL               _applying;          // 重入保护

    // 文本改写（原版「自定义运营商 / 修改数据标识」）
    NSString          *_carrierText;
    NSString          *_carrierText2;    // CarrierName2 卡2自定义文本
    BOOL               _rep4G;
    NSString          *_signalText;
    NSInteger          _applyCarrierCount;   // 一帧内已改写的运营商视图数（双卡区分）

    // ★ v0.9.75：「系统这一刻自己要画什么」的实时快照（entryKey -> 记录时刻）。
    //   来源是 `canEnableDisplayItem:fromData:` 钩子 —— 系统每刷新一次状态栏，
    //   就会把每个 indicator item 连着**它自己的 data** 问一遍「要不要显示」。
    //   这是「跟随系统」最权威的一路：它说没有 = 系统真的没在画，
    //   比探针去问 MTAlarmManager / BluetoothManager 的缓存准得多。
    NSMutableDictionary<NSString *, NSNumber *> *_liveEntries;
}

+ (instancetype)shared {
    static CACIconFilter *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _iconKeywords    = [NSSet set];
        _hiddenViews     = [NSHashTable weakObjectsHashTable];
        _timeViews       = [NSHashTable weakObjectsHashTable];
        [self reloadFromPrefs];
    }
    return self;
}

// 开关 -> 状态栏 item identifier 关键字（只放图标，时间单独处理）
+ (NSDictionary<NSString *, NSArray<NSString *> *> *)cacIconMap {
    static NSDictionary *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            @"HideLocationIcon":        @[@"location"],
            @"HideBluetoothIcon":       @[@"bluetooth"],
            @"HideAlarmIcon":           @[@"alarm"],
            @"HideMuteIcon":            @[@"mute"],
            @"HideVPNIcon":             @[@"vpn"],
            @"HideFocusIcon":           @[@"focus"],
            @"HideHeadphoneIcon":       @[@"headphone"],
            @"HideRotationLockIcon":    @[@"rotationlock", @"orientationlock"],
            @"HideScreenRecordingIcon": @[@"screening", @"recording", @"screenrecording"],
            @"HideBatteryIcon":         @[@"battery"],
            // ★ v0.9.106：麦克风 / 相机正在使用时的绿色（或橙色）小圆点。
            //   identifier 实测为 `sensorActivityIndicator`；`sensor` 这个关键字
            //   只出现在它身上，不会误伤别的 item。
            @"HideSensorIcon":          @[@"sensor"],
        };
    });
    return map;
}

// 原版「自定义图标」开关 → 需要藏掉的系统 item 关键字。
// 只要开了自定义图标，对应的系统原件就藏掉（由 CACIconThemeView 重画）。
+ (NSDictionary<NSString *, NSArray<NSString *> *> *)cacCustomIconMap {
    static NSDictionary *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            // 信号（含副卡）与数据都在 cellular 那一组里
            @"isShowSignal":      @[@"cellular", @"signal", @"dual", @"secondary"],
            @"isShowDataNetWork": @[@"cellular", @"signal", @"dual", @"secondary"],
            @"isShowSignalWIFI":  @[@"wifi"],
            @"isShowBatteryicon": @[@"battery"],
            // ★ v0.9.18：`isShowSystemicon`（系统图标总开关）**从这里删掉**。
            //   它以前的意思是「总开 = 把这一整批系统图标全藏掉，我们自己重画」，
            //   但「藏」是按关键字做关键字匹配的 —— 我们**根本画不出来**的那几个
            //   （录屏 / 录音 / 电话转接…）就被连坐藏掉，用户直接丢了图标。
            //   现在统一走 CACIconFilter 的 drawn-set：**画了哪个才藏哪个**，
            //   一条语义只留一个实现（§6.52），也不会再出现「总开一开，录屏就没了」。
        };
    });
    return map;
}

// 原版「系统图标开关」这一组（isShowSystem*）里的**单个图标开关**。
// 语义是「显示 XX 图标」：**关掉 = 不要在状态栏显示它** → 视作要隐藏系统原件。
// 这些开关默认全是 YES，所以默认行为不变；只有用户主动关掉才隐藏。
// （总开关 isShowSystemicon 那条路在上面 cacCustomIconMap 里，是「藏原件 + 自己重画」。）
//
// ★ v0.9.17：这张表**不再单列** —— 收进 CACIconHub.h 的定义表（每个图标的
//   hideKey / showKey 写在一起），避免「同一条语义散在两个函数里」再次漂移（§6.52）。
//   判定仍然在 reloadFromPrefs 里做，见那里的 ①。

#pragma mark - 隐藏集合（偏好 ∪ 本帧绘制）

/// 重算「要藏哪些」：= 偏好要求的 ident ∪ 本帧实际画出来的 ident。
/// 后者是防重影的关键：图标条一旦画了某个图标，系统原件就必须同步让位。
- (void)cacRebuildHideSets {
    NSMutableSet<NSString *> *idents = [NSMutableSet setWithSet:_prefHideIdents ?: [NSSet set]];
    NSMutableSet<NSString *> *kws   = [NSMutableSet setWithSet:_prefKeywords ?: [NSSet set]];

    for (NSString *ident in _drawnIdents ?: [NSSet set]) {
        [idents addObject:ident];
        const CACIconDef *d = CACIconDefForIdent(ident);
        if (d && d->kws) {
            NSString *all = [NSString stringWithUTF8String:d->kws];
            for (NSString *kw in [all componentsSeparatedByString:@","]) {
                if (kw.length) [kws addObject:kw];
            }
        }
    }

    BOOL changed = ![_hideIdents isEqualToSet:idents] || ![_iconKeywords isEqualToSet:kws];
    _hideIdents   = idents;
    _iconKeywords = kws;
    if (changed) [self restore];   // 规则变了：先全部还原，下一轮按新规则重设
}

- (void)setDrawnIdents:(NSSet<NSString *> *)idents {
    NSSet *n = idents ? [NSSet setWithSet:idents] : [NSSet set];

    // ★ v0.9.25：一帧之内（多宿主）**只累加、不替换**。
    //   用后一个宿主的集合覆盖前一个，会让「被显示的那个宿主」上刚藏好的系统原件
    //   被 restore 放回来（原因见 CACIconFilter.h 里 beginFrame 的注释）。
    if (_frameActive) {
        if (!_frameDrawn) _frameDrawn = [NSMutableSet set];
        [_frameDrawn unionSet:n];
        return;                          // 真正的重算在 commitFrame 里统一做
    }

    if ([n isEqualToSet:_drawnIdents ?: [NSSet set]]) return;
    _drawnIdents = n;
    [self cacRebuildHideSets];
}

#pragma mark - ★ v0.9.25：一帧的边界

- (void)beginFrame {
    _frameActive = YES;
    _frameDrawn  = [NSMutableSet set];
}

- (void)commitFrame {
    _frameActive = NO;
    NSSet *n = _frameDrawn ? [NSSet setWithSet:_frameDrawn] : [NSSet set];
    _frameDrawn = nil;

    if ([n isEqualToSet:_drawnIdents ?: [NSSet set]]) return;
    _drawnIdents = n;
    [self cacRebuildHideSets];           // 变了会先 restore，随后各宿主按新规则重新藏
}

- (NSSet<NSString *> *)drawnIdents {
    return _drawnIdents ?: [NSSet set];
}

/// ★ v0.9.76：诊断用 —— 每条 live 记录还活着多久。
/// 「跟随系统」的判定过程中，这一组是唯一直接来自系统渲染决策的证据；
/// 用户报「关掉了还显示」时，先看这里有没有一条几十秒前的「开」还挂着。
- (NSString *)liveEntriesDiag {
    if (_liveEntries.count == 0) return @"（空：系统还没问过任何 item）";
    double now = CFAbsoluteTimeGetCurrent();
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *k in [[_liveEntries allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        double t = [_liveEntries[k] doubleValue];
        [parts addObject:[NSString stringWithFormat:@"%@(%.1fs前)", k, now - t]];
    }
    return [parts componentsJoinedByString:@", "];
}

- (void)reloadFromPrefs {
    // ★ 兜底：item 级钩子随手装上，幂等。
    [CACIconFilter installItemHooks];

    NSMutableSet *set = [NSMutableSet set];
    NSMutableSet *idents = [NSMutableSet set];

    // ── ① 图标定义表（唯一真源）────────────────────────────────────
    //   hide 开 → 藏系统原件（用户明确要「隐藏」）
    //   画出来了 → 由 cacRebuildHideSets 把 ident 补进来（防重影）
    //   其余情况 → **一律不动系统原件**
    //
    // ★ v0.9.20：这条里**去掉了「show 关也藏」**。理由：
    //   ① 与面板默认值打架：默认关的那几个（定位 / 静音 / 勿扰 / 耳机 / 音量）
    //      会在用户什么都没做的情况下被我们藏掉系统原件 —— 用户会觉得「图标少了」；
    //   ② 语义上也说不通：「显示 XX 图标」是「要不要用我们的彩色素材重画」，
    //      关掉它应该退回**系统原本的样子**，而不是把系统那个也一起抹掉。
    //   要藏系统原件，用「隐藏状态栏系统图标」那一组（hideKey）—— 职责单一，不会互相打架。
    const CACIconDef *defs = CACIconDefs();
    for (size_t i = 0; i < CACIconDefCount(); i++) {
        const CACIconDef *d = &defs[i];
        if (!d->ident || !d->hideKey) continue;
        BOOL hide = [CACPrefs boolForKey:[NSString stringWithUTF8String:d->hideKey] def:NO];
        if (!hide) continue;
        NSString *ident = [NSString stringWithUTF8String:d->ident];
        [idents addObject:ident];
        if (d->kws) {
            NSString *all = [NSString stringWithUTF8String:d->kws];
            for (NSString *kw in [all componentsSeparatedByString:@","]) {
                if (kw.length) [set addObject:kw];
            }
        }
    }

    // ── ② 表外的老键（没有 indicator item / 不画素材的那几个）──────────
    for (NSString *key in [CACIconFilter cacIconMap]) {
        if ([CACPrefs boolForKey:key def:NO]) {
            [set addObjectsFromArray:[CACIconFilter cacIconMap][key]];
        }
    }

    // ── ③ 原版「自定义图标」开关：开了就藏对应的系统原件（CACIconThemeView 重画）──
    for (NSString *key in [CACIconFilter cacCustomIconMap]) {
        if ([CACPrefs boolForKey:key def:NO]) {
            [set addObjectsFromArray:[CACIconFilter cacCustomIconMap][key]];
        }
    }

    // ★ v0.9.16 那条「系统图标开关组里的单个开关」的路，v0.9.17 已并入上面的 ① ——
    //   开关名和 ident 现在写在 CACIconHub.h 的同一张表里，不再需要第二份映射。

    // 只有「我们自己要画时间」时才允许藏原机时间，否则用户会连时间都没有。
    // 键名对齐原版面板：isShowTimeText（时间格式总开）+ HideSystemTime（隐藏原机时间）
    BOOL showTime = [CACPrefs boolForKey:@"isShowTimeText"  def:NO];
    BOOL wantHide = [CACPrefs boolForKey:@"HideSystemTime"  def:YES];
    BOOL newWant  = (showTime && wantHide);

    // 自定义运营商 / 数据标识（留空 = 不修改）
    _carrierText  = [CACPrefs stringForKey:@"CarrierName"  def:@""];
    _carrierText2 = [CACPrefs stringForKey:@"CarrierName2" def:@""];
    _rep4G        = [CACPrefs boolForKey:@"isRep4GText"    def:NO];
    _signalText   = [CACPrefs stringForKey:@"SignalText"   def:@""];

    BOOL timeChanged = (newWant != _wantHideSysTime);
    _wantHideSysTime = newWant;

    _prefKeywords   = set;
    _prefHideIdents = idents;
    [self cacRebuildHideSets];        // 生效集合 = 偏好 ∪ 本帧绘制；变了会自己 restore

    if (timeChanged) [self restore];  // 时间规则变了也要整体重设一遍
}

#pragma mark - 应用

- (void)applyToStatusBar:(UIView *)statusBar hideSystemTime:(BOOL)hideSystemTime {
    if (![statusBar isKindOfClass:[UIView class]]) return;
    if (_applying) return;                       // 重入保护

    BOOL hideTime = (hideSystemTime && _wantHideSysTime);
    BOOL hasTextOverride = (_carrierText.length > 0) || (_carrierText2.length > 0) ||
                           (_rep4G && _signalText.length > 0);

    _applyCarrierCount = 0;                  // 双卡运营商：每帧从 0 数起

    // 这一帧不需要藏时间：把之前藏过的时间放回来，然后继续处理图标
    if (!hideTime) [self cacRestoreTimeViews];

    // ★ v0.9.106：除了「要藏图标 / 要藏时间 / 要改文字」，还有第三种活要干 ——
    //   给定位图标和后台活动块挪位置。少了这一条，用户只调位置时这里会直接 return。
    if (_iconKeywords.count == 0 && !hideTime && !hasTextOverride &&
        !CACStatusItemGeometryActive()) return;

    _applying = YES;
    @try {
        [self cacWalk:statusBar depth:0 hideTime:hideTime];
    } @catch (NSException *e) {
        // 吞掉，绝不影响状态栏
    }
    _applying = NO;
}

- (void)cacWalk:(UIView *)view depth:(NSInteger)depth hideTime:(BOOL)hideTime {
    if (depth > 12) return;
    NSArray<UIView *> *subs = view.subviews;
    if (subs.count == 0) return;

    for (UIView *sub in subs) {
        @try {
            BOOL handled = NO;

            if ([self cacIsTimeView:sub]) {
                if (hideTime) [self cacForceHide:sub isTime:YES];
                handled = YES;                       // 时间视图是叶子，不再下钻
            } else if (hideTime && [_timeViews containsObject:sub]) {
                [self cacForceHide:sub isTime:YES];   // 之前藏过的，继续压住
                handled = YES;
            }

            if (!handled) {
                [self cacApplyIconIfMatched:sub];
                [self cacApplyTextOverride:sub];
                // ★ v0.9.106：不依赖 `_UIStatusBarItemView`（iOS 16.3.1 没有这个类），
                //   直接按视图的 identifier 找定位 / 后台活动，挂一层 transform。
                CACApplyStatusItemGeometry(sub);
                [self cacWalk:sub depth:depth + 1 hideTime:hideTime];
            }
        } @catch (NSException *e) {}
    }
}

#pragma mark - 时间视图识别（三条规则并联）

- (BOOL)cacIsTimeView:(UIView *)view {
    Class cls = [view class];
    if (!cls) return NO;
    NSString *cn = NSStringFromClass(cls);
    if (cn.length == 0) return NO;

    // ① 类名直判（iOS 13~17 都存在这两种命名）
    if ([cn containsString:@"TimeItemView"] || [cn containsString:@"DateItemView"]) return YES;

    // ② item.identifier / identifier
    NSString *ident = [self cacIdentifierOf:view];
    if (ident.length > 0) {
        NSString *l = [ident lowercaseString];
        if ([l containsString:@"time"] || [l containsString:@"date"]) return YES;
    }

    // ③ ★ iOS 16/17 的关键：原生时间就是 _UIStatusBarStringView（UILabel 子类）
    if ([cn containsString:@"StatusBarStringView"] || [cn containsString:@"StatusBarTime"]) {
        NSString *t = nil;
        @try { t = [view valueForKey:@"text"]; } @catch (NSException *e) {}
        if ([t isKindOfClass:[NSString class]] && [self cacLooksLikeClock:(NSString *)t]) return YES;
    }
    return NO;
}

// 是否是「纯时钟串」：9:41 / 09:41 / 9:41:07 / 9:41 AM（12 小时制带 U+202F 窄空格）
- (BOOL)cacLooksLikeClock:(NSString *)s {
    if (![s isKindOfClass:[NSString class]] || s.length == 0) return NO;
    if (s.length > 12) return NO;

    NSMutableString *m = [s mutableCopy];
    [m replaceOccurrencesOfString:@"\u202F" withString:@" " options:0 range:NSMakeRange(0, m.length)];
    [m replaceOccurrencesOfString:@"\u00A0" withString:@" " options:0 range:NSMakeRange(0, m.length)];
    NSString *t = [m stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (t.length < 4) return NO;

    // 去掉可选的 AM/PM（含中文 上午/下午）
    for (NSString *suffix in @[@"AM", @"PM", @"am", @"pm", @"上午", @"下午"]) {
        if ([t hasSuffix:suffix]) {
            t = [[t substringToIndex:t.length - suffix.length]
                 stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            break;
        }
    }

    NSArray<NSString *> *hm = [t componentsSeparatedByString:@":"];
    if (hm.count != 2 && hm.count != 3) return NO;
    for (NSString *part in hm) {
        if (part.length == 0 || part.length > 2) return NO;
        for (NSUInteger i = 0; i < part.length; i++) {
            unichar ch = [part characterAtIndex:i];
            if (ch < '0' || ch > '9') return NO;
        }
    }
    return YES;
}

// 返回 YES 表示该视图是状态栏 item（无论是否命中）
- (void)cacApplyIconIfMatched:(UIView *)view {
    NSString *cls = NSStringFromClass([view class]);
    if (cls.length == 0) return;
    if (_iconKeywords.count == 0) return;

    // ★★★ v0.9.16 修的关键 bug：类名门槛从 `StatusBarItem` 放宽到 `StatusBar`。
    //
    //   旧代码第一句就是 `if (![cls containsString:@"StatusBarItem"]) return;`。
    //   而 iOS 16/17 里这些图标的视图类名是 **UIStatusBarLocationItemView /
    //   UIStatusBarBluetoothItemView / UIStatusBarLockItemView** 这种老式命名 ——
    //   "StatusBarLocationItemView" 里**没有** "StatusBarItem" 这个子串
    //   → 第一个判断就返回了，identifier 根本没被读过
    //   → 「定位/蓝牙/静音…」这些开关于是**永远不生效**。
    //
    //   现在：类名必须带 StatusBar（或 ItemView），关键字命中 **identifier 或类名** 就藏。
    if (![cls containsString:@"StatusBar"] && ![cls containsString:@"ItemView"]) return;

    NSString *ident = [self cacIdentifierOf:view];

    // 关键字同时匹配 identifier 与类名：有些机型/系统版本 identifier 是空的，
    // 但类名里明明白白写着 Location/Bluetooth。
    //
    // ★ v0.9.70：旧代码在这上面还有一句 `if (ident.length == 0) return;` ——
    //   于是「类名也能匹配」这条注释等于没生效：identifier 一空就直接跳过了。
    //   iOS 16/17 的电池 / 温度等 item view 经常拿不到 identifier，
    //   结果系统原件永远藏不掉 → 用户看到「我们的电池 + 系统同款电池」两个图标。
    //   现在 identifier 为空也继续，用类名单独参与匹配（只放宽、不新增关键字）。
    NSString *hay = [cls lowercaseString];
    if (ident.length > 0) {
        hay = [NSString stringWithFormat:@"%@|%@", [ident lowercaseString], hay];
    }

    for (NSString *kw in _iconKeywords) {
        if ([hay containsString:kw]) {
            [self cacHide:view isTime:NO];
            return;
        }
    }
}

// 自定义运营商 / 数据标识：best-effort 文本改写（留空时完全不动作）
- (void)cacApplyTextOverride:(UIView *)view {
    if (_carrierText.length == 0 && _carrierText2.length == 0 && !_rep4G) return;

    NSString *cn = NSStringFromClass([view class]);
    if (cn.length == 0) return;
    // ★ v0.9.65：放宽类名门槛。iOS 16/17 的运营商 / 数据文本视图是 _UIStatusBarStringView
    //   （含 "StatusBar" / "StringView"），旧式只认 StatusBarStringView/StatusBarItemView 会漏掉它。
    if (![cn containsString:@"StatusBar"] && ![cn containsString:@"StringView"]
        && ![cn containsString:@"ItemView"]) return;

    // ★ v0.9.65：文本读取兜底。部分系统版本 carrier 文本只存在 attributedText，不在 text。
    NSString *cur = nil;
    @try {
        id t = [view valueForKey:@"text"];
        if ([t isKindOfClass:[NSString class]] && [(NSString *)t length] > 0) cur = t;
    } @catch (NSException *e) {}
    if (cur.length == 0) {
        @try {
            id at = [view valueForKey:@"attributedText"];
            if ([at respondsToSelector:@selector(string)]) {
                NSString *s = [at string];
                if ([s isKindOfClass:[NSString class]] && s.length > 0) cur = s;
            }
        } @catch (NSException *e) {}
    }
    if (cur.length == 0) return;

    NSString *ident = [self cacIdentifierOf:view];
    NSString *lower = ident.length ? [ident lowercaseString] : @"";

    // ① 数据标识：4G / 5G / LTE → 自定义文本
    if (_rep4G && _signalText.length > 0) {
        NSString *t = [cur stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSArray<NSString *> *marks = @[@"4G", @"5G", @"LTE", @"4G LTE", @"5G+", @"5G UW", @"5G+ UW"];
        if ([marks containsObject:t]) {
            if (![cur isEqualToString:_signalText]) {
                @try { [view setValue:_signalText forKey:@"text"]; } @catch (NSException *e) {}
            }
            return;
        }
    }

    // ② 运营商：identifier 命中才改。先排除「数据网络类型」文本（4G/5G/LTE…），
    //    避免把数据标识视图误当运营商改名（iOS16 数据标识视图 identifier 也含 cellular）。
    if (_carrierText.length > 0 || _carrierText2.length > 0) {
        NSArray<NSString *> *netMarks = @[@"4G",@"5G",@"LTE",@"4G LTE",@"5G+",@"5G UW",@"5G+ UW",
                                          @"3G",@"E",@"EDGE",@"GPRS",@"1X",@"2G",@"VoLTE"];
        NSString *trimmed = [cur stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([netMarks containsObject:trimmed]) return;   // 是数据网络类型，不动
        BOOL hit = ([lower containsString:@"service"] || [lower containsString:@"carrier"] ||
                    [lower containsString:@"operator"] || [lower containsString:@"sim"] ||
                    [lower containsString:@"cellular"] || [lower containsString:@"telephony"] ||
                    [lower containsString:@"phonenumber"] || [lower containsString:@"subscriber"]);
        if (hit) {
            NSString *target = _carrierText;
            if (_carrierText2.length > 0 && _applyCarrierCount >= 1) target = _carrierText2;
            _applyCarrierCount++;
            if (target.length > 0 && ![cur isEqualToString:target]) {
                @try { [view setValue:target forKey:@"text"]; } @catch (NSException *e) {}
            }
        }
    }
}

#pragma mark - 写值
// 图标：只在需要变化时才写，避免每秒重复触发状态栏重排
- (void)cacHide:(UIView *)view isTime:(BOOL)isTime {
    if (view.hidden && view.alpha <= 0.01) {
        if (isTime && [_hiddenViews containsObject:view]) [_timeViews addObject:view];
        return;
    }
    view.hidden = YES;
    view.alpha  = 0.0;
    [_hiddenViews addObject:view];
    if (isTime) [_timeViews addObject:view];
}

// 时间：每帧强制复写 —— 系统会在每次刷新时间时把 hidden/alpha 改回来，
// 只做「变了才写」的优化就会漏掉，这正是旧版失败的第二个原因。
- (void)cacForceHide:(UIView *)view isTime:(BOOL)isTime {
    if (!view) return;
    view.hidden = YES;
    view.alpha  = 0.0;
    [_hiddenViews addObject:view];
    if (isTime) {
        [_timeViews addObject:view];
        // 双保险：把文本也清空。即使某些系统版本会重置 hidden，
        // 空文本也不会画出任何东西；系统下一分钟刷新时间时会重新赋值。
        @try {
            id cur = [view valueForKey:@"text"];
            if ([cur isKindOfClass:[NSString class]] && [(NSString *)cur length] > 0) {
                [view setValue:@"" forKey:@"text"];
            }
        } @catch (NSException *e) {}
    }
}

#pragma mark - identifier 提取（视图 / item 通用）

/// 从「状态栏 item 视图」或「_UIStatusBarItem 实例」上取 identifier 串。
///   视图 → view.item.identifier
///   item → 直接读自己的 identifier
/// identifier 可能是 NSString，也可能是 `_UIStatusBarIdentifier`（读 .string，
/// 再不行用 description，形如 `<location>`）。
///
/// ★ v0.9.16：从实例方法提成 C 函数 —— item 级钩子（canEnableDisplayItem:）
///   拿到的是 item 对象、不是视图，两边必须用同一套取值逻辑。
static NSString *CACIconIdentifierOfObject(id obj) {
    if (!obj) return nil;
    id ident = nil;
    @try {
        id item = [obj valueForKey:@"item"];          // 只有 item 视图有这个键
        if (item && item != obj) {
            @try { ident = [item valueForKey:@"identifier"]; } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}
    if (!ident) {
        @try { ident = [obj valueForKey:@"identifier"]; } @catch (NSException *e) {}
    }
    if (!ident) return nil;

    if ([ident isKindOfClass:[NSString class]]) {
        return [(NSString *)ident length] ? (NSString *)ident : nil;
    }
    @try {                                            // _UIStatusBarIdentifier.string
        id s = [ident valueForKey:@"string"];
        if ([s isKindOfClass:[NSString class]] && [(NSString *)s length] > 0) return s;
    } @catch (NSException *e) {}

    NSString *desc = [ident description];              // 形如 "<location>"
    if ([desc isKindOfClass:[NSString class]] && desc.length > 0) {
        NSString *t = [desc stringByTrimmingCharactersInSet:
                       [NSCharacterSet characterSetWithCharactersInString:@"<> \n"]];
        return t.length ? t : nil;
    }
    return nil;
}

- (NSString *)cacIdentifierOf:(UIView *)view {
    return CACIconIdentifierOfObject(view);
}

#pragma mark - item 级隐藏钩子（定位指示器 / 后台活动定位）

// 后台活动类型：实测（iOS 16.4 模拟器，`_systemImageNameForActivityType:`）
//   type = 12 / 13 → `location.north.circle.fill`（定位）
//   其余：1/3/5/8/10 = video.fill（录屏/录像）、6/7 = waveform（音频）、
//        9/11 = mic.fill（录音）、0 = phone.down.fill、14 = nearby.interactions
static const NSInteger kCACBATypeLocationA = 12;
static const NSInteger kCACBATypeLocationB = 13;

typedef BOOL (*CACCanEnableFn)(id, SEL, id, id);
static CACCanEnableFn gOrigCanEnableBase      = NULL;   // _UIStatusBarItem（通用实现）
static CACCanEnableFn gOrigCanEnableLocation  = NULL;   // _UIStatusBarIndicatorLocationItem
static CACCanEnableFn gOrigCanEnableBackAct   = NULL;   // _UIStatusBarBackgroundActivityItem
static int            gItemHooksInstalled     = 0;
static NSInteger      gHookedCount            = 0;   // ★ v0.9.76：实际装上的类数（诊断用）

/// 在 cls **自己**的方法实现上装钩子。
///
/// ★ 不能用 method_exchangeImplementations：`canEnableDisplayItem:fromData:` 的
///   基类实现挂在 `_UIStatusBarItem` 上，交换实现等于把所有 item（时间/电量/信号…）
///   的判断都改成我们的 —— 那是灾难。
///   这里：类自己没有实现（继承来的）走 class_addMethod 只加在子类上；
///   自己有实现（实测 location / backgroundActivity 就是）才 setImplementation。
static void CACHookCanEnableOn(Class cls, IMP newImp, IMP *outOld) {
    if (!cls || !newImp) return;
    SEL sel = NSSelectorFromString(@"canEnableDisplayItem:fromData:");
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;                                  // 该机型没有这个方法 → 什么也不装
    IMP old = method_getImplementation(m);
    const char *types = method_getTypeEncoding(m);
    if (class_addMethod(cls, sel, newImp, types)) {
        if (outOld) *outOld = old;                   // 继承来的：old 仍是父类实现
    } else {
        IMP prev = method_setImplementation(m, newImp);
        if (outOld) *outOld = prev;
    }
}

/// 基类通用判定（v0.9.17）：闹钟 / 方向锁 / VPN / 专注 / 蓝牙 / 飞机 … 都走这里。
/// 只认「item 自己报出来的 indicatorEntryKey」—— 认不出就原样交回系统。
static BOOL CACCanEnableBase(id self, SEL _cmd, id displayItem, id data) {
    @try {
        if ([[CACIconFilter shared] shouldSuppressItem:self withData:data]) return NO;
    } @catch (NSException *e) {}
    return gOrigCanEnableBase ? gOrigCanEnableBase(self, _cmd, displayItem, data) : YES;
}

/// 定位指示器：用户要藏 → 直接回答「不显示」。
/// 原版电话助手钩的就是这个方法（analysis/hooks-final.md #285）。
static BOOL CACCanEnableLocation(id self, SEL _cmd, id displayItem, id data) {
    @try {
        if ([[CACIconFilter shared] shouldSuppressItem:self withData:data]) return NO;
    } @catch (NSException *e) {}
    return gOrigCanEnableLocation ? gOrigCanEnableLocation(self, _cmd, displayItem, data) : YES;
}

/// 后台活动：同一 entry 承载定位/录屏/录音/通话，只有「定位」形态才拦。
/// 判定标准实测：`backgroundActivityEntry.type` = 12/13 → `location.north.circle.fill`。
static BOOL CACCanEnableBackgroundActivity(id self, SEL _cmd, id displayItem, id data) {
    @try {
        id entry = nil;
        @try { entry = [data valueForKey:@"backgroundActivityEntry"]; } @catch (NSException *e) {}
        if (entry) {
            NSInteger type = [[entry valueForKey:@"type"] integerValue];
            if ((type == kCACBATypeLocationA || type == kCACBATypeLocationB) &&
                [[CACIconFilter shared] shouldSuppressEntryKey:@"backgroundActivityEntry"]) {
                return NO;
            }
        }
    } @catch (NSException *e) {}
    return gOrigCanEnableBackAct ? gOrigCanEnableBackAct(self, _cmd, displayItem, data) : YES;
}

+ (NSInteger)installItemHooks {
    if (gItemHooksInstalled) return gHookedCount;
    gItemHooksInstalled = 1;
    NSInteger n = 0;

    // ★ v0.9.17：基类也要装。
    //   实测（模拟器 iOS 16.4）：每个 indicator item 都实现 `indicatorEntryKey`
    //   （alarmEntry / vpnEntry / rotationLockEntry / quietModeEntry / bluetoothEntry…），
    //   而 `canEnableDisplayItem:fromData:` 的**通用实现挂在基类 `_UIStatusBarItem`** 上，
    //   子类里只有 location 覆盖了它。所以在基类上包一层，就能一次性精确管住
    //   闹钟 / 方向锁 / VPN / 专注 / 蓝牙 / 飞机 …，而不是挨个去猜类名。
    //   依然是「保存原 IMP 直接调用」而不是 exchange —— 基类实现被换掉等于全部 item 遭殃。
    Class base = objc_getClass("_UIStatusBarItem");
    if (base) { CACHookCanEnableOn(base, (IMP)CACCanEnableBase, (IMP *)&gOrigCanEnableBase); n++; }

    Class loc = objc_getClass("_UIStatusBarIndicatorLocationItem");
    if (loc) { CACHookCanEnableOn(loc, (IMP)CACCanEnableLocation, (IMP *)&gOrigCanEnableLocation); n++; }

    Class ba = objc_getClass("_UIStatusBarBackgroundActivityItem");
    if (ba) { CACHookCanEnableOn(ba, (IMP)CACCanEnableBackgroundActivity, (IMP *)&gOrigCanEnableBackAct); n++; }

    gHookedCount = n;
    return n;
}

/// ★ v0.9.76：诊断用 —— 实际装上了几个钩子类。
+ (NSInteger)installedHookCount { return gHookedCount; }

/// 某个关键字当前是不是「要隐藏」（给后台活动钩子判断「定位」用）
- (BOOL)shouldHideKeyword:(NSString *)kw {
    if (![kw isKindOfClass:[NSString class]] || kw.length == 0) return NO;
    return [_iconKeywords containsObject:kw];
}

/// 某个 `_UIStatusBarData` entry 对应的图标该不该藏（给 item 级钩子用）。
/// 这是**最精确**的一路：不走 identifier / 类名关键字，直接按 entry 名对号入座。
- (BOOL)shouldSuppressEntryKey:(NSString *)entryKey {
    if (![entryKey isKindOfClass:[NSString class]] || entryKey.length == 0) return NO;
    if (_hideIdents.count == 0) return NO;

    // 后台活动很特殊：同一个 entry 承载定位/录屏/录音/通话，只有在系统把它
    // 当成「定位」用时（type 12/13，实测 `location.north.circle.fill`）才归我们管。
    if ([entryKey isEqualToString:@"backgroundActivityEntry"]) {
        return [_hideIdents containsObject:@"location"];
    }

    NSInteger idx = CACIconIndexForEntryKey(entryKey);
    if (idx < 0) return NO;                     // 不在我们的表里 → 放行，绝不误伤
    const CACIconDef *d = &CACIconDefs()[(size_t)idx];
    NSString *ident = d->ident ? [NSString stringWithUTF8String:d->ident] : nil;
    if (!ident) return NO;

    if ([_hideIdents containsObject:ident]) return YES;
    // bluetoothEntry 同时挂着「蓝牙」和「耳机」两条定义，任一要求藏就藏
    if ([entryKey isEqualToString:@"bluetoothEntry"] && [_hideIdents containsObject:@"headphone"]) return YES;
    return NO;
}

/// item 对象是否该被隐藏。
/// 顺序：① 精确路（item 自己报的 `indicatorEntryKey`）→ ② 关键字兜底（identifier 为主）。
#pragma mark - ★ v0.9.75：系统本帧「自己要画」的条目

/// 记一条「系统这一刻要不要画这个 entry」。
/// on == NO 时**删除**旧记录 —— 用户刚关掉闹钟 / 蓝牙时，旧的「开」必须立刻失效，
/// 否则图标会多挂一段（这正是「全部关了却还显示」的观感）。
- (void)cacNoteLiveEntry:(NSString *)key on:(BOOL)on {
    if (![key isKindOfClass:[NSString class]] || key.length == 0) return;
    if (!_liveEntries) _liveEntries = [NSMutableDictionary dictionary];
    if (on) _liveEntries[key] = @(CFAbsoluteTimeGetCurrent());
    else     [_liveEntries removeObjectForKey:key];
}

/// 最近 60 秒内「系统自己要画」的 entry 集合；nil = 一点信息都没有（不能用它下结论）。
/// 60 秒是刻意留宽的：系统只在状态栏数据变化时才问 item，
/// 桌面静置几分钟不刷新很正常 —— 过期就退回 entry / 视图树，而不是当成「都不在用」。
- (NSSet<NSString *> *)liveSystemEntries {
    if (_liveEntries.count == 0) return nil;
    double now = CFAbsoluteTimeGetCurrent();
    NSMutableSet<NSString *> *out = [NSMutableSet set];
    NSMutableArray<NSString *> *stale = [NSMutableArray array];
    for (NSString *k in _liveEntries) {
        double t = [_liveEntries[k] doubleValue];
        if (now - t <= 60.0) [out addObject:k];
        else [stale addObject:k];
    }
    for (NSString *k in stale) [_liveEntries removeObjectForKey:k];
    return out.count ? out : nil;
}

- (BOOL)shouldSuppressItem:(id)item withData:(id)data {
    if (!item) return NO;

    // ★ v0.9.75：**先记「系统自己要画什么」，再决定要不要藏**。
    //   顺序不能反 —— 藏完之后视图树里就看不到它了，判定会永远少一条。
    //   这里只记 `indicatorEntryKey` + 该 entry 在当前 data 下的 enabled，
    //   不依赖我们的偏好，所以是纯粹的「系统状态」。
    @try {
        if (data) {
            NSString *ek = nil;
            if ([item respondsToSelector:NSSelectorFromString(@"indicatorEntryKey")]) {
                ek = [item valueForKey:@"indicatorEntryKey"];
            }
            if ([ek isKindOfClass:[NSString class]] && [(NSString *)ek length] > 0) {
                BOOL on = NO;
                @try {
                    id e = [data valueForKey:ek];
                    id v = [e valueForKey:@"enabled"];
                    if ([v respondsToSelector:@selector(boolValue)]) on = [v boolValue];
                } @catch (NSException *e) {}
                [self cacNoteLiveEntry:ek on:on];
            }
        }
    } @catch (NSException *e) {}

    if (_hideIdents.count == 0 && _iconKeywords.count == 0) return NO;

    // ① 精确路
    @try {
        NSString *ek = nil;
        if ([item respondsToSelector:NSSelectorFromString(@"indicatorEntryKey")]) {
            ek = [item valueForKey:@"indicatorEntryKey"];
        }
        if ([ek isKindOfClass:[NSString class]] && [(NSString *)ek length] > 0) {
            if ([self shouldSuppressEntryKey:ek]) return YES;
        }
    } @catch (NSException *e) {}

    // ② 关键字兜底。
    //   ★ 只用 identifier，**不再拼类名**：类名会带来假命中
    //   （`_UIStatusBarLockItem` 含 "lock"，会被「方向锁」的关键字误伤）。
    if (_iconKeywords.count == 0) return NO;
    NSString *ident = CACIconIdentifierOfObject(item);
    if (![ident isKindOfClass:[NSString class]] || ident.length == 0) return NO;
    NSString *hay = [ident lowercaseString];
    for (NSString *kw in _iconKeywords) {
        if ([hay containsString:kw]) return YES;
    }
    return NO;
}

#pragma mark - 恢复

// 只把「原机时间」放回来（锁屏不画时间 / 用户关掉隐藏时用）
- (void)cacRestoreTimeViews {
    @try {
        for (UIView *v in _timeViews.allObjects) {
            @try {
                v.hidden = NO;
                v.alpha  = 1.0;
            } @catch (NSException *e) {}
            [_hiddenViews removeObject:v];
        }
    } @catch (NSException *e) {}
    [_timeViews removeAllObjects];
}

- (void)restore {
    @try {
        for (UIView *v in _hiddenViews.allObjects) {
            @try {
                v.hidden = NO;
                v.alpha  = 1.0;
            } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}
    [_hiddenViews removeAllObjects];
    [_timeViews removeAllObjects];
}

#pragma mark - 诊断

- (NSString *)dumpTreeOfStatusBar:(UIView *)statusBar {
    if (!statusBar) return @"(statusBar == nil)\n";
    NSMutableString *out = [NSMutableString string];
    @try {
        [out appendFormat:@"CAC status bar tree\n"];
        [out appendFormat:@"statusBar class = %@\n", NSStringFromClass([statusBar class])];
        [out appendFormat:@"bounds = %@\n", NSStringFromCGRect(statusBar.bounds)];
        [out appendFormat:@"window = %@\n\n", statusBar.window ? NSStringFromClass([statusBar.window class]) : @"(nil)"];
        // ★ 图标条状态（排查「某个图标该出现却没出现 / 该藏却没藏」时看这几行）
        //   ★ v0.9.76：标明这是**全局并集**（多宿主），别再拿它跟单个视图对不上就怀疑自己。
        [out appendFormat:@"[icon] 全局·已画（所有宿主并集）= %@\n",
         [[[_drawnIdents allObjects] sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@","] ?: @"(空)"];
        [out appendFormat:@"[icon] 全局·要求隐藏 = %@\n",
         [[[_hideIdents allObjects] sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@","] ?: @"(空)"];
        [out appendFormat:@"[icon] item 钩子 = %ld 个类（0 = 钩子没装上）\n",
         (long)[CACIconFilter installedHookCount]];
        [out appendFormat:@"[icon] 系统问过的 entry = %@\n\n", [self liveEntriesDiag]];
        [self cacDumpView:statusBar depth:0 into:out];
    } @catch (NSException *e) {
        [out appendFormat:@"dump 异常: %@\n", e.reason];
    }
    return out;
}

- (void)cacDumpView:(UIView *)view depth:(NSInteger)depth into:(NSMutableString *)out {
    if (depth > 8 || out.length > 60000) return;
    @try {
        for (UIView *v in view.subviews) {
            NSMutableString *pad = [NSMutableString string];
            for (NSInteger i = 0; i < depth; i++) [pad appendString:@"  "];

            NSString *cn = NSStringFromClass([v class]);
            NSString *extra = @"";
            id ident = [self cacIdentifierOf:v];
            if ([ident isKindOfClass:[NSString class]]) extra = [extra stringByAppendingFormat:@" ident=%@", ident];
            NSString *txt = nil;
            @try { txt = [v valueForKey:@"text"]; } @catch (NSException *e) {}
            if ([txt isKindOfClass:[NSString class]] && [(NSString *)txt length] > 0) {
                extra = [extra stringByAppendingFormat:@" text=\"%@\"", txt];
            }
            BOOL isTime = [self cacIsTimeView:v];

            // ★ v0.9.76：把 alpha 也打出来。
            //   我们藏系统原件走的是 `alpha = 0`（不是 hidden），旧 dump 只标 HIDDEN，
            //   于是「已经藏好了」在日志里看起来跟「还显示着」一模一样 —— 白白误导排查。
            NSString *vis = @"";
            if (v.hidden) {
                vis = @" HIDDEN";
            } else if (v.alpha < 0.01) {
                vis = @" ALPHA=0(已藏)";
            } else if (v.alpha < 0.99) {
                vis = [NSString stringWithFormat:@" alpha=%.2f", v.alpha];
            }

            [out appendFormat:@"%@%@  %@%@%@\n",
             pad, cn, NSStringFromCGRect(v.frame), vis,
             isTime ? @"  <== 识别为时间" : @""];
            if (extra.length > 0) [out appendFormat:@"%@   (%@)\n", pad, extra];

            [self cacDumpView:v depth:depth + 1 into:out];
        }
    } @catch (NSException *e) {}
}

@end
