//
//  CACT9Probe.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.108：T9 拨号盘「现场取证」探针（临时诊断设施）。
//
//  ── 为什么需要它 ────────────────────────────────────────────────────────────
//  iOS 16 的电话拨号盘实际由 `MPKeypadViewController` 驱动（`DialerController` /
//  `PHHandsetDialerView` 是旧版链路，在本机不参与显示）。对它的静态逆向只能拿到
//  方法名与 type encoding：
//        _updateName                       v16@0:8
//        _metadataNameForDialerText        @16@0:8
//        _metadataCacheDidUpdate:          v24@0:8@16
//  **但拿不到 ivar 布局、当前输入文本从哪个对象读、命中姓名写到哪个 label。**
//  而 T9 恰好只差这三样。与其猜着 hook（猜错就是真机崩溃 / 显示错位），
//  不如让进程自己把现场写出来：本探针在拨号盘出现与每次输入变化时各导出一份快照。
//
//  ── 约束（诊断代码同样不能碰坏宿主）─────────────────────────────────────────
//  · 纯 runtime swizzle，不引入任何私有框架；
//  · 每次导出都 `@try` 包住，失败只丢这一行，不影响拨号；
//  · 每次进程启动最多导 8 份，写文件本身也有大小上限，不会滚雪球；
//  · 只读：不改文本、不改视图、不拦任何用户操作。
//  · 卸载方式：删掉 Makefile 里的 CACT9Probe.m 与 Tweak.x 里那行安装调用即可。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

NS_ASSUME_NONNULL_BEGIN

/// 装上探针。**只应在 MobilePhone 进程里调用**（其它进程没有 MPKeypadViewController，
/// 内部会自行早退）。重复调用是安全的。
void CACT9ProbeInstall(void);

NS_ASSUME_NONNULL_END
