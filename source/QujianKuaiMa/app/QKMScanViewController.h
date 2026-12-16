//
//  QKMScanViewController.h — 取件快码 Assit / Author: AssitDev
//  本机扫码：直接用摄像头扫柜机 / 驿站的二维码、条码，扫到即解析入库。
//  不依赖菜鸟 / 丰巢等第三方 App 的深链，因此不会出现「点了只打开首页」。
//

#import <UIKit/UIKit.h>

@interface QKMScanViewController : UIViewController
/// 扫到并入库后回调（added = 本次新增条数，code = 识别到的码，原文 = payload）
@property (nonatomic, copy) void (^onFinish)(NSInteger added, NSString *code, NSString *raw);
@end
