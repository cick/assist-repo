# CallAssist 状态栏与图标 v2（学习/研究用）

仿「电话助手」**状态栏和图标**模块的越狱插件，复刻四组子功能：

| 子页 | 内容 |
|---|---|
| **时间和网速** | 时间格式总开 / 英文语言 / 格式一~五·无格式 / 自定格式开关 / 时间独立模块 / 模块跟随灵动 / 锁屏显示 / 调试边框 / 整体缩放（滑块）/ 行距 / 上下 / 左右 / 宽度 / 高度 / 对齐方式 / 自定格式串（深色多行编辑框）；网速：显网速 / 锁屏隐藏 / 无流量隐藏 / 显示上传 / 交换位置 / 加粗 / 位置 / 单位 / 字号 / 上下 / 左右 / 宽度 / 高度 / 前缀 |
| **状态栏电池** | 电量数字 / 百分号 / 加粗 / 位置 / 字号 / 文字左右·上下；电池温度 / 电流 / 充电功率；低电量变色 + 阈值 + 颜色 |
| **状态栏图标** | 隐藏 10 个系统图标（定位 / 蓝牙 / 闹钟 / 静音 / VPN / 专注 / 耳机 / 方向锁 / 录屏 / 电量）+ **彩色图标条**：显示 11 项（定位 / 蓝牙 / 闹钟 / 静音 / VPN / 专注 / 耳机 / 方向锁 / 音量 + **电池 / 温度**——后两者无素材，由代码绘制）、**显示开关即权威（打开就一定画）**、**彩色图标开=每个图标一个颜色 / 关=随系统（深底白、浅底黑）**、**主题目录自动解析（rootless 也找得到）+ 素材缺失自动用 SF Symbol 兜底**、**「跟随系统状态自动显隐」**（默认关）、展示区域（左 / 中 / 右）、**垂直位置（顶部 / 居中 / 底部，默认顶部）**、高度 / 间距 / 缩放 / 上下左右、中间避让刘海 |
| **状态栏通用** | 跟随深色 / 文字描边 / 全局文字颜色 / 全局字号偏移 / 内容上下偏移 / 调试边框 / 刷新间隔 |

每个页面**右上角都有「注销」**，点一下确认即可 respring 桌面。

> 本工程为纯 UI 研究用途，**不含任何激活、授权、破解逻辑**。

---

## 零之五、v0.9.369：总开关管住录音 + 上岛适配（灵动岛来电卡）

用户反馈：① 打开通话录音后关总开关，录音还在；② 要有「上岛适配」开关，打开后
来电能静音接听 / 免提接听；③ 每个子功能仍由各自开关单独控制。真机连接后实测确认。

### ① 总开关真正管住通话录音
- **根因**：录音采集在独立 root 守护进程 `CACRecDaemon`（launchd 常驻），它只认
  `reccmd.start` 命令、只看 `recEnable`，**从不读首页总开关 `Enabled`**。
  dylib 关掉后不再发 stop，正在录的 daemon 就一直录；旧指令残留也会照录。
- **修复（daemon/main.m）**：新增 `CACMasterEnabled()` 读镜像
  `/var/jb/usr/share/callassist/prefs.plist` 的 `Enabled`；`CACStartRecording` 开头 gate，
  关闭即拒绝开录。 daemon 与 tweak 一起打包（重编+重签，191 项 entitlements 必须
  从旧二进制 `codesign -d --entitlements :-` 导出，用仓库那份会掉权限/录音全哑）。
- **修复（Tweak.x）**：总开关由开→关的瞬间，先写 `rec_cmd.plist` 的 stop 命令 +
  发 `reccmd.stop` 通知，再杀注入进程/respring，不必等通话自然结束。

### ② 上岛适配开关 `islandCallUI`（默认关）
- 新增偏好开关（设置首页「启用插件」下方，橙色 `phone.bubble.left` 图标），
  Root.plist 的 `items` 与 `PreferenceSpecifiers` 两份都加。
- 新模块 `src/CACIslandCall.m/.h`：只在 SpringBoard + `islandCallUI=1` 时装，
  `CXCallObserver` 只接管**语音 / 呼入 / 未接通**来电（视频来电仍交 CACVideoRing）。
  顶部弹「灵动岛样式」胶囊卡，带【拒接 / 免提接听 / 静音接听】三颗按钮；
  窗口 `hidden=NO`、`UIWindowLevelAlert+12`、绝不 makeKey（沿用已验证机制）。
  接听直接提交 `CXAnswerCallAction` / `CXEndCallAction`（CallKit 动态调用，不 import 框架）。
- **音频侧跨进程**：卡在 SpringBoard，音频 session 在 InCallService。点免提/静音接听时
  写 `island_call_cmd.plist` + 发 `island.answer` 通知；CACHandsFree（InCallService 进程）
  收到后打「本通强制免提」标记（`CACAudioRouteForceSpeakerForCurrentCall`），静音再多发
  `CACHFAttemptMute` 6 次。**不重复接听**，避免两次接听打架。
- 调试：通知 `com.dev.callassiststatusbar.island.test` 预览卡（30s 自动收）；
  日志 `/var/mobile/Library/Preferences/com.dev.callassiststatusbar.islandcall.log`。

★ 关/开总开关会自动 respring + 重启注入进程（0.9.368 机制），这是让开关立即全装/全不装的必要动作。

---

## 零之五、v0.9.368：总开关关闭要重启所有注入进程（不能只 respring SpringBoard）

用户反馈：0.9.367 关掉总开关后「最近通话还是单条汇总显示」——归纳仍在跑。
根因：`CACPrefsChangedCallback` 只在 SpringBoard 里 `exit(0)` respring，但 Filter 白名单
里 `com.apple.mobilephone`(MobilePhone)、`InCallService`、`com.apple.Preferences`、
`MobileSMS`、`MobileAddressBook`、`MobileSlideshow`、`imagent` 等是**独立进程**，
SpringBoard 重启不会重启它们；它们内存里的旧 dylib 还挂着我装的所有 hook，
所以关总开关后这些进程的功能照常生效，表现为「关不干净」。

0.9.368 修复：`CACKillInjectedHosts()` 用 `sysctl(KERN_PROC_ALL)` 枚举进程，
按白名单进程名 `kill(pid, SIGKILL)`（跳过自己），在 SpringBoard 的
`dispatch_after(0.8s)` 里**先杀掉全部注入宿主，再 `exit(0)` 重启 SpringBoard**。
这样每个进程被系统重新拉起时 `%ctor` 都重新读总开关：关 → 一个 hook 都不装；
开 → 装全套，其后的每个子项仍由各自的开关单独控制。

---

## 零之五、v0.9.367：「启用插件」总开关变成真正总闸

用户反馈：设置首页的「启用插件」关掉后，一半功能还在跑（T9、通话录音、归属地、
悬浮底栏、拨号背景、免提、归纳、振动、闹钟、胶囊扩展各自有开关，完全不看总开关）。
0.9.367 起总开关 = **没装插件**：

- `CACPrefs +masterEnabled` 统一读取 `Enabled`（域 `com.dev.callassiststatusbar`，
  `def:NO`，与 `Root.plist` default 及 `CACController`/`CACTimeHook` 对齐），走镜像优先 +
  CFPreferences 兜底，MobilePhone / InCallService / 微信进程都能读到。
- **`%ctor` 总闸**：宿主判定之后、微信早退和 `CACCrashInstall` 之前判断——关闭就
  `return`，**一个 hook / 定时器 / 悬浮窗都不装**；通知监听提前到 gate 之前注册（否则
  关着就再也收不到「重新打开」的通知）。
- **切换即 respring**：`CACPrefsChangedCallback` 头部比较 `masterEnabled` 与缓存，
  变化就由 SpringBoard 延迟 0.6s `exit(0)`（`CACRespringCallback` 那条注销通知保留，
  否则关着开关没法从设置页注销）。这样开→全装、关→全不装，立即一致。
- 测试类通知（振动测试 / 重建联系人索引）也加总开关判断；daemon 只认 dylib 发的
  录音通知，dylib 不装就不会录，无需改 daemon。

---

## 零之五、v0.9.366：深色模式可读性 + 备注折叠 + 背景自定义

- **深色模式下文字不可读根因**：`CACBXPanelStyleFor()` 的「浅色 / 液态」两套主题用
  `labelColor / secondaryLabelColor / tertiaryLabelColor`，系统切深色后这些**动态色变白**，
  但毛玻璃底仍是浅色 → 白字压浅底。改成固定「浅底 + 深字」；`CACPopupShowNote`
  与闹钟卡片的备注字号 12.5 → 14.5，颜色从 0.86/0.45 alpha 提到 0.94/用 `ps.sub`。
- **列表面板备注折叠**：默认最多 2 行，超过才显示「展开全文 ▾ / 收起 ▴」，
  点击只重排面板（`toggleNote:`），不会误进子卡片；`heightForItem:` 同步按展开态算高。
- **闹钟备注按内容自适应**：不再截 3 行，按剩余屏幕高度计算 `maxNoteH` 后一次铺开。
- **弹窗背景可配**：新增 `CACPopupBgMode`（主题默认 / 自定义底色 / 自定义背景图）、
  `CACPopupBgColor`（8 个预设色）、`CACPopupBgImage`（图片绝对路径）。底色按亮度自动选
  深/浅前景色；背景图铺满并加 0.46 黑色遮罩保证文字可读。闹钟卡和列表面板共用同一组键。
- **稍后/停止响铃**：删掉 15s 轮询队列，稍后改用独立 `NSTimer`，并用
  `CACAHSnoozedKey` 挡住同一条被轮询重复弹；响铃加 `gCACAHBellOn` 标志，
  「停止响铃」后已排队的 tick 不再补一声。

---

## 零之五、v0.9.365：几何修正 + 详情子卡片

### 跑马灯几何（按 DIBubbleView 真实蒙版重画）
| 项 | 旧 | 新 |
|---|---|---|
| 圆角 | `MIN(22, …)` 拍脑袋 | `14 - inset`（= `kDIBubbleCardRadius`） |
| 卡片顶 | 假定箭头区 9pt | 同（`cardMask.origin.y = 9`） |
| 箭头位置 | **画在正中间** | `DIBubbleView.arrowX`（实测 84，跟着时间文字走） |
| 周长 | 手写分段求和 | `CACBXPathLength()` 按 `CGPathApply` 采样真实路径 |

新增样式 `CACRainbowMode = 3`「虚线段（流动）」：`lineDashPattern @[6,6]`，
相位走**整数个图案周期**（`k = floor(per/12)`，时长按比例换算）→ 回绕无缝。
`mode 2` 虚线框改成只框卡片主体（y=9 起、圆角 14），和内层卡片严丝合缝。

### 气泡其他
- **油价标题只显示省名**（去掉「油价省份（…）」4 个字，右侧日期/涨跌不再被挤掉）；
  标题行按 178 宽重排：省名 16…62 / ↻ 66…77 / 日期 92…140 / 涨跌 140…178。
- **网速条** 30 → 24pt，字号 11 → 10、行高 16 → 14；底部安全区 10 → 4（底栏顶边不动）。
- **天气定位图标**：`locationPinView.tintColor = systemTeal`（受「彩色图标」开关控制）。
- **城市名跟随设置**：原生只在数据回来那一刻写一次 `DIWeatherCity()`，改设置不刷新 →
  每次布局按 `CACMultiCityEnabled ? 轮播当前城市 : WeatherCity` 对齐一次，并按新文案补宽度。

### 纪念日详情子卡片
点列表面板任意一条 → `CACBXHolidayDetail`（同窗口 level 1000000）：
彩带标签 + 类型、名称 21pt、大数字（倒数/当天/正数/考试四种语义）、胶囊副标签、
日期（考试显示区间）、备注全文（可滚动）、底部提示。主题走 `CACPopupThemeForEntry()`。

### 编辑页键盘
`CACHolidayForm` 监听 `UIKeyboardWillChangeFrame/WillHide`：按遮挡高度设
`contentInset`，并把当前 first responder 滚进可见区；备注/名称加「完成」工具条；
备注加浅色占位文案 + 0.5pt 描边。

---

## 零之四、v0.9.362–364：纪念日正/倒数 + 到点全屏闹钟

### 0.9.362
- 纪念日条目新增 `type / tag / theme / opacity / rangeEnd / rangeEveryDay / times`，
  设置页整页重写（类型分段、考试区间、彩带标签、8 主题、透明度、备注多行、左滑修改）。
- 气泡里的纪念日行改富文本：左侧天数胶囊、右侧彩带标签、当天红字。

### 0.9.363
- **正数日**：`CACBXHolidayDays` 已过返回真实负数，列表不再丢弃已过条目（未来在前）。
- **多时间点提醒**：`times` 数组（最多 6 个），fired key 带时间点。
- 弹窗主题独立：`CACPopupTheme`（-1 = 跟随类型色），与卡片详情主题 `CACBubblePanelTheme` 分开。

### 0.9.364（全屏闹钟）
`CACAHFire` 不再用 `UIAlertController`，改成自绘全屏闹钟 `CACAlarmView`：

| 状态 | 上方小字 | 大数字 | 副标签 | 主色 |
|---|---|---|---|---|
| 倒数日 | 距离 | N 天 | 还有 N 天 | 主题色（跟随=午夜蓝） |
| 当天 | 就是 | 今天 | 第 N 周年 | 红 |
| 正数日 | 已经 | N 天 | DAY +N | 粉（跟随=樱粉） |
| 考试区间 | 今天是第 | N / 共 M 天 | 还剩 M 天考完 | 主题色 + 进度条 |

设置（`DateInfoPrefs.bundle/Root.plist` 的「纪念日弹窗」组）：`CACPopupTheme`、
`CACSnoozeMinutes`（5/10/30）、`CACPopupShowNote`。

调试入口（Darwin 通知，仅 SpringBoard）：
`DebugAlarm`（第一条）、`DebugAlarmExam`（合成考试区间）、
`DebugAlarmPast`（合成正数日）、`DebugAlarmClose`（收掉弹窗）。
日志 `/var/mobile/Library/Preferences/cac_alarm.log`。

**踩过的三个坑（都是「窗口挡住触摸但一片空白」）：**
1. `CACAHStartBell()` 内部第一句就是 `CACAHStopBell()`；如果在 StopBell 里顺手
   `removeFromSuperview`，刚挂上的弹窗会立刻把自己删掉。必须把「停铃」和「收卡片」拆开。
2. `UIWindow` 关掉弹窗后是 `hidden`，下次复用时必须先 `hidden = NO`，否则第二条弹窗永不出现。
3. Darwin 通知回调在后台线程，直接建 UI 只会得到「窗口在、内容不画」，必须 `dispatch_async` 回主线程。

另：负数天数不能用 `(NSInteger)(delta / 86400.0 + 0.5)`（恰好 -36 天会算成 -35），要 `llround`。

---

## 零之三、v0.9.356~358：气泡定位 / 数据刷新

真机日志逐层定位出来的三个漏项（0.9.355 只补了「手势」，气泡仍是 0×0）：

| 版本 | 日志证据 | 补的东西 |
|---|---|---|
| 0.9.355 | `点击时钟 | 热点手势触发（handler=1）` | 状态栏热点 + tap 手势 |
| 0.9.356 | `气泡 | 已展示 window=1 frame={{0,0},{0,0}}` | `DIPresentBubble()` 的展示日志 / 异常捕获 / `bubbleDidShow` |
| 0.9.357 | `定位 size=168x210 anchor=74,45 frame={{8,46.8},{168,210}}` | 按热点锚点设 frame + arrowX |
| 0.9.358 | — | `DIBubbleRefresh()`：掩码 / 天气 / 节假日 / 系统监控快照，`onUpdate` 回调 |

`DIPresentBubble()` 现在按 `gDIHotspotRect`（热点在屏幕固定坐标系里的范围）换算锚点：
`x = anchor.x - width/2`、`y = anchor.y + 2`，再钳进窗口边界，
`arrowX = anchor.x - x` 让箭头继续指着时钟。

--- 

## 零之二、v0.9.355：补回「点状态栏时间弹气泡」+ 入口位置 + 精简胶囊设置

### 1. 点时间没气泡 —— 源码重建时漏了热点安装

`DateInfoMain` 的 `%ctor` 原本只有 6 步里的 2 步：`DIInstallStatusBarHotspot`、
`DISetStatusBarHotspotEnabled`、`DIStartConfigObservation`、`DIHolidayProvider start`、
天气 `configureWithEnabled` 全漏了。结果源码版 dylib 被 SpringBoard 加载后，
**`DIPresentBubble()` 没有任何调用方**，点时间自然不弹。

之前能弹是因为 SpringBoard 里还 mmap 着**原版二进制**（磁盘上换成源码版不影响已加载的进程）；
14:19 那次重装 respring 后才换成源码版，症状立刻出现。

补回的实现（`dateinfo/src/DIClockTapTarget.m`）：

- hook `_UIStatusBarForegroundView` / `STUIStatusBarForegroundView` 的 `layoutSubviews`；
- 先调原实现，再往前景视图上加一个透明 74×38 的 UIView；
  有真实时钟 rect 时以时钟中心定位，没有就退回「状态栏中央、y=2」；
- 视图上挂 `UITapGestureRecognizer` → `DIClockTapTarget handleTap:` → 弹/收气泡；
- 同步把热点的**屏幕固定坐标**写进 `gDIHotspotRect`，`sendEvent:` 钩子据此放过触摸，
  否则「刚弹出就被自己的 dismiss 逻辑收掉」；
- 同时补上总开关回调、配置观察、节假日 provider `start` 和天气 `configureWithEnabled`。

日志里能看到 `状态栏热点 | 安装完成 legacy=… modern=…` 和 `点击时钟 | 热点手势触发`。

### 2. 设置入口位置

「气泡边框与倒计时」从 Root 第 9 项挪到 **「状态栏和图标」→「快捷时间胶囊」的下一项**。
两个 plist（`items` / `PreferenceSpecifiers`）都要同步改。

### 3. 去掉胶囊页的「外观 / 七色跑马灯边框」

第三方 `DateInfoPrefs.bundle/Root.plist` 的第 24~28 项是「外观」分组（七色跑马灯边框 /
转一圈秒数 / 跑马灯样式 / 反向流动）。这些偏好已经有独立设置页，留着就是两套入口。

不直接改第三方 bundle 的文件（升级会被还原），而是在 `CACDateInfoHostController`
动态子类里覆写 `-specifiers`，按 key 过滤掉那四项和「外观」分组标题。

--- 

## 零之一、v0.9.354：修「设置里点新入口没效果」

0.9.353 只加了 `prefs/Resources/CACBubble.plist`，**没建控制器类**。
Root.plist 的 `PSLinkCell` 里 `detail` 存的是**类名**（`NSClassFromString` 后 push），
`CACBubble` 这个类不存在 → 拿到 nil → 点入口什么都不发生（不崩溃、也不跳转）。

修法（`prefs/CACControllers.m`，CACExtras 段后面）：

```objc
@interface CACBubble : CACBaseListController
@end
@implementation CACBubble
- (NSString *)cacPlistName { return @"CACBubble"; }
@end
```

每个子页都是「`PSListController` 子类 + `cacPlistName` 返回同名 plist」这一对，缺一个就废：
- 只有类没 plist → 走兜底面板（`plist 未能加载，这是兜底面板`）
- 只有 plist 没类 → **点了没反应**（本节）

--- 

## 零、v0.9.353：油价省名 / 倒计时主题 / 一段流长度可调

### 1. 油价行改成「油价省份【江苏】」

原来标题是 `%@油价`（如「江苏油价」），换成 `油价省份【%@】`，省名用橙色 semibold 高亮。
8 个全角字放不进原来的 62pt，所以：

