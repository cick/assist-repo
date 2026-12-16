//
//  CACFormatEditor.h
//  CallAssistStatusBar 设置面板 —— 长按格式按钮弹出的 DSL 编辑弹窗
//
//  长按「格式一 ~ 十三 / 无格式」中的任意一个，弹出带动画的编辑窗：
//    · 文本框里是当前格式的 DSL（已保存的覆盖优先，否则用内置预设）；
//    · 「保存」= 写入 timeFormatDSL_<idx> 并广播通知，顶部状态栏当场生效；
//    · 「关闭」= 什么都不做直接关掉；
//    · 「恢复预设」= 清掉覆盖，回到内置预设。
//

#import <UIKit/UIKit.h>

extern NSString *const CACPrefsDomain;
extern NSString *const CACPrefsNotify;

@interface CACFormatEditorController : UIViewController

- (instancetype)initWithFormatIndex:(NSInteger)idx;   // idx 0~13

@end
