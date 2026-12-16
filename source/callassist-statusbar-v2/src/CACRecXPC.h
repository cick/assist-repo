//
//  CACRecXPC.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.160：通话录音采集改为对接原版 root 音频服务 CallAudioService。
//    协议：标准 NSXPC over Mach service "com.xybp888.callaudioservice"，
//    消息进 sendMessageWithName:arguments:，名 startRecording / stopRecording。
//    服务端是独立的 root LaunchDaemon（用 CoreAudio Process Tap 真正录到通话双路），
//    本类只负责建连并发消息，不碰 AudioSession（SpringBoard 里碰必失败）。
//
//  全部方法线程安全、可重入；失败静默，只写日志。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 接通时调用：让音频服务开始录音。参数会带 UUID/号码，供服务端命名与停止匹配。
/// @param uuid   本通电话唯一标识（CXCall.UUID 字符串），停止时必须用同一个。
/// @param name   联系人/号码显示名（用于文件名）。
/// @param number 号码。
void CACRecXPCStart(NSString *uuid, NSString *name, NSString *number);

/// 挂断/手动停止时调用：让音频服务停止并落盘。
void CACRecXPCStop(NSString *uuid);

/// 下次发消息前强制重建连接（服务重启后用；一般无需手动调）。
void CACRecXPCInvalidate(void);

NS_ASSUME_NONNULL_END