| | 改前 | 改后 |
|---|---|---|
| 标题 | `江苏油价` 12pt，宽 62 | `油价省份【江苏】` 9.5pt，宽 78 |
| 刷新 ↻ | x=78 | x=94 |
| 日期 | x=92 宽 46，`12.10 预计` | x=106 宽 34，`12.10` |
| 涨跌 | x=140 宽 38 | 不变 |

「预计」两个字让给了省名——涨跌箭头本身已经表示这是预测值，日期才是用户要看的
「下次调价 / 数据时间」。省名超过 3 字（黑龙江 / 内蒙古）时 `adjustsFontSizeToFitWidth`
自动缩到 0.85，不截断。

换省走的是 `CACOilProvince` 偏好 + Darwin 通知，选完立刻重绘，**不用重开气泡**。

### 2. 倒计时弹窗五套主题

`CACBXHolidayPanel` 的配色原来全硬编码（深色毛玻璃 + 白字）。现在抽了一张
`CACBXPanelStyle` 表，只换「底色 / 描边 / 圆角 / 文字色 / 遮罩浓度」，
**布局、行高、滚动区和点按命中区一行没动**，所以换主题不会把「点外面关闭」弄坏。

| # | 主题 | 卡片 | 圆角 |
|---|---|---|---|
| 0 | 深色（默认，与 0.9.352 完全一致） | `UIBlurEffectStyleDark` | 22 |
| 1 | 浅色 | `SystemMaterialLight` | 22 |
| 2 | 午夜蓝 | `#0B1322` 96% + 蓝描边 1pt | 20 |
| 3 | 霓虹 | 近黑 94% + 青色描边 1.5pt | 24 |
| 4 | 奶白纸质 | `#F7F3EA` 不透明 + 0.5pt 淡描边 | 18 |

偏好键 `CACBubblePanelTheme`（整数 0~4）。模糊主题仍用 `UIVisualEffectView`，
实色主题直接铺 `backgroundColor`；取内容视图走 `isKindOfClass:` 判断，
不再写死 `card.contentView`（普通 UIView 没这个属性）。

### 3. 一段流的长度可拖

`CACBXRainbowView` 原来把段长写死 `0.30 / 2.0`（路径接了两圈所以除以 2）。
现在加 `segment` 属性，从 `CACRainbowSegment` 偏好读：

```objc
CGFloat segPref = CACBXFloatPref(@"CACRainbowSegment", 30.0);
rv.segment = (segPref > 1.0) ? segPref / 100.0 : segPref;   // 设置页存百分比
```

★ **`_appliedSegment` 必须进 `startSpinning` 的「参数没变就别重启动画」比较**，
否则拖完滑块 `startSpinning` 直接 return，长度看起来毫无反应
（这和 0.9.350「一段流动不生效」是同一个坑）。

### 4. 新设置页「气泡边框与倒计时」

之前跑马灯的四个偏好（`CACRainbowEnabled/Speed/Mode/Reverse`）**在设置里根本没有入口**，
只有 dylib 在读 —— 这次补上了，顺便加段长滑块：

`prefs/Resources/CACBubble.plist`（新），入口挂在 Root 的第 9 项（「其他增强设置」之后），
图标 `sparkles` / purple。

- 气泡边框跑马灯：显示开关 / 流动方式（全局·一段）/ 一段流的长度（8~85%）/ 跑完一圈秒数（0.6~20）/ 反向流动
- 倒计时弹窗主题：深色 / 浅色 / 午夜 / 霓虹 / 纸质

★ plist 必须**两份**：`items`（自定义 cell 用 `key`/`label`/`validTitles`）和
`PreferenceSpecifiers`（Settings 用 `Type`/`Key`/`Titles`/`Values`）。
只写一份时，走另一条路径会「cell 类对、数据没有」→ 整行空白。

---

## 零之零、DateInfo 已并入本工程（2026-12-10）

`DateInfo.dylib`（原作者「快捷时间胶囊 1.5.3」的二进制）此前只是躺在
`layout/Library/MobileSubstrate/DynamicLibraries/` 里当静态文件，改不了。
现在它已被完整还原成 Objective-C 源码，放在本工程 **`dateinfo/`** 子目录，
并由主 Makefile 自动构建：

```
make package        # 先编 dateinfo → 覆盖 layout 里的 DateInfo.dylib → 打一个 deb
make dateinfo       # 只编 DateInfo
make dateinfo-clean # 清 DateInfo 中间产物
```

`before-package` 已把 `DateInfo.dylib` / `DateInfo.plist` 列入自检，
缺一个就中止打包，避免再打出「DateInfo 是旧二进制 / 干脆没有」的残包。

| | 原版二进制 | 现在（源码编译） |
|---|---|---|
| 大小 | 945,216 | 899,216 |
| 架构 | arm64 + arm64e | arm64 + arm64e |
| 源码 | 无 | `dateinfo/src/`（17 个 .m）+ `dateinfo/headers/` |

- 源码结构、还原依据、改法：见 `dateinfo/README.md`
- 原始反编译伪代码留在 `dateinfo/decompiled/`，逆向脚本在 `dateinfo/tools/`

> ★ 坑：子 make 必须清掉主 make 导出的 `THEOS_PROJECT_DIR` / `_THEOS_LOCAL_DATA_DIR`
> 等变量（`env -u`），否则会拿主工程的 layout 与 .theos，报
> `internal-library-stage_ Error 13 (os error 2)`。别改成 `$(MAKE) -C`。
>
> ★★ 另一个坑（0.9.355）：Theos 的 `package` 顺序是
> `package:: internal-package-check stage before-package internal-package` ——
> **stage 在 before-package 之前**。所以 dateinfo 必须挂在 `before-stage`，
> 挂在 `before-package` 会导致编出来的新 dylib 晚于 stage 的拷贝，
> deb 里装的还是上一次的旧文件（layout 已是 933200，包里还是 899216）。


## 零、v0.9.29 本轮：修「点开设置直接闪退」+ 探针层安全整改 + 崩溃现场记录器

### 用户反馈
> 我点击设置都直接闪退

### 排查（先定界，再动手 —— 别猜）

1. **先证明「不是面板的锅」**：把 v0.9.27 与 v0.9.28 的 deb 解包逐文件比对 ——
   文件清单完全一致，`CACStatusBarIcon.plist` / `Root.plist` / `Common` / `Battery` / `Timers`
   **字节完全相同**；`CACPrefs` 二进制虽然字节有差（682 处），但 `strings -a | sort | comm`
   显示**两边字符串表 1016 条一字不差** ⇒ 只是链接期布局 / 版本号字节差异，**面板功能没变**。
   ⇒ **崩溃来自 dylib，不是偏好面板。**
2. **看哪些新代码会在「设置」进程里无条件跑**：v0.9.28 只新增了三处（多宿主单选、数值槽位、系统探针）。
   其中只有一件事会在**每个被注入进程**里、**每一帧**都执行 —— **系统探针层（`src/CACProbe.h`）**。
3. **找到最大那条风险**：上一版为了让探针在任何进程都能用，会**主动 `dlopen` 私有框架**
   （`Celestial` / `MediaExperience` / `BluetoothManager` / `MobileTimer` / `NetworkExtension`）。
   往一个**本来没加载**这些框架的宿主进程里硬塞私有框架 —— 触发的是框架自己的 `+load` / 初始化 /
   断言，**崩在信号层（SIGSEGV / SIGILL / SIGTRAP），`@try/@catch` 根本抓不到**。
   而 `Filter` 白名单里**恰好有 `com.apple.Preferences`**，插件的图标条在设置里照样挂载 ⇒
   症状「点开设置一两秒后闪退」完全吻合。
4. **工程里当时没有任何崩溃捕获**（`grep UncaughtException|signal(` 零命中）⇒ 拿不到现场。

### 修法（三条，缺一不可）

**① 彻底不用 `dlopen`** —— 探针只认「进程里**本来就已经注册**的类」（`NSClassFromString`）：
- 在 **SpringBoard**（状态栏图标真正显示的地方）这些框架本来就在 → **功能 1:1 保留**；
- 在别的进程里取不到 → 老老实实回「问不到」，退回 entry / 视图树那条链。
- 音量改为只用**公开** `AVAudioSession.outputVolume`（删掉私有 `AVSystemController` 那条路 ——
  两者取到的是**同一个值**，为这点收益去碰私有框架不值）；蓝牙优先用**公开**音频路由，
  私有 `BluetoothManager` 仅在「进程里已有该类」时才问。
- ★ **红线：这个项目不许再出现 `dlopen` 私有框架。** 「值不值得为一个图标去加载别人的私有框架」
  的答案是**不值得**。

**② 探针只在该跑的时候跑 + 单条兜底**：
- `CACIconThemeView` 里**只在「跟随系统」开关打开时**才填探针 —— `CACIconShouldDraw` 只在
  `followSystem == YES` 那条分支读它，关掉时跑它就是白跑（白跑的偏偏是最不该随便碰的活）；
- 每条探针各自 `@try` 包住（`CACProbeGuarded`），一条抛异常不影响其余，统一按「问不到」处理。

**③ 加崩溃现场记录器 `src/CACCrash.h`（新增）**：
- 装「未捕获异常 + 致命信号」处理器，把异常名/原因/调用栈（或信号号 + 调用栈）追加写到
  `/var/mobile/Library/Preferences/com.dev.callassiststatusbar.crash-<进程名>.txt`；
- 信号处理器里**只用 async-signal-safe 调用**（`open`/`write`/`close`/`snprintf`/
  `backtrace_symbols_fd`/`raise`），路径预存进 C 数组，绝不碰 ObjC 运行时；
- 装完把信号按 `SIG_DFL` 重发，**保留系统自己的崩溃日志行为**；
- 探针层配套 `CACProbeTraceOnce`：每个探针**每进程第一次执行**前后各留一行痕
  ⇒ 万一还有硬崩，文件最后一行就是「开始」却没等到「完成」的那个探针，**直接点名**。

**④ 加应急总闸**（插件该有的基本礼貌）：
设备上只要存在 `/var/mobile/Library/Preferences/com.dev.callassiststatusbar.disabled`，
插件就完全不接管（`%ctor` 里 `CACDisabledByFlag()` 直接 return，respring 生效）。
某一版万一把某个宿主搞崩，用户用文件管理器建个空文件就能自救，**不必等我发新版**。

### 两个只在头文件里才会犯的编译坑（本轮踩到）
| 报错 | 根因 | 修法 |
|---|---|---|
| `null passed to a callee that requires a non-null argument [-Werror,-Wnonnull]` | 头文件写了 `NS_ASSUME_NONNULL_BEGIN`，形参没标注就是 nonnull；调用处传 `nil` | 形参显式标 `_Nullable`，函数体里先 `if (!paths) return nil;` |
| `use of undeclared identifier 'kXXX'` | ivar 里是**定长数组** `int8_t _probes[kXXX]`，而 `#define kXXX` 写在 `@implementation` **之后** | `#define` 必须放到 `@implementation` **之前**，且全文件只留一处 |

> 另有两条通用教训：头文件里的信号/异常处理器要写 `static inline`（否则在某些编译单元里
> 会变成「未使用的静态函数」）；`CACProbesFill` 末尾要用的 `CACProbeTriText` 必须**前置声明**。

---

## 零、v0.9.21 本轮：真机「素材一个都加载不到」+ 彩色关掉改为随系统

### 用户反馈

> 「设置了**显示锁定图标 / 显示静音图标 / 显示闹钟图标**都是打开的状态，结果左上角也不显示。
> 你帮我实现。**彩色图标打开就显示彩色，不打开就随系统显示**。」

（附截图：顶栏左上角空白，右侧是系统自己的信号 / WiFi / 电量）

### 根因（真机才有、编译期毫无提示）：主题目录写死在**非 rootless** 的位置

`CACIconThemeView.reloadFromPrefs` 里主题目录的默认值是：

```objc
_themePath = [CACPrefs stringForKey:@"themePath"
                                def:@"/Library/PreferenceBundles/CACPrefs.bundle/theme"];
```

这是**传统越狱（rootful）**的位置。而本包由 `tools/pack.sh` 打成 **rootless deb**，
文件实际装在：

```text
/var/jb/Library/PreferenceBundles/CACPrefs.bundle/theme/System/Alarm.png
```

设备上的 `/Library/PreferenceBundles/...` **根本不存在** → `cacThemeImage:` 永远返回 nil →
**所有走素材的图标（闹钟 / 方向锁 / 静音 / 定位 / VPN / 蓝牙 / 耳机 / 音量）一个都画不出来**。
面板能打开（PreferenceLoader 走的是 `/var/jb` 那条路），插件也在跑（叠加层文字正常），
唯独图标条是**静默空白** —— 所以「开关打开却什么都没有」。

这类 bug 的三个特点，让它躲过了前面几轮：**编译期无提示**、**模拟器复现不了**
（模拟器里压根没有这个 bundle）、**面板也不报错**。

### 改法一：主题目录自动解析（`CACThemePathCandidates`，纯函数）

| 优先级 | 候选 | 说明 |
|---|---|---|
| ① | 用户填的 `themePath` | 填了就必须尊重 |
| ② | `/var/jb` + 用户填的 | 老面板占位符就是 `/Library/...`，很多人照它填过 → 自动补前缀 |
| ③ | `/var/jb/Library/PreferenceBundles/CACPrefs.bundle/theme` | rootless |
| ④ | `/Library/PreferenceBundles/CACPrefs.bundle/theme` | 传统越狱 |
| ⑤ | 由 **dylib 自身位置**反推（`dladdr` → `../../PreferenceBundles/...`） | 最硬：越狱怎么改路径都不会错 |

逐个用 `NSFileManager` **验货**（存在 + `System/` 下有素材），第一个真的存在的就是它；
一个都不存在则退回第一候选，并把「解析到了哪儿、存不存在」写进诊断文件。

### 改法二：素材缺失时的 SF Symbol 兜底

定义表新增 **`symbol` 列**（`alarm.fill` / `lock.rotation` / `speaker.slash.fill` …）。
素材读不到就改用系统自带矢量图形画，**开关打开一定有东西显示**。
这一档不是锦上添花：没有它，任何主题路径问题都会长成「开关失灵」的样子，
用户只能认为功能坏了。`tools/linticon.py` 现在会强制检查
「非程序化图标必须有 symbol 兜底、程序化图标不许有」。

### 改法三：「彩色图标」关掉 → 随系统

用户要求「不打开就随系统显示」。以前非彩色档是把 `tintColor` 置 `nil`，
让素材按自带的浅灰（216）画 —— 碰到**浅色状态栏**直接看不见，而且也不是「随系统」。

现在非彩色档的颜色按三级回退取**状态栏自己的前景色**：

```text
① _UIStatusBar.currentStyleAttributes.textColor   ← 系统就是拿它画那一排图标的，最准
② windowScene.statusBarManager.statusBarStyle    ← 公开 API，LightContent→白 / DarkContent→黑
③ traitCollection.userInterfaceStyle             ← 深色模式→白、浅色模式→黑
```

深色状态栏白图标、浅色状态栏黑图标，与系统原图标一致；电池 / 温度（程序绘制）
在非彩色档也从「写死黑色」改成同一套颜色。

### 改法四：总开关不再覆盖单项开关

`isShowSystemicon` 在历史版本里默认是**关**，存量用户的偏好里很可能躺着 `false`。
只要用户在下面单独打开了某个图标，本帧就不再拿总开关拦它
（`!showSysIcons && !proc && !anyUserOn` 才拦）—— 避免「总开关静默吃掉单项开关」。

### 验证

* 模拟器真行为断言 **245 / 245**（新增：候选路径顺序与 `/var/jb` 自动补前缀、
  dylib 反推、去重、`CACMonochromeHex` 三档、SF Symbol 兜底列完整性 + 主符号可取图）
* 打包前 `lintctl.py`（control）+ `linticon.py`（定义表 ↔ 面板默认值 + symbol 兜底列）双双通过
* 产物 `com.dev.callassiststatusbar_0.9.21+debug_iphoneos-arm64.deb`：control 9 字段唯一、
  dylib **fat arm64 + arm64e**、图标页 plist **81 项双格式无重复 key**、
  `/var/jb` 路径与全部 SF Symbol 名字已落包、bundle `0.9.21 / 111`、`System/` 23 个素材齐全

### 排查入口（真出问题看这里）

主题目录解析失败时，**即使没开「显示调试边框」**也会写：

```text
/var/mobile/Library/Preferences/com.dev.callassiststatusbar.icons-<进程>.txt
```

里面含：解析到的主题目录（第几个候选、是否存在）、总开关 / 跟随系统 / 垂直位置 /
展示区域 / 彩色的当前值、**每个图标卡在哪一道闸门或取自哪个来源（素材 / SF Symbol / 程序化）**、
本帧实际画出几个、每个图标的最终帧。

---

## 一、v0.9.20 上一轮：把「显示 XX 图标」开关真正变成权威

### 用户反馈

> 「这样的图标还是没正确显示呀。**显示闹钟图标开启**，我顶部实际没看到闹钟图标，
> 同步修复下其他几个，使得最后图标如第一个图。」

（附一张状态栏截图：一个白色胶囊里 4 个黑色图标）

### 根因：那个开关从来就只是「允许」，不是「显示」

`CACIconInUse()`（v0.9.17 引入）判定的是**「系统这一帧在不在用这个功能」** ——
读 `_UIStatusBarData` 的 entry（`alarmEntry` / `vpnEntry` / `rotationLockEntry`…），
视图树只做兜底。渲染循环里三道闸门是这样串的：

```text
① 总开关 isShowSystemicon        ② 用户开关（隐藏开 / 显示关）        ③ CACIconInUse：系统在不在用
```

于是「**显示闹钟图标**」打开后还要再过 ③：**没设闹钟**时 `alarmEntry` 不来、
`existingEntryKeys` 里没有它、视图树里也没有那个 item → ③ 判 NO → **什么都不画**。
用户看到的就是「开关明明开着，顶部就是没有闹钟」。

这不是 bug 修不修的问题，而是**语义定错了**：用户对「显示」二字的理解是
「**打开 = 图标条里就该有它**」，而不是「允许系统在用它的时候顺便画一下」。
定位 / VPN / 勿扰 / 耳机 / 音量 全都是同一个毛病 —— 这就是「其他几个」也要一起修的原因。

### 改法：把 ③ 变成可选项，默认不参与

新增纯函数 `CACIconShouldDraw(idx, data, visibleKw, followSystem)`：

| 档位 | 行为 |
|---|---|
| `followSystem = NO`（**默认**，面板新开关「跟随系统状态自动显隐」关） | **显示开关就是唯一依据**：开着就画 |
| `followSystem = YES`（面板打开该开关） | 回到旧行为：只有系统这一帧在用的才画 |

配套的三处口径统一：

1. **优先级不变**：「隐藏 X」最优先（`cacSystemIconAllowed:` 在判定之前拦掉），
   所以「隐藏永远压得住显示」；
2. **程序化图标（电池 / 温度）** 在任何档位都常驻 —— 它们没有对应 entry 可查
   （系统在「不显示电量百分比」时也会把 `batteryEntry.enabled` 置 NO，拿它判「在不在用」必然误判）；
3. **默认值重排**（见下表），避免「一升级就冒出一排图标」，
   同时保证用户点名要的（闹钟 / 锁屏 / VPN）默认就在。

| 图标 | 闹钟 | 方向锁 | VPN | 蓝牙 | 电池 | 温度 | 定位 | 勿扰 | 静音 | 耳机 | 音量 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `defaultOn` | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✕ | ✕ | ✕ | ✕ | ✕ |

### 顺手清掉的两个「同一条语义散两处」

