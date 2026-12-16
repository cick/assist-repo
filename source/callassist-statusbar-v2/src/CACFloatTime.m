//
//  CACFloatTime.m
//  CallAssistStatusBar v2
//
//  ★ v0.9.36：悬浮时间窗。复用 CACTimeDSL + CACTimeCanvas 渲染时间，
//    独立可拖动窗口，与「接管状态栏时间」互斥（见 CACTimeHook 的 isTimeFloatMode 门控）。
//
//  ★ v0.9.38：修「拖动不了时间模块」。四条一起改，缺一条都会复现：
//    ① 窗口层级 UIWindowLevelStatusBar+1(1001) → **UIWindowLevelAlert+1**。
//       1001 在 SpringBoard 里被更上层的系统/手势窗口压住，于是「画得出来、手指按上去没反应」。
//       抬层级后本窗口会盖到锁屏上，所以补了锁屏隐藏（CACFloatTimeLockScreenVisible）。
//    ② 拖动改**增量式**（translationInView: + setTranslation:CGPointZero），
//       不再用 `_panStart + 累计位移` —— 后者一旦中途有别的代码动过 center 就算错。
//    ③ 新增 `_dragging`：手指按住期间 update 只刷内容、**绝不回写 center**。
//       老写法每拍（默认 1s）都按预设位置回写，等于每秒把刚拖出来的位置打回去 = 「拖不动」。
//    ④ **只属于 SpringBoard 进程**（与天气窗同一套规则）：否则每个前台 App 也会建一份，
//       与桌面那份叠成两层 —— 拖动时移走的是上面那份，下面那份留在原地，看着就是「没动」。
//
//  安全设计与 CACFloatSpeed / CACWeather 一致：
//  - 独立 UIWindow，hitTest 只有 _box 吃触摸，其余穿透。
//  - 所有对外方法 @try/@catch，异常绝不外泄。
//  - 不 hook 任何系统方法。
//

#import "CACFloatTime.h"
#import "CACPrefs.h"
#import "CACTimeDSL.h"      // 复用时间格式 DSL 引擎
#import "CACTimeCanvas.h"   // 复用 TTT 管线画布
#import "CACShared.h"       // CACSharedProcessIsSpringBoard（桌面进程判定）
#import "CACFloatingShared.h"  // ★ v0.9.39：CACFloatAppIsFrontmost / CACFloatUprightAngle
#import <CoreLocation/CoreLocation.h>
#import <QuartzCore/QuartzCore.h>   // ★ v0.9.95：CAGradientLayer（流星雨）
#import <objc/message.h>    // objc_msgSend（锁屏检测里显式调用）
#include <stdarg.h>         // cacLog: 用 va_list/va_start/va_end 写拖动诊断日志

static NSString *const kCACDomain    = @"com.dev.callassiststatusbar";
static NSString *const kCACOriginKey = @"FloatTimeOrigin";

// 锁屏是否正在显示（与 CACWeatherLockScreenVisible 同一写法）。
// ★ v0.9.38 新增的原因：悬浮时间窗的层级抬到了 UIWindowLevelAlert+1（为了能收到触摸），
//   这就意味着它也会盖在锁屏上。锁屏本来就有大时钟，再叠一个悬浮时间窗是纯噪声，
//   所以锁屏期间一律隐藏。非 SpringBoard 进程里 SBLockScreenManager 不存在 → 返回 NO。
static BOOL CACFloatTimeLockScreenVisible(void) {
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

#pragma mark - 诊断日志 / 顶部安全线（★ v0.9.103）

/// 写一行 [ftime] 诊断日志。
/// 抽成 C 函数的原因：`CACFloatTimeWindow` 不是控制器，拿不到 `-cacLog:`，
/// 但「贴顶那一带的触摸到底进没进来」必须和控制器的日志落在同一条时间轴上。
static void CACFTLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [ftime] %@\n", [NSDate date], msg];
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

/// 顶部「状态栏 / 刘海」那条带子的下沿（点）。
///
/// ★ v0.9.103：挂件贴到最上面时，如果整颗压进这条带子，它会**藏进刘海后面** ——
///   刘海正中间那块没有可用显示区，屏幕上看不见；手指按上去又刚好落在刘海里，
///   于是表现就是「吸附在最上面以后点不动」。
///   定位时一律把挂件往下让到这条线以下：能贴着状态栏下沿（观感仍是「最上面」），
///   但绝不会整颗钻进刘海。只让开这一点，其余位置完全不受影响。
static CGFloat CACFloatTopGuard(UIWindow *win) {
    @try {
        CGFloat t = 0.0;
        if (win) t = win.safeAreaInsets.top;
        if (t < 20.0 && win.windowScene) {
            @try {
                if ([win.windowScene respondsToSelector:@selector(statusBarManager)]) {
                    UIStatusBarManager *m = win.windowScene.statusBarManager;
                    if (m) t = m.statusBarFrame.size.height;
                }
            } @catch (NSException *e) {}
        }
        if (t < 20.0) t = 44.0;      // 拿不到安全区时的经验值（刘海机 ≥44，无刘海 ≈20）
        return t;
    } @catch (NSException *e) {}
    return 44.0;
}

#pragma mark - 只吃自己那一块的窗口

@interface CACFloatTimeWindow : UIWindow
@property (nonatomic, weak) UIView *passView;    // 悬浮窗本体
@property (nonatomic, weak) UIView *passView2;   // ★ v0.9.92：停靠小图标
@end

@implementation CACFloatTimeWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    if (v == nil) return nil;
    UIView *p = v;
    while (p && p != _passView) p = p.superview;
    if (p == _passView) return v;
    p = v;
    while (p && p != _passView2) p = p.superview;
    if (p == _passView2) return v;

    // ★ v0.9.102：停靠小图标贴到「上边」时，整颗压在状态栏那条带子里（y ≈ 0…34），
    //   那块区域既是系统「点状态栏回顶」的判定区，图标本身又只有 34pt 高，
    //   手指稍有偏差就点空 —— 表现就是「吸到最上面以后点不动」。
    //   这里给它一条**向下的隐形点击裙边**：图标下沿再往下 26pt 内都算命中，
    //   返回 dock 本身，让它身上的 _dockTap / _dockPan 照常接管。
    //
    // ★ v0.9.103：判据从写死的 90pt 改成「状态栏下沿 + 46pt」，并在这一带留日志。
    //   留日志的原因：上一版靠猜「是不是被状态栏吃掉」，猜错就白改一轮。
    //   现在只要手指在贴顶这一带落空，日志里就有坐标 + 图标矩形 + 窗口矩形，
    //   下一轮直接看数据，不再靠猜。日志按 1 秒节流，不会把文件刷爆。
    CGFloat topGuard = CACFloatTopGuard(self);
    UIView *dock = _passView2;
    if (dock && !dock.hidden && dock.window == self) {
        CGRect r = [dock convertRect:dock.bounds toView:self];
        if (CGRectGetMinY(r) < topGuard + 46.0) {
            CGRect hit = CGRectInset(r, -10.0, -6.0);
            hit.size.height += 26.0;        // 只往下多给，避免把上面的状态栏区域也吞掉
            if (CGRectContainsPoint(hit, point)) {
                static CFTimeInterval sLastHitLog = 0;
                CFTimeInterval now = CFAbsoluteTimeGetCurrent();
                if (now - sLastHitLog > 1.0) {
                    sLastHitLog = now;
                    CACFTLog(@"hitTest 贴顶命中 pt=(%.0f,%.0f) 图标=%@", point.x, point.y,
                             NSStringFromCGRect(r));
                }
                return dock;
            }
            // 落空、而且手指就在图标附近 → 记一笔（这正是「点不动」的第一现场）
            if (CGRectContainsPoint(CGRectInset(r, -40.0, -40.0), point)) {
                static CFTimeInterval sLastMissLog = 0;
                CFTimeInterval now = CFAbsoluteTimeGetCurrent();
                if (now - sLastMissLog > 1.0) {
                    sLastMissLog = now;
                    CACFTLog(@"hitTest 贴顶落空 pt=(%.0f,%.0f) 图标=%@ 安全区顶=%.0f 窗口=%@",
                             point.x, point.y, NSStringFromCGRect(r), topGuard,
                             NSStringFromCGRect(self.bounds));
                }
            }
        }
    }
    return nil;
}
@end

#pragma mark - ★ v0.9.98：停靠小图标的「动画主题」

/// 主题只决定「画什么」，与时间文字无关。数值会落盘（timeFloatDockTheme），
/// **只能往后追加**，否则老配置会串主题。
typedef NS_ENUM(NSInteger, CACDockTheme) {
    CACDockThemeEye    = 0,   // 小眼睛（默认，沿用整套眼球动效）
    CACDockThemeShip   = 1,   // 星舰
    CACDockThemeCat    = 2,   // 猫咪
    CACDockThemeRobot  = 3,   // 机器人
    CACDockThemeMedusa = 4,   // 水母
    CACDockThemeGhost  = 5,   // 幽灵
    CACDockThemeHeart  = 6,   // 爱心
    CACDockThemeNeon   = 7,   // 霓虹（原眼动特效升级为完整主题）
    CACDockThemeJelly  = 8,   // 果冻（原眼动特效升级为完整主题）
    CACDockThemeAurora = 9,   // 极光：流动极光背景（非左右双图标）
    CACDockThemeGalaxy = 10,  // 星河：漂浮星点背景（非左右双图标）
    CACDockThemePulse  = 11,  // 脉冲：中央呼吸光球（非左右双图标）
    // ★ v0.9.102：4 个「玩」主题。依然**只能往后追加**，老配置才不会串。
    CACDockThemeRunner = 12,  // 小人：火柴人沿胶囊底边跑动 + 起跳翻跟头
    CACDockThemeBounce = 13,  // 弹球：小球来回弹跳 + 触底压扁 + 光晕
    CACDockThemeFirefly= 14,  // 萤火：六只萤火虫随机游走 + 明灭呼吸
    CACDockThemeRain   = 15,  // 雨夜：斜雨落下 + 偶尔一道闪电
};

static UIColor *CACClr(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

/// 每个主题 3 套配色；palette 越界一律夹回 0。
static UIColor *CACThemeAccent(NSInteger theme, NSInteger palette) {
    NSInteger i = palette;
    if (i < 0) i = 0;
    if (i > 2) i = 2;
    switch (theme) {
        case CACDockThemeShip:
            return @[CACClr(0.42, 0.78, 1.00, 1.0),
                     CACClr(0.30, 0.95, 0.78, 1.0),
                     CACClr(1.00, 0.72, 0.26, 1.0)][(NSUInteger)i];
        case CACDockThemeCat:
            return @[CACClr(0.96, 0.62, 0.26, 1.0),
                     CACClr(0.55, 0.62, 0.74, 1.0),
                     CACClr(0.32, 0.29, 0.34, 1.0)][(NSUInteger)i];
        case CACDockThemeRobot:
            return @[CACClr(0.20, 0.92, 1.00, 1.0),
                     CACClr(0.42, 1.00, 0.45, 1.0),
                     CACClr(1.00, 0.34, 0.34, 1.0)][(NSUInteger)i];
        case CACDockThemeMedusa:
            return @[CACClr(1.00, 0.48, 0.78, 1.0),
                     CACClr(0.35, 0.90, 0.92, 1.0),
                     CACClr(0.62, 0.45, 1.00, 1.0)][(NSUInteger)i];
        case CACDockThemeGhost:
            return @[CACClr(0.92, 0.96, 1.00, 1.0),
                     CACClr(0.55, 0.95, 0.92, 1.0),
                     CACClr(1.00, 0.62, 0.82, 1.0)][(NSUInteger)i];
        case CACDockThemeHeart:
            return @[CACClr(1.00, 0.20, 0.32, 1.0),
                     CACClr(1.00, 0.52, 0.62, 1.0),
                     CACClr(0.70, 0.34, 1.00, 1.0)][(NSUInteger)i];
        case CACDockThemeNeon:   return @[CACClr(0.25, 0.95, 1.00, 1.0),
                     CACClr(1.00, 0.16, 0.86, 1.0),
                     CACClr(1.00, 0.82, 0.18, 1.0)][(NSUInteger)i];
        case CACDockThemeJelly:  return @[CACClr(1.00, 0.72, 0.32, 1.0),
                     CACClr(0.40, 0.90, 0.55, 1.0),
                     CACClr(1.00, 0.45, 0.55, 1.0)][(NSUInteger)i];
        case CACDockThemeAurora: return @[CACClr(0.30, 1.00, 0.75, 1.0),
                     CACClr(0.35, 0.95, 0.55, 1.0),
                     CACClr(0.45, 0.80, 1.00, 1.0)][(NSUInteger)i];
        case CACDockThemeGalaxy: return @[CACClr(0.70, 0.80, 1.00, 1.0),
                     CACClr(0.85, 0.60, 1.00, 1.0),
                     CACClr(0.55, 0.95, 0.85, 1.0)][(NSUInteger)i];
        case CACDockThemePulse:  return @[CACClr(1.00, 0.45, 0.85, 1.0),
                     CACClr(0.95, 0.35, 0.55, 1.0),
                     CACClr(0.75, 0.40, 1.00, 1.0)][(NSUInteger)i];
        case CACDockThemeRunner: return @[CACClr(1.00, 0.76, 0.30, 1.0),
                     CACClr(0.36, 0.78, 1.00, 1.0),
                     CACClr(0.61, 1.00, 0.42, 1.0)][(NSUInteger)i];
        case CACDockThemeBounce: return @[CACClr(0.31, 0.89, 1.00, 1.0),
                     CACClr(1.00, 0.36, 0.85, 1.0),
                     CACClr(0.65, 1.00, 0.31, 1.0)][(NSUInteger)i];
        case CACDockThemeFirefly:return @[CACClr(0.78, 1.00, 0.36, 1.0),
                     CACClr(0.42, 1.00, 0.72, 1.0),
                     CACClr(1.00, 0.84, 0.36, 1.0)][(NSUInteger)i];
        case CACDockThemeRain:   return @[CACClr(0.56, 0.78, 1.00, 1.0),
                     CACClr(0.37, 0.88, 0.82, 1.0),
                     CACClr(0.69, 0.55, 1.00, 1.0)][(NSUInteger)i];
        default:
            return [UIColor whiteColor];
    }
}

/// 停靠图标里「左边 / 右边」那一枚造型。只负责画形状 + 自己的循环动画，
/// 不碰胶囊、不碰时间文字、不碰窗口几何 —— 出问题最多是「不好看」，不会把整个挂件带走。
/// ★ 稳定性约定（v0.9.98）：
///   ① 每次 rebuild 先 removeAllAnimations + 清空 sublayers，绝不叠加；
///   ② 只用 opacity / position / transform.scale / transform.rotation.z，不用渐变类型；
///   ③ **不设置 CAKeyframeAnimation.timingFunctions**（数量写错会让 CA 抛异常，
///      而动画跑在 SpringBoard 里没人接，直接崩）；
///   ④ 所有 duration 有下限，速度倍率夹在 0.3~3.0。
@interface CACDockGlyphView : UIView
@property (nonatomic, assign) NSInteger theme;
@property (nonatomic, assign) NSInteger palette;
@property (nonatomic, assign) CGFloat   speed;
@property (nonatomic, assign) CGFloat   glyphSize;
- (void)rebuild;
@end

@implementation CACDockGlyphView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        self.clipsToBounds = NO;
        _theme = CACDockThemeEye;
        _palette = 0;
        _speed = 1.0;
        _glyphSize = 16.0;
    }
    return self;
}

- (UIColor *)accent { return CACThemeAccent(self.theme, self.palette); }

- (CGFloat)sp {
    CGFloat v = self.speed;
    if (v < 0.3) v = 0.3;
    if (v > 3.0) v = 3.0;
    return v;
}

- (CFTimeInterval)dur:(CGFloat)base {
    CGFloat sp = [self sp];
    CGFloat d = base / sp;
    return (d < 0.30) ? 0.30 : d;
}

/// 形状层：path 用 0~s 的坐标，frame 铺满整块
- (CAShapeLayer *)shape:(UIBezierPath *)path fill:(UIColor *)fill stroke:(UIColor *)stroke width:(CGFloat)w {
    CGFloat s = self.glyphSize;
    CAShapeLayer *l = [CAShapeLayer layer];
    l.frame = CGRectMake(0, 0, s, s);
    l.path = path.CGPath;
    l.fillColor = fill ? fill.CGColor : [UIColor clearColor].CGColor;
    l.strokeColor = stroke ? stroke.CGColor : [UIColor clearColor].CGColor;
    l.lineWidth = w;
    l.lineCap = kCALineCapRound;
    l.lineJoin = kCALineJoinRound;
    [self.layer addSublayer:l];
    return l;
}

- (CALayer *)round:(CGRect)frame color:(UIColor *)c radius:(CGFloat)r {
    CALayer *l = [CALayer layer];
    l.frame = frame;
    l.backgroundColor = c.CGColor;
    l.cornerRadius = r;
    [self.layer addSublayer:l];
    return l;
}

- (void)rebuild {
    @try {
        [self.layer removeAllAnimations];
        for (CALayer *l in [self.layer.sublayers copy]) [l removeFromSuperlayer];
        CGFloat s = self.glyphSize;
        if (s < 8.0) s = 8.0;
        if (s > 30.0) s = 30.0;
        _glyphSize = s;
        switch (self.theme) {
            case CACDockThemeShip:   [self buildShip:s];   break;
            case CACDockThemeCat:    [self buildCat:s];    break;
            case CACDockThemeRobot:  [self buildRobot:s];  break;
            case CACDockThemeMedusa: [self buildMedusa:s]; break;
            case CACDockThemeGhost:  [self buildGhost:s];  break;
            case CACDockThemeHeart:  [self buildHeart:s];  break;
            default: break;   // 小眼睛由 CACFloatTime 自己那两枚眼睛负责
        }
    } @catch (NSException *e) {}
}

#pragma mark 星舰

- (void)buildShip:(CGFloat)s {
    CFTimeInterval now = CACurrentMediaTime();
    UIColor *accent = [self accent];

    // 机翼（大三角）
    UIBezierPath *wing = [UIBezierPath bezierPath];
    [wing moveToPoint:CGPointMake(s * 0.50, s * 0.52)];
    [wing addLineToPoint:CGPointMake(s * 0.04, s * 0.90)];
    [wing addLineToPoint:CGPointMake(s * 0.50, s * 0.80)];
    [wing addLineToPoint:CGPointMake(s * 0.96, s * 0.90)];
    [wing closePath];
    [self shape:wing fill:[accent colorWithAlphaComponent:0.85] stroke:nil width:0];

    // 机身
    UIBezierPath *hull = [UIBezierPath bezierPath];
    [hull moveToPoint:CGPointMake(s * 0.50, s * 0.03)];
    [hull addLineToPoint:CGPointMake(s * 0.82, s * 0.82)];
    [hull addLineToPoint:CGPointMake(s * 0.18, s * 0.82)];
    [hull closePath];
    [self shape:hull fill:CACClr(0.93, 0.96, 1.00, 1.0) stroke:nil width:0];

    // 座舱
    [self round:CGRectMake(s * 0.39, s * 0.34, s * 0.22, s * 0.22) color:accent radius:s * 0.11];

    // 尾焰
    CALayer *flame = [self round:CGRectMake(s * 0.42, s * 0.80, s * 0.16, s * 0.20)
                           color:CACClr(1.0, 0.72, 0.26, 0.92) radius:s * 0.08];
    CABasicAnimation *fo = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fo.fromValue = @0.40;
    fo.toValue   = @1.00;
    fo.duration  = [self dur:0.34];
    fo.autoreverses = YES;
    fo.repeatCount = HUGE_VALF;
    fo.removedOnCompletion = NO;
    [flame addAnimation:fo forKey:@"cacShipFlame"];

    // 整架上下轻浮
    CABasicAnimation *bob = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    bob.fromValue = @(-0.7);
    bob.toValue   = @(0.9);
    bob.duration  = [self dur:0.9];
    bob.autoreverses = YES;
    bob.repeatCount = HUGE_VALF;
    bob.beginTime = now;
    bob.removedOnCompletion = NO;
    [self.layer addAnimation:bob forKey:@"cacShipBob"];
}

#pragma mark 猫咪

- (void)buildCat:(CGFloat)s {
    UIColor *fur = [self accent];

    // 耳朵（画在脸后面）
    for (NSInteger i = 0; i < 2; i++) {
        CGFloat cx = (i == 0) ? s * 0.28 : s * 0.72;
        UIBezierPath *ear = [UIBezierPath bezierPath];
        [ear moveToPoint:CGPointMake(cx - s * 0.16, s * 0.34)];
        [ear addLineToPoint:CGPointMake(cx, s * 0.05)];
        [ear addLineToPoint:CGPointMake(cx + s * 0.16, s * 0.34)];
        [ear closePath];
        [self shape:ear fill:[fur colorWithAlphaComponent:0.95] stroke:nil width:0];
    }

    // 脸
    [self round:CGRectMake(s * 0.08, s * 0.18, s * 0.84, s * 0.76)
          color:fur radius:s * 0.38];

    // 眼睛（眼白 + 竖瞳），眨眼时一起压扁
    NSMutableArray<CALayer *> *eyes = [NSMutableArray array];
    for (NSInteger i = 0; i < 2; i++) {
        CGFloat cx = (i == 0) ? s * 0.35 : s * 0.65;
        CALayer *white = [self round:CGRectMake(cx - s * 0.105, s * 0.42, s * 0.21, s * 0.21)
                               color:[UIColor whiteColor] radius:s * 0.105];
        CALayer *pupil = [self round:CGRectMake(cx - s * 0.035, s * 0.44, s * 0.07, s * 0.17)
                               color:CACClr(0.08, 0.06, 0.10, 1.0) radius:s * 0.035];
        [eyes addObject:white];
        [eyes addObject:pupil];
    }

    // 鼻子
    UIBezierPath *nose = [UIBezierPath bezierPath];
    [nose moveToPoint:CGPointMake(s * 0.46, s * 0.66)];
    [nose addLineToPoint:CGPointMake(s * 0.54, s * 0.66)];
    [nose addLineToPoint:CGPointMake(s * 0.50, s * 0.72)];
    [nose closePath];
    [self shape:nose fill:CACClr(1.0, 0.55, 0.62, 1.0) stroke:nil width:0];

    // 胡须（左右各两条）
    for (NSInteger side = 0; side < 2; side++) {
        CGFloat dir = (side == 0) ? -1.0 : 1.0;
        CGFloat x0 = s * 0.50 + dir * s * 0.10;
        for (NSInteger k = 0; k < 2; k++) {
            CGFloat y = s * (0.66 + 0.07 * (CGFloat)k);
            UIBezierPath *w = [UIBezierPath bezierPath];
            [w moveToPoint:CGPointMake(x0, y)];
            [w addLineToPoint:CGPointMake(x0 + dir * s * 0.36, y - s * 0.05 + s * 0.10 * (CGFloat)k)];
            [self shape:w fill:nil stroke:CACClr(1.0, 1.0, 1.0, 0.55)
                   width:MAX(0.7, s * 0.035)];
        }
    }

    // 眨眼：整组眼睛压扁到 10%
    CAKeyframeAnimation *blink = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.y"];
    blink.values = @[@1.0, @1.0, @0.10, @1.0, @1.0];
    blink.keyTimes = @[@0.0, @0.86, @0.90, @0.94, @1.0];
    blink.duration = [self dur:3.6];
    blink.repeatCount = HUGE_VALF;
    blink.removedOnCompletion = NO;
    for (CALayer *e in eyes) [e addAnimation:blink forKey:@"cacCatBlink"];
}

