//
//  CACStatusSpeed.m
//  CallAssistStatusBar v2
//
//  ★ v0.9.104：状态栏内嵌网速。
//
//  ── 为什么不用「往 _UIStatusBar 上挂子视图」那套 ──
//
//  最初是那么写的（也最贴合「内嵌」的语义），但真机（iPhone 14,3 / iOS 16.3.1 /
//  Dopamine）的现场日志直接推翻了它：
//
//      [sspd] 开关=1
//      [sspd] 找不到状态栏 窗口25=[SBHomeScreenWindow(H) SBWindow(H)
//             SBStatusBarReusePoolWindow(H) SBRootSceneWindow ...]
//             命中=[SBFStatusBarLegibilityView(428x926) SBStatusBarLegibilityGradientView(428x100)
//             SBStatusBarReusePoolWindow(428x926) SBMainDisplaySceneLayoutStatusBarView(428x926)]
//
//  也就是说：SpringBoard 里**没有 `_UIStatusBar` 这个视图**（真正在用的状态栏窗口
//  是 hidden 的 reuse pool），能摸到的只有壁纸层的可读性蒙版和一个全屏的
//  `SBMainDisplaySceneLayoutStatusBarView`。按类名去找，只会「一个都找不到」。
//
//  所以改成：**每个宿主进程各起一个透明的、不吃触摸的高层级窗口**，
//  位置摆在与状态栏同一行。好处：
//    · 不依赖任何系统私有类名，iOS 15~16 全版本通用；
//    · 不改系统视图树，零布局风险（这是本工程最贵的一次教训）；
//    · 和悬浮窗网速用的是同一套已经验证过的窗口机制（CACFloatFitWindow / 场景附着）。
//  代价：状态栏被隐藏 / 旋转时要自己判断（下面都处理了）。
//

#import "CACStatusSpeed.h"
#import "CACPrefs.h"
#import "CACNetSpeed.h"
#import "CACShared.h"            // CACSharedProcessIsSpringBoard()
#import "CACFloatingShared.h"    // CACAllWindowsNow() / CACFloatFitWindow()
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

static const NSInteger kCACSSLabelTag = 0x43415353;   // 'CASS'

#pragma mark - 小工具

/// 写一行 [sspd] 诊断日志（与 [ftime] / [weather] 同一条时间轴）。
///
/// 「网速没显示」有三种完全不同的原因：开关没读到 / 窗口没建起来 / 建起来但位置在屏外。
/// 这里在**开关变化**、**建窗**、**布局变化**时各记一行，把窗口尺寸、最终 rect、文本
/// 一起写下来 —— 下一轮看数据就能定位，不用猜。（心跳每 30 秒一次，不会刷爆日志。）
static void CACSSLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [sspd] %@\n", [NSDate date], msg];
        NSString *path = @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.weather.log";
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
        if (fh) {
            [fh seekToEndOfFile];
            [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [fh closeFile];
        } else {
            [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        }
    } @catch (NSException *e) {}
}

/// 锁屏是否正在显示（只有 SpringBoard 才可能有锁屏）
static BOOL CACSSLockScreenVisible(void) {
    @try {
        Class m = NSClassFromString(@"SBLockScreenManager");
        if (!m) return NO;
        SEL sShared = NSSelectorFromString(@"sharedInstance");
        SEL sLock   = NSSelectorFromString(@"isLockScreenShowing");
        if (![m respondsToSelector:sShared]) return NO;
        id inst = ((id (*)(id, SEL))objc_msgSend)((id)m, sShared);
        if (inst && [inst respondsToSelector:sLock]) {
            return ((BOOL (*)(id, SEL))objc_msgSend)(inst, sLock);
        }
    } @catch (NSException *e) {}
    return NO;
}

