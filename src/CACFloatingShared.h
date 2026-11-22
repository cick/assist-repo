//
//  CACFloatingShared.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.39：三个悬浮窗（天气 / 悬浮时间 / 网速）共用的两条判定。
//
//  ── ① CACFloatAppIsFrontmost()：「现在屏幕上是某个 App，而不是桌面」 ──
//
//  为什么必须这么判：
//    v0.9.37 / v0.9.38 把三个悬浮窗都改成「**只属于 SpringBoard 进程**」，
//    目的是根治「桌面一份 + 前台 App 一份」同屏叠两层（那正是「拖不动 / 多一个图层」的根因）。
//    但 SpringBoard 的窗口层级（StatusBar / Alert+1）**高于** App 自己的窗口 ——
//    只要它 visible，就必然压在 App 内容之上。
//    所以「仅在桌面显示」这个开关，在 SpringBoard 侧**只能**靠「前台有没有 App」来决定显隐；
//    老写法 `_hideInApp && !CACSharedProcessIsSpringBoard()` 对只跑在 SpringBoard 的窗口
//    恒为假，开关形同虚设。
//
//  取值方式（Apple Wiki 记录的 SpringBoard 私有取值，无需 hook）：
//      SBApplication *front = [[SpringBoard sharedApplication] _accessibilityFrontMostApplication];
//      front.bundleIdentifier;        // front == nil  ⇒  正在显示桌面
//    不 hook、不 dlopen —— SpringBoard 类本来就在本进程里，用 NSClassFromString + msgSend 取。
//
//  ⚠️ 任何环节取不到（类没有 / 方法没有 / 返回空）一律返回 NO
//     （= 当作「在桌面」→ 照常显示）。**探测失败绝不能把挂件弄消失。**
//
//  ── ② CACFloatUprightAngle()：「让悬浮内容相对用户身体保持正立」的补偿角 ──
//
//  场景：桌面被系统锁死竖屏（带刘海 iPhone 就是如此），用户把手机横过来时
//        界面方向仍是 Portrait，但内容看起来是**躺倒**的。
//        打开「横屏显示模式」就把内容转 90° 补回来（关闭时恒为 0，行为与旧版一致）。
//
//  旋转符号由 SDK 头文件的定义直接推出，不靠猜：
//    · UIDevice.h:18        UIDeviceOrientationLandscapeLeft = 设备横放，**home 键在右侧**
//    · UIApplication.h:42   UIInterfaceOrientationLandscapeLeft == UIDeviceOrientationLandscapeRight
//
//  推导：home 键在右 ⇒ 设备「上」指向用户左侧 ⇒ 用户的「上」= 屏幕 +X 方向。
//        内容默认朝上（屏幕 -Y），要转到 +X = 顺时针 90°；
//        而 UIKit 坐标系 y 向下，**正角即顺时针** ⇒ home 键在右取 +M_PI_2。
//
//  界面若**已经**跟随设备转过（App 内横屏），两者差值自然为 0 → 不再补，避免双重旋转。
//  差值若为 180°（设备与界面反向，只会出现在切换瞬间）→ 视为不转，免得文字上下颠倒。
//

#import <UIKit/UIKit.h>
#include <math.h>
#include <objc/message.h>
#include <unistd.h>
#include <string.h>
#include <dlfcn.h>

#pragma mark - ① 前台是不是 App

/// 共享的 bundleIdentifier 取法：一个对象不问两次（异常 / 类型不对都当没有）。
static inline NSString *CACFloatBIDOf(id obj) {
    @try {
        if (!obj) return nil;
        SEL s = NSSelectorFromString(@"bundleIdentifier");
        if (![obj respondsToSelector:s]) return nil;
        id v = ((id (*)(id, SEL))objc_msgSend)(obj, s);
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
    } @catch (NSException *e) {}
    return nil;
}

/// 取值来源（诊断用）：layout / acc / dispid / none
static NSString *gCACFloatFrontSrc = @"none";