#pragma mark 机器人

- (void)buildRobot:(CGFloat)s {
    CFTimeInterval now = CACurrentMediaTime();
    UIColor *accent = [self accent];
    UIColor *shell = CACClr(0.74, 0.80, 0.88, 1.0);

    // 天线
    UIBezierPath *ant = [UIBezierPath bezierPath];
    [ant moveToPoint:CGPointMake(s * 0.50, s * 0.18)];
    [ant addLineToPoint:CGPointMake(s * 0.50, s * 0.05)];
    [self shape:ant fill:nil stroke:shell width:MAX(1.0, s * 0.045)];

    // 天线灯泡（呼吸）
    CALayer *bulb = [self round:CGRectMake(s * 0.44, s * 0.00, s * 0.12, s * 0.12)
                          color:accent radius:s * 0.06];
    CABasicAnimation *bo = [CABasicAnimation animationWithKeyPath:@"opacity"];
    bo.fromValue = @0.25;
    bo.toValue   = @1.00;
    bo.duration  = [self dur:0.8];
    bo.autoreverses = YES;
    bo.repeatCount = HUGE_VALF;
    bo.beginTime = now;
    bo.removedOnCompletion = NO;
    [bulb addAnimation:bo forKey:@"cacRobotBulb"];

    // 头
    CALayer *head = [self round:CGRectMake(s * 0.10, s * 0.18, s * 0.80, s * 0.70)
                          color:CACClr(0.14, 0.17, 0.22, 0.96) radius:s * 0.12];
    head.borderWidth = MAX(0.8, s * 0.035);
    head.borderColor = [shell colorWithAlphaComponent:0.65].CGColor;

    // 两只 LED 眼
    for (NSInteger i = 0; i < 2; i++) {
        CGFloat cx = (i == 0) ? s * 0.34 : s * 0.66;
        CALayer *led = [self round:CGRectMake(cx - s * 0.09, s * 0.40, s * 0.18, s * 0.18)
                             color:accent radius:s * 0.05];
        CABasicAnimation *lp = [CABasicAnimation animationWithKeyPath:@"opacity"];
        lp.fromValue = @0.55;
        lp.toValue   = @1.00;
        lp.duration  = [self dur:1.1];
        lp.autoreverses = YES;
        lp.repeatCount = HUGE_VALF;
        lp.beginTime = now + 0.15 * (CGFloat)i;
        lp.removedOnCompletion = NO;
        [led addAnimation:lp forKey:@"cacRobotLed"];
    }

    // 扫描线（只在头部范围内上下走）
    CALayer *scan = [self round:CGRectMake(s * 0.16, s * 0.26, s * 0.68, MAX(1.0, s * 0.045))
                          color:[accent colorWithAlphaComponent:0.80] radius:MAX(0.5, s * 0.022)];
    CABasicAnimation *sy = [CABasicAnimation animationWithKeyPath:@"position.y"];
    sy.fromValue = @(s * 0.26);
    sy.toValue   = @(s * 0.80);
    sy.duration  = [self dur:1.6];
    sy.autoreverses = YES;
    sy.repeatCount = HUGE_VALF;
    sy.removedOnCompletion = NO;
    [scan addAnimation:sy forKey:@"cacRobotScan"];

    // 嘴：三条竖栅
    for (NSInteger i = 0; i < 3; i++) {
        CGFloat x = s * (0.40 + 0.10 * (CGFloat)i);
        UIBezierPath *m = [UIBezierPath bezierPath];
        [m moveToPoint:CGPointMake(x, s * 0.68)];
        [m addLineToPoint:CGPointMake(x, s * 0.78)];
        [self shape:m fill:nil stroke:[shell colorWithAlphaComponent:0.75]
               width:MAX(0.8, s * 0.04)];
    }
}

#pragma mark 水母

- (void)buildMedusa:(CGFloat)s {
    CFTimeInterval now = CACurrentMediaTime();
    UIColor *accent = [self accent];

    // 触手（画在伞盖后面）
    for (NSInteger i = 0; i < 4; i++) {
        CGFloat x = s * (0.28 + 0.15 * (CGFloat)i);
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(x, s * 0.56)];
        [p addCurveToPoint:CGPointMake(x + s * 0.05, s * 0.94)
             controlPoint1:CGPointMake(x - s * 0.10, s * 0.70)
             controlPoint2:CGPointMake(x + s * 0.12, s * 0.82)];
        CAShapeLayer *l = [self shape:p fill:nil
                               stroke:[accent colorWithAlphaComponent:0.72]
                                width:MAX(0.9, s * 0.05)];
        CABasicAnimation *sw = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        sw.fromValue = @(-0.13);
        sw.toValue   = @(0.13);
        sw.duration  = [self dur:1.4];
        sw.autoreverses = YES;
        sw.repeatCount = HUGE_VALF;
        sw.beginTime = now + 0.18 * (CGFloat)i;
        sw.removedOnCompletion = NO;
        [l addAnimation:sw forKey:@"cacMedusaTentacle"];
    }

    // 伞盖
    UIBezierPath *cap = [UIBezierPath bezierPath];
    [cap moveToPoint:CGPointMake(s * 0.09, s * 0.56)];
    [cap addCurveToPoint:CGPointMake(s * 0.91, s * 0.56)
           controlPoint1:CGPointMake(s * 0.09, s * 0.04)
           controlPoint2:CGPointMake(s * 0.91, s * 0.04)];
    [cap closePath];
    CAShapeLayer *capL = [self shape:cap fill:[accent colorWithAlphaComponent:0.90] stroke:nil width:0];

    // 伞盖呼吸
    CABasicAnimation *br = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
    br.fromValue = @0.92;
    br.toValue   = @1.06;
    br.duration  = [self dur:1.5];
    br.autoreverses = YES;
    br.repeatCount = HUGE_VALF;
    br.removedOnCompletion = NO;
    [capL addAnimation:br forKey:@"cacMedusaBreathe"];
}

#pragma mark 幽灵

- (void)buildGhost:(CGFloat)s {
    UIColor *body = [self accent];

    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(s * 0.14, s * 0.78)];
    [p addLineToPoint:CGPointMake(s * 0.14, s * 0.46)];
    [p addCurveToPoint:CGPointMake(s * 0.86, s * 0.46)
          controlPoint1:CGPointMake(s * 0.14, s * 0.04)
          controlPoint2:CGPointMake(s * 0.86, s * 0.04)];
    [p addLineToPoint:CGPointMake(s * 0.86, s * 0.78)];
    [p addCurveToPoint:CGPointMake(s * 0.62, s * 0.78)
          controlPoint1:CGPointMake(s * 0.80, s * 0.94)
          controlPoint2:CGPointMake(s * 0.68, s * 0.94)];
    [p addCurveToPoint:CGPointMake(s * 0.38, s * 0.78)
          controlPoint1:CGPointMake(s * 0.56, s * 0.94)
          controlPoint2:CGPointMake(s * 0.44, s * 0.94)];
    [p addCurveToPoint:CGPointMake(s * 0.14, s * 0.78)
          controlPoint1:CGPointMake(s * 0.32, s * 0.94)
          controlPoint2:CGPointMake(s * 0.20, s * 0.94)];
    [p closePath];
    [self shape:p fill:[body colorWithAlphaComponent:0.94] stroke:nil width:0];

    // 眼睛 + 嘴
    for (NSInteger i = 0; i < 2; i++) {
        CGFloat cx = (i == 0) ? s * 0.36 : s * 0.64;
        [self round:CGRectMake(cx - s * 0.055, s * 0.42, s * 0.11, s * 0.14)
              color:CACClr(0.10, 0.09, 0.16, 0.92) radius:s * 0.055];
    }
    [self round:CGRectMake(s * 0.46, s * 0.62, s * 0.08, s * 0.08)
          color:CACClr(0.10, 0.09, 0.16, 0.75) radius:s * 0.04];

    // 上下漂浮
    CABasicAnimation *fl = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    fl.fromValue = @(-s * 0.06);
    fl.toValue   = @(s * 0.06);
    fl.duration  = [self dur:1.8];
    fl.autoreverses = YES;
    fl.repeatCount = HUGE_VALF;
    fl.removedOnCompletion = NO;
    [self.layer addAnimation:fl forKey:@"cacGhostFloat"];

    // 身体透明度呼吸（半透明幽灵感）
    CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
    op.fromValue = @0.80;
    op.toValue   = @1.00;
    op.duration  = [self dur:1.2];
    op.autoreverses = YES;
    op.repeatCount = HUGE_VALF;
    op.removedOnCompletion = NO;
    [self.layer addAnimation:op forKey:@"cacGhostFade"];
}

#pragma mark 爱心

- (void)buildHeart:(CGFloat)s {
    UIColor *c = [self accent];

    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(s * 0.50, s * 0.88)];
    [p addCurveToPoint:CGPointMake(s * 0.08, s * 0.34)
          controlPoint1:CGPointMake(s * 0.22, s * 0.74)
          controlPoint2:CGPointMake(s * 0.08, s * 0.54)];
    [p addCurveToPoint:CGPointMake(s * 0.50, s * 0.30)
          controlPoint1:CGPointMake(s * 0.08, s * 0.10)
          controlPoint2:CGPointMake(s * 0.36, s * 0.10)];
    [p addCurveToPoint:CGPointMake(s * 0.92, s * 0.34)
          controlPoint1:CGPointMake(s * 0.64, s * 0.10)
          controlPoint2:CGPointMake(s * 0.92, s * 0.10)];
    [p addCurveToPoint:CGPointMake(s * 0.50, s * 0.88)
          controlPoint1:CGPointMake(s * 0.92, s * 0.54)
          controlPoint2:CGPointMake(s * 0.78, s * 0.74)];
    [p closePath];
    CAShapeLayer *heart = [self shape:p fill:c stroke:nil width:0];

    // 双拍心跳：咚—咚——（第 4 个值是小回弹）
    CAKeyframeAnimation *beat = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    beat.values = @[@1.00, @1.14, @1.00, @1.07, @1.00];
    beat.keyTimes = @[@0.0, @0.10, @0.26, @0.36, @0.54];
    beat.duration = [self dur:1.4];
    beat.repeatCount = HUGE_VALF;
    beat.removedOnCompletion = NO;
    [heart addAnimation:beat forKey:@"cacHeartBeat"];
}

@end

#pragma mark - 悬浮时间窗

/// ★ v0.9.96：停靠小图标「眼睛动效」预设。用户在设置里选，`timeFloatEyeStyle` 存的就是这个值。
///   数值顺序 = 设置里的排列顺序，**不要插在中间**（老配置会错位）。
typedef NS_ENUM(NSInteger, CACDockEyeStyle) {
    CACDockEyeStyleLively = 0,   // 灵动：瞳孔随机游走 + 偶尔眨眼（默认）
    CACDockEyeStyleGaze   = 1,   // 凝视：瞳孔只在中间小幅呼吸式偏移，不眨眼
    CACDockEyeStyleBlink  = 2,   // 眨眼：瞳孔不动，眨得勤
    CACDockEyeStylePulse  = 3,   // 好奇：瞳孔一放一收（像在盯着你看）+ 偶尔眨眼
    CACDockEyeStyleOff    = 4,   // 关闭：完全静止（省电）
    // ★ v0.9.97：新增 5 个动画主题。**数值只能往后追加** ——
    //   这些值会落盘成 timeFloatEyeStyle，插在中间会让老配置全部错位。
    CACDockEyeStyleStarlight = 5,   // 星光：星点闪烁 + 瞳孔缓慢扫视
    CACDockEyeStyleHeartbeat = 6,   // 心跳：粉红双拍呼吸 + 瞳孔随节拍轻缩
    CACDockEyeStyleWave      = 7,   // 波浪：青波横向流动 + 瞳孔随波左右漂
    CACDockEyeStyleNeon      = 8,   // 霓虹：描边 / 瞳孔循环变色 + 呼吸
    CACDockEyeStyleJelly     = 9,   // 果冻：柔光弹跳 + 瞳孔 Q 弹
};

/// ★ v0.9.38：拖动诊断日志。声明必须放在 @implementation 之前
///（cacPan: 里要用它，而它定义在本文件靠后的位置；Theos 默认 -Werror，看不到声明会直接报错）。
@interface CACFloatTime ()
- (void)cacLog:(NSString *)fmt, ...;
- (void)cacStartMeteors;          // ★ v0.9.95：建胶囊背景流星雨（定义在文件后段，必须先声明）
- (void)cacUpdateDockLabel;
- (void)cacRestartEyeTimer;       // ★ v0.9.96：按「动效 + 速度」重建眨眼定时器
- (void)cacApplyDockTheme;        // ★ v0.9.97：按主题给胶囊 / 描边 / 瞳孔上色
- (void)cacAddThemeFX;            // ★ v0.9.97：给胶囊背景加主题特效（星光 / 心跳 / 波 / 霓虹 / 果冻）
- (void)cacApplyFxStyle:(CACDockEyeStyle)style width:(CGFloat)W height:(CGFloat)H now:(CFTimeInterval)now;   // ★ v0.9.100：画单个特效（可多次调用叠加）
- (void)cacApplyThemeViews;       // ★ v0.9.98：按主题切换「眼睛 / 造型」
- (void)cacAddGlyphThemeFXWithSize:(CGFloat)W height:(CGFloat)H now:(CFTimeInterval)now;
- (CGFloat)cacSpeedForTheme;
- (NSInteger)cacPaletteForTheme;
@end

@implementation CACFloatTime {
    CACFloatTimeWindow *_win;
    UIView            *_box;
    CACTimeCanvas      *_canvas;     // 时间画布（复用 TTT 管线）
    UIPanGestureRecognizer *_pan;
    UITapGestureRecognizer *_tripleTap;  // ★ v0.9.41：三击关闭悬浮窗
    CGPoint           _savedCenter;  // 归一化坐标比例（0..1）
    BOOL              _hasSaved;
    // ★ v0.9.38：拖动进行中。拖动期间 update 只刷内容、**绝不重定位**，
    //   否则每拍都按预设位置回写 center，手指刚拖出来的位置会被打回去（=「拖不动」）。
    BOOL              _dragging;

    // 偏好缓存
    BOOL     _on;          // 悬浮时间窗模式总开关
    BOOL     _lock;        // 位置锁定
    CGFloat  _fontSize;    // 时间字号（baseSize）
    BOOL     _bg;          // 半透明背景
    CGFloat  _radius;      // 圆角
    NSInteger _posH;       // 0左 1中 2右
    NSInteger _posV;       // 0顶 1中 2底
    CGFloat  _marginX;
    CGFloat  _marginY;
    CGFloat  _boxW;        // 固定宽（0=自适应）
    NSInteger _prevPosH;
    NSInteger _prevPosV;

    // ★ v0.9.39
    BOOL     _hideInApp;   // 仅在桌面显示（前台有 App 就藏起来）
    BOOL     _landscape;   // 横屏显示模式（内容跟随设备物理方向旋转，保持相对用户正立）
    CGFloat  _rotAngle;    // 实际补偿角（0 / ±90°）：定位与夹边界时用来换宽高
    // ★ v0.9.91：手动角度校正（-1 = 自动）。自动角度在某些姿势下仍差 90° 时，
    //   用户在设置里直接指定 0 / 90 / 180 / 270，配合「横屏显示模式」使用。
    NSInteger _rotateDeg;

    // ★ v0.9.41
    BOOL     _tripleTapClose;  // 三击悬浮窗 = 关闭它（默认开）
    BOOL     _closedByTap;     // 已被三击关闭（内存态：respring 或总开关关一下再开即恢复）

    // ★ v0.9.54：四击关闭「悬浮时间窗模式」总开关
    UITapGestureRecognizer *_quadTap;     // 四击手势
    BOOL     _quadTapClose;  // 四击 = 关闭「悬浮时间窗模式」（默认关）

    // ★ v0.9.87：双指缩放字号
    UIPinchGestureRecognizer *_pinch;
    CGFloat      _pinchStartFont;   // 起手时的字号（缩放按「相对倍率」算，不累乘）
    NSTimeInterval _lastPinchApply; // 缩放重排节流（20fps 上限）

    // ★ v0.9.92：双击停靠小图标（仿 FV 悬浮视频靠边）
    BOOL        _dockEnabled;   // 「双击停靠小图标」开关
    NSInteger   _dockPos;       // 0=上 1=左 2=右 3=下 4=自由（数值顺序不能改，见 CACDockPos）
    BOOL        _docked;        // 当前是否已收起成小图标
    UIView     *_dockIcon;      // 小图标（挂在窗口层，不被 _box 裁切）
    UILabel    *_dockLabel;     // 图标中间的时间「HH:mm」
    UIView     *_dockEyeL;      // 左眼（白色眼白 + 瞳孔，带灵动动画）
    UIView     *_dockEyeR;      // 右眼
    UIView     *_dockPupilL;    // 左眼瞳孔（可在眼白内小幅滑动 / 配合眨眼）
    UIView     *_dockPupilR;    // 右眼瞳孔
    NSTimer    *_dockEyeTimer;  // 灵动眼动画定时器
    // ★ v0.9.98：动画主题（决定画什么）+ 每个主题自己的速度 / 配色。
    //   每个主题的参数互不影响 —— 切走再切回来还是上次那套值。
    NSInteger   _dockTheme;     // CACDockTheme
    CGFloat     _shipSpeed;     NSInteger _shipPalette;
    CGFloat     _catSpeed;      NSInteger _catPalette;
    CGFloat     _robotSpeed;    NSInteger _robotPalette;
    CGFloat     _medusaSpeed;   NSInteger _medusaPalette;
    CGFloat     _ghostFloat;    NSInteger _ghostPalette;
    CGFloat     _heartRate;     NSInteger _heartPalette;
    CGFloat     _neonSpeed;     NSInteger _neonPalette;
    CGFloat     _jellySpeed;    NSInteger _jellyPalette;
    CGFloat     _auroraSpeed;   NSInteger _auroraPalette;
    CGFloat     _galaxySpeed;   NSInteger _galaxyPalette;
    CGFloat     _pulseSpeed;    NSInteger _pulsePalette;
    CGFloat     _runnerSpeed;   NSInteger _runnerPalette;     // v0.9.102
    CGFloat     _bounceSpeed;   NSInteger _bouncePalette;
    CGFloat     _fireflySpeed;  NSInteger _fireflyPalette;
    CGFloat     _rainSpeed;     NSInteger _rainPalette;
    CACDockGlyphView *_glyphL;  // 非眼主题的左右两枚造型（眼主题时隐藏）
    CACDockGlyphView *_glyphR;

    NSInteger   _eyeStyle;      // ★ v0.9.96：眼睛动效（CACDockEyeStyle）
    NSInteger   _fxMask;        // ★ v0.9.100：叠加特效位掩码（1 心跳 / 2 波浪 / 4 霓虹 / 8 果冻）
    CGFloat     _eyeSpeed;      // ★ v0.9.96：动效速度倍率（0.3~3.0，1.0 为标准）
    CGFloat     _eyeSize;       // ★ v0.9.97：眼睛直径（8~26pt，默认 16）
    CGFloat     _blinkScale;    // ★ v0.9.97：眨眼压扁到的比例（0.03~0.60，默认 0.12）
    CGFloat     _blinkInterval;// ★ v0.9.97：眨眼间隔秒数（0.6~10，默认 2.1）
    UIView     *_dockSky;       // ★ v0.9.95：胶囊背景层（流星雨动画都画在这层里，自己裁圆角）
    CGFloat     _dockSkyW;      // 上一次排流星雨时的胶囊宽度（变了就重排）
    UITapGestureRecognizer *_doubleTap;  // 双击悬浮窗 → 停靠
    UITapGestureRecognizer *_dockTap;    // 点小图标 → 弹回悬浮窗
    UIPanGestureRecognizer *_dockPan;    // 拖小图标 → 松手吸附最近的边
    BOOL        _dockDragging;  // 拖动中：update 每拍别重定位
    CGFloat     _dockFrac;      // 沿边位置比例 0~1
    CGFloat     _dockFreeX;     // 自由模式：归一化坐标
    CGFloat     _dockFreeY;
}

