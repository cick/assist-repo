# 取件快码 Assit — 源码（3.5.7）

**Author: AssitDev** · 包名 `com.assitdev.qujiankuaima` / `.roothide` · v3.5.7

> 本源码与 `debs/` 里的 3.5.7 安装包对应（rootless / roothide 同源）。

## 功能总览

### 桌面 App（五个 Tab）
| Tab | 功能 |
|---|---|
| 查件 | 渐变概览卡（待取数 / 记录数 / 最近更新，点按直达取件页）；身份码 / 待取·查件 / 扫码 三组入口卡，深链直达各 App 对应页面，打不开逐条降级到网页版；在途快递入口；排序模式下长按卡片拖动 |
| 取件 | 取件码清单（全部 / 待取 / 已取 + 搜索），品牌色卡片：驿站 / 柜机 / 格口 / 运单号（可复制）/ 派件员电话一键拨打 / 倒计时（只认原文明确写的时间）；无码但具体的推送落「待取件」卡，可手动点开取码 |
| 在途 | 快递单跟踪：自动从短信 / 通知 / App 缓存识别运单号，快递100 识别公司并查轨迹（带可信公司白名单 + 真查得到轨迹校验），下拉刷新 |
| 设置 | 三套配色主题（翡翠 / 多巴胺 / 静夜，换主题连板块顺序一起变）、液态玻璃三参数、悬浮球 / 竖条 / 悬浮菜单开关与透明度、抓码关键词、保留天数、17 个入口的显示开关与深链编辑、在途总开关与自动拉取 |
| 自检 | 重新挂载悬浮 UI、运行日志、通知到达统计 |

### 抓码引擎（注入 SpringBoard 的 Tweak）
- 四层解析流水线：全角归一化 → 负样本禁区（手机号 / 验证码 / 日期时间 / 运单号…）→ 双锚点（关键词 / 凭引导）→ 兜底评分，码形标准覆盖 多段连字符 / 字母段 / 纯数字 / 凭引导
- 无码提醒：只有能看出包裹在哪（具体驿站 / 柜机品牌词）的推送才落卡；「待取自动取详情」开启时自动进菜鸟 / 丰巢，从订单接口 JSON 回填取件码 / 柜机 / 格口 / 运单号（限次拉起、锁屏不打扰、连续失败进 30 分钟冷静期）
- 存量体检：升级后自动清掉历史脏数据（无地点提醒、码形不符的误抓），用户手动 / 悬浮窗 / 扫码录入的永不误删

### 悬浮系统
- **悬浮球**：58×58 带待取角标，拖动吸边，透明度可调
- **竖条霓虹**：9×132 渐变灯管，贴边吸附 / 自由摆放 / 左右拖过中线换边 / 双击归位，五套霓虹配色，透明度独立可调
- **悬浮窗面板**：清单 + 全部/待取/已取胶囊条（可关）、剪贴板一键收录、自定义关键词 chip、在途卡片、设置卡
- **新码顶部横幅**：收到新取件码时弹出提示

### iOS 设置后台（PreferenceLoader）
- 功能开关组：总开关 / 桌面悬浮球 / 竖条霓虹悬浮 / **显示悬浮菜单** / 通知自动抓码 / 新码横幅 / 待取自动取详情 / 保留天数 / 自定义关键词
- 滑杆：悬浮球透明度 / 竖条透明度
- 深链编辑：全部 17 个入口（身份码 4 + 查件 10 + 扫码 2 + 本机扫码无需配置），留空回退默认值
- 开关改动走 Darwin 通知即时生效，无需注销

### 数据与隐私
- 取件码 / 提醒 / 排序 / 深链：全部本机 plist + NSUserDefaults，不上传
- 在途轨迹：只向快递100 发送运单号本身，不带手机号与设备标识
- 桌面 App 与 SpringBoard 共享同一份数据；调试日志（status.txt / app_crash.log / app_launch.log）USB 可直读

### 深链
`qujiankuaima://` → `codes` / `transit` / `settings` / `scan` / `diagnostics` / `install`

## 3.5.7 抖音极速版在途信息探针（实验性）+ 手势点按兜底

| 需求 | 改法 |
|---|---|
| 抖音极速版注入 | `QujianKuaiMa.plist` 加入 `com.ss.iphone.ugc.aweme.lite`（真实 Bundle ID 全小写）与 `com.ss.iphone.ugc.Aweme`；Tweak 的 constructor 对 aweme 进程只进 `QKMAppProbeInit`，不挂 UI |
| 抓取页面正文 | 抖音商城 / 物流详情是 H5（WKWebView）或原生页，两条都读：`WKWebView evaluateJavaScript` 取 `location.href / document.title / document.body.innerText` 写 `dy_web.txt`；原生页沿用 `QKMCollect` 写 `dy_ui.txt` |
| 只读观察 | hook `evaluateJavaScript:completionHandler:` 与 `loadRequest:` 只在命中「物流/运单/快递/包裹/发货/运输中」关键词时记 `dy_js.log` / `dy_url.log`，不改返回值 |
| App ↔ SpringBoard 通道 | App 发 `com.assitdev.qkm.req.dy` / `.req.dyopen`，SpringBoard 侧 `QKMDouyinCapture` 发起 `act.dydump`，2.6s 后把探针文件拼成共享目录 `douyin_capture.txt` 并回发 `com.assitdev.qkm.dyready` |
| 手势兜底 | `QKMTapNode` 增加 `UITapGestureRecognizer` 手动触发（读 `_targets` 的 `_target/_action` 并 NSInvocation），解决抖音 Tab / 卡片不是 UIControl 点不动的问题 |
| 调试通道 | `__DY__ open / dump / status / kill / tap <文字>`，tap 时由 SpringBoard 往探针沙盒写 `dy_cmd.txt`，探针收到 `act.dytap` 读文字后点按并 dump |

> 说明：抖音极速版订单 / 物流页面结构随版本变化，本版完成的是「探针注入 + 页面正文抓取 + 通道打通」，
> 订单解析与 App 内「提取快递在途信息」入口为后续迭代。

## 3.5.6 设置升级为独立 Tab + 设置页高端排版

