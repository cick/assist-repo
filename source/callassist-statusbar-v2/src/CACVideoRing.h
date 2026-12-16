//
//  CACVideoRing.h
//  视频来电「锁屏自绘提示」
//
//  ── 为什么要有这一层（真机取证结论，不是猜）──
//    iOS 16.3.1 上第三方 App 的**视频**来电（hasVideo = YES）走系统 CallKit 视频界面时，
//    真机表现为：锁屏只有震动、整屏黑色、解锁后也没有可操作界面。
//    同一部机器上「微信语音」来电完全正常 —— 说明 CallKit 通道本身是通的，
//    坏的是「视频界面」这条渲染路径（系统视频界面底子是纯黑，等对端视频流；
//    流没来 / 被我们的接管代码动过，就只剩一块黑）。
//
//    继续在系统那个界面上打补丁已经证明不可靠，所以这里换方案：
//    **不碰系统视频界面**，在 SpringBoard 里自己画一层来电卡：
//      · 显示是谁（通讯录名字）、哪个 App 的视频通话；
//      · 「接听」/「拒绝」直接向 CallKit 提交 CXAnswerCallAction / CXEndCallAction；
//      · 接通或挂断后自动收起，交回系统（或交给对端 App 自己的通话界面）。
//
//  ── 边界（踩过的坑）──
//    · 只在 SpringBoard 安装：CXCallObserver 在桌面进程能看到全部通话；
//      装进 App 会重复出界面。
//    · 窗口只 `hidden = NO`，**绝不 makeKeyAndVisible** —— 抢 key window 会把
//      锁屏密码键盘 / 系统来电界面顶掉，正是「黑屏点不动」的经典成因。
//    · 窗口层级取 UIWindowLevelAlert + 1000，盖住 CoverSheet，但不碰系统 alert 通道。
//    · 只处理 hasVideo 且**非呼出**且未接通的通话；语音来电保持系统原生（原生是好的）。
//

#ifndef CACVideoRing_h
#define CACVideoRing_h

#import <Foundation/Foundation.h>

/// 安装（内部只认 SpringBoard；其它进程直接返回）
FOUNDATION_EXPORT void CACVideoRingInstall(void);

/// 供录音模块复用：把每一次 CXCall 变化喂进来（可为 nil）
FOUNDATION_EXPORT void CACVideoRingFeed(id call);

/// 当前是否正在显示自绘来电卡（录音模块据此避免抢音频会话）
FOUNDATION_EXPORT BOOL CACVideoRingIsShowing(void);

/// ★ v0.9.253 微信来电（微信不进 CallKit，只能由 PushKit 状态驱动）
FOUNDATION_EXPORT void CACVideoRingShowWeChat(NSString *name, NSString *kind);
FOUNDATION_EXPORT void CACVideoRingHideForWeChat(void);

#endif /* CACVideoRing_h */