/// ①-a 屏幕布局（FrontBoardServices）。
///
/// 这是**系统自己**判断「前台 App」的机制（SpringBoard 的前台观察者就是监听屏幕布局），
/// 比 `_accessibilityFrontMostApplication` 这种私有无障碍方法稳得多 ——
/// 后者在部分 iOS 版本上根本没实现，`respondsToSelector` 直接为假，
/// 于是「仅在桌面显示」整条开关形同虚设（v0.9.38 就栽在这）。
///
/// ⚠️ 一次性建好 monitor 后常驻（进程级单例，不 invalidate）：每拍读 currentLayout，
///    取不到就返回 nil 交给下一路兜底。
static NSString *CACFloatFrontBIDViaLayout(void) {
    static id  sMon   = nil;
    static BOOL sTried = NO;
    @try {
        Class cfgCls = NSClassFromString(@"FBSDisplayLayoutMonitorConfiguration");
        Class monCls = NSClassFromString(@"FBSDisplayLayoutMonitor");
        if (!cfgCls || !monCls) return nil;

        if (!sTried) {
            sTried = YES;
            SEL sCfg = NSSelectorFromString(@"configurationForDefaultMainDisplayMonitor");
            SEL sMk  = NSSelectorFromString(@"monitorWithConfiguration:");
            if ([cfgCls respondsToSelector:sCfg] && [monCls respondsToSelector:sMk]) {
                id cfg = ((id (*)(id, SEL))objc_msgSend)((id)cfgCls, sCfg);
                if (cfg) sMon = ((id (*)(id, SEL, id))objc_msgSend)((id)monCls, sMk, cfg);
            }
        }
        if (!sMon) return nil;

        id layout = nil;
        for (NSString *selName in @[@"currentLayout", @"_currentLayout"]) {
            SEL s = NSSelectorFromString(selName);
            if ([sMon respondsToSelector:s]) {
                layout = ((id (*)(id, SEL))objc_msgSend)(sMon, s);
                break;
            }
        }
        if (!layout) return nil;

        SEL sEls = NSSelectorFromString(@"elements");
        if (![layout respondsToSelector:sEls]) return nil;
        id elsObj = ((id (*)(id, SEL))objc_msgSend)(layout, sEls);
        if (![elsObj isKindOfClass:[NSArray class]]) return nil;

        SEL sIsApp = NSSelectorFromString(@"isUIApplicationElement");
        SEL sRole  = NSSelectorFromString(@"layoutRole");
        for (id el in (NSArray *)elsObj) {
            NSString *bid = CACFloatBIDOf(el);
            if (!bid.length) continue;
            if ([bid isEqualToString:@"com.apple.springboard"]) continue;   // 桌面自己
            // 只认「应用窗口」元素：把控制中心 / 通知中心 / 横幅这类叠层排掉
            if ([el respondsToSelector:sIsApp]) {
                BOOL isApp = ((BOOL (*)(id, SEL))objc_msgSend)(el, sIsApp);
                if (!isApp) continue;
            } else if ([el respondsToSelector:sRole]) {
                NSInteger role = ((NSInteger (*)(id, SEL))objc_msgSend)(el, sRole);
                if (role != 1) continue;      // FBSDisplayLayoutRoleApplication == 1
            }
            return bid;
        }
    } @catch (NSException *e) {}
    return nil;
}

/// ①-b SpringBoard 无障碍私有取值（老办法，作为兜底保留）
static NSString *CACFloatFrontBIDViaSpringBoard(void) {
    @try {
        Class sbCls = NSClassFromString(@"SpringBoard");
        if (!sbCls) return nil;
        SEL sShared = NSSelectorFromString(@"sharedApplication");
        if (![sbCls respondsToSelector:sShared]) return nil;
        id app = ((id (*)(id, SEL))objc_msgSend)((id)sbCls, sShared);
        if (!app) return nil;
        SEL sFront = NSSelectorFromString(@"_accessibilityFrontMostApplication");
        if (![app respondsToSelector:sFront]) return nil;
        id front = ((id (*)(id, SEL))objc_msgSend)(app, sFront);
        if (!front) return nil;                        // 语义：nil = 正在显示桌面
        return CACFloatBIDOf(front);
    } @catch (NSException *e) {}
    return nil;
}

/// ①-c SpringBoard 的「前台应用标识」（部分版本存在，纯字符串，无副作用）
static NSString *CACFloatFrontBIDViaDisplayIdentifier(void) {
    @try {
        Class sbCls = NSClassFromString(@"SpringBoard");
        if (!sbCls) return nil;
        SEL sShared = NSSelectorFromString(@"sharedApplication");
        if (![sbCls respondsToSelector:sShared]) return nil;
        id app = ((id (*)(id, SEL))objc_msgSend)((id)sbCls, sShared);
        for (NSString *selName in @[@"_frontMostApplicationDisplayIdentifier",
                                    @"frontMostApplicationDisplayIdentifier"]) {
            SEL s = NSSelectorFromString(selName);
            if (![app respondsToSelector:s]) continue;
            id v = ((id (*)(id, SEL))objc_msgSend)(app, s);
            if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
        }
    } @catch (NSException *e) {}
    return nil;
}

/// 三路依次尝试，返回「前台 App 的 bundleIdentifier」，取不到返回 nil。
/// 顺带把命中来源记到 gCACFloatFrontSrc（诊断日志用）。
static inline NSString *CACFloatFrontBundleID(void) {
    gCACFloatFrontSrc = @"none";
    NSString *bid = CACFloatFrontBIDViaLayout();
    if (bid.length) { gCACFloatFrontSrc = @"layout"; return bid; }
    bid = CACFloatFrontBIDViaSpringBoard();
    if (bid.length) { gCACFloatFrontSrc = @"acc"; return bid; }
    bid = CACFloatFrontBIDViaDisplayIdentifier();
    if (bid.length) { gCACFloatFrontSrc = @"dispid"; return bid; }
    return nil;
}

/// 诊断串：如 `layout|com.apple.Preferences` / `none|-`
static inline NSString *CACFloatFrontDiag(void) {
    NSString *bid = CACFloatFrontBundleID();
    return [NSString stringWithFormat:@"%@|%@", gCACFloatFrontSrc, (bid.length ? bid : @"-")];
}

/// 当前屏幕上是不是某个 App（而不是桌面/锁屏）。任何异常 → NO（保守：当作在桌面）。
static inline BOOL CACFloatAppIsFrontmost(void) {
    @try {
        NSString *bid = CACFloatFrontBundleID();
        if (bid.length == 0) return NO;
        if ([bid isEqualToString:@"com.apple.springboard"]) return NO;   // 桌面自己
        return YES;
    } @catch (NSException *e) {}
    return NO;
}