| 需求 | 改法 |
|---|---|
| 设置挪到 TabBar | 查件首页底部的「设置 · 主题与开关」按钮移除；TabBar 变成 查件 / 取件 / 在途 / **设置** / 自检（`main.m`）。`applyTransitVisibility` 重排时「设置」固定跟在「在途」后面的位置上，在途开关不管开不开都不影响它 |
| 深链直达设置 Tab | `qujiankuaima://settings` 从「回查件页弹模态」改成直接切设置 Tab；悬浮菜单里的设置入口走同一条深链，自动受益 |
| 设置页排版升级 | 隐藏导航栏改自绘头部：品牌药丸「ASSIT · 偏好中心」+ 32pt 特粗大标题 + 一行说明 + 右上角当前主题徽标（点按滚到「外观」分区），头部底部发丝线收边 |
| 分区头 | 圆角图标芯片（28pt）+ 标题/副标题 + 右侧等宽字体条目数「N 项」，高度 60→64 |
| 卡片 | 18→20pt 圆角；浅色主题用柔和长投影替掉重描边（描边只剩 0.8 发丝线），深色主题投影收起；页边距统一 16pt、卡内文字 18pt |
| 字号层级 | 分区标题 15 Bold、行标题 15 Medium、说明 11、数值/条目数等宽数字；页脚与分区文案统一 20pt 左边距 |
| 首页收尾 | 设置按钮移除后页脚直接跟在在途入口后面；`QKMRootViewController` 不再 import / present 设置页 |
| 待取列表乱卡：支付宝「待取件(8条)」 | 根因：`reminderFromText` 只要正文命中 2 个泛信号词（「待取件通知」+「快递」）就生成无码提醒卡，支付宝推送没有任何驿站 / 柜机信息，抓不到码也没有详情可回填，只会一直挂着。修复：提醒准入加「地点门槛」（`hasParcelPlaceContext`，必须出现丰巢 / 菜鸟 / 驿站 / 快递柜 / 外卖柜等具体地点词）；例外是推送本身就来自菜鸟 / 丰巢 App（自动取详情的目标就是它们）。同批修好 `QKMStore` 存量体检：老 plist 里无地点的无码提醒在 reload 时清掉 |
| 待取列表乱卡：「取件码 14pm16」 | 根因：`QKMInspect` 字母数字混合分支只拒「2~3 字母前缀 + 9 位以上数字」的运单号形态，数字开头、中间夹 pm 的时间 token 全放行。修复：① 码里出现非开头的 am / pm 一律不认；② 单段混合码只认「字母前导 + 数字」（A88123 / H01485），前导段之后必须全是数字。存量体检把已入库的不合规码清掉（手动 / 悬浮窗 / 扫码录入的永远不动） |
| 运单号标准 | `QKMParser` 新增 `looksLikeWaybill`（与在途 `QKMTransit.looksLikeWaybill` 同一套：12~16 位纯数字 / 2~4 字母前缀 + 9~16 位数字 / 1Z+16 位）；丰巢详情回填 `mergeLockerDetail` 的运单号先去空格大写、过标准再入库，混进来的订单号 / 时间戳直接丢弃并写状态日志 |
| 「总是自动跳菜鸟 / 打开就卡住」 | 根因：自动取详情的循环**每一轮尝试都无条件 openURL 拉起目标 App**——一趟最多 40 次、持续十几分钟；锁屏时系统丢掉请求但循环照样每 7 秒重发，用户一解锁就被反复拽进菜鸟；菜鸟已经在跑也照拉不误，被按在启动动画里反复前台化就是「卡住不动」。修复（`Tweak.m QKMHiveAttempt` 重写）：① 探针日志新鲜（App 在跑）→ 只发探针动作、绝不再拉起；② 锁屏 → 只安静等解锁，不发任何拉起请求；③ 一趟最多真正拉起 2 次，整趟限时 ~7 分钟；④ 连续两趟颗粒无收 → 30 分钟冷静期（`QKMHiveFinish` 记账），期间新提醒不再触发自动拉起；点待取卡片手动取码不受限制。完全不想让它自动开 App 的话，关掉 设置 → 功能开关 → 待取自动取详情 即可 |
| iOS 设置后台补全 | `PreferenceLoader` 面板还停在 3.3.0：功能开关缺 3.3.0 之后加的三项（竖条霓虹悬浮 `dockEnabled` / **显示悬浮菜单** `floatMenu` / 待取自动取详情 `hiveAuto`），本轮补上——悬浮菜单从此可以直接在系统设置里开或关；改动走同一条 Darwin 通知即时生效 |
| 设置后台深链补全 | 入口深链只覆盖了 9 / 17 个：补上 菜鸟身份码（`url_id_cainiao`）、抖音极速版 / 小红书 / 美团取餐 / 饿了么取餐（`url_q_*`），并新增「扫码入口链接」组（`url_s_cainiao` / `url_s_fcbox`，本机扫码走 App 内摄像头无需配置）；留空自动回退默认深链，与 App 内「设置 → 入口显示与深链」写同一个 `url_<key>` 键 |
| 首页在途入口改切 Tab | 首页「在途快递」按钮原来弹**没有 TabBar 的模态页**（在途已是独立 Tab，和设置入口升级前是同一个老毛病）；改为直接切「在途」Tab，找不到 Tab 时才兜底弹模态 |
| 悬浮球 / 竖条透明度分开调 | 新增 `dockOpacity`（0.35~1.0，默认 0.92）：竖条霓虹悬浮此前没有自己的透明度。App 设置 → 外观 加「竖条透明度」滑杆，iOS 设置后台在悬浮球透明度旁边同补一个；`QKMBubble.refresh` 把它应用到竖条视图 |
| 液态玻璃优化 | ① `QKMGlass` 重写：玻璃层（模糊 + 染色 + 高光）收进专用容器 `QKMGlassContainer`，`applyToView` 发现已存在就**原地更新参数**，不再每次拆掉重建 `UIVisualEffectView` —— 拖「玻璃强度 / 模糊量 / 圆角」滑杆和刷新界面时不再整卡重建；② 修掉一个尺寸 bug：高光渐变是 layer，不吃 autoresizing，旋转 / 面板变形 / cell 复用后高光会停在旧尺寸上，现在由容器 `layoutSubviews` 统一同步三层 frame；③ 设置页卡片自己的模糊层同样改为复用（液态关闭时才拆） |
| App 端液态看不清文字 | 根因：玻璃只有「模糊透明度」没有实色底，「模糊量」调低后白字 / 深字直接糊在背景上。新增**可读玻璃配方** `applyToView:corner:tint:readable:`：玻璃里加一层实色底 —— 带染色（封面卡、白字）垫深色底让白字更跳；无染色（常规卡、深色字）浅色主题垫白 / 深色主题垫淡白。**悬浮窗继续走老接口不加底色（观感保持原样）**；首页概览卡 / 入口卡全部换成可读配方 |
| 取件码 / 在途 / 更多（自检）页接入液态 | 这三页原来压根没接液态：卡片仍是纯白实底。现在取件码未取卡、在途卡、自检日志卡都会在「App 液态」开启时铺可读玻璃（已取灰卡保持不动），cell 复用带来的旧玻璃会先拆掉再按新状态铺 |
| 液态开关立即生效（不用退出重进） | 取件码 / 在途 / 自检页原来不监听偏好变更，App 内改液态只有首页和设置页当场变；补上 `QKMPrefsLocalNotification` 监听（改完当场重画）。另一个缺口：**悬浮窗面板 / iOS 设置后台**改开关走 Darwin 通知（跨进程），App 里没人听 —— 在 `main.m` 把 Darwin 偏好通知桥接成进程内通知，面板 / 设置后台改完，App 所有页面当场刷新 |
| 本机扫码扫不了丰巢柜二维码 | 根因：柜机屏幕上的取件二维码是一段**链接**（h5.fcbox.com / hiveconsumer:// …），不是纯文本，解析不出码就报「不是取件码」。修复：① 链接 query 按认识的键名（pickcode / pickupcode / pcode / code / pc / qrcode / c / num）提取取件码直接入库，键名不认识就挑最长纯数字参数值；② 按域名归类驿站（fcbox→丰巢快递柜 / cainiao→菜鸟驿站 / meituan→饿了么…）；③ 提取不到码 → 弹「打开链接 / 复制链接 / 继续扫描」，不再晾着用户；④ 结果卡支持「清单里已有」等更准确的文案 |
| 多个 App 推同一批件 → 卡片归堆 | 用户的真实场景：菜鸟驿站 App / 支付宝里的丰巢 / 拼多多 各推一遍，待取列表冒出三张「待取件」。合并规则从「30 分钟内任何提醒并成一张」改成**按站点归堆**：同一站（丰巢 & 丰巢）12 小时内合成一张卡、来源累加（「丰巢 + 微信 + 支付宝 + 拼多多」）；新提醒站点说不清（其它 / 快递）→ 30 分钟内折进最近一张卡；**站点不同且都具体（丰巢 & 菜鸟驿站）→ 各归各的卡** —— 包裹在两个地方，并成一张反而把另一边的件藏起来 |
| 来源显示原始 bundle id | 「来源 com.xs.fm / com.xunmeng.pinduoduo」直接摆在卡面上。入库和展示两端都走 `QKMFriendlySource`：认识的包名换 App 名（拼多多 / 淘宝 / 京东 / 抖音 / 小红书…），陌生 bundle id 显示「通知」，「支付宝 + com.xunmeng.pinduoduo」这类合并来源逐段处理；老记录里已经存进去的包名在展示时也会转掉 |

