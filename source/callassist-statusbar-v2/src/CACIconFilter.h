//
//  CACIconFilter.h
//  CallAssistStatusBar v2
//
//  隐藏状态栏系统图标（定位/蓝牙/闹钟/静音/VPN/专注/耳机/方向锁/录屏/电量），
//  以及隐藏系统【自带的左上角时间】（原机时间），把位置让给插件自己画的时间。
//
//  ★ 关于原机时间的识别（v0.7.0 修正的关键点）
//    旧版要求「类名含 StatusBarItem」，而 iOS 16/17 上原生时间视图其实是
//    `_UIStatusBarStringView`（UILabel 子类，也是原版电话助手接管的那一个），
//    类名里根本没有 StatusBarItem —— 所以旧版的隐藏从来没生效过，
//    用户看到的就是「系统时间和插件时间两个时间叠在一起」。
//    现在改成三条规则并联：
//      ① 类名含 TimeItemView / DateItemView
//      ② item.identifier（KVC 取）含 time / date
//      ③ 类名含 StatusBarStringView 且文本是纯时钟串（12/24 小时都认）
//
//  安全要点：
//    · 本类只在【外部定时器】里被调用，绝不在任何 layout hook 里调用；
//    · hidden / alpha 不触发 superview 重排，暴力复写也不会有重排死循环；
//    · 原机时间只在「叠加层这一帧确实画了时间」时才隐藏，
//      否则锁屏（默认不显示插件时间）会连一个时间都没有。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACIconFilter : NSObject

+ (instancetype)shared;

// 重新计算「要隐藏哪些图标」+「是否允许隐藏原机时间」
- (void)reloadFromPrefs;

// 幂等应用。hideSystemTime = 本帧插件是否正在显示自己画的时间；
// 为 NO 时会把之前藏掉的原机时间放回来。
- (void)applyToStatusBar:(nullable UIView *)statusBar
          hideSystemTime:(BOOL)hideSystemTime;

// 关闭功能时调用：把之前隐藏过的图标 / 时间全部恢复
- (void)restore;

// 诊断用：把状态栏视图树导出成文本（调试边框打开时由 CACController 落盘）
- (NSString *)dumpTreeOfStatusBar:(nullable UIView *)statusBar;

#pragma mark - item 级隐藏（v0.9.16）
//
//  ★ 为什么「只藏视图」不够（定位图标一直是藏不掉的根因）：
//    iOS 16/17 的定位指示器是 `_UIStatusBarIndicatorLocationItem`，它**自己实现了**
//    `-canEnableDisplayItem:fromData:`（模拟器 iOS 16.4 实测：该方法的 IMP 与父类
//    `_UIStatusBarItem` 的不同 → 说明是本类覆盖）。系统每次刷新状态栏都会重新问一遍
//    「这个 item 要不要显示」，我们要藏就得在**这里**回答 NO，而不是去把它的视图
//    hidden 掉（视图会被反复重建/重排，藏了也白藏）。
//    原版电话助手钩的正是这个方法（analysis/hooks-final.md 第 285 条：
//    MSHookMessageEx @0xf9e2c → _UIStatusBarIndicatorLocationItem
//    canEnableDisplayItem:fromData: @0x17c4a0）。
//
//    另外后台活动（`_UIStatusBarBackgroundActivityItem`）也有一个定位形态：
//    实测 `-_systemImageNameForActivityType:` 在 type = 12/13 时返回
//    `location.north.circle.fill` —— 这就是左上角那个定位箭头/胶囊。

/// 装上 item 级隐藏钩子（幂等）。返回本次新装上的钩子数量。
+ (NSInteger)installItemHooks;

/// 「状态栏 item 对象」是否该被隐藏（给 canEnableDisplayItem: 钩子用）。
/// 判定顺序：
///   ① item 自己报出的 `indicatorEntryKey`（iOS 16 上每个 indicator item 都有，
///      如 alarmEntry / vpnEntry / rotationLockEntry / locationEntry）→ 走精确表；
///   ② 认不出 entry 时退回 identifier/类名关键字匹配。
/// 只认配置表里的东西；认不出的一律放行（返回 NO），绝不误伤。
- (BOOL)shouldSuppressItem:(nullable id)item withData:(nullable id)data;

