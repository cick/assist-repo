//
//  CACTimeHook.h
//  CallAssistStatusBar v2
//
//  ★ v0.7.0 架构级重写：把「插件时间」改成【接管系统自己的时间标签】。
//
//  为什么换架构（用户真机三条反馈）：
//    ① 「顶部默认时间还在」—— 旧版另开一个 overlay 窗口画时间，同时去隐藏原生时间。
//       隐藏规则永远追不上系统（每次刷新时间都会把 hidden 重置回来），于是两个时间并存。
//    ② 「进设置后顶部时间没了」—— overlay 在设置进程里没挂上，原生时间却被藏了 → 一片空白。
//    ③ 「任意界面都要有，不要系统时间」—— overlay 只在它挂上的那个进程里有，
//       第三方 App 里根本看不见。
//
//  原版怎么做的（已从二进制确认）：
//    原版 hook 的是 `_UIStatusBarStringView -setText:` / `-initWithFrame:` /
//    `-didMoveToWindow` / `-applyStyleAttributes:` / `-setCenter:`，
//    并给该类加了 `DateNetText` / `setDateNetText:` 一对存取器用来存自己的文本。
//    也就是说：**它不画新东西，而是把系统时间标签的文本换掉**。
//    系统在哪里画时间，它就自动在哪里生效 —— 每个进程、每个界面、锁屏都一样。
//    这也解释了为什么它能「任意界面都有」。
//
//  本模块做的就是这件事：
//    · hook `_UIStatusBarStringView -setText:` / `-setAttributedText:`
//    · 命中「时间视图」时，不让系统文本落地，直接改写成 DSL 富文本
//    · 1 秒定时器重画（秒级刷新 + 对抗系统覆盖）
//    · 锁屏按 `isLockScreenShowTime` 放行；总开关 `isShowTimeText` 关掉则完全不碰
//
//  安全：
//    · 只在 setText: 这一个「设置文本」的入口里干活，绝不 hook 任何 layout 方法，
//      不会把状态栏拖进「重排 → hook → 再重排」的死循环（那才是装完就死机的元凶）。
//    · 位置/缩放只用 `transform`（布局系统不碰 transform），不改 frame、不触发重排。
//    · 全程 @try/@catch，异常绝不出本模块。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACTimeHook : NSObject

/// 注册 hook。必须在进程早期（%ctor 里）调用，早于状态栏出现。
/// 幂等：重复调用无副作用。
+ (void)install;

/// 偏好变化后重读缓存值（并立即重画一次）
+ (void)reloadFromPrefs;

/// ★ 把所有已接管的时间标签还原成【系统原生时间】（画布收起 + 原字恢复原色）。
///   总开关关掉、或点了「无格式」时必须调用，否则会留着一块不再刷新的旧画面。
+ (void)restoreAll;

/// 当前上下文是否应该接管时间（总开、锁屏开关都满足）
+ (BOOL)isEnabledNow;

/// 诊断用：当前是否已经抓到时间视图
+ (NSInteger)trackedViewCount;

@end

NS_ASSUME_NONNULL_END