+ (instancetype)shared {
    static CACFloatTime *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _posH = 1; _posV = 0; _prevPosH = -1; _prevPosV = -1;
        _marginX = 12.0; _marginY = 60.0; _fontSize = 16.0; _radius = 8.0;
        _bg = YES;
        // ★ v0.9.92：停靠小图标默认「自由」—— 双击后就地缩成小图标，
        //   不会突然跳到某条边；用户在设置里可以钉成 上/下/左/右。
        _dockPos = CACDockPosFree;
        _dockFrac = 0.5;
        _dockFreeX = -1.0; _dockFreeY = -1.0;
        // ★ v0.9.97：眼睛默认尺寸 / 眨眼幅度 / 频率 = 老版本的行为（16pt / 12% / 2.1s）
        _eyeSize = 16.0; _blinkScale = 0.12; _blinkInterval = 2.1;
        // ★ v0.9.98：主题默认「小眼睛」，各主题速度 1.0、配色 0
        _dockTheme = CACDockThemeEye;
        _shipSpeed = _catSpeed = _robotSpeed = _medusaSpeed = _heartRate = 1.0;
        _ghostFloat = 6.0;
        _shipPalette = _catPalette = _robotPalette = _medusaPalette = _ghostPalette = _heartPalette = 0;
        _neonPalette = _jellyPalette = _auroraPalette = _galaxyPalette = _pulsePalette = 0;
        _runnerPalette = _bouncePalette = _fireflyPalette = _rainPalette = 0;        // v0.9.102
        _neonSpeed = _jellySpeed = _auroraSpeed = _galaxySpeed = _pulseSpeed = 1.0;
        _runnerSpeed = _bounceSpeed = _fireflySpeed = _rainSpeed = 1.0;              // v0.9.102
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
        // ★ v0.9.46 诊断：盘里到底有没有存住位置（区分「没写进去」和「写了没读出来」）
        [self cacLog:@"loadOrigin raw=%@ hasSaved=%d center=%.4f,%.4f",
            (s ? s : @"(nil)"), _hasSaved, _savedCenter.x, _savedCenter.y];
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
    [CACFloatTime shared]->_hasSaved = NO;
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
    // ★ v0.9.38：只属于桌面进程（SpringBoard）。
    //   与天气窗（v0.9.37）同一个根因：tweak 也被注入到各前台 App，
    //   若 App 内也建一份悬浮时间窗，就会和 SpringBoard 那份**同屏叠成两层** ——
    //   拖动时移动的是压在下面那份看不见的窗、或上面那份移开后露出下面那份，
    //   表现正是「时间模块拖不动 / 拖了还在这儿」。
    if (!CACSharedProcessIsSpringBoard()) return;
    @try {
        UIWindowScene *ws = [self cacWindowScene];
        if (!ws) return;

        _win = [[CACFloatTimeWindow alloc] initWithWindowScene:ws];
        _win.frame = ws.coordinateSpace.bounds;
        // ★ v0.9.38：层级从 `UIWindowLevelStatusBar + 1`(1001) 抬到 Alert 之上。
        //   1001 在 SpringBoard 里会被更上层的系统/手势窗口压住 —— 表现是
        //   「模块画得出来（视觉在上面），但手指按上去收不到触摸（拖不动）」。
        //   本窗口只在「悬浮时间窗模式」开启时存在，且只在 _box 范围内吃触摸、
        //   其余全部穿透，所以抬高层级不会影响别处的点击。
        _win.windowLevel = UIWindowLevelAlert + 1;
        _win.backgroundColor = [UIColor clearColor];
        _win.rootViewController = [UIViewController new];
        // ★ v0.9.90：窗口 / 根视图尺寸对齐（根视图就是拖动手势的挂载点与夹边界来源，
        //   两者不同步就会出现「只能半屏拖动」）
        CACFloatFitWindow(_win);
        _win.hidden = NO;

        _box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 120, 30)];
        _box.clipsToBounds = YES;
        _box.userInteractionEnabled = YES;
        _win.passView = _box;
        [_win.rootViewController.view addSubview:_box];

        _canvas = [[CACTimeCanvas alloc] initWithFrame:_box.bounds];
        _canvas.userInteractionEnabled = NO;   // 画布不参与命中，触摸统一交给容器
        [_box addSubview:_canvas];

        // ★ v0.9.38：手势挂在**整屏容器**上而不是 _box 上（_box 是它的子视图）。
        //   窗口的 hitTest 已经把「_box 之外」全部判为穿透，所以挂在外层不会多拦截任何触摸；
        //   但即使 _box 的尺寸/层级在刷新中变化，手势也始终有效 —— 少一个失败路径。
        _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(cacPan:)];
        // ★ v0.9.87：拖动只认真单指 —— 否则双指缩放时 pan 也会跟着识别，
        //   缩放的同时窗口被拖走，手感会「一边放大一边乱跑」。
        _pan.maximumNumberOfTouches = 1;
        [_win.rootViewController.view addGestureRecognizer:_pan];

        // ★ v0.9.87：双指捏合 → 缩放悬浮时间窗（直接改字号 timeFloatFontSize）。
        //   手势和 _pan 一样挂在整屏容器上：窗口 hitTest 已经把 _box 之外的触摸判为穿透，
        //   所以两指落在悬浮窗上时才会识别，落到别处完全不影响系统手势。
        _pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(cacPinch:)];
        [_win.rootViewController.view addGestureRecognizer:_pinch];

        // ★ v0.9.41：三击 → 关闭当前悬浮窗。同样挂在整屏容器上（理由同 _pan），
        //   命中范围依旧只有 _box：窗口 hitTest 会把 _box 之外的触摸全部判为穿透。
        //   与拖动天然互斥：拖动有位移、三击是「原地快速点三下」，系统手势仲裁会各自判定。
        _tripleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacTripleTap:)];
        _tripleTap.numberOfTapsRequired    = 3;
        _tripleTap.numberOfTouchesRequired = 1;
        [_win.rootViewController.view addGestureRecognizer:_tripleTap];

        // ★ v0.9.54：四击 → 关闭「悬浮时间窗模式」总开关。
        _quadTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacQuadTap:)];
        _quadTap.numberOfTapsRequired    = 4;
        _quadTap.numberOfTouchesRequired = 1;
        [_win.rootViewController.view addGestureRecognizer:_quadTap];
        // 让三击依赖四击失败：四击发生时三击不会先触发，避免「四击先三击隐藏、再四击关模式」的错位。
        [_tripleTap requireGestureRecognizerToFail:_quadTap];

        // ★ v0.9.92：双击悬浮窗 → 收起成停靠小图标。
        //   ★ 顺序很关键：**必须让双击等三击失败**。否则用户连点三下关窗时，
        //     第二下就已经被双击识别 → 先收成小图标，第三下落到空处，「三击关闭」直接失效。
        _doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacDoubleTap:)];
        _doubleTap.numberOfTapsRequired    = 2;
        _doubleTap.numberOfTouchesRequired = 1;
        [_win.rootViewController.view addGestureRecognizer:_doubleTap];
        [_doubleTap requireGestureRecognizerToFail:_tripleTap];

        // ★ v0.9.92：停靠小图标。挂在**窗口层**（不是 _box）——
        //   _box 开了 clipsToBounds，贴边半隐藏时会被自己裁掉半颗。
        // ★ v0.9.93：停靠小图标重新设计 —— 「毛玻璃胶囊 + 时钟 emoji + 时分」。
        //
        //   旧版是一颗 78×32 的纯文字胶囊（只有「HH:mm」），在桌面上常常被误认成
        //   「一条黑杠」；横屏贴边时更是看不出它是什么。
        //   新版结构（尺寸由内容算，随字号自适应）：
        //
        //       ╭─────────────────╮
        //       │ 🕒  15:42       │   ← 高 34pt、圆角 = 高/2
        //       ╰─────────────────╯      emoji 16pt + 等宽数字 15.5pt 半粗
        //
        //   · 左侧 emoji 随**钟点**变化（🕐…🕛 / 半点 🕜…🕧），扫一眼就知道大概几点；
        //   · 右侧等宽数字保证每分钟宽度不跳（不会左右抖）；
        //   · 深色半透明 + 1px 高光描边 + 轻微投影，落在任何壁纸上都看得清；
        //   · 旋转（横屏）由 transform 负责，胶囊整体转正，文字不会被切。
        _dockIcon = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 78, 34)];
        _dockIcon.hidden = YES;
        _dockIcon.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.62];
        _dockIcon.layer.cornerRadius = 17.0;
        _dockIcon.clipsToBounds = NO;      // 留出投影
        _dockIcon.userInteractionEnabled = YES;
        _dockIcon.layer.borderWidth = 0.8;
        _dockIcon.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
        _dockIcon.layer.shadowColor = [UIColor blackColor].CGColor;
        _dockIcon.layer.shadowOpacity = 0.30f;
        _dockIcon.layer.shadowRadius = 5.0;
        _dockIcon.layer.shadowOffset = CGSizeMake(0, 2);
        [_win.rootViewController.view addSubview:_dockIcon];
        _win.passView2 = _dockIcon;

        // ★ v0.9.95：胶囊背景加「流星雨」。
        //   单独一层 _dockSky 垫在眼睛/文字下面，**自己 clipsToBounds 裁圆角** ——
        //   不能靠 _dockIcon 裁，因为它要留投影（clipsToBounds = NO），
        //   流星一旦飞出胶囊就会挂到屏幕上，那就成"漏电"了。
        _dockSky = [[UIView alloc] initWithFrame:_dockIcon.bounds];
        _dockSky.backgroundColor = [UIColor clearColor];
        _dockSky.userInteractionEnabled = NO;
        _dockSky.clipsToBounds = YES;
        _dockSky.layer.cornerRadius = 17.0;
        [_dockIcon addSubview:_dockSky];

        // ★ v0.9.94：左右各一只「灵动小眼睛」，中间是时间（见 cacMakeEye / cacTickEyes）。
        _dockEyeL = [self cacMakeEye];
        [_dockIcon addSubview:_dockEyeL];
        _dockPupilL = _dockEyeL.subviews.lastObject;
        _dockEyeR = [self cacMakeEye];
        [_dockIcon addSubview:_dockEyeR];
        _dockPupilR = _dockEyeR.subviews.lastObject;
        // ★ v0.9.98：非眼主题的左右两枚造型。挂在胶囊上（和时间文字同层），
        //   默认隐藏，由 cacApplyThemeViews 按主题切换。
        _glyphL = [[CACDockGlyphView alloc] initWithFrame:CGRectMake(0, 0, _eyeSize, _eyeSize)];
        _glyphL.hidden = YES;
        [_dockIcon addSubview:_glyphL];
        _glyphR = [[CACDockGlyphView alloc] initWithFrame:CGRectMake(0, 0, _eyeSize, _eyeSize)];
        _glyphR.hidden = YES;
        [_dockIcon addSubview:_glyphR];

        [self cacApplyDockTheme];    // ★ v0.9.97：按主题上色（默认 = 原来的深灰胶囊）
        [self cacApplyThemeViews];   // ★ v0.9.98：眼睛 / 造型二选一显示
        [self cacRestartEyeTimer];   // ★ v0.9.96：间隔由「动效 + 速度」决定

        _dockLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 48, 34)];
        _dockLabel.textAlignment = NSTextAlignmentLeft;
        _dockLabel.textColor = [UIColor whiteColor];
        _dockLabel.font = [UIFont monospacedDigitSystemFontOfSize:15.5 weight:UIFontWeightSemibold];
        _dockLabel.adjustsFontSizeToFitWidth = YES;
        _dockLabel.minimumScaleFactor = 0.6;
        _dockLabel.numberOfLines = 1;
        [_dockIcon addSubview:_dockLabel];

        _dockTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cacDockTap:)];
        [_dockIcon addGestureRecognizer:_dockTap];
        [self cacStartMeteors];      // ★ v0.9.95：先按初始宽度排一次，宽度变化时 cacUpdateDockLabel 会重排

        _dockPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(cacDockPan:)];
        _dockPan.minimumNumberOfTouches = 1;
        _dockPan.maximumNumberOfTouches = 1;
        [_dockIcon addGestureRecognizer:_dockPan];
        // 拖动先失败才判定点击：手指挪了一点点不会被误当成「展开」
        [_dockTap requireGestureRecognizerToFail:_dockPan];

        // 贴边半隐藏时有一半在窗口外 —— 宿主绝不能裁切
        _win.rootViewController.view.clipsToBounds = NO;

        // ★ v0.9.39：设备方向一变立刻重排（否则最多要等下一个 1s tick，看着像没跟上）。
        //   先 remove 再 add：窗口可能被拆掉重建，避免观察者越挂越多（self 是单例，不会泄漏）。
        CACFloatEnsureOrientationNotifications();
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:UIDeviceOrientationDidChangeNotification
                                                      object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(cacOrientationChanged:)
                                                     name:UIDeviceOrientationDidChangeNotification
                                                   object:nil];

        [self cacLog:@"build win=%p level=%.0f box=%p dock=%p host=(%.0fx%.0f)",
            _win, (double)_win.windowLevel, _box, _dockIcon,
            _win.rootViewController.view.bounds.size.width,
            _win.rootViewController.view.bounds.size.height];
    } @catch (NSException *e) {
        _win = nil; _box = nil; _canvas = nil;
    }
}

/// ★ v0.9.39：设备方向变化 → 立刻重排（横屏显示模式下把内容转正 + 重新夹回屏内）
- (void)cacOrientationChanged:(NSNotification *)note {
    @try {
        CGSize vs = CACFloatVisibleSize(_win);
        [self cacLog:@"orient dev=%ld scene=%ld win=%.0fx%.0f vis=%.0fx%.0f rot=%.0f",
            (long)[UIDevice currentDevice].orientation,
            (long)CACFloatInterfaceForWindow(_win),
            _win.bounds.size.width, _win.bounds.size.height,
            vs.width, vs.height, _rotAngle * 180.0 / M_PI];
        [self update];
    } @catch (NSException *e) {}
}

- (void)teardown {
    @try {
        // ★ v0.9.39：窗口拆了就把设备方向观察者摘掉（重建时会重新挂）
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:UIDeviceOrientationDidChangeNotification
                                                      object:nil];
        if (_canvas) [_canvas removeFromSuperview];
        if (_box)   [_box removeFromSuperview];
        if (_win)   _win.hidden = YES;
    } @catch (NSException *e) {}
    if (_dockIcon) [_dockIcon removeFromSuperview];
    _canvas = nil; _box = nil; _win = nil;
    if (_dockEyeTimer) { [_dockEyeTimer invalidate]; _dockEyeTimer = nil; }
    _dockIcon = nil; _dockLabel = nil; _dockSky = nil;
    _dockEyeL = nil; _dockEyeR = nil; _dockPupilL = nil; _dockPupilR = nil;
    _glyphL = nil; _glyphR = nil;
    _dockTap = nil; _dockPan = nil; _doubleTap = nil;
    _dockDragging = NO;
    _dragging = NO;          // ★ v0.9.38：窗口拆了就别再认为「拖动中」，否则下次 update 会一直跳过定位
    _rotAngle = 0.0;         // ★ v0.9.39：新窗口默认不旋转
    _pan = nil;
    _tripleTap = nil;
    _quadTap = nil;
    _pinch = nil;
    _pinchStartFont = 0;
    _closedByTap = NO;       // ★ v0.9.41：拆窗即复位 —— 总开关关一下再开就能恢复显示
}

#pragma mark - 拖动

- (void)cacPan:(UIPanGestureRecognizer *)g {
    @try {
        if (_lock) {                       // 位置锁定（设置里的「悬浮位置锁定」）
            _dragging = NO;
            return;
        }
        UIView *host = _box.superview;
        if (!host) return;

        // ★ v0.9.92：夹边界用「窗口坐标系里的物理屏幕矩形」，与 update 同口径。
        //   v0.9.91 把这块当成「横屏时要换宽高」→ 换完只会夹住半块屏，横屏时拖不到最顶边。
        CGRect scr = CACFloatScreenRect(_win);
        CGFloat W = scr.size.width, H = scr.size.height;
        CGFloat sx = scr.origin.x, sy = scr.origin.y;
        if (W < 1 || H < 1) return;

        if (g.state == UIGestureRecognizerStateBegan) {
            _dragging = YES;
            [self cacLog:@"pan Began 起手 center=%.0f,%.0f lock=%d",
                _box.center.x, _box.center.y, _lock];
        }

        // ★ v0.9.38：改成**增量式**拖动（设备上已验证可拖的悬浮球就是这个写法）。
        //   老写法 `_panStart + translation` 是「绝对位移」：一旦中途有别处动过 _box.center
        //   （比如每秒刷新的 update、窗口重建），坐标立刻算错 → 表现为「拖不动 / 乱跳」。
        //   现在每次只取「本次增量」并立刻清零，永远基于**当前实际位置**移动。
        CGPoint t = [g translationInView:host];
        [g setTranslation:CGPointZero inView:host];
        CGPoint c = CGPointMake(_box.center.x + t.x, _box.center.y + t.y);

        // ★ v0.9.39：旋转 90° 后视觉宽高互换，夹边界按视觉尺寸算
        CGFloat vw = _box.bounds.size.width, vh = _box.bounds.size.height;
        if (fabs(_rotAngle) > 0.01) { CGFloat tt = vw; vw = vh; vh = tt; }
        CGFloat hw = vw / 2.0, hh = vh / 2.0;
        if (c.x < sx + hw) c.x = sx + hw;
        if (c.x > sx + W - hw) c.x = sx + W - hw;
        // ★ v0.9.92：**不再在顶部留 20pt**（v0.9.39 为躲状态栏加的）。
        //   用户明确要「全屏悬浮、能拖到最顶」——横屏时那 20pt 正好是屏幕的一条边，
        //   表现为「怎么拖都差一截」。贴到最上沿是允许的。
        if (c.y < sy + hh) c.y = sy + hh;
        // ★ v0.9.103：但**刘海/状态栏那条带子里不能整颗钻进去** —— 那里没有可用显示区，
        //   挂件会看不见、也点不到（用户报的「吸附在最上面点不了」就是这个）。
        //   现在最多贴到状态栏下沿再往上 6pt，观感仍是「贴在最上面」，人却能看见、能点。
        CGFloat topGuard = CACFloatTopGuard(_win) - 6.0;
        if (c.y < sy + topGuard + hh) c.y = sy + topGuard + hh;
        if (c.y > sy + H - hh) c.y = sy + H - hh;
        _box.center = c;

        // ★ 每一拍都记住位置：手势即便被系统打断（Cancelled）也不会白拖一场
        _savedCenter = CGPointMake((c.x - sx) / W, (c.y - sy) / H);
        _hasSaved = YES;

        if (g.state == UIGestureRecognizerStateEnded ||
            g.state == UIGestureRecognizerStateCancelled ||
            g.state == UIGestureRecognizerStateFailed) {
            _dragging = NO;
            [self cacSaveOrigin];
            [self cacLog:@"pan %@ center=%.0f,%.0f saved=%.4f,%.4f",
                (g.state == UIGestureRecognizerStateEnded ? @"Ended" : @"Cancel"),
                c.x, c.y, _savedCenter.x, _savedCenter.y];
        }
    } @catch (NSException *e) {}
}

#pragma mark - 双指缩放（★ v0.9.87）

/// 双指捏合 → 改字号。为什么改字号而不是改 transform：
///   · 只放大 transform 的话，文字会变糊（位图/矢量都按原字号排好），且圆角、内边距不会跟着变；
///   · 改 `_fontSize` 后整块由 `update` 重新排版，字号、外框、内边距一起变大，视觉上才是真的「放大」。
/// 落盘直接写 `timeFloatFontSize` —— 设置面板里那一项就是它，下次打开设置能看到真实字号。
- (void)cacPinch:(UIPinchGestureRecognizer *)g {
    @try {
        if (!_box) return;

        if (g.state == UIGestureRecognizerStateBegan) {
            _pinchStartFont = (_fontSize > 0 ? _fontSize : 16.0);
            _dragging = YES;                 // 缩放期间不要重定位（理由同拖动）
            [self cacLog:@"pinch Began font=%.1f", _fontSize];
        }

        if (g.state == UIGestureRecognizerStateChanged) {
            CGFloat f = _pinchStartFont * g.scale;
            if (f < 6.0)  f = 6.0;
            if (f > 64.0) f = 64.0;
            if (fabs(f - _fontSize) < 0.4) return;

            // 节流：`update` 里要做一次 DSL 排版 + 尺寸计算，60fps 全跑没必要
            NSTimeInterval now = CFAbsoluteTimeGetCurrent();
            if (now - _lastPinchApply < 0.05) return;
            _lastPinchApply = now;

            _fontSize = f;
            [self update];
        }

        if (g.state == UIGestureRecognizerStateEnded ||
            g.state == UIGestureRecognizerStateCancelled ||
            g.state == UIGestureRecognizerStateFailed) {
            _dragging = NO;
            @try {
                CFPreferencesSetAppValue((__bridge CFStringRef)@"timeFloatFontSize",
                                         (__bridge CFPropertyListRef)@(_fontSize),
                                         (__bridge CFStringRef)kCACDomain);
                CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
            } @catch (NSException *e) {}
            [self update];
            [self cacLog:@"pinch %@ font=%.1f",
                (g.state == UIGestureRecognizerStateEnded ? @"Ended" : @"Cancel"), _fontSize];
        }
    } @catch (NSException *e) {}
}

#pragma mark - 三击关闭悬浮窗（★ v0.9.41）

/// 三击悬浮窗 → 关掉它（直到 respring，或到设置里把「悬浮时间窗模式」关一下再开）。
/// 不写进偏好：写盘会让它**跨 respring 一直消失**，用户会以为插件坏了；
/// 内存态的收益是「注销一次就回来」，代价只是「换了个开关才回来」，更好排查。
- (void)cacTripleTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateRecognized) return;
    @try {
        if (!_tripleTapClose) return;
        _closedByTap = YES;
        if (_box) _box.hidden = YES;
        if (_win) _win.hidden = YES;
        [self cacLog:@"triple-tap: 已关闭悬浮时间窗（respring 或总开关关一下再开即恢复）"];
    } @catch (NSException *e) {}
}

#pragma mark - 四击关闭悬浮时间窗模式（★ v0.9.54）

/// 四击悬浮窗 → 关闭「悬浮时间窗模式」总开关（写入偏好 + 发通知，与设置里手动关等效）。
/// 与三击的区别：三击只是内存态隐藏（注销 respring 即恢复）；
/// 四击是**真·关闭模式**——状态栏恢复原生时间、悬浮窗彻底拆除，直到用户回设置重新打开。
- (void)cacQuadTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateRecognized) return;
    @try {
        if (!_quadTapClose) return;
        // 写盘 + 同步 + 发 Darwin 通知（Tweak.x:kCACPrefsNotify 触发 handlePrefsChanged，
        // 让 CACFloatTime / CACTimeHook(读 isTimeFloatMode→gFloatMode→状态栏时间回来) / 设置 UI 全部联动）。
        CFPreferencesSetAppValue((__bridge CFStringRef)@"isTimeFloatMode",
                                 (__bridge CFPropertyListRef)@NO,
                                 (__bridge CFStringRef)kCACDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)@"com.dev.callassiststatusbar/prefs",
                                             NULL, NULL, TRUE);
        [self cacLog:@"quad-tap: 已关闭「悬浮时间窗模式」总开关"];
    } @catch (NSException *e) {}
}

/// ★ v0.9.38：拖动诊断日志（写到与天气同一个目录，方便一次性取走）。
/// 只记录「手势事件」这种低频行 —— 每次拖动最多几行，不会刷爆文件。
- (void)cacLog:(NSString *)fmt, ... {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        CACFTLog(@"%@", msg);          // ★ v0.9.103：与窗口 hitTest 共用同一条日志时间轴
    } @catch (NSException *e) {}
}

#pragma mark - 偏好

