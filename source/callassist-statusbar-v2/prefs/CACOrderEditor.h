//
//  CACOrderEditor.h
//  通用「菜单拖动排序」页（v0.9.295）
//
//  两个设置页共用同一个类，靠 prefKey 区分，互不干扰：
//    suspendTabOrder -> 悬浮底栏胶囊的菜单顺序
//    recTabOrder     -> 关闭悬浮底栏后原生底部标签的顺序
//

#import <UIKit/UIKit.h>

@interface CACOrderEditorController : UIViewController

/// 偏好键：suspendTabOrder / recTabOrder
@property (nonatomic, copy) NSString *prefKey;
/// 页面顶部说明文字
@property (nonatomic, copy) NSString *headText;

@end