/// 系统状态栏现在是不是被隐藏了（全屏看图 / 看视频 / 游戏）。
/// `statusBarFrame` 在 iOS 13 就标了 deprecated，但它仍然是**唯一**能问出这件事的接口，
/// 而且不会崩。取不到值（返回 0）时按「没隐藏」处理 —— 宁可多显示，也不要该显示时消失。
static BOOL CACSSStatusBarHidden(void) {
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        if ([app respondsToSelector:@selector(statusBarFrame)]) {
            CGFloat h = app.statusBarFrame.size.height;
            if (h >= 0.5 && h < 15.0) return YES;
        }
    } @catch (NSException *e) {}
    return NO;
}

/// 顶部安全区高度（状态栏那条带子的高度）。
static CGFloat CACSSSafeTop(UIWindow *win) {
    CGFloat t = 0.0;
    @try { t = win.safeAreaInsets.top; } @catch (NSException *e) {}
    if (t < 1.0) {
        @try {
            UIApplication *app = [UIApplication sharedApplication];
            if ([app respondsToSelector:@selector(statusBarFrame)]) {
                t = app.statusBarFrame.size.height;
            }
        } @catch (NSException *e) {}
    }
    if (t < 1.0) t = 44.0;
    return t;
}

/// 数值格式：1 = `0.0K`，2 = `0.0K/s`
static NSString *CACSSValue(double bps, NSInteger fmt) {
    double v = (bps < 0 || isnan(bps)) ? 0 : bps;
    double n = 0;
    NSString *unit = @"K";
    if (v < 1024.0 * 1024.0) { n = v / 1024.0;            unit = @"K"; }
    else                     { n = v / (1024.0 * 1024.0); unit = @"M"; }

    NSString *num;
    if (n < 0.05)      num = @"0";
    else if (n < 10.0) num = [NSString stringWithFormat:@"%.1f", n];
    else               num = [NSString stringWithFormat:@"%.0f", n];

    return [NSString stringWithFormat:@"%@%@%@", num, unit, (fmt == 2 ? @"/s" : @"")];
}

#pragma mark - 实现

@implementation CACStatusSpeed {
    UIWindow *_win;
    UILabel  *_label;
    CGSize    _lastScreen;     // 上次的屏幕尺寸，用于横竖屏变化时重新定位
}

+ (instancetype)shared {
    static CACStatusSpeed *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (BOOL)isOn {
    return [CACPrefs boolForKey:@"isStateSpeed" def:NO];
}

#pragma mark 建窗

- (UIWindowScene *)cacScene {
    @try {
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]] &&
                sc.activationState == UISceneActivationStateForegroundActive) {
                return (UIWindowScene *)sc;
            }
        }
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]]) return (UIWindowScene *)sc;
        }
    } @catch (NSException *e) {}
    return nil;
}

- (BOOL)cacBuildWindow {
    if (_win && _label) return YES;
    @try {
        UIWindowScene *ws = [self cacScene];
        if (!ws) return NO;

        _win = [[UIWindow alloc] initWithWindowScene:ws];
        // 压在系统状态栏之上、悬浮窗（2001）之下。
        _win.windowLevel = UIWindowLevelStatusBar + 1;
        _win.backgroundColor = [UIColor clearColor];
        _win.opaque = NO;
        // ★ 整窗不吃触摸：这一条是「不挡任何操作」的根本保证，
        //   比在 hitTest 里逐个判断可靠得多。
        _win.userInteractionEnabled = NO;

        UIViewController *vc = [UIViewController new];
        vc.view.backgroundColor = [UIColor clearColor];
        vc.view.userInteractionEnabled = NO;
        _win.rootViewController = vc;

        // 与悬浮窗同一套：窗口铺成正方形，任何旋转 / 坐标口径都覆盖得到
        CACFloatFitWindow(_win);
        _win.hidden = NO;

        _label = [[UILabel alloc] initWithFrame:CGRectZero];
        _label.tag                 = kCACSSLabelTag;
        _label.numberOfLines       = 0;
        _label.backgroundColor     = [UIColor clearColor];
        _label.opaque              = NO;
        _label.userInteractionEnabled = NO;
        _label.clipsToBounds       = NO;
        _label.layer.masksToBounds = NO;
        _label.adjustsFontSizeToFitWidth = NO;
        [vc.view addSubview:_label];

        CACSSLog(@"建窗 scene=%@ level=%.0f", NSStringFromClass([ws class]), _win.windowLevel);
        return YES;
    } @catch (NSException *e) {
        CACSSLog(@"建窗失败 %@", e.reason ?: @"?");
        _win = nil; _label = nil;
        return NO;
    }
}