#pragma mark - ② 横屏补偿角

/// 设备物理方向 → 内容需要顺时针旋转的角度（rad）
static inline CGFloat CACFloatAngleForDevice(UIDeviceOrientation d) {
    if (d == UIDeviceOrientationLandscapeLeft)  return  M_PI_2;   // home 键在右
    if (d == UIDeviceOrientationLandscapeRight) return -M_PI_2;   // home 键在左
    return 0.0;
}

/// 界面方向 → 系统**已经**替我们转过的角度（rad）
static inline CGFloat CACFloatAngleForInterface(UIInterfaceOrientation o) {
    if (o == UIInterfaceOrientationLandscapeLeft)  return -M_PI_2;  // == 设备 LandscapeRight
    if (o == UIInterfaceOrientationLandscapeRight) return  M_PI_2;  // == 设备 LandscapeLeft
    return 0.0;
}

/// 保证设备方向通知已开启（`[UIDevice currentDevice].orientation` 需要它才有值）。
/// 幂等；只 begin 不 end（SpringBoard 里这套通知本来就在跑，代价可忽略）。
static inline void CACFloatEnsureOrientationNotifications(void) {
    static BOOL sBegun = NO;
    if (sBegun) return;
    sBegun = YES;
    @try {
        [[UIDevice currentDevice] beginGeneratingDeviceOrientationNotifications];
    } @catch (NSException *e) {}
}

/// 还差多少才能让内容相对用户身体正立（= 设备要求的角度 − 界面已经转过的角度）。
static inline CGFloat CACFloatUprightAngle(UIInterfaceOrientation ui) {
    UIDeviceOrientation d = UIDeviceOrientationPortrait;
    @try { d = [UIDevice currentDevice].orientation; } @catch (NSException *e) {}
    CGFloat a = CACFloatAngleForDevice(d) - CACFloatAngleForInterface(ui);
    while (a >   M_PI) a -= 2.0 * M_PI;
    while (a <  -M_PI) a += 2.0 * M_PI;
    if (fabs(fabs(a) - M_PI) < 0.05) a = 0.0;   // 反向 180°：不转，免得上下颠倒
    return a;
}

/// 前台界面方向（只在 SpringBoard 有意义）。取不到返回 Unknown。
/// 注意：**不能**用它来算悬浮窗的补偿角（原因见 `CACFloatOverlayUprightAngle`），
/// 它只在「设备躺在桌上、传感器给不出方向」时当一次旁证。
static inline UIInterfaceOrientation CACFloatFrontInterface(void) {
    UIInterfaceOrientation o = UIInterfaceOrientationUnknown;
    @try { o = [UIApplication sharedApplication].statusBarOrientation; } @catch (NSException *e) {}
    return o;
}

/// ★ v0.9.91：悬浮窗（SpringBoard 侧）专用的补偿角 —— **只看设备物理方向**，并且「粘住」。
///
/// v0.9.90 的两个坑真机都踩到了：
///   ① 旧代码用「宿主窗口 bounds 已经是横向」推断「系统已经替我们转过了」，
///      于是把补偿角清零 —— 可 SpringBoard 的窗口**从来没有**替我们转内容。
///      表现：横屏 App 里时间窗躺倒（恒定差 90°）。
///   ② 设备躺在桌上 / 刚解锁的瞬间 `UIDevice.orientation` 会变成 FaceUp / Unknown，
///      旧代码在这条分支上直接 `return 0` —— 而且传感器不再变化，它会**一直错下去**，
///      直到你换个姿势。表现：自锁解锁后方向不对。
/// 现在：明确的读数（横 / 竖）立刻记住；不明确的读数（FaceUp / FaceDown / Unknown）
/// **沿用上一次明确读数**；只有设备真的转回竖屏才归零。
/// 一次明确读数都没有过时，才拿前台界面方向当旁证（界面横屏 ⇒ 设备一定横着）。
static inline CGFloat CACFloatOverlayUprightAngle(void) {
    static CGFloat sLast = 0.0;
    static BOOL    sHas  = NO;
    // `UIDevice.orientation` 只有在「方向通知已开启」时才有值 —— 悬浮窗可能没建过
    //（比如用户只用图标条 / 只开了天气窗），这里补一次（幂等，只 begin 一次）。
    CACFloatEnsureOrientationNotifications();
    UIDeviceOrientation d = UIDeviceOrientationUnknown;
    @try { d = [UIDevice currentDevice].orientation; } @catch (NSException *e) {}

    if (d == UIDeviceOrientationLandscapeLeft)  { sLast =  M_PI_2; sHas = YES; return sLast; }
    if (d == UIDeviceOrientationLandscapeRight) { sLast = -M_PI_2; sHas = YES; return sLast; }
    if (d == UIDeviceOrientationPortrait || d == UIDeviceOrientationPortraitUpsideDown) {
        sLast = 0.0; sHas = YES; return 0.0;
    }
    // FaceUp / FaceDown / Unknown：**沿用上一次明确读数**，绝不回 0
    if (sHas) return sLast;

    // 从没有过明确读数：看前台界面（界面横屏 ⇒ 设备横着）
    UIInterfaceOrientation o = CACFloatFrontInterface();
    if (UIInterfaceOrientationIsLandscape(o)) { sLast = CACFloatAngleForInterface(o); sHas = YES; return sLast; }
    return 0.0;
}

