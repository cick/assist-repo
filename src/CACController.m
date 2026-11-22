//
//  CACController.m
//  CallAssistStatusBar v2
//

#import "CACController.h"
#import "CACPrefs.h"
#import "CACOverlayView.h"
#import "CACIconFilter.h"
#import "CACIconThemeView.h"
#import "CACFloatSpeed.h"
#import "CACWeather.h"
#import "CACFloatTime.h"   // ★ v0.9.36：悬浮时间窗模式
#import "CACTimeHook.h"
#import "CACShared.h"
#import <UIKit/UIKit.h>
#import <math.h>
#include <unistd.h>
#include <stdlib.h>

// 诊断文件（宿主清单默认就写；视图树只在「显示调试边框」打开时才写）
static NSString *const kCACTreePathFmt   = @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.tree-%@.txt";
static NSString *const kCACHostPathFmt   = @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.hosts-%@.txt";

// 一个进程里最多挂几个宿主。真机上（桌面 + 每个 App 场景 + 文件夹/Spotlight 层级）
// 一般 1~4 个；设上限只是防止某些进程里状态栏实例异常多时每帧刷开销失控。
static const NSUInteger kCACMaxHosts = 4;

// UIStatusBarManager 是 iOS 13+ 公开类（由 UIKit 头文件提供）。
// 它的 statusBar 属性是私有的，这里不额外声明，直接用 KVC 取。

// ───────────────────────────────────────────────────────────────────────────
//  宿主槽位：一个「状态栏宿主视图」↔「挂在它上面的两套视图」
//
//  ★ v0.9.23 引入，用来根治「主桌面有图标、点开别的层级 / App 就没有了」。
//
//  真机事实：SpringBoard / App 进程里**同时存在多个**状态栏视图实例
//  （桌面一个、每个 App 场景一个、文件夹 / Spotlight 这类层级还各有一个），
//  而「此刻被显示的到底是哪一个」**无法从代码里可靠推断**：
//    · windowLevel 可能完全相同（都是 UIWindowLevelStatusBar）；
//    · activationState 可能都是 ForegroundActive；
//    · 窗口甚至都没 hidden —— 只是被上层窗口盖住而已。
//  v0.9.22 的实现正是想「挑一个最靠前的」，于是用户当下看到的那块状态栏
//  很可能不是被挑中的那个 → 图标只出现在某一个层级上。
//
//  现在的做法是**不做选择**：进程里找到几个宿主就挂几个，
//  谁被显示交给系统决定 —— 没被显示的那些宿主上多挂一套视图没有任何副作用
//  （视图跟着宿主一起不可见），而被显示的那个一定挂着我们的图标条。
// ───────────────────────────────────────────────────────────────────────────
@interface CACHostSlot : NSObject
@property (nonatomic, weak)   UIView *host;        // 宿主状态栏（弱引用：宿主可能被系统销毁）
@property (nonatomic, strong) CACIconThemeView *iconView;
@property (nonatomic, strong) CACOverlayView   *overlay;
@end

@implementation CACHostSlot
@end

@implementation CACController {
    NSMutableArray<CACHostSlot *> *_slots;
    CACOverlayView   *_overlay;      // = 首选槽位的叠加层（网速 / 电池）
    CACIconThemeView *_iconThemeView;// = 首选槽位的图标条
    __weak CACIconThemeView *_lastDrawIconView;  // ★ v0.9.76：本帧真正绘制的那套（诊断用）
    NSTimer        *_timer;
    __weak UIView  *_statusBar;      // 首选宿主：数据读取 / 内缩测量 / 原图标让位都跟着它
    UIView         *_shimStrip;      // App 兜底宿主：本进程一个状态栏都没有时用自家窗口顶部条
    BOOL            _running;
    BOOL            _attaching;
    NSTimeInterval  _interval;
    NSTimeInterval  _lastDump;
    NSTimeInterval  _lastHostDump;
    NSString       *_lastHostNote;   // 宿主清单去重（内容没变不重复写）
    // ★ v0.9.30：跨进程归属判定的结果（给宿主诊断行用，见 CACShared.h）
    BOOL            _crossIsSB;      // 本进程是 SpringBoard？
    BOOL            _crossYield;     // 本进程这一拍是否「让位给 SpringBoard」
    // ★ v0.9.75：「图标条显示在最顶层」用的透明窗口（默认 nil = 跟时间同层）
    UIWindow       *_topWindow;
}

+ (instancetype)shared {
    static CACController *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _interval = 1.0;
        _running  = NO;
        _lastDump = 0;
        _slots    = [NSMutableArray array];

    }
    return self;
}

#pragma mark - 启停

- (void)startIfEnabled {
    @try {
        // ★ v0.9.89：第二道保险（第一道在 Tweak.x 的 %ctor）。
        //   「偏好变了」是 Darwin 通知，任何被注入的进程都可能收到 ——
        //   而 handlePrefsChanged → start 这条路上以前没有任何宿主判定。
        //   真机崩溃（FinHealthXPCServices，XPC 服务）就是从这条路进到
        //   cacScheduleTimer 的。没有界面的进程一律不启动。
        if (!CACSharedIsAppHostProcess()) return;
        if (![CACPrefs boolForKey:@"Enabled" def:NO]) {
            [self stop];
            return;
        }
        [self start];
    } @catch (NSException *e) {}
}