## 3.5.4 取件卡可拨号 / 运单号可复制 + 在途假快递清理（本轮）

| 需求 | 改法 |
|---|---|
| 点电话直接拨打 | 卡片新增 `UIButton`：`☎ 派件 17826004447 · 点此拨打`，点击把号码去非数字后走 `tel://`，失败弹提示 |
| 运单号换行显示 + 复制按钮 | 运单号从「已省略的尾号」改成整串单独一行（`运单 773451473863451`），右侧跟一个 `doc.on.doc` 图标按钮，点一下复制整串并提示。详情卡行高 122→162 |
| 书签文字改成「取件」 | 底部 Tab 从 `UITabBarSystemItemBookmarks`（系统文案「书签」）改成自建 `UITabBarItem`，标题「取件」 |
| 搜索页最上面卡片 → 取件页 | 概览渐变卡加 `UITapGestureRecognizer`，点击遍历 `tabBarController.viewControllers` 找到「取件」Tab 并切过去；卡片右下角补一行「查看取件码 ›」做可点提示 |
| 搜索页顶部遮挡状态栏 | 原来是 `contentInset.top = 安全区` + 卡片 `y=22`：`contentInset` 只允许「多滚一段」，首帧 `contentOffset` 仍是 0，卡片就钻到时间/信号图标底下。改成 `contentInset.top = 0`、排版直接用 `safeAreaInsets.top + 12`；安全区晚到会触发一次重排 |
| 复制提示遮挡标题 | toast 从 `y=60`（正压「取件码」标题和 + 号）改到底部 TabBar 上方；新取件码横幅同样下移，不再压导航栏 |
| 水印太浅 | 白卡水印 `alpha 0.10→0.17`，渐变卡 `0.16→0.24`，概览卡大字 `0.10→0.14`，取件卡 `0.09→0.15` |
| 在途里冒出「SUTENG速腾快递」 | 根因：快递100 `autonumber` 对任何 12~16 位数字都会硬凑一个公司，淘宝里一个订单号 `222544319907` 被认成 `suteng`，还带回了别人家在哈尔滨的 29 条轨迹。新增 `isTrustedCom:` 白名单（顺丰/圆通/中通/申通/韵达/极兔/京东/EMS/邮政/德邦/百世/天天/UPS/宅急送/跨越/安能…），白名单外一律不认；自动拉单号入库前再加一道「真查得到轨迹」校验；启动/刷新时 `pruneUnrecognized` 清掉历史假数据（手动/短信/扫码来的不动） |

真机验证（23:53）：卡片实测渲染
`江南公寓1栋西面丰巢柜 / 入柜 19:33 · 已存 4小时20分钟 · 短信 / 2703 1002 / 申通快递 · 柜机屏幕右1柜 第7行 / ☎ 派件 17826004447 · 点此拨打 / 运单 773451473863451 [复制]`；
在途页打开后 `transit.plist` 从 2 条变 1 条，`suteng` 那条已删除，手动加的极兔仍在。