/// 保留这个名字（调用方不用动）：补偿角就是上面那个「粘性设备角」，
/// **不再**用窗口 bounds 做二次判断（那正是 v0.9.90 横屏躺倒的根因）。
static inline CGFloat CACFloatOverlayAngleForWindow(UIWindow *win) {
    (void)win;
    return CACFloatOverlayUprightAngle();
}

/// 前台界面方向：先问 SpringBoard 的状态栏方向，取不到再问窗口所在场景。
static inline UIInterfaceOrientation CACFloatInterfaceForWindow(UIWindow *win) {
    UIInterfaceOrientation o = CACFloatFrontInterface();
    if (o == UIInterfaceOrientationUnknown) {
        @try { o = win.windowScene.interfaceOrientation; } @catch (NSException *e) {}
    }
    return o;
}

/// 物理屏尺寸（**竖屏口径**：iPhone 上恒为 375×812 这类值，永不随后台/前台方向变）。
static inline CGSize CACFloatPhysicalSize(UIWindow *win) {
    CGFloat w = 0.0, h = 0.0;
    @try {
        UIScreen *sc = nil;
        if (win) sc = win.screen;
        if (!sc) sc = [UIScreen mainScreen];
        if (sc) { CGRect b = sc.bounds; w = b.size.width; h = b.size.height; }
    } @catch (NSException *e) {}
    if (w > 100.0 && h > 100.0) return CGSizeMake(w, h);
    @try {
        CGRect b = win.bounds;
        if (b.size.width > 100.0 && b.size.height > 100.0) return b.size;
    } @catch (NSException *e) {}
    return CGSizeZero;
}

/// ★ v0.9.96：窗口所在的**坐标空间**是不是已经跟着界面横过来了（812×375 的口径）。
///
///   这是「横屏 App 里停靠小图标凭空消失」的根因所在，也是前面四版一直没抓住的那一层：
///   我们此前假定 SpringBoard 的窗口坐标**永远是竖屏 375×812**，于是把所有挂件都按竖屏
///   口径算位置。桌面 / 竖屏 App 里这没问题（桌面本来就不转）；但**横屏全屏 App（王者、
///   视频）在前台时，SpringBoard 的场景坐标空间会跟着界面转成 812×375** ——
///   按竖屏口径算出来的 y（最大 812）落到这个空间里就已经在屏幕外了：
///   小图标画在 y≈812 / x≈406 的位置，人眼看到的就是「不见了」。
///
///   两个判据，任一成立就认为空间是横的：
///     · 硬信号：**窗口自己被系统压成了横的**（bounds 宽 > 高）。我们建窗口时给的是正方形，
///       只有系统按横屏空间裁剪时才会变成长方形 —— 这是最可靠的运行时证据；
///     · 软信号：场景 `coordinateSpace` 是横的、物理屏是竖的，**且前台是 App**。
///       桌面（SpringBoard 自己）从不随设备转，这时 coordinateSpace 只是「界面方向报告」，
///       不能据此换口径 —— v0.9.92 就是在这里踩的坑（右侧拖不动）。
static inline BOOL CACFloatSpaceIsLandscape(UIWindow *win) {
    @try {
        if (!win) return NO;
        CGSize phy = CACFloatPhysicalSize(win);
        if (phy.width < 100.0 || phy.height < 100.0) return NO;

        CGRect wb = win.bounds;
        if (wb.size.width > 100.0 && wb.size.height > 100.0 &&
            wb.size.width > wb.size.height + 1.0) return YES;

        CGRect cs = CGRectZero;
        @try { cs = win.windowScene.coordinateSpace.bounds; } @catch (NSException *e) {}
        BOOL coordLand = (cs.size.width > cs.size.height + 1.0 && phy.height > phy.width + 1.0);
        if (!coordLand) return NO;
        if (!CACFloatAppIsFrontmost()) return NO;
        return YES;
    } @catch (NSException *e) {}
    return NO;
}

/// 「这块屏幕上**真正看得见**的区域」矩形（窗口坐标系，点）。
///
/// ★ v0.9.93：默认口径是 `UIScreen.bounds`（iPhone 上恒竖屏、原点恒 0,0）。
/// ★ v0.9.96：一旦 `CACFloatSpaceIsLandscape` 判定坐标空间已经横过来，这里必须返回
///   **812×375** —— 那才是这个空间里「看得见」的范围。竖屏口径硬套上去的话，
///   挂件会被摆到空间外（横屏 App 里凭空消失），夹边界也会把它锁在中间一条横带里。
static inline CGRect CACFloatScreenRect(UIWindow *win) {
    CGSize phy = CACFloatPhysicalSize(win);
    if (phy.width < 100.0 || phy.height < 100.0) return CGRectZero;
    if (CACFloatSpaceIsLandscape(win)) {
        return CGRectMake(0, 0, MAX(phy.width, phy.height), MIN(phy.width, phy.height));
    }
    return CGRectMake(0, 0, phy.width, phy.height);
}

/// 兼容旧调用方：只要尺寸。
static inline CGSize CACFloatVisibleSize(UIWindow *win) {
    return CACFloatScreenRect(win).size;
}