- (void)handlePrefsChanged {
    @try {
        [[CACIconFilter shared] reloadFromPrefs];

        [[CACFloatSpeed shared] reloadFromPrefs];
        [[CACWeather shared] reloadFromPrefs];
        [[CACFloatTime shared] reloadFromPrefs];   // ★ v0.9.36

        // ★ 时间接管模块重读偏好（时间格式/颜色/锁屏开关改了要立刻生效）
        [CACTimeHook reloadFromPrefs];

        if ([CACPrefs boolForKey:@"Enabled" def:NO]) {
            if (_running) {
                // ★ v0.9.23：多宿主 → 每个槽位都要重读（以前只重读「那一个」）
                for (CACHostSlot *s in _slots) {
                    [s.overlay reloadFromPrefs];
                    [s.iconView reloadFromPrefs];
                }
                [self cacScheduleTimer];
            } else {
                [self start];
            }
        } else {
            [self stop];
        }
    } @catch (NSException *e) {}
}

- (void)start {
    @try {
        // ★ v0.9.89：兜住 handlePrefsChanged 那条路（它直接调 start，不经过 startIfEnabled）
        if (!CACSharedIsAppHostProcess()) { _running = NO; return; }
        if (!_slots) _slots = [NSMutableArray array];
        _running = YES;
        [[CACIconFilter shared] reloadFromPrefs];
        [[CACFloatSpeed shared] reloadFromPrefs];
        [[CACWeather shared] reloadFromPrefs];
        [[CACFloatTime shared] reloadFromPrefs];   // ★ v0.9.36
        [self cacScheduleTimer];
        [self cacTick];               // 立即尝试一次
    } @catch (NSException *e) {
        _running = NO;
    }
}

- (void)stop {
    @try {
        _running = NO;
        [self cacStopTimer];
        [[CACIconFilter shared] restore];
        [[CACFloatSpeed shared] teardown];
        [[CACWeather shared] teardown];
        [[CACFloatTime shared] teardown];   // ★ v0.9.36

        // ★ v0.9.23：所有宿主槽位一起摘（以前只有「那一个」）
        for (CACHostSlot *s in _slots) {
            s.iconView.hidden = YES;
            if (s.iconView.superview) [s.iconView removeFromSuperview];
            s.overlay.hidden = YES;
            if (s.overlay.superview) [s.overlay removeFromSuperview];
        }
        [_slots removeAllObjects];
        if (_shimStrip) { [_shimStrip removeFromSuperview]; _shimStrip = nil; }
        if (_topWindow) { _topWindow.hidden = YES; _topWindow = nil; }   // ★ v0.9.75
        _overlay = nil;
        _iconThemeView = nil;
        _statusBar = nil;

        // ★ 把系统时间还回去：总开关关掉后不能留着一块不再刷新的旧画布
        [CACTimeHook restoreAll];
    } @catch (NSException *e) {}
}


#pragma mark - 定时器