## 3.5.3 待取件自动取订单详情（从接口 JSON 直读）

用户原话：「待取件这种有好多个通知能不能进入菜鸟中直接帮我捞取数据…能获取到订单详情中的订单信息么，
然后展示提取到订单详情页的数据」。

| 项 | 结论 / 改法 |
|---|---|
| 取件码从哪来 | **不再靠点界面**。丰巢一进待取列表就会请求接口，返回体里字段是全的：`code`(取件码) / `address`(柜机) / `boxLocation`(格口) / `companyName` / `expressId`(运单号) / `staffMobile`(派件员) / `sendTm`(入柜时间) / `storeSeconds`(存放秒数)。探针挂 `NSJSONSerialization` 解析入口（纯观察、不改返回值），递归扫出「同时有取件码 + 运单号 / 快递公司」的节点，直接回填 |
| 两种接口形状 | 详情接口：`data.cabinets[].boxes[].packages[]`（格口在 `boxes[].location`）；首页待取列表：`data.data[]`（格口在 `boxLocation`）。两套键名都认，柜机名 / 格口 / 存放时长按父层继承给子节点 |
| 真机验证 | 23:06:47 拉起丰巢 → 23:06:58 `码=2703 1002 · 江南公寓1栋西面丰巢柜 · 柜机屏幕右1柜 第7行` → 23:07:09 流程结束。整条链路 11 秒，无人工点击 |
| 「一堆通知却一条没抓到」的真正原因 | `QKMStore ingestReminderText:` 在「30 分钟内合并进已有卡片」分支里 `return NO`，Tweak 收到 NO 就认为没发生提醒，**连自动取详情都不触发**。改为一律 `return YES` |
| 卡片标题被冲成「丰巢快递柜」 | 合并时无条件用新推送的驿站名覆盖旧值，把已经回填的「江南公寓1栋西面丰巢柜」冲掉。改成只有「更具体」（旧值为空/其它/快递，或新名字更长）才覆盖 |
| 锁屏时拉不起 App | iOS 不允许锁屏状态下拉起任何 App，`openApplicationWithBundleID` 的返回值也看不出失败。改成用「探针有没有在最近 N 秒写过日志」判断真实启动结果，没起来就每 7 秒重试一次（12 次后放慢到 27 秒，一共盯 20 分钟），用户一解锁就自动补取，不用再点卡片 |
| 菜鸟 / 丰巢分流 | 按最新一条未取提醒的来源/驿站名决定去哪个 App（`com.cainiao.cnwireless` / `com.fcbox.hiveconsumer`），不再一律往丰巢里钻 |
| 卡片展示 | 取件码页的「待取」卡：标题=柜机名，说明行=`快递公司 · 格口 · 运单…尾号`，时间行=`入柜 19:33 · 已存 2小时55分钟`（存放时长由入柜时间现算） |
| 设置页排版 | 分组头 50→60pt，标题 7..27、副标题 29..44、图标块垂直居中；卡片说明行改单行 + 自动缩字，不再压到下一张卡 |
| 自检通路 | `cards.flag` → 打开「取件码」页写 `codes_tree.txt`（每张卡片上真实显示的文字）；`shot.flag` → `settings_tree.txt` 写每个板块/行的 frame，锁屏也能取 |

## 3.5.1 设置页控件修复 + 无码取件提醒

| 问题 | 根因 / 修法 |
|---|---|
| 设置页「功能全没了、排版乱」 | `QKMSetCell` 里 `rightBox` / `blockBox` 只赋了值、**从没 addSubview**，开关 / 滑杆 / 输入框 / 主题色卡全部没挂到卡片上，只剩标题与说明文字。现在两个 setter 自己负责挂载与回收，`prepareForReuse` 走同一入口 |
| 设置页底部说明文字压到下一板块 | 页脚 label 固定 200pt 高、超出页脚视图，改为按 `heightForFooterInSection` 的实际高度铺满 |
| 主题色卡文字不居中 | 三张色卡内部圆点 / 名称 / 对勾改为在 `layoutSubviews` 里按卡宽重新摆放 |
| 「5 条推送同一个快递，一条取件通知都没抓到」 | 菜鸟 / 丰巢 / 支付宝的推送正文里通常**没有码**（「您有1个快递到丰巢柜啦！」），旧逻辑 `recordsFromText` 拿不到码就整条丢弃。新增 `QKMParser reminderFromText:title:section:` + `QKMStore ingestReminderText:`：正文命中 ≥2 个到件信号就落一条 **kind=reminder** 的无码记录，卡片显示「待取件」，点一下按来源/驿站跳到丰巢 / 菜鸟 / 支付宝看码 |
| 提醒刷屏 | 同一波推送 30 分钟内只留一张卡，`hits` 累加次数、`source` 合并（丰巢 + 微信 + 支付宝），不新增行 |
| 误判防护 | 只命中 1 个信号（标题「取件通知」+ 社保 / 股票 / 短剧正文）、含「群 / 红包 / [图片]」等噪声词的一律不生成提醒；`QKMStore isReminder:` 让无码记录不参与「已复制码」与横幅 |

## 3.5.0 设置页重做 + 开关即时生效

| 项 | 内容 |
|---|---|
| 设置页独立成文件 | 从 `QKMRootViewController.m` 拆到 `app/QKMSettingsViewController.m`，一个界面一份实现 |
| 卡片化 | 每个板块一张圆角卡（首/中/尾行分别只圆对应角），板块各有配色与 SF Symbol 图标药丸，标题下带一行说明；卡片底部一句解释 |
| 三套配色主题 | 翡翠（默认）/ 多巴胺 / 静夜。**换主题不只换色**：板块顺序、卡片描边、深色底、强调色都跟着变，主题选择做成三张色卡 |
| 液态即时生效 | `App 液态` / 悬浮窗液态 / 玻璃强度 / 模糊量 / 圆角在设置页内当场生效：本页卡片立即铺模糊底层，首页同步重建 |
| 在途核心功能折叠 | 总开关关掉后，下面的自动拉取、每个 App 的开关、立即刷新整组折叠不显示；同时隐藏 App 的「在途」Tab、悬浮菜单的在途胶囊、首页在途入口，打开即全部恢复 |
| 入口显示 / 深链即时生效 | 开关一改就广播，查件页、悬浮窗、App 的入口当场增删；深链编辑保存后同样当场生效 |
| 即时广播 | `QKMConfig postPrefsChanged` 增加进程内 `QKMPrefsLocalNotification`：App 内部同步刷新（表格延后一个 runloop 重建，避免在控件 action 里拆表格），跨进程仍走 Darwin 通知 |
| 悬浮菜单同步 | SpringBoard 收到偏好变更时 `[[QKMPanel shared] rebuildKeepingTab]`：面板没展开则什么都不做，展开着就原地重建并保留当前分段 |

