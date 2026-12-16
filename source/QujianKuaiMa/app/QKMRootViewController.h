#import <UIKit/UIKit.h>

@interface QKMRootViewController : UIViewController
/// 外部（扫码页 / 深链）改过数据后，让首页重算卡片与统计
- (void)refreshData;
/// 打开本机扫码（摄像头）
- (void)presentScanner;
@end
