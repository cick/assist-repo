//
//  CACRecordingsTab.h
//  CallAssistStatusBar v2
//
//  v0.9.184：把电话 App 底部「语音留言」换成「录音文件」列表。
//

#import <Foundation/Foundation.h>

/// 只在 MobilePhone 进程内安装，其它进程调用直接返回。
void CACRecordingsTabInstall(void);
