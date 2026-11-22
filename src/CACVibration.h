//
//  CACVibration.h
//  CallAssistStatusBar
//
//  ★ v0.9.107：接通 / 断开振动（对标原版「振动设置」）
//
//  用公开的 `CXCallObserver` 观察通话状态，不注入 MobilePhone、不 hook 任何私有类：
//      · 去电接通 / 去电断开
//      · 来电接通 / 来电断开
//      · 可选自定义强度与时长（走 `AudioServicesPlaySystemSoundWithVibration`）
//
//  只在 SpringBoard 进程里跑（CXCallObserver 在那一个进程里就能看到全部通话）。
//

#import <Foundation/Foundation.h>

/// 启动观察（幂等；非 SpringBoard 进程直接返回）。
void CACVibrationStart(void);

/// 按当前设置振一下（给设置面板的「测试」按钮用）。
void CACVibrationPlayNow(void);
