# DateInfo 源码重建工程

把 `DateInfo.dylib`（快捷时间胶囊 1.5.3，无源码的 arm64 + arm64e 通用二进制）
还原成**可编译、可修改的 Objective-C 工程**。

原文件位置：`callassist-statusbar-v2/layout/Library/MobileSubstrate/DynamicLibraries/DateInfo.dylib`

---

## 1. 目录结构

```
DateInfo-src/
├── Makefile                  Theos 工程文件（产物 DateInfo.dylib）
├── control                   包信息（com.zhuifeng.dateinfo 1.5.3）
├── layout/                   注入 plist：com.apple.springboard
├── headers/                  从二进制 ObjC 元数据还原的头文件（17 个类，逐字段精确）
│   ├── DateInfo.h            汇总头
│   ├── DITypes.h             二进制里的匿名结构体
│   └── metadata.json         类/方法/属性/IMP 地址的完整元数据
├── src/                      实现（.m）
├── decompiled/               Ghidra 反编译的 C 伪代码，按类拆分，供对照
│   ├── DIBubbleView.c        27 个方法（4300 行）
│   ├── DISystemToolsCardView.c
│   └── ... 每个类一个文件，另有 C_Functions.c（1053 个内部函数）
└── tools/                    重建用的脚本（可复现整个流程）
```

## 2. 类清单

| 类 | 父类 | 方法数 | 职责 |
|---|---|---|---|
| DIOverlayWindow | UIWindow | 17 | 全屏透明浮层窗口 |
| DIOverlayRootView | UIView | 6 | 浮层根视图，决定触摸穿透 |
| DIBubbleView | UIView | 124 | 气泡本体：日期/天气/网速/纪念日/工具卡 + 布局动画 |
| DISystemToolsCardView | UIView | 120 | 充电/电池/蓝牙/CPU/内存/存储/温控/步数/运行/IP 卡片 |
| DIHolidayPillView | UIView | 17 | 顶部节日胶囊（2×2） |
| DIDailyBarView | UIView | 9 | 预报里的温度条 |
| DIInfoProvider | NSObject | 27 | 日期行 + 时间行 + 网速采样（每秒） |
| DIWeatherProvider | NSObject | 84 | 彩云/Apple 天气、城市坐标缓存、重试与定时器 |
| DIHolidayProvider | NSObject | 48 | 节假日拉取（jiejiariapi / timor.tech / iCloud 日历） |
| DISystemMonitor | NSObject | 49 | 系统信息采样（电量/CPU/内存/存储/温控/IP/步数/蓝牙） |
| DISystemSnapshot | NSObject | 47 | 采样结果快照 |
| DIWeatherSnapshot | NSObject | 23 | 天气快照 |
| DIDailyForecast | NSObject | 13 | 单日预报 |
| DIHolidayPeriod | NSObject | 7 | 节假日区间 |
| DIHolidayCountdown | NSObject | 5 | 倒计时条目 |
| DIBluetoothBatteryItem | NSObject | 5 | 蓝牙设备电量 |
| DIClockTapTarget | NSObject | 2 | 状态栏时钟点击识别 |

> 603 个方法里有 472 个是属性访问器（`@synthesize` 即可），
> 真正要翻译的逻辑方法是 **131 个**。

## 3. 完成情况

**131 个逻辑方法已全部翻译完毕**（128 个实例方法 + 3 个 C 入口），
`headers/` 里声明的 128 个方法在 `src/*.m` 里都有实现，无空壳、无 TODO。

| 类 | 逻辑方法 | 状态 |
|---|---|---|
| DIOverlayRootView | 6 | 完成 |
| DIOverlayWindow | 9 | 完成 |
| DIInfoProvider | 9 | 完成 |
| DIDailyBarView | 4 | 完成 |
| DIHolidayPillView | 6 | 完成 |
| DIClockTapTarget | 2 | 完成 |
| DIPrefs（新拆出的偏好层） | 24 个 C 函数 | 完成 |
| DICityTable（从静态表导出） | 923 条城市坐标 | 完成 |
| DISystemMonitor | 16 | 完成 |
| DISystemToolsCardView | 9 | 完成 |
| DIHolidayProvider | 20 | 完成 |
| DIWeatherProvider | 29 | 完成 |
| DIBubbleView | 27 | 完成 |
| 6 个数据模型类 | — | 纯 `@synthesize` |

### 本轮补齐的三块

**`DIBubbleView`（27 个方法，4300 行伪代码）**

- `initWithFrame:` —— 44 个子视图按原 z 序挂载；`shapeMask`（CALayer）作为
  `contentView.layer.mask`，内含 `cardMask`（白圆角 14，continuous）+ `arrowMask`（CAShapeLayer）。
- 尺寸链：`preferredSize` → `activeSize` → `activeCardHeight`（= 高 − 9），
  宽 202 / 168 由「有没有工具卡或天气」决定；`holidayExtraHeight` 按 headerStyle + 行数查表。
- 形状：箭头 `(x−6,10) → (x−0.55,0.7) → 二次曲线到 (x+0.55,0.7) → (x+6,10)`；
  silhouette = 圆角 9 的卡片 rect + 箭头路径，用作 `layer.shadowPath`。