**A. 代码默认值 ≠ 面板默认值。**
`cacSystemIconAllowed:` 里写死的是 `def:YES`，而面板 plist 里「显示音量图标」写的是
`default=false` —— 键没写过时**面板显示「关」、代码却当「开」**。现在默认值统一取
定义表新增的 `defaultOn` 字段，并由 **`tools/linticon.py`** 在打包前机械核对
（11 条定义 × showKey 默认值 × hideKey 必须默认 false），不一致直接中止打包。

**B. 「显示开关关掉」竟然会把系统原件也藏掉。**
`CACIconFilter` 的隐藏集合原来是「hide 开 **或 show 关**」→ 默认关的那几个图标
（定位 / 静音 / 勿扰 / 耳机 / 音量）会在用户什么都没做的情况下被抹掉系统原件，
用户只会觉得「图标又少了」。现在改成：

| 开关 | 作用 |
|---|---|
| 「隐藏 X」（hideKey） | **唯一**会隐藏系统原件的地方 |
| 「显示 X」（showKey） | 只决定「要不要用我们的彩色素材重画」；关掉 = 退回系统原本的样子 |

### 顺带加了设备侧诊断（这类问题只在设备上复现）

打开「显示调试边框」后，每 5 秒（内容变化时）把**本帧图标条决策表**写到：

```text
/var/mobile/Library/Preferences/com.dev.callassiststatusbar.icons-<进程名>.txt
```

里面逐图标记录**卡在哪一道闸门**（总开关关 / 用户开关 / 跟随系统判为不在用 / 素材加载失败 /
读不到电量温度）以及**最终帧**（x/y/w/h），另加一行「本帧实际画出 N 个」。
以后再有「某个图标看不到」，看一眼日志就能定位，不用再猜。

### 验证

* 模拟器真行为断言 **187 / 187 通过**（新增：显示开关即权威、跟随系统两档、
  「entry 权威说关也压不住用户显式打开」、程序化常驻、定义表 ↔ 面板 plist 默认值端到端比对）；
* `tools/linticon.py` 回放：把「显示音量图标」默认值临时改成 true，脚本精确报出
  `volume：默认值不一致 —— 定义表 defaultOn=NO，面板 isShowSystemVolume default=true`；
* `tools/lintctl.py`：control 9 字段唯一、单一 `Changelog` 头 → dpkg 可解析。

deb：`packages/com.dev.callassiststatusbar_0.9.20+debug_iphoneos-arm64.deb`。

---

## 零、v0.9.19 本轮：修复 v0.9.18「装不上 → 插件菜单整条消失」

### 现象

设备上安装 v0.9.18 报错，Sileo / apt 终端里是：

```
dpkg: error processing archive .../com.dev.callassiststatusbar_0.9.18_iphoneos-arm64.deb (--unpack):
 parsing file '/var/jb/Library/dpkg/tmp.ci/control' near line 117 package 'com.dev.callassiststatusbar':
 duplicate value for user-defined field 'Changelog'
Errors were encountered while processing: ...
E: Sub-process /var/jb/usr/bin/dpkg returned an error code (1)
```

用户看到的结果是**「插件菜单栏都不显示了」** —— 因为 dpkg 是在 *unpack* 阶段失败的：
它已经先把旧版（0.9.17）的文件删掉了，新的又没铺开，等于**装了个零**，设置里那条入口自然整条消失。

### 根因：control 里出现了两个 `Changelog:` 字段头

`control` 是 Debian 控制文件，规则是 **一个字段名只允许出现一次**，历史日志必须作为
**「行首带一个空格 / Tab 的续行」**挂在前一个字段下。v0.9.18 里我把新日志插在了最前面，
但**把旧日志的标题行 `Changelog: v0.9.17` 原样留在了中间**，于是文件里同时存在：

```
 32: Changelog: v0.9.18      ← 字段头
 ...  • 新增「电池图标」「温度图标」…
 38:  .                      ← 续行（行首空格）
 39: Changelog: v0.9.17      ← ❌ 又一个字段头，dpkg 直接拒绝
 40:  • 插件改名为「顶栏时间Assit」…
```

dpkg 在段落结束（第 117 行，文件末尾）才报重名，错误信息里的行号是**段落末行**而不是出错行
—— 这也解释了为什么之前盯着第 117 行看不出问题。

修法：把第 39 行降级为续行（`Changelog: v0.9.17` → ` v0.9.17`，行首补一个空格），
保证**全文件只有一个 `Changelog:` 字段头**，其余历史版本全部沿用既有的 ` v0.9.16` / ` v0.9.15` 续行风格。

### 顺手加固：打包前强制校验 control（`tools/lintctl.py`）

这类问题**编译期完全看不出来**，`make` 全绿、deb 也能正常生成，只有装到手机上才炸。
所以新增 `tools/lintctl.py`，复刻 dpkg 的段落 / 字段解析规则，在**打包前**拦下来；
已接进 `tools/pack.sh`（`set -e`，校验不过 = 中止打包，不会再产出坏包）：

| 校验项 | 说明 |
|---|---|
| 字段名唯一 | 重名直接报 `duplicate value for user-defined field 'X'`，并指出首次出现的行号 |
| 续行合法 | 非空行必须是字段头或**以空格 / Tab 开头**；续行不许出现在首个字段头之前 |
| 必填字段 | `Package` / `Version` / `Architecture` / `Maintainer` / `Description` |
| 其它 | `Package` 名合法（小写 + `. + -`）、字段值非空、LF 行尾、文件末尾有换行 |

对**旧坏包**回放校验 → 精确命中「第 39 行 `Changelog` 重复（首次在第 32 行）」；
对修好的 control → 通过。

### 版本号顺势跳到 0.9.19（不重发 0.9.18）

设备端 apt 缓存里已经躺着那份坏包
（`/var/jb/var/cache/apt/archives/com.dev.callassiststatusbar_0.9.18_iphoneos-arm64.deb`），
**沿用 0.9.18 有被复用缓存 / 被源判定为同版本不升级的风险**，所以直接跳到 **0.9.19** 强制重新下载。

本轮**没有任何功能代码改动**（`src/` 与 `prefs/` 全未动，仍是 0.9.18 的实现），
只是把包装修好重新打一遍，因此 v0.9.18 那批功能（电池 / 温度图标、贴顶布局、总开关默认开）在本次一并真正生效。

### 验证

- **control 静态校验**：解包出来的 `control` → 9 字段唯一、单一 `Changelog`、续行合法 → 通过。
- **产物复验（解包）**：`control` 9 字段齐全（`Version: 0.9.19`）；dylib 仍是 **fat arm64 + arm64e**；
  图标页 plist **80 项双格式**且新键 `isShowSystemBatteryIcon` / `isShowSystemTempIcon` /
  `iconAlignV` / `iconColorful` 全部落包；bundle 版本 `0.9.19 / 109`；System 素材 23 个齐全；
  `control.tar.gz` 内含 `control` + `postinst`。
- deb：`packages/com.dev.callassiststatusbar_0.9.19+debug_iphoneos-arm64.deb`。

### 安装 / 升级提示

- 包标识未变（`com.dev.callassiststatusbar`），可直接覆盖升级，装完注销（respring）生效。
- **源上要换成 0.9.19**（源索引 Packages 需刷新），否则设备仍会看到 0.9.18。
- 如果 Sileo 因为上次失败残留了半装状态，先在终端跑一次 `dpkg --configure -a`（或
  `apt-get install -f`）再装。

---

## 零、v0.9.18 本轮：电池 / 温度图标 + 图标贴顶 + 总开关默认开

用户三件事（截图反馈）：

> 1. 电池图标和温度图标都没有显示在彩色图标条里。
> 2. 定位、蓝牙这些图标**都要在最上面展示**。
> 3. 点击「隐藏」要能真正把它关掉（隐藏逻辑再理一遍）。

### 1. 电池 / 温度为什么一直不显示 —— 它们从没进过彩色图标条

v0.9.17 的图标定义表只有 9 条（定位 / 蓝牙 / 闹钟 / 静音 / VPN / 专注 / 耳机 / 方向锁 / 音量），
**没有电池和温度**。电池以前走的是另一条「右侧自定义电量」老路（`isShowBatteryicon`），温度是
`CACStatusBarBattery.plist` 里的一个 DSL 分组 —— 两者都不在彩色图标条里，所以用户看到的
「彩色图标条」里永远没有电池 / 温度。

而且 `theme/System/` 里**根本没有**这两张素材（那里只有 23 个裸名 PNG：定位 / 蓝牙 / VPN …），
所以不能像别的图标那样「加载素材画」。本轮改为**用 Core Graphics 现画**：

| 图标 | 画法（`CACIconThemeView.m`） | 数据来源 |
|---|---|---|
| 电池 | 圆角外壳 + 电极头 + 按电量比例填充（颜色：充电绿 / ≤20% 红 / ≤40% 黄 / 其余绿）+ 可选百分比文字（沿用面板「显示百分比」开关） | `CACBattery`（IOKit `AppleSmartBattery`） |
| 温度 | 温度计（竖管 + 球泡，按温度分档上色）+ 「41.4°」实时温度；**读不到温度时不画**（绝不显示 0.0°） | 同 `CACBattery.temperature`（与原版 DW token 同源） |

两个图标在 `CACIconHub.h` 里作为**程序化定义**挂进定义表（`mode = "battery" / "temp"`，
`asset = NULL`），由 `CACIconIsProcedural()` 识别。这样它们：

- **不受「系统图标总开关」约束**（下详）—— 它们的开关一开就该出现，不依赖那条可能关着的总闸；
- **不被「素材必须存在」那道断言拦下**（宿主机/模拟器校验时跳过）；
- 画好的图按 `pct / charging / 是否显示百分比 / 是否彩色` 做键**缓存**，不每帧重画 Core Graphics。

### 2. 「贴顶」—— 布局加了个垂直锚点

旧 `CACIconBarFrames` **永远把整条垂直居中**。13PM 状态栏约 47~54pt 高、图标 15pt，
居中就落在 16~31pt，看着像「飘在中间」而不是贴在顶部。本轮给布局纯函数加了一个
`vAlign` 参数（默认 **0 = 贴顶**）：

```c
CACIconBarFrames(aspects, zone, barH, gap, ox, oy, bounds, notch, vAlign)
// vAlign: 0 = 顶部（默认）, 1 = 居中, 2 = 底部；oy 在此之上再加偏移
```

面板上「图标整体布局」组新增 **「垂直位置」** 三档（顶部 / 居中 / 底部，`iconAlignV` 0/1/2），
默认选「顶部」，正好满足「定位 / 蓝牙都贴顶展示」。顶部档 `y = 1.0 + oy`，其余护栏
（夹高度、夹 x/y、超宽缩小）一字未动。

### 3. 「总开关默认开」+ 彩色键改名 —— 修掉「开关都开了却没图标」

- **「系统图标总开关」（`isShowSystemicon`）默认值 关 → 开**。旧默认关意味着新装用户
  看到的其实是系统自带那批（还是黑的）→ 以为功能坏了。改默认不影响已显式设过的用户。
- **「彩色图标」键名 `isShowSystemIconColor` → `iconColorful`**（默认彩色）。老键在更早版本
  默认是 NO（「主色调」是可选玩法），**存量 NO 会让彩色图标变成黑白**，和「要求彩色」正好相反；
  新键没有存量值 → 默认就是彩色。

`CACIconFilter.cacCustomIconMap` 里**把 `isShowSystemicon` 那条删了**：旧语义是
「总开 = 按关键字批量藏掉一整批系统原件、我们自己重画」，但按关键字匹配会**连我们根本画不出来的
录屏 / 录音 / 电话转接也一并藏掉**。现在统一走 `drawnIdents`：**画了哪个才藏哪个**，
一条语义只留一个实现（§6.52），不再出现「总开一开，录屏就没了」。

### 4. 隐藏逻辑（需求③）—— 本来就对，本轮未改

「显示 X 图标」关 / 「隐藏 X 图标」开，两条路都喂进同一个隐藏集合
（`CACIconFilter.reloadFromPrefs` ①：hideKey 开 或 showKey 关 → 把 ident 加进 `_prefHideIdents`），
生效集合 = 偏好隐藏 ∪ 本帧绘制。所以：

- 关「显示定位图标」→ 定位从隐藏集合移除原图、我们的彩色定位也不画 → 彻底消失；
- 开「隐藏定位图标」(`HideLocationIcon`) → 同样彻底消失；
- 电池 `HideBatteryIcon` / `isShowSystemBatteryIcon`、温度 `isShowSystemTempIcon` 同理。

这轮只是**新增**了电池 / 温度各自的「显示」开关（`isShowSystemBatteryIcon` /
`isShowSystemTempIcon`，默认开），让它们也能被精确开关控制。

### 5. 验证

- **真行为断言（模拟器 iOS 16.4 运行时）**：定义表 **11 条**（9 系统 + 电池 + 温度）、
  9 个素材文件真的存在、**电池/温度判定为程序化且 asset=NULL**、entry 三态、每种 mode 在用判定、
  电池填充色 / 温度分档色 / 温度文字边界（0℃ / 200℃ 返回 nil），**布局新增 vAlign 三档 +
  刘海/超宽/夹 x/y 全绿** → **132 / 132 通过**。
- **产物复验（解包）**：`make` 0 error / 0 warning；control **9 字段齐全**
  （`Name: 顶栏时间Assit` / `Version: 0.9.18` / `Architecture: iphoneos-arm64`），
  dylib 是 **fat arm64 + arm64e**，图标页 plist **80 项双格式**（`items` + `PreferenceSpecifiers`）
  且新键 `isShowSystemBatteryIcon` / `isShowSystemTempIcon` / `iconAlignV` / `iconColorful` 全部落包，
  bundle 版本 `0.9.18 / 108`。
- deb：`packages/com.dev.callassiststatusbar_0.9.18+debug_iphoneos-arm64.deb`。

---

## 零、v0.9.17 本轮：改名「顶栏时间Assit」+ 系统图标条重构（彩色 / 可摆位 / 进 App 也看得见）

用户三件事：

> 1. 「顶部时间栏Assit」改名为「顶栏时间Assit」。
> 2. 状态栏图标可设置展示区域在左侧 / 中间 / 右侧，隐藏和显示逻辑重新处理。现在「显示图标」
>    有的没有正确显示，比如**闹钟 / 锁屏 / VPN** 顶部要显示出来；这些图标要在**左上角顶部**展示，
>    要求用**彩色图标**。我是 13PM 有刘海，注意处理中间位置，要可调高度和上下左右。
> 3. 有的图标**只有桌面顶部才能看到，打开 App 后就看不到了**，是不是穿透遮挡了？
>    把仿电话助手这个功能完善下能用，排版要合理或者可改动可调式。

本轮新建 `src/CACIconHub.h` 做**单一真源**（图标定义表 + 状态判定 + 布局计算三件事同一个头文件，
dylib 与设置面板共用、可在宿主机 / 模拟器直接断言），第 2、3 条的根因都在这里被清掉。

### 1. 改名：5 处一起改，**包标识不动**

| 位置 | 字段 |
|---|---|
| `control` | `Name: 顶栏时间Assit` |
| `layout/Library/PreferenceLoader/Preferences/com.dev.callassiststatusbar.plist` | 入口 `entry.label`（设置 App 里那一行） |
| `prefs/Resources/Info.plist` | `CFBundleDisplayName`（面板顶栏标题） |
| `prefs/Resources/Root.plist` | `title` |
| `sileo-web/index.html` | 网页版详情页标题 |

任何一处漏掉，都会在「设置列表 / 包管理器 / 面板标题」之间出现两个名字。
`control` 里的 `Package: com.dev.callassiststatusbar` **保持不动** → 可以直接覆盖安装升级，不用先卸载。

### 2. 「有的显示图标不显示」+「只有桌面才看得见」——两个结构性根因

#### 根因 A：素材名拼错 → 图标永远加载不出图

`theme/System/` 里的素材**就是裸名**（`Alarm.png` / `VPN.png` / `RotationLock.png` / `Location.png` …，
一共 23 个，**没有** `Color_` / `Black_` 前缀），而旧的加载器统一按 `Black_<名>.png` / `Color_<名>.png`
去拼 —— 拼不到就返回 nil。于是「闹钟 / 方向锁 / VPN」这些**永远画不出来**，
这就是「有的显示、有的不显示」的由来。

现在 `cacSystemIconImage:` 的查找顺序（最后这档是修 A 的）：

```text
System/Color_<名>.png  →  System/Black_<名>.png  →  System/<裸名>.png
```

（保留前两档是为了兼容用户自己换的第三方素材包。）素材确实缺失时**直接跳过**该图标，
不会画个空白占位，更不会为了凑数画错图。

#### 根因 B：状态来源错了 —— 「系统画了什么我才画什么」

旧实现遍历状态栏视图树，找到「系统当前可见的 item view」，再照抄它的 identifier 决定画哪个图标。

问题是**系统在很多进程 / 时机根本不创建这些视图** —— App 前台时状态栏由 App 自己那套
`_UIStatusBar` 管，视图树形态与桌面完全不同、常常什么都没有 → 我们也就什么都画不出来。

> **所以第 3 条「只有桌面顶部才能看到，打开 App 就没了」不是被遮挡，而是那一帧视图树里
> 根本没有原件可照抄。**

改成**直接读数据模型** `_UIStatusBarData`（状态栏视图的 `data` 属性，KVC 取），视图树只做兜底 ——
「我们画什么」与「系统这一帧画没画」**彻底解耦**，在任何 App / 任何进程里都成立。

每张图标的数据来源与判定方式都写在 `CACIconHub.h` 的那张表里（唯一真源）：

| 图标 | 数据来源（`_UIStatusBarData` 的 entry） | 判定 |
|---|---|---|
| 定位 | `locationEntry` | `enabled`；另算 `backgroundActivityEntry.type ∈ {12,13}`（胶囊态定位） |
| 闹钟 | `alarmEntry` | `enabled` |
| 方向锁 | `rotationLockEntry` | `enabled` |
| VPN | `vpnEntry` | `enabled` |
| 专注 | `quietModeEntry` | `enabled` |
| 蓝牙 | `bluetoothEntry` | `enabled` |
| 耳机 | `bluetoothEntry.batteryEntry` | **有电量子项才算接了耳机**（蓝牙开着 ≠ 有耳机） |
| 音量 | `volumeEntry.rawValue` | `rawValue != 0` |
| 静音 | ——（无对应 entry） | 视图树兜底 |

判定用**三态**而不是布尔（`CACEntryTri`）：

```text
1  = entry.enabled = YES                → 一定在用
0  = entry 在 existingEntryKeys 里但没开 → 权威的「关」，不要画
-1 = 系统压根没提供这个 entry            → 未知，交给视图树兜底
```

`_UIStatusBarData` 有 39 个 entry 属性，全部继承 `_UIStatusBarDataEntry`（基类有 `enabled`，
getter 叫 `isEnabled`）—— 所以一律走 KVC `valueForKey:@"enabled"`，两种命名都能命中，
少一个「换个类就静默失效」的坑。

### 3. 布局：展示区域 / 高度 / 间距 / 缩放 / 上下左右 + 刘海避让

布局是**纯函数**：

```c
CACIconBarFrames(aspects, zone, barH, gap, ox, oy, bounds, notch)
```

面板上每一项都直接对应函数的一个参数：