## 3.4.9 真机深链抓取（本轮）

设备：iPhone14,3 / iOS 16.3.1 / Dopamine rootless，丰巢 `HiveConsumer 6.48.1`。
用户装好 OpenSSH 后，USB 22 端口直连 root（`~/.ssh/qkm_ed25519` 公钥认证）成功。

| 项 | 结论 |
|---|---|
| 丰巢扫码真链 | **`hiveconsumer://system/controlcenter/scan?source=controlCenter`**（去掉 `?` 后同样有效），冷启动连续 3/3 直达 `HiveConsumer.HomeScanPickupViewController` |
| 无效候选 | `hiveconsumer://scan`、`hiveconsumer://scan_pickup`、`fcapp://fcbox.com/deeplink/hiveconsumer/...` 都只停在 `HomeVC` |
| 抓取方式 | 先从 118 MB Mach-O 静态 grep 出全部 6 条 `hiveconsumer://` 路由，再用独立探针 `tools/QKMScanProbe.m` 轮询顶层 VC 逐个验证；探针**不 swizzle 任何 UIKit 方法**（丰巢自带 Aspects 库会拦截消息转发，第一版 swizzle 直接 SIGABRT） |
| 自动点击 | 探针读沙盒 `qkm_tap.cnf` 指令，远程触发首页「扫一扫」按钮（`UIButton frame={{320,53},{92,32}}`）；点击后主 tweak 日志无新 URL → 扫码页是内部 push VC，不走 scheme |
| 立即生效 | 已写 `/var/mobile/Media/Downloads/QujianKuaiMa/deeplink.cnf`（键 `s_fcbox`），`urlForEntry:` 每次重读，设备当前装的 3.4.8 无需重装即生效 |
| 固化 | 3.4.9 把该值提升为 `s_fcbox` 默认首选，删掉 cnf 也不会退回旧的错误候选链；悬浮窗提示改为「已直达丰巢扫码页」 |
| 菜鸟 | 二进制里 `cainiao://` 只有 7 条通用路由（desktop/station_code、importsms、startapp/miniapp、ads…），**没有扫码路由**；扫码页是内部 `CNGScanViewController`，且该 App 阻止 tweak 注入，动态探针进不去 → 保持「拉起 App」并提示改用「本机扫码」 |
| 解析器误报修复 | 设备上真实通知「2026年 / 601398.SH / 赚6371番茄 / 涨到5122 / 限量3000份」被旧兜底层误收成取件码：根因是「请 / 到 / 取 / 拿」等弱动作词 +1 分就能越过 3 分门槛。3.4.9 加语境硬门槛——全文无任何取件语境词时只收强码形（字母数字混合 / 多段连字符），纯数字一律不收；新增 9 条回归，测试 124/124 通过 |

`QKMScanProbe.dylib` 只用于真机调试，不进正式 deb；抓完即从设备移除。

## 3.3.0 本轮做了什么

| 项 | 内容 |
|---|---|
| 排序模式 | 设置里打开后，查件页长按卡片即可拖动；顺序按分组存进 NSUserDefaults（`order_identity/query/scan`），重启 App、注销都保持；新版本新增的入口自动补在每组末尾；「恢复默认排序」一键清空 |
| 入口开关 | 每个入口在设置里都有独立开关（`entryHidden`），关掉后悬浮窗与 App 都不再渲染该入口；「恢复全部入口显示」批量还原 |
| 液态风格 | `QKMGlass`：UIBlurEffect 系统材质 + 斜向高光 + 细描边 + 品牌染色；总开关下分「悬浮窗液态」「App 液态」两个独立开关，强度 / 模糊 / 圆角可调 |
| 竖条霓虹 | `QKMDockView`：46×168 吸附边栏的霓虹灯带（5 套配色 + 同色辉光），上下拖动改位置、左右过中线自动换边，位置存 `dockY/dockSide`；开启后圆形悬浮球隐藏 |
| 新入口 | 抖音（snssdk1128）、抖音极速版（snssdk2329）、小红书（xhsdiscover）拆成三条独立入口 |
| 深链多级回退 | `candidateURLsForEntry` + `QKMOpenAt`：逐条 openURL → 拉起目标 App → 网页兜底；每个入口都能在设置里改，多候选 `||` 分隔 |
| 热更新通道 | Tweak 启动时 dlopen `/var/mobile/Library/Application Support/QujianKuaiMa/QKMExt.dylib`；AFC 推文件 + `cmd.txt __RELOAD__` 即可重启 SpringBoard 生效，不需要 root |
| 自动安装 | postinst 安装 `com.assitdev.qkmupdater` LaunchDaemon：监听 Downloads 下的 deb / install.cmd，以 root 自动 dpkg -i + Respring；同时 kickstart sshd |

## 3.2.1 本轮做了什么

用真机锁定的 `installation_proxy`（`Browse` + `ReturnAttributes=[CFBundleURLTypes]`）把设备上
202 个 App 的 `CFBundleURLSchemes` 全量导出，逐条核对了配置里的深链：

| App | 真实 scheme | 结论 |
|---|---|---|
| 菜鸟 `com.cainiao.cnwireless` | `cainiao`、`cainiaoguoguoSSO` | 身份码 `cainiao://desktop/station_code` 有效 |
| 丰巢 `com.fcbox.hiveconsumer` | `hiveconsumer`、`fcapp`、`www.fcbox.com` | **原来的 `fcbox://` 完全不存在 → 扫码必然失败**，已改为 `hiveconsumer://` |
| 淘宝 `com.taobao.taobao4iphone` | `taobao`、`tbopen`、`alitaobao` | `h5Url` 必须整体 URL 编码，明文 `https://` 会被当普通网页 |
| 京东 `com.360buy.jdmobile` | `openApp.jdMobile`、`openjd` | 待取补 `openjd://virtual?params=…orderlist` |
| 抖音 | 本机只装极速版 `snssdk2329` | 原来只配正版 `snssdk1128`，全是死链，已双版本兼容 |

