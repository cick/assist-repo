//
//  CACController.h
//  CallAssistStatusBar v2
//
//  叠加层生命周期管理。设计原则（根治之前的「安装完死机」）：
//  1. 完全【不 hook】系统任何 layoutSubviews / didMoveToWindow。
//     挂载完全由本类自己的 NSTimer 驱动，频率可控（默认 1 秒）。
//     之前版本 hook layoutSubviews 里 addSubview + 改 frame + 隐藏状态栏 item，
//     会把状态栏拖进「重排 -> hook -> 再重排」的死循环，导致 SpringBoard 卡死。
//  2. 默认关闭：装上去 dylib 休眠，只有 Enable=YES 才启动定时器。
//  3. 所有对外方法 @try/@catch，异常绝不外泄。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACController : NSObject

+ (instancetype)shared;

// 进程启动后延迟调用：按偏好决定是否启动
- (void)startIfEnabled;

// 收到偏好变更通知时调用
- (void)handlePrefsChanged;

// 停止并摘除
- (void)stop;

@end

NS_ASSUME_NONNULL_END