- (void)cacScheduleTimer {
    CGFloat iv = [CACPrefs floatForKey:@"RefreshInterval" def:1.0];
    if (iv < 0.5) iv = 0.5;
    if (iv > 10.0) iv = 10.0;
    _interval = iv;

    if (_timer && fabs(_timer.timeInterval - _interval) < 0.05) return;   // 间隔没变就不重建
    [self cacStopTimer];

    _timer = [NSTimer timerWithTimeInterval:_interval
                                     target:self
                                   selector:@selector(cacTick)
                                   userInfo:nil
                                    repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)cacStopTimer {
    [_timer invalidate];
    _timer = nil;
}

- (void)cacTick {
    if (!_running) { [self cacStopTimer]; return; }
    @try {
        [self cacAttachIfNeeded];
        if (_slots.count == 0) return;

        // ★ v0.9.23：**逐个宿主都刷**。多宿主同挂之后，
        //   每一套视图各自读自己宿主的 `data` / 内缩 / 刘海，
        //   而不能只刷「首选」那一个（那就退回老毛病了）。
        //
        // ★ v0.9.25 分成**两个阶段**（本轮「锁屏出现 2 组图标」的根治点）：
        //
        //   阶段 1：所有宿主各画各的。这期间 CACIconFilter 只把「本帧画了哪些」
        //           **累加成并集**（beginFrame/commitFrame），不做任何 restore。
        //   阶段 2：并集算完之后，再让系统原件统一让位。
        //
        //   老写法是「画一个宿主 → 立刻让它让位」，于是后一个宿主（经常是没有 data、
        //   一个图标都画不出来的那个）会把隐藏集合改小、并触发 restore，把前一个
        //   宿主（往往正是屏幕上被显示的那个）刚藏好的系统原件全放回来 ——
        //   用户看到的就是「我们的图标 + 系统原件」两组图标同时在。
        // ★ v0.9.28：**图标条只在「首选宿主」上画**，其余宿主一律收起。
        //
        //   为什么必须收（真机截图给出的根因，连着两轮反馈都指向它）：
        //     多宿主同挂（v0.9.23）的本意是「哪个层级都别漏」，但实现是
        //     **每个宿主各建一套 CACIconThemeView，各读各的 data、各画一行**。
        //     同一个进程里于是出现**两行图标** —— 用户看到的是
        //     「电池 / 温度图标重复在中间显示」「开启避让刘海就出现俩排图标」。
        //     更隐蔽的是两行的**图标集可以不同**（一个宿主 data 可读、另一个读不到），
        //     于是两套图标互相叠在一起；而「跟随系统自动显隐」看起来永远不生效 ——
        //     因为总有一行把所有图标都画出来。
        //   取舍：宁可只画一行，也不要两行。
        //     选错宿主的代价（v0.9.22 的老问题）已由下面这道筛选压住：
        //     必须在窗口里、视图链没被 hidden/alpha 抹掉，再按可见度评分取最高；
        //     而且**每一拍都会重选**，宿主一变（解锁 / 进 App / 场景切换）下个 tick 就跟上。
        CACHostSlot *drawSlot = nil;
        NSInteger bestScore = -999999;
        for (CACHostSlot *s in _slots) {
            if (!s.host.window) continue;                       // 没上窗口 = 绝不可能在屏上
            if (![self cacVisibleInHierarchy:s.host]) continue;  // 自己/祖先被 hidden 或 alpha 抹掉
            NSInteger sc = [self cacVisibilityScore:s.host];
            if (!drawSlot || sc > bestScore) { drawSlot = s; bestScore = sc; }
        }
        if (!drawSlot) {                                         // 一个「在屏上」的都没有 → 退回首选
            for (CACHostSlot *s in _slots) { if (s.host == _statusBar) { drawSlot = s; break; } }
        }
        if (!drawSlot) drawSlot = _slots.firstObject;

        // ★ v0.9.30：**跨进程归属** —— 本轮「图标重叠 / 两排」的根治点（见 CACShared.h）
        //
        //   上面那套「多宿主只留一个作者」是**进程内**的，对跨进程完全无效：
        //   App 前台时，SpringBoard 那份状态栏窗口压在 App 窗口之上，
        //   两边各画一条（SpringBoard 那份能问蓝牙栈 → 多一个耳机电量数值 → 整行更宽），
        //   两行都居中 → 屏幕上就是「同一组图标错开叠在一起」。
        //   两个进程谁也不知道对方画了什么（不同进程，看不见视图），所以只能读认领文件。
        //
        //   规则：SpringBoard 认领（下面），App 让位；认领过期 App 自己接手。
        //   读不到 / 写不了都按「没人认领」→ 退回老行为（宁可重复，也绝不让图标消失）。
        _crossIsSB  = CACSharedProcessIsSpringBoard();
        _crossYield = NO;
        if (!_crossIsSB) {
            double ttl = _interval * 2.5;                 // 默认 1s 一拍 → 2.5s
            if (ttl < 2.5) ttl = 2.5;
            _crossYield = CACSharedClaimFresh(ttl);
        }

        [[CACIconFilter shared] beginFrame];
        @try {
            for (CACHostSlot *s in _slots) {
                // ★ v0.9.73：叠加层（时间 / 电量 / 温度 / 网速）**只在「真正显示的那个宿主」上画**。
                //
                //   用户反馈：「打开跟随系统状态自动显隐后顶部的图标会出现 2 次」。
                //   图标条早就只让 drawSlot 画了（v0.9.28），但叠加层是**每个宿主都 tick** ——
                //   同一个进程里有几块状态栏宿主，就有几份时间 / 电量 / 温度文本叠在一起
                //   （两块的 frame 差几 pt，看起来就是「同一个图标出现了两次」）；
                //   App 里更明显：App 让位给 SpringBoard 之后，App 这份 overlay 还在画，
                //   于是 SpringBoard 一份 + App 一份。
                //   现在：tick 照常（保持数据新鲜），但非绘制宿主立刻收起。
                [s.overlay tick];
                if (_crossYield || s != drawSlot) s.overlay.hidden = YES;
                if (_crossYield) {
                    // 让位给 SpringBoard：**不显示**我们这一行（那份在更上层，一定看得见）。
                    //
                    // ★★ 但仍然必须走一遍正常绘制流程 —— 关键不是"画"，而是让
                    //    `updateWithStatusBar:` 内部把「本该由我占位的 ident」记进**本帧并集**
                    //    （`[[CACIconFilter shared] setDrawnIdents:]`）。
                    //    若这里只写 `hidden = YES`，本帧并集就是**空集合** →
                    //    `commitFrame` 会认为「集合变了」→ `cacRebuildHideSets` → **`restore`**，
                    //    把本进程这条状态栏上的系统原闹钟 / 蓝牙 / 耳机统统放回来；而本进程
                    //    的状态栏是透在 SpringBoard 那份下面的 → 用户看到的是
                    //    「SpringBoard 画的我们的图标」+「还回来的系统同款图标」＝**依旧重叠**。
                    //    （v0.9.25 那套「整帧并集」就是为了防这个，让位时不能把它绕过去。）
                    //    记完立刻藏掉：藏的是**整个图标视图**，一个像素都不会显示出来。
                    [s.iconView updateWithStatusBar:s.host];
                    s.iconView.hidden = YES;
                } else if (s == drawSlot) {
                    [s.iconView updateWithStatusBar:s.host];
                    _lastDrawIconView = s.iconView;      // ★ v0.9.76：记下「谁在画」，供诊断落盘
                } else {
                    // 非首选宿主：**收起**图标条。注意不能调 updateWithStatusBar: ——
                    // 它开头会把 self.hidden 置回 NO。系统的原图标仍由下面的
                    // applyToStatusBar: 照常让位（隐藏集合是全局的），
                    // 所以不会出现「系统的 + 我们的」两套叠着。
                    s.iconView.hidden = YES;
                }
            }
        } @finally {
            // 用 @finally 兜住：中途抛异常也不会把「一帧」的开合状态漏掉
            [[CACIconFilter shared] commitFrame];
        }

        for (CACHostSlot *s in _slots) {
            [[CACIconFilter shared] applyToStatusBar:s.host hideSystemTime:NO];
        }

        // ★ v0.9.73：**兜底横扫** —— 上面只处理我们「找到并认领」的那几个宿主。
        //   真机上存在这种情况：真正在屏上的那块状态栏不是我们认领的宿主
        //   （系统重建过、或挂在别的窗口里），于是我们画了图标、系统原件却没让位
        //   → 用户看到「同一个图标出现两次」。这一遍把所有「状态栏类窗口」再扫一次，
        //   只认「标识符 / 类名命中我们画过的那些关键字」的视图，不会误伤普通 App 视图。
        @try {
            // 不用 UIApplication.windows（iOS15 起废弃，Theos 默认 -Werror 会直接编译失败）：
            // 从每一个 UIWindowScene 上取，等价集合。
            NSMutableArray<UIWindow *> *allW = [NSMutableArray array];
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if ([sc isKindOfClass:[UIWindowScene class]]) {
                    [allW addObjectsFromArray:((UIWindowScene *)sc).windows];
                }
            }
            for (UIWindow *w in allW) {
                if (![w isKindOfClass:[UIWindow class]]) continue;
                BOOL looksLikeStatusBar = (w.windowLevel >= UIWindowLevelStatusBar - 0.5) ||
                                          [NSStringFromClass([w class]) containsString:@"StatusBar"];
                if (!looksLikeStatusBar) continue;
                [[CACIconFilter shared] applyToStatusBar:w hideSystemTime:NO];
            }
        } @catch (NSException *e) {}

        // ★ v0.9.30：SpringBoard 认领这一拍（写一个 Unix 秒进认领文件，见 CACShared.h）。
        //   条件：本进程确实有一块「在窗口上、且没被 hidden/alpha 抹掉」的状态栏宿主 ——
        //   这种宿主必然在 UIWindowLevelStatusBar 层级、必然压在 App 窗口之上，
        //   所以只要它可见，App 让位之后用户一定还看得见我们这一行。
        //   注意：**与「这一拍画了几个图标」无关** —— 锁屏隐藏 / 控制中心隐藏这些
        //   让整条收起的开关，App 那边同样该跟着收起（两边读的是同一份偏好）。
        if (_crossIsSB) {
            BOOL visHost = NO;
            for (CACHostSlot *s in _slots) {
                if (s.host.window && [self cacVisibleInHierarchy:s.host]) { visHost = YES; break; }
            }
            if (visHost) CACSharedPostClaim();
        }

        // 悬浮窗网速（原版「悬浮窗网速设置」那一组）
        [[CACFloatSpeed shared] update];

        // 悬浮天气模块（仿原版天气模块，九宫格定位）
        [[CACWeather shared] update];

        // ★ v0.9.36：悬浮时间窗（开启「悬浮时间窗模式」时生效）
        [[CACFloatTime shared] update];

        [self cacMaybeDumpTree];
    } @catch (NSException *e) {}
}

