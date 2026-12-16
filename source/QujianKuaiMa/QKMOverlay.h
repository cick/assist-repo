//
//  QKMOverlay.h — 取件快码 Assit / Author: AssitDev
//  SpringBoard 专用：一块始终置顶、只让悬浮球/面板接收触摸的透明窗口。
//  不再把视图塞进 SpringBoard 自己的 keyWindow（会被锁屏/通知层盖住或释放）。
//
#import <UIKit/UIKit.h>

@interface QKMOverlay : NSObject
+ (instancetype)shared;
/// 创建/更新置顶窗口；可重复调用
- (void)mount;
/// 定时自检：窗口被释放、场景切换、旋转后自动恢复
- (void)refresh;
- (void)startMonitoring;
/// 把视图挂到置顶窗口（窗口重建时会自动重新挂回来）
- (void)attach:(UIView *)view;
- (void)detach:(UIView *)view;
- (void)bringToFront:(UIView *)view;
- (UIWindow *)window;
@end
