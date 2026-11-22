//
//  CACRecPlayback.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.174：通话记录详情页内嵌录音播放条
//
//  只在 MobilePhone（电话 App）进程生效：钩 MPRecentsContactHeaderViewController
//  （通话记录点开后的详情卡片），按「通话时间窗 + 号码」匹配 Recordings 目录里的 m4a，
//  在详情页底部插一条可播放/暂停/拖动进度的播放条。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 在 %ctor 里调用。内部自带进程门控：只有 MobilePhone 会真正装钩子。
void CACRecPlaybackInstall(void);

NS_ASSUME_NONNULL_END