- (void)reloadFromPrefs {
    @try {
        _on       = [CACPrefs boolForKey:@"isTimeFloatMode"  def:NO];
        _lock     = [CACPrefs boolForKey:@"isTimeLock"       def:NO];
        _fontSize = [CACPrefs floatForKey:@"timeFloatFontSize" def:16];
        _bg       = [CACPrefs boolForKey:@"timeFloatBg"       def:YES];
        _radius   = [CACPrefs floatForKey:@"timeFloatRadius"  def:8];
        _posH     = [CACPrefs intForKey:@"timeFloatPosH"      def:1];
        _posV     = [CACPrefs intForKey:@"timeFloatPosV"      def:0];
        _marginX  = [CACPrefs floatForKey:@"timeFloatMarginX" def:12];
        _marginY  = [CACPrefs floatForKey:@"timeFloatMarginY" def:60];
        _boxW     = [CACPrefs floatForKey:@"timeFloatBoxW"    def:0];
        // ★ v0.9.39：「仅在桌面显示」默认开（与旧行为一致：桌面一直显示）。
        //   判据是「前台有没有 App」（见 CACFloatingShared.h），不是「本进程是不是 App」。
        _hideInApp = [CACPrefs boolForKey:@"timeFloatHideInApp" def:NO];
        _landscape = [CACPrefs boolForKey:@"timeFloatLandscape" def:NO];
        _rotateDeg = [CACPrefs intForKey:@"timeFloatRotateDeg" def:-1];
        // ★ v0.9.41：三击关闭悬浮窗
        _tripleTapClose = [CACPrefs boolForKey:@"timeFloatTripleTapClose" def:NO];
        // 关掉这个开关 = 立刻恢复被关掉的悬浮窗（给用户一条不用 respring 的退路）
        if (!_tripleTapClose) _closedByTap = NO;
        // ★ v0.9.54：四击关闭「悬浮时间窗模式」（默认关）
        // ★ v0.9.203：四击关闭悬浮窗默认开启（用户要求）
        _quadTapClose = [CACPrefs boolForKey:@"timeFloatQuadTapClose" def:YES];

        // ★ v0.9.92：双击停靠小图标
        _dockEnabled = [CACPrefs boolForKey:@"timeFloatDockEnabled" def:YES];
        _dockPos     = [CACPrefs intForKey:@"timeFloatDockPos" def:CACDockPosFree];
        if (_dockPos < CACDockPosTop || _dockPos > CACDockPosFree) _dockPos = CACDockPosFree;
        {
            CGFloat fr = [CACPrefs floatForKey:@"timeFloatDockFrac" def:0.5];
            if (fr < 0.0) fr = 0.0;
            if (fr > 1.0) fr = 1.0;
            _dockFrac  = fr;
            _dockFreeX = [CACPrefs floatForKey:@"timeFloatDockFreeX" def:-1.0];
            _dockFreeY = [CACPrefs floatForKey:@"timeFloatDockFreeY" def:-1.0];
        }
        // ★ v0.9.98：动画主题 + 各主题自己的参数（切主题只影响自己的那组设置）
        {
            NSInteger th = [CACPrefs intForKey:@"timeFloatDockTheme" def:CACDockThemeEye];
            // ★ v0.9.102：上限必须跟着枚举最后一号走，否则新主题一律被夹回小眼睛
            if (th < CACDockThemeEye || th > CACDockThemeRain) th = CACDockThemeEye;

            CGFloat shs = [CACPrefs floatForKey:@"timeFloatShipSpeed"   def:1.0];
            CGFloat cas = [CACPrefs floatForKey:@"timeFloatCatSpeed"    def:1.0];
            CGFloat ros = [CACPrefs floatForKey:@"timeFloatRobotSpeed"  def:1.0];
            CGFloat mes = [CACPrefs floatForKey:@"timeFloatMedusaSpeed" def:1.0];
            CGFloat ghf = [CACPrefs floatForKey:@"timeFloatGhostFloat"  def:6.0];
            CGFloat her = [CACPrefs floatForKey:@"timeFloatHeartRate"   def:1.0];
            CGFloat nes = [CACPrefs floatForKey:@"timeFloatNeonSpeed"   def:1.0];
            CGFloat jes = [CACPrefs floatForKey:@"timeFloatJellySpeed"  def:1.0];
            CGFloat aus = [CACPrefs floatForKey:@"timeFloatAuroraSpeed" def:1.0];
            CGFloat gxs = [CACPrefs floatForKey:@"timeFloatGalaxySpeed" def:1.0];
            CGFloat pus = [CACPrefs floatForKey:@"timeFloatPulseSpeed"  def:1.0];
            CGFloat rns = [CACPrefs floatForKey:@"timeFloatRunnerSpeed"  def:1.0];   // v0.9.102
            CGFloat bos = [CACPrefs floatForKey:@"timeFloatBounceSpeed"  def:1.0];
            CGFloat fis = [CACPrefs floatForKey:@"timeFloatFireflySpeed" def:1.0];
            CGFloat ras = [CACPrefs floatForKey:@"timeFloatRainSpeed"    def:1.0];
            if (shs < 0.3) shs = 0.3; if (shs > 3.0) shs = 3.0;
            if (cas < 0.3) cas = 0.3; if (cas > 3.0) cas = 3.0;
            if (ros < 0.3) ros = 0.3; if (ros > 3.0) ros = 3.0;
            if (mes < 0.3) mes = 0.3; if (mes > 3.0) mes = 3.0;
            if (ghf < 2.0) ghf = 2.0; if (ghf > 14.0) ghf = 14.0;
            if (her < 0.3) her = 0.3; if (her > 3.0) her = 3.0;
            if (nes < 0.3) nes = 0.3; if (nes > 3.0) nes = 3.0;
            if (jes < 0.3) jes = 0.3; if (jes > 3.0) jes = 3.0;
            if (aus < 0.3) aus = 0.3; if (aus > 3.0) aus = 3.0;
            if (gxs < 0.3) gxs = 0.3; if (gxs > 3.0) gxs = 3.0;
            if (pus < 0.3) pus = 0.3; if (pus > 3.0) pus = 3.0;
            if (rns < 0.3) rns = 0.3; if (rns > 3.0) rns = 3.0;                      // v0.9.102
            if (bos < 0.3) bos = 0.3; if (bos > 3.0) bos = 3.0;
            if (fis < 0.3) fis = 0.3; if (fis > 3.0) fis = 3.0;
            if (ras < 0.3) ras = 0.3; if (ras > 3.0) ras = 3.0;

            NSInteger shp = [CACPrefs intForKey:@"timeFloatShipPalette"   def:0];
            NSInteger cap = [CACPrefs intForKey:@"timeFloatCatPalette"    def:0];
            NSInteger rop = [CACPrefs intForKey:@"timeFloatRobotPalette"  def:0];
            NSInteger mep = [CACPrefs intForKey:@"timeFloatMedusaPalette" def:0];
            NSInteger ghp = [CACPrefs intForKey:@"timeFloatGhostPalette"  def:0];
            NSInteger hep = [CACPrefs intForKey:@"timeFloatHeartPalette"  def:0];
            NSInteger nep = [CACPrefs intForKey:@"timeFloatNeonPalette"   def:0];
            NSInteger jep = [CACPrefs intForKey:@"timeFloatJellyPalette"  def:0];
            NSInteger aup = [CACPrefs intForKey:@"timeFloatAuroraPalette" def:0];
            NSInteger gxp = [CACPrefs intForKey:@"timeFloatGalaxyPalette" def:0];
            NSInteger pup = [CACPrefs intForKey:@"timeFloatPulsePalette"  def:0];
            NSInteger rnp = [CACPrefs intForKey:@"timeFloatRunnerPalette"  def:0];   // v0.9.102
            NSInteger bop = [CACPrefs intForKey:@"timeFloatBouncePalette"  def:0];
            NSInteger fip = [CACPrefs intForKey:@"timeFloatFireflyPalette" def:0];
            NSInteger rap = [CACPrefs intForKey:@"timeFloatRainPalette"    def:0];
            shp = (shp < 0) ? 0 : ((shp > 2) ? 2 : shp);
            cap = (cap < 0) ? 0 : ((cap > 2) ? 2 : cap);
            rop = (rop < 0) ? 0 : ((rop > 2) ? 2 : rop);
            mep = (mep < 0) ? 0 : ((mep > 2) ? 2 : mep);
            ghp = (ghp < 0) ? 0 : ((ghp > 2) ? 2 : ghp);
            hep = (hep < 0) ? 0 : ((hep > 2) ? 2 : hep);
            nep = (nep < 0) ? 0 : ((nep > 2) ? 2 : nep);
            jep = (jep < 0) ? 0 : ((jep > 2) ? 2 : jep);
            aup = (aup < 0) ? 0 : ((aup > 2) ? 2 : aup);
            gxp = (gxp < 0) ? 0 : ((gxp > 2) ? 2 : gxp);
            pup = (pup < 0) ? 0 : ((pup > 2) ? 2 : pup);
            rnp = (rnp < 0) ? 0 : ((rnp > 2) ? 2 : rnp);                             // v0.9.102
            bop = (bop < 0) ? 0 : ((bop > 2) ? 2 : bop);
            fip = (fip < 0) ? 0 : ((fip > 2) ? 2 : fip);
            rap = (rap < 0) ? 0 : ((rap > 2) ? 2 : rap);

            BOOL themeChanged = (th != _dockTheme) ||
                (fabs(shs - _shipSpeed) > 0.005) || (fabs(cas - _catSpeed) > 0.005) ||
                (fabs(ros - _robotSpeed) > 0.005) || (fabs(mes - _medusaSpeed) > 0.005) ||
                (fabs(ghf - _ghostFloat) > 0.05) || (fabs(her - _heartRate) > 0.005) || (fabs(nes - _neonSpeed) > 0.005) || (fabs(jes - _jellySpeed) > 0.005) || (fabs(aus - _auroraSpeed) > 0.005) || (fabs(gxs - _galaxySpeed) > 0.005) || (fabs(pus - _pulseSpeed) > 0.005) ||
                (fabs(rns - _runnerSpeed) > 0.005) || (fabs(bos - _bounceSpeed) > 0.005) ||
                (fabs(fis - _fireflySpeed) > 0.005) || (fabs(ras - _rainSpeed) > 0.005) ||
                (shp != _shipPalette) || (cap != _catPalette) || (rop != _robotPalette) ||
                (mep != _medusaPalette) || (ghp != _ghostPalette) || (hep != _heartPalette) || (nep != _neonPalette) || (jep != _jellyPalette) || (aup != _auroraPalette) || (gxp != _galaxyPalette) || (pup != _pulsePalette) ||
                (rnp != _runnerPalette) || (bop != _bouncePalette) ||
                (fip != _fireflyPalette) || (rap != _rainPalette);

            _dockTheme = th;
            _shipSpeed = shs; _catSpeed = cas; _robotSpeed = ros;
            _medusaSpeed = mes; _ghostFloat = ghf; _heartRate = her;
            _neonSpeed = nes; _jellySpeed = jes; _auroraSpeed = aus; _galaxySpeed = gxs; _pulseSpeed = pus;
            _runnerSpeed = rns; _bounceSpeed = bos; _fireflySpeed = fis; _rainSpeed = ras;   // v0.9.102
            _shipPalette = shp; _catPalette = cap; _robotPalette = rop;
            _medusaPalette = mep; _ghostPalette = ghp; _heartPalette = hep;
            _neonPalette = nep; _jellyPalette = jep; _auroraPalette = aup; _galaxyPalette = gxp; _pulsePalette = pup;
            _runnerPalette = rnp; _bouncePalette = bop; _fireflyPalette = fip; _rainPalette = rap;  // v0.9.102

            if (themeChanged) {
                @try { [_dockIcon.layer removeAllAnimations]; } @catch (NSException *e) {}
                [self cacApplyDockTheme];
                [self cacStartMeteors];       // 背景特效按主题重建
                [self cacApplyThemeViews];    // 眼睛 / 造型切换 + 重建造型
                [self cacRestartEyeTimer];    // 非眼主题不建眼动定时器
            }
        }

        // ★ v0.9.96：停靠小图标的眼睛动效 + 动画速度（设置里可调）
        // ★ v0.9.97：再加「眼睛大小 / 眨眼幅度 / 眨眼频率」三项，并新增 5 个动画主题。
        {
            NSInteger st = [CACPrefs intForKey:@"timeFloatEyeStyle" def:CACDockEyeStyleLively];
            if (st < CACDockEyeStyleLively || st > CACDockEyeStyleJelly) st = CACDockEyeStyleLively;
            CGFloat sp = [CACPrefs floatForKey:@"timeFloatEyeSpeed" def:1.0];
            if (sp < 0.3) sp = 0.3;
            if (sp > 3.0) sp = 3.0;
            CGFloat es = [CACPrefs floatForKey:@"timeFloatEyeSize" def:16.0];
            if (es < 8.0)  es = 8.0;
            if (es > 26.0) es = 26.0;
            CGFloat bs = [CACPrefs floatForKey:@"timeFloatEyeBlinkScale" def:0.12];
            if (bs < 0.03) bs = 0.03;
            if (bs > 0.60) bs = 0.60;
            CGFloat bi = [CACPrefs floatForKey:@"timeFloatEyeBlinkInterval" def:2.1];
            if (bi < 0.6)  bi = 0.6;
            if (bi > 10.0) bi = 10.0;

            // ★ v0.9.100：叠加特效位掩码（多选）。0 表示不叠加，保持原样。
            NSInteger mask = [CACPrefs intForKey:@"timeFloatFxMask" def:0];
            if (mask < 0)  mask = 0;
            if (mask > 15) mask = 15;
            BOOL maskChanged = (mask != _fxMask);

            BOOL styleChanged = (st != _eyeStyle);
            BOOL intervalChanged = (fabs(bi - _blinkInterval) > 0.01);
            BOOL changed = styleChanged || (fabs(sp - _eyeSpeed) > 0.005) ||
                           (fabs(es - _eyeSize) > 0.25) || (fabs(bs - _blinkScale) > 0.005);
            _eyeStyle = st;
            _eyeSpeed = sp;
            _eyeSize = es;
            _blinkScale = bs;
            _blinkInterval = bi;
            _fxMask = mask;

            if (styleChanged) {
                // 换主题 → 先把挂在胶囊上的无限动画（霓虹描边）摘掉，再重新上色
                @try { [_dockIcon.layer removeAllAnimations]; } @catch (NSException *e) {}
                [self cacApplyDockTheme];
            }
            if (changed) {
                // 换动效 / 改速度 / 改眼睛大小 → 定时器间隔得跟着变；顺便把瞳孔与眼皮复位，
                // 否则刚从「眨眼」切到「关闭」时会停在半闭状态。
                _dockPupilL.transform = CGAffineTransformIdentity;
                _dockPupilR.transform = CGAffineTransformIdentity;
                _dockEyeL.transform = CGAffineTransformIdentity;
                _dockEyeR.transform = CGAffineTransformIdentity;
                [self cacUpdateDockLabel];          // 眼睛直径变了 → 胶囊宽度要重排
                [self cacRestartEyeTimer];
                if (styleChanged || maskChanged) [self cacStartMeteors];   // 背景特效按主题 / 叠加勾选重建
            } else if (intervalChanged) {
                // 只改了「眨眼频率」→ 间隔必须重建（NSTimer 不能就地改）
                [self cacRestartEyeTimer];
                if (maskChanged) [self cacStartMeteors];
            } else if (maskChanged) {
                // 只勾 / 取消了叠加特效 → 背景重画一遍即可
                [self cacStartMeteors];
            }
        }

        // 停靠态落盘：注销 / respring 回来还是那颗小图标（与天气窗一致）
        // 关掉「双击停靠」开关时立刻展开，别把用户锁在小图标里（双击已经失效了）
        if (!_dockEnabled && _docked) [self cacExpandDock];
        BOOL wasDocked = _docked;
        _docked = [CACPrefs boolForKey:@"timeFloatDockCollapsed" def:NO];
        if (_dockIcon) {
            _dockDragging = NO;
            if (wasDocked != _docked) { if (_dockIcon) _dockIcon.hidden = !_docked; }
            [self cacPositionDock];
        }

        [self cacLoadOrigin];
        // ★ v0.9.46：只有「确实从旧值变成了新值」才清掉拖动记忆。
        //   老写法拿 _prevPosH=-1 当哨兵，于是**进程启动后的第一次 reload 必然判定
        //   「九宫格变了」**，把刚从盘里读回来的拖动位置直接清掉 ——
        //   表现就是「每次 respring / 重启，悬浮窗都弹回默认九宫格位置」。
        //   日志证据：pan Began 起手 center 大量落在 214,89 / 214,837 这两个默认锚点上。
        if (_prevPosH >= 0 && _prevPosV >= 0 &&
            (_posH != _prevPosH || _posV != _prevPosV)) {
            _hasSaved = NO;
        }
        _prevPosH = _posH; _prevPosV = _posV;
    } @catch (NSException *e) {}
    [self update];
}

#pragma mark - 时间格式（与 CACTimeHook 共用同一套偏好键）

/// 解析当前时间 DSL（自定义 > 每格式覆盖 > 内置预设），空则退回「HH:mm:ss」。
- (NSString *)cacTimeDSL {
    @try {
        BOOL useCustom = [CACPrefs boolForKey:@"isTimeFormatSwitch" def:NO];
        NSString *custom = [CACPrefs stringForKey:@"timeFormatParma" def:nil];
        if (useCustom && custom.length) return custom;

        NSInteger idx = [CACPrefs intForKey:@"timeFormat" def:4];
        if (idx < 0 || idx > 16) idx = 4;
        NSString *ovKey = [NSString stringWithFormat:@"timeFormatDSL_%ld", (long)idx];
        NSString *ov = [CACPrefs stringForKey:ovKey def:nil];
        if (ov.length) return ov;

        NSString *s = [CACTimeDSL presetDSLAtIndex:idx];
        return (s.length ? s : @"{格式=HH:mm:ss}");
    } @catch (NSException *e) {}
    return @"{格式=HH:mm:ss}";
}

#pragma mark - ★ v0.9.92：双击停靠小图标

- (void)cacWritePref:(id)v forKey:(NSString *)key {
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)v,
                                 (__bridge CFStringRef)kCACDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kCACDomain);
    } @catch (NSException *e) {}
}

- (NSString *)cacDockTimeText {
    @try {
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"HH:mm";
        return [f stringFromDate:[NSDate date]];
    } @catch (NSException *e) {}
    return @"--:--";
}


/// 胶囊按内容自适应宽度（左右眼 + 时分），并保证**中心不动**。
/// ★ v0.9.94：左右各一只「灵动小眼睛」，中间是时间；眼睛是独立子视图，
///   尺寸变化时要跟着重排位置（眼睛不参与文字 sizeThatFits）。
- (void)cacUpdateDockLabel {
    if (!_dockIcon || !_dockLabel) return;
    NSString *t = [self cacDockTimeText];
    if (![t isEqualToString:_dockLabel.text]) _dockLabel.text = t;

    CGFloat h = 34.0;
    CGFloat padL = 9.0, padR = 11.0, gap = 6.0;
    // ★ v0.9.97：眼睛直径可调（默认 16，范围 8~26）；左右眼与中间文字一起重排。
    CGFloat eye = (_eyeSize >= 8.0 && _eyeSize <= 26.0) ? _eyeSize : 16.0;
    CGSize ts = [_dockLabel sizeThatFits:CGSizeMake(120.0, h)];

    CGFloat bw = padL + eye + gap + ts.width + gap + eye + padR;
    if (bw < 66.0)  bw = 66.0;      // 两只眼 + 时间，最窄也不至于挤成一团
    if (bw > 150.0) bw = 150.0;     // 眼睛放到 26 时也得给数字留位置

    CGRect oldB = _dockIcon.bounds;
    if (fabs(oldB.size.width - bw) > 0.5 || fabs(oldB.size.height - h) > 0.5)
        _dockIcon.bounds = CGRectMake(0, 0, bw, h);   // 改 bounds 不动 center
    _dockIcon.layer.cornerRadius = h / 2.0;

    // ★ v0.9.95：背景层跟着胶囊走；宽度一变就把流星重新排一遍（路径是按宽度算的）。
    if (_dockSky) {
        if (fabs(_dockSkyW - bw) > 0.5 || !CGRectEqualToRect(_dockSky.frame, _dockIcon.bounds)) {
            _dockSky.frame = _dockIcon.bounds;
            _dockSky.layer.cornerRadius = h / 2.0;
            _dockSkyW = bw;
            [self cacStartMeteors];
        }
    }

    CGFloat ey = (h - eye) / 2.0;
    // ★ v0.9.102：霓虹 / 果冻复用「眼睛」渲染（cacApplyThemeViews 里 eye=YES），
    //   但这里的分支只判了 CACDockThemeEye —— 于是这两个主题的两只眼睛**从来没排过位置**，
    //   双双停在 cacMakeEye 给的初始 frame 上完全重叠，肉眼看到就是「只有一只眼睛」。
    //   改成和 cacApplyThemeViews 同一套判据，两边必须永远一致。
    BOOL eyeTheme = (_dockTheme == CACDockThemeEye ||
                     _dockTheme == CACDockThemeNeon ||
                     _dockTheme == CACDockThemeJelly);
    if (eyeTheme) {
        if (_dockEyeL) {
            _dockEyeL.frame = CGRectMake(padL, ey, eye, eye);
            _dockEyeL.layer.cornerRadius = eye / 2.0;
        }
        if (_dockEyeR) {
            _dockEyeR.frame = CGRectMake(bw - padR - eye, ey, eye, eye);
            _dockEyeR.layer.cornerRadius = eye / 2.0;
        }
    } else {
        // ★ v0.9.98：造型主题 —— 左右各一枚，位置与眼睛完全一致
        if (_glyphL) {
            _glyphL.frame = CGRectMake(padL, ey, eye, eye);
            if (fabs(_glyphL.glyphSize - eye) > 0.5) { _glyphL.glyphSize = eye; [_glyphL rebuild]; }
        }
        if (_glyphR) {
            _glyphR.frame = CGRectMake(bw - padR - eye, ey, eye, eye);
            if (fabs(_glyphR.glyphSize - eye) > 0.5) { _glyphR.glyphSize = eye; [_glyphR rebuild]; }
        }
    }
    // 瞳孔按眼白比例缩放（37.5%），否则眼睛变大后瞳孔还是 6pt，看着像「死鱼眼」
    CGFloat ps = MAX(3.0, eye * 0.375);
    CGFloat po = (eye - ps) / 2.0;
    if (_dockPupilL) {
        _dockPupilL.frame = CGRectMake(po, po, ps, ps);
        _dockPupilL.layer.cornerRadius = ps / 2.0;
    }
    if (_dockPupilR) {
        _dockPupilR.frame = CGRectMake(po, po, ps, ps);
        _dockPupilR.layer.cornerRadius = ps / 2.0;
    }
    CGFloat tw = bw - padL - eye - gap - eye - gap - padR;
    if (tw < 1.0) tw = 1.0;
    _dockLabel.frame = CGRectMake(padL + eye + gap, 0, tw, h);
}

