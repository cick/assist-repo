//
//  CACContacts.h
//  通讯录「号码 → 名字」统一查表
//
//  为什么不做成各进程自己查 CNContactStore：
//    · 设置 App / 电话 App / InCallService / SpringBoard 是不同进程，
//      通讯录授权（TCC）按 App 分别授予，InCallService 里经常拿不到；
//    · 号码格式还经常不一致（通讯录存 +86 138…，来电是 138…）。
//  所以由 root 的 CACRecDaemon 直接读 AddressBook.sqlitedb 生成一张表，
//  谁要名字就查这张表 —— 不依赖 TCC，也不怕进程沙盒。
//

#ifndef CACContacts_h
#define CACContacts_h

#import <Foundation/Foundation.h>

/// 映射表落盘位置（daemon 写，其他进程只读）
#define kCACContactsMapPath @"/var/jb/usr/share/callassist/contacts.plist"

/// 号码归一化：只留数字，去掉 0086 / 86 国际前缀。
/// 「+86 138-0013-8000」「008613800138000」「13800138000」→「13800138000」
FOUNDATION_EXPORT NSString *CACNormalizePhone(NSString *raw);

/// 按号码查通讯录名字；查不到返回 nil（调用方自己回落显示号码）。
/// 表里同时存了「完整号码」和「后 8 位」两种键，所以 +86 差异、区号差异都能命中。
FOUNDATION_EXPORT NSString *CACContactNameForNumber(NSString *number);

/// 丢弃内存缓存，下次查询重新读盘（daemon 重新导出后调用）
FOUNDATION_EXPORT void CACContactsFlushCache(void);

#endif /* CACContacts_h */
