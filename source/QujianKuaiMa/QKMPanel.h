#import <Foundation/Foundation.h>

/// SpringBoard 内的快捷面板：不依赖桌面 App 是否注册成功。
/// 三个分段：取件码清单 / 查件入口 / 设置
@interface QKMPanel : NSObject
+ (instancetype)shared;
- (void)toggle;
- (void)dismiss;
- (void)refresh;
/// 主题切换后原地重建面板（并停在指定分段）
- (void)rebuildWithTab:(NSInteger)tab;
/// 3.5.0：偏好变化（App 里改了液态 / 在途 / 入口显示）后原地重建，保持当前分段。
/// 面板没展开时什么都不做。
- (void)rebuildKeepingTab;
/// 新码到达时的顶部横幅
- (void)showBannerForCode:(NSString *)code station:(NSString *)station;
@end
