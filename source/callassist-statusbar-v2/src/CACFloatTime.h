//
//  CACFloatTime.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.36：悬浮时间窗模式。
//    与「接管状态栏原生时间」二选一：开启「悬浮时间窗模式」后，
//    状态栏恢复原生时间，本类在屏幕里画一个可拖动的悬浮时间窗
//    （复用 CACTimeDSL + CACTimeCanvas 的同一套时间格式渲染）。
//    支持九宫格定位 + 边距微调 + 屏幕内拖动 + 位置锁定。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACFloatTime : NSObject

+ (instancetype)shared;

/// 重读偏好（开关 / 字体 / 位置 / 锁定 / 时间格式）
- (void)reloadFromPrefs;

/// 每个 tick 调一次：按当前时间重绘并重新定位
- (void)update;

/// 关闭功能：隐藏并摘掉
- (void)teardown;

/// 「恢复默认位置」按钮（清掉拖动记忆，退回九宫格预设）
+ (void)resetOrigin;

@end

NS_ASSUME_NONNULL_END
