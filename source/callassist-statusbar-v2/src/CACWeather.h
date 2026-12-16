//
//  CACWeather.h
//  CallAssistStatusBar v2
//
//  仿原版「天气模块」：独立悬浮窗显示 城市 + 天气图标 + 温度(+湿度/风速)。
//  定位支持九宫格（水平 左/中/右 × 垂直 顶/中/底）+ 边距微调 + 屏幕内拖动微调。
//  数据来源：open-meteo（免密钥、HTTPS、JSON），先按城市地理编码再取当前天气。
//  跨进程缓存文件：谁先取到谁写盘，其余进程直接读，避免重复联网 / App 沙盒挡网。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>   // 必须在 NS_ASSUME_NONNULL_BEGIN 之前 import：@interface 声明 <CLLocationManagerDelegate> 协议遵循需要完整协议定义

NS_ASSUME_NONNULL_BEGIN

@interface CACWeather : NSObject <CLLocationManagerDelegate>

+ (instancetype)shared;

// 重新读一遍偏好（位置/开关/城市/样式）
- (void)reloadFromPrefs;

// 每个 tick 调一次：负责显示/隐藏 + 定位 + 刷新文本（联网在内部节流）
- (void)update;

// 关闭功能：隐藏并摘掉
- (void)teardown;

// 「恢复默认位置」按钮（清掉拖动记忆，退回九宫格预设）
+ (void)resetOrigin;

@end

NS_ASSUME_NONNULL_END