#pragma mark 刷新

- (void)refresh {
    @try {
        // 开关只在「值发生变化」时记一行：排查「开了没反应」时，
        // 第一眼就能确认到底是开关没读到、还是读到了但没挂上去。
        {
            static NSInteger lastOn = -1;
            NSInteger on = [self isOn] ? 1 : 0;
            if (on != lastOn) {
                lastOn = on;
                CACSSLog(@"开关=%d", (int)on);
            }
        }

        if (![self isOn]) { [self teardown]; return; }

        // 锁屏隐藏（只有桌面进程需要判；App 在前台时本来就看不到锁屏）
        if ([CACPrefs boolForKey:@"isNoShowLockSpeed" def:NO] &&
            CACSharedProcessIsSpringBoard() && CACSSLockScreenVisible()) {
            if (_win) _win.hidden = YES;
            return;
        }

        if (![self cacBuildWindow]) return;

        // 状态栏被隐藏（全屏看图 / 视频 / 游戏）→ 跟着藏起来
        if (CACSSStatusBarHidden()) { _win.hidden = YES; return; }
        _win.hidden = NO;

        // 每拍对齐窗口尺寸（横竖屏切换后不重新对齐，坐标会整体跑偏）
        CACFloatFitWindow(_win);

        [[CACNetSpeed shared] sample];
        [self cacUpdateLabel];

        {
            static NSInteger hb = 0;
            if (++hb >= 30) {
                hb = 0;
                CACNetSpeed *n = [CACNetSpeed shared];
                CACSSLog(@"心跳 ↓%s ↑%s",
                         CACSSValue(n.downBytesPerSec, 2).UTF8String,
                         CACSSValue(n.upBytesPerSec, 2).UTF8String);
            }
        }
    } @catch (NSException *e) {}
}