/// ★ v0.9.95：胶囊背景的「流星雨」。
///   做一段段**渐变的细条**（尾全透明、头偏白），沿 13° 斜向匀速穿过，无限循环、错峰起步。
///   为什么不用 CAEmitterLayer：它擅长「从一点喷粒子」，这里要的是一条条**划过**的短线，
///   而且只有 110×34 这么大一块地方，用几个 CALayer + 关键帧动画最省。
///   13° 是挑过的：再陡就会「竖着飞」，在这个 3:1 的扁胶囊里几乎瞬间穿完。
- (void)cacStartMeteors {
    if (!_dockSky) return;
    CALayer *host = _dockSky.layer;
    if (!host) return;
    // ★ v0.9.97：背景层自己的动画（心跳呼吸）也要清，否则换主题后还在闪
    [host removeAllAnimations];
    for (CALayer *l in [host.sublayers copy]) [l removeFromSuperlayer];

    CGFloat W = _dockSky.bounds.size.width, H = _dockSky.bounds.size.height;
    if (W < 8.0 || H < 6.0) return;

    const CGFloat ang = 13.0 * M_PI / 180.0;
    CGFloat dx = cos(ang), dy = sin(ang);
    // ★ v0.9.97：新增的 5 个眼动主题自带背景特效，流星减半 + 压暗，免得糊成一片。
    // ★ v0.9.98：非眼主题（星舰 / 猫 / 机器人 / 水母 / 幽灵 / 爱心）完全不飘流星，
    //   各自在 cacAddThemeFX 里画自己的背景。
    BOOL eyeTheme = (_dockTheme == CACDockThemeEye || _dockTheme == CACDockThemeNeon || _dockTheme == CACDockThemeJelly);
    BOOL themed = eyeTheme && (_eyeStyle >= CACDockEyeStyleStarlight || _dockTheme == CACDockThemeNeon || _dockTheme == CACDockThemeJelly);
    NSInteger count = eyeTheme ? ((W > 104.0) ? 6 : 5) : 0;
    if (themed) count = 3;

    for (NSInteger i = 0; i < count; i++) {
        CGFloat len = 9.0 + (CGFloat)(rand() % 100) / 100.0 * 15.0;   // 9…24pt
        CGFloat th  = 1.15;

        CAGradientLayer *m = [CAGradientLayer layer];
        m.bounds = CGRectMake(0, 0, len, th);
        m.cornerRadius = th * 0.5;
        m.startPoint = CGPointMake(0.0, 0.5);      // 尾（左）
        m.endPoint   = CGPointMake(1.0, 0.5);      // 头（右）
        m.colors = @[(id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
                     (id)[UIColor colorWithWhite:0.86 alpha:0.90].CGColor];
        m.locations = @[@0.0, @1.0];
        m.transform = CATransform3DMakeRotation(ang, 0, 0, 1);
        m.opacity = 0.0f;
        [host addSublayer:m];

        // 起点在左侧屏外、终点在右侧屏外；纵向起点在 [-0.35H, 0.65H] 随机，
        // 这样有的流星整条都在胶囊里，有的只划过下半截，看起来才不像「排着队走」。
        CGFloat y0 = -H * 0.35 + (CGFloat)(rand() % 1000) / 1000.0 * H;
        CGFloat travel = (W + len * 2.0) / dx;     // 按水平位移定长，竖直位移 ≈ tan13°×(W+2len)
        CGPoint p0 = CGPointMake(-len * 0.5, y0);
        CGPoint p1 = CGPointMake(p0.x + dx * travel, p0.y + dy * travel);
        m.position = p1;

        CGFloat d = 1.05 + (CGFloat)(rand() % 100) / 100.0 * 0.75;   // 1.05…1.80s 一条
        CFTimeInterval base = CACurrentMediaTime() + 0.05 * (CGFloat)i
                              + (CGFloat)(rand() % 100) / 100.0 * 0.9;

        CAKeyframeAnimation *pos = [CAKeyframeAnimation animationWithKeyPath:@"position"];
        pos.values = @[[NSValue valueWithCGPoint:p0], [NSValue valueWithCGPoint:p1]];
        pos.keyTimes = @[@0.0, @1.0];
        pos.duration = d;
        pos.repeatCount = HUGE_VALF;
        pos.beginTime = base;
        pos.calculationMode = kCAAnimationLinear;
        pos.removedOnCompletion = NO;
        [m addAnimation:pos forKey:@"cacMeteorPos"];

        // 头亮尾淡：进场 16% 内升到 0.95，出场前 30% 渐隐 —— 避免在边上「啪」地出现/消失
        CAKeyframeAnimation *op = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        CGFloat peak = themed ? 0.55 : 0.95;
        op.values = @[@0.0, @(peak), @(peak), @0.0];
        op.keyTimes = @[@0.0, @0.16, @0.70, @1.0];
        op.duration = d;
        op.repeatCount = HUGE_VALF;
        op.beginTime = base;
        op.removedOnCompletion = NO;
        [m addAnimation:op forKey:@"cacMeteorOpacity"];
    }

    [self cacAddThemeFX];    // ★ v0.9.97：流星之后叠加主题自己的背景特效
}

#pragma mark - ★ v0.9.97：停靠小图标「主题」

/// 主题底色。默认（灵动/凝视/眨眼/好奇/关闭）保持原来的深灰半透明，
/// 老主题的观感一点都不变；新增的 5 个主题各有自己的色调。
- (UIColor *)cacThemeBaseColor {
        if (_dockTheme == CACDockThemeNeon)   return [UIColor colorWithWhite:0.02 alpha:0.80];
        if (_dockTheme == CACDockThemeJelly)  return [UIColor colorWithRed:0.19 green:0.10 blue:0.02 alpha:0.72];
        if (_dockTheme == CACDockThemeAurora) return [UIColor colorWithRed:0.02 green:0.06 blue:0.10 alpha:0.78];
        if (_dockTheme == CACDockThemeGalaxy) return [UIColor colorWithRed:0.03 green:0.02 blue:0.10 alpha:0.80];
        if (_dockTheme == CACDockThemePulse)  return [UIColor colorWithRed:0.08 green:0.02 blue:0.10 alpha:0.78];
        if (_dockTheme == CACDockThemeRunner) return [UIColor colorWithRed:0.03 green:0.05 blue:0.12 alpha:0.82];  // v0.9.102
        if (_dockTheme == CACDockThemeBounce) return [UIColor colorWithRed:0.05 green:0.03 blue:0.14 alpha:0.80];
        if (_dockTheme == CACDockThemeFirefly)return [UIColor colorWithRed:0.02 green:0.09 blue:0.05 alpha:0.82];
        if (_dockTheme == CACDockThemeRain)   return [UIColor colorWithRed:0.04 green:0.07 blue:0.13 alpha:0.82];
    switch (_dockTheme) {
        case CACDockThemeShip:   return [UIColor colorWithRed:0.02 green:0.04 blue:0.13 alpha:0.80];
        case CACDockThemeCat:    return [UIColor colorWithRed:0.20 green:0.13 blue:0.07 alpha:0.74];
        case CACDockThemeRobot:  return [UIColor colorWithRed:0.04 green:0.06 blue:0.09 alpha:0.84];
        case CACDockThemeMedusa: return [UIColor colorWithRed:0.06 green:0.05 blue:0.18 alpha:0.80];
        case CACDockThemeGhost:  return [UIColor colorWithRed:0.10 green:0.08 blue:0.16 alpha:0.78];
        case CACDockThemeHeart:  return [UIColor colorWithRed:0.22 green:0.03 blue:0.09 alpha:0.76];
        default: break;      // 小眼睛：继续走下面按 _eyeStyle 的老配色
    }
    switch (_eyeStyle) {
        case CACDockEyeStyleStarlight:
            return [UIColor colorWithRed:0.05 green:0.07 blue:0.20 alpha:0.74];   // 深空蓝紫
        case CACDockEyeStyleHeartbeat:
            return [UIColor colorWithRed:0.20 green:0.03 blue:0.09 alpha:0.70];   // 暗玫红
        case CACDockEyeStyleWave:
            return [UIColor colorWithRed:0.01 green:0.14 blue:0.15 alpha:0.70];   // 深青
        case CACDockEyeStyleNeon:
            return [UIColor colorWithWhite:0.02 alpha:0.80];                      // 近黑，让霓虹跳出来
        case CACDockEyeStyleJelly:
            return [UIColor colorWithRed:0.19 green:0.10 blue:0.02 alpha:0.72];   // 暖橙棕
        default:
            return [UIColor colorWithWhite:0.06 alpha:0.62];
    }
}

/// 主题描边色（1px 高光）
- (UIColor *)cacThemeEdgeColor {
        if (_dockTheme == CACDockThemeNeon)   return [UIColor colorWithRed:0.25 green:0.95 blue:1.00 alpha:0.60];
        if (_dockTheme == CACDockThemeJelly)  return [UIColor colorWithRed:1.00 green:0.72 blue:0.32 alpha:0.42];
        if (_dockTheme == CACDockThemeAurora) return [UIColor colorWithRed:0.35 green:0.95 blue:0.75 alpha:0.50];
        if (_dockTheme == CACDockThemeGalaxy) return [UIColor colorWithRed:0.70 green:0.80 blue:1.00 alpha:0.50];
        if (_dockTheme == CACDockThemePulse)  return [UIColor colorWithRed:1.00 green:0.45 blue:0.85 alpha:0.55];
        if (_dockTheme == CACDockThemeRunner) return [UIColor colorWithRed:1.00 green:0.80 blue:0.35 alpha:0.55];  // v0.9.102
        if (_dockTheme == CACDockThemeBounce) return [UIColor colorWithRed:0.60 green:0.95 blue:1.00 alpha:0.55];
        if (_dockTheme == CACDockThemeFirefly)return [UIColor colorWithRed:0.80 green:1.00 blue:0.45 alpha:0.55];
        if (_dockTheme == CACDockThemeRain)   return [UIColor colorWithRed:0.55 green:0.75 blue:1.00 alpha:0.50];
    switch (_dockTheme) {
        case CACDockThemeShip:   return CACClr(0.42, 0.78, 1.00, 0.55);
        case CACDockThemeCat:    return CACClr(1.00, 0.74, 0.36, 0.50);
        case CACDockThemeRobot:  return CACClr(0.30, 0.92, 1.00, 0.55);
        case CACDockThemeMedusa: return CACClr(0.85, 0.55, 1.00, 0.55);
        case CACDockThemeGhost:  return CACClr(0.85, 0.92, 1.00, 0.50);
        case CACDockThemeHeart:  return CACClr(1.00, 0.40, 0.55, 0.55);
        default: break;
    }
    switch (_eyeStyle) {
        case CACDockEyeStyleStarlight: return [UIColor colorWithRed:0.60 green:0.74 blue:1.00 alpha:0.42];
        case CACDockEyeStyleHeartbeat: return [UIColor colorWithRed:1.00 green:0.45 blue:0.64 alpha:0.42];
        case CACDockEyeStyleWave:      return [UIColor colorWithRed:0.32 green:0.95 blue:0.82 alpha:0.40];
        case CACDockEyeStyleNeon:      return [UIColor colorWithRed:0.25 green:0.95 blue:1.00 alpha:0.60];
        case CACDockEyeStyleJelly:     return [UIColor colorWithRed:1.00 green:0.72 blue:0.32 alpha:0.42];
        default:                        return [UIColor colorWithWhite:1.0 alpha:0.16];
    }
}

/// 主题瞳孔色。都压得比较深 —— 眼白是白的，浅色瞳孔会「糊掉」看不见。
- (UIColor *)cacThemePupilColor {
        if (_dockTheme == CACDockThemeNeon)   return [UIColor colorWithRed:0.02 green:0.55 blue:0.70 alpha:1.0];
        if (_dockTheme == CACDockThemeJelly)  return [UIColor colorWithRed:0.24 green:0.11 blue:0.02 alpha:1.0];
        if (_dockTheme == CACDockThemeAurora) return [UIColor colorWithRed:0.20 green:0.70 blue:0.50 alpha:1.0];
        if (_dockTheme == CACDockThemeGalaxy) return [UIColor colorWithRed:0.55 green:0.65 blue:1.00 alpha:1.0];
        if (_dockTheme == CACDockThemePulse)  return [UIColor colorWithRed:0.95 green:0.35 blue:0.85 alpha:1.0];
        if (_dockTheme == CACDockThemeRunner) return [UIColor colorWithRed:0.95 green:0.75 blue:0.30 alpha:1.0];  // v0.9.102
        if (_dockTheme == CACDockThemeBounce) return [UIColor colorWithRed:0.55 green:0.95 blue:1.00 alpha:1.0];
        if (_dockTheme == CACDockThemeFirefly)return [UIColor colorWithRed:0.75 green:1.00 blue:0.40 alpha:1.0];
        if (_dockTheme == CACDockThemeRain)   return [UIColor colorWithRed:0.50 green:0.75 blue:1.00 alpha:1.0];
    switch (_eyeStyle) {
        case CACDockEyeStyleStarlight: return [UIColor colorWithRed:0.28 green:0.20 blue:0.62 alpha:1.0];
        case CACDockEyeStyleHeartbeat: return [UIColor colorWithRed:0.26 green:0.02 blue:0.09 alpha:1.0];
        case CACDockEyeStyleWave:      return [UIColor colorWithRed:0.02 green:0.20 blue:0.24 alpha:1.0];
        case CACDockEyeStyleNeon:      return [UIColor colorWithRed:0.02 green:0.55 blue:0.70 alpha:1.0];
        case CACDockEyeStyleJelly:     return [UIColor colorWithRed:0.24 green:0.11 blue:0.02 alpha:1.0];
        default:                        return [UIColor colorWithWhite:0.08 alpha:1.0];
    }
}

/// 把主题色套到胶囊 / 描边 / 瞳孔上。**只上色，不建动画** ——
/// 动画由 cacAddThemeFX 负责，两者分开才能在「只改颜色不改布局」时复用。
- (void)cacApplyDockTheme {
    if (!_dockIcon) return;
    @try {
        // 把上一套主题留在瞳孔上的动画（霓虹循环变色）摘干净，否则会盖住新底色
        [_dockPupilL.layer removeAllAnimations];
        [_dockPupilR.layer removeAllAnimations];
        _dockIcon.backgroundColor = [self cacThemeBaseColor];
        _dockIcon.layer.borderColor = [self cacThemeEdgeColor].CGColor;
        // ★ v0.9.98：霓虹会加粗描边 + 彩色发光，切到别的主题必须还原
        BOOL neon = (_dockTheme == CACDockThemeNeon);
        _dockIcon.layer.borderWidth   = neon ? 1.30 : 0.80;
        _dockIcon.layer.shadowColor   = neon ? [UIColor colorWithRed:0.0 green:0.96 blue:1.0 alpha:1.0].CGColor
                                             : [UIColor blackColor].CGColor;
        _dockIcon.layer.shadowOpacity = neon ? 0.85f : 0.30f;
        _dockIcon.layer.shadowRadius  = neon ? 7.0 : 5.0;
        UIColor *pc = [self cacThemePupilColor];
        _dockPupilL.backgroundColor = pc;
        _dockPupilR.backgroundColor = pc;
        // ★ v0.9.98：造型主题没有瞳孔，这些只在小眼睛主题下生效
        // 背景层默认透传（心跳 / 霓虹的呼吸动画要自己改这一层的颜色）
        _dockSky.backgroundColor = [UIColor clearColor];
    } @catch (NSException *e) {}
}

#pragma mark 主题切换（v0.9.98）

/// 当前主题自己的「速度」参数（幽灵用幅度、爱心用心跳频率）。
- (CGFloat)cacSpeedForTheme {
    switch (_dockTheme) {
        case CACDockThemeShip:   return _shipSpeed;
        case CACDockThemeCat:    return _catSpeed;
        case CACDockThemeRobot:  return _robotSpeed;
        case CACDockThemeMedusa: return _medusaSpeed;
        case CACDockThemeHeart:  return _heartRate;
        case CACDockThemeNeon:   return _neonSpeed;
        case CACDockThemeJelly:  return _jellySpeed;
        case CACDockThemeAurora: return _auroraSpeed;
        case CACDockThemeGalaxy: return _galaxySpeed;
        case CACDockThemePulse:  return _pulseSpeed;
        case CACDockThemeRunner: return _runnerSpeed;      // v0.9.102
        case CACDockThemeBounce: return _bounceSpeed;
        case CACDockThemeFirefly:return _fireflySpeed;
        case CACDockThemeRain:   return _rainSpeed;
        default:                 return 1.0;
    }
}

- (NSInteger)cacPaletteForTheme {
    switch (_dockTheme) {
        case CACDockThemeShip:   return _shipPalette;
        case CACDockThemeCat:    return _catPalette;
        case CACDockThemeRobot:  return _robotPalette;
        case CACDockThemeMedusa: return _medusaPalette;
        case CACDockThemeGhost:  return _ghostPalette;
        case CACDockThemeHeart:  return _heartPalette;
        case CACDockThemeNeon:   return _neonPalette;
        case CACDockThemeJelly:  return _jellyPalette;
        case CACDockThemeAurora: return _auroraPalette;
        case CACDockThemeGalaxy: return _galaxyPalette;
        case CACDockThemePulse:  return _pulsePalette;
        case CACDockThemeRunner: return _runnerPalette;    // v0.9.102
        case CACDockThemeBounce: return _bouncePalette;
        case CACDockThemeFirefly:return _fireflyPalette;
        case CACDockThemeRain:   return _rainPalette;
        default:                 return 0;
    }
}

/// 眼睛与造型二选一：眼主题显示两只眼，其余主题显示左右两枚造型。
/// 造型每次切换都重建（rebuild 内部会先清空，不会叠加）。
- (void)cacApplyThemeViews {
    @try {
        if (!_dockIcon) return;
        BOOL eye = (_dockTheme == CACDockThemeEye || _dockTheme == CACDockThemeNeon || _dockTheme == CACDockThemeJelly);
        BOOL showGlyphs = (_dockTheme >= CACDockThemeShip && _dockTheme <= CACDockThemeHeart);
        if (_dockEyeL) _dockEyeL.hidden = !eye;
        if (_dockEyeR) _dockEyeR.hidden = !eye;
        if (_glyphL)   _glyphL.hidden = !showGlyphs;
        if (_glyphR)   _glyphR.hidden = !showGlyphs;

        if (showGlyphs) {
            CGFloat sz = (_eyeSize >= 8.0 && _eyeSize <= 30.0) ? _eyeSize : 16.0;
            CGFloat sp = [self cacSpeedForTheme];
            NSInteger pal = [self cacPaletteForTheme];
            if (_glyphL) {
                _glyphL.theme = _dockTheme;
                _glyphL.palette = pal;
                _glyphL.speed = sp;
                _glyphL.glyphSize = sz;
                [_glyphL rebuild];
            }
            if (_glyphR) {
                _glyphR.theme = _dockTheme;
                _glyphR.palette = pal;
                _glyphR.speed = sp;
                _glyphR.glyphSize = sz;
                [_glyphR rebuild];
            }
        } else {
            // 切回小眼睛：把造型上的无限动画停掉，省电
            [_glyphL.layer removeAllAnimations];
            [_glyphR.layer removeAllAnimations];
        }
    } @catch (NSException *e) {}
}

/// 给胶囊背景叠主题特效。调用点只有一个：cacStartMeteors 建完流星之后。
/// 所有层都挂在 _dockSky（clipsToBounds=YES）里，不会飞到胶囊外面。
- (void)cacAddThemeFX {
    CALayer *host = _dockSky.layer;
    if (!host) return;
    CGFloat W = _dockSky.bounds.size.width, H = _dockSky.bounds.size.height;
    if (W < 8.0 || H < 6.0) return;
    CFTimeInterval now = CACurrentMediaTime();

    // ★ v0.9.100：分两遍画 ——「主题自带层」+「叠加层」。
    //   之前造型主题画完自己的背景就 return，导致星舰 / 猫咪 / 机器人上加不了别的特效；
    //   现在先画主题层，再把用户勾选的叠加特效逐个画上去，互不覆盖（各自独立的 layer/key）。
    NSInteger primary = -1;              // 主题层已经画过的特效编号，叠加时用来去重
    if (_dockTheme == CACDockThemeNeon) {
        primary = CACDockEyeStyleNeon;
    } else if (_dockTheme == CACDockThemeJelly) {
        primary = CACDockEyeStyleJelly;
    } else if (_dockTheme == CACDockThemeEye) {
        primary = _eyeStyle;
    } else if (_dockTheme >= CACDockThemeShip && _dockTheme <= CACDockThemeHeart) {
        [self cacAddGlyphThemeFXWithSize:W height:H now:now];
    } else {
        [self cacAddCreativeFXWithSize:W height:H now:now];
    }
    if (primary >= 0 && primary != CACDockEyeStyleOff)
        [self cacApplyFxStyle:(CACDockEyeStyle)primary width:W height:H now:now];

    // ── 叠加层：1 心跳 / 2 波浪 / 4 霓虹 / 8 果冻（设置里可多选）──
    static const NSInteger kFxBits[4]   = { 1, 2, 4, 8 };
    static const CACDockEyeStyle kFxSt[4] = {
        CACDockEyeStyleHeartbeat, CACDockEyeStyleWave, CACDockEyeStyleNeon, CACDockEyeStyleJelly
    };
    for (NSInteger i = 0; i < 4; i++) {
        if ((_fxMask & kFxBits[i]) == 0) continue;
        if ((NSInteger)kFxSt[i] == primary) continue;   // 主题层已经画过同一种，别叠两遍
        [self cacApplyFxStyle:kFxSt[i] width:W height:H now:now];
    }
}

/// 画「一种」背景特效。从 cacAddThemeFX 里拆出来，唯一目的就是能在一帧里叠加调用多次。
/// 所有层仍挂在 _dockSky 上；这里不碰主题层，只负责这一种特效自己的 layer + 动画。
- (void)cacApplyFxStyle:(CACDockEyeStyle)fxStyle width:(CGFloat)W height:(CGFloat)H now:(CFTimeInterval)now {
    CALayer *host = _dockSky.layer;
    if (!host) return;
    switch (fxStyle) {
        // ── 星光：7 颗小星错峰闪烁，节奏各不相同 ──
        case CACDockEyeStyleStarlight: {
            for (NSInteger i = 0; i < 7; i++) {
                CGFloat sz = 1.1 + (CGFloat)(rand() % 100) / 100.0 * 1.1;   // 1.1~2.2pt
                CALayer *star = [CALayer layer];
                star.bounds = CGRectMake(0, 0, sz, sz);
                star.cornerRadius = sz / 2.0;
                star.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.92].CGColor;
                star.position = CGPointMake(5.0 + (CGFloat)(rand() % 1000) / 1000.0 * (W - 10.0),
                                            3.0 + (CGFloat)(rand() % 1000) / 1000.0 * (H - 6.0));
                star.opacity = 0.0f;
                [host addSublayer:star];

                CGFloat d = 1.5 + (CGFloat)(rand() % 1000) / 1000.0 * 1.7;
                CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
                a.values = @[@0.0, @0.9, @0.0];
                a.keyTimes = @[@0.0, @0.45, @1.0];
                a.duration = d;
                a.repeatCount = HUGE_VALF;
                a.beginTime = now + (CGFloat)(rand() % 1000) / 1000.0 * d;
                a.removedOnCompletion = NO;
                [star addAnimation:a forKey:@"cacStarTwinkle"];
            }
            break;
        }

        // ── 心跳：整块背景按「咚—咚」双拍呼吸（第一拍重、第二拍轻）──
        case CACDockEyeStyleHeartbeat: {
            UIColor *c0 = [UIColor colorWithRed:1.0 green:0.18 blue:0.40 alpha:0.0];
            UIColor *c1 = [UIColor colorWithRed:1.0 green:0.18 blue:0.40 alpha:0.52];
            UIColor *c2 = [UIColor colorWithRed:1.0 green:0.18 blue:0.40 alpha:0.14];
            UIColor *c3 = [UIColor colorWithRed:1.0 green:0.18 blue:0.40 alpha:0.34];
            CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"backgroundColor"];
            a.values = @[(id)c0.CGColor, (id)c1.CGColor, (id)c2.CGColor, (id)c3.CGColor, (id)c0.CGColor];
            a.keyTimes = @[@0.0, @0.10, @0.26, @0.36, @0.58];
            a.duration = 1.15;
            a.repeatCount = HUGE_VALF;
            a.removedOnCompletion = NO;
            [_dockSky.layer addAnimation:a forKey:@"cacHeartbeat"];
            break;
        }

        // ── 波浪（v0.9.100 加强）：3 条青色波纹带，横向流动 + 上下轻微起伏 ──
        //   老实现只有 1pt 高、alpha 0.34，在 30pt 高的胶囊里几乎看不见，
        //   用户反馈「波浪主题没有波浪背景」就是这个原因。现在加粗到 3.2~4.4pt、
        //   峰值 alpha 0.62，并给每条各加一个相位错开的上下浮动。
        case CACDockEyeStyleWave: {
            for (NSInteger i = 0; i < 3; i++) {
                CGFloat th = (i == 0) ? 4.4 : 3.2;          // 最上面那条最粗
                CGFloat y0 = H * (0.36 + 0.21 * (CGFloat)i);
                CAGradientLayer *w = [CAGradientLayer layer];
                w.bounds = CGRectMake(0, 0, W * 0.92, th);
                w.cornerRadius = th / 2.0;
                w.startPoint = CGPointMake(0.0, 0.5);
                w.endPoint   = CGPointMake(1.0, 0.5);
                w.colors = @[(id)[UIColor colorWithRed:0.30 green:0.95 blue:0.82 alpha:0.0].CGColor,
                             (id)[UIColor colorWithRed:0.42 green:1.00 blue:0.90 alpha:0.62].CGColor,
                             (id)[UIColor colorWithRed:0.30 green:0.95 blue:0.82 alpha:0.0].CGColor];
                w.locations = @[@0.0, @0.5, @1.0];
                w.opacity = 0.92f;
                w.position = CGPointMake(W + W * 0.46, y0);
                [host addSublayer:w];

                CABasicAnimation *p = [CABasicAnimation animationWithKeyPath:@"position.x"];
                p.fromValue = @(W + W * 0.46);
                p.toValue   = @(-W * 0.46);
                p.duration  = 3.4 + 0.9 * (CGFloat)i;
                p.repeatCount = HUGE_VALF;
                p.beginTime = now + 0.45 * (CGFloat)i;
                p.removedOnCompletion = NO;
                [w addAnimation:p forKey:@"cacWaveFlow"];

                // 上下起伏：让波纹像水面而不是三条直线在平移
                CABasicAnimation *bob = [CABasicAnimation animationWithKeyPath:@"position.y"];
                bob.fromValue = @(y0 - 1.6);
                bob.toValue   = @(y0 + 1.6);
                bob.duration  = 1.5 + 0.35 * (CGFloat)i;
                bob.autoreverses = YES;
                bob.repeatCount = HUGE_VALF;
                bob.beginTime = now + 0.30 * (CGFloat)i;
                bob.removedOnCompletion = NO;
                [w addAnimation:bob forKey:@"cacWaveBob"];
            }
            break;
        }

        // ── 霓虹（v0.9.98 加强）：五色循环描边 + 同色外发光 + 双道彩色扫光 + 瞳孔同步变色 ──
        case CACDockEyeStyleNeon: {
            // 青 → 洋红 → 紫 → 金 → 青。高饱和 + 纯黑底，一眼就能看出在循环。
            NSArray *neon = @[(id)[UIColor colorWithRed:0.00 green:0.96 blue:1.00 alpha:1.0].CGColor,
                              (id)[UIColor colorWithRed:1.00 green:0.16 blue:0.86 alpha:1.0].CGColor,
                              (id)[UIColor colorWithRed:0.52 green:0.28 blue:1.00 alpha:1.0].CGColor,
                              (id)[UIColor colorWithRed:1.00 green:0.82 blue:0.18 alpha:1.0].CGColor,
                              (id)[UIColor colorWithRed:0.00 green:0.96 blue:1.00 alpha:1.0].CGColor];
            NSArray *keys = @[@0.0, @0.25, @0.50, @0.75, @1.0];

            // ① 描边
            CAKeyframeAnimation *bd = [CAKeyframeAnimation animationWithKeyPath:@"borderColor"];
            bd.values = neon;
            bd.keyTimes = keys;
            bd.duration = 2.8;
            bd.repeatCount = HUGE_VALF;
            bd.removedOnCompletion = NO;
            [_dockIcon.layer addAnimation:bd forKey:@"cacNeonBorder"];

            // ② 外发光：把黑投影换成彩色，颜色跟着走（比只改描边显眼得多）
            CAKeyframeAnimation *glow = [CAKeyframeAnimation animationWithKeyPath:@"shadowColor"];
            glow.values = neon;
            glow.keyTimes = keys;
            glow.duration = 2.8;
            glow.repeatCount = HUGE_VALF;
            glow.removedOnCompletion = NO;
            [_dockIcon.layer addAnimation:glow forKey:@"cacNeonGlow"];

            // ③ 瞳孔：同色系但压深，白底上仍看得清
            NSArray *pc = @[(id)[UIColor colorWithRed:0.00 green:0.42 blue:0.52 alpha:1.0].CGColor,
                            (id)[UIColor colorWithRed:0.52 green:0.02 blue:0.40 alpha:1.0].CGColor,
                            (id)[UIColor colorWithRed:0.24 green:0.08 blue:0.55 alpha:1.0].CGColor,
                            (id)[UIColor colorWithRed:0.52 green:0.38 blue:0.02 alpha:1.0].CGColor,
                            (id)[UIColor colorWithRed:0.00 green:0.42 blue:0.52 alpha:1.0].CGColor];
            for (NSInteger i = 0; i < 2; i++) {
                UIView *pupil = (i == 0) ? _dockPupilL : _dockPupilR;
                if (!pupil) continue;
                CAKeyframeAnimation *pa = [CAKeyframeAnimation animationWithKeyPath:@"backgroundColor"];
                pa.values = pc;
                pa.keyTimes = keys;
                pa.duration = 2.8;
                pa.repeatCount = HUGE_VALF;
                pa.removedOnCompletion = NO;
                [pupil.layer addAnimation:pa forKey:@"cacNeonPupil"];
            }

            // ④ 两道彩色扫光，相位差半个周期，来回「通电」
            for (NSInteger i = 0; i < 2; i++) {
                CAGradientLayer *sweep = [CAGradientLayer layer];
                sweep.bounds = CGRectMake(0, 0, W * 0.46, H * 1.7);
                sweep.startPoint = CGPointMake(0.0, 0.0);
                sweep.endPoint   = CGPointMake(1.0, 1.0);
                UIColor *c = (i == 0) ? [UIColor colorWithRed:0.00 green:0.96 blue:1.00 alpha:0.30]
                                      : [UIColor colorWithRed:1.00 green:0.16 blue:0.86 alpha:0.30];
                sweep.colors = @[(id)[UIColor clearColor].CGColor,
                                 (id)c.CGColor,
                                 (id)[UIColor clearColor].CGColor];
                sweep.locations = @[@0.0, @0.5, @1.0];
                sweep.transform = CATransform3DMakeRotation(16.0 * M_PI / 180.0, 0, 0, 1);
                sweep.position = CGPointMake(-W * 0.5, H / 2.0);
                [host addSublayer:sweep];

                CABasicAnimation *sp = [CABasicAnimation animationWithKeyPath:@"position.x"];
                sp.fromValue = @(-W * 0.50);
                sp.toValue   = @(W * 1.50);
                sp.duration  = 2.4;
                sp.beginTime = now + 1.2 * (CGFloat)i;
                sp.repeatCount = HUGE_VALF;
                sp.removedOnCompletion = NO;
                [sweep addAnimation:sp forKey:@"cacNeonSweep"];
            }
            break;
        }

        // ── 果冻：一团柔光在胶囊里上下弹，Q 弹的加减速 ──
        case CACDockEyeStyleJelly: {
            // ★ v0.9.98：三层同心圆代替径向渐变 —— 渐变层的 type/locations 在各 iOS 版本上
            //   行为不完全一致，这里只用最普通的 CALayer，稳且够柔。
            for (NSInteger i = 0; i < 3; i++) {
                CGFloat d = 26.0 - 6.0 * (CGFloat)i;
                CALayer *blob = [CALayer layer];
                blob.bounds = CGRectMake(0, 0, d, d);
                blob.cornerRadius = d / 2.0;
                blob.backgroundColor = [UIColor colorWithRed:1.0 green:0.78 blue:0.42
                                                       alpha:(0.09 + 0.07 * (CGFloat)i)].CGColor;
                blob.position = CGPointMake(W * 0.5, H * 0.5);
                [host addSublayer:blob];

                CAKeyframeAnimation *j = [CAKeyframeAnimation animationWithKeyPath:@"position.y"];
                j.values = @[@(H * 0.46), @(H * 0.74), @(H * 0.38), @(H * 0.68), @(H * 0.50)];
                j.keyTimes = @[@0.0, @0.18, @0.38, @0.56, @1.0];
                j.duration = 1.6 + 0.12 * (CGFloat)i;
                j.repeatCount = HUGE_VALF;
                j.beginTime = now + 0.10 * (CGFloat)i;
                j.removedOnCompletion = NO;
                [blob addAnimation:j forKey:@"cacJellyBounce"];

                CABasicAnimation *sc = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
                sc.fromValue = @0.90;
                sc.toValue   = @1.12;
                sc.duration  = 0.8 + 0.1 * (CGFloat)i;
                sc.autoreverses = YES;
                sc.repeatCount = HUGE_VALF;
                sc.removedOnCompletion = NO;
                [blob addAnimation:sc forKey:@"cacJellyScale"];
            }
            break;
        }

        default:
            break;
    }
}

