//
//  CACIslandCall.h
//  上岛适配：普通语音来电时，在屏幕顶部弹「灵动岛样式」胶囊来电卡，
//  卡上带【静音接听 / 免提接听 / 拒接】三颗按钮（0.9.369）。
//
//  设计取舍：
//    · 只在 SpringBoard 安装（CXCallObserver 在桌面进程看得到全部通话）。
//    · 默认关闭：只有偏好 islandCallUI=1 才装；关掉时普通来电完全交回系统原生界面。
//    · 不与 CACVideoRing 抢：视频来电（hasVideo）交给视频卡，这里只处理语音来电。
//    · 窗口 hidden=NO、绝不 makeKeyAndVisible（沿用已验证的来电卡窗口机制）。
//    · 接听直接向 CallKit 提交 CXAnswerCallAction；免提/静音由调用方先打标记，
//      与 CACHandsFree 共用 CACAudioRoute 的「本通强制免提」通道。
//

#ifndef CACIslandCall_h
#define CACIslandCall_h

#import <Foundation/Foundation.h>

/// 安装（内部只认 SpringBoard + islandCallUI 开关；其它进程/关闭时直接返回）
FOUNDATION_EXPORT void CACIslandCallInstall(void);

/// 调试预览：通知 com.dev.callassiststatusbar.island.test 触发，30s 自动收起
FOUNDATION_EXPORT void CACIslandCallPreview(void);

#endif /* CACIslandCall_h */
