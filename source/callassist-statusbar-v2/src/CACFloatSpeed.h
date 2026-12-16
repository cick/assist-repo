//
//  CACFloatSpeed.h
//  CallAssistStatusBar v2
//
//  悬浮窗网速（原版「悬浮窗网速设置(支持全设备)」那一组）。
//  放在自己的 UIWindow 里（windowLevel 比状态栏高），空白处不吃触摸，
//  只有那个小标签可拖动；位置用 WinSpeedOrigin 记住。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACFloatSpeed : NSObject

+ (instancetype)shared;

// 重新读一遍偏好（窗口尺寸/颜色/是否显示…）
- (void)reloadFromPrefs;

// 每个 tick 调一次：负责显示/隐藏 + 刷新文本
- (void)update;

// 关闭功能：隐藏并摘掉
- (void)teardown;

// 「恢复默认位置」按钮
+ (void)resetOrigin;

@end

NS_ASSUME_NONNULL_END
