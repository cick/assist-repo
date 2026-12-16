//
//  CACFloatSpeed.m
//  CallAssistStatusBar v2
//

#import "CACFloatSpeed.h"
#import "CACPrefs.h"
#import "CACNetSpeed.h"
#import "CAStatusBarParser.h"   // CAColorFromHex
#import "CACShared.h"           // ★ v0.9.38：CACSharedProcessIsSpringBoard（桌面进程判定）
#import "CACFloatingShared.h"   // ★ v0.9.90：CACFloatFitWindow / CACFloatOverlayUprightAngle
#import <objc/message.h>        // ★ v0.9.38：objc_msgSend（锁屏检测里显式调用）

static NSString *const kCACDomain    = @"com.dev.callassiststatusbar";
static NSString *const kCACOriginKey = @"WinSpeedOrigin";

// ★ v0.9.38：锁屏是否正在显示（与 CACWeatherLockScreenVisible 同一写法）。
//   本窗口层级抬到 UIWindowLevelAlert+1 之后会盖在锁屏上，锁屏没必要显示网速悬浮窗。
static BOOL CACFloatSpeedLockScreenVisible(void) {
    @try {
        Class m = NSClassFromString(@"SBLockScreenManager");
        if (m) {
            SEL sShared = NSSelectorFromString(@"sharedInstance");
            SEL sLock   = NSSelectorFromString(@"isLockScreenShowing");
            if ([m respondsToSelector:sShared]) {
                id inst = ((id (*)(id, SEL))objc_msgSend)((id)m, sShared);
                if (inst && [inst respondsToSelector:sLock]) {
                    return ((BOOL (*)(id, SEL))objc_msgSend)(inst, sLock);
                }
            }
        }
    } @catch (NSException *e) {}
    return NO;
}

#pragma mark - 只吃自己那一块的窗口

@interface CACFloatWindow : UIWindow
// 唯一允许响应触摸的内容块（_box）；其余区域全部穿透给下面的 App
@property (nonatomic, weak) UIView *passView;
@end

@implementation CACFloatWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    if (v == nil) return nil;
    // 窗口根视图铺满全屏，若不拦截会挡住桌面/App 的所有触摸。
    // 只有命中「悬浮内容块 _box 或其子视图」才放行，其余一律穿透。
    UIView *p = v;
    while (p && p != _passView) p = p.superview;
    return (p == _passView) ? v : nil;
}
@end

#pragma mark - 悬浮网速

@implementation CACFloatSpeed {
    CACFloatWindow *_win;
    UIView         *_box;
    UILabel        *_label;
    UIPanGestureRecognizer *_pan;
    CGPoint         _savedCenter;      // 归一化坐标比例（0..1），跟屏幕尺寸解耦
    BOOL            _hasSaved;
    // ★ v0.9.38：拖动进行中 → update 只刷内容、绝不回写 center
    //   （老写法每拍按预设位置回写，等于每秒把刚拖出来的位置打回去 = 「拖不动」）
    BOOL            _dragging;
}

+ (instancetype)shared {
    static CACFloatSpeed *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        [self cacLoadOrigin];
    }
    return self;
}

#pragma mark - 位置存取

- (void)cacLoadOrigin {
    _hasSaved = NO;
    @try {
        CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kCACOriginKey,
                                                        (__bridge CFStringRef)kCACDomain);
        NSString *s = (__bridge_transfer NSString *)v;
        if ([s isKindOfClass:[NSString class]]) {
            NSArray<NSString *> *p = [s componentsSeparatedByString:@","];
            if (p.count == 2) {
                _savedCenter = CGPointMake([p[0] doubleValue], [p[1] doubleValue]);
                _hasSaved = YES;
            }
        }
    } @catch (NSException *e) {}
}

- (void)cacSaveOrigin {
    @try {
        NSString *s = [NSString stringWithFormat:@"%.5f,%.5f", _savedCenter.x, _savedCenter.y];
        CFPreferencesSetAppValue((__bridge CFStringRef)kCACOriginKey,
                                 (__bridge CFStringRef)s,
                                 (__bridge CFStringRef)kCACDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
    } @catch (NSException *e) {}
}

+ (void)resetOrigin {
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)kCACOriginKey, NULL,
                                 (__bridge CFStringRef)kCACDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
    } @catch (NSException *e) {}
    [CACFloatSpeed shared]->_hasSaved = NO;
}