/// 「现在是不是某个横屏 App 占满屏幕」（全屏游戏 / 横屏视频）。
/// 用途：状态栏本来就不存在，我们的图标条 / 电池文本画在竖屏坐标里会横躺成屏幕左边一列，
/// 所以横屏 App 里一律收起，回到竖屏 / 桌面立刻恢复。
static inline BOOL CACFloatLandscapeAppFrontmost(void) {
    @try {
        if (!CACFloatAppIsFrontmost()) return NO;
        // ★ v0.9.91：优先用「前台界面方向」判定，而不是设备方向。
        //   设备方向现在会「粘住」上一次读数（防止解锁回 0）：如果拿它当判据，
        //   把手机放平用竖屏 App 时也会被当成横屏 → 图标条被误藏。
        UIInterfaceOrientation o = CACFloatFrontInterface();
        if (o != UIInterfaceOrientationUnknown) return UIInterfaceOrientationIsLandscape(o);
        return (fabs(CACFloatOverlayUprightAngle()) > 0.1);
    } @catch (NSException *e) {}
    return NO;
}

/// ★ v0.9.91：把悬浮窗铺成「至少覆盖整块屏幕」，并同步根视图 frame。
/// ★ v0.9.93：铺成**以屏幕长边为边长的正方形**，而不是 375×812 的竖屏矩形。
///
///   为什么不再精确等于屏幕：窗口的「坐标系口径」有三个可能来源会打架
///   （UIScreen 竖屏 / 场景随界面方向 / 系统内部布局），历史三轮就是轮流猜错。
///   正方形覆盖 `max(宽,高) × max(宽,高)` 后，**无论系统按哪种口径理解**，
///   整块屏都一定在窗口内部 —— 触摸永远不会丢在右/下那半块屏。
///   多出来的部分在屏幕外：不显示任何东西、hitTest 也只放行 _box / 小图标，
///   所以对系统没有任何副作用。
///   夹边界仍然用 `CACFloatScreenRect`（竖屏真实屏幕），挂件绝不会跑到屏幕外。
static inline void CACFloatFitWindow(UIWindow *win) {
    @try {
        if (!win) return;
        CGRect scr = CACFloatScreenRect(win);
        CGFloat w = scr.size.width, h = scr.size.height;
        if (w < 100.0 || h < 100.0) return;

        CGFloat side = (w > h) ? w : h;
        CGRect f = CGRectMake(0, 0, side, side);
        if (!CGRectEqualToRect(win.frame, f)) win.frame = f;

        UIView *root = win.rootViewController.view;
        if (root) {
            if (!CGRectEqualToRect(root.frame, win.bounds)) root.frame = win.bounds;
            root.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        }
    } @catch (NSException *e) {}
}

#pragma mark - ④ 停靠小图标（v0.9.92，时间窗 / 天气窗共用）

/// 停靠位置。**数值不能重排** —— 天气窗 v0.9.62 起就把 0/1/2 写进用户偏好里了，
/// 所以「下边 / 自由」只能追加在 3 / 4（设置面板里显示顺序另排，见 plist 的 validValues）。
typedef NS_ENUM(NSInteger, CACDockPos) {
    CACDockPosTop    = 0,
    CACDockPosLeft   = 1,
    CACDockPosRight  = 2,
    CACDockPosBottom = 3,
    CACDockPosFree   = 4,
};

static inline BOOL CACDockIsEdge(NSInteger p) { return (p >= 0 && p <= 3); }

/// 逻辑边（用户眼里的上/下/左/右）→ 物理边（SpringBoard 竖屏坐标系里的边）。
///
/// 内容被旋转 `rot` 弧度后，用户眼里的「上」就落在屏幕的另一条物理边上：
///   rot = +90°（内容顺时针转）：上→右，下→左，左→上，右→下
///   rot = -90°（内容逆时针转）：上→左，下→右，左→下，右→上
/// 不这么映射的话，横屏时选「上边」小图标会跑到用户眼里的左边/右边去。
static inline CACDockPos CACDockPhysicalPos(CACDockPos pos, CGFloat rot) {
    if (!CACDockIsEdge(pos)) return pos;
    if (fabs(rot - M_PI_2) < 0.15) {
        switch (pos) {
            case CACDockPosTop:    return CACDockPosRight;
            case CACDockPosRight:  return CACDockPosBottom;
            case CACDockPosBottom: return CACDockPosLeft;
            case CACDockPosLeft:   return CACDockPosTop;
            default: break;
        }
    } else if (fabs(rot + M_PI_2) < 0.15) {
        switch (pos) {
            case CACDockPosTop:    return CACDockPosLeft;
            case CACDockPosLeft:   return CACDockPosBottom;
            case CACDockPosBottom: return CACDockPosRight;
            case CACDockPosRight:  return CACDockPosTop;
            default: break;
        }
    }
    return pos;
}

/// 反向映射：拖动吸附到某条物理边后，写回偏好时要换回「用户眼里的边」。
static inline CACDockPos CACDockLogicalPos(CACDockPos pos, CGFloat rot) {
    if (!CACDockIsEdge(pos)) return pos;
    if (fabs(rot - M_PI_2) < 0.15) {
        switch (pos) {
            case CACDockPosRight:  return CACDockPosTop;
            case CACDockPosBottom: return CACDockPosRight;
            case CACDockPosLeft:   return CACDockPosBottom;
            case CACDockPosTop:    return CACDockPosLeft;
            default: break;
        }
    } else if (fabs(rot + M_PI_2) < 0.15) {
        switch (pos) {
            case CACDockPosLeft:   return CACDockPosTop;
            case CACDockPosBottom: return CACDockPosLeft;
            case CACDockPosRight:  return CACDockPosBottom;
            case CACDockPosTop:    return CACDockPosRight;
            default: break;
        }
    }
    return pos;
}

