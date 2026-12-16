//
//  CACSuspendBar.h
//  悬浮底栏（图标胶囊）
//
//  只在 MobilePhone 进程生效：把系统底部的 UITabBar 变透明（保留占位，
//  不动 viewControllers，避免「改 tab 数量 → selectedIndex 越界 → 空白页」），
//  再在底部浮起一条圆角毛玻璃胶囊，只显示图标。
//
//  胶囊里显示哪些项由设置里四个开关控制：
//    suspendTabRecents / suspendTabContacts / suspendTabKeypad / suspendTabRecordings
//  总开关 suspendBar 关闭时立即把原生 tabBar 还原。
//

#ifndef CACSuspendBar_h
#define CACSuspendBar_h

#import <Foundation/Foundation.h>

FOUNDATION_EXPORT void CACSuspendBarInstall(void);

#endif /* CACSuspendBar_h */