#pragma mark - 建/拆

- (UIWindowScene *)cacWindowScene {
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

- (void)cacBuildIfNeeded {
    if (_win && _box) return;
    // ★ v0.9.38：只属于桌面进程（SpringBoard）。与天气窗 / 悬浮时间窗同一套规则：
    //   否则每个前台 App 里也会建一份，与桌面那份同屏叠成两层 —— 拖动时移走的是上面那份，
    //   下面那份留在原地，用户看到的就是「拖不动」。
    if (!CACSharedProcessIsSpringBoard()) return;
    @try {
        UIWindowScene *ws = [self cacWindowScene];
        if (!ws) return;

        _win = [[CACFloatWindow alloc] initWithWindowScene:ws];
        // ★ v0.9.96：**不要**再拿 `ws.coordinateSpace.bounds` 当窗口尺寸。
        //   它会跟着前台界面方向变（横屏 App 在前台时是 812×375），
        //   而拖动 / 定位又是按窗口根视图算的 —— 两套口径一混，位置就整体跑偏。
        //   尺寸统一交给 CACFloatFitWindow（铺成正方形，任何口径都覆盖得到）。
        // ★ v0.9.38：层级 1001 → UIWindowLevelAlert+1。
        //   1001 在 SpringBoard 里会被更上层的系统/手势窗口压住 ——
        //   表现是「网速窗画得出来、手指按上去却收不到触摸（拖不动）」。
        //   本窗口只在 _box 范围内吃触摸、其余全穿透，抬层级不影响别处点击。
        _win.windowLevel = UIWindowLevelAlert + 1;
        _win.backgroundColor = [UIColor clearColor];
        _win.rootViewController = [UIViewController new];
        // ★ v0.9.90：窗口 / 根视图尺寸对齐（拖动与定位都以根视图 bounds 为准）
        CACFloatFitWindow(_win);
        _win.hidden = NO;

        _box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 63, 13)];
        _box.clipsToBounds = YES;
        _box.userInteractionEnabled = YES;
        _win.passView = _box;                     // 只有这块能吃触摸，其余穿透
        [_win.rootViewController.view addSubview:_box];

        _label = [[UILabel alloc] initWithFrame:_box.bounds];
        _label.textAlignment = NSTextAlignmentCenter;
        _label.numberOfLines = 0;
        _label.adjustsFontSizeToFitWidth = YES;
        _label.minimumScaleFactor = 0.5;
        _label.userInteractionEnabled = NO;       // 标签不参与命中，触摸统一交给容器
        [_box addSubview:_label];

        // ★ v0.9.38：手势挂到**整屏容器**上（_box 是它的子视图）。窗口的 hitTest 已把
        //   「_box 之外」全判为穿透，所以不会多拦截任何触摸；但手势不再依赖 _box 的尺寸/层级。
        _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(cacPan:)];
        [_win.rootViewController.view addGestureRecognizer:_pan];
    } @catch (NSException *e) {
        _win = nil; _box = nil; _label = nil;
    }
}

- (void)teardown {
    @try {
        if (_label) [_label removeFromSuperview];
        if (_box)   [_box removeFromSuperview];
        if (_win)   _win.hidden = YES;
    } @catch (NSException *e) {}
    _label = nil; _box = nil; _win = nil;
    _dragging = NO;    // ★ v0.9.38：窗口拆了就别再认为「拖动中」，否则下次 update 会一直跳过定位
    _pan = nil;
}

#pragma mark - 拖动

