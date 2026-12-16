#import <Foundation/Foundation.h>

@interface QKMBubble : NSObject
+ (instancetype)shared;
/// 挂到独立置顶窗口（可重复调用，自动去重与置顶）
- (void)mount;
/// 按偏好显示 / 隐藏
- (void)setEnabled:(BOOL)on;
/// 待取角标 + 透明度刷新
- (void)refresh;
@end
