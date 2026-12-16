//
//  CACT9.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.110：拨号盘 T9 拼音搜号。
//
//  ── 现场结论（v0.9.109 探针实测，非推测）────────────────────────────────────
//  iOS 16.3.1 的拨号盘类链是：
//        MPKeypadViewController  →  DialerController  →  PhoneViewController  →  UIViewController
//  也就是说 `DialerController` 的老链路**仍然有效**，MPKeypadViewController 只是在它上面
//  盖了一层元数据缓存（`_metadataCache` / `_IDSstatusCache`）。所以：
//    · `-phonePad:keyDown:`（v28@0:8@16c24，第二参是 **char**）可用；
//    · `-phonePadDeleteLastDigit:`、`-_dialWithRequest:` 可用；
//    · 真正的界面在 `DialerController._dialerView`（PHHandsetDialerView，
//      实例 frame 0,0,428,926），其内部结构为：
//          PHHandsetDialerView
//            ├─ TPDialerNumberPad（12 个 PHHandsetDialerNumberPadButton）
//            └─ PHHandsetDialerLCDView
//                 ├─ _numberTextField（PHLCDViewTextField，号码 36pt）
//                 ├─ _contactLabel   （UILabel 18pt）★ 姓名就显示在这里
//                 ├─ _addContactButton / _pillView（SIM 标识）
//  实测输入 "88" 时 `-_metadataNameForDialerText` 返回 nil、`_contactLabel` 尺寸为 0×0，
//  说明「没有匹配」时系统只是把 label 留空 —— 正好留给我们填 T9 结果。
//
//  ── 本文件做什么 ────────────────────────────────────────────────────────────
//  把联系人姓名转成「拼音首字母 T9 串」，输入数字时按前缀匹配，命中就把姓名写进
//  `_contactLabel`。不拦截、不改写用户输入，系统原有的「号码查联系人」优先。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 在电话进程里装 T9。非 MobilePhone 进程直接返回。
void CACT9Install(void);

/// 重建联系人索引（通讯录变更时调用；内部自带节流）。
void CACT9ReloadIndex(void);

/// ★ v0.9.128：设置里切换「总开关」时**实时**重新套用。
///   关 → 立刻还原成 iOS 原生拨号盘；开 → 立刻重建索引并显示 T9 候选。
void CACT9HandlePrefsChanged(void);

/// ★ v0.9.131：设置面板切换总开关时，由通知带值即时更新缓存，
///   不必等 cfprefsd 缓存刷新（根面板开关走此通道一定生效）。
void CACT9SetMaster(BOOL on);

/// ★ v0.9.134：从 notifyd state 同步总开关（设置面板写 / SpringBoard 播种）。
///   Darwin 通知的 userInfo 不跨进程（接收方恒 NULL），v0.9.131~133 的「通知带值」
///   从未生效；state 存在 notifyd 里不受 App 沙盒限制，是真机上唯一可信通道。
void CACT9SyncMasterFromState(void);

/// ★ v0.9.134：开机播种 —— 只在 SpringBoard 的 %ctor 调用：它读得到
///   com.dev.callassiststatusbar 域真值，写进 notifyd state 供所有进程冷启动读取。
///   绝不能在 App 进程调（它们读不到真值，会把 state 覆盖成默认 YES）。
void CACT9SeedMasterState(void);
/// ★ v0.9.144：号码归属地查询（"江苏南京 移动"），查不到返回 nil。
///   拨号盘 / 来电 / 通话记录三处共用同一个内置号段库 phone.dat。
NSString *CACPhoneAreaForNumber(NSString *number);


NS_ASSUME_NONNULL_END