#pragma mark - 挂载

/// ★ v0.9.23 重写：**多宿主** —— 本进程里找到几个状态栏就挂几套视图。
///
/// 历史（两轮用户反馈的根因都在这里）：
///   · v0.9.21：`_statusBar` 一旦选出来就永久复用（`window != nil` 就当还活着），
///     被 App / 设置窗口盖住的、或解锁时被系统重建的状态栏 `window` 依然非 nil →
///     叠加层一直粘在一个已经看不见的宿主上。
///   · v0.9.22：改成每拍「挑一个最靠前的」——但真机上多个状态栏实例的
///     windowLevel / activationState / hidden 可能**完全一样**，
///     挑出来的未必是正在显示的那个 → 用户看到的是
///     「主桌面有图标，点开别的层级 / App 就没有了」。
///   · v0.9.23（本版）：不再挑。全部挂上，让系统决定谁可见；
///     只有「首选宿主」这一个概念还留着，用于读数据 / 量内缩 / 写诊断。
- (void)cacAttachIfNeeded {
    if (_attaching) return;
    _attaching = YES;

    @try {
        if (!_slots) _slots = [NSMutableArray array];

        NSArray<UIView *> *hosts = [self cacStatusBarHosts];

        // 一个「还挂在窗口上」的宿主都没有 → 本进程没有状态栏视图（App 的状态栏
        // 由别处画的情况），改用自家窗口顶部那条兜底宿主。
        BOOL anyOnWindow = NO;
        for (UIView *h in hosts) { if (h.window) { anyOnWindow = YES; break; } }
        if (!anyOnWindow) {
            UIView *shim = [self cacShimHost];
            if (shim) hosts = @[shim];
        } else if (_shimStrip) {
            _shimStrip.hidden = YES;      // 有真宿主了，兜底条让位（不 remove，省得反复建）
        }

        [self cacSyncSlots:hosts];
    } @catch (NSException *e) {
        _statusBar = nil;
    }
    _attaching = NO;
}