/// 停靠小图标的中心点（窗口坐标系）。
///   pos    物理边（调用方先过一遍 `CACDockPhysicalPos`）
///   frac   沿边位置 0~1
///   icon   图标**未旋转**时的尺寸
///   hide   贴边隐藏比例（0 = 整颗露出）
///   rotated 内容是否已旋转 90°（旋转后宽高互换，而且**不再半隐藏** ——
///           切掉的那半在用户眼里是斜的，文字会被切成两半）
static inline CGPoint CACDockCenter(CACDockPos pos, CGFloat frac, CGSize icon,
                                    CGRect screen, CGFloat hide, BOOL rotated) {
    CGFloat W = screen.size.width, H = screen.size.height;
    CGFloat x0 = screen.origin.x, y0 = screen.origin.y;
    if (W < 1.0 || H < 1.0) return CGPointMake(x0 + W / 2.0, y0 + H / 2.0);
    // 防御：自由位（4）不该走到这里；真走到了就摆屏幕中央，别掉进下面「右边」分支
    if (!CACDockIsEdge(pos)) return CGPointMake(x0 + W / 2.0, y0 + H / 2.0);

    CGSize bb = rotated ? CGSizeMake(icon.height, icon.width) : icon;
    CGFloat iw = bb.width, ih = bb.height;
    CGFloat h = rotated ? 0.0 : hide;
    if (h < 0.0) h = 0.0;
    if (h > 0.75) h = 0.75;

    if (frac < 0.0) frac = 0.5;
    if (frac > 1.0) frac = 1.0;

    if (pos == CACDockPosTop || pos == CACDockPosBottom) {
        CGFloat lo = x0 + iw * 0.5, hi = x0 + W - iw * 0.5;
        CGFloat x = x0 + frac * W;
        if (hi > lo) { if (x < lo) x = lo; if (x > hi) x = hi; }
        if (pos == CACDockPosTop) return CGPointMake(x, y0 + ih * (0.5 - h));
        return CGPointMake(x, y0 + H - ih * (0.5 - h));
    }
    CGFloat lo = y0 + ih * 0.5, hi = y0 + H - ih * 0.5;
    CGFloat y = y0 + frac * H;
    if (hi > lo) { if (y < lo) y = lo; if (y > hi) y = hi; }
    if (pos == CACDockPosLeft) return CGPointMake(x0 + iw * (0.5 - h), y);
    return CGPointMake(x0 + W - iw * (0.5 - h), y);
}

/// 离哪个物理边最近 + 沿边位置。四个方向全算（v0.9.92 起支持下边）。
static inline CACDockPos CACDockNearestEdge(CGPoint c, CGRect screen,
                                            CGFloat *outDist, CGFloat *outFrac) {
    CGFloat dT = c.y - CGRectGetMinY(screen);
    CGFloat dB = CGRectGetMaxY(screen) - c.y;
    CGFloat dL = c.x - CGRectGetMinX(screen);
    CGFloat dR = CGRectGetMaxX(screen) - c.x;
    CACDockPos pos = CACDockPosTop;
    CGFloat best = dT;
    if (dB < best) { best = dB; pos = CACDockPosBottom; }
    if (dL < best) { best = dL; pos = CACDockPosLeft; }
    if (dR < best) { best = dR; pos = CACDockPosRight; }
    if (outDist) *outDist = best;
    if (outFrac) {
        CGFloat f;
        if (pos == CACDockPosTop || pos == CACDockPosBottom)
            f = (c.x - CGRectGetMinX(screen)) / MAX(1.0, screen.size.width);
        else
            f = (c.y - CGRectGetMinY(screen)) / MAX(1.0, screen.size.height);
        *outFrac = f;
    }
    return pos;
}

#pragma mark - ④-2 物理屏坐标系（横屏停靠几何，v0.9.94）

/// ★ v0.9.94：停靠小图标的「可用屏」在横屏下其实是**旋转 90° 的物理屏**，
///   但 `CACFloatScreenRect` 永远回竖屏口径（375×812）。直接在竖屏矩形上夹边界 /
///   吸附 / 算最近边，会把图标卡在「物理屏中间一条横带」—— 拖不到物理上 / 下边。
///   下列三个函数让停靠几何全部改在**物理屏坐标系**里做，横竖屏都一致。
///   物理屏矩形与窗口矩形**共用同一个屏幕中心**，所以互转时只是绕中心旋转。
static inline CGRect CACPhysScreenRect(CGFloat rot, CGSize screen) {
    CGFloat cx = screen.width * 0.5, cy = screen.height * 0.5;
    if (fabs(rot) > 0.01) {
        CGFloat L = MAX(screen.width, screen.height);
        CGFloat S = MIN(screen.width, screen.height);
        return CGRectMake(cx - L * 0.5, cy - S * 0.5, L, S);
    }
    return CGRectMake(0, 0, screen.width, screen.height);
}