| 面板项 | 偏好键 | 默认 | 范围 | 作用 |
|---|---|---|---|---|
| 展示区域 | `iconAligneStyle` | `1` = 左侧 | 左 / 中 / 右 | 整条图标条落在哪一段 |
| 图标上下位置 | `iconOriginY` | `0` | -20 ~ 20 | 正值向下 |
| 图标左右位置 | `iconOriginX` | `0` | -40 ~ 200 | 正值向右（选「右侧」时是往左推） |
| 图标高度 | `iconBarHeight` | `15` | 8 ~ 28 | 图标高度，宽度按素材宽高比 |
| 图标间距 | `iconGap` | `4` | 0 ~ 14 | 图标之间 |
| 图标整体缩放 | `iconSize` | `1.0` | 0.2 ~ 3 | 乘在高度上 |
| 中间区域避让刘海 | `iconAvoidNotch` | 开 | — | 只对「中间」生效 |
| 彩色图标 | `isShowSystemIconColor` | 开 | — | 关 = 用素材本身的黑白 |

几条「**无论怎么调都不会看不见**」的护栏（都在纯函数里）：

- 高度先夹到 `6 ~ 40`，再夹到 `≤ 容器高 - 2` —— **绝不高出容器**，否则必然看不见；
- 整条总宽超过可用宽度时**等比缩高度**（宁可小，也不能画到屏幕外）；
- 最后 `x0 / y` 再夹回容器内 —— 用户把 `iconOriginX` 拉到 200 也不会整条飞出屏幕。

**刘海（13 Pro Max）**：`_UIStatusBar.visualProvider` 实现了 `-notchSize`（CGSize）/ `-notchRect` ——
刘海尺寸是**问系统要的，不是猜的**（13PM 上是 `_UIStatusBarVisualProvider_Split1080_Wide`；拿不到时
按 `safeAreaInsets.top ≥ 44` 退 `min(宽 × 0.42, 210) × 32`）。选「中间」时：

```text
① 刘海下沿还有空间（H - 刘海高 ≥ 图标高 + 4）→ 整条下移到刘海下方（真居中且不被挡）
② 状态栏太矮放不下                          → 改用「刘海某一侧的空白区」居中
```

「左侧 / 右侧」是刘海机最稳的选择 —— 用户要的「**左上角顶部**」就是「左侧」+ 负的缩小/上下微调。

### 4. 隐藏 / 显示：语义拆开 + 防重影

三组开关的语义现在是**分开且可叠加**的：

- **「隐藏 X 图标」（`Hide*Icon`，默认关）**：开 = 藏掉系统原件，**且我们也不画** → 这个图标彻底消失。
- **「显示 X 图标」（`isShowSystem*`，默认开）**：关 = 不显示；开 = 在我们的彩色图标条里画出来。
- **「系统图标总开关」（`isShowSystemicon`，默认关）**：整条彩色图标条的**总闸**。
  ⚠️ **要看到彩色图标条，这个必须打开**（原版电话助手也是这个默认值，本轮没改）。
  这句提醒也写进了面板上那一组的分组说明里，避免「开关都开了却没有图标」的困惑。

**防重影**：图标条每帧把「我画了哪几个」（`drawnIdents`）报给隐藏模块，
于是生效的隐藏集合 = `偏好要求隐藏的` ∪ `本帧实际画出来的` —— 只要我们自己画了，系统原件这一帧
就必须让位，绝不会出现「彩色 + 黑白叠两个」。集合发生变化时先整体 `restore` 再按新规则重设，
避免残留半藏状态。

> 这也把 v0.9.16 的教训固化下来了：每个图标的 `hideKey` / `showKey` / 素材 / 颜色 / 数据来源 /
> 关键字现在**全写在同一张表里** —— 旧版这三样散在三个函数里，改一处忘一处就会漂移
> （v0.9.16 的「隐藏定位不生效」就是文案表和逻辑表各写了一份导致的）。

### 5. 验证

- **真行为断言（模拟器 iOS 16.4 运行时）**：把 `CACIconHub.h` 直接编进模拟器主程序跑断言 ——
  定义表 9 条、**9 个素材文件真的存在**、entry 三态、每种 mode 的在用判定（含
  「蓝牙开着但没耳机 ⇒ 耳机图标**不**出现」这条曾经抓出 bug 的用例）、布局
  （左 / 中 / 右、刘海下移、刘海侧让位、上下左右偏移、夹高度、夹 x/y、12 个图标超宽自动缩、空数组）
  → **95 / 95 通过**。
- **dsl-test**：13 套预设全部渲染无失败（图标改动没碰到时间渲染路径）。
- **产物复验（解包）**：`make` 0 error / 0 warning；control **9 字段齐全**
  （`Name: 顶栏时间Assit` / `Version: 0.9.17` / `Architecture: iphoneos-arm64`），
  dylib 是 **fat arm64 + arm64e**，无 `.bak` / `.DS_Store` 垃圾，
  图标页 plist **77 项双格式**（`items` + `PreferenceSpecifiers`）且新键全部落包，
  包内 `theme/System/` 23 个素材齐全（含本次修好的 `Alarm.png` / `VPN.png` / `RotationLock.png`），
  bundle 版本 `0.9.17 / 107`。
- deb：`packages/com.dev.callassiststatusbar_0.9.17+debug_iphoneos-arm64.deb`。

---

## 零、v0.9.16 本轮：时间布局「不再被预设覆盖」+ 定位图标真正能藏

用户反馈两件事：

> 1. 选了「格式十一」之后再调下面的**时间整体行距 / 时间位置上下 / 时间位置左右**不直接生效，
>    不然过一会又成默认的格式十一了。下方改动的也要同步到 DSL 中直接生效。
> 2. 状态栏图标里，点「显示定位 / 隐藏定位图标」不生效，左上角还是有定位图标。
>    其他几个显示/隐藏图标也帮忙检查改一下。

两件都是**真的坏了**，而且根因都能落到一行代码上。

### 1. 「过一会又变回默认的格式十一」——每个进程第一次加载就覆盖一次

**根因（`CACTimeHook.cac_reloadGlobals`）**

```c
if (newIdx != gPrevPreset && (newIdx == 5 || … || newIdx == 12)) CACWritePresetDefaults(newIdx);
```

`gPrevPreset` 初值是 `NSNotFound`，于是**每个进程第一次读偏好都算「刚切换了格式」**，
就会把该格式的推荐布局写回 `timelineSpacing / timeFrameOriginTop / timeFrameOriginLeft /
timeFrameSizeWidth / timeFrameSizeHeight / timeAlignment`。

而注入白名单 `CallAssistStatusBar.plist` 里**包含 `com.apple.Preferences`** ——
设置 App 自己也跑这份代码。所以用户每打开一次设置页（或每次注销 / 每次 SpringBoard 启动），
刚调好的行距 / 上下 / 左右就被「格式十一推荐值」覆盖回去。
表现出来就是：按 `＋` 看着像生效（其实是「被覆盖成默认」之后再加 1），过一会儿又回到默认。

**修法：决策抽成纯函数 + 三条规则**

新增 `src/CACLayoutPresets.h`（dylib 与设置面板**共用同一份**，避免「两份实现改一处漏一处」）：

| 规则 | 行为 |
|---|---|
| ① `realSwitch` 才动布局 | `realSwitch = (gPrevPreset != NSNotFound) && (newIdx != gPrevPreset)`，**首次加载绝不写** |
| ② 该格式有「布局记忆」→ 用记忆 | 记忆键 `timeLayout_<idx>`，用户在设置页按过 `±` 就会写入完整 6 键快照 |
| ③ 否则有推荐布局 → 用推荐值 | 格式六~九 / 十一~十三；格式一~五 / 十 / 无格式**不覆盖** |

决策函数 `CACLayoutPlanForSwitch(idx, memory, realSwitch)` 不做任何 IO，因此**可以在模拟器里直接断言**
（见 §验证）。

设置面板侧（`CACCells.m`）：

- `CACStepperCell` 按 `±` 时，若该键属于布局键 → 把**当前 6 个键的完整快照**写进 `timeLayout_<当前格式>`。
  为什么要整份：只记一个键的话，切到别的格式（会写那套推荐布局）再切回来，其余 5 个键就变成别人的值了。
- `CACCellBase` 注册 Darwin 通知，收到后**只有布局键的 cell** 重读刷新 ——
  切格式后页面上的数字会当场变，不会出现「页面显示 A、实际生效 B」。
- 长按格式弹窗的「恢复预设」除了清 `timeFormatDSL_<idx>`，还会**清掉 `timeLayout_<idx>`
  并把该格式的推荐布局写回去**（否则按了「恢复预设」还是你手调的值）。

### 2. 「定位图标藏不掉」——类名门槛 `StatusBarItem` 把定位视图挡在门外

同样是一行：

```objc
if (![cls containsString:@"StatusBarItem"]) return;      // 旧
if (![cls containsString:@"StatusBar"] && ![cls containsString:@"ItemView"]) return;   // 新
```

iOS 16/17 里这些图标的视图类名是 **`UIStatusBarLocationItemView` / `UIStatusBarBluetoothItemView` /
`UIStatusBarLockItemView`** 这种老式命名 —— `StatusBarLocationItemView` 里**并没有**
`StatusBarItem` 这个子串。于是第一个判断就 `return` 了，`identifier` 根本没被读过，
「定位 / 蓝牙 / 静音 / 锁定…」这些开关**永远不生效**。
（`_UIStatusBarStringView` 也一样 —— 这正是 v0.6.0 那轮「两个时间」的同类坑。）

**只藏视图还不够**：定位指示器是由 item 自己回答「要不要显示」的，系统每次刷新都会重问一遍，
视图藏了会被重建。所以本轮加了 **item 级钩子**（`CACIconFilter.installItemHooks`）：

| 目标类 | 方法 | 依据 |
|---|---|---|
| `_UIStatusBarIndicatorLocationItem` | `-canEnableDisplayItem:fromData:` | **原版电话助手钩的就是这个方法**（`analysis/hooks-final.md` #285：`MSHookMessageEx @0xf9e2c` → 该方法 `@0x17c4a0`） |
| `_UIStatusBarBackgroundActivityItem` | 同上 | 实测 `-_systemImageNameForActivityType:` 在 **type = 12/13** 返回 `location.north.circle.fill`，即后台活动里的定位形态 |

装钩子用 `class_addMethod` 优先（类自己没有实现时只加在子类上），
**绝不用 `method_exchangeImplementations`**：`canEnableDisplayItem:fromData:` 的基类实现在
`_UIStatusBarItem` 上，交换实现等于改写所有 item（时间 / 电量 / 信号…）的判断。

另外把「系统图标开关」组里的**单个**开关（`isShowSystemlocation` / `isShowSystemBluetoothIcon` /
`isShowSystemVPNIcon` / `isShowSystemLockIcon` / `isShowSystemMuteIcon` / `isShowSystemQuietIcon` /
`isShowSystemAlarmIcon` / `isShowSystemHeadphones`）接进隐藏判定：
语义是「显示 XX 图标」，**关掉 = 不显示**（默认全 YES，所以默认行为不变）。
以前这几个键在隐藏逻辑里**一次都没被读过**，关掉它们是完全无效的 —— 这也是用户说「点了不生效」的一部分。

### 3. 图标页文案修正

「隐藏状态栏系统图标」分组下的开关复用了原版 **另一组**的本地化文案
`T("SHOW_LOCATION_ICON") = 「显示定位图标」`，与实际语义（开 = 隐藏）正好相反；
`HideBatteryIcon` 还错标成「系统图标开关」。10 条文案统一改成「隐藏 X 图标」，
`tools/mkplists.py` 同步改（否则重新生成会回退）。

### 4. 验证：这次把「私有类的行为」也搬进模拟器里查证

宿主机的 SDK 头文件里没有任何 `_UIStatusBar*` 私有类，但**模拟器运行时是 iOS 16.4，
真实 UIKit 就在里面**（用户设备是 16.3.1）。于是先写探针枚举事实，再写断言验证行为：

| 探针 / 断言 | 结论 |
|---|---|
| `objc_copyClassList()` 枚举 `*StatusBar*Item*` | `_UIStatusBarIndicatorLocationItem` 的 `canEnableDisplayItem:fromData:` **IMP 与基类 `_UIStatusBarItem` 不同 → 是本类覆盖**（= 原版钩它的原因）；`_UIStatusBarBackgroundActivityItem` 同理 |
| 后台活动类型映射 | `type = 12 / 13` → `location.north.circle.fill`（定位）；1/3/5/8/10 → `video.fill`（录屏）；9/11 → `mic.fill` |
| `hook-test.m`（真跑 `CACIconFilter.m`） | **17 / 17 通过**：默认不压制 → 打开 `HideLocationIcon` 后钩子回答 `NO` → 只关 `isShowSystemlocation` 也 `NO` → 后台活动 type 12/13 跟着藏、type 1 放行 → 不误伤时间 / 蓝牙 item；并断言了旧门槛确实匹配不到 `UIStatusBarLocationItemView` |
| `layout-test.m`（include 同一份 `CACLayoutPresets.h`） | **36 / 36 通过**：14 套推荐表逐值对照旧硬编码表、首次加载计划为空、有记忆用记忆、切走再切回恢复用户值、6 个键名与 dylib 读取端真写盘真读回一致 |
| `tools/dsl-test/run.sh` | DSL 渲染回归 15 张 PNG，无失败（本轮没动渲染，纯回归门禁） |
| `make` ×2 架构 | 0 error / 0 warning（仅 `-undefined dynamic_lookup is deprecated` 这条既有提示） |
| 解包 deb | 9 个 control 字段齐全、版本 0.9.16、无 `.bak`/`.DS_Store` 垃圾、fat arm64+arm64e、新 selector（`installItemHooks` / `shouldSuppressItem:withData:` / `cacPrefsChanged`）与 `timeLayout_%ld`、两个私有类名字面量均已入包 |

### 5. 注意 / 遗留

- **item 级隐藏是「下次系统询问时」生效**：`canEnableDisplayItem:fromData:` 由系统在状态栏数据更新时调用。
  在设置里打开开关后回到桌面即会更新；最坏情况下（长时间无任何状态栏变化）会等到下一次数据刷新。
  视图层那条路（已修好类名门槛）会在 1 秒内补上。
- `timeAlignment` 是普通文本输入框（不是步进 cell），改它不会写「布局记忆」；其余 5 个键都会。
  冷启动/下次读偏好仍按新值生效（轮询已改为每拍重读）。
- 每格式的布局记忆会让「切到该格式就恢复你的值」**优先于**推荐布局；
  想回到出厂布局请用长按格式按钮 →「恢复预设」。

### 6. 维护须知：设置面板 plist 的「真源」不是生成脚本

图标页有两组都能藏同一个图标，语义不同，别混：

| 分组 | 键 | 默认值 | 含义 |
|---|---|---|---|
| 隐藏状态栏系统图标 | `Hide*Icon` | `NO` | **开 = 隐藏** |
| 系统图标开关 | `isShowSystem*` | `YES` | **关 = 隐藏**（原为「主题重绘时是否绘制该图标」，本轮起并入隐藏判定；未设置 = 不隐藏，默认行为不变） |

另外：`tools/mkplists.py` **已经不是** Timers / Battery / Icon 三页的真源了。
它只生成 66 / 17 / 12 项，而 `prefs/Resources/` 里实际是 **68 / 50 / 76** 项
（多出的分组是从原版电话助手 plist 导入的，脚本里没有）。**重跑脚本会静默把这些页面截断**
（plist 仍合法、不报错，只是丢分组）。已加护栏：生成结果比现有文件短 → 不覆盖，
另存到 `tools/_plist_backup/` 并打印「★跳过」。**改这三页请直接改 `prefs/Resources/*.plist`。**
（备份刻意不放 `Resources/`：资源目录里的 `.bak` 会被 Makefile 一起打进 bundle。）

## 零、v0.9.5 本轮：格式九/十/十一 预设 + 原生字体开关 + 电池/图标/下半截按原版补齐

用户本轮要求（按优先级）：
① 新增三个时间格式预设（格式九 / 格式十 / 格式十一），并给出每套的 DSL 与整体布局参数；
② 新增「使用原生字体」开关，格式十/12 **必须关闭原生字体才生效**；
③ 参照原版包，把状态栏电池、状态栏图标、时间/网速「下半截」三块缺的功能完整补全；
④ 记录更新日志并整体编译打包。

### 1. 三个新时间预设（`CACTimeDSL.presetDSLAtIndex`）

| 预设 | 选择器文案 | 整体布局参数（选中自动写入） | 说明 |
|---|---|---|---|
| 格式九 | `格式九` | 行距 -9.5 / 位置 15,2 / 大小 90x45 / 对齐 1 | 周+时辰竖排、大字 HH:mm、分隔线、日期+农历；需关闭原生字体 |
| 格式十 | `格式十` | 不覆盖（沿用当前布局） | 星期胶囊 + 农历/日期彩色胶囊（边框 #28ffff） |
| 格式十一 | `格式十一` | 行距 -9 / 位置 15,-7 / 大小 90x4 / 对齐 1 | 日期时间两行 + 分隔线 + 周/农历；需关闭原生字体 |

- 预设 DSL 逐字照抄用户给的串（`格式=` 的值一个字符不 trim，前导空格是排版内容）。
- 布局默认值写在 `CACTimeHook.cac_reloadGlobals` 里：切到格式十/12 时通过
  `CACWritePresetDefaults` 自动写 `timelineSpacing / timeFrameOriginTop / timeFrameOriginLeft /
  timeFrameSizeWidth / timeFrameSizeHeight / timeAlignment` 到偏好，当场生效。
- `CACOverlayView` 的 `_timeFormat` 兜底上限从 8 放开到 11（0~10 预设，11=无格式）。

### 2. 「使用原生字体」开关（USE_NATIVE_FONTS）

- 键名 `USE_NATIVE_FONTS`，默认**开**（跟随系统字体）。
- 关闭后，格式十/12 里的数字改用 monospacedDigitSystemFontOfSize:weight: 的
  等宽数字体（格式十的 25pt 大字 HH:mm 间距才不会被系统默认字体挤散）。

### 3. 状态栏电池页 1:1 补齐（`CACOverlayView` + plist 31 项缺失键全补）

- 灵动岛电池文本 `isShowBT` + `batteryStatusTextX/Y/Size`；
- 数字电量 `isShowBattteryAlone` + `isShowAloneSize`；
- 灵动岛温度+电流 `isShowBTDLDW` + `batteryDWDLTextPrefix/FrameWidth/FrameHeight/TextX/TextY/TextSize`；
- 电流 `isShowBTDL` / 温度 `isShowBTDW` / 瓦数 `isShowWats`、交换位置 `isShowExChange`；
- 柱状显示 `isShowColumnar` + `columnarTextSize`；电池框加深 `isShowYSBTBorder`；
- 填充色 `isBattteryFilling` + `FillingColor` + `FillingAlpha`；呼吸灯 `isShowBreathe` + `breatheColor` + `breatheSpeed`；
- 充电不激活 `isCDNotLongPower`、不显示低电量颜色 `isShowPowerColor`；
- 低电量自动锁屏 `isLowLockScrren`、始终保持电量低 `isLongPower`、
  低电量模式自动开关 `isChangePower` + `isChangePowerH/L`（仅 SpringBoard，10 秒节流 + 状态去重）。

### 4. 状态栏图标页 1:1 补齐（`CACIconThemeView` 新建 + `CACIconFilter` + plist 56 项全键）

- 新增 `CACIconThemeView`（主题素材重绘引擎）：从 `themePath` 读取
  `Cellular/Black_Cellular_<0..4>.png`、`Cellular2`、`Wifi`、`DataNetWork/<3G|4G|5G|E|EDGE|LTE>.png`、
  `System/<Name>.png`、`Battery/*` 素材，绘制主/副卡信号、WiFi、数据图标、电池图标（框+填充+百分比）、
  系统图标（定位/蓝牙/VPN/方向锁/静音/专注/闹钟/音量/耳机）。
- 每个图标的显示开关、位置、大小、缩放、颜色全部读偏好；数据来源为防御性 KVC
  （`_UIStatusBar.data` 的 cellularEntry / wifiEntry / bluetoothEntry / battery），拿不到走视图树兜底。