- (void)cacPan:(UIPanGestureRecognizer *)g {
    @try {
        if ([CACPrefs boolForKey:@"isSpeedLock" def:NO]) {   // 位置锁定
            _dragging = NO;
            return;
        }
        UIView *host = _box.superview;
        if (!host) return;

        // ★ v0.9.96：边界用「屏幕矩形」，不能用宿主 bounds ——
        //   窗口为了收全触摸铺成了 812×812 的正方形，拿它当屏幕会让网速块能拖到屏幕外。
        CGSize hs = CACFloatScreenRect(_win).size;
        if (hs.width < 1 || hs.height < 1) hs = host.bounds.size;
        CGFloat W = hs.width, H = hs.height;
        if (W < 1 || H < 1) return;

        if (g.state == UIGestureRecognizerStateBegan) _dragging = YES;

        // ★ v0.9.38：改成**增量式**拖动（设备上已验证可拖的悬浮球就是这个写法）。
        //   老写法 `_panStart + translation` 是绝对位移：中途只要有别的代码动过 _box.center
        //   （每秒刷新 / 横竖屏重排 / 窗口重建），坐标立刻算错 → 「拖不动 / 乱跳」。
        CGPoint t = [g translationInView:host];
        [g setTranslation:CGPointZero inView:host];
        CGPoint c = CGPointMake(_box.center.x + t.x, _box.center.y + t.y);

        CGFloat hw = _box.bounds.size.width / 2.0, hh = _box.bounds.size.height / 2.0;
        if (c.x < hw) c.x = hw;
        if (c.x > W - hw) c.x = W - hw;
        if (c.y < hh + 20) c.y = hh + 20;
        if (c.y > H - hh) c.y = H - hh;
        _box.center = c;

        // ★ 每一拍都记住位置：手势即便被系统打断（Cancelled）也不会白拖一场
        _savedCenter = CGPointMake(c.x / W, c.y / H);
        _hasSaved = YES;

        if (g.state == UIGestureRecognizerStateEnded ||
            g.state == UIGestureRecognizerStateCancelled ||
            g.state == UIGestureRecognizerStateFailed) {
            _dragging = NO;
            [self cacSaveOrigin];
        }
    } @catch (NSException *e) {}
}

#pragma mark - 偏好

- (void)reloadFromPrefs {
    [self cacLoadOrigin];
    [self update];
}

// 数值格式：1 = 0.0K     2 = 0.0K/s
- (NSString *)cacValue:(double)bps format:(NSInteger)fmt {
    double v = bps < 0 ? 0 : bps;
    double n;
    NSString *unit;
    if (v < 1024.0 * 1024.0) { n = v / 1024.0;              unit = @"K"; }
    else                     { n = v / (1024.0 * 1024.0);   unit = @"M"; }
    NSString *num = (n < 0.05) ? @"0"
                  : (n < 10.0) ? [NSString stringWithFormat:@"%.1f", n]
                               : [NSString stringWithFormat:@"%.0f", n];
    return [NSString stringWithFormat:@"%@%@%@", num, unit, (fmt == 2 ? @"/s" : @"")];
}

#pragma mark - 刷新

