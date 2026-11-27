//
//  CACCallRecord.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.146：通话录音引擎（对标「电话助手」通话录音）
//
//  设计取舍（v1 = 先框架后采集）：
//    · 只在 SpringBoard 进程启动：CXCallObserver 在桌面进程能看到全部通话生命周期，
//      AVAudioRecorder 录麦克风。真机验证音质后再决定是否上「双路合成」。
//    · 自动模式（recMode=0）：接通即录、挂断即存；
//      手动模式（recMode=1）：通话中显示悬浮录音按钮，点击开始/停止。
//    · 偏好 recEnable / recMode / recShowStatus 走 CACPrefs 镜像链路。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 在 %ctor 里调用（内部自带进程门控，非 SpringBoard 直接返回）。
void CACCallRecordInstall(void);

/// ★ v0.9.198：通话界面「录音」按钮（替换 FaceTime）。只在 InCallService 进程生效，内部自带门控。
void CACRecInCallUIInstall(void);

/// 偏好变更时调用：重读 recEnable/recMode，关总开关会停掉正在进行的录音并落盘。
void CACCallRecordHandlePrefsChanged(void);

/// 切换当前录音（手动按钮 / Darwin 通知 rectoggle 调用）。
void CACCallRecordToggle(void);

/// 当前是否正在录音（供状态指示读取）。
BOOL CACCallRecordIsRecording(void);

/// 录音目录（dylib 与设置面板两处共用，必须一致）。
FOUNDATION_EXPORT NSString *const CACCallRecordDir;

NS_ASSUME_NONNULL_END