- `CACIconFilter` 新增「自定义图标开关 → 藏对应系统原件」映射（isShowSignal/isShowDataNetWork/
  isShowSignalWIFI/isShowBatteryicon/isShowSystemicon），由 CACIconThemeView 重画替换。
- 自定义运营商双卡：`CarrierName2`（卡2自定义文本），一帧内第一个运营商视图用卡1文本、第二个用卡2。
- 系统图标总开关 `isShowSystemicon` + 各图标单独开关、`isShowIconLableBorder` 调试框、
  `iconAligneStyle` 对齐、`iconSize` 缩放、耳机电量 `isShowHeadphonePower` + `iconTextSize`。

### 5. 时间/网速「下半截」（非刘海/灵动岛机型）

原版这一组叫 `STATUS_BAR_SPEED_FOR_NON_BANGS_MODELS`（非刘海/灵动岛机型状态栏网速）：

- `isShowLHTimeText`（时间格式总开）+ `TimeString`（自定时间格式）：下半截渲染自定时间，
  `TimeString` 支持 NSDateFormatter 格式串（如 `HH:mm`）和 DSL（含 `{` 时走 CACTimeDSL）；
- `isShowNetSpeedSta`（状态栏显网速）：把当前网速拼到时间下方第二行；
- 下半截标签贴状态栏底部居中，字号默认 9，颜色跟随全局。

### 6. 其它

- `CACStatusBarTimers.plist` 新增「使用原生字体」开关项（1 项额外键，其余与原版 57 键对齐）；
- 版本号 0.9.4 → 0.9.5；`make && make package` 通过（arm64 / arm64e）。

---

## 零点零、v0.9.2 本轮：修「时间透明了看不到」+ 格式切换即时生效 + 锁屏/通知中心受控

用户反馈：

> 「这个版本时间透明了，看不到。原来在配置界面中点击格式1格式2格式五直接能看到效果。……
> 我需要直接切换格式几就显示格式几的样式直接在顶部展示。……关闭自定义的时候格式一到格式五都生效，
> 打开自定义，自定义优先级。顶部展示的时间全局显示。通知中心只有打开才显示」

### 1. 「时间透明」的真根因：默认前景色被我们自己的「隐藏」动作污染了

`CACTimeHook` 为了藏掉系统原字，会把状态栏时间 label 的富文本前景改成 `clearColor`
（清空文本会让 label 塌成 0×0、画布位置全歪，所以只能「留字设透明」）。

v0.9.1 又把 `lb.textColor` 直接当**默认前景色**传进 DSL：

```objc
// v0.9.1（有 bug）
defaultColor:lb.textColor          // 第 1 秒还正常，第 2 秒开始就是 clearColor
```

于是第 1 次刷新画得出来，`CACMakeLabelInvisible` 一执行，label 的颜色就变透明；
**第 2 次刷新（1 秒后）读到的默认色已经是透明色** → 整段时间被画成透明的。
而预设 `格式一`~`格式四` 都**不写 `文字颜色`** → 走到兜底色 → **整块时间彻底看不见**。

修法（三层兜底，`CACTimeHook.m` + `CACTimeDSL.m`）：

| 层 | 位置 | 做法 |
|---|---|---|
| ① | `CACOriginalTextColor()` | 拿到非透明色就**缓存**到关联对象；读不到就用缓存；再不行用 `labelColor`。**永不返回透明色** |
| ② | `CACMakeLabelInvisible()` | **不再**去写 `lb.textColor = clearColor`（那是污染源）；文本为空时什么都不做 |
| ③ | `attributedFromDSL:` | 最终兜底：`color == nil \|\| CGColorGetAlpha(color.CGColor) <= 0.01` → 退回 `labelColor` |

### 2. 顺手修掉一个会「越跑越哑」的计数器泄漏

`CACMakeLabelInvisible` 里「已经是透明就别再赋值」的提前 `return` **漏掉了 `gApplyDepth--`**：

```objc
gApplyDepth++;
if (透明) return;        // ← 计数不减，只增不减
...  gApplyDepth--;
```

`gApplyDepth` 是防递归闸门，`setText:` 钩子里要求它 `== 0` 才接管。它一涨上去就再也不归零 →
**新出现的状态栏时间标签不再被接管**。现在整块用 `@try/@finally` 保证成对。

### 3. 点「格式一~五」当场生效（原来要注销）

两条一起上：

- **设置侧**：新增 `CACSegmentCell`（`prefs/CACCells.m`），替换 stock 的 `PSSegmentCell`。
  stock 那个写值走 Preferences 内部链路，不一定广播我们的 Darwin 通知；我们的 cell
  直接 `CFPreferencesSetAppValue` + 广播，**点一下 dylib 立刻重画**。
  5 处 `PSSegmentCell` 全部改用它（格式一~五/无格式、网速对齐、网速格式 ×2、横屏样式）。
- **dylib 侧**：`cac_tick` 里每 **2 秒**兜底重读一次偏好 —— 通知没到也能自己发现变化。

优先级：`自定格式开关` 关 → 用 `格式一~五`（选「无格式」= 不接管，显示原生时间）；
开且自定义串非空 → 自定义优先。

### 4. 锁屏 / 通知中心只受控显示 + 还原机制

原版二进制里同时引用了 `SBLockScreenManager` 与 `SBCoverSheetPresentationManager`
（`xref.py` 可见 `sub_22c8f8` 同时引用两者），说明它就是靠这俩判断「现在是不是锁屏/通知中心」。
本轮实现 `CACCoverSheetBlocksTime()`：

```
CACIsCoverSheetView(v)      // 视图树/窗口类名含 CoverSheet / LockScreen / NotificationCenter
CACIsCoverSheetPresented()  // SBCoverSheetPresentationManager isPresented / isCoverSheetPresented
CACIsLockScreenVisible()    // SBLockScreenManager isLockScreenShowing
```

`时间锁屏显示` 关着时**三条命中任一就不接管**，并且新增 `CACRestoreToSystem()`
把原生时间**立刻还回去**（画布 `hidden = YES` + 原字前景恢复缓存的原始色）。

还原现在覆盖四个入口，不再留「不刷新的旧画面」：

| 场景 | 调用点 |
|---|---|
| 选「无格式」/ 自定义串为空 | `CACApplyToView` 开头 `dsl.length == 0` → `CACRestoreToSystem` |
| 锁屏/通知中心且开关关着 | `cac_tick` 每帧判定 + 钩子入口 |
| 时间格式总开关关掉 | `cac_tick` 先 `cac_restoreAll` 再停表 |
| 根页总开关关掉 | `CACController -stop` → `[CACTimeHook restoreAll]` |

### 5. 注入范围没动（这就是「全局显示」的实现）

`CallAssistStatusBar.plist` 的 `Classes = ("UIApplication")` 让 dylib 注入**每个 GUI 进程**，
再加上接管的是**系统自己的** `_UIStatusBarStringView`，所以任意 App / 任意界面
都显示插件时间 —— 不需要额外改注入范围。

---

## 零点零一、v0.9.1：修掉 v0.9.0 引入的**排版回退**（`格式` 的值被误 trim）

用户反馈：

> 「你看看原版是逻辑是什么，你这改的乱七八糟的还不如上一个版本呢。你能像原版一样兼容下么，你看看原版的逻辑是怎么实现的。你改成和他一样的」

于是**又一次回原版二进制**，这次盯的是 `sub_24bb00`（DSL 解析器，VM `0x24bb00`–`0x251140`，
22KB）里的**逐字符解析规则**，对完发现 v0.9.0 干了一件很致命的事：**给 `格式` 的值做了 trim**。

### 1. 铁证：用户真机的格式串里，`格式=` 后面的空格是**排版内容**

原版设置页截图抄下来的那一串（现在也是 `tools/dsl-test/main.m` 的用例①）：

```
{格式=  周,大小=10,文字颜色=ffffff,偏移=-1.5,字距=-9.9,加粗=1,背景颜色=FF3D00,背景透明=1,圆角方向=全部,圆角弧度=2.5,背景右=10,背景上=-3,背景下=16}
{格式=    MM/dd,大小=10,加粗=0.5}
{格式= N1N2,大小=9,加粗=0.8}
{换行=1}
{格式=E1 ,文字颜色=ffffff,大小=10,偏移=1,字距=-9,加粗=1}
{格式=   HH:mm:ss,大小=15.5,加粗=0.5,偏移=-1}
```

`格式=  周` 的 **2 个前导空格**、`格式=    MM/dd` 的 **4 个**、`格式=E1 ` 的 **尾随空格**
—— 它们把第二列往右推、给相邻段留缝。v0.9.0 一律 trim 掉，版式当然全散。

### 2. 原版原样的解析规则（`sub_24bb00`，逐条对地址）

| 步 | 地址 | 做了什么 |
|---|---|---|
| ① | `0x24fb00` | `stringByReplacingOccurrencesOfString:@"\n" withString:@""`（整串先去换行） |
| ② | `0x24fb1c` | `，` → `,`（中文逗号当英文逗号） |
| ③ | `0x24fc94` | `componentsSeparatedByString:@","` |
| ④ | `0x24fd38` | 分片不含 `=` **直接丢掉** → `{周}` 什么也画不出来，必须 `{格式=周}` |
| ⑤ | `0x24fd5c` | `componentsSeparatedByString:@"="`，**只取 index 0 / 1** |
| ⑥ | `0x24fdd8` | **key = 左半「去掉全部空格」** |
| ⑦ | `0x24fe40` | `dict[key] = value` —— **value 原样存，一个字符都不动** |

⇒ 我们的实现改成：

```objc
if (![raw containsString:@"="]) continue;                 // ④
NSArray *kv = [raw componentsSeparatedByString:@"="];      // ⑤
if (kv.count <= 1) continue;
NSString *key = CACStripSpaces(kv[0]);   // ⑥ 只对 key 去空格
NSString *val = kv[1];                   // ⑦ 值原样
```

### 3. 顺带一起改正的 4 条（都来自反汇编，v0.9.0 抄错了）

| # | v0.9.0 | 原版（地址） |
|---|---|---|
| ① | `systemFontOfSize:weight:` | **`monospacedDigitSystemFontOfSize:weight:`**（`0x250e34`/`0x250eb8` 的 `bl 0x30d3e0`，解码 `__objc_stubs` 桩得出；等宽数字） |
| ② | 没写 `大小` 就用 `baseSize` 兜底 | **`大小` 缺失/≤0 时根本不设 `NSFontAttributeName`**（`0x250e10 fcmp s0,#0` 分支） |
| ③ | `{换行=1}` 要「上一行有字」才加换行 | **`boolValue` 判真就无条件追加 `"\n"`**（`0x252d88`），且该换行**计入本段 range**（`0x252dd4 subs x21,newLen,x27`），随本段一起 `setAttributes:` |
| ④ | 收尾删掉多余换行 | **不删**（`0x252e90` 直接收尾） |

另外 `文字颜色` 缺失时的兜底色：原版会落到一个默认色（`0x251110 ldr x26,[x19,#152]`），
我们把 `CACTimeHook` 的 `defaultColor:` 改传**系统状态栏标签自己的 `textColor`**，语义最接近。

### 4. 验证（模拟器真跑，非推演）

`bash tools/dsl-test/run.sh /tmp/cac-dsl-test-v091` 全用例通过，关键几条：

- **用例①（用户真机串）** 展开后空格可视化 =
  `··周····09/14·八月初四⏎一····14:16:59` —— 所有前导/尾随空格**一个不少**；
  背景块 2 个（`《  》` 宽 10.0 与 `《周》` 宽 10.3，同 x 重叠，即那 2 个空格与「周」各一个 run），
  与 `背景右=10 / 背景下=16 / 背景上=-3 / 圆角 2.5` 自洽。
- **新增用例⑧**：`{格式=A,大小=12,换行=1}{换行=1}{格式=B,大小=12}` → `A⏎⏎B`（**两个**换行）✓
- **新增用例⑨**：`{格式=  周}{格式=    MM/dd}{格式=E1 }` → `··周····09/14一·` ✓
- 回归：`背景透明=1` → 1 块；`=0` → 0 块；官方参考格式（无背景）→ 0 块。

### 5. 本轮**没有**改的东西（明确记下来）

- 逐段背景模型（背景挂在**这一段自己的** CTRun 上）—— **正确，保留**；
- `背景透明`/`边框透明` = 不透明度 alpha、默认 1.0 —— **正确，保留**；
- `加粗` 直接作字重、未写默认 0.5 —— **正确，保留**。

---

## 零点零五、v0.9.0：按原版反汇编 **1:1 复刻背景绘制**（背景是逐段的，不是「胶囊起点」）

用户拿原版截图与自己的输出对比后明确要求：

> 「你这和原版的还是不一样呀……**所以你按照原版的代码1:1复刻呀。你有点跑偏了。请严格执行源代码的逻辑**」

于是**回原版二进制反汇编**（`/tmp/CA_arm64.dylib`，arm64 未重定位 VM 地址），
把「背景到底怎么画」这条彻底坐实。**结论：v0.8.0 那套「胶囊起点」模型是错的**（下面 §1~§2 就是错在哪、对的是什么）。

### 1. 三条硬事实（全部带地址，可复核）

**① 原版自绘 label 类 = 一份私有 TTTAttributedLabel 分支**

类名 `CjeMyhOHOqeiaMSe`，**父类 `UILabel`**，方法名与 TTTAttributedLabel 一一对应：

| 原版方法 | 地址 | 说明 |
|---|---|---|
| `-drawBackground:inRect:context:` | `0xa8dcc` | 画背景/描边（本轮逐句复刻的对象） |
| `-drawStrike:inRect:context:` | — | 删除线 |
| `-drawTextInRect:` | — | 画字 |
| `-drawFramesetter:attributedString:textRange:inRect:context:` | — | CoreText 排版主循环 |

也就是说：原版**不是**「自己发明一套胶囊状态机」，而是把 TTT 的 `drawBackground` 整段搬了过来。

**② 属性名表（`0x250d20 .. 0x250d80` 一次性取出 7 个）**

```
TTTBackgroundFillColor      TTTBackgroundFillPadding     TTTBackgroundStrokeColor
TTTBackgroundLineWidth      TTTBackgroundCornerRadius    TTTBackgroundUIRectCorner  ← 作者新增
TTTStrikeOutAttribute
```

原版 `strings` 全库搜不到 `TTTAttributedLabel` 类名 → 只借用了属性名，绘制自己实现。
**这 7 个串是「挂在一段文字自己的 attributed range 上」的属性** —— 所以背景是**逐段**的，不跨段。

**③ `背景透明` 的真身（`0x251140` 开头，逐句）**

```asm
fmov   s8, #1.00000000          ; ← 先把 alpha 默认成 1.0（= 完全不透明 / 实心）
[背景透明 floatValue]  →  s8     ; ← 用户写了才覆盖
```

⇒ **`背景透明` 就是 alpha（不透明度），默认 `1.0`**。
`背景透明=1` = **实心**；`背景透明=0` = 整块消失。
v0.8.0 把它写成 `alpha = 1 - 值`，所以用户设 `背景透明=1` 时背景**整个不见了** —— 本轮已改正。

### 2. 真实的绘制几何（原版 TTT 逐 run 公式，逐句复刻进 `CACTimeCanvas.m`）

原版对**每一个 run** 各算一次矩形（`linkBackgroundEdgeInset` 默认 `UIEdgeInsetsZero`）：

```
runBounds.size.width  = CTRunGetTypographicBounds(…) + fillPadding.left + fillPadding.right
runBounds.size.height = runAscent + runDescent + fillPadding.top + fillPadding.bottom
x = lineOrigin.x + CTLineGetOffsetForStringIndex(line, run.range.location) - fillPadding.left
y = lineOrigin.y - runDescent - fillPadding.bottom

r = CGRectInset(UIEdgeInsetsInsetRect(runBounds, linkBackgroundEdgeInset), lineWidth, lineWidth)
```

画法：`UIBezierPath bezierPathWithRoundedRect:byRoundingCorners:cornerRadii:`（圆角方向）→
先 `fill`（`FillColor`）→ 有线宽再 `stroke`（`StrokeColor`）→ 最后把字画在底色**之上**。
排版走 **CoreText**（`CTFramesetter` → `CTLine` → `CTRun`），不是 `NSLayoutManager`。

**⇒ 所以 DSL 里的正确语义是**：

- `{格式=周,背景颜色=#FF3D00,背景右=10,…}` → 红底**只包住「周」这个字**，再向右外扩 10pt；
- `格式` 留空的段**什么都不产出**（不画字、不画底），**没有「起点标记」这种语义**；
- 想让底色包住更多内容 → 把那些内容写进**同一个 `{}`**。

| DSL 键 | 对应属性 | 语义 |
|---|---|---|
| `背景颜色` / `背景颜色二` | `TTTBackgroundFillColor` | 底色 |
| `背景左/上/右/下` | `TTTBackgroundFillPadding`（UIEdgeInsets） | **外扩量：正=向外扩，负=向内收** |
| `圆角弧度` | `TTTBackgroundCornerRadius` | 圆角半径 |
| `圆角方向` | `TTTBackgroundUIRectCorner` | 哪些角要圆（全部 / 左上 右上 左下 右下 / 上 下 左 右 / 无） |
| `边框颜色` / `边框粗细`（原版也叫 `边框大小`） | `TTTBackgroundStrokeColor` / `LineWidth` | 描边 |
| `背景透明` / `边框透明` | — | **alpha，0~1，1 = 实心（默认）**（不是「透明度」，不要取反） |

### 3. 顺带坐实的另外两个默认值

| 键 | 事实（反汇编） | v0.8.0 的错误 |
|---|---|---|
| `加粗` | **直接当字重**喂 `[UIFont systemFontOfSize:size weight:w]`；**没写时用 `0.5`**（`0x250e30` `fmov d1,#0.5`） | 多余地又乘了 `0.42`，导致整体偏细 |
| 格式串空白 | **只去两端**，内部空格是内容（官方参考格式 `{格式=MM/dd N1N2,…}` 中间那个空格有用） | 全局 trim，吃掉了段内空格 |

### 4. `字距=-9.9` 为什么看起来「偏右偏下」——**这是原版行为，不是 bug**

用 CoreText 在模拟器做了实证（`/tmp/cttest2`）：对单字「周」设 `字距=-9.9` 时，

```
run0  文本="周"  CTRunGetTypographicBounds 宽 = 0.32pt   字形落 x = 0.00
run1  文本="09/14"（无字距）  宽 = 29.65pt               字形起点 x = 0.32
```

即负字距把 run 宽度**压塌到接近 0**、字形仍画在 run 起点，后一段紧接 `x=0.32` 开始（视觉上重叠）。
原版正是靠「负 `字距` 挤压 + `背景右` 把底色推到相邻内容下方」来做视觉错位的。

> 所以别去「修正」它 —— 那是**忠实复刻**的一部分。本轮 DSL 测试里「周」的背景块实测
> `宽 10.3 = 0.32（塌陷后 CTRun 宽）+ 背景右 10`，与公式完全自洽。

### 5. 沿用并保留的既有修正（与背景模型无关，仍然有效）

- **`距离NLJR天` 不再变成 `距离八月初四 LJR 天`**：token 严格从长到短替换
  （`N ⊂ NLJR/N1/N2/N4`，`E ⊂ E1/EEEE`，`G ⊂ GLJR`）。
  顺序：`yyyy / N1N2 / EEEE / NLJR / GLJR` → `SC1` → `HH hh mm ss MM dd N4 N1 N2 E1 SC DW DL` → `N E` → `h a`（整词）。
  `NLJR` 展开成原版格式 **`春节:145`**，配合 `距离NLJR天` 读作「距离春节:145天」。