#pragma mark 创意主题背景（v0.9.99：极光 / 星河 / 脉冲）

/// 三个「非左右双图标」的创意主题背景。只用 position / opacity / transform，
/// 不设置 timingFunctions（避免 CA 抛异常把 SpringBoard 带崩）。
- (void)cacAddCreativeFXWithSize:(CGFloat)W height:(CGFloat)H now:(CFTimeInterval)now {
    CALayer *host = _dockSky.layer;
    if (!host) return;
    CGFloat sp = [self cacSpeedForTheme];
    if (sp < 0.3) sp = 0.3; if (sp > 3.0) sp = 3.0;

    if (_dockTheme == CACDockThemeAurora) {
        UIColor *c0 = CACThemeAccent(CACDockThemeAurora, [self cacPaletteForTheme]);
        UIColor *c1 = CACClr(0.30, 1.00, 0.75, 1.0);
        UIColor *c2 = CACClr(0.70, 0.45, 1.00, 1.0);
        for (NSInteger i = 0; i < 3; i++) {
            UIColor *c = (i == 0) ? c0 : (i == 1) ? c1 : c2;
            CAGradientLayer *band = [CAGradientLayer layer];
            band.bounds = CGRectMake(0, 0, W * 1.5, H * 0.85);
            band.startPoint = CGPointMake(0.0, 0.5);
            band.endPoint   = CGPointMake(1.0, 0.5);
            band.colors = @[(id)[UIColor clearColor].CGColor,
                            (id)c.CGColor,
                            (id)[UIColor clearColor].CGColor];
            band.locations = @[@0.0, @0.5, @1.0];
            band.opacity = 0.0f;
            band.position = CGPointMake(W * 0.5, H * 0.5);
            [host addSublayer:band];

            CABasicAnimation *px = [CABasicAnimation animationWithKeyPath:@"position.x"];
            px.fromValue = @(-W * 0.30); px.toValue = @(W * 1.30);
            px.duration  = MAX(2.4, 5.5 / sp); px.repeatCount = HUGE_VALF;
            px.beginTime = now + 0.7 * (CGFloat)i; px.removedOnCompletion = NO;
            [band addAnimation:px forKey:@"cacAuroraX"];

            CAKeyframeAnimation *op = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
            op.values = @[@0.0, @0.55, @0.0]; op.keyTimes = @[@0.0, @0.5, @1.0];
            op.duration = MAX(2.0, 4.2 / sp); op.repeatCount = HUGE_VALF;
            op.beginTime = now + 0.7 * (CGFloat)i; op.removedOnCompletion = NO;
            [band addAnimation:op forKey:@"cacAuroraOp"];

            CABasicAnimation *py = [CABasicAnimation animationWithKeyPath:@"position.y"];
            py.fromValue = @(H * 0.34); py.toValue = @(H * 0.66);
            py.duration = MAX(1.6, 3.2 / sp); py.autoreverses = YES;
            py.repeatCount = HUGE_VALF; py.removedOnCompletion = NO;
            [band addAnimation:py forKey:@"cacAuroraY"];
        }
        return;
    }

    if (_dockTheme == CACDockThemeGalaxy) {
        UIColor *g = CACThemeAccent(CACDockThemeGalaxy, [self cacPaletteForTheme]);
        for (NSInteger i = 0; i < 3; i++) {
            CGFloat d = 30.0 - 8.0 * (CGFloat)i;
            CALayer *neb = [CALayer layer];
            neb.bounds = CGRectMake(0, 0, d, d);
            neb.cornerRadius = d / 2.0;
            neb.backgroundColor = [g colorWithAlphaComponent:0.05 + 0.04 * (CGFloat)i].CGColor;
            neb.position = CGPointMake(W * 0.5, H * 0.5);
            [host addSublayer:neb];
        }
        for (NSInteger i = 0; i < 26; i++) {
            CGFloat sz = 1.0 + (CGFloat)(rand() % 100) / 100.0 * 1.6;
            CALayer *star = [CALayer layer];
            star.bounds = CGRectMake(0, 0, sz, sz);
            star.cornerRadius = sz / 2.0;
            star.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.9].CGColor;
            star.position = CGPointMake(3.0 + (CGFloat)(rand() % 1000) / 1000.0 * (W - 6.0), H + 4.0);
            [host addSublayer:star];

            CABasicAnimation *ay = [CABasicAnimation animationWithKeyPath:@"position.y"];
            ay.fromValue = @(H + 4.0); ay.toValue = @(-6.0);
            ay.duration = MAX(3.0, 7.0 / sp) + (CGFloat)(rand() % 100) / 100.0 * 3.0;
            ay.repeatCount = HUGE_VALF; ay.beginTime = now + (CGFloat)(rand() % 100) / 100.0 * 4.0;
            ay.removedOnCompletion = NO;
            [star addAnimation:ay forKey:@"cacGalaxyY"];

            CAKeyframeAnimation *tw = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
            tw.values = @[@0.0, @0.9, @0.0]; tw.keyTimes = @[@0.0, @0.5, @1.0];
            tw.duration = 1.5 + (CGFloat)(rand() % 100) / 100.0 * 1.5; tw.repeatCount = HUGE_VALF;
            tw.beginTime = now + (CGFloat)(rand() % 100) / 100.0 * 3.0; tw.removedOnCompletion = NO;
            [star addAnimation:tw forKey:@"cacGalaxyTw"];
        }
        return;
    }

    if (_dockTheme == CACDockThemePulse) {
        UIColor *p = CACThemeAccent(CACDockThemePulse, [self cacPaletteForTheme]);
        CGPoint ctr = CGPointMake(W * 0.5, H * 0.5);
        CALayer *core = [CALayer layer];
        CGFloat cd = 18.0;
        core.bounds = CGRectMake(0, 0, cd, cd);
        core.cornerRadius = cd / 2.0;
        core.backgroundColor = [p colorWithAlphaComponent:0.5].CGColor;
        core.position = ctr;
        [host addSublayer:core];
        CABasicAnimation *cs = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        cs.fromValue = @0.7; cs.toValue = @1.15; cs.duration = MAX(1.0, 2.0 / sp);
        cs.autoreverses = YES; cs.repeatCount = HUGE_VALF; cs.removedOnCompletion = NO;
        [core addAnimation:cs forKey:@"cacPulseCore"];
        for (NSInteger i = 0; i < 2; i++) {
            CAShapeLayer *ring = [CAShapeLayer layer];
            ring.bounds = CGRectMake(0, 0, 30.0, 30.0);
            ring.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 30.0, 30.0)].CGPath;
            ring.strokeColor = p.CGColor; ring.lineWidth = 1.2; ring.fillColor = [UIColor clearColor].CGColor;
            ring.position = ctr;
            [host addSublayer:ring];
            CABasicAnimation *rs = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
            rs.fromValue = @0.3; rs.toValue = @1.8; rs.duration = MAX(1.6, 3.0 / sp);
            rs.beginTime = now + 1.5 * (CGFloat)i; rs.repeatCount = HUGE_VALF; rs.removedOnCompletion = NO;
            [ring addAnimation:rs forKey:@"cacPulseRingS"];
            CABasicAnimation *ro = [CABasicAnimation animationWithKeyPath:@"opacity"];
            ro.fromValue = @0.8; ro.toValue = @0.0; ro.duration = MAX(1.6, 3.0 / sp);
            ro.beginTime = now + 1.5 * (CGFloat)i; ro.repeatCount = HUGE_VALF; ro.removedOnCompletion = NO;
            [ring addAnimation:ro forKey:@"cacPulseRingO"];
        }
        return;
    }

    // ══════════ v0.9.102：4 个「玩」主题 ══════════

    // ── 小人跑酷：火柴人沿胶囊底边跑，隔一会儿起跳并翻一个跟头 ──
    if (_dockTheme == CACDockThemeRunner) {
        UIColor *ac = CACThemeAccent(CACDockThemeRunner, [self cacPaletteForTheme]);
        CGFloat gy = H - 2.0;

        CALayer *ground = [CALayer layer];
        ground.bounds = CGRectMake(0, 0, W, 0.7);
        ground.backgroundColor = [ac colorWithAlphaComponent:0.30].CGColor;
        ground.position = CGPointMake(W * 0.5, gy);
        [host addSublayer:ground];

        // 两层容器：外层只改 position.x，内层只改 position.y + 旋转。
        // 同一个 layer 上同时挂 position.x 和 position.y 两条动画会互相顶掉。
        CALayer *root = [CALayer layer];
        root.bounds = CGRectMake(0, 0, 14.0, 20.0);
        root.position = CGPointMake(-9.0, gy - 10.0);
        root.opacity = 0.0f;
        [host addSublayer:root];

        CALayer *fig = [CALayer layer];
        fig.bounds = CGRectMake(0, 0, 14.0, 20.0);
        fig.position = CGPointMake(7.0, 10.0);
        [root addSublayer:fig];

        CALayer *head = [CALayer layer];
        head.bounds = CGRectMake(0, 0, 5.2, 5.2);
        head.cornerRadius = 2.6;
        head.backgroundColor = ac.CGColor;
        head.position = CGPointMake(7.0, 3.0);
        [fig addSublayer:head];

        CALayer *torso = [CALayer layer];
        torso.bounds = CGRectMake(0, 0, 1.7, 7.2);
        torso.cornerRadius = 0.85;
        torso.backgroundColor = ac.CGColor;
        torso.position = CGPointMake(7.0, 9.6);
        [fig addSublayer:torso];

        CGFloat limbLen[4] = { 6.6, 6.6, 5.2, 5.2 };      // 腿 / 腿 / 手 / 手
        CGFloat limbY[4]   = { 12.6, 12.6, 7.8, 7.8 };
        CGFloat limbPh[4]  = { 0.0, 0.5, 0.25, 0.75 };     // 对角同相，才像在跑
        CGFloat swing = MAX(0.10, 0.17 / sp);
        for (NSInteger i = 0; i < 4; i++) {
            CALayer *l = [CALayer layer];
            l.bounds = CGRectMake(0, 0, 1.7, limbLen[i]);
            l.anchorPoint = CGPointMake(0.5, 0.0);         // 绕「肩 / 胯」转
            l.position = CGPointMake(7.0, limbY[i]);
            l.cornerRadius = 0.85;
            l.backgroundColor = [ac colorWithAlphaComponent:0.92].CGColor;
            [fig addSublayer:l];

            CABasicAnimation *sw = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            sw.fromValue = @(-0.55);
            sw.toValue   = @(0.55);
            sw.duration  = swing;
            sw.autoreverses = YES;
            sw.repeatCount  = HUGE_VALF;
            sw.beginTime    = now + limbPh[i] * swing;
            sw.removedOnCompletion = NO;
            [l addAnimation:sw forKey:@"cacRunLimb"];
        }

        CGFloat runD = MAX(1.8, 4.8 / sp);
        CABasicAnimation *rx = [CABasicAnimation animationWithKeyPath:@"position.x"];
        rx.fromValue = @(-9.0);
        rx.toValue   = @(W + 9.0);
        rx.duration  = runD;
        rx.repeatCount = HUGE_VALF;
        rx.removedOnCompletion = NO;
        [root addAnimation:rx forKey:@"cacRunX"];

        // 跑到右端会瞬移回左端，用淡入淡出把这一下藏掉
        CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        fade.values   = @[@0.0, @1.0, @1.0, @0.0];
        fade.keyTimes = @[@0.0, @0.10, @0.90, @1.0];
        fade.duration = runD;
        fade.repeatCount = HUGE_VALF;
        fade.removedOnCompletion = NO;
        [root addAnimation:fade forKey:@"cacRunFade"];

        CGFloat jumpD = MAX(1.4, 3.0 / sp);
        CAKeyframeAnimation *jump = [CAKeyframeAnimation animationWithKeyPath:@"position.y"];
        jump.values   = @[@10.0, @10.0, @3.2, @10.0];
        jump.keyTimes = @[@0.0, @0.60, @0.80, @1.0];
        jump.duration = jumpD;
        jump.repeatCount = HUGE_VALF;
        jump.removedOnCompletion = NO;
        [fig addAnimation:jump forKey:@"cacRunJump"];

        CAKeyframeAnimation *flip = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
        flip.values   = @[@0.0, @0.0, @(2.0 * M_PI)];
        flip.keyTimes = @[@0.0, @0.60, @1.0];
        flip.duration = jumpD;
        flip.repeatCount = HUGE_VALF;
        flip.removedOnCompletion = NO;
        [fig addAnimation:flip forKey:@"cacRunFlip"];
        return;
    }

    // ── 弹球：小球横向穿过胶囊，越弹越低，触底压扁 ──
    if (_dockTheme == CACDockThemeBounce) {
        UIColor *ac = CACThemeAccent(CACDockThemeBounce, [self cacPaletteForTheme]);
        CGFloat d = 8.0;
        CGFloat bot  = H - d * 0.5 - 1.6;
        CGFloat top1 = 4.2, top2 = 7.4, top3 = 9.8;

        CALayer *glow = [CALayer layer];
        glow.bounds = CGRectMake(0, 0, d * 2.2, d * 2.2);
        glow.cornerRadius = d * 1.1;
        glow.backgroundColor = [ac colorWithAlphaComponent:0.20].CGColor;
        glow.position = CGPointMake(-2.0, bot);
        [host addSublayer:glow];

        CALayer *ball = [CALayer layer];
        ball.bounds = CGRectMake(0, 0, d, d);
        ball.cornerRadius = d / 2.0;
        ball.backgroundColor = ac.CGColor;
        ball.position = CGPointMake(-2.0, bot);
        [host addSublayer:ball];

        CGFloat dur = MAX(1.3, 3.2 / sp);
        CABasicAnimation *bx = [CABasicAnimation animationWithKeyPath:@"position.x"];
        bx.fromValue = @(-2.0);
        bx.toValue   = @(W + 2.0);
        bx.duration  = dur;
        bx.repeatCount = HUGE_VALF;
        bx.removedOnCompletion = NO;
        [ball addAnimation:bx forKey:@"cacBallX"];
        [glow addAnimation:bx forKey:@"cacBallXG"];

        CAKeyframeAnimation *by = [CAKeyframeAnimation animationWithKeyPath:@"position.y"];
        by.values   = @[@(bot), @(top1), @(bot), @(top2), @(bot), @(top3), @(bot)];
        by.keyTimes = @[@0.0, @0.16, @0.33, @0.52, @0.70, @0.86, @1.0];
        by.duration = dur;
        by.repeatCount = HUGE_VALF;
        by.removedOnCompletion = NO;
        [ball addAnimation:by forKey:@"cacBallY"];
        [glow addAnimation:by forKey:@"cacBallYG"];

        // 触底压扁 / 升空拉长，和上面的 keyTimes 对齐
        CAKeyframeAnimation *sq = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.y"];
        sq.values   = @[@0.62, @1.18, @0.62, @1.12, @0.62, @1.06, @0.62];
        sq.keyTimes = by.keyTimes;
        sq.duration = dur;
        sq.repeatCount = HUGE_VALF;
        sq.removedOnCompletion = NO;
        [ball addAnimation:sq forKey:@"cacBallSquash"];
        return;
    }

    // ── 萤火：六只萤火虫随机游走，各自明灭 ──
    if (_dockTheme == CACDockThemeFirefly) {
        UIColor *ac = CACThemeAccent(CACDockThemeFirefly, [self cacPaletteForTheme]);
        for (NSInteger i = 0; i < 6; i++) {
            CGPoint p0 = CGPointMake(6.0 + (CGFloat)(rand() % 1000) / 1000.0 * (W - 12.0),
                                     5.0 + (CGFloat)(rand() % 1000) / 1000.0 * (H - 10.0));
            CALayer *fly = [CALayer layer];
            fly.bounds = CGRectMake(0, 0, 9.0, 9.0);
            fly.position = p0;
            [host addSublayer:fly];

            CALayer *halo = [CALayer layer];
            halo.bounds = CGRectMake(0, 0, 9.0, 9.0);
            halo.cornerRadius = 4.5;
            halo.backgroundColor = [ac colorWithAlphaComponent:0.22].CGColor;
            halo.position = CGPointMake(4.5, 4.5);
            [fly addSublayer:halo];

            CALayer *core = [CALayer layer];
            core.bounds = CGRectMake(0, 0, 2.4, 2.4);
            core.cornerRadius = 1.2;
            core.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.95].CGColor;
            core.position = CGPointMake(4.5, 4.5);
            [fly addSublayer:core];

            NSMutableArray *pts = [NSMutableArray array];
            NSMutableArray *tms = [NSMutableArray array];
            [pts addObject:[NSValue valueWithCGPoint:p0]];
            [tms addObject:@0.0];
            for (NSInteger k = 1; k <= 3; k++) {           // 三个中间点，最后回到起点
                CGFloat px = 4.0 + (CGFloat)(rand() % 1000) / 1000.0 * (W - 8.0);
                CGFloat py = 4.0 + (CGFloat)(rand() % 1000) / 1000.0 * (H - 8.0);
                [pts addObject:[NSValue valueWithCGPoint:CGPointMake(px, py)]];
                [tms addObject:@((CGFloat)k / 4.0)];
            }
            [pts addObject:[NSValue valueWithCGPoint:p0]];
            [tms addObject:@1.0];

            CAKeyframeAnimation *mv = [CAKeyframeAnimation animationWithKeyPath:@"position"];
            mv.values   = pts;
            mv.keyTimes = tms;
            mv.duration = MAX(2.4, 6.0 / sp) + (CGFloat)(rand() % 100) / 100.0 * 2.0;
            mv.repeatCount = HUGE_VALF;
            mv.beginTime = now + (CGFloat)(rand() % 100) / 100.0 * 2.0;
            mv.removedOnCompletion = NO;
            [fly addAnimation:mv forKey:@"cacFlyMove"];

            CAKeyframeAnimation *gl = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
            gl.values   = @[@0.15, @1.0, @0.30, @0.90, @0.15];
            gl.keyTimes = @[@0.0, @0.28, @0.52, @0.76, @1.0];
            gl.duration = MAX(1.4, 3.2 / sp) + (CGFloat)(rand() % 100) / 100.0 * 1.2;
            gl.repeatCount = HUGE_VALF;
            gl.beginTime = now + (CGFloat)(rand() % 100) / 100.0 * 1.5;
            gl.removedOnCompletion = NO;
            [fly addAnimation:gl forKey:@"cacFlyGlow"];
        }
        return;
    }

    // ── 雨夜：斜雨落下 + 隔几秒一道闪电 ──
    if (_dockTheme == CACDockThemeRain) {
        UIColor *ac = CACThemeAccent(CACDockThemeRain, [self cacPaletteForTheme]);
        for (NSInteger i = 0; i < 10; i++) {
            CGFloat len = 5.0 + (CGFloat)(rand() % 100) / 100.0 * 5.0;
            CGFloat a   = 0.45 + (CGFloat)(rand() % 100) / 100.0 * 0.35;
            CALayer *drop = [CALayer layer];
            drop.bounds = CGRectMake(0, 0, 1.1, len);
            drop.cornerRadius = 0.55;
            drop.backgroundColor = [ac colorWithAlphaComponent:a].CGColor;
            drop.position = CGPointMake(2.0 + (CGFloat)(rand() % 1000) / 1000.0 * (W - 4.0), -len - 2.0);
            drop.transform = CATransform3DMakeRotation(-10.0 * M_PI / 180.0, 0, 0, 1);
            [host addSublayer:drop];

            CABasicAnimation *fy = [CABasicAnimation animationWithKeyPath:@"position.y"];
            fy.fromValue = @(-len - 2.0);
            fy.toValue   = @(H + len + 2.0);
            fy.duration  = MAX(0.35, (0.95 / sp) * (0.70 + (CGFloat)(rand() % 100) / 100.0 * 0.70));
            fy.beginTime = now + (CGFloat)(rand() % 100) / 100.0 * 1.2;
            fy.repeatCount = HUGE_VALF;
            fy.removedOnCompletion = NO;
            [drop addAnimation:fy forKey:@"cacRainFall"];
        }

        CALayer *flash = [CALayer layer];
        flash.bounds = CGRectMake(0, 0, W, H);
        flash.backgroundColor = [UIColor colorWithWhite:1.0 alpha:1.0].CGColor;
        flash.opacity = 0.0f;
        flash.position = CGPointMake(W * 0.5, H * 0.5);
        [host addSublayer:flash];

        CAKeyframeAnimation *fl = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        fl.values   = @[@0.0, @0.0, @0.55, @0.0, @0.32, @0.0, @0.0];
        fl.keyTimes = @[@0.0, @0.80, @0.84, @0.87, @0.90, @0.94, @1.0];
        fl.duration = MAX(3.0, 7.0 / sp);
        fl.repeatCount = HUGE_VALF;
        fl.beginTime = now + 1.2;
        fl.removedOnCompletion = NO;
        [flash addAnimation:fl forKey:@"cacRainFlash"];
        return;
    }
}