- (void)cacUpdateLabel {
    if (!_label || !_win) return;

    // ── 偏好 ──
    NSInteger fmt    = [CACPrefs intForKey:@"SpeedTextFormat"          def:2];
    BOOL      upOn   = [CACPrefs boolForKey:@"isShowUpSpeed"           def:NO];
    BOOL      twoLn  = [CACPrefs boolForKey:@"isSpeedNumberOfLines"    def:NO];
    BOOL      swap   = [CACPrefs boolForKey:@"isSpeedSwipeUpDown"      def:NO];
    BOOL      bold   = [CACPrefs boolForKey:@"isShowSpeedBold"         def:NO];
    BOOL      border = [CACPrefs boolForKey:@"isShowSpeedLableBorder"  def:NO];
    BOOL      hide0  = [CACPrefs boolForKey:@"isNoSpeedHidden"         def:NO];
    NSInteger align  = [CACPrefs intForKey:@"SpeedTextAlignment"       def:0];
    CGFloat   lsp    = [CACPrefs floatForKey:@"SpeedLinesSize"         def:0];
    CGFloat   fs     = [CACPrefs floatForKey:@"SpeedSize"              def:12];
    CGFloat   fwT    = [CACPrefs floatForKey:@"speedTextFontWeight"    def:0.5];
    NSString *prefix = [CACPrefs stringForKey:@"SpeedTextPrefix"       def:@""];

    // ★ 下限 8（不是 1）：10pt 以下的 SF 字体在小字号档位会自动收紧字距，
    //   再叠上粗字重，数字就粘成一团。允许用户调到 1pt 只会得到一个墨点。
    if (fs < 8)  fs = 8;
    if (fs > 48) fs = 48;
    if (fwT < 0) fwT = 0;
    if (fwT > 1) fwT = 1;
    if (lsp < -100) lsp = -100;
    if (lsp > 100)  lsp = 100;

    // ── 数值 ──
    CACNetSpeed *ns = [CACNetSpeed shared];
    double down = ns.downBytesPerSec;
    double up   = ns.upBytesPerSec;

    // 「无网速时隐藏」：上下都不到 0.5KB/s 就算静默
    if (hide0 && down < 512.0 && up < 512.0) { _label.hidden = YES; return; }
    _label.hidden = NO;

    // ── 文本 ──
    NSString *dTxt = [NSString stringWithFormat:@"↓%@", CACSSValue(down, fmt)];
    NSString *uTxt = [NSString stringWithFormat:@"↑%@", CACSSValue(up,   fmt)];
    NSString *first  = swap ? uTxt : dTxt;
    NSString *second = swap ? dTxt : uTxt;

    NSString *text;
    if (upOn && twoLn) text = [NSString stringWithFormat:@"%@\n%@", first, second];
    else if (upOn)     text = [NSString stringWithFormat:@"%@ %@", first, second];
    else               text = first;

    // 前缀标识：整体加在最前面（如 `[网]` / `网速:`）
    if (prefix.length > 0) text = [prefix stringByAppendingString:text];

    // ── 字体 ──
    // ★ 字重映射从 `0.1 + 0.8*fwT`（0~1 → 0.1~0.9）收窄成 `0.18 + 0.42*fwT`（→ 0.18~0.60）。
    //   旧映射拉到最大是 0.9（接近 Black），12pt 以下的数字会互相粘连；
    //   0.60 已经是 Bold，够醒目又不会糊。
    //   ★ 另外旧写法里「加粗」勾上反而取 0.6，比 fwT=1 时的 0.9 更细，属于写反了。
    CGFloat weight = 0.18 + 0.42 * fwT;
    if (bold) weight = MAX(weight, 0.62);
    UIFont *font = [UIFont systemFontOfSize:fs weight:weight];

    // ── 段落（对齐 + 行距）──
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.alignment = (align == 2) ? NSTextAlignmentRight
                 : (align == 1) ? NSTextAlignmentCenter
                                : NSTextAlignmentLeft;

    // ★ 行距只在双行时生效：单行时设 minimum/maximumLineHeight 会把基线顶歪，
    //   文字会整体下沉几 pt（用户看到的是「位置上下调了没反应、字还偏了」）。
    if (twoLn && upOn && fabs(lsp) > 0.01) {
        CGFloat lh = font.lineHeight + lsp;
        if (lh < fs * 0.85) lh = fs * 0.85;      // 再小就叠字了
        ps.minimumLineHeight = lh;
        ps.maximumLineHeight = lh;
    }

    // 颜色：白字 + 黑描边。
    //
    // ★ 这里原来用的是 NSShadow（blur 1.5 / alpha 0.85），真机上 10pt 的
    //   `↓4.6K/s ↑125K/s` 直接糊成一团：阴影把每个笔画向外扩了 1.5pt，
    //   相邻数字的笔画就接上了，看着像「字叠在一起」。
    //   改用**描边**（NSStrokeWidth 负值 = 描边 + 填充）：
    //   笔画外侧只有 0.5pt 的实心黑边，边缘锐利，浅色壁纸上同样看得清，
    //   而且不会侵占字与字之间的空隙。
    UIColor *tc = [UIColor whiteColor];
    UIColor *sc = [UIColor colorWithWhite:0.0 alpha:0.9];

    NSDictionary *attrs = @{
        NSFontAttributeName            : font,
        NSForegroundColorAttributeName : tc,
        NSParagraphStyleAttributeName  : ps,
        NSStrokeColorAttributeName     : sc,
        // -5.0 = 字号的 5%（12pt → 0.6pt 描边），刚好压住浅底，不会糊
        NSStrokeWidthAttributeName     : @(-5.0),
        // ★ 补一点字距：SF 小字号档位自带负 tracking，粗体下数字会挤在一起。
        //   0.03em 是「看得出透气、又不显得散」的量。
        NSKernAttributeName            : @(MAX(0.15, fs * 0.03)),
    };
    _label.attributedText = [[NSAttributedString alloc] initWithString:text attributes:attrs];

    // ── 尺寸 ──
    CGSize nat = [_label sizeThatFits:CGSizeMake(400.0, CGFLOAT_MAX)];
    if (nat.width < 1 || nat.height < 1) return;

    // ★ 0 = 自动（按文字实际尺寸）。不写死默认值：刘海机 / 老机型的
    //   状态栏可用宽度差很多，固定宽高一定会有一边不合适。
    CGFloat w = [CACPrefs floatForKey:@"stateSpeedWidth"  def:0];
    CGFloat h = [CACPrefs floatForKey:@"stateSpeedHeight" def:0];
    if (w < 10) {
        // ★ 自动宽度**不能**用「当前这一拍的实测宽度」——数值每秒在变
        //   （0.7K/s → 20K/s → 1.1K/s），宽度跟着变，右边缘就一直在抖，
        //   日志也会被刷爆。这里按「最坏情况文本」量一个固定宽度，一次算准。
        NSString *probe;
        if (upOn && twoLn) probe = @"↓88.8M/s\n↑88.8M/s";
        else if (upOn)     probe = @"↓88.8M/s ↑88.8M/s";
        else               probe = @"↓88.8M/s";
        if (prefix.length > 0) probe = [prefix stringByAppendingString:probe];

        NSAttributedString *pas = [[NSAttributedString alloc] initWithString:probe attributes:attrs];
        CGFloat pw = ceil(pas.size.width) + 1.0;
        w = MAX(pw, ceil(nat.width) + 1.0);
    }

    if (h < 6) {
        CGSize fit = [_label sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)];
        h = ceil(fit.height);
        if (h < 1) h = ceil(nat.height);
    }

    // ── 位置 ──
    CGSize scr = CACFloatScreenRect(_win).size;
    if (scr.width < 1 || scr.height < 1) scr = _win.bounds.size;
    if (scr.width < 1 || scr.height < 1) return;

    CGFloat safeTop = CACSSSafeTop(_win);

    // X：距屏幕左边缘（默认 8，避开圆角）
    // Y：0 = 自动（贴在状态栏那条带子的下沿再往下 2pt）
    //    正数 = 距屏幕顶边的绝对距离
    //    负数 = 在「自动位置」的基础上再往上挪（-20 就落进状态栏那一行）
    CGFloat ox = [CACPrefs floatForKey:@"stateSpeedOriginX" def:8];
    CGFloat oy = [CACPrefs floatForKey:@"stateSpeedOriginY" def:0];

    CGFloat autoY = safeTop + 2.0;
    CGFloat x = ox;
    CGFloat y;
    if (oy > 0.01)       y = oy;
    else if (oy < -0.01) y = autoY + oy;
    else                 y = autoY;

    if (x < 0) x = 0;
    if (x + w > scr.width - 2.0) x = MAX(0.0, scr.width - w - 2.0);
    if (y < 0) y = 0;
    if (y > scr.height - h) y = scr.height - h;

    CGRect f = CGRectMake(round(x), round(y), w, h);
    BOOL screenChanged = !CGSizeEqualToSize(_lastScreen, scr);
    if (screenChanged || !CGRectEqualToRect(_label.frame, f)) {
        _label.frame = f;
        _lastScreen = scr;
        CACSSLog(@"布局 屏幕=%.0fx%.0f 安全区顶=%.0f rect=(%.0f,%.0f,%.0f,%.0f) 文本=%@",
                 scr.width, scr.height, safeTop,
                 f.origin.x, f.origin.y, f.size.width, f.size.height, text);
    }

    // ── 调试边框 ──
    _label.layer.borderWidth = border ? 0.5 : 0.0;
    _label.layer.borderColor = border ? [UIColor redColor].CGColor : NULL;
}

- (void)teardown {
    @try {
        if (_label) { [_label removeFromSuperview]; _label = nil; }
        if (_win) {
            _win.hidden = YES;
            _win.rootViewController = nil;   // 断掉视图树，别让它挂在那儿
            _win = nil;
        }
        _lastScreen = CGSizeZero;
    } @catch (NSException *e) {}
}

@end
