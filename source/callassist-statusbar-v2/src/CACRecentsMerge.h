//
//  CACRecentsMerge.h
//  最近通话「同号码跨时间归纳」（展示层，不改系统数据库）
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// 在 %ctor 里调用，内部只认 MobilePhone 进程。
void CACRecentsMergeInstall(void);

/// 偏好变更时调用：开关关掉后立刻还原所有隐藏行与合并缓存。
void CACRecentsMergeHandlePrefsChanged(void);

/// v0.9.242：按 occurrence 的 uuid 取「数据库里的那一条记录」
/// （date/duration/number），给详情行内播放条按时间窗匹配录音用。
/// 只有详情页「全部记录」里 DB 独有的行才会用到；取不到返回 nil。
NSDictionary * _Nullable CACMRRecordForUUID(NSString *uuid);

/// ★ v0.9.297：按「这一通的时间 + 号码」去库里取记录（±90s 取最近一条）。
///   单条通话的详情页没有合并、拿不到 occurrence uuid，原生那一行的时长就是空的
///   （微信 VoIP 尤其明显）。详情行用它把 date/duration/status 补回来。
NSDictionary * _Nullable CACMRRecordForCall(id _Nullable call);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
