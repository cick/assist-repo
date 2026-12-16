//
//  CACCallerName.h
//  来电 / 去电 / 通话记录显示名：通讯录优先
//

#ifndef CACCallerName_h
#define CACCallerName_h

#import <Foundation/Foundation.h>

/// 安装显示名增强（幂等）。在各进程的 %ctor 里调用即可，
/// 类不存在时静默跳过（设置 App 里没有 TUCall / CHRecentCall）。
FOUNDATION_EXPORT void CACCallerNameInstall(void);

#endif /* CACCallerName_h */
