//
//  CACStatusSpeed.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.104：状态栏内嵌网速（对标原版「Internet Speed In The Status Bar」）。
//
//  与悬浮窗网速（CACFloatSpeed）的区别：
//    · 悬浮窗网速：自己起一个 UIWindow，位置随便拖，**任何进程**都只由桌面那一份负责；
//    · 状态栏网速：画进系统自己的 `_UIStatusBar` 里，**每个宿主进程各画一份** ——
//      因为状态栏在每个 App 里都是各画各的，只有这样才能做到「在 App 里也内嵌在状态栏」。
//
//  与系统状态栏布局的关系：**零侵入**。
//    只在 `_UIStatusBar` 上 addSubview 一个自己的 UILabel，不改任何系统视图的
//    frame / transform / hidden，也不 hook layoutSubviews（旧版就是栽在那儿）。
//    系统重排时只会移动它自己的 item，我们这个绝对定位的 label 原地不动；
//    状态栏被隐藏 / 移除时，子视图跟着一起没了 —— 这正是「内嵌」想要的行为。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACStatusSpeed : NSObject

+ (instancetype)shared;

/// 总开关是否打开（isStateSpeed）。CACTimeHook 用它决定「时间关掉后还要不要继续跑定时器」。
- (BOOL)isOn;

/// 每秒由 CACTimeHook 的 tick 调一次：采样 + 重排 + 重绘。
- (void)refresh;

/// 关掉开关 / 插件停用时调用：把挂上去的 label 全部摘掉。
- (void)teardown;

@end

NS_ASSUME_NONNULL_END
