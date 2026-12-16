//
//  CACCells.h
//  CallAssist 状态栏与图标 —— 原版风格自定义 cell
//
//  原版 CallAssistSetting.bundle 的每个页面 plist 用的是
//      { cell = PSSwitchCell, cellClass = ZSPSSwitchCell, label, subtitle, key, default }
//  即「标准 cell 类型 + 自定义 cellClass 覆写渲染」，共 4 种自定义外观：
//
//      ZSPSSwitchCell   -> CACSwitchCell   开关 + 标题 + 多行灰色副标题
//      ZSSliderCell     -> CACSliderCell   标题  −  ──滑块──  ＋  数值
//      ZSEditTextCell   -> CACStepperCell  标题/副标题  +  数值 − ＋
//      ZSCallAssistCell -> CACEditorCell   深色多行编辑框（格式串）
//
//  这 4 个类不依赖 Preferences 的任何内部实现：值直接从 specifier 的
//  key / defaults / default 三个属性走 CFPreferences 读写，避免运行时
//  因私有方法签名不符而崩溃。
//

#import "CACPrefsShim.h"

extern NSString *const CACPrefsDomain;
extern NSString *const CACPrefsNotify;

/// 读 specifier 绑定的偏好值（空则回落 default）
id      CACCellReadValue(PSSpecifier *sp);
/// 写 specifier 绑定的偏好值，并广播变更通知
void    CACCellWriteValue(PSSpecifier *sp, id value);
/// ★ v0.9.295：把整个偏好域导出到共享镜像（排序页等自定义写值场景用）
void    CACDumpPrefsMirror(void);
/// 按 cellClass / subtitle 计算行高（控制器加载后写回 specifier 的 height 属性）
CGFloat CACCellHeightForSpecifier(PSSpecifier *sp);
/// specifier 的副标题（没有则返回 nil）
NSString *CACCellSubtitle(PSSpecifier *sp);

#pragma mark - 自定义 cell

/// 公共基类：负责一次性建视图 + 每次刷新填值
@interface CACCellBase : PSTableCell
- (void)cacBuild;      // 只建一次视图
- (void)cacApply;      // 每次刷新时填值
/// ★ v0.9.79：取「当前权威 specifier」。
///   框架的建表流程是 [cell init…specifier:] → [cell refreshCellContentsWithSpecifier:]，
///   部分 iOS 版本上**前者拿到的 specifier 还没有数据**（自定义键一个都没有），
///   后者才是完整的。所有取值一律走这个方法，别再直接摸 self.specifier。
- (PSSpecifier *)cacSpec;
/// specifier 在 cell 建好之后才带上数据时回调（默认空实现，模板库用来重建卡片）。
- (void)cacSpecifierDidChange;
- (UILabel *)cacMakeLabel:(CGFloat)size color:(UIColor *)color;
- (UIButton *)cacMakeStepButton:(NSString *)glyph;
/// 偏好被别处改写后（dylib 切格式会把该格式的布局写回布局键）重读一次。
/// 只有绑定「布局键」的 cell 会真的刷新 —— 否则页面上的数字会与实际生效值脱节。
- (void)cacPrefsChanged;
@end

/// 开关 + 标题 + 副标题（对应原版 ZSPSSwitchCell）
@interface CACSwitchCell : CACCellBase
@end

/// 标题 + 滑块 + 数值（对应原版 ZSSliderCell）
@interface CACSliderCell : CACCellBase
@end

/// 标题/副标题 + 数值 ± 步进（对应原版 ZSEditTextCell）
@interface CACStepperCell : CACCellBase
@end

/// ★ v0.9.80：天气文字配色 —— 预设渐变 + 调色盘自定义
/// 写的是 `weatherTextColor`（`#a` 纯色 / `#a,#b,#c` 逐字渐变），dylib 侧早就在吃这个格式。
@interface CACColorStyleCell : CACCellBase
@end

/// ★ v0.9.202：录音日期里的「星期几」颜色 —— 标题 + 实时色块 + hex，
/// 点一下弹系统调色盘，写的是 `recWeekColor`（`#RRGGBB`，dylib 侧同格式读取）。
@interface CACWeekColorCell : CACCellBase
@end

/// ★ v0.9.209：左侧标题 + 右侧三段控件（通话音频输出：来电 / 拨出）
/// specifier 键：label（左侧标题）、titles（三段文字）、validValues（对应真实值）、key/default
@interface CACRouteCell : CACCellBase
@end

/// ★ v0.9.75：天气模板库 —— 两列缩略图网格（点一下即时生效）
/// 缩略图由 dylib 用同一套渲染代码生成，写在共享目录；见 src/CACWeatherTemplates.h
@interface CACWeatherGalleryCell : CACCellBase
@end

/// 深色多行编辑框（对应原版 ZSCallAssistCell）
@interface CACEditorCell : CACCellBase <UITextViewDelegate>
@end

/// ★ 分段选择（格式一~八/无格式、对齐方式、网速格式…）
///
/// 为什么不用 stock 的 `PSSegmentCell`：它写值走 Preferences 内部链路，
/// 不一定广播我们的 Darwin 通知 → 在设置里点「格式二」要等注销才生效。
/// 自己实现：值直接从 specifier 的 validValues/key 读写，写完立刻广播，
/// dylib 收到就重画 → **点一下，顶部状态栏时间当场换成那个格式**。
@interface CACSegmentCell : CACCellBase
@end

/// ★ v0.9.116：根页图标卡片（仿原版「电话助手」首页）
///
/// specifier 额外键：
///   cacIcon   = SF Symbol 名（clock.fill / battery.100 / cloud.sun.fill …）
///   cacTint   = red/orange/green/teal/blue/indigo/purple/pink/gray
///   cacSwitch = YES 时右侧画 UISwitch（读 key/default/defaults），否则画 chevron
@interface CACIconCell : CACCellBase
@end