- **`{换行=1}` 换行正常、没有伪影「—」**：伪影来自旧版把 label `bounds` 硬改成内容尺寸后被缩放裁掉半行字形。
- **切界面不再「放大一下」**：`bounds/center/transform` 只作用在**我们自己的画布**上，
  并叠加 `[UIView performWithoutAnimation:]` + `CATransaction setDisableActions:YES` + 动画时长 0。
- **画布挂在系统 label 上做子视图**，位置/旋转/缩放天然跟着系统走。
  注意：**不要为了隐藏系统那行字而清空 label 文本** —— label 尺寸由文本算出，清空会塌成 0×0，
  挂在它上面（居中于 `label.bounds`）的画布会整个跑偏。正确做法：**保留原文、只把前景色设成 `clearColor`**，
  再记一份「可信尺寸」兜底。

### 6. 原版格式文档照抄进来

「时间格式说明」弹窗的正文直接照抄原版 `zh_CN` 的
`CallAssistStatusBarTimers.strings` → `TIME_FORMAT_DESCRIPTION_TEXT`，逐字一致，含官方参考格式：

```
{格式=MM/dd N1N2,大小=9,换行=1}{换行=1}
{格式=HH:mm ,大小=22,加粗=0.5,字距=-0.8}
{格式=E,大小=9,加粗=1,换行=1,偏移=9}
{格式=a,大小=9,加粗=1,偏移=13}
```

（`HH:mm ` 后面那个空格是**内容**，别 trim 掉。`timeFormatParma` 默认 = `{格式=HH:mm,大小=16,加粗=1}`；
`timeAlignment` 提示 = `0居左,1居中,2居右`。）

### 7. `tools/dsl-test` —— DSL 的真行为测试（本轮继续扛主力）

```bash
bash tools/dsl-test/run.sh /tmp/cac-dsl-test
```

用**真实的 `CACTimeDSL.m` / `CACTimeCanvas.m`** 编一个 iOS 模拟器（x86_64）可执行文件，
跑 7 个用例，打印【元素解析 / 展开文本 / **每个带背景 run 的矩形（用与画布完全相同的 TTT 公式现算）** / 自然尺寸】，
并把结果渲染成 PNG。（`CACBattery.m` 走 IOKit、模拟器不可用 → 用 `CACBatteryStub.m` 顶替。）

本轮用它验证出来的结论：

| 用例 | 结果 |
|---|---|
| 用户真机格式串 | `[0] 格式=周 底色=#FF3D00 外扩 L0 T-3 R10 B16 alpha=1.00 圆角=2.5/全部`；背景块 `覆盖=《周》 宽 10.3 高 24.9`（= 塌陷后的 0.32 + 背景右 10，与公式自洽）|
| 格式五（官方参考格式） | **背景块 0 个** ✓（参考格式本就没有背景）|
| `背景透明=1` | 1 块（实心）✓ |
| `背景透明=0` | 0 块（消失）✓ |
| 边框半透明 | `边框透明=0.6` → 描边 alpha 0.60；线宽 1.5pt 同时进 `CGRectInset` 与 `p.lineWidth` |
| 圆角方向=左上+左下 | 只圆左侧两角 |
| token 全量 | `NLJR` → `春节:145`、`GLJR` → `情人节:153`，无 `LJR` 残留 |

另外做了一次 **CoreText 实证**（`/tmp/cttest2`，模拟器）确认负 `字距` 的 run 宽度塌陷行为（见 §4）。

---

## 零点一、v0.7.0：换成「接管系统时间标签」架构

用户真机（iPhone 13 Pro Max / 灵动岛）又反馈三条：

1. 设好的格式串**不支持彩色显示**（配的是彩色格子，出来的是一片单色）；
2. **锁屏自己把时间显示出来了**（「时间锁屏显示」开关并没有打开）；
3. 顶部时间**要在手机任意界面都用插件的**，不要原来的系统时间。

三条指向同一个结论：**v0.6.0 那套「另开 overlay 窗口画时间 + 去隐藏系统时间」的架构是错的。**
原版不是这么干的。

### 1. 反编译确认：原版是「接管」，不是「叠加」

从原版 `CallAssist.dylib` 的 hook 表里可以直接看到它对时间视图做了什么：

| 目标类 | 被 hook 的选择器 |
|---|---|
| `_UIStatusBarStringView` | `initWithFrame:` `didMoveToWindow` `setText:` `applyStyleAttributes:` `setCenter:`，并**新增** `DateNetText` / `setDateNetText:` 一对存取器 |
| `SBStatusBarStateAggregator` | `_updateTimeItems` `_updateLockItem` `updataMyTime` |

也就是说：原版给 `_UIStatusBarStringView`（系统状态栏上那个 UILabel）加了一个自己的文本字段
`DateNetText`，然后在 `setText:` 里**把系统要显示的文本换成自己的**。
它**不画新东西**——系统在哪里画时间，它就在哪里生效。

这解释了原版为什么能「任意界面都有」：每个 App 进程都会画自己的状态栏，
dylib 注入进去后，那个 App 的时间标签自然就被换掉了。

### 2. 新模块 `CACTimeHook`

- `hook _UIStatusBarStringView -setText:`（以及 `-setAttributedText:` 兜底），
  命中「时间视图」时不把系统文本传下去，直接改写成 `CACTimeDSL` 富文本；
- 时间视图判定 = 三条并集：① 自身或 4 层父视图类名含 `TimeItem`/`DateItem`；
  ② `item.identifier` 含 `time`/`date`；③ 类名含 `StatusBarStringView` 且文本是纯时钟串；
- 1 秒定时器重画（秒级刷新 + 对抗系统覆盖）；
- **锁屏按 `isLockScreenShowTime` 放行**——关掉时锁屏就是系统原生时间，开关终于有意义了；
- 位置/缩放**只用 `transform`**，绝不改 frame/center，不触发重排；
- 用 `class_addMethod` + `method_setImplementation` 做 swizzle（不依赖 substrate，
  也绝不会误伤 `UILabel` 父类——`setText:` 是全 App 共用的）。

### 3. 叠加层从此只管网速

`CACOverlayView` 的时间绘制被关掉（`BOOL t = NO;`），`CACController` 不再调用
「隐藏原机时间」。这样：
- **结构上不可能出现两个时间**（我们直接把系统的那个换掉了）；
- 设置 App 里也一定有（那个进程的状态栏照样被接管）；
- 锁屏不会再有浮在上面的插件时间（overlay 本来就比锁屏高一层，这是上一版锁屏乱显示的元凶）。

### 4. 彩色显示修好了：两个原因

- **键名不认**：原版文档写的是 `文字颜色`，但流传的格式串普遍写 `颜色`。
  旧解析器两个都不认 → 所有段都掉到默认色 → 一片单色。
  现在 `颜色` / `文字颜色` / `背景颜色` / `背景颜色二` / `文字颜色二` 全部认。
- **空段被当文本画**：`{格式=;;,大小=8,颜色=#008b00}` 这种段，
  原版渲染成**一个按 `大小` 定宽的彩色方块**（就是图里那些彩色格子）。
  旧版把 `;;` 原样当文本画出来了 —— 用户在屏幕上看到的就是两个乱码点。
  现在 `格式` 为空或只由分号组成 → 判定为色块，用
  `EM SPACE + NSBackgroundColorAttributeName` 渲染，能自然参与行内排版。
- 另外去掉了「白字一律替换成全局色」那段逻辑——它会把用户显式写的
  `颜色=#ffffff` 干掉，彩色格子（白字 + 彩底）永远出不来。
- **格式五 = 默认预设**，现在直接就是彩色格子版（白字 + 绿/紫/红/橙底，两行三格）。

### 5. 注入范围：补上「任意界面」

原版只白名单 8 个 Bundle，本工程在原版 8 个的基础上补 `Classes = ("UIApplication")`
（每个 GUI App 都含 UIApplication）+ 原版的 3 个 `Executables`，
这样第三方 App 里时间也会被替换。

> 开关：设置 → 「时间格式总开」必须打开（原版默认是关的）。这一项是唯一的开关，
> 关掉就等于完全没装（系统时间原样）。「隐藏原机时间」那一项在 v0.8.0 里已删除
> —— 新架构下不需要它，页面条目数因此回到与原版完全一致的 **66 项**。

---

## 零点五、v0.6.0：上一轮修的两件事

用户反馈三件事：① 顶部**系统自带的时间还在**（插件时间与它叠在一起）；② 点进设置后**顶上完全没有时间**；
③ 要求「时间和网速」子模块**照原版 1:1** 重做。三件事都有确定结论。

### 1. 「两个时间」的真正根因：时间视图的类名根本不叫 StatusBarItem

旧版 `CACIconFilter` 要求候选视图的**类名含 `StatusBarItem`** 才会去比对 `identifier`。
但 iOS 16/17 上原生状态栏时间其实是 **`_UIStatusBarStringView`**（UILabel 子类）——
类名里没有 `StatusBarItem`，所以**「隐藏原机时间」从上线起就一次都没生效过**。

反编译原版 `CallAssist.dylib` 也印证了这一点，它的做法是：

| 原版 hook | 作用 |
|---|---|
| `_UIStatusBarTimeItem._create_shortTimeView` | 拿到系统**自己那一个**时间视图 |
| `_UIStatusBarStringView.setText:` | 把系统要塞进去的时间文本接管掉 |
| `SBStatusBarStateAggregator._updateTimeItems` | 状态栏数据源（让原生时间变空） |
| `_UIStatusBar.zs_statusBarTimerWasVisible` | 记住原生时间原本的可见状态 |

所以原版**永远只有一个时间视图**，不存在「两个时间」。本工程不 hook（见 §零.4），
改成在**同一个视图上**做三件事，效果等价：`hidden=YES` + `alpha=0` + **清空 text**，
并且**每帧强制复写**（系统每次刷新时间都会把 hidden 改回来，「变了才写」的优化会漏掉）。

识别规则升级为三条并联：

1. 类名含 `TimeItemView` / `DateItemView`；
2. `item.identifier`（KVC）含 `time` / `date`；
3. **类名含 `StatusBarStringView` 且文本是纯时钟串**（`9:41` / `09:41` / `9:41:07` / `9:41 AM`，
   含 U+202F 窄空格与中文「上午/下午」）。

### 2. 「设置里没有时间」的根因：藏了原机时间，但自己的时间没画出来

旧版把 `timeVisible`（= 配置上要显示时间）直接当「允许隐藏原机时间」传给 filter。
设置 App 这种进程里叠加层**没挂上**时，原机时间照样被藏掉，插件时间又没画 →
顶上彻底空白。现在加了一条硬约束：

```objc
BOOL overlayOnScreen = (_overlay.superview != nil && _overlay.window != nil && !_overlay.hidden);
BOOL hideNativeTime  = overlayOnScreen && _overlay.timeVisible;
```

同时挂载逻辑改成「**枚举全部候选状态栏 + 校验真的上屏**」：
`UIWindowScene.statusBarManager.statusBar` 优先，其次是各窗口树里搜 `_UIStatusBar`，
逐个试挂，谁能让 `_overlay.window != nil` 就用谁（已挂窗口的候选排前面）。
旧版只查一次并缓存，`statusBar` 为 nil 时就再也不重试了 —— 这是设置页空白的直接原因。

### 3. 「时间和网速」页 1:1（当时 67 项 = 原版 66 项 + 1 个逃生开关；v0.8.0 已回到 66）

把原版 `CallAssistStatusBarTimers.plist` 逐项还原：**键名 / 文案（取原版 `zh_CN.lproj`）/ 默认值 /
取值 / cell 类型**全部一致，包括之前因为「没实现」而砍掉的组：

| 分组 | 项数 | 说明 |
|---|---|---|
| 刘海/灵动岛机型专用（总开关） | 20 | 时间总开关 / 英文 / `格式一~无格式`(默认格式五) / 自定格式开关 / 时间独立模块 / 模块跟随灵动 / 锁屏显示 / 调试边框 / 缩放滑块 / 行距 / 上下 / 左右 / 宽 / 高 / 对齐 / 深色格式串框 / 3 个按钮 |
| 状态栏显网速 | 18 | 显网速 / 锁屏隐藏 / 调试边框 / 无网速隐藏 / 上传 / 交换位置 / 双行 / 行距 / 对齐 / 粗体 / 粗细 / 单位(`0.0K`\|`0.0K/s`) / 前缀 / 字号 / 宽 / 高 / 上下 / 左右 |
| 自定义运营商 + 数据标识 | 4 | 卡1/卡2 运营商文本、4G 标识改写 |
| 非刘海/灵动岛机型 | 4 | 保留原版结构（刘海机无效） |
| 悬浮窗网速设置 | 16 | 真悬浮窗：宽/高/圆角/字号/颜色/边框色/单位/上传/双行/背景透明/横屏隐藏/横屏对齐/位置锁定/恢复默认位置 |
| （本工程新增） | 1 | **隐藏原机时间** —— 原版不需要（它直接接管了那个视图），我们需要一个逃生开关 |

4 个按钮全部实现：`拾取参考颜色`（`UIColorPickerViewController`，低版本降级为手输 `#RRGGBB`，
写入格式串的 `颜色=` 参数）、`在线格式样式`（原版联网拉取，本工程内置 7 个样式离线可选）、
`时间格式说明`（正文照抄原版 `TIME_FORMAT_DESCRIPTION_TEXT`）、`恢复默认位置`（清 `WinSpeedOrigin`）。

### 4. 时间格式 DSL：这次是真的照原版实现

原版 DSL 的完整语法来自它自己的「时间格式说明」正文（`TIME_FORMAT_DESCRIPTION_TEXT`），
本版照它重写为 `src/CACTimeDSL.{h,m}`，不再是旧版那套「猜的」实现：

* 元素：`{格式=,大小=,加粗=,文字颜色/颜色=,文字颜色二/颜色二=,背景颜色=,背景颜色二=,换行=,偏移=,字距=}`
* 独立换行：`{换行=1}`
* **空段 = 色块**：`{格式=;,大小=8,颜色=#008b00}` 画一个 8pt 宽的绿色方块（`;` 是作者的占位写法）
* token：`HH h mm ss MM dd E E1 EEEE N N1 N2 N4 SC SC1 a NLJR GLJR DW DL`（语义按原版正文）
* `加粗` 是 **-1~1 的连续字重**（映射到 `UIFontWeight`），不是布尔
* `偏移` = 基线偏移（正数向上），`字距` = 字距，均随整体缩放同步
* 空行自动合并，结尾换行自动去掉

> 旧版把 `E1` 当成节气、`N4` 当年份、`SC` 当生肖，都是错的；本版按原版正文改正
> （`E1`=周几的几、`N4`=农历年/生肖、`SC`=时辰）。

### 5. 关于「不 hook」的取舍（v0.8.0 已修正）

v0.6.0 及以前本工程**一个 hook 都没有**（`Tweak.x` 里只有 `%ctor`），原因是历史上 hook
`layoutSubviews` 导致过「装完就死机」。但**这条戒律被过度执行了**：

「不要 hook 布局方法」≠「不要 hook 任何东西」。原版全程都靠 hook，只是它 hook 的是
**`setText:` 这种「设置内容」的入口**，而不是 `layoutSubviews` 这种「布局」入口。
v0.6.0 为了绕开 hook，只能另开 overlay 去「猜」系统在哪画时间，于是有了「两个时间」
「设置里没时间」「别的 App 里没有」这一串问题。

v0.8.0 起：**只 hook `_UIStatusBarStringView` 的 `setText:` / `setAttributedText:`**，
依然一个布局方法都不 hook。折中点是安全的，诊断落盘也保留着：

打开「显示调试边框」后，每 15 秒会把状态栏视图树写到
`/var/mobile/Library/Preferences/com.dev.callassiststatusbar.tree-<进程名>.txt`，
里面逐行标注类名 / frame / 文本 / 是否被识别为时间。**如果这台机器上时间还是没藏掉，
把这个文件发我，我按真实类名精确修。**

---

## 一、v0.5.0 相对 v0.4.0 改了什么

v0.4.0 有两个真机可见的缺陷，v0.5.0 修掉：

### 1. 状态栏出现「两个时间」→ 新增隐藏原机时间

之前 `CACIconFilter` 只会隐藏图标，从来没碰过系统自带的 `time` item，所以叠加层的时间和原机时间**同时存在**。

现在 `CACIconFilter` 增加 `HideSystemTime`（面板：「时间格式和网速 → 隐藏原机时间」，默认开）：

```objc
// 双路匹配，防止不同系统版本拿不到 item.identifier
BOOL byClass = [cls containsString:@"TimeItemView"] || [cls containsString:@"DateItemView"];
BOOL isTime  = byClass || [lower containsString:@"time"] || [lower containsString:@"date"];
view.hidden = YES;  view.alpha = 0.0;     // hidden 不绘制，alpha 兜住系统改回来
```

三个关键约束：

- **只在「这一帧插件确实画了时间」时才藏原机时间**。`CACOverlayView` 每帧把 `timeVisible` 曝出来，`CACController` 透传给 filter。否则锁屏（默认不显示插件时间）会连时间都没有。
- **只恢复「确实是我们藏的」视图**：判断前先看 `_hiddenViews` 里有没有它，避免把系统自己隐藏的时间误放出来。
- **总开关联动**：`ShowTime` 关闭时不藏原机时间。

### 2. 子页文字重影 → 隐藏 PSTableCell 自带的 label

`CACCellBase` 继承 `PSTableCell`，而 `PSTableCell` 会把 specifier 的 `label` 塞进它自带的 `textLabel`；我们又在 `contentView` 里画了一个标题 → **两个标题叠在一起**（截图里每个开关行都有一层压在系统标题上的重影，行高越大越明显）。

修法（`CACCells.m`）：

```objc
- (void)cacHideBuiltinLabels {
    self.textLabel.text = nil;         self.textLabel.hidden = YES;
    self.detailTextLabel.text = nil;   self.detailTextLabel.hidden = YES;
}
- (void)layoutSubviews { [super layoutSubviews]; [self cacHideBuiltinLabels]; }
// refreshCellContentsWithSpecifier: 里也要再调一次（框架会重新填值）
```

> 教训：覆写 `cellClass` 只是「替换掉 cell 类」，**不会**阻止父类 `PSTableCell` 继续填自己的 label；自定义渲染必须显式把父类 label 清掉。

### 3. 其它

- 注入范围补上 `com.apple.Preferences`（设置 App）与 `com.apple.BusinessChatViewService`，与原版 `CallAssist.plist` 的 Bundles 名单一致 —— 这样在设置里也能看到「原机时间被隐藏、只显示插件时间」。
- 时间位置默认值从 `左右 35 / 上下 -8` 改为 `0 / 0`：原机时间被隐藏后，默认就落在原生时间的位置上（盒子宽 100 居中 → 文字中心约 x=50）。
- 副标题宽度估算收紧（`screenW - 140`），行高宁可算高一点，避免长副标题被裁。

---

## 二、v0.4.0 相对 v0.3.0 改了什么

v0.3.0 的面板只是「能看能点」，但长得完全不像原版：开关没有副标题、没有滑块、没有 ± 步进器、没有格式串编辑框。v0.4.0 把设置面板按原版**一比一重做**。

### 1. 原版的面板是怎么渲染的

解包原版 `CallAssistSetting.bundle` 后确认：它每一页 plist 用的是

```
cell      = PSSwitchCell / PSSliderCell / PSEditTextCell / PSSegmentCell / PSLinkCell / PSGroupCell
cellClass = ZSPSSwitchCell / ZSSliderCell / ZSEditTextCell / ZSCallAssistCell   ← 自定义渲染类
label / subtitle / key / default / min / max / stepValue / validTitles / height
```