/// 把槽位同步到「本次找到的宿主」：缺的补建、多的拆掉，然后逐个挂上去。
/// 幂等：宿主没变时只做一次「已经在上面了」的检查，不会每拍 remove/add 抖动。
- (void)cacSyncSlots:(NSArray<UIView *> *)hosts {
    NSMutableArray<CACHostSlot *> *keep = [NSMutableArray arrayWithCapacity:hosts.count];

    for (UIView *h in hosts) {
        CACHostSlot *slot = nil;
        for (CACHostSlot *s in _slots) { if (s.host == h) { slot = s; break; } }

        if (!slot) {
            slot = [CACHostSlot new];
            slot.host     = h;
            slot.iconView = [[CACIconThemeView alloc] initWithFrame:CGRectZero];
            slot.overlay  = [[CACOverlayView alloc] initWithFrame:CGRectZero];
            [slot.iconView reloadFromPrefs];
            [slot.overlay reloadFromPrefs];
        }
        [keep addObject:slot];

        // 先挂图标、后挂时间叠加层 —— 时间（overlay）自然压在图标之上，
        // 满足「平级、不盖时间」。两者都不再强制置顶（见 cacAttach）。
        [self cacAttach:slot.iconView to:h];
        [self cacAttach:slot.overlay  to:h];
    }

    // 这一拍没再出现的宿主 → 把它的两套视图摘掉（宿主本身可能已被系统销毁）
    for (CACHostSlot *s in _slots) {
        if ([keep containsObject:s]) continue;
        s.iconView.hidden = YES;
        if (s.iconView.superview) [s.iconView removeFromSuperview];
        s.overlay.hidden = YES;
        if (s.overlay.superview) [s.overlay removeFromSuperview];
    }
    _slots = keep;

    // 首选宿主 = 可见度最高的那个。只影响「读数据 / 量内缩 / 写诊断」，
    // **不影响挂载**（所有宿主都同样挂上了）。
    UIView *primary = nil;
    NSInteger best = -1;
    for (UIView *h in hosts) {
        NSInteger sc = [self cacVisibilityScore:h];
        if (sc > best) { best = sc; primary = h; }
    }
    if (!primary) primary = hosts.firstObject;
    _statusBar = primary;

    CACHostSlot *ps = nil;
    for (CACHostSlot *s in _slots) { if (s.host == primary) { ps = s; break; } }
    if (!ps) ps = _slots.firstObject;
    _overlay       = ps.overlay;
    _iconThemeView = ps.iconView;

    [self cacLogHostsIfChanged:hosts primary:primary];
}

- (void)cacAttach:(UIView *)ov to:(UIView *)sb {
    if (!ov || !sb) return;
    if (ov.superview != sb) {
        [ov removeFromSuperview];
        [sb addSubview:ov];
    }
    // ★ v0.9.24：不再 bringSubviewToFront。图标要「和时间同一层级、不始终置顶」，
    //   让它作为状态栏的普通子视图平级显示即可；谁在上由 addSubview 的先后顺序决定
    //   （调用方先挂 iconView、后挂 overlay，时间就自然压在图标之上）。强行置顶会让
    //   图标盖住时间、且浮在所有状态栏内容最上层。
    if (!CGRectEqualToRect(ov.frame, sb.bounds)) ov.frame = sb.bounds;
    ov.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    ov.hidden = NO;
}

#pragma mark - 宿主发现

/// 本进程里所有「状态栏宿主」，按可见度从高到低排序。
///
/// 采集口径：**宁多勿少** —— 多挂一套没有任何副作用（视图跟着宿主一起不可见），
/// 漏挂就是「这个层级里没图标」。所以这里**不按 hidden / windowLevel /
/// activationState 过滤候选**：这些判据在真机上都不足以判断「它是不是此刻被显示的那个」
/// （正是 v0.9.22 挑错宿主的根因），所以全部收进来，谁可见交给系统。
- (NSArray<UIView *> *)cacStatusBarHosts {
    // ★ v0.9.75：用户勾了「显示在最顶层」→ 不再挂状态栏，改用自家透明窗口当宿主。
    //   默认（关）完全走老路径 —— 和时间同层，观感不变。
    if ([CACPrefs boolForKey:@"iconTopMost" def:NO]) {
        UIView *top = [self cacTopMostHost];
        if (top) return @[ top ];
    }

    NSMutableArray<UIView *> *out = [NSMutableArray array];
    NSMutableSet<NSValue *> *seen = [NSMutableSet set];

    @try {
        UIApplication *app = [UIApplication sharedApplication];

        // ① UIWindowScene.statusBarManager 的私有 statusBar（最权威）
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            @try {
                id mgr = [(UIWindowScene *)scene statusBarManager];
                id sb  = mgr ? [mgr valueForKey:@"statusBar"] : nil;
                [self cacAddHost:sb into:out seen:seen];
            } @catch (NSException *e) {}
        }

        // ② 窗口树里搜状态栏容器（兜底：个别层级 / App 的 statusBar 属性拿不到）
        NSMutableArray<UIWindow *> *wins = [NSMutableArray array];
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if (w && ![wins containsObject:w]) [wins addObject:w];
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        @try {
            for (UIWindow *w in app.windows) {
                if (w && ![wins containsObject:w]) [wins addObject:w];
            }
        } @catch (NSException *e) {}
#pragma clang diagnostic pop

        for (UIWindow *w in wins) {
            @try { [self cacCollectStatusBars:w depth:0 into:out seen:seen]; } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}

    // 按可见度排序（首选宿主就是第一名）；超过上限砍尾巴 —— 每套视图都要逐帧刷，
    // 不能无限挂（某些进程里状态栏实例可能异常多）。
    [out sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        NSInteger sa = [self cacVisibilityScore:a];
        NSInteger sb = [self cacVisibilityScore:b];
        if (sa == sb) return NSOrderedSame;
        return (sa > sb) ? NSOrderedAscending : NSOrderedDescending;
    }];
    if (out.count > kCACMaxHosts) {
        [out removeObjectsInRange:NSMakeRange(kCACMaxHosts, out.count - kCACMaxHosts)];
    }
    return out;
}