- (void)update {
    @try {
        if (![CACPrefs boolForKey:@"isSpeedWin" def:NO]) {
            [self teardown];
            return;
        }
        // ★ v0.9.38：网速悬浮窗只属于桌面进程（SpringBoard）。各 App 进程一律不建、直接拆除 ——
        //   杜绝「桌面一份 + App 一份」两层叠加（拖动时看着像没动）。
        //   桌面那份必然压在 App 窗口之上，所以「App 里也能看到网速」这件事不受影响。
        if (!CACSharedProcessIsSpringBoard()) { [self teardown]; return; }
        [self cacBuildIfNeeded];
        if (!_box || !_label) return;

        // ★ v0.9.38：锁屏期间隐藏（层级抬到 UIWindowLevelAlert+1 后必须自己让位）
        if (CACFloatSpeedLockScreenVisible()) {
            _dragging = NO;
            _box.hidden = YES;
            if (_win) _win.hidden = YES;
            return;
        }
        if (_win) _win.hidden = NO;
        // ★ v0.9.90：窗口 / 根视图尺寸每拍对齐（横竖屏切换后否则只剩半屏能拖）
        CACFloatFitWindow(_win);

        // ── 尺寸 / 圆角 ──
        // ★ 0.9.332：默认改成「贴合文字」。
        //   旧默认 63×13 是手写死的固定框，而 10pt 的 `↓2.8K/s` 实测只有约 42pt，
        //   两侧各空 10pt —— 用户看到的就是「框比字大一圈、左右间距很散」。
        //   现在 0 = 自动：宽 = 文字实测 + 8（左右各 4pt），高 = 文字实测 + 3。
        //   老配置里存着的 63 / 13（正好等于旧默认）也按自动处理，不用手动清。
        CGFloat w = [CACPrefs floatForKey:@"WinSpeedSizeWidth"    def:0];
        CGFloat h = [CACPrefs floatForKey:@"WinSpeedSizeHeight"   def:0];
        CGFloat r = [CACPrefs floatForKey:@"WinSpeedRadius"       def:6];
        if (fabs(w - 63.0) < 0.5) w = 0;          // 旧默认 → 自动
        if (fabs(h - 13.0) < 0.5) h = 0;          // 旧默认 → 自动
        if (w > 414) w = 414;
        if (h > 200) h = 200;
        if (r < 0) r = 0;
        // ★ 圆角不能超过高度的一半，否则 10pt 的小胶囊会被削成枣核形
        CGFloat maxR = 0;

        // ── 文本 ──
        // ★ v0.9.83：状态栏网速模块已删除，采样改由悬浮窗自己驱动
        //   （以前只在 CACOverlayView -tick 里 sample，删掉后会永远显示 0）。
        CACNetSpeed *ns = [CACNetSpeed shared];
        [ns sample];
        double down = ns.downBytesPerSec, up = ns.upBytesPerSec;
        NSInteger fmt = [CACPrefs intForKey:@"SpeedWinTextFormat" def:2];
        BOOL showUp = [CACPrefs boolForKey:@"isSpeedWinUpSpeed"   def:NO];
        BOOL twoLine= [CACPrefs boolForKey:@"isSpeedWinDubleSpeed" def:NO];

        NSString *dTxt = [NSString stringWithFormat:@"↓%@", [self cacValue:down format:fmt]];
        NSString *uTxt = [NSString stringWithFormat:@"↑%@", [self cacValue:up   format:fmt]];
        NSString *text = showUp ? [NSString stringWithFormat:@"%@%@%@", uTxt, (twoLine ? @"\n" : @" "), dTxt]
                                : dTxt;

        CGFloat fs = [CACPrefs floatForKey:@"WinSpeedTextFontSize" def:10];
        if (fs < 6) fs = 6; if (fs > 48) fs = 48;
        _label.font = [UIFont systemFontOfSize:fs weight:UIFontWeightMedium];
        _label.text = text;

        // ── 颜色 ──
        BOOL customColor = [CACPrefs boolForKey:@"isSpeedTextColor" def:NO];
        UIColor *tc = customColor ? ([CACPrefs colorForKey:@"FloatingSpeedTextColor" def:[UIColor whiteColor]])
                                  : [UIColor whiteColor];
        UIColor *bc = [CACPrefs colorForKey:@"FloatingSpeedTextBorderColor" def:[UIColor blackColor]];
        // ── 自动尺寸（贴合文字）──
        //   必须在设置 font / text 之后算，否则量到的是空 label 的 0×0。
        if (w < 10 || h < 6) {
            // ★ 0.9.333：用文字排版结果量，不再问 label 的 sizeThatFits ——
            //   label 带 adjustsFontSizeToFitWidth / numberOfLines=0，量出来的宽度
            //   偶尔会比文字本身宽一截，于是框看起来还是「比字大一圈」。
            //   这里直接按 font 做一次排版测量（同时支持「上行/下行」两行模式）。
            UIFont *mf = _label.font;
            CGRect br = [text boundingRectWithSize:CGSizeMake(400.0, CGFLOAT_MAX)
                                           options:NSStringDrawingUsesLineFragmentOrigin
                                        attributes:@{ NSFontAttributeName: mf }
                                           context:nil];
            CGSize nat = CGSizeMake(ceil(br.size.width), ceil(br.size.height));
            if (nat.width  < 1) nat.width  = fs * 3.2;
            if (nat.height < 1) nat.height = fs + 2.0;
            if (w < 10) {
                CGFloat nw = nat.width + 6.0;            // 左右各 3pt（贴住文字，和原版一致）
                // 迟滞 2pt：数值在 `↓2.8K/s` / `↓125K/s` 之间跳时不要每秒抽一下边框
                CGFloat cw = _box.bounds.size.width;
                w = (cw < 10 || fabs(nw - cw) >= 2.0) ? nw : cw;
            }
            if (h < 6) h = nat.height + 2.0;             // 上下各 1pt
        }
        maxR = (h / 2.0) - 0.5;
        if (r > maxR) r = MAX(0.0, maxR);
        _box.layer.cornerRadius = r;

        _label.textColor = tc;
        _label.layer.shadowColor   = bc.CGColor;
        _label.layer.shadowRadius  = 1.0;
        _label.layer.shadowOpacity = 0.9;
        _label.layer.shadowOffset  = CGSizeZero;
        _label.layer.masksToBounds = NO;

        // ── 背景 ──
        BOOL transparent = [CACPrefs boolForKey:@"isBackgroundColor" def:NO];
        _box.backgroundColor = transparent ? [UIColor clearColor]
                                           : [UIColor colorWithWhite:0.0 alpha:0.45];

        // ── 横屏：隐藏 / 重新定位 ──
        // ★ v0.9.90：判据从 `windowScene.interfaceOrientation` 换成设备物理方向 ——
        //   SpringBoard 的窗口不跟前台 App 转，界面方向也不一定跟手，只有传感器是真相。
        BOOL landscape = (fabs(CACFloatOverlayUprightAngle()) > 0.1);

        if (landscape && [CACPrefs boolForKey:@"isSpeedWinHidden" def:NO]) {
            _box.hidden = YES;
            return;
        }
        _box.hidden = NO;

        UIView *host = _box.superview;
        if (!host) return;
        // ★ v0.9.96：**这就是「竖屏也看不到网速」的原因**。
        //   窗口铺成正方形（812×812）之后，若还拿 host.bounds 当屏幕，
        //   默认右上角就被算成 x = 812-12-w/2 ≈ 780 —— 竖屏 375 宽，整块跑到屏幕外。
        CGSize hostSize = CACFloatScreenRect(_win).size;
        if (hostSize.width < 1 || hostSize.height < 1) hostSize = host.bounds.size;
        if (hostSize.width < 1 || hostSize.height < 1) return;

        _box.bounds = CGRectMake(0, 0, w, h);
        _label.frame = _box.bounds;

        // ★ v0.9.38：**手指按住期间绝不重定位**。这一拍若按预设位置回写 center，
        //   会把刚拖出来的位置打回去；每秒一拍 = 用户感受到「拖不动 / 一直弹回原位」。
        //   拖动时只刷内容（上面已刷完），位置完全交给 cacPan:，松手后 _savedCenter 已存好。
        if (_dragging) return;

        CGRect f;
        if (landscape) {
            NSInteger style = [CACPrefs intForKey:@"speedShowStyle" def:2];   // 1左 2中 3右
            CGFloat y = [CACPrefs floatForKey:@"SpeedOriginY" def:2] + h / 2.0 + 4.0;
            CGFloat x = (style == 1) ? (12.0 + w / 2.0)
                      : (style == 3) ? (hostSize.width - 12.0 - w / 2.0)
                                     : (hostSize.width / 2.0);
            f = CGRectMake(x, y, w, h);
        } else if (_hasSaved) {
            f = CGRectMake(_savedCenter.x * hostSize.width,
                           _savedCenter.y * hostSize.height, w, h);
        } else {
            // 默认：右上角（避让灵动岛/刘海），纵向落在状态栏下沿
            CGFloat x = hostSize.width - w / 2.0 - 12.0;
            CGFloat y = 46.0 + h / 2.0;
            f = CGRectMake(x, y, w, h);
        }

        // 夹在屏幕内
        CGFloat hw = w / 2.0, hh = h / 2.0;
        CGFloat cx = f.origin.x, cy = f.origin.y;
        if (cx < hw) cx = hw;
        if (cx > hostSize.width - hw) cx = hostSize.width - hw;
        if (cy < hh + 20) cy = hh + 20;
        if (cy > hostSize.height - hh) cy = hostSize.height - hh;
        _box.center = CGPointMake(cx, cy);
    } @catch (NSException *e) {}
}

@end