也就是说：**框架 cell 类型决定行为，`cellClass` 覆写外观**。它的 bundle 二进制里真的有 `ZSPSSwitchCell`、`ZSSliderCell`、`ZSEditTextCell`、`ZSCallAssistCell` 这四个类的符号。

本工程照这个机制实现了同名同形的四个类（为避免与原版同时安装时 `NSClassFromString` 撞名，改用 `CAC` 前缀，但 `CACCellClassIs()` 里保留了 `ZS*` 别名兼容）：

| 本工程类 | 对应原版 | 外观 |
|---|---|---|
| `CACSwitchCell` | `ZSPSSwitchCell` | 17pt 标题 + 12pt 灰色多行副标题 + 右侧开关 |
| `CACSliderCell` | `ZSSliderCell` | 标题 − ──滑块── ＋ 数值（如 `时间整体缩放 − ─●── ＋ 1.00`） |
| `CACStepperCell` | `ZSEditTextCell` | 标题/副标题 + 右侧「数值 − ＋」步进（如 `时间位置左右 35 − ＋`） |
| `CACEditorCell` | `ZSCallAssistCell` | 180pt 高深色圆角多行编辑框，等宽字体，键盘带「完成」 |

这 4 个类**不依赖 Preferences 的任何私有存取器**：值直接从 specifier 的 `key` / `defaults` / `default` 三个属性走 `CFPreferences` 读写，避开运行时方法签名不符导致崩溃的风险。

### 2. 行高

`PSListController` 会读 specifier 的 `height` 属性当行高。带副标题的开关/步进行高是算出来的（`CACCellHeightForSpecifier`），在控制器加载完 plist 后**逐条写回**。

⚠️ 只给这 4 个自定义 cell 写 `height`。如果给 `PSGroupCell` 也写了 `height=44`，多行 `footerText` / 多行组标题会被裁掉。

### 3. 文案

`tools/mkplists.py` 直接从原版 `CallAssistSetting.bundle/zh_CN.lproj/*.strings` 里取文案，保证与原版**一字不差**（原版这些文件是旧式 OpenStep 格式，不是 XML plist，脚本里自带解析器）。

### 4. 右上角「注销」

`CACBaseListController` 在 `viewDidLoad` / `viewWillAppear` 里装 `rightBarButtonItem`，点击弹确认框后 `posix_spawn` 依次尝试：

```
/var/jb/usr/bin/killall -9 SpringBoard     ← rootless（Dopamine）
/usr/bin/killall -9 SpringBoard            ← 传统越狱
/var/jb/usr/bin/sbreload  /  /usr/bin/sbreload
```

### 5. dylib 跟上了新控件

面板上新增的控件全部真实生效：

| 控件 | 键 | 实现 |
|---|---|---|
| 时间整体缩放（滑块） | `TimeScale` | 全局字号倍率 0.2~1.5 |
| 时间整体行距 | `TimeLineSpacing` | `NSMutableParagraphStyle.lineSpacing` |
| 时间整体宽度 / 高度 | `TimeWidth` / `TimeHeight` | 时间模块盒子尺寸 |
| 时间对齐方式 | `TimeAlignment` | 0 左 / 1 中 / 2 右，盒内对齐 |
| 格式一~五 / 无格式 | `TimeFormatPreset` | 内置 DSL；选「无格式」或开自定开关时用 `TimeFormat` |
| 自定格式开关 | `TimeFormatCustom` | 决定用内置还是自定义格式串 |
| 时间英文语言 | `TimeEnglish` | 周几 / 时段中英替换 |
| 模块跟随灵动 | `FollowDynamicIsland` | 在状态栏里探测居中宽视图作为灵动岛，时间贴岛左侧 |
| 时间锁屏显示 / 网速锁屏隐藏 | `TimeLockScreen` / `SpeedLockHide` | 按窗口类名含 `LockScreen` / `CoverSheet` 判定 |
| 网速上下 / 左右 / 宽 / 高 | `SpeedOffsetY` / `SpeedOffsetX` / `SpeedWidth` / `SpeedHeight` | 网速盒子 |
| 交换显示位置 | `SpeedSwapUpDown` | 上传/下载前后互换 |
| 电池文字左右 / 上下 | `BatteryOffsetX` / `BatteryOffsetY` | 电池标签偏移 |

---

## 三、目录结构

```
callassist-statusbar-v2/
├── Makefile                                       # tweak 工程
├── control                                        # 0.9.0 / iphoneos-arm64
├── CallAssistStatusBar.plist                      # dylib 注入 filter（Bundles 白名单 + Classes=UIApplication）
├── src/
│   ├── Tweak.x                                    # 只装 hook，无 %hook
│   ├── CACTimeHook.{h,m}                          # ★ 接管 _UIStatusBarStringView -setText:（任意界面生效）
│   ├── CACTimeCanvas.{h,m}                        # ★ 画「逐段背景/描边 + 文字」的画布（CoreText 逐 CTRun，复刻原版 TTT drawBackground）
│   ├── CACTimeDSL.{h,m}                           # ★ 时间格式 DSL 引擎（解析 / token 展开 / 背景属性挂段自己）
│   ├── CACController.{h,m}                        # 定时器驱动的挂载/摘除
│   ├── CACOverlayView.{h,m}                       # 叠加层（v0.7 起只管网速/电池）
│   ├── CACFloatSpeed.{h,m}                        # 悬浮窗网速
│   ├── CACPrefs.{h,m}                             # 偏好读取（域 com.dev.callassiststatusbar）
│   ├── CACNetSpeed.{h,m}                          # getifaddrs 差分算网速
│   ├── CACBattery.{h,m}                           # IOKit AppleSmartBattery
│   ├── CACIconFilter.{h,m}                        # 隐藏状态栏图标（时间不在这里藏了）
│   ├── CALunar.{h,m}                              # 农历 / 节气 / 节日倒计时
│   └── CAStatusBarParser.{h,m}                    # CAColorFromHex + 旧的 DSL 模型（保留）
├── tools/
│   ├── mkplists.py                                # 按原版格式批量生成 5 个页面 plist
│   ├── mkdual.py / pack.sh                        # staging + 双格式镜像 + xz 打包
│   └── dsl-test/                                  # ★ DSL 真行为测试（模拟器跑真实源码 + 出 PNG）
│       ├── run.sh                                 #   bash tools/dsl-test/run.sh /tmp/cac-dsl-test
│       ├── main.m                                 #   7 个用例：解析/展开/逐 run 背景矩形（TTT 公式现算）/渲染图
│       └── CACBatteryStub.m                       #   IOKit 在模拟器上不可用 → 用替身
├── preview/                                       # dsl-test 渲染出来的效果图（本轮验证产物）
├── prefs/                                         # PreferenceBundle（设置界面）
│   ├── Makefile                                   # BUNDLE_NAME = CACPrefs
│   ├── CACPrefsShim.h                             # PSListController / PSSpecifier / PSTableCell 手写声明
│   ├── CACCells.{h,m}                             # 4 个自定义 cell（开关/滑块/步进/编辑框）
│   ├── CACControllers.m                           # 基类 + 5 个页面控制器 + 注销按钮
│   └── Resources/
│       ├── Info.plist                             # NSPrincipalClass = CACRootListController
│       ├── Root.plist                             # 状态栏和图标
│       ├── CACStatusBarTimers.plist
│       ├── CACStatusBarBattery.plist
│       ├── CACStatusBarIcon.plist
│       └── CACStatusBarCommon.plist
├── layout/Library/PreferenceLoader/Preferences/
│   └── com.dev.callassiststatusbar.plist          # 设置入口（bundle + detail 指自定义控制器）
└── tools/
    ├── mkplists.py                                # 按原版格式生成 5 个页面 plist（文案取原版 strings）
    ├── mkdual.py                                  # plist 双格式镜像（items + PreferenceSpecifiers）
    └── pack.sh                                    # staging（var/jb）+ dm.pl xz 打包
```

---

## 四、构建

```bash
export THEOS=/Users/mac/theos

# ① tweak dylib
cd callassist-statusbar-v2 && make clean && make

# ② 设置 bundle
cd prefs && make clean && make

# ③ （可选）改面板内容时重新生成 plist
/Users/mac/.workbuddy/binaries/python/versions/3.13.12/bin/python3 tools/mkplists.py

# ④ staging + 双格式镜像 + xz 打包
bash tools/pack.sh
# 产物：packages/com.dev.callassiststatusbar_0.9.0+debug_iphoneos-arm64.deb
```

`pack.sh` 的三个要点：

1. **rootless 路径必须自己写全** —— `dm.pl` 不做 `./Library` → `/var/jb/Library` 重映射，staging 直接摆成 `var/jb/Library/...`。
2. 打包前跑 `mkdual.py`，给每个 plist 补 `PreferenceSpecifiers` 镜像。主格式仍是原版的 `items`；镜像只是「万一这台机器上 `items` 没被解析」的降级保险（降级版没有副标题/滑块/步进器，但条目齐全，不会空白）。
3. `dm.pl -Zxz` 转 xz，规避 Sileo 报 `could not be read` / `Bad Deb`。

---

## 五、安装与验证

1. Sileo 里**先彻底卸载旧版**（选「连同配置一起删」）。旧版残留会影响偏好值。
2. 安装本版 deb → **Respring**。
3. 设置 → 「状态栏和图标」→ 点进去应看到 **启用 + 四个子页入口**，右上角有「注销」。
4. 点进「时间和网速」→ 应看到与原版同样的排版：开关带多行灰色副标题、`格式一~无格式` 分段条、`时间整体缩放 − ─●── ＋ 1.00` 滑块、`时间位置左右 0 − ＋` 步进器、底部深色格式串编辑框。
5. 打开「时间格式总开」+「启用」→ 点右上角「注销」→ 桌面状态栏出现时间。
6. 桌面状态栏应当**只剩插件的时间**（没有系统时间了）；进「设置」App 里也应当照样显示插件时间。
7. 想确认是否挂上：打开**显示调试边框**，状态栏会出现红框；同时会往
   `/var/mobile/Library/Preferences/com.dev.callassiststatusbar.tree-SpringBoard.txt`
   写状态栏视图树（每 15 秒一次），排查用。

### 排查用

- 看不到文字但看得到红框 → 画布已挂到状态栏时间标签上，是内容为空（检查「时间格式总开」/ 格式串是否有可展开 token）。
- 连红框也没有 → 画布没挂上：看 `CACController` 对状态栏时间视图的定位，以及注入 filter 是否覆盖当前进程。
- 开关/滑块变成系统默认样式（没副标题） → `cellClass` 没被框架采纳，检查 bundle 里 `CACSwitchCell` 等类是否导出（`otool -oV CACPrefs | grep CAC`）。
- 某个图标开关无效 → 该机型的状态栏 item 标识可能不同，改 `CACIconFilter.m` 的 `cacIconMap`。

> 注入范围：`Bundles` 白名单 = 桌面 / 设置 / 电话 / 信息 / 照片 / 通讯录 / 通话中 / BusinessChat，与原版 `CallAssist.plist` 的 Bundles 名单一致；另含 `Classes=UIApplication`（覆盖其余 GUI App）与 `Executables` = imagent / WeChat / CallHistorySyncHelper（无 GUI 的进程只能按可执行名匹配）。

---

## 六、时间格式 DSL（照原版「时间格式说明」实现）

```text
{格式=MM/dd N1N2,大小=9,加粗=1,换行=1}{换行=1}{格式=HH:mm ,大小=22,加粗=0.5,字距=-0.8}
```

| token | 含义 | token | 含义 |
|---|---|---|---|
| `HH` / `h` | 24 / 12 小时 | `N` | 农历月日（冬月初八） |
| `mm` / `ss` | 分 / 秒 | `N1` / `N2` | 农历月 / 农历日 |
| `MM` / `dd` / `yyyy` | 月 / 日 / 年 | `N4` | 农历年（生肖） |
| `E` / `E1` / `EEEE` | 周几(周一) / 周几的几(一) / 星期几(星期一) | `SC` / `SC1` | 时辰 / 时辰首字 |
| `a` | 时间状语（凌晨·拂晓·黎明·黄昏…） | `DW` / `DL` | 电池温度 / 电流 |
| `NLJR` | 农历节日倒计时 → `春节:145` | `GLJR` | 公历节日倒计时 → `情人节:153` |

> `NLJR` / `GLJR` 展开成「**节日名:剩余天数**」，所以 `距离NLJR天` 会读作「距离春节:145天」。
> 也可以写 `{…,NLJR=中秋}` 指定节日。

**元素参数**

| 参数 | 说明 |
|---|---|
| `格式` | 内容串（含 token） |
| `大小` | 字号 |
| `加粗` | **-1 ~ 1 的连续字重**，直接传给 `[UIFont systemFontOfSize:weight:]`（不是布尔）；**没写时用 `0.5`** |
| `颜色` / `文字颜色` | 文字颜色，如 `#ffff00`（两个键名都认） |
| `颜色二` / `文字颜色二` | 自适应颜色 |
| `偏移` | 基线偏移，**正数向上**，负数向下 |
| `字距` | 字距（`NSKern`），正负可调 |
| `换行` | `1` = 本元素之后换行 |
| `{换行=1}` | 独立的换行元素 |
| `背景颜色` / `背景颜色二` | **本段文字自己的**底色（逐段，不会跨到别的段） |
| `背景左` `背景上` `背景右` `背景下` | 底色相对本段文字**向外扩**的距离（负=向内收） |
| `圆角方向` | `全部` / `左上` `右上` `左下` `右下` / `上` `下` `左` `右` / `无` |
| `圆角弧度` | 圆角半径 |
| `边框颜色` / `边框粗细`（也认 `边框大小`） | 本段描边 |
| `背景透明` / `边框透明` | **alpha（不透明度），0~1，`1` = 实心（默认）、`0` = 消失**；**不是「透明度」，不要取反** |

### ★ 背景怎么用：底色**挂在它所在的那一段自己身上**（逐段，不跨段）

**不要**写「空段当起点、后面跟内容」那套 —— 那是 v0.8.0 的错误理解，已废弃。
正确姿势是**把内容直接写在带背景的那一段里**：

```text
{格式=周,大小=10,加粗=1,颜色=#FFFFFF,背景颜色=#FF3D00,圆角方向=全部,圆角弧度=2.5,背景右=10,背景下=16}
{格式=MM/dd N1N2,大小=9}
{换行=1}
{格式=E1,大小=10,加粗=1,颜色=#FFFFFF,字距=-9}
{格式=HH:mm:ss,大小=15.5}
```

- 红底**只包住「周」这个字**，再向右外扩 10pt、向下外扩 16pt；
- `格式` 留空的段**什么都不产出**（不画字、不画底）；
- 一行里要多个彩色标签，就给每个标签**各自的那一段**写上自己的背景色。

> 单看效果图可能觉得红块「位置诡异」：那是 `字距=-9` 把「周」这个 run 压塌到约 0.32pt 宽、
> 字形仍画在 run 起点，再被 `背景右=10` 往右推的结果 —— **原版就是这么做的**（见 §零 第 4 条）。
> 渲染结果见 `preview/` 下 dsl-test 出的图。

---

## 七、已知取舍

- **「时间和网速」页已经 1:1**（66 项，与原版条目数一致；键名/文案/默认值/cell 类型逐项对齐）。
  电池页 / 图标页仍是「保留原版排版与文案、条目只覆盖已实现能力」，没照搬原版的
  主题、信号/数据/WiFi 自定义图标等模块。
- **默认值有两处按可用性放宽**（其余全部与原版一致）：
  `timeFrameOriginLeft/Top` 用 `0/0`（原版 `35/-8`，但我们把原生时间藏了，
  默认落在原生时间位置上更自然）；`timeFrameScaling` 面板范围 `0.2~1.0`（原版 `0~1`，
  取 0 会让文字彻底消失）。
- **`HideSystemTime` 仍是「代码里读、面板上不出现」的隐藏键**（默认 `YES`）。
  原版没有这个键（它直接接管了原生时间视图）。v0.8.0 起面板条目已删除以保持 66 项 1:1，
  但代码仍认它，用作兜底：万一某台机器上把原生时间视图的文本设透明的做法失效，
  用户可以手工写 `HideSystemTime=0` 让它退回「两个时间」而不是「没有时间」。
- **自定义运营商 / 数据标识是 best-effort**：只在状态栏里找到 identifier 含
  `service/carrier/operator/sim`（或文本为 `4G/5G/LTE`）的字符串视图时才改写，
  找不到就什么也不做（默认留空时完全不动作）。
- **悬浮窗网速**用自己的 `UIWindow`（`windowLevel = 状态栏 + 1`），空白处 `hitTest` 返回 nil，
  不挡触摸；只有那个小标签可拖。位置以归一化比例存 `WinSpeedOrigin`，换机型/旋转都不会跑丢。
- **`DebugBorder` 在「时间和网速」和「状态栏通用」两页都出现**，指向同一个键，两处联动是预期行为。
- **「时间独立模块」(`TimeFrameSet`) 目前不改变渲染细节**（本工程的叠加层本来就是独立模块），
  保留该行只为与原版面板对齐；「非刘海/灵动岛机型」那 4 项对刘海机无效，同样只为对齐。

---

## 八、v0.9.273 – v0.9.287：详情页卡片分组 / 悬浮底栏 / 拨号背景与可读性

### 8.1 通话详情（`CACRecPlayback.m` → `RBDGApply`）

- **按天分组卡片**：每天第一行的日期 label 提成组标题（16.5pt semibold 日期 + 12pt 灰「今天 星期六」），
  其余行日期 `hidden`；卡片 `secondarySystemGroupedBackgroundColor`，圆角 12，行距 12。
- **行内三行竖排**（`RBLayoutItemLeftColumn`）：时间 17pt / 方向色块 11pt / 时长 11pt 灰，
  时间 `(0,0,60,21)`、色块 `(0,21.5,自适应宽≥31,15)`、时长 `(0,38,60,13)`。
  方向：去电绿、来电蓝、**未接来电红「未接来电」**、**已取消灰「已取消」**（`RBTypeTagLabel` 自绘，原生 statusLabel 已隐藏）。
- **增高死循环**：原生行高实测 **28.67**，要撑到 **52pt / 行距 56pt**；`heightAnchor` required +
  `beginUpdates/endUpdates`，**同一目标高度只请求一次**（否则 layout↔endUpdates 自激，主线程被 watchdog 挂起 → 整页点不动）。
- **微信音频来电无时长**：原生 `0:00` 占位被「非空即跳过」放过 → `RBTextLooksLikeDuration` 判占用，
  再用录音文件时长兜底（`RBAudioDurationAtPath`）。

### 8.2 悬浮底栏 / 通讯录 / 录音入口（`CACSuspendBar.m`）

- hook `UITabBarController`：原生 tabBar 透明退场，自绘 300×52 圆角毛玻璃胶囊（`UIStackView` + 4 个 `UIButton`，
  tag=1000+i），**不改 `viewControllers`**、仍走 `selectedIndex`；只有「拨号键盘 + 开背景 + 亮度<0.55」切深色玻璃。

### 8.3 拨号背景（`CACDialerBG.m`）

- 背景插 `index 0`，素材目录 `/var/jb/usr/share/callassist/DialerBG/`（`bg.<ext>`，支持 mp4/mov/m4v/jpg/png/heic/webp）。
- **背景看不见**：VC 里有一层 >55% 面积的不透明容器盖住 → `DBGClearBackdrops` 临时清透明、退出按原色还原（实测命中 1 层）。
- 视频 `AVQueuePlayer` + `AVPlayerLooper`，强制静音；进后台暂停。

### 8.4 可读性：号码白字 + 键帽彩色 + 删除键放大（本轮重点）

**真机探针结论（务必记住，别再猜）**