- (void)cacAddHost:(id)v into:(NSMutableArray<UIView *> *)out seen:(NSMutableSet<NSValue *> *)seen {
    if (![v isKindOfClass:[UIView class]]) return;
    if ([v isKindOfClass:[CACIconThemeView class]] || [v isKindOfClass:[CACOverlayView class]]) return;
    UIView *view = (UIView *)v;
    NSValue *key = [NSValue valueWithNonretainedObject:view];
    if ([seen containsObject:key]) return;
    [seen addObject:key];
    [out addObject:view];
}

/// ★ v0.9.75：「显示在最顶层」的宿主 —— 一个 `UIWindowLevelStatusBar + 1` 的透明窗口。
///
/// 为什么需要它：默认档和「时间」同层（画在状态栏自己的视图里），这是用户确认过的观感；
/// 但有些界面会把整块状态栏盖住（全屏播放器、自定义 windowLevel 的浮层、
/// 某些沉浸式页面），图标在那时就看不见了。这一档把图标条放进独立窗口，
/// 永远压在最上面。
///
/// 安全约束：
///   · 窗口 `userInteractionEnabled = NO`，根本不吃触摸；
///   · 只放图标条（不碰时间 / 悬浮窗），层级只比状态栏高 1 级，不盖弹窗；
///   · 拿不到 windowScene 就返回 nil → 自动退回默认档（绝不因此不画）。
- (UIView *)cacTopMostHost {
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        UIWindowScene *scene = nil;
        for (UIScene *sc in app.connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            if (sc.activationState == UISceneActivationStateForegroundActive) {
                scene = (UIWindowScene *)sc; break;
            }
        }
        if (!scene) {
            for (UIScene *sc in app.connectedScenes) {
                if ([sc isKindOfClass:[UIWindowScene class]]) { scene = (UIWindowScene *)sc; break; }
            }
        }
        if (!scene) return nil;

        CGFloat W = scene.coordinateSpace.bounds.size.width;
        CGFloat h = 47.0;
        for (UIWindow *w in scene.windows) {
            CGFloat t = w.safeAreaInsets.top;
            if (t > 10.0) { h = t; break; }
        }
        if (W < 10.0) return nil;

        if (!_topWindow) {
            _topWindow = [[UIWindow alloc] initWithWindowScene:scene];
            _topWindow.windowLevel = UIWindowLevelStatusBar + 1.0;
            _topWindow.backgroundColor = [UIColor clearColor];
            _topWindow.userInteractionEnabled = NO;
            _topWindow.hidden = NO;
            UIViewController *vc = [UIViewController new];
            vc.view.backgroundColor = [UIColor clearColor];
            vc.view.userInteractionEnabled = NO;
            _topWindow.rootViewController = vc;
        }
        _topWindow.frame = CGRectMake(0, 0, W, h);
        _topWindow.hidden = NO;
        UIView *host = _topWindow.rootViewController.view;
        host.frame = CGRectMake(0, 0, W, h);
        return host;
    } @catch (NSException *e) {}
    return nil;
}

/// 在视图树里找状态栏容器。**命中即止**（不再往下钻），
/// 否则会把 `_UIStatusBarStringView` 这类子件也当成宿主。
- (void)cacCollectStatusBars:(UIView *)v depth:(NSInteger)depth
                        into:(NSMutableArray<UIView *> *)out seen:(NSMutableSet<NSValue *> *)seen {
    if (!v || depth > 12) return;
    if ([self cacIsStatusBarLike:v]) { [self cacAddHost:v into:out seen:seen]; return; }
    for (UIView *sub in v.subviews) {
        [self cacCollectStatusBars:sub depth:depth + 1 into:out seen:seen];
    }
}

/// 类名判定：`_UIStatusBar` 这一类「状态栏容器」。
/// 尾部的兜底规则特意挡住 `_UIStatusBarStringView` / `_UIStatusBarForegroundView` /
/// `_UIStatusBarItem` 这些**子件**（它们以 View / Item 结尾），
/// 免得把图标条画进状态栏里的某个小控件里。
- (BOOL)cacIsStatusBarLike:(UIView *)v {
    NSString *cls = NSStringFromClass([v class]);
    if (cls.length == 0) return NO;
    if ([cls hasPrefix:@"CAC"]) return NO;                  // 本插件自己的视图
    if ([cls isEqualToString:@"_UIStatusBar"])       return YES;
    if ([cls isEqualToString:@"UIStatusBar"])        return YES;
    if ([cls isEqualToString:@"UIStatusBar_Modern"]) return YES;
    if ([cls isEqualToString:@"_UIStatusBar_Modern"])return YES;
    if ([cls isEqualToString:@"UIStatusBarModern"])  return YES;
    if ([cls containsString:@"StatusBar"] &&
        ([cls hasSuffix:@"Bar"] || [cls hasSuffix:@"Modern"])) return YES;
    return NO;
}