/// 窗口坐标点 → 物理屏坐标点（绕屏幕中心旋转 +rot）。
static inline CGPoint CACPhysFromWinPoint(CGPoint win, CGFloat rot, CGSize screen) {
    CGFloat cx = screen.width * 0.5, cy = screen.height * 0.5;
    CGFloat dx = win.x - cx, dy = win.y - cy;
    CGFloat c = cos(rot), s = sin(rot);
    return CGPointMake(cx + dx * c - dy * s, cy + dx * s + dy * c);
}

/// 物理屏坐标点 → 窗口坐标点（绕屏幕中心旋转 -rot，上者的逆变换）。
static inline CGPoint CACWinFromPhysPoint(CGPoint phys, CGFloat rot, CGSize screen) {
    CGFloat cx = screen.width * 0.5, cy = screen.height * 0.5;
    CGFloat dx = phys.x - cx, dy = phys.y - cy;
    CGFloat c = cos(rot), s = sin(rot);
    return CGPointMake(cx + dx * c + dy * s, cy - dx * s + dy * c);
}

#pragma mark - ③ 下拉通知中心（封面壳已拉起、且设备未锁屏）

//  为什么需要它：v0.9.85 起「灵动岛电池 / 温度电流 / 状态栏小图标」在下拉通知中心时要隐藏。
//  三版的演进说明同一件事 —— **判据必须问「封面壳拉起来了没有」+「设备是不是真锁着」**：
//    · v0.9.85 看「我所在窗口的类名里有没有 CoverSheet」：下拉通知中心时状态栏还是桌面那个，
//      window 根本没换 → 恒为假，什么都藏不住。
//    · v0.9.87 改看窗口树，但只用 `UIApplication.windows` 找封面壳 → 多 scene 下经常找不到；
//      而且用 `isLockScreenShowing` 判「是否锁屏」—— **下拉通知中心时它也可能是 YES**
//      （通知中心就是锁屏 UI 本身），于是第一道门就把自己挡回去了。
//    · v0.9.88（本版）：
//        ① 「锁没锁」改用 keybag（MKBGetDeviceLockState），这是内核对锁屏状态的唯一真相，
//           通知中心拉下来也依旧是「已解锁」；
//        ② 「封面壳在不在」用三条来源枚举窗口（UIApplication.windows / 各 scene.windows /
//           锁屏 VC 自己的 window），任一能看到封面壳窗口就算数；
//        ③ 还问一次 SBCoverSheetPresentationManager，能问到就听它的。
//  任何一步取不到 → 返回 NO（维持旧行为），绝不把功能凭空藏掉。

/// 设备锁状态（keybag 级）。返回 -1 = 取不到。
///   MKBGetDeviceLockState：1 = 已锁；2 / 3 = 已解锁；0 = 无密码或未知。
static inline int CACKeybagLockState(void) {
    static int (*fn)(CFDictionaryRef) = NULL;
    static BOOL tried = NO;
    if (!tried) {
        tried = YES;
        void *h = dlopen("/usr/lib/libMobileKeyBag.dylib", RTLD_LAZY);
        if (!h) h = dlopen("/System/Library/PrivateFrameworks/MobileKeyBag.framework/MobileKeyBag",
                           RTLD_LAZY);
        if (h) fn = (int (*)(CFDictionaryRef))dlsym(h, "MKBGetDeviceLockState");
    }
    if (!fn) return -1;
    @try { return fn(NULL); } @catch (NSException *e) {}
    return -1;
}

/// 设备当前是否锁定（锁屏）。取不到一律 NO（当没锁 → 照常显示，不改变任何显隐）。
static inline BOOL CACDeviceIsLockedNow(void) {
    int st = CACKeybagLockState();
    if (st >= 0) return (st == 1);
    // 兜底：老路径（语义是「锁屏 UI 正在显示」，下拉通知中心时也可能为 YES，所以只在拿不到 keybag 时用）
    @try {
        Class m = NSClassFromString(@"SBLockScreenManager");
        SEL sShared = NSSelectorFromString(@"sharedInstance");
        if (!m || ![m respondsToSelector:sShared]) return NO;
        id mgr = ((id (*)(id, SEL))objc_msgSend)((id)m, sShared);
        if (!mgr) return NO;
        for (NSString *n in @[@"isLockScreenShowing", @"isLockScreenVisible", @"isLocked"]) {
            SEL s = NSSelectorFromString(n);
            if ([mgr respondsToSelector:s])
                return ((BOOL (*)(id, SEL))objc_msgSend)(mgr, s);
        }
    } @catch (NSException *e) {}
    return NO;
}