插件自带 `__SCHEMES__` 调试指令的实测回执：`fcbox://` ✗ / `fcbox://scan` ✗ / `fengchao://` ✗ / `hiveconsumer://` ✓。

**新增「本机扫码」**（`app/QKMScanViewController.h/.m`）：App 内直接开摄像头扫柜机 / 驿站的
二维码与条码（QR / Code128 / Code39 / EAN13 / EAN8 / ITF14 / PDF417），扫到即走 `QKMParser`
解析入库，解析不出时若本身就是 4~20 位纯码则原样收下。不依赖任何第三方深链，
因此不会再出现「点扫码只打开 App 首页」。相机画面只在本机识别，不保存、不上传。

**识别表补齐**：快递公司加天天、优速、跨越、安能、丰网、菜鸟速递、丹鸟、苏宁；
驿站 / 柜机加驿收发、邻里驿站、小兵驿站、格格货栈、日日顺、京东快递柜
（必须排在「智能柜 / 快递柜 / 驿站」通用词之前，否则会被通用词吃掉）。

**旧自定义链接一次性清理**：`linksRev=321`，升级时清掉所有 `url_*`，避免旧值盖住新默认。

## 3.2.0 本轮做了什么

| 项 | 内容 |
|---|---|
| 品牌卡片 | 取件码列表改成一张张卡片：左侧品牌色边 + 单字徽标 + 等宽大字号，背景是**快递 / 驿站名字的文字遮罩**（浅色 8.5% / 深色 16%）。哪家快递、哪个驿站一眼可辨 |
| 列表结构 | 去掉「待取 / 已取」分组标题，默认停在「待取」；已取只用心跳勾和删除线表示，不再出现「已取」二字 |
| 查件页 | 身份码改两列渐变封面（带品牌字底纹），查件两列白卡，新增「扫码」两列（菜鸟扫一扫 / 丰巢柜机扫码） |
| 主题 | 设置页新增「悬浮窗主题」：浅色 / 深色 / 跟随系统，切换后原地重建；**只作用于悬浮窗与悬浮球，桌面 App 保持浅色** |
| 悬浮菜单 | 设置页新增「显示悬浮菜单」开关，控制悬浮窗底部那条 全部 / 待取 / 已取 胶囊条；关闭后列表自动铺满 |
| App 端 | 查件首页补上「扫码」分组，顶部改渐变概览卡；底部按 safeArea + TabBar 补留白，「设置」按钮不再被遮挡；取件码列表同样换成品牌卡片 |

新增文件 `QKMVisual.h/.m`：品牌识别（顺丰 / 京东 / 中通 / 圆通 / 申通 / 韵达 / 极兔 / 邮政 / 菜鸟 / 丰巢 / 欢猫 / 美团 / 饿了么 …）
与悬浮窗主题调色板，App 与 tweak 共用一份。

## 3.1.5 做了什么

| 项 | 内容 |
|---|---|
| 默认深链 | 淘宝身份码 / 拼多多身份码 / 拼多多待取改成 App 内真实页面深链，不再是 `taobao://` 空壳；补齐淘宝待取、京东、抖音、快手、得物、美团、饿了么共 11 个入口 |
| 悬浮窗筛选 | 「全部 / 待取 / 已取」从顶部第一行挪到窗口**最底部白色胶囊条**：图标在上、文字在下，选中染色，待取带条数角标（参考系统浏览器底部工具栏） |
| 表格布局 | 清单让出底部 74pt，滚动内容不会被胶囊条压住；切到「查件 / 设置」时胶囊条自动隐藏 |

拼多多待取默认值：`pinduoduo://com.xunmeng.pinduoduo/psnl_goods_help.html?_t_module_name=assistant_pickup`

淘宝身份码默认值：`taobao://m.taobao.com/tbopen/index.html?h5Url=https://pages-fast.m.taobao.com/wow/z/uniapp/1011717/last-mile-fe/end-collect-platform/identity-code`

拼多多身份码默认值：`pinduoduo://com.xunmeng.pinduoduo/https://m.pinduoduo.net/mdkd/identificationCode`

## 3.1.4 做了什么

用户真机反馈：**在悬浮窗里复制短信、点粘贴，界面直接定住不动**，几十秒后
SpringBoard 被系统看门狗杀掉重启。真机 `status.txt` 时间线完全对得上 ——
`14:50:25 已保存 2 条`（写盘成功）→ `14:51:57 === bootstrap 开始`（SpringBoard 重启）。

### 根因（三层，全部发生在 SpringBoard 进程内）

| # | 根因 | 说明 |
|---|---|---|
| 1 | **`UIPasteboard` 同步 IPC 自锁** | iOS 16 的「已粘贴」隐私横幅本身就由 SpringBoard 绘制。插件又在 SpringBoard 主线程同步等 pasteboardd 回包 → 自己等自己，主线程死锁 |
| 2 | **系统键盘自锁** | 面板里的 `UITextField` / `UITextView` 会拉起键盘，而键盘与文本输入服务 `com.apple.TextInput` 的宿主正是 SpringBoard。在 SpringBoard 内弹键盘同样自锁 |
| 3 | **主线程同步全量解析** | `UITextViewTextDidChangeNotification` 每变一次就在主线程重跑「归一化 + 5 组正则 + 写 plist + 发 Darwin 通知」，一次粘贴被放大成几十次全量解析 |

### 修法