#pragma mark - 图标条联动（v0.9.17）
//
//  ★ 新语义（隐藏 / 显示 各司其职，且不会出现「两个图标叠在一起」）：
//      isShowSystemX OFF        → 不画，且把系统原件藏掉（用户理解：关了就不该有）
//      isShowSystemX ON + 在用  → 画彩色图标，并把系统原件藏掉（避免重影）
//      isShowSystemX ON + 没在用 → 不画也不藏（系统自己也不显示）
//      HideXIcon ON             → 藏，且不画（hide 优先于 show）
//
//   于是 CACIconThemeView 每帧要把「我画了哪些」告诉这里。

/// 图标条本帧实际绘制出来的 ident 集合（可为 nil = 什么都没画）
/// ★ v0.9.75：系统「这一刻自己要画的 entry」集合（alarmEntry / bluetoothEntry …）。
/// 来自 `canEnableDisplayItem:fromData:` 钩子，是「跟随系统」最权威的一路。
/// nil = 还没有任何信息（调用方应退回别的判据，绝不能当成「都不在用」）。
- (nullable NSSet<NSString *> *)liveSystemEntries;

- (void)setDrawnIdents:(nullable NSSet<NSString *> *)idents;

#pragma mark - ★ v0.9.25：一帧的边界（多宿主必需）
//
//  ★ 为什么必须有这两个方法（本轮「锁屏出现 2 组图标」的根因）
//
//    v0.9.23 起一个进程里会同时挂**好几套**图标条（桌面 / 每个 App 场景 /
//    文件夹 / 锁屏各一套），它们每帧都会各自调一次 `setDrawnIdents:`。
//    而 `setDrawnIdents:` 会**整体替换**「本帧画了哪些」并顺带重算隐藏集合
//    （重算时还会 `restore` 把之前藏过的原件全放回来）—— 于是：
//
//      宿主A 画完 → 记 {闹钟,蓝牙,电池…} → 藏掉 A 上的系统原件
//      宿主B 画完 → 记 {}（这个宿主没有 data，什么都画不出来）
//                   → 集合「变了」→ restore() 把 A 刚藏好的原件**全放回来**
//                   → 而且关键字集合缩成空，后面的 applyToStatusBar: 直接早退
//      ⇒ **被显示的那个宿主上，系统原件一个都没藏住** → 用户看到「2 组图标」。
//
//    修法：一帧内所有宿主画的图标取**并集**，并且把「重算 + restore」推迟到
//    一帧画完之后（`commitFrame`）统一做一次。这样每一套图标条看到的隐藏规则
//    都是同一个、且只会变大不会变小。
//
//  调用契约（CACController.cacTick 里就是这么写的）：
//      [filter beginFrame];
//      for (每个宿主) [iconView updateWithStatusBar:host];   // 期间 setDrawnIdents 只累加
//      [filter commitFrame];                                 // 统一重算隐藏集合
//      for (每个宿主) [filter applyToStatusBar:host hideSystemTime:NO];
- (void)beginFrame;

/// 收尾本帧：把并集落到隐藏集合上（变了会先 restore 再按新规则重设）
- (void)commitFrame;

/// 本帧绘制出来的 ident 集合（诊断用）
- (NSSet<NSString *> *)drawnIdents;

/// ★ v0.9.76 诊断用：最近 60 秒内「系统自己问过要不要画」的 entry 清单（含距今秒数）。
/// 排查「跟随系统不准」时，这一行能直接回答「我们凭什么判它在用」。
- (NSString *)liveEntriesDiag;

/// ★ v0.9.76 诊断用：item 级钩子实际装上了几个类（0 = 钩子没装上，live 判据整条失效）
+ (NSInteger)installedHookCount;

/// 给 item 级钩子用：这个 `_UIStatusBarData` entry 对应的图标该不该藏
- (BOOL)shouldSuppressEntryKey:(nullable NSString *)entryKey;

@end

NS_ASSUME_NONNULL_END