/// 当前所有窗口（三条来源合并去重）。
/// ★ 为什么不能只用 `UIApplication.windows`：多 scene 下它不一定包含封面壳 /
///   锁屏窗口，而「找不到封面壳」会被上层当成「不在通知中心」→ 藏不住任何东西。
static inline NSArray<UIWindow *> *CACAllWindowsNow(void) {
    NSMutableArray<UIWindow *> *out = [NSMutableArray array];

#define CAC_ADD_WIN(w) do { \
        id _w = (w); \
        if ([_w isKindOfClass:[UIWindow class]] && ![out containsObject:_w]) [out addObject:_w]; \
    } while (0)

    @try {
        for (id w in [UIApplication sharedApplication].windows) CAC_ADD_WIN(w);
    } @catch (NSException *e) {}

    // 多 scene：只在启动 6 秒后才碰 connectedScenes。
    // （%ctor 期间访问它是 v0.9.84「装机卡注销」的元凶，这里用进程内首帧时间兜一道）
    @try {
        static NSTimeInterval firstTs = 0;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (firstTs <= 0) firstTs = now;
        if (now - firstTs > 6.0) {
            for (id sc in [UIApplication sharedApplication].connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                for (id w in ((UIWindowScene *)sc).windows) CAC_ADD_WIN(w);
            }
        }
    } @catch (NSException *e) {}

    // 锁屏 VC 自己的窗口（封面壳窗口的宿主）
    @try {
        Class m = NSClassFromString(@"SBLockScreenManager");
        if (m && [m respondsToSelector:NSSelectorFromString(@"sharedInstance")]) {
            id mgr = ((id (*)(id, SEL))objc_msgSend)((id)m, NSSelectorFromString(@"sharedInstance"));
            if (mgr && [mgr respondsToSelector:NSSelectorFromString(@"lockScreenViewController")]) {
                id vc = ((id (*)(id, SEL))objc_msgSend)(mgr,
                                                         NSSelectorFromString(@"lockScreenViewController"));
                if (vc) {
                    id view = ((id (*)(id, SEL))objc_msgSend)(vc, NSSelectorFromString(@"view"));
                    if (view) {
                        id w = ((id (*)(id, SEL))objc_msgSend)(view, NSSelectorFromString(@"window"));
                        CAC_ADD_WIN(w);
                    }
                }
            }
        }
    } @catch (NSException *e) {}

#undef CAC_ADD_WIN
    return out;
}

/// 「屏幕上有没有一块封面壳窗口」。没有 → nil。
static inline UIWindow *CACCoverSheetWindowNow(void) {
    NSArray<UIWindow *> *wins = CACAllWindowsNow();
    if (wins.count == 0) return nil;

    // 第一轮只认最明确的 CoverSheet；第二轮放宽到 LockScreen / NotificationCenter，
    // 避免某些系统里封面壳窗口是别的类名。
    for (NSInteger pass = 0; pass < 2; pass++) {
        for (UIWindow *w in wins) {
            @try {
                NSString *wc = NSStringFromClass([w class]) ?: @"";
                NSString *rc = NSStringFromClass([w.rootViewController class]) ?: @"";
                BOOL hit = [wc containsString:@"CoverSheet"] || [rc containsString:@"CoverSheet"];
                if (!hit && pass == 1) {
                    hit = ([wc containsString:@"LockScreen"] || [rc containsString:@"LockScreen"] ||
                           [wc containsString:@"NotificationCenter"] ||
                           [rc containsString:@"NotificationCenter"]);
                }
                if (!hit) continue;
                if (w.hidden || w.alpha < 0.05) continue;
                if (CGRectGetWidth(w.bounds) < 100.0 || CGRectGetHeight(w.bounds) < 100.0) continue;

                // ★ 封面壳窗口**一直存在**（只是平时被推到屏幕下方），所以 must-check 位置：
                //   收起时 frame.origin.y ≈ 屏幕高度，拉起来时才回到 0 附近。
                //   少了这一条，桌面上也会被判成「通知中心已下拉」→ 电池 / 图标全都不画了。
                CGRect wf = w.frame;
                CGFloat scrH = CGRectGetHeight([UIScreen mainScreen].bounds);
                if (scrH < 100.0) scrH = CGRectGetHeight(w.bounds);
                if (CGRectGetMinY(wf) > scrH * 0.5) continue;      // 在屏幕下半 / 屏幕外 = 没拉起来
                if (CGRectGetMinY(wf) < -scrH * 0.5) continue;     // 跑到屏幕上方 = 同样算没拉起来
                return w;
            } @catch (NSException *e) {}
        }
    }
    return nil;
}

/// 「现在是不是把通知中心下拉出来了」——**不含锁屏本身**（锁屏返回 NO）。
/// 只在 SpringBoard 有意义；其它进程一律 NO（App 里看不到 SpringBoard 的封面壳）。
static inline BOOL CACNotificationCenterPresented(void) {
    @try {
        const char *pn = getprogname();
        if (!pn || strcmp(pn, "SpringBoard") != 0) return NO;

        // ① 真锁屏（keybag 说已经锁了）→ 一律按锁屏处理：该显示照常显示（要呼吸动画）。
        if (CACDeviceIsLockedNow()) return NO;

        // ② 封面壳窗口确实在屏幕上 → 已解锁 + 封面壳可见 = 下拉出来的通知中心
        if (CACCoverSheetWindowNow() != nil) return YES;

        // ③ 窗口枚举没找到（少见），再问一次管理器
        Class mgr = NSClassFromString(@"SBCoverSheetPresentationManager");
        if (mgr && [mgr respondsToSelector:NSSelectorFromString(@"sharedInstance")]) {
            id inst = ((id (*)(id, SEL))objc_msgSend)((id)mgr,
                                                      NSSelectorFromString(@"sharedInstance"));
            for (NSString *n in @[@"isPresented", @"isCoverSheetPresented",
                                  @"isVisible", @"isCoverSheetVisible"]) {
                SEL s = NSSelectorFromString(n);
                if (inst && [inst respondsToSelector:s])
                    return ((BOOL (*)(id, SEL))objc_msgSend)(inst, s);
            }
        }
        return NO;
    } @catch (NSException *e) {}
    return NO;
}