1. 拨号页类链：`MPKeypadViewController` → `PHHandsetDialerView` → `TPDialerNumberPad` + `PHHandsetDialerLCDView`。
2. **号码**在 `PHHandsetDialerLCDView._numberTextField`（`PHLCDViewTextField`，TextKit2 canvas 子视图）。
   **每次输入原生都会重刷 attributedText 颜色** ⇒ 只在 attach 时改一次会「打回黑色」。
   现在 `viewDidLayoutSubviews` 每帧补一次（颜色已对就 return，只碰一个 textField）。
3. **数字键里没有 UILabel**：`PHHandsetDialerNumberPadButton : TPNumberPadDynamicButton : TPNumberPadButton`，
   ivar 有 `_glyphLayer` / `_highlightedGlyphLayer`，**数字+字母是 225×225 RGBA 图**（`alphaInfo=1`）。
   ⇒ 改 `textColor` 永远无效；正确做法是**给字形图染色**：
   目标色铺满 + `kCGBlendModeDestinationIn` 用原图当遮罩（`DBGTintedGlyph`），
   抗锯齿/字体/字距全部保持原生。原图与原透明度、阴影值都备份，关背景时写回。
4. **联系人建议条必须保持原生**（用户明确要求）。v0.9.286 是「整页递归改白 + 全页毛玻璃换 dark」，
   把「头像 + 阿里巴巴 + 号码 + 8 个」整条染色了。现在**只处理 LCD 区域 + 数字键 + 删除键**，
   建议条 / 其它区域一律不碰。
5. **删除键**：`PHHandsetDialerDeleteButton`（UIButton），里面装 ✕ 的方块只有 **11.7pt**，
   用户嫌小 ⇒ 对该方块 `transform` 放大 **1.6 倍**（不改 frame，原生排版不打架），备份 transform 供还原。

**设置项**：拨号背景页新增「键帽文字颜色」（`dialerBGKeyColor`，默认 `#7FE3FF` 冰川蓝）——
预设 7 色（冰川蓝 / 暖金 / 薄荷绿 / 樱粉 / 薰衣草 / 珊瑚橙 / 纯白）+ `UIColorPickerViewController` 自定义 +
恢复默认；行右侧有 26pt 圆形色块实时反映当前色。关闭「启用拨号背景」→ 字形图 / 颜色 / 阴影 / 删除键变换全部还原。

**验证**：设备端日志 `cac-dialerbg.log` 的 `可读性：… 键帽=12 删除键=1 号码=有 键色=#……`；
字形染色有 `字形染色 … size={225,225}`；自动输入 456 后 `tc=1 0.99 / at.color=1 0.99` ⇒ 号码确实是白字。

---

## 九、v0.9.288 – v0.9.292：视频循环保活 / 微信通话与电话按「人」合并

### 9.1 视频背景「播一遍就停」

真机巡检日志（`cac-dialerbg.log`）：

```
应用背景 bg.mp4 ... 视频=1
视频状态 t=0.6s rate=1.00
视频状态 t=2.5s rate=0.00     ← 进拨号页约 2~3 秒后被系统 pause
视频巡检 t=9s  rate=0.00 3.5/16.2s
```

两处根因、两处修法：

1. **AVQueuePlayer 不能预装 item**。原写法 `queuePlayerWithItems:@[item]` 再交给
   `AVPlayerLooper`，looper 会自己往队列里插副本，实测循环不生效（16.2s 素材播完就停）。
   改成 `[[AVQueuePlayer alloc] init]`（空队列）→ `AVPlayerLooper` → `play`。
2. **系统/原生会在进入拨号页 2~3 秒后 pause 播放器**，且不会再恢复。
   新增 1s 自检定时器（`watchdogTick`）：只要 `self.window != nil` 且 App 在前台、
   `status == ReadyToPlay`、`rate == 0`，就重新 `play`；停在片尾则先 seek 0。
   ★ **自检不能用 `_wantsPlay` 当门槛** —— 被系统 pause 时它仍是 YES，但若被我们自己的
   `viewDidDisappear` 置成 NO，就永远不恢复了。现在只看「是否在屏 + 是否前台」。
   同时监听 `AVPlayerItemDidPlayToEndTimeNotification`（兜底从头播）与
   `AVAudioSessionInterruptionNotification`（打断结束恢复）。

验证（0.9.292）：3s / 9s / 18s / 30s 四次巡检 `rate` 全为 **1.00**，
播放时间 3.8 → 10.1 → **2.1（已回到开头）** → 14.1，说明既没停也真的在循环。

> 调试入口：`touch /var/jb/usr/share/callassist/.openkeypad` 后启动电话 App，
> 会自动切到拨号页并打印 3s/9s/18s/30s 的播放状态；正常使用时不触发，用完删掉即可。

### 9.2 微信音频来电与同一个人的电话各占一行（重启后依旧）

真机数据：微信通话在 CallHistory 里是

```
ZADDRESS = zhaojuan772886768      ← 业务 ID，不是号码
ZSERVICE_PROVIDER = 532LCLCWL8.com.tencent.xin
ZNAME = 媳妇
```

所以「按号码归组」永远分不到一起，列表里就是「媳妇 / 微信音频」+「媳妇 / 电话」两行。

**不能用名字直接匹配**：同一个号码 `18233581661` 同时存在于「媳妇 / Amazing / 娟 赵」
三张卡片里，系统给 CHRecentCall 的 `name` 是「亲爱」，和微信行的「媳妇」对不上。

正确做法（0.9.290 起）：**按通讯录身份求交集**

1. 启动时后台枚举一次通讯录（实测 1943 张卡 → 号码 1174 / 姓名 998，< 200ms），
   建两张表：`号码后 9 位 → identifier 集合`、`姓名 → identifier 集合`。
2. 每个 CHRecentCall 算出自己的 `cids`：电话行用 handle 号码查表；
   VoIP 行再用显示名补一份。
3. 归组时，**VoIP 行只要和某个组的 `cids` 相交就并进去**；
   ★ **两个方向都要判**（`voip || g.voip`）—— 列表按时间倒序，微信行常常排在前面，
   只判「当前行是 VoIP」的话，先建好的组永远等不到合并。
4. 索引没就绪时退回「同名 + 其中一条是 VoIP」，就绪后自动重算一次并刷新列表。

结果（真机日志）：`[亲爱 n=3 voip=1 -:772886768,-:18233581661]`，33~34 行归为 16~17 行。

### 9.3 合并后记录与录音不能丢

`CACMRDBRecords` 已改成**按整组 handle 查库**（`CACMRAddressMatches`：纯号码走归一化比较，
VoIP 业务 ID 只做精确比较，避免 `zhaojuan772886768` 里那串数字误配到别的号码）。
所以合并行的详情会同时列出微信通话与所有电话通话，录音按时间窗匹配照常挂上 ——
只有录音文件被删掉时才会没有播放条。合并始终是**展示层**行为，不写 CallHistoryDB、不删任何记录。

### 9.4 三个独立开关 + 录音统一命名（0.9.293）

「通话录音设置」里「隐藏个人收藏」下面现在有三个彼此独立的开关：

| key | 标签 | 默认 | 作用 |
| --- | --- | --- | --- |
| `recentsMerge` | 合并最近通话记录 | 开 | 原「合并微信通话」改名挪位；关掉立即恢复系统原生列表 |
| `recHideContacts` | 隐藏通讯录 | 关 | 只摘电话 App 的通讯录 tab，不影响合并 |
| `recHideRecordings` | 隐藏录音文件 | 关 | 只摘集成录音管理 tab，录音功能照常 |

实现要点：`CRTApplyHideTab(tbc, contacts, hide)` 用关联对象记住被摘掉的 VC 和原索引，
恢复时插回原位并钳制 `selectedIndex`，避免 iOS 16 五 tab 场景出现空白页。
plist 的 `items` 与 `PreferenceSpecifiers` 两份都要写，且控制器要同时实现无参/带参 action。

录音落盘与「最近通话分享 / 录音文件分享」统一命名：

```
【主号|副号|微信音频】-【来电|去电】-【名称或号码】_yyyyMMdd-HHmmss.m4a
主号-来电-张三_20261130-161746.m4a
副号-去电-10086_20261130-161746.m4a
微信音频-来电-媳妇_20261130-161746.m4a
```

★ 末尾 `_yyyyMMdd-HHmmss`（15 位）不能动：`RBStampDate / RBStampTextOfPath /
CACRenameOne` 都靠「最后一个下划线后 15 位」关联播放条。字段间用 `-`，
名字里的 `-` 与非法字符在 `CACRNSafeToken` 里换成 `_`。
daemon 通过 CallHistoryDB 的 `ZLOCALPARTICIPANTUUID` 判主副号，
学习结果落 `/var/jb/usr/share/callassist/simmap.plist`（客服号校准：10086 主、10010/10000 副）；
拿不到 UUID 的标「微信音频」。分享文件名直接复用录音文件名，旧文件用
`CACRNStampFromName` 重组时间戳，兼容历史记录。

验证：0.9.293 正式包已装机（`dpkg -s` 版本 0.9.293），重启
MobilePhone / Preferences / SpringBoard / CACRecDaemon 后无新增崩溃；
真机设置 plist 的两份结构均含三个 key；命名函数单测输出符合上述格式。

真机开关实测（临时改偏好，验完已还原）：`recHideContacts` + `recHideRecordings`
同时打开时，`cac-rectab.log` 依次打出
`隐藏「通讯录」tab（原第 1 个，剩 3）`、`隐藏「录音文件」tab（原第 2 个，剩 2）`，
tab 数 4 → 2，两个开关互不干扰；`recentsMerge=NO` 时 `cac-merge.log` 的
`INSTALLED ... enabled=0`，恢复后 `enabled=1`。电话 App 日志路径：
`/var/mobile/Containers/Data/Application/<UUID>/tmp/cac-rectab.log` 与 `cac-merge.log`。

### 9.5 0.9.294：录音丢失修复 + 悬浮底栏职责拆分

**录音丢失根因**：0.9.293 重编 `daemon/main.m` 时只做了 `codesign -s -`，
没带 entitlements。旧版 daemon 有 191 项权限（`platform-application`、
`no-sandbox`、`CallHistory` 存储、`com.apple.security.device.audio-input`、
`com.apple.coreaudio.CanTapTelephony` 等），新版一个都没有。真机日志表现：

```
[file] 容器可读 count=0 err=The file “Application” couldn’t be opened ...
[sess] setActive=0 err=Session activation failed
[spk] AudioQueueNewInput rc=-66676
[mic] AudioQueueNewInput rc=-66676
[sess] 两路都建不起来，放弃
```

所以去电结束后根本没有 m4a 落盘，详情页与录音文件页自然都看不到。
修复：从 0.9.292 的 daemon 导出权限到 `daemon/CACRecDaemon.entitlements`，
重签后的二进制放回 `layout/usr/local/bin/CACRecDaemon`。实测重启后
`容器可读 count=237 err=无`，模拟 start 得到 `setActive=1 err=nil`、
spk/mic 两路 `就绪`，权限问题消除。
★ 以后任何重新编译 daemon 的步骤都必须带 `--entitlements daemon/CACRecDaemon.entitlements`，
否则录音会静默失效。

**职责拆分**（用户 2026-11-30 要求）：
- 悬浮底栏设置页新增 `suspendMergeRecents`（合并最近通话记录，默认开）。
  `CACMREnabled()` 在 `suspendBar=YES` 时读这个键，`suspendBar=NO` 时读
  `recentsMerge`；两边互不影响，切总开关会触发重新归纳/还原。
- 悬浮底栏自己的 `suspendTab*` 开关只决定胶囊里显示哪些图标，不动原生 tab。
- 通话录音设置里的 `recHideFavorites / recentsMerge / recHideContacts /
  recHideRecordings` 只在**悬浮底栏关闭**时控制原生底栏；悬浮底栏开启时
  `CRTPatchTabBar` 一律把原生 tab 还原，避免摘 tab 导致索引错位、
  胶囊面板和录音入口对不上。
- `CRTParseName` 兼容新命名 `主号-来电-张三` / `副号-去电-10086` /
  `微信音频-来电-媳妇`，否则标题整串显示、方向一律算来电。

0.9.294 真机验证（22:12）：悬浮底栏开 + 四个隐藏开关全开时，
`cac-rectab.log` 没有摘 tab 记录、tab 数保持 5，胶囊 4 项；
`suspendMergeRecents=NO` 时 `cac-merge.log` 为 `enabled=0`。
恢复原偏好后合并 `enabled=1`、tab 数 4、胶囊撤掉，设置与测试前一致。
正式包 `0.9.294` 已装机，daemon 启动 `容器可读 count=237 err=无`。

### 9.6 0.9.295：两套独立的菜单拖动排序

**需求**：悬浮底栏设置里加拖动排序调整胶囊菜单位置；关闭底栏后，通话录音设置里也加拖动排序调整原生底部标签。两套互不干扰，各自管各自；悬浮栏开时用悬浮栏那套排序。

**实现**：
- 两个独立偏好键：`suspendTabOrder`（悬浮栏胶囊）、`recTabOrder`（原生底栏）。
  值都是 id 数组（`recents/contacts/keypad/recordings`），默认 `最近通话→通讯录→拨号键盘→录音文件`。
- 新增共用排序页 `prefs/CACOrderEditor.{h,m}`（`CACOrderEditorController`）：
  InsetGrouped 表格 + editing 模式，系统原生拖动把手，拖完即写偏好 → `CACDumpPrefsMirror()`
  导出镜像 → post `com.dev.callassiststatusbar/prefs`；dylib 收到即重排，无需重启。
  两个设置页分别 push 它、传不同 `prefKey`，互不干扰：
  - 悬浮底栏页 → `suspendSortOrder` → `suspendTabOrder`
  - 通话录音页 → `recTabSortOrder` → `recTabOrder`
- `CACSuspendBar.m`：`SBDesiredKinds()` 读 `suspendTabOrder` 归一化成 kind 顺序，
  `rebuild` 按该顺序生成按钮（按钮 tag 仍是真实 vc 下标，点击跳转不变）；
  `SBApply` 的 want 比较也带顺序，只换顺序不换项数时照样重建。
- `CACRecordingsTab.m`：`CRTApplyTabOrder()` 只在 `suspendBar=NO` 时按 `recTabOrder`
  重排 `tbc.viewControllers`，保持选中的是同一个 VC；幂等（顺序相同就不 set，避免定时器闪烁）。
  调用点放在隐藏 tab 逻辑**之后**，隐藏/恢复插入后当轮就修正顺序。重排放在
  `CRTApplyHideTab` 之后、`NSArray *vcs = tbc.viewControllers` 之前。
- ★ `CACPrefs` 新增 `arrayForKey:def:`（镜像优先、回落 CFPreferences）。
- ★ `CACCells.m` 新增全局 `CACDumpPrefsMirror()` 包装，供排序页写值后导出镜像。

验证（待装机）：悬浮栏开时拖 `suspendTabOrder` 胶囊重排、原生 tab 不变；
悬浮栏关时拖 `recTabOrder` 原生 tab 重排、胶囊不影响；两套偏好互不相干。

**0.9.295 真机验证（23:31）**：
- 悬浮栏开 + `suspendTabOrder=[recordings,keypad,contacts,recents]`：
  胶囊日志 `胶囊按钮顺序：录音文件 → 拨号键盘 → 通讯录 → 最近通话`，正确。
- 悬浮栏关 + `recTabOrder=[keypad,recents,recordings,contacts]`：
  原生 tab 重排日志 `按 recTabOrder 重排原生 tab：选中 1→0（3 项）`，
  实得 `#0 拨号键盘 / #1 最近通话 / #2 录音文件`（通讯录被隐藏开关摘掉），正确。
- 互斥：悬浮栏开时改 `recTabOrder` 不触发原生重排；两套键在镜像里各自独立存储。
- 恢复基线偏好后胶囊回默认顺序，无崩溃。

**★ 打包坑（0.9.295 踩到）**：主 `Makefile` 里也有一份 `CACPrefs_FILES`，
**优先于** `prefs/Makefile`。只改子 Makefile 加新 .m 不会编进 bundle →
运行时 `NSClassFromString(@"CACOrderEditorController")` 拿到 nil、点按钮崩。
新增设置页源文件必须同时改主 Makefile 的 `CACPrefs_FILES`。
核验方法：`nm -a CACPrefs.bundle/CACPrefs | grep <类名>`，必须是 `S`/`T`（已定义），
出现 `U`（未定义）就是没编进去。

### 9.7 0.9.296：录音命名四段化 + 目录只留 m4a

**需求（2026-12-01）**：最近通话分享、录音文件分享、设置里的录音列表、Filza 目录
统一成 `【主号/副号/微信音频】-【来电/去电】-【联系人】-【电话】_时间戳`；
联系人取通讯录名字（微信通话取微信昵称），之前只有名字没有号码；
并且录音目录不允许再出现 `.caf`。

**统一规则**（`src/CACRecordName.h` 新增 `CACRNBaseNameFull` / `CACRNParse`）：
```
主号-去电-张三-13800138000_20261201-113500.m4a
副号-来电-10086-10086_20261201-113500.m4a
微信音频-来电-媳妇-微信_20261201-113500.m4a
电话-来电-未知号码-无号码_20261201-113500.m4a
```
- 第 3 段联系人：通讯录名 → 微信昵称 → 号码 → 未知号码。
- 第 4 段电话：真实号码；微信通话没有号码，优先用 CallHistory 里含字母的业务 ID
  （`CACLookupWXHandle`），拿不到写「微信」；完全没有号码写「无号码」。
- 微信通话的「卡」段仍是 `微信音频`（不破坏历史文件解析）。
- ★ 时间戳必须留在最后一个下划线之后（`RBStampDate` / `CACRenameOne` 都按这个解析）。

**改动点**：
- `daemon/main.m`：落盘用 `CACRNBaseNameFull(card, dir, contact, tel, now)`；
  联系人/电话分开取，不再 `who = cname ?: phone`。
- `daemon/main.m`：`CACRenameOneAtPath` 改成「所有非 4 段 / 名字仍未知的文件」
  都查库补全并重命名；微信文件保留昵称、只补微信号。无记录的先统一成
  `电话-来电-未知号码-无号码`，下次启动继续尝试补名（幂等）。
- `daemon/main.m`：新增 `CACPurgeOrphanCAF` —— 启动 + 每 60s 异步扫录音目录，
  把 5 分钟前的 `.spk.caf/.mic.caf/.caf` 混音成 m4a（单次最多 4 组），转完删 caf
  并按新规则改名。`CACStopRecording` 双路混音失败时改为单路转 m4a，仍失败就删 caf，
  **目录里不再保留任何 caf**。
- `src/CACRecordingsTab.m`：`CRTParseName` 改走 `CACRNParse`；列表标题
  `卡-方向-联系人-电话`；左滑分享非 4 段文件现场重组。
- `src/CACRecPlayback.m`：最近通话播放条分享同样按 4 段重组。
- `prefs/CACControllers.m`：设置里的录音列表 `CACRecItem` / cell 标题 / 左滑与批量
  分享全部改成 4 段；`Makefile` 的 `CACPrefs_CFLAGS` 加 `-I$(CURDIR)/src`。

**真机验证（12-01 11:47）**：
```
[fix] 主号-去电-10086_20261130-222532.m4a -> 主号-去电-10086-10086_20261130-222532.m4a
[fix] 副号-来电-18066059850_... -> 副号-来电-18066059850-18066059850_...
[caf] 清理 呼入-未知号码_20261130-163753（转成 m4a=1）   ← 79MB spk.caf 转成 2.8MB m4a
[fix] 呼入-未知号码_... -> 电话-来电-未知号码-无号码_...
```
目录最终 6 个文件全是 `.m4a` 且全是 4 段命名，`.caf` 归零。
