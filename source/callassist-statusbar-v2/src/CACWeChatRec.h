//
//  CACWeChatRec.h
//  微信视频通话自动录音：音频会话检测端（只注入 WeChat 进程）
//

#import <Foundation/Foundation.h>

/// 在 %ctor 里调用；内部自判进程名，非 WeChat 直接返回（零副作用）
FOUNDATION_EXPORT void CACWeChatRecInstall(void);