| 层面 | 3.1.2（会卡死） | 3.1.4 |
|---|---|---|
| 读剪贴板 | 主线程 `[UIPasteboard generalPasteboard].string` | **后台串行队列**读取；优先直读 `/var/mobile/Library/Caches/com.apple.UIKit.pboard/pasteboard`（零 IPC），读不到才退回后台线程读 `UIPasteboard` |
| 写剪贴板 | 主线程赋值 | 同样走后台串行队列 |
| 面板输入 | `UITextField` 搜索框 + `UITextView` 手填 + 两个设置输入框 | **面板内零输入框**：筛选改分段控件、添加改「从剪贴板添加」、保留天数改 `UIStepper`、自定义关键词改 chip 点选删除 |
| 解析时机 | 文本变化即同步解析 | 只在需要时解析一次，放**后台队列**；主线程只做写盘（几十毫秒）与 UI 更新 |
| 防重入 | 无 | `_busy` 锁 + 按钮禁用 + 4 秒超时兜底 |
| 观察者 | 每次打开 sheet 都 `addObserver`，取消路径可能漏删 | 不再使用文本变化通知 |
| Darwin 回环 | `save` 发通知 → 同进程立刻回环 → 在 `save` 调用栈里重入 `reload` | `QKMHandleNewCodes` 一律异步到主线程；本进程内的变更不再重复弹横幅 |
| 构建脚本 | `control` 用「备份→覆盖→trap 恢复」，被 Ctrl-C 打断就残留成 roothide 版本 | 固定 `control.rootless` / `control.roothide` 两份源文件，每次构建开头无条件写对；收尾恢复无根版 |

> 需要手敲文字的场合请用**桌面 App**（普通 App 进程，键盘完全安全）。
> 悬浮窗内已禁用系统键盘，这是刻意的取舍 —— 桌面可用性优先于输入便利。

### 3.1.4 的面板交互

```text
取件码页
  [ 全部 | 待取 | 已取 ]                ← 筛选，不用键盘
  [ ＋ 从剪贴板添加短信 / 通知 ]          ← 唯一添加入口
  清单：点一下复制 · 左滑已取/删除 · 超 24h 高亮
  → 点「＋」后弹只读预览：识别到几个码 / 归类哪家 → 「收录」
     可「重新读取剪贴板」「复制识别码」
设置页
  总开关 / 悬浮球 / 自动抓码 / 横幅        开关
  悬浮球透明度                            滑杆
  保留天数                                步进器（1~30 天）
  自定义抓码关键词                        chip 点选删除 + 用剪贴板内容添加
```

## 3.1.2 已包含

| # | 问题 | 处理 |
|---|---|---|
| 1 | **桌面 App 点开秒退** | App 之前只编 `arm64`，却签了 `platform-application`（平台二进制）。A12+ / arm64e 设备（iPhone14,3）上 AMFI 会拒绝加载。`build_app.sh` 改为 `arm64 + arm64e` 双切片，两个切片都带 `platform-application` / `no-sandbox` / `no-container` |
| 2 | 闪退原因看不到 | `app/main.m` 加分阶段启动日志 `app_launch.log`、信号/异常捕获 `app_crash.log`，全部写到 USB 可读的 `Downloads/QujianKuaiMa` |
| 3 | **真实通知一条没抓到** | 3.1.1 硬编码 hook 两个 `publishBulletin` 方法，真机日志 `(3=0 2=1)` 说明 3 参版本不存在。3.1.2 改为运行时枚举 `BBServer`（含父类）全部 `publish*`，按参数个数 4/5/6 适配 |
| 4 | 抓码链路无法验证 | 每条通知写「通知到达 #N」诊断日志；新增 `__STATUS__` / `__BBDUMP__` / `__NOTIFY__<正文>` |
| 5 | 「下次直接安装好」 | `__INSTALL__` USB 自安装通道 |

## 安装通道：真机实测结论与替代方案

用户要求「ssh 链接我手机下次直接安装好」。在这台 iPhone14,3 / iOS 16.3.1
（Dopamine rootless）上逐项实测：

- USB 隧道端口 `22 / 2222 / 44 / 4444 / 10022 / 8022 / 1337` **全部 refused**，
  WiFi 侧只有 `24021/24022/54812/54813/62078` 且都不是 SSH —— 设备上**没有跑 sshd**；
- `com.apple.afc2` 服务不存在，普通 AFC 只能在 `/var/mobile/Media` 里读写。
  列目录可用 `/Downloads/../../../..` 越到 `/var/jb`（能读到 Sileo.app、
  DynamicLibraries、dpkg 目录），但 `FILE_OPEN` / `GET_FILE_INFO` 一律被拒，
  **无法直接写文件进越狱根目录**；
- `Developer DDI` 挂载失败：本机 Xcode 14.3.1 只有 16.4 DDI，
  `MountImage` 返回 `MissingImagePath / Disk image is missing`，
  iOS 16.3.1 需要个性化 Cryptex 镜像，`debugserver` 因此不可用。

**结论：现在没法凭空 SSH 进去，也没法从 Mac 直接 `dpkg -i`。** 因此做了等价替代：

```text
Mac 推 deb → AFC 写 __INSTALL__ → 已装的 3.1.2+：
  · SpringBoard uid==0  → 后台直接 dpkg -i
  · SpringBoard uid!=0  → 写 install.cmd 并拉起 /var/jb/Applications 下的桌面 App
                          （以 root 运行），由 App 执行 dpkg -i
  → 输出写 install.txt，postinst 自动 Respring
```

- **首次装上新版本只需一次点击**：在 Sileo / Filza 里打开
  `/Downloads/qujiankuaima_update.deb`。这不是终端命令。
- 装上新版本之后，以后任何新版 Mac 侧一条命令就能装完，**手机上零操作、也不需要 SSH**。

## USB 工具

```bash
python3 tools/qkm_install.py push      # 推 3.1.4 包 + 清理旧 deb / DDI 残留
python3 tools/qkm_install.py install   # 推包 → 试 USB SSH 直装 → 写 __INSTALL__
python3 tools/qkm_install.py verify    # __STATUS__ / __BBDUMP__ / __NOTIFY__ + 读全部日志
python3 tools/qkm_install.py watch 900 # 等 3.1.4 装好后自动验证
python3 tools/qkm_install.py ssh       # 只试 SSH 直装

python3 tools/qkm_debug.py info        # 设备信息 / App 注册 / 主屏图标
python3 tools/qkm_debug.py raw "__STATUS__"        # 发任意调试指令
python3 tools/qkm_debug.py sms "短信全文"           # 现场解析一条短信
python3 tools/qkm_debug.py result      # 读回 result.txt / status.txt
python3 tools/qkm_rescue.py 1200       # SpringBoard 卡死时的 USB 自动恢复
```