/// 「这个宿主有多可能正在被显示」。只用于挑首选宿主（读数据 / 量内缩 / 写诊断），
/// **不决定挂不挂** —— 所以宁可判错，也不会导致「图标不见了」。
///
/// ★ 与 v0.9.22 的关键差别：多了「视图自身在层级里没被 hidden / alpha 抹掉」这一条
///   （`cacVisibleInHierarchy:`）。上一版只看宿主的**窗口**，而真机上
///   「窗口好好的、状态栏视图自己 hidden」正是挑错宿主的典型情形。
- (NSInteger)cacVisibilityScore:(UIView *)v {
    NSInteger s = 0;
    @try {
        UIWindow *w = v.window;
        if (!w) return -1000;                                  // 还没上窗口：最不可能被显示
        if (w.windowScene && w.windowScene.activationState == UISceneActivationStateForegroundActive) s += 400;
        if (!w.hidden) s += 200;
        if (w.alpha > 0.01) s += 100;
        if (w.windowLevel >= UIWindowLevelNormal) s += 50;
        if (w.isKeyWindow) s += 30;
        if ([self cacVisibleInHierarchy:v]) s += 300;
        if (v.bounds.size.width > 1.0 && v.bounds.size.height > 1.0) s += 10;
    } @catch (NSException *e) {}
    return s;
}

/// v 及其所有祖先都没被 hidden / alpha 抹掉（一直查到窗口）。
- (BOOL)cacVisibleInHierarchy:(UIView *)v {
    @try {
        UIView *cur = v;
        NSInteger guard = 0;
        while (cur && guard++ < 24) {
            if (cur.hidden) return NO;
            if (cur.alpha <= 0.01) return NO;
            if ([cur isKindOfClass:[UIWindow class]]) break;
            cur = cur.superview;
        }
        return YES;
    } @catch (NSException *e) {}
    return NO;
}

#pragma mark - App 兜底宿主（本进程一个状态栏视图都没有时）

/// 兜底宿主：自家窗口顶部那条「和状态栏等高」的透明条。
///
/// 为什么需要：真机上存在「App 的状态栏不在本进程里画」的情况，
/// 这时无论怎么找都找不到宿主 —— 与其什么都不画，不如在自己窗口的顶部画
/// （状态栏区域本来就是透明的，视觉上和挂在状态栏上是同一个位置）。
///
/// 用「等高透明条」当宿主而不是另开窗口，好处是**布局代码一行都不用改**：
/// CACIconThemeView 的所有计算都是按宿主 bounds 来的，
/// 一个 (0,0,W,状态栏高) 的条和一个真状态栏对它是等价的。
- (UIView *)cacShimHost {
    @try {
        UIWindow *win = [self cacAppKeyWindow];
        if (!win) return nil;
        CGFloat W = win.bounds.size.width;
        CGFloat h = [self cacStatusBarHeightForWindow:win];
        if (W < 10 || h < 10) return nil;

        if (!_shimStrip) {
            _shimStrip = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, h)];
            _shimStrip.backgroundColor = [UIColor clearColor];
            _shimStrip.userInteractionEnabled = NO;      // 绝不吃触摸
            _shimStrip.clipsToBounds = NO;
            _shimStrip.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        }
        _shimStrip.hidden = NO;
        _shimStrip.frame = CGRectMake(0, 0, W, h);
        if (_shimStrip.superview != win) {
            [_shimStrip removeFromSuperview];
            [win addSubview:_shimStrip];
        }
        // ★ v0.9.30：不再 bringSubviewToFront。
        //   用户反馈「图标重叠、不要置顶层、和时间层级一样就好」——虽然真正的元凶是
        //   SpringBoard 那份重复行（见 CACShared.h），但这里也确实是一处「主动置顶」：
        //   addSubview 已经让它排在既有子视图之后，够用了；显式置顶只会让它在别的
        //   浮层（键盘 / 输入面板 / 自定义 HUD）起来之后仍然压在最上面。
        return _shimStrip;
    } @catch (NSException *e) {}
    return nil;
}

/// App 自己的那个窗口（前台活跃 scene 里第一个正常层级的窗口）。
- (UIWindow *)cacAppKeyWindow {
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            if (ws.activationState != UISceneActivationStateForegroundActive) continue;
            for (UIWindow *w in ws.windows) {
                if (!w || w.hidden || w.alpha <= 0.01) continue;
                if (w.windowLevel < UIWindowLevelNormal) continue;   // 状态栏 / 浮层窗口不要
                if (w.windowLevel >= UIWindowLevelAlert) continue;   // 弹窗层级也不当宿主
                if (w.rootViewController) return w;
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        @try {
            UIWindow *k = app.keyWindow;
            if (k) return k;
        } @catch (NSException *e) {}
#pragma clang diagnostic pop
    } @catch (NSException *e) {}
    return nil;
}

/// 状态栏高度：优先用窗口顶部安全区（刘海机 44~59），
/// 拿不到再问 UIApplication.statusBarFrame，最后兜底 47。
- (CGFloat)cacStatusBarHeightForWindow:(UIWindow *)win {
    CGFloat h = 0;
    @try { h = win.safeAreaInsets.top; } @catch (NSException *e) {}
    if (h < 10) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        @try { h = [UIApplication sharedApplication].statusBarFrame.size.height; } @catch (NSException *e) {}
#pragma clang diagnostic pop
    }
    if (h < 10) h = 47.0;
    return h;
}

#pragma mark - 宿主诊断落盘（默认就写，不必先打开「显示调试边框」）

