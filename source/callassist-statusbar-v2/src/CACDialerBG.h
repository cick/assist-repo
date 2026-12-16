//
//  CACDialerBG.h
//  拨号键盘页背景（图片 / 视频）
//
//  素材目录：/var/jb/usr/share/callassist/DialerBG/
//    bg.mp4 / bg.mov / bg.jpg / bg.png / bg.heic —— 取第一个存在的当背景。
//  只在 MobilePhone 进程生效，挂在 MPKeypadViewController 的 view 最底层。
//

#ifndef CACDialerBG_h
#define CACDialerBG_h

#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString *CACDialerBGDir(void);
FOUNDATION_EXPORT NSString *CACDialerBGCurrentPath(void);

FOUNDATION_EXPORT void CACDialerBGInstall(void);

/// 当前背景的平均亮度（0=全黑，1=全白）；-1 表示没启用背景 / 还没算出来。
/// 悬浮底栏用它决定在拨号页图标该用白色还是深灰。
FOUNDATION_EXPORT CGFloat CACDialerBGLastLuminance(void);

#endif /* CACDialerBG_h */