#pragma mark 造型主题的背景（v0.9.98）


/// 六个造型主题各自的背景动效。全部只用 position / opacity / backgroundColor，
/// 不设 timingFunctions —— 上一版果冻的崩溃就是 timingFunctions 数量写错导致的。
- (void)cacAddGlyphThemeFXWithSize:(CGFloat)W height:(CGFloat)H now:(CFTimeInterval)now {
    CALayer *host = _dockSky.layer;
    if (!host) return;
    UIColor *accent = CACThemeAccent(_dockTheme, [self cacPaletteForTheme]);

    switch (_dockTheme) {
        // 星舰：三条细星流从右向左快速掠过
        case CACDockThemeShip: {
            CGFloat sp = (_shipSpeed > 0.3) ? _shipSpeed : 1.0;
            for (NSInteger i = 0; i < 3; i++) {
                CAGradientLayer *st = [CAGradientLayer layer];
                st.bounds = CGRectMake(0, 0, W * 0.60, 1.0);
                st.startPoint = CGPointMake(0.0, 0.5);
                st.endPoint   = CGPointMake(1.0, 0.5);
                st.colors = @[(id)[UIColor clearColor].CGColor,
                              (id)[UIColor colorWithWhite:0.85 alpha:0.60].CGColor,
                              (id)[UIColor clearColor].CGColor];
                st.locations = @[@0.0, @0.5, @1.0];
                st.position = CGPointMake(W * 1.2, H * (0.28 + 0.26 * (CGFloat)i));
                [host addSublayer:st];

                CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.x"];
                a.fromValue = @(W * 1.15);
                a.toValue   = @(-W * 0.25);
                a.duration  = MAX(0.55, 1.0 / sp);
                a.beginTime = now + 0.28 * (CGFloat)i;
                a.repeatCount = HUGE_VALF;
                a.removedOnCompletion = NO;
                [st addAnimation:a forKey:@"cacShipStream"];
            }
            break;
        }

        // 猫咪：暖光呼吸
        case CACDockThemeCat: {
            CGFloat sp = (_catSpeed > 0.3) ? _catSpeed : 1.0;
            CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"backgroundColor"];
            a.values = @[(id)[UIColor clearColor].CGColor,
                         (id)[accent colorWithAlphaComponent:0.22].CGColor,
                         (id)[UIColor clearColor].CGColor];
            a.keyTimes = @[@0.0, @0.5, @1.0];
            a.duration = MAX(1.2, 2.6 / sp);
            a.repeatCount = HUGE_VALF;
            a.removedOnCompletion = NO;
            [host addAnimation:a forKey:@"cacCatGlow"];
            break;
        }

        // 机器人：一条横向扫描带自上而下
        case CACDockThemeRobot: {
            CGFloat sp = (_robotSpeed > 0.3) ? _robotSpeed : 1.0;
            CAGradientLayer *band = [CAGradientLayer layer];
            band.bounds = CGRectMake(0, 0, W, 5.0);
            band.startPoint = CGPointMake(0.5, 0.0);
            band.endPoint   = CGPointMake(0.5, 1.0);
            band.colors = @[(id)[UIColor clearColor].CGColor,
                            (id)[accent colorWithAlphaComponent:0.35].CGColor,
                            (id)[UIColor clearColor].CGColor];
            band.locations = @[@0.0, @0.5, @1.0];
            band.position = CGPointMake(W / 2.0, -3.0);
            [host addSublayer:band];

            CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.y"];
            a.fromValue = @(-3.0);
            a.toValue   = @(H + 3.0);
            a.duration  = MAX(0.7, 1.7 / sp);
            a.repeatCount = HUGE_VALF;
            a.removedOnCompletion = NO;
            [band addAnimation:a forKey:@"cacRobotSweep"];
            break;
        }

        // 水母：四颗小气泡缓缓上升
        case CACDockThemeMedusa: {
            CGFloat sp = (_medusaSpeed > 0.3) ? _medusaSpeed : 1.0;
            for (NSInteger i = 0; i < 4; i++) {
                CGFloat d = 1.6 + (CGFloat)(rand() % 100) / 100.0 * 2.2;
                CALayer *b = [CALayer layer];
                b.bounds = CGRectMake(0, 0, d, d);
                b.cornerRadius = d / 2.0;
                b.backgroundColor = [accent colorWithAlphaComponent:0.55].CGColor;
                b.position = CGPointMake(W * (0.12 + 0.24 * (CGFloat)i), H + 4.0);
                [host addSublayer:b];

                CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.y"];
                a.fromValue = @(H + 4.0);
                a.toValue   = @(-6.0);
                a.duration  = MAX(1.4, (2.0 + 0.5 * (CGFloat)i) / sp);
                a.beginTime = now + 0.55 * (CGFloat)i;
                a.repeatCount = HUGE_VALF;
                a.removedOnCompletion = NO;
                [b addAnimation:a forKey:@"cacMedusaBubble"];

                CABasicAnimation *o = [CABasicAnimation animationWithKeyPath:@"opacity"];
                o.fromValue = @0.0;
                o.toValue   = @0.85;
                o.duration  = 0.6;
                o.autoreverses = YES;
                o.repeatCount = HUGE_VALF;
                o.removedOnCompletion = NO;
                [b addAnimation:o forKey:@"cacMedusaBubbleFade"];
            }
            break;
        }

        // 幽灵：一团雾光左右飘，幅度由「漂浮幅度」决定
        case CACDockThemeGhost: {
            CALayer *fog = [CALayer layer];
            fog.bounds = CGRectMake(0, 0, 24.0, 18.0);
            fog.cornerRadius = 9.0;
            fog.backgroundColor = [accent colorWithAlphaComponent:0.16].CGColor;
            fog.position = CGPointMake(W * 0.35, H * 0.5);
            [host addSublayer:fog];

            CGFloat amp = _ghostFloat;
            if (amp < 2.0) amp = 2.0;
            if (amp > 14.0) amp = 14.0;
            CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.x"];
            a.fromValue = @(W * 0.35 - amp);
            a.toValue   = @(W * 0.35 + amp);
            a.duration  = 2.6;
            a.autoreverses = YES;
            a.repeatCount = HUGE_VALF;
            a.removedOnCompletion = NO;
            [fog addAnimation:a forKey:@"cacGhostFog"];
            break;
        }

        // 爱心：背景心跳光晕
        case CACDockThemeHeart: {
            CGFloat hr = (_heartRate > 0.3) ? _heartRate : 1.0;
            CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"backgroundColor"];
            a.values = @[(id)[accent colorWithAlphaComponent:0.0].CGColor,
                         (id)[accent colorWithAlphaComponent:0.50].CGColor,
                         (id)[accent colorWithAlphaComponent:0.12].CGColor,
                         (id)[accent colorWithAlphaComponent:0.0].CGColor];
            a.keyTimes = @[@0.0, @0.10, @0.28, @0.52];
            a.duration = MAX(0.7, 1.2 / hr);
            a.repeatCount = HUGE_VALF;
            a.removedOnCompletion = NO;
            [host addAnimation:a forKey:@"cacHeartGlow"];
            break;
        }

        default:
            break;
    }
}

/// 造一只眼睛：白色圆角眼白 + 深色瞳孔，瞳孔初始居中。
- (UIView *)cacMakeEye {
    CGFloat s = (_eyeSize >= 8.0 && _eyeSize <= 26.0) ? _eyeSize : 16.0;
    UIView *eye = [[UIView alloc] initWithFrame:CGRectMake(0, 0, s, s)];
    eye.backgroundColor = [UIColor whiteColor];
    eye.layer.cornerRadius = s / 2.0;
    eye.clipsToBounds = YES;                  // 瞳孔滑动不出框
    eye.userInteractionEnabled = NO;
    CGFloat ps = MAX(3.0, s * 0.375);
    UIView *pupil = [[UIView alloc] initWithFrame:CGRectMake((s - ps) / 2.0, (s - ps) / 2.0, ps, ps)];
    pupil.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1.0];
    pupil.layer.cornerRadius = ps / 2.0;
    pupil.userInteractionEnabled = NO;
    [eye addSubview:pupil];
    return eye;
}

/// ★ v0.9.96：按「动效 + 速度」重建眨眼定时器。
///   间隔 = 2.1s / 速度，夹在 0.35~12s；「关闭」动效直接不建（零开销）。
///   速度改了必须重建 —— NSTimer 的间隔不能就地改。
- (void)cacRestartEyeTimer {
    @try {
        if (_dockEyeTimer) { [_dockEyeTimer invalidate]; _dockEyeTimer = nil; }
        // ★ v0.9.98：造型主题由自己的 CA 动画驱动，不再需要眼动定时器
        if (_dockTheme != CACDockThemeEye) return;
        if (_eyeStyle == CACDockEyeStyleOff) return;
        CGFloat sp = (_eyeSpeed > 0.05) ? _eyeSpeed : 1.0;
        // ★ v0.9.97：基础间隔改由「眨眼频率」决定，动画速度继续当整体倍率。
        //   默认 2.1 / 1.0 = 2.1s，和 v0.9.96 完全一致（老用户不会觉得变了节奏）。
        CGFloat base = (_blinkInterval > 0.05) ? _blinkInterval : 2.1;
        NSTimeInterval iv = base / sp;
        if (iv < 0.30) iv = 0.30;
        if (iv > 20.0) iv = 20.0;
        _dockEyeTimer = [NSTimer scheduledTimerWithTimeInterval:iv
                                                        target:self
                                                      selector:@selector(cacTickEyes)
                                                      userInfo:nil repeats:YES];
        // 手感更顺：拖动 / 滚动时也让定时器照常跑（默认 RunLoopDefaultMode 会被手势打断）
        @try { [[NSRunLoop mainRunLoop] addTimer:_dockEyeTimer forMode:NSRunLoopCommonModes]; }
        @catch (NSException *e) {}
    } @catch (NSException *e) {}
}

/// 眼睛动效。**风格由 `timeFloatEyeStyle` 决定，节奏由 `timeFloatEyeSpeed` + `timeFloatEyeBlinkInterval` 决定。**
///   · 灵动（默认）：瞳孔随机游走，约 30% 概率顺带眨一下；
///   · 凝视：瞳孔极小幅左右扫视（像在看时间），绝不眨眼；
///   · 眨眼：瞳孔不动，每次必眨、偶尔连眨两下；
///   · 好奇：瞳孔放大到 1.35 再收回（配合游走），偶尔眨眼；
///   · 星光：瞳孔慢扫，背景星点错峰闪烁；
///   · 心跳：瞳孔随「咚—咚」两拍轻缩，背景粉红呼吸；
///   · 波浪：瞳孔左右随波漂，背景青波横向流动；
///   · 霓虹：描边与瞳孔循环变色 + 瞳孔呼吸；
///   · 果冻：瞳孔弹性 Q 弹，背景柔光上下跳；
///   · 关闭：cacRestartEyeTimer 根本不建定时器，这里不会被调到。
/// 图标隐藏时不做事（省电）。
- (void)cacTickEyes {
    if (!_dockIcon || _dockIcon.hidden || !_dockPupilL || !_dockPupilR) return;
    if (_dockTheme != CACDockThemeEye) return;
    if (_eyeStyle == CACDockEyeStyleOff) return;

    CGFloat sp = (_eyeSpeed > 0.05) ? _eyeSpeed : 1.0;
    CGFloat d  = 0.34 / sp;                  // 单段动画时长（速度越大越短）
    if (d < 0.06) d = 0.06;

    // ── 瞳孔位移 ──
    // ★ v0.9.97：改成 switch 决定「动不动 / 幅度 / 纵向比例」，
    //   否则每加一个主题都要在 if 里补一个条件，早晚漏。
    BOOL movePupil = YES;
    CGFloat range = 2.2, yRatio = 0.6;
    switch (_eyeStyle) {
        case CACDockEyeStyleGaze:      range = 1.4; yRatio = 0.0; break;
        case CACDockEyeStyleBlink:     movePupil = NO; break;
        case CACDockEyeStyleHeartbeat: movePupil = NO; break;   // 心跳只做缩放
        case CACDockEyeStyleJelly:     movePupil = NO; break;   // 果冻只做弹性
        case CACDockEyeStyleStarlight: range = 2.0; yRatio = 0.5; break;
        case CACDockEyeStyleWave:      range = 2.6; yRatio = 0.0; break;   // 随波只左右
        case CACDockEyeStyleNeon:      range = 1.8; yRatio = 0.4; break;
        default: break;
    }
    if (movePupil) {
        CGFloat ox = ((CGFloat)(rand() % 100) / 100.0 * 2.0 - 1.0) * range;
        CGFloat oy = ((CGFloat)(rand() % 100) / 100.0 * 2.0 - 1.0) * (range * yRatio);
        CGFloat mx = 3.0, my = 2.0;
        if (ox < -mx) ox = -mx; if (ox > mx) ox = mx;
        if (oy < -my) oy = -my; if (oy > my) oy = my;
        [UIView animateWithDuration:d delay:0.0 options:UIViewAnimationOptionCurveEaseInOut
                         animations:^{
            self->_dockPupilL.transform = CGAffineTransformMakeTranslation(ox, oy);
            self->_dockPupilR.transform = CGAffineTransformMakeTranslation(ox, oy);
        } completion:^(BOOL f){
            [UIView animateWithDuration:d delay:(1.1 / sp) options:UIViewAnimationOptionCurveEaseInOut
                             animations:^{
                self->_dockPupilL.transform = CGAffineTransformIdentity;
                self->_dockPupilR.transform = CGAffineTransformIdentity;
            } completion:nil];
        }];
    } else {
        _dockPupilL.transform = CGAffineTransformIdentity;
        _dockPupilR.transform = CGAffineTransformIdentity;
    }

    // ── 眨眼 ──
    BOOL wantBlink = NO;
    switch (_eyeStyle) {
        case CACDockEyeStyleLively:    wantBlink = ((rand() % 100) < 30); break;
        case CACDockEyeStyleGaze:      wantBlink = NO;                    break;
        case CACDockEyeStyleBlink:     wantBlink = YES;                   break;
        case CACDockEyeStylePulse:     wantBlink = ((rand() % 100) < 45); break;
        case CACDockEyeStyleStarlight: wantBlink = ((rand() % 100) < 25); break;
        case CACDockEyeStyleHeartbeat: wantBlink = ((rand() % 100) < 18); break;
        case CACDockEyeStyleWave:      wantBlink = ((rand() % 100) < 15); break;
        case CACDockEyeStyleNeon:      wantBlink = ((rand() % 100) < 15); break;
        case CACDockEyeStyleJelly:     wantBlink = ((rand() % 100) < 35); break;
        default: break;
    }
    // ★ v0.9.97：闭眼厚度可调（0.03≈一条缝，0.60≈半闭）。默认 0.12 = 老样子。
    CGFloat blinkScale = (_blinkScale > 0.01) ? _blinkScale : 0.12;
    if (blinkScale > 0.9) blinkScale = 0.9;

    if (wantBlink) {
        CGFloat bc = 0.10 / sp, bo = 0.12 / sp;
        if (bc < 0.03) bc = 0.03;
        if (bo < 0.04) bo = 0.04;
        [UIView animateWithDuration:bc delay:0.0 options:0 animations:^{
            self->_dockEyeL.transform = CGAffineTransformMakeScale(1.0, blinkScale);
            self->_dockEyeR.transform = CGAffineTransformMakeScale(1.0, blinkScale);
        } completion:^(BOOL f2){
            [UIView animateWithDuration:bo delay:0.0 options:0 animations:^{
                self->_dockEyeL.transform = CGAffineTransformIdentity;
                self->_dockEyeR.transform = CGAffineTransformIdentity;
            } completion:nil];
        }];
        // 眨眼风格偶尔连眨两下，更像活物
        if (_eyeStyle == CACDockEyeStyleBlink && (rand() % 100) < 40) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((bc + bo + 0.10 / sp) * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (self->_dockIcon && !self->_dockIcon.hidden) {
                    [UIView animateWithDuration:bc delay:0.0 options:0 animations:^{
                        self->_dockEyeL.transform = CGAffineTransformMakeScale(1.0, blinkScale);
                        self->_dockEyeR.transform = CGAffineTransformMakeScale(1.0, blinkScale);
                    } completion:^(BOOL f3){
                        [UIView animateWithDuration:bo delay:0.0 options:0 animations:^{
                            self->_dockEyeL.transform = CGAffineTransformIdentity;
                            self->_dockEyeR.transform = CGAffineTransformIdentity;
                        } completion:nil];
                    }];
                }
            });
        }
    }

    // ── 好奇：瞳孔一放一收（只动瞳孔，不碰胶囊的 transform ——
    //    胶囊的 transform 每拍都被 cacPositionDock 回写，在这里叠动画会被立刻抹掉）──
    if (_eyeStyle == CACDockEyeStylePulse) {
        [UIView animateWithDuration:d delay:0.05 options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            CGAffineTransform s135 = CGAffineTransformMakeScale(1.35, 1.35);
            self->_dockPupilL.transform = s135;
            self->_dockPupilR.transform = s135;
        } completion:^(BOOL f4){
            [UIView animateWithDuration:(d * 1.4) delay:(0.25 / sp)
                                options:UIViewAnimationOptionCurveEaseInOut
                             animations:^{
                self->_dockPupilL.transform = CGAffineTransformIdentity;
                self->_dockPupilR.transform = CGAffineTransformIdentity;
            } completion:nil];
        }];
    }

    // ── 心跳：瞳孔随节拍轻缩（1.18 → 1.0），两拍之间的间隔比第一拍长 ──
    if (_eyeStyle == CACDockEyeStyleHeartbeat) {
        [UIView animateWithDuration:(d * 0.55) delay:0.0 options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            CGAffineTransform s18 = CGAffineTransformMakeScale(1.18, 1.18);
            self->_dockPupilL.transform = s18;
            self->_dockPupilR.transform = s18;
        } completion:^(BOOL f5){
            [UIView animateWithDuration:(d * 0.95) delay:(0.10 / sp)
                                options:UIViewAnimationOptionCurveEaseInOut
                             animations:^{
                self->_dockPupilL.transform = CGAffineTransformIdentity;
                self->_dockPupilR.transform = CGAffineTransformIdentity;
            } completion:nil];
        }];
    }

    // ── 霓虹：瞳孔呼吸（1.20），和描边变色错开节奏 ──
    if (_eyeStyle == CACDockEyeStyleNeon) {
        [UIView animateWithDuration:(d * 0.8) delay:0.0 options:UIViewAnimationOptionCurveEaseInOut
                         animations:^{
            CGAffineTransform s20 = CGAffineTransformMakeScale(1.20, 1.20);
            self->_dockPupilL.transform = s20;
            self->_dockPupilR.transform = s20;
        } completion:^(BOOL f6){
            [UIView animateWithDuration:(d * 1.2) delay:(0.15 / sp)
                                options:UIViewAnimationOptionCurveEaseInOut
                             animations:^{
                self->_dockPupilL.transform = CGAffineTransformIdentity;
                self->_dockPupilR.transform = CGAffineTransformIdentity;
            } completion:nil];
        }];
    }

    // ── 果冻：放大 → 过冲压扁 → 回正，三段弹性 ──
    if (_eyeStyle == CACDockEyeStyleJelly) {
        [UIView animateWithDuration:(d * 0.45) delay:0.0 options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            CGAffineTransform s13 = CGAffineTransformMakeScale(1.30, 1.30);
            self->_dockPupilL.transform = s13;
            self->_dockPupilR.transform = s13;
        } completion:^(BOOL f7){
            [UIView animateWithDuration:(d * 0.5) delay:0.0 options:UIViewAnimationOptionCurveEaseInOut
                             animations:^{
                CGAffineTransform s86 = CGAffineTransformMakeScale(0.86, 0.86);
                self->_dockPupilL.transform = s86;
                self->_dockPupilR.transform = s86;
            } completion:^(BOOL f8){
                [UIView animateWithDuration:(d * 0.6) delay:0.0
                                    options:UIViewAnimationOptionCurveEaseOut
                                 animations:^{
                    self->_dockPupilL.transform = CGAffineTransformIdentity;
                    self->_dockPupilR.transform = CGAffineTransformIdentity;
                } completion:nil];
            }];
        }];
    }
}