/// 把「这一拍找到了哪些宿主 / 各自什么状态 / 首选是谁」写一行到
///   /var/mobile/Library/Preferences/com.dev.callassiststatusbar.hosts-<进程名>.txt
///
/// ★ 为什么默认写：用户反馈的「某个层级里没有图标」**只在设备上复现**，
///   而 v0.9.22 那版「挑一个正在显示的宿主」本身就是靠猜 —— 猜错了只能再问用户一轮。
///   有了这行记录，一眼就能分清：
///     · 宿主=0        → 这个进程里压根没有状态栏视图（该走兜底宿主）
///     · 宿主有几个但都以 hid=1 / vis=0 出现 → 系统把状态栏藏了
///     · 宿主里明显有「正在显示」的那个 → 说明是渲染层的问题，不是挂载层
- (void)cacLogHostsIfChanged:(NSArray<UIView *> *)hosts primary:(UIView *)primary {
    @try {
        NSMutableString *sig = [NSMutableString string];
        [sig appendFormat:@"n=%lu", (unsigned long)hosts.count];
        for (UIView *h in hosts) {
            [sig appendFormat:@"|%@(%p,wl=%.0f,hid=%d,vis=%d,sc=%ld)",
             NSStringFromClass([h class]), (void *)h,
             h.window ? h.window.windowLevel : -1.0,
             (int)(h.window ? h.window.hidden : 1),
             (int)[self cacVisibleInHierarchy:h],
             (long)[self cacVisibilityScore:h]];
        }
        [sig appendFormat:@"|primary=%@(%p)", primary ? NSStringFromClass([primary class]) : @"nil", (void *)primary];
        [sig appendFormat:@"|shim=%d", _shimStrip ? 1 : 0];
        // ★ v0.9.30：跨进程归属（见 CACShared.h）——「两排图标 / 图标重叠」这类问题
        //   一律先看这一节：本进程是不是 SpringBoard、有没有让位、认领文件新不新鲜。
        //   只记「无 / 新鲜 / 过期」三档（不记具体秒数），否则这一行会每秒都算“变了”。
        {
            double age = CACSharedClaimAge();
            const char *cs = (age < 0) ? "无" : (age <= 3.0 ? "新鲜" : "过期");
            [sig appendFormat:@"|sb=%d|yield=%d|claim=%s", (int)_crossIsSB, (int)_crossYield, cs];
        }

        if ([sig isEqualToString:_lastHostNote]) return;      // 没变化不写
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (_lastHostDump > 0 && (now - _lastHostDump) < 5.0) return;   // 5 秒节流（下一拍会重试）
        _lastHostDump = now;
        _lastHostNote = [sig copy];

        const char *pn = getprogname();
        NSString *proc = pn ? [NSString stringWithUTF8String:pn] : @"unknown";
        NSString *line = [NSString stringWithFormat:@"\n[%@] 进程=%@ pid=%d  %@\n",
                          [NSDate date], proc, (int)getpid(), sig];
        NSString *path = [NSString stringWithFormat:kCACHostPathFmt, proc];
        NSString *old = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL] ?: @"";
        NSString *all = [old stringByAppendingString:line];
        if (all.length > 120000) all = line;                 // 太大就只留最新一行
        [all writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    } @catch (NSException *e) {}
}

#pragma mark - 诊断落盘（视图树）

// 打开「显示调试边框」后，每 15 秒把状态栏视图树写到
// /var/mobile/Library/Preferences/com.dev.callassiststatusbar.tree-<进程名>.txt
// 方便远程确认「哪个视图才是原机时间」。
- (void)cacMaybeDumpTree {
    if (![CACPrefs boolForKey:@"isShowTimeLableBorder" def:NO]) return;

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (_lastDump > 0 && (now - _lastDump) < 15.0) return;
    _lastDump = now;

    @try {
        const char *pn = getprogname();
        NSString *proc = pn ? [NSString stringWithUTF8String:pn] : @"unknown";
        NSString *hdr = [NSString stringWithFormat:
                         @"\n\n==== %@  进程=%@  pid=%d  宿主数=%lu  首选宿主=%@(%p)  overlayWindow=%@  timeVisible=%d  superview=%@\n",
                         [NSDate date], proc, (int)getpid(),
                         (unsigned long)_slots.count,
                         _statusBar ? NSStringFromClass([_statusBar class]) : @"(nil)", (void *)_statusBar,
                         _overlay.window ? @"有" : @"无",
                         (int)_overlay.timeVisible,
                         _overlay.superview ? NSStringFromClass([_overlay.superview class]) : @"(nil)"];
        NSString *body = [[CACIconFilter shared] dumpTreeOfStatusBar:_statusBar];

        // ★ v0.9.76：把「本帧图标条决策表」并进同一份文件。
        //   以前它单独写在 icons-<进程>.txt，用户发日志时经常只发一半 ——
        //   只有树、没有「每个图标卡在哪一道闸门」，等于还是要猜。
        NSString *iconDiag = [_lastDrawIconView iconDiagText];
        if (iconDiag.length) {
            body = [body stringByAppendingFormat:@"\n[icon] 本帧决策表（绘制宿主）\n%@\n", iconDiag];
        }

        NSString *path = [NSString stringWithFormat:kCACTreePathFmt, proc];
        NSString *old = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL] ?: @"";
        NSString *all = [old stringByAppendingString:[hdr stringByAppendingString:body]];
        if (all.length > 120000) {          // 文件太大就只留最新一段
            all = [hdr stringByAppendingString:body];
        }
        [all writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    } @catch (NSException *e) {}
}

@end
