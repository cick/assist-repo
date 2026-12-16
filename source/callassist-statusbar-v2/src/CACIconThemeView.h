//
//  CACIconThemeView.h
//  CallAssistStatusBar v2
//
//  原版「状态栏图标」功能的复刻：用 theme 目录下的素材图片，
//  在状态栏里按偏好重绘 信号/副卡/数据/WiFi/电池/系统图标。
//  数据来源：
//    · 电池：UIDevice（公开 API）+ IOKit（CACBattery）
//    · 信号/WiFi/数据：_UIStatusBar 的 `data` 属性（KVC，防御性读取）
//  本视图只负责画，藏系统原图标由 CACIconFilter 的关键字映射负责。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACIconThemeView : UIView

// 偏好变更后调用（线程：主线程）
- (void)reloadFromPrefs;

// 每帧刷新：statusBar 是 _UIStatusBar / UIStatusBar 视图，用来读 `data`
- (void)updateWithStatusBar:(nullable UIView *)statusBar;

// ★ v0.9.76：最近一帧的「图标条决策表」（中文）。由 CACController 并进状态栏树 dump，
//   这样一份 tree-<进程>.txt 就能同时回答「画了什么 / 为什么没画 / 系统怎么判的」。
- (nullable NSString *)iconDiagText;

@end

NS_ASSUME_NONNULL_END