/// 图标的 transform = 旋转（横屏）+ 缩放（动画用）。两者都是均匀变换，顺序无所谓。
- (CGAffineTransform)cacDockTransform:(CGFloat)scale {
    CGAffineTransform tr = CGAffineTransformMakeRotation(_rotAngle);
    if (fabs(scale - 1.0) > 0.001)
        tr = CGAffineTransformConcat(tr, CGAffineTransformMakeScale(scale, scale));
    return tr;
}

/// 双击悬浮窗 → 收起成停靠小图标。
- (void)cacDoubleTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateRecognized) return;
    @try {
        if (!_dockEnabled) return;
        [self cacDock];
    } @catch (NSException *e) {}
}

- (void)cacDockTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateRecognized) return;
    @try {
        // ★ v0.9.103：贴顶「点不动」的复现全靠这一行 —— 有这行 = 触摸进来了（是逻辑问题），
        //   没这行 = 触摸根本没到窗口（是系统吃了），两种结论改法完全不同。
        CACFTLog(@"点小图标 → 展开 center=(%.0f,%.0f) alpha=%.2f",
                 _dockIcon.center.x, _dockIcon.center.y, _dockIcon.alpha);
        [self cacExpandDock];
    } @catch (NSException *e) {}
}

- (void)cacDock {
    @try {
        if (_docked || !_dockEnabled) return;
        if (!_dockIcon || !_box) return;
        _docked = YES;
        _dragging = NO;
        _dockDragging = NO;
        [self cacWritePref:@YES forKey:@"timeFloatDockCollapsed"];

        // 自由模式：小图标就落在卡片当前所在位置（肉眼看着是「原地缩小」）
        // ★ v0.9.94：收起时把卡片当前位置记成「物理屏坐标」比例，
        //   横屏 / 竖屏旋转后小图标仍落在卡片原本所在的物理位置。
        CGRect scr = CACFloatScreenRect(_win);
        if (scr.size.width > 1.0 && scr.size.height > 1.0) {
            CGPoint phys = CACPhysFromWinPoint(_box.center, _rotAngle, scr.size);
            CGRect pscr = CACPhysScreenRect(_rotAngle, scr.size);
            _dockFreeX = (phys.x - pscr.origin.x) / MAX(1.0, pscr.size.width);
            _dockFreeY = (phys.y - pscr.origin.y) / MAX(1.0, pscr.size.height);
        }

        [self cacUpdateDockLabel];
        _dockIcon.hidden = NO;
        [self cacPositionDock];
        _dockIcon.alpha = 0.0;
        _dockIcon.transform = [self cacDockTransform:0.2];
        [UIView animateWithDuration:0.24 delay:0.0 options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            self->_dockIcon.alpha = 1.0;
            self->_dockIcon.transform = [self cacDockTransform:1.0];
        } completion:nil];
        [UIView animateWithDuration:0.18 animations:^{ self->_box.alpha = 0.0; }
                         completion:^(BOOL fin){ self->_box.hidden = YES; self->_box.alpha = 1.0; }];
        if (_win) _win.hidden = NO;
        [self cacLog:@"dock 收起 pos=%ld frac=%.2f free=%.2f,%.2f",
            (long)_dockPos, _dockFrac, _dockFreeX, _dockFreeY];
    } @catch (NSException *e) {}
}

/// 点小图标 → 弹回悬浮窗（位置沿用卡片自己的拖动记忆）。
- (void)cacExpandDock {
    @try {
        if (!_docked) return;
        _docked = NO;
        _dockDragging = NO;
        [self cacWritePref:@NO forKey:@"timeFloatDockCollapsed"];
        if (_dockIcon) {
            [UIView animateWithDuration:0.18 delay:0.0 options:UIViewAnimationOptionCurveEaseIn
                             animations:^{
                self->_dockIcon.alpha = 0.0;
                self->_dockIcon.transform = [self cacDockTransform:0.2];
            } completion:^(BOOL fin) {
                self->_dockIcon.hidden = YES;
                self->_dockIcon.alpha = 1.0;
                self->_dockIcon.transform = [self cacDockTransform:1.0];
                [self update];      // 动画结束再刷：否则 update 里那句 hidden=YES 会把淡出吃掉
            }];
        } else {
            [self update];
        }
        _box.hidden = NO;
        if (_win) _win.hidden = NO;
        [self cacLog:@"dock 展开 pos=%ld", (long)_dockPos];
    } @catch (NSException *e) {}
}

/// 按「停靠位置 + 沿边比例」摆小图标。每拍都会调一次（时间在走、旋转会变）。
/// ★ v0.9.94：所有几何都在**物理屏坐标系**里做（横屏下物理屏是旋转 90° 的 812×375），
///   算完再换算回窗口坐标。这样横屏下图标也能贴到物理上 / 下 / 左 / 右任意一条边，
///   不会卡在「屏幕中间一条横带」。
- (void)cacPositionDock {
    @try {
        if (!_dockIcon || _dockDragging) return;
        CGRect scr = CACFloatScreenRect(_win);
        if (scr.size.width < 1.0 || scr.size.height < 1.0) return;

        [self cacUpdateDockLabel];   // 先刷新尺寸（胶囊宽度随时间变化），再算中心点

        CGSize ib = _dockIcon.bounds.size;
        CGFloat hw = ib.width / 2.0, hh = ib.height / 2.0;
        CGRect pscr = CACPhysScreenRect(_rotAngle, scr.size);
        CGPoint phys;
        if (CACDockIsEdge(_dockPos)) {
            CACDockPos phy = CACDockPhysicalPos((CACDockPos)_dockPos, _rotAngle);
            phys = CACDockCenter(phy, _dockFrac, ib, pscr, 0.0, NO);
        } else {
            CGFloat fx = (_dockFreeX >= 0.0) ? _dockFreeX : 0.5;
            CGFloat fy = (_dockFreeY >= 0.0) ? _dockFreeY : 0.5;
            phys = CGPointMake(pscr.origin.x + fx * pscr.size.width,
                               pscr.origin.y + fy * pscr.size.height);
        }
        if (phys.x < pscr.origin.x + hw) phys.x = pscr.origin.x + hw;
        if (phys.x > CGRectGetMaxX(pscr) - hw) phys.x = CGRectGetMaxX(pscr) - hw;
        if (phys.y < pscr.origin.y + hh) phys.y = pscr.origin.y + hh;
        // ★ v0.9.103：整颗不许埋进刘海带（那里看不见也点不到）。允许贴上沿，但要让出来。
        CGFloat topGuard = CACFloatTopGuard(_win) + 2.0;
        if (phys.y < pscr.origin.y + topGuard + hh) phys.y = pscr.origin.y + topGuard + hh;
        if (phys.y > CGRectGetMaxY(pscr) - hh) phys.y = CGRectGetMaxY(pscr) - hh;
        _dockIcon.center = CACWinFromPhysPoint(phys, _rotAngle, scr.size);
        _dockIcon.transform = [self cacDockTransform:1.0];
    } @catch (NSException *e) {}
}

/// 拖小图标：手指到哪跟到哪，松手停留在落点（v0.9.99 起不再强制吸附边栏）。
/// ★ v0.9.94：位移先旋到物理屏坐标系，再在物理屏里移动 / 夹边界，最后换算回窗口坐标。
- (void)cacDockPan:(UIPanGestureRecognizer *)g {
    @try {
        if (!_dockIcon) return;
        UIView *host = _dockIcon.superview;
        if (!host) return;
        CGRect scr = CACFloatScreenRect(_win);
        if (scr.size.width < 1.0 || scr.size.height < 1.0) return;

        CGSize ib = _dockIcon.bounds.size;
        CGFloat hw = ib.width / 2.0, hh = ib.height / 2.0;
        CGRect pscr = CACPhysScreenRect(_rotAngle, scr.size);

        if (g.state == UIGestureRecognizerStateBegan) {
            _dockDragging = YES;
            if (_dockIcon.layer.animationKeys.count) [_dockIcon.layer removeAllAnimations];
            [UIView animateWithDuration:0.12 animations:^{
                self->_dockIcon.transform = [self cacDockTransform:1.10];
            }];
        }

        CGPoint t = [g translationInView:host];
        [g setTranslation:CGPointZero inView:host];
        // 把手势的窗口坐标位移旋到物理屏坐标系
        CGFloat c = cos(-_rotAngle), s = sin(-_rotAngle);
        CGPoint tp = CGPointMake(t.x * c - t.y * s, t.x * s + t.y * c);
        CGPoint phys = CACPhysFromWinPoint(_dockIcon.center, _rotAngle, scr.size);
        phys.x += tp.x; phys.y += tp.y;
        // 整颗都留在物理屏内
        if (phys.x < pscr.origin.x + hw) phys.x = pscr.origin.x + hw;
        if (phys.x > CGRectGetMaxX(pscr) - hw) phys.x = CGRectGetMaxX(pscr) - hw;
        if (phys.y < pscr.origin.y + hh) phys.y = pscr.origin.y + hh;
        // ★ v0.9.103：同 cacPositionDock —— 拖到最上面时停在刘海下沿，不钻进去
        CGFloat topGuard = CACFloatTopGuard(_win) + 2.0;
        if (phys.y < pscr.origin.y + topGuard + hh) phys.y = pscr.origin.y + topGuard + hh;
        if (phys.y > CGRectGetMaxY(pscr) - hh) phys.y = CGRectGetMaxY(pscr) - hh;
        _dockIcon.center = CACWinFromPhysPoint(phys, _rotAngle, scr.size);

        if (g.state == UIGestureRecognizerStateEnded ||
            g.state == UIGestureRecognizerStateCancelled ||
            g.state == UIGestureRecognizerStateFailed) {
            _dockDragging = NO;
            [self cacSnapDockFromCenter:_dockIcon.center screen:scr];
        }
    } @catch (NSException *e) {}
}

- (void)cacSnapDockFromCenter:(CGPoint)c screen:(CGRect)scr {
    @try {
        if (!_dockIcon) return;
        CGRect pscr = CACPhysScreenRect(_rotAngle, scr.size);
        CGPoint phys = CACPhysFromWinPoint(c, _rotAngle, scr.size);


        // ★ v0.9.99：拖动松手一律停留在手指落点，不再强制吸附边栏。
        _dockFreeX = (phys.x - pscr.origin.x) / MAX(1.0, pscr.size.width);
        _dockFreeY = (phys.y - pscr.origin.y) / MAX(1.0, pscr.size.height);
        _dockPos = CACDockPosFree;                 // 标记为自由，update 时按落点定位
        [self cacWritePref:@(_dockFreeX) forKey:@"timeFloatDockFreeX"];
        [self cacWritePref:@(_dockFreeY) forKey:@"timeFloatDockFreeY"];
        [self cacWritePref:@(_dockPos) forKey:@"timeFloatDockPos"];
        [UIView animateWithDuration:0.20 delay:0.0 options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            self->_dockIcon.center = CACWinFromPhysPoint(phys, self->_rotAngle, scr.size);
            self->_dockIcon.transform = [self cacDockTransform:1.0];
        } completion:nil];
        [self cacLog:@"dock free drop free=%.2f,%.2f", _dockFreeX, _dockFreeY];
    } @catch (NSException *e) {}
}

#pragma mark - 刷新

/// ★ v0.9.92：算补偿角。抽成独立方法的原因：**停靠态也要用** ——
/// 停靠小图标必须和悬浮窗一样跟着设备转，否则横屏下小图标里的时间是躺着的。
/// 老写法把这段放在 `update` 靠后的「尺寸」段里，而停靠态在那之前就 return 了，
/// 于是旋转只在「展开 → 收起」那一瞬间被算过一次，之后设备再转就不跟了。
- (void)cacUpdateRotAngle {
    @try {
        CGFloat rot = 0.0;
        // ★ v0.9.96：坐标空间**自己已经横过来**时（横屏全屏 App 在前台）不能再补 90°：
        //   那个空间里 812 是宽、375 是高，内容本来就是「横着画」的。
        //   再补一次 = 双重旋转，位置也会被甩到空间外（正是「打开王者小图标不见了」）。
        BOOL spaceLand = CACFloatSpaceIsLandscape(_win);
        if (_landscape && !spaceLand) {
            // ★ v0.9.91：手动指定优先（自动角度差 90° 时用户可以直接钉住）
            if (_rotateDeg >= 0) {
                NSInteger d = _rotateDeg % 360;
                if (d < 0) d += 360;
                rot = (CGFloat)d * M_PI / 180.0;
            } else {
                rot = CACFloatOverlayAngleForWindow(_win);
            }
        }
        _rotAngle = rot;

        // ★ v0.9.96：坐标空间 / 窗口尺寸只在「变了」的时候记一行，方便真机定位。
        static CGFloat sLastLog = -999.0;
        static CGSize  sLastWin = {0, 0};
        static BOOL    sLastSpace = NO;
        CGSize wb = _win ? _win.bounds.size : CGSizeZero;
        if (fabs(rot - sLastLog) > 0.01 ||
            fabs(wb.width - sLastWin.width) > 1.0 || fabs(wb.height - sLastWin.height) > 1.0 ||
            spaceLand != sLastSpace) {
            sLastLog = rot; sLastWin = wb; sLastSpace = spaceLand;
            CGRect scr = CACFloatScreenRect(_win);
            [self cacLog:@"space land=%d win=%.0fx%.0f scr=%.0fx%.0f rot=%.0f dev=%.0f",
                (int)spaceLand, wb.width, wb.height,
                scr.size.width, scr.size.height, rot,
                CACFloatOverlayUprightAngle() * 180.0 / M_PI];
        }
    } @catch (NSException *e) {}
}

- (void)update {
    @try {
        if (!_on) { [self teardown]; return; }
        // ★ v0.9.38：悬浮时间窗只属于桌面进程（与天气窗同一套规则）。
        //   各 App 进程一律不建、直接拆除 —— 从根上杜绝「桌面一份 + App 一份」叠成两层，
        //   那正是「拖动时模块不动 / 动了又出现一个」的来源。
        if (!CACSharedProcessIsSpringBoard()) { [self teardown]; return; }
        [self cacBuildIfNeeded];
        if (!_box || !_canvas) return;

        // ★ v0.9.41：三击关闭后保持隐藏（respring 或总开关关一下再开即恢复）
        if (_closedByTap) {
            _box.hidden = YES;
            if (_dockIcon) _dockIcon.hidden = YES;
            if (_win) _win.hidden = YES;
            return;
        }

        // ★ v0.9.39：窗口尺寸跟随当前场景 —— 横竖屏切换 / 分屏 / 外接屏变化时自动适配，
        //   否则窗口还停在旧 bounds 上，挂件会「跑偏 / 被裁掉」。
        // ★ v0.9.90：窗口尺寸 + 根视图尺寸每拍对齐 —— 屏幕转过去（宽高互换）时，
        //   只改 window.frame 而根视图还停在旧矩形上，就会出现「只能半屏拖动 / 另一半按不到」。
        CACFloatFitWindow(_win);

        // ★ v0.9.38：锁屏期间隐藏。层级抬到 UIWindowLevelAlert+1 之后，本窗口会盖在锁屏上，
        //   而锁屏自带大时钟 —— 不隐藏就是「锁屏上多一块重复时间」。
        if (CACFloatTimeLockScreenVisible()) {
            _dragging = NO;
            _box.hidden = YES;
            if (_dockIcon) _dockIcon.hidden = YES;
            if (_win) _win.hidden = YES;
            return;
        }

        // ★ v0.9.39：「仅在桌面显示」默认开 —— 前台有 App 就藏起来。
        //   判据是「**前台有没有 App**」（见 CACFloatingShared.h），
        //   因为本窗口只跑在 SpringBoard、层级又高于 App 窗口，不主动藏就会浮在 App 上。
        BOOL inApp = NO;
        @try { inApp = (_hideInApp && CACFloatAppIsFrontmost()); } @catch (NSException *e) {}
        if (inApp) {
            _dragging = NO;
            _box.hidden = YES;
            if (_dockIcon) _dockIcon.hidden = YES;
            if (_win) _win.hidden = YES;
            return;
        }

        // ★ v0.9.92：先算旋转角（停靠小图标也要用，见 cacUpdateRotAngle）
        [self cacUpdateRotAngle];

        // ★ v0.9.92：停靠态 —— 卡片收起，只留边上的小图标
        if (_docked) {
            if (!_dockIcon) {
                _docked = NO;   // 图标还没建出来（理论上不会发生），先退回展开态
            } else {
                _box.hidden = YES;
                if (_win) _win.hidden = NO;
                _dockIcon.hidden = NO;
                [self cacPositionDock];     // 每拍都刷：内容走时、旋转、窗口尺寸变化都能跟上
                return;
            }
        }

        if (_win) _win.hidden = NO;
        if (_dockIcon) _dockIcon.hidden = YES;
        _box.hidden = NO;   // ★ v0.9.38：显示开关放在这里，别放在函数末尾 ——
                            //   末尾那些分支（拖动中 / 宿主尺寸异常）会提前 return，
                            //   一旦漏掉就会「内容刷了但看不见」。

        // ── 文字颜色 / 行距 / 对齐（与状态栏时间共用偏好）──
        CGFloat lineSpacing = [CACPrefs floatForKey:@"timelineSpacing" def:0.0];
        NSInteger align     = [CACPrefs intForKey:@"timeAlignment"     def:1];
        BOOL english        = [CACPrefs boolForKey:@"isShowTimeEnglish" def:NO];
        BOOL calEnglish     = [CACPrefs boolForKey:@"isCalendarEnglish" def:NO];
        CGFloat base = _fontSize; if (base < 6) base = 6; if (base > 64) base = 64;

        NSString *dsl = [self cacTimeDSL];
        NSAttributedString *as = [CACTimeDSL attributedFromDSL:dsl
                                                         date:[NSDate date]
                                                  lineSpacing:lineSpacing
                                                    alignment:align
                                                     baseSize:base
                                                 defaultColor:[UIColor whiteColor]
                                                      english:english
                                              calendarEnglish:calEnglish];
        if (as.length == 0) as = [[NSAttributedString alloc] initWithString:[self cacFallbackTime]
                                                                attributes:@{NSFontAttributeName:
                                                                              [UIFont monospacedDigitSystemFontOfSize:base weight:UIFontWeightMedium],
                                                                          NSForegroundColorAttributeName:[UIColor whiteColor]}];
        _canvas.attributedText = as;

        // ── 尺寸 ──
        CGFloat avail = (_boxW > 1) ? _boxW : 2000.0;
        CGSize nat = [CACTimeCanvas sizeForAttributed:as width:avail];
        if (nat.width < 1) nat.width = 40;
        if (nat.height < 1) nat.height = base;
        CGFloat pad = 8.0;
        // ★ v0.9.203：CoreText 的 suggest 宽度是「排版包围盒」，而真正绘制时
        //   中英文混排 + 字距 + 段首缩进/背景内边距会让行宽再大几 pt；居中绘制
        //   (CTLineGetPenOffsetForFlush) 于是左右各裁掉半个字 —— 用户看到的就是
        //   「Nov 只剩 ov」「十月初五 左边缺字」。这里留 8% + 14pt 余量：
        //   宁可胶囊宽几 pt，也绝不裁字。
        CGFloat natW = nat.width * 1.08 + 14.0;
        CGFloat bw = natW + pad * 2.0;
        CGFloat bh = nat.height + pad * 2.0 + 2.0;
        if (bw < 40) bw = 40; if (bw > 460) bw = 460;
        if (bh < 20) bh = 20; if (bh > 200) bh = 200;
        // 用户手动设了固定宽度时，也以「不裁字」为下限
        if (_boxW > 1) bw = MAX(_boxW, natW + pad * 2.0);

        _box.layer.cornerRadius = (_radius < 0) ? 0 : _radius;
        _box.backgroundColor = _bg ? [UIColor colorWithWhite:0.0 alpha:0.45] : [UIColor clearColor];
        _box.bounds = CGRectMake(0, 0, bw, bh);
        _canvas.frame = CGRectMake(pad, pad, bw - pad * 2.0, bh - pad * 2.0);

        // ★ v0.9.92：角度已由 cacUpdateRotAngle 算好（停靠态共用），这里只负责套上去。
        @try { _box.transform = CGAffineTransformMakeRotation(_rotAngle); }
        @catch (NSException *e) {}

        // ── 定位（九宫格 + 边距 + 拖动记忆）──
        // ★ v0.9.38：**手指按住期间绝不重定位**。
        //   这一拍在拖动中若按预设位置回写 center，就把刚拖出来的位置打回去了；
        //   每秒一拍 = 用户感受到「拖不动 / 一直弹回原位」。拖动时只刷内容（上面已刷完），
        //   位置完全交给 cacPan: 处理，松手后 _savedCenter 已经存好，下一拍自然沿用。
        if (_dragging) return;
        UIView *host = _box.superview;
        if (!host) return;
        // ★ v0.9.92：定位 / 夹边界 = 窗口坐标系里的物理屏幕矩形。
        //   窗口为了收全触摸可能铺得比屏幕大（取 scene 与可视区的并集），
        //   直接拿 host.bounds 当边界会让挂件能停到屏幕外去。
        CGRect scr = CACFloatScreenRect(_win);
        CGFloat sw = scr.size.width, sh = scr.size.height;
        CGFloat sx0 = scr.origin.x, sy0 = scr.origin.y;
        if (sw < 1 || sh < 1) return;
        CGFloat w = _box.bounds.size.width, h = _box.bounds.size.height;
        // ★ v0.9.39：旋转 90° 后**视觉**宽高互换 —— 夹边界必须按视觉尺寸算，否则会露出屏幕外
        if (fabs(_rotAngle) > 0.01) { CGFloat t = w; w = h; h = t; }
        CGPoint c;
        if (_hasSaved) {
            c = CGPointMake(sx0 + _savedCenter.x * sw, sy0 + _savedCenter.y * sh);
        } else {
            CGFloat cx;
            switch (_posH) {
                case 0:  cx = sx0 + _marginX + w / 2.0; break;
                case 1:  cx = sx0 + sw / 2.0;           break;
                default: cx = sx0 + sw - _marginX - w / 2.0; break;
            }
            CGFloat cy;
            switch (_posV) {
                case 0:  cy = sy0 + _marginY + h / 2.0;             break;
                case 1:  cy = sy0 + sh / 2.0;                       break;
                default: cy = sy0 + sh - _marginY - h / 2.0;        break;
            }
            c = CGPointMake(cx, cy);
        }
        CGFloat hw = w / 2.0, hh = h / 2.0;
        if (c.x < sx0 + hw) c.x = sx0 + hw;
        if (c.x > sx0 + sw - hw) c.x = sx0 + sw - hw;
        // ★ v0.9.92：不预留顶部 20pt（理由同 cacPan:）
        if (c.y < sy0 + hh) c.y = sy0 + hh;
        // ★ v0.9.103：同 cacPan: —— 别整颗埋进刘海带（看不见也点不到）
        CGFloat topGuard = CACFloatTopGuard(_win) - 6.0;
        if (c.y < sy0 + topGuard + hh) c.y = sy0 + topGuard + hh;
        if (c.y > sy0 + sh - hh) c.y = sy0 + sh - hh;
        _box.center = c;
    } @catch (NSException *e) {}
}

/// 兜底时间串（无可用格式时）
- (NSString *)cacFallbackTime {
    @try {
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"HH:mm:ss";
        return [f stringFromDate:[NSDate date]];
    } @catch (NSException *e) {}
    return @"--:--:--";
}

@end