- 布局：`layoutSubviews` 与 `layoutWeatherContentWithTop:contentWidth:` 全部按汇编常量还原
  （行高 21、天气块起点 +61、预报行 y+51、柱高 4、柱 x 98 像素对齐等）。
- 天气图标投影：`UIGraphicsImageRenderer` 重绘（画布 +8pt，四周 4pt，
  阴影 alpha 0.08/0.09/0.14/0.16，偏移 (1.0,1.4)/(1.2,1.8)）。
- 温度配色：`DITemperatureColor()` 按 6 段色标（0/7.2/12.8/18.3/23.9/29.4℃）线性插值。
- 动画：出现 0.32s 弹簧（damping 0.86 / velocity 0.6，降级 0.14s），
  消失 0.16s（降级 0.10s）缩到 0.94 + alpha 0。

**`DateInfoMain` 的 `sendEvent:` 钩子（原 FUN_00004318）**

遍历 `event.allTouches`，只认 `UITouchPhaseBegan`；把触点换算到屏幕固定坐标系后：

1. 命中「状态栏时钟热点」（`CGRectInset -8`）→ 放过（这条触摸归插件）
2. 命中「气泡自身范围」（`CGRectInset -6`）→ 放过
3. 都没命中 → 收起气泡

热点为空时退回几何判断：`0 ≤ y ≤ max(左边距,47)` 且 `|x − 时钟中心| ≤ 40`。
时钟 rect 由 `DIClockRectInFixedSpace()` 在窗口树里找 `STUIStatusBarForegroundView` 后向
`frameForDisplayItemWithIdentifier:` 问出来。

**`DIWeatherProvider` 编译修复**

`struct sockaddr_in` / `INADDR_ANY` 缺 `<netinet/in.h>`；`activeCaiyunTask` 是
readonly 属性，内部赋值改走 `_activeCaiyunTask` 实例变量。

## 4. 构建

本工程已并入主插件 `callassist-statusbar-v2`，位于其 `dateinfo/` 子目录。

**推荐：跟着主插件一起编（只打一个包）**

```bash
export THEOS=/Users/mac/theos
cd /Users/mac/WorkBuddy/2026-09-12-23-25-18/callassist-reverse/callassist-statusbar-v2
make package
```

主 Makefile 的 `before-package` 会先跑 `make dateinfo`：编译本目录、把产物拷到
`layout/Library/MobileSubstrate/DynamicLibraries/DateInfo.dylib`，
再自检（缺 dylib 或 filter plist 直接中止），最后打出
`com.dev.callassiststatusbar` 一个 deb —— 里面装的就是**这里编出来的** DateInfo。

**只编 DateInfo**

```bash
cd callassist-statusbar-v2 && make dateinfo        # 编 + 覆盖 layout
cd callassist-statusbar-v2 && make dateinfo-clean  # 清中间产物
```

单独出独立包也可以（产物在 `dateinfo/packages/`）：

```bash
cd callassist-statusbar-v2/dateinfo && make package
```

> ★ 子构建必须**清掉主工程 make 导出的 `THEOS_PROJECT_DIR` / `_THEOS_LOCAL_DATA_DIR` 等变量**，
> 否则会去用主工程的 layout / .theos，报 `internal-library-stage_ Error 13`（os error 2）。
> 主 Makefile 的 `dateinfo` 目标已用 `env -u` 处理，别改成 `$(MAKE) -C`。

装到设备（rootless）：

```bash
dpkg -i com.zhuifeng.dateinfo_1.5.3_iphoneos-arm64.deb
killall -9 SpringBoard
```

## 5. 重建流程（可复现）

```bash
D=../callassist-statusbar-v2/layout/Library/MobileSubstrate/DynamicLibraries/DateInfo.dylib

# 1) ObjC 元数据 -> 头文件 + metadata.json
python3 tools/macho_objc.py "$D" headers

# 2) 生成 .m 骨架（@synthesize + 真实签名）
python3 tools/gen_skeleton.py

# 3) 切 arm64 薄包，交给 Ghidra 反编译
lipo -thin arm64 "$D" -output /tmp/DateInfo_arm64
#    （Ghidra 11.0.3 + JDK 21，脚本见 /tmp/ghscripts/DumpDecomp.java）
#    analyzeHeadless /tmp/ghproj DateInfoProj -import /tmp/DateInfo_arm64 \
#        -scriptPath /tmp/ghscripts -postScript DumpDecomp.java out.c method_addrs.txt

# 4) 把 __objc_stubs 还原成 selector，伪代码立刻可读
python3 tools/objc_stubs.py "$D" stub_map.txt decomp.c decomp_named.c

# 5) 按类拆分伪代码
python3 tools/split_decomp.py decomp_named.c decompiled
```

## 6. 注意

- `headers/` 是从二进制元数据生成的，字段名、类型、属性修饰都与原实现一致；
  个别地方（block 参数、`UIEvent *`）做过手工补全。
- `decompiled/` 只是参考伪代码，**不能直接编译**。
- 匿名结构体（如 `DIInfoProvider.baseline` 的 `{rx, tx}`）在 `headers/DITypes.h` 里。
- 原二进制是 fat（arm64 + arm64e），本工程按 `ARCHS = arm64 arm64e` 产出同样的胖包。