调试指令（写进 `/Downloads/QujianKuaiMa/cmd.txt`，SpringBoard 每 8 秒轮询）：

| 指令 | 作用 |
|---|---|
| `__STATUS__` | 版本、注入、钩子数、通知到达累计、进程 uid、记录清单、偏好开关 |
| `__BBDUMP__` | 重新枚举 `BBServer publish*`，回写方法签名清单与已装钩子 |
| `__NOTIFY__<正文>` | 模拟一条通知走完整「钩子 → 后台取串 → 主线程解析 → plist → 角标」链路 |
| `__INSTALL__[deb绝对路径]` | 自安装（默认 `/var/mobile/Media/Downloads/qujiankuaima_update.deb`） |
| 其它任意文本 | 当一条短信全文解析入库 |

日志：`status.txt`（插件运行）、`result.txt`（指令回执）、`install.txt`（自安装输出）、
`app_launch.log` / `app_crash.log`（桌面 App）、`codes.plist`（本机取件码）。

## 本机测试

```bash
bash tests/run_tests.sh     # macOS 上直接编译真实 QKMParser/QKMStore 跑 29 项断言
bash build_app.sh           # 桌面 App（arm64 + arm64e）
bash build.sh               # 无根 3.1.4（arm64 + arm64e 双切片）
bash build.sh roothide      # 隐根 3.1.4（arm64e）
```

## 功能

- **抓码**：`取件码 / 取餐码 / 取货码 / 提货码 / 货架号 3-2-1056 / 格口号 / 凭 XXXX 取件`
  + 自定义关键词；全角数字、中文破折号归一化；排除 11 位手机号。
- **归类**：菜鸟驿站、丰巢、欢猫驿站、妈妈驿站、兔喜、快宝、多多驿站、速递易、近邻宝、
  中通/圆通/申通/韵达/极兔/顺丰/京东物流/中国邮政、美团/饿了么；分 驿站 / 快递柜 / 快递 / 外卖。
- **桌面悬浮球**：待取角标、透明度可调、可拖动，点开是内置三段面板。
- **清单**：点一下复制、左滑已取 / 删除、全部/待取/已取筛选、超 24h 高亮、
  剪贴板添加（只读预览 + 识别结果）、新码横幅。
- **设置**：总开关、抓码、横幅、悬浮球、保留天数、透明度、自定义关键词、九个入口链接。
- **数据**：只写本机 `codes.plist`，不联网、不上传；原文全文保留在记录里可回看。

## 目录结构

```
Makefile / build.sh / build_app.sh   构建（App 用 xcrun clang + ldid 签名）
control.rootless / control.roothide 两份包元数据源，构建时按 scheme 复制成 control
QKMConfig.h/.m                      九个入口、偏好、共享路径、状态日志、安全模式/看门狗
QKMParser.h/.m                      正则抓码 + 归类 + 归一化去重
QKMStore.h/.m                       plist 存储（写入失败会写状态日志）
QKMOverlay.h/.m                     独立置顶穿透窗口（防递归 + 10 秒低频自检）
QKMBubble.h/.m / QKMPanel.h/.m      悬浮球 + 角标 + 内置面板（3.1.4：零键盘 + 后台剪贴板）
Tweak.m                             极轻 constructor + 延迟 bootstrap + BBServer runtime 枚举
app/                                三 Tab 桌面 App（查件 / 取件码 / 自检）+ 自安装
tests/                              macOS 本机单元测试
tools/                              USB 真机调试 / 自动恢复 / 一键安装
layout/DEBIAN/postinst              uicache + 权限 + 清 safe.txt + Respring，全静默
layout/Library/PreferenceLoader/     iOS 设置页
```

## 关键实现决定

- **双架构**：Theos 官方要求注入 arm64e 平台二进制必须用 arm64e 切片；桌面 App 同理，
  因为签了 `platform-application`。无根包与 App 都是 fat `arm64 + arm64e`。
- **不链接 CydiaSubstrate**：`constructor` + `objc/runtime` swizzle，少一层加载失败点。
- **系统通知先投递**：钩子永远先调原 IMP，解析放后台、入库回主线程；绝不改变系统行为。
- **跨进程数据**：App 与 SpringBoard 读写同一份 `codes.plist`；App 用 `no-sandbox` 签名；
  改动通过 Darwin 通知同步。
- **启动优先**：constructor 零 I/O、钩子延迟安装、`safe.txt` 紧急降级 + `boot.txt` 看门狗。
- **SpringBoard 内不碰键盘、不碰剪贴板 IPC**：这两件事的宿主都是 SpringBoard 自己，
  在插件里同步调用就是自锁。3.1.4 把两者都挪出主线程 / 挪出进程。

## 已知限制 / 当前状态

- 真机当前装的是 **3.1.1**。3.1.1 已确认：悬浮球挂载成功、
  `BBServer 抓码钩子已安装 (3=0 2=1)`；USB 调试通道投递的测试短信能完整解析
  （`884217` + 货架号 `3-2-1056` → 归类韵达快递 → 落盘 plist → 待取 3 条）。
  **但那是强制注入模拟解析，不是真实通知钩子抓的。**
- **3.1.1 的悬浮窗粘仍是危险动作**（就是本版要修的问题）。在装上 3.1.4 之前，
  请改用桌面 App 的「取件码」Tab 添加，不要在悬浮窗里粘贴。
- 3.1.2 / 3.1.4 的 BBServer 枚举、诊断日志、桌面 App 双架构、USB 自安装
  **都还没在真机装过**，必须装上后用 `qkm_install.py verify` 回读确认。
- 真实短信验证需要用户实际收到一条短信（或 Mac 侧 `__NOTIFY__` 模拟），
  看 `status.txt` 里有没有「通知到达」以及 `codes.plist` 是否新增。
- 设备没有 sshd / afc2 / 可用 DDI，SSH 直装暂时不可用；已用 USB 自安装通道替代。
- 各厂商「身份码 / 待取包裹」深链不公开且随版本变化，默认只填 App 首页 scheme，
  完整深链可在设置里自定义。
