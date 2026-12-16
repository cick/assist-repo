//
//  CACOverlayView.h
//  CallAssistStatusBar v2
//
//  状态栏叠加层：左 / 中 / 右三个区域，分别承载「时间(+日期/农历/节气/节日)」
//  「网速」「电池」三个条目的富文本。
//
//  安全设计：
//  - userInteractionEnabled = NO，hitTest 直接返回 nil（绝不吃触摸）
//  - 所有外部方法内部 @try/@catch，异常不外泄
//  - 只操作自己的 3 个 UILabel，不碰状态栏其它子视图
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACOverlayView : UIView

// 本帧是否真的画了时间（CACController 用它决定要不要隐藏原机时间）
@property (nonatomic, assign, readonly) BOOL timeVisible;

// 重新读取偏好
- (void)reloadFromPrefs;

// 刷新一次文本（时间/网速/电量）
- (void)tick;

@end

NS_ASSUME_NONNULL_END
