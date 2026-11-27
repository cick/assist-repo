//
//  CACAudioRoute.h
//  通话音频输出（来电 / 拨出 分别指定：跟随系统 / 听筒 / 免提）
//
//  为什么必须放在 InCallService 进程里做：
//    通话音只由 InCallService 播放，AVAudioSession 是**按进程**的，
//    在 SpringBoard 里改 session 对正在通话的那个进程没有任何影响。
//
//  三个选项的真实含义（与设置页文案一致）：
//    0 跟随系统：恢复 iOS 默认，category 带 AllowBluetooth，连着蓝牙就走蓝牙；
//    1 听筒    ：category 不带 AllowBluetooth → 蓝牙 HFP 被摘掉，声音回到听筒；
//    2 免提    ：同上 + overrideOutputAudioPort:S。会抢到外放，蓝牙同样不接管。
//
//  只在这一通电话「刚接通」时应用一次（另加 1.2s 一次兜底），
//  之后不再干预 —— 这样用户在通话界面上手动切换扬声器/蓝牙仍然有效。
//

#ifndef CACAudioRoute_h
#define CACAudioRoute_h

#import <Foundation/Foundation.h>

/// 在 InCallService 里安装。非通话进程调用无副作用（内部自判）。
FOUNDATION_EXPORT void CACAudioRouteInstall(void);

/// ★ 免提接听：打「本通强制免提」标记。
///   在接听之前调用；接通后 CACRouteApply 会忽略「来电音路」偏好、强制切免提，
///   并在用户手动切换音路后停止干预（保持既有重试停止逻辑）。通话结束自动复位。
FOUNDATION_EXPORT void CACAudioRouteForceSpeakerForCurrentCall(void);

#endif /* CACAudioRoute_h */
