//
//  CACStatusItemGeometry.h
//  CallAssistStatusBar
//
//  ★ v0.9.106：状态栏单个 item 的「位置 / 缩放」微调
//      · 定位图标（locationIndicator）左右上下偏移
//      · 后台活动块（录屏 / 录音 / 通话 / 实时活动）左右上下偏移 + 缩放
//
//  ★ 为什么不是 hook `_UIStatusBarItemView -layoutSubviews`：
//      iOS 16.3.1 的 SpringBoard 里**根本没有** `_UIStatusBar` / `_UIStatusBarItemView`
//      （真机日志：`[geom] 没有 _UIStatusBarItemView`；v0.9.104 做状态栏网速时
//       也撞过同一堵墙 —— 状态栏视图只有 `SBFStatusBarLegibilityView` 之类）。
//      所以改成**在状态栏视图树上按 identifier 找**，由 CACIconFilter 每次遍历时顺手调用。
//      这样不依赖任何私有类名，跨 iOS 版本也不会整块失效。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

/// 对状态栏里的一个子视图应用位移 / 缩放。
/// 幂等：同一份设置反复调用只会得到同一个 transform。
void CACApplyStatusItemGeometry(UIView *view);

/// 当前是否有任何一项非默认（用于让过滤器不要提前 return）。
BOOL CACStatusItemGeometryActive(void);

/// 诊断：`hook=… loc=… live=…`（保留给日志排查）
NSString *CACStatusItemGeometryDiag(void);
