//
//  CACIconThemeView.m
//  CallAssistStatusBar v2
//
//  ★ 复刻原版「状态栏图标」功能（theme 素材重绘版）。
//
//  素材目录（themePath，默认 CACPrefs.bundle/theme）：
//    Cellular/Black_Cellular_<0..4>.png   主卡信号
//    Cellular2/Black_Cellular_<0..4>.png  副卡信号
//    Wifi/Black_Wifi_<0..3>.png           WiFi 强度
//    DataNetWork/<3G|4G|5G|E|EDGE|LTE>.png 数据图标
//    System/<Name>.png                    系统图标（蓝牙/VPN/定位/静音…）
//    Battery/Black_BatteryDrainingBG.png  电池框
//    Battery/Black_BatteryDrainingInsides_<0..100>.png  放电填充
//    Battery/Color_BatteryChargingInsides_<0..100>.png  充电填充
//
//  数据来源（全部防御性 KVC，拿不到就保持上一次/隐藏）：
//    · 电池：UIDevice.batteryLevel/batteryState
//    · 信号/数据/WiFi/蓝牙耳机：_UIStatusBar 的 `data` 属性
//
//  本视图只负责「画」，藏系统原图标交给 CACIconFilter 的关键字映射。

#import "CACIconThemeView.h"
#import "CACIconFilter.h"
#import "CACIconHub.h"      // ★ v0.9.17：图标定义 / 状态判定 / 布局的唯一真源
#import "CACProbe.h"        // ★ v0.9.28：系统功能状态探针（蓝牙 / 闹钟 / 耳机 / 音量…）
#import "CACPrefs.h"
#import "CACBattery.h"
#import "CACFloatingShared.h"   // ★ v0.9.87：CACNotificationCenterPresented（下拉通知中心判定）
#import <objc/message.h>
#import <math.h>
#import <dlfcn.h>          // ★ v0.9.21：dladdr —— 由 dylib 自身路径反推越狱根目录
#import <unistd.h>         // ★ v0.9.26：getprogname —— 判断是否在 SpringBoard 进程里
#import <string.h>         // ★ v0.9.26：strcmp

// 定义表最多敢缓存多少个探针（定义表比这还长就直接放弃探针，退回老口径 —— 不会画错）。
// ★ 必须放在 @implementation 之前：ivar 数组 `_probes[kCACMaxProbes]` 要按它定长。
#define kCACMaxProbes 64

// ★ v0.9.70：音量图标「彩色档」的颜色 —— 直接取定义表里 volume 那一行（单一真源）
static inline uint32_t CACVolumeColorHexValue(void) {
    const CACIconDef *d = CACIconDefForIdent(@"volume");
    return d ? d->color : 0x64D2FF;
}

@implementation CACIconThemeView {
    // ── 主题 ──
    NSString *_themePath;          // themePath（**已解析**：自动识别越狱根目录，见 cacResolveThemePath）
    BOOL      _themePathUsable;    // 解析出来的目录是否真的存在（不存在 = 素材全加载不了）
    NSString *_themePathNote;      // 解析过程的人话说明（进诊断文件，出问题时一眼看出选错了哪个）

    // ── 系统图标区 ──
    BOOL      _showSysIcons;       // isShowSystemicon（整条彩色图标条的总开关）
    BOOL      _sysLockHidden;      // isShowSystemiconLock 锁屏隐藏
    BOOL      _sysDebugBorder;     // isShowIconLableBorder
    BOOL      _sysIconColor;       // iconColorful → 彩色图标（每个图标一个颜色）
    UIColor  *_sysFgColor;         // ★ 非彩色时（随系统）的图标颜色；每帧从状态栏本身取，见 cacStatusBarForegroundColor:
    BOOL      _iconFollowSystem;   // iconFollowSystem：跟随系统状态自动显隐（默认 YES，见 v0.9.24）
    BOOL      _showHeadphonePower;
    BOOL      _showVolumeValue;    // ★ v0.9.26：音量图标后面跟「当前音量数值」
    // ★ v0.9.70：数值只在「音量图标本身也开着」时才显示 —— 否则会孤零零挂在最后一个图标后面
    BOOL      _showVolumeIcon;     // isShowSystemVolume
    NSInteger _liveVolPct;         // 音量变化通知里带的最新音量（-1 = 还没有）
    double    _liveVolTime;        // 上面这个值的时间戳（CFAbsoluteTimeGetCurrent）
    BOOL      _volRefreshPending;  // 合并连续的音量变化 → 只整体重绘一次
    BOOL      _volObserverInstalled;
    BOOL      _showIconInControlCenter; // ★ v0.9.26：下拉控制中心时是否仍展示图标
    CGFloat   _iconTextSize;       // iconTextSize 耳机电量字号
    CGFloat   _iconOriginY, _iconOriginX;
    CGFloat   _iconBarHeight;      // iconBarHeight 图标高度（pt）
    CGFloat   _iconGap;            // iconGap 图标间距
    CGFloat   _iconSmallScale;     // ★ v0.9.22 iconSmallScale 小图标（闹钟 / 静音 / 锁定…）高度倍率
    BOOL      _iconAvoidNotch;     // iconAvoidNotch 中间区域避让刘海
    NSInteger _iconAlign;          // iconAligneStyle 1左 2中 3右（展示区域）
    NSInteger _iconAlignV;         // iconAlignV 0顶 1中 2底（垂直锚点，v0.9.18）
    CGFloat   _iconScale;          // iconSize 整体倍率
    CGRect    _notchRect;          // 缓存：本帧状态栏实测刘海矩形（v0.9.22：由尺寸升级成矩形）
    CGFloat   _sysLeftInset;       // ★ v0.9.22：系统原图标实测的**左内缩**（0 = 没测到）
    CGFloat   _sysRightInset;      // ★ v0.9.22：系统原图标实测的**右内缩**（0 = 没测到）

    // ── 信号（主卡）──
    BOOL      _showSignal, _signalColor;
    CGFloat   _sigX, _sigY, _sigSize;

    // ── 副卡 ──
    BOOL      _showSecondary;
    CGFloat   _secX, _secY, _secSize;

    // ── 数据图标 ──
    BOOL      _showData, _dataColor;
    CGFloat   _dataX, _dataY, _dataSize, _ccOffset;

    // ── WiFi ──
    BOOL      _showWifi, _wifiColor;
    CGFloat   _wifiX, _wifiY, _wifiSize;

    // ── 电池图标 ──
    BOOL      _showBatteryIcon, _showPct, _batteryExChange;
    NSInteger _batteryStyle;       // BatteryStyleImage 1=1x 2=2x 3=3x
    BOOL      _showBatteryText, _batteryTextBFH;
    BOOL      _batteryFrameDeep;   // isShowYSBTBorder 电池框加深
    // ── ★ v0.9.69：「通用电池功能」组接入**系统电池图标** ──
    //   这组键此前只接在 CACOverlayView 的「电池数字」文本上，没开数字显示就整个不生效；
    //   现在系统电池图标（cacBatteryBarImage）也按同一套口径响应，默认（显示电池图标
    //   开着）即生效。overlay 侧的老接线保留不动，两路各自生效、互不影响。
    BOOL      _batteryFillOn;       // isBattteryFilling 电池自定义颜色
    UIColor  *_batteryFillColor;    // FillingColor 电池填充颜色
    CGFloat   _batteryFillAlpha;    // FillingAlpha 填充颜色透明度
    BOOL      _batteryBreatheOn;    // isShowBreathe 充电呼吸显示
    UIColor  *_batteryBreatheColor; // breatheColor 充电呼吸颜色
    CGFloat   _batteryBreatheSpeed; // breatheSpeed 充电呼吸速度
    BOOL      _batteryBreatheAnim;  // 呼吸动画是否进行中（去重，避免每帧重启）
    BOOL      _batteryLowColorOn;   // BatteryLowColor 低电量变色开关（默认开）
    NSInteger _batteryLowThreshold; // BatteryLowThreshold 低电量阈值（默认 20）
    UIColor  *_batteryLowColor;     // BatteryLowColorHex 低电量颜色（默认红）
    BOOL      _batteryLowKeep;      // isLongPower 始终保持电量低
    BOOL      _batteryLowNoColor;   // isShowPowerColor 不显示低电量颜色
    BOOL      _batteryLowSkipChg;   // isCDNotLongPower 充电时不激活
    __weak UIImageView *_batteryBarIconView;   // 图标条里的电池 imageView（呼吸动画目标）
    CGFloat   _batteryTextSize;
    CGFloat   _pctTop, _pctLeft, _pctSize;
    CGFloat   _batteryX, _batteryY, _batterySize;

    // 子视图
    UIImageView *_signalView;
    UIImageView *_secondaryView;
    UIImageView *_dataView;
    UIImageView *_wifiView;
    UIImageView *_batteryBGView;
    UIImageView *_batteryFillView;
    UILabel     *_batteryPctLabel;
    UILabel     *_batteryTextLabel;
    UILabel     *_headphonePowerLabel;
    UILabel     *_volumeValueLabel;                 // ★ v0.9.26：音量图标后的当前音量数值
    NSMutableArray<UIImageView *> *_sysIconViews;   // 系统图标 imageView 池
    NSMutableArray<NSNumber *>    *_sysIconDefIdx;  // ★ v0.9.22：本帧每个槽位对应**哪条定义**
                                                    //   （小图标倍率要靠它查 small 列，
                                                    //    下标的顺序必须与 _sysIconViews 一一对应）

    // 上次状态（避免重复刷新）
    NSInteger _lastBars, _lastWifiBars, _lastBattery, _lastSecondary;
    BOOL      _lastCharging, _lastPctVisible;
    NSString *_lastDataType, *_lastThemePath;

    NSInteger _fontScale;          // 2/3x 素材后缀

    // 图标条诊断（见 cacMaybeDumpIconDiag，只在「显示调试边框」打开时工作）
    NSTimeInterval _lastIconDiagDump;
    NSString      *_lastIconDiagText;
    // ★ v0.9.23：诊断文本从「文件级静态」改成**实例变量**。
    //   多宿主之后一个进程里同时存在好几套图标条（桌面 / 各 App 场景 / 文件夹层级各一套），
    //   用静态变量会被后写的那一套覆盖 → 真正想排查的那一套的决策表反而丢了。
    NSString      *_iconDiag;
    // ★ v0.9.76：本视图**本帧真正画出来**的 ident（逗号串，诊断用）。
    //   和 CACIconFilter 的「全局并集」分开记：多宿主时两者本来就可以不同，
    //   混在一起看会得出「日志说画了 rotlock、屏幕上却是音量」这种互相矛盾的结论。
    NSString      *_lastDrawn;
    BOOL           _sysTreeDump;    // isShowTimeLableBorder：树 dump 开关（同时打开图标决策表）
    // ★ v0.9.87：本帧是否处于「下拉通知中心」。为 YES 时**不画小图标**（闹钟 / 蓝牙 / 音量…）——
    //   通知中心那一层有自己的状态栏，我们再叠一行系统小图标既重复又挡内容。
    //   信号 / WiFi / 电池这些主图标不动（它们是状态栏的基本信息）。
    BOOL           _inNC;

    // ★ v0.9.28：本帧各图标的「系统功能状态探针」（1 在用 / 0 不在用 / -1 未知，见 CACProbe.h）
    int8_t        _probes[kCACMaxProbes];
    BOOL          _probesValid;

    // ★ v0.9.28：耳机电量 / 音量数值 —— 「本帧想不想显示」+ 「读数从哪来」（进诊断）
    BOOL          _wantHpValue, _wantVolValue;
    NSString     *_hpValueSrc, *_volValueSrc;
    // ★ v0.9.74：上一拍从系统读到的音量（-1 = 还没读过）。
    //   只有「读数变了」才采信 —— 用来挡住 AVAudioSession 的旧缓存把实时值盖回去。
    NSInteger     _lastVolProbe;
    __weak UIView *_lastStatusBar;     // ★ v0.9.70：最近一次绘制的宿主（音量变化即时重绘用）
}

// 图标关键字 → System 素材名（主题素材命名）
// 图标标识 → System 素材名 / 默认彩色 的映射**已迁到 CACIconHub.h**（单一真源）。
// 这里只保留一个取色小工具：把定义表里的 0xRRGGBB 变成 UIColor。
static UIColor *CACColorFromHex(uint32_t rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}

// 颜色的字符串指纹（进程序化图标的缓存键 —— 颜色变了必须重画，
// 否则「彩色 ⇄ 随系统」一切换就会拿到上一档缓存的旧颜色）。
static NSString *cacColorKey(UIColor *c) {
    if (![c isKindOfClass:[UIColor class]]) return @"x";
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if ([c getRed:&r green:&g blue:&b alpha:&a]) {
        return [NSString stringWithFormat:@"%02X%02X%02X",
                (unsigned)lround(r * 255.0), (unsigned)lround(g * 255.0), (unsigned)lround(b * 255.0)];
    }
    CGFloat w = 0;
    if ([c getWhite:&w alpha:&a]) {
        unsigned v = (unsigned)lround(w * 255.0);
        return [NSString stringWithFormat:@"%02X%02X%02X", v, v, v];
    }
    return @"x";
}

// 图标的「名义绘制高度」：程序化图标（电池 / 温度）按它画，SF Symbol 兜底图也按它取字号。
// 实际显示尺寸由布局决定（= 图标高度 × 缩放），这里画大一点再被 AspectFit 缩下去，
// 边缘才不会发虚。定义放在文件前面是因为 cacSystemIconImage: 也要用到它。
static const CGFloat kCACProcIconH = 30.0;

// （`kCACMaxProbes` 已在文件顶部的 @implementation 之前定义 —— ivar 定长要用它）

// ★ v0.9.28：本帧的「系统功能状态探针」结果（每个图标定义一个三态，见 CACProbe.h）。
//   为什么要缓存：探针要走 KVC / 问系统单例，虽然都不重，但 cacTick 最快 0.5s 一拍；
//   而这几项（蓝牙连接 / 闹钟 / 方向锁 / VPN / 音频路由 / 音量）**变化频率远低于帧率**，
//   0.5s 取一次足够。key 带上定义表长度：将来加图标时不会读到短的旧数组。
static void CACProbesFillCached(int8_t *out, size_t n) {
    static int8_t cache[kCACMaxProbes];
    static size_t cacheN = 0;
    static NSTimeInterval last = 0;
    if (!out || n == 0 || n > kCACMaxProbes) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (cacheN == n && (now - last) < 0.5) {
        memcpy(out, cache, n);
        return;
    }
    CACProbesFill(out, n);
    memcpy(cache, out, n);
    cacheN = n;
    last = now;
}

static NSString *const kCACIconDiagPathFmt =
    @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.icons-%@.txt";

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;
        _lastBars = _lastWifiBars = _lastBattery = _lastSecondary = -1;
        _lastDataType = @"";
        _fontScale = 1;
        _sysIconViews = [NSMutableArray array];
        _sysIconDefIdx = [NSMutableArray array];   // ★ v0.9.22：每槽位对应哪条定义（小图标倍率用）

        _signalView   = [self cacMakeImageView];
        _secondaryView = [self cacMakeImageView];
        _dataView     = [self cacMakeImageView];
        _wifiView     = [self cacMakeImageView];
        _batteryBGView  = [self cacMakeImageView];
        _batteryFillView = [self cacMakeImageView];
        _batteryPctLabel = [self cacMakeLabel];
        _batteryTextLabel = [self cacMakeLabel];
        _headphonePowerLabel = [self cacMakeLabel];
        _volumeValueLabel    = [self cacMakeLabel];

        [self reloadFromPrefs];
        // ★ v0.9.70：系统音量一变就即时刷新（不再等下一拍 tick）
        [self cacInstallVolumeObserver];
    }
    return self;
}

- (void)dealloc {
    // ★ v0.9.70：音量通知是「无 object 过滤」的全局监听，必须摘干净
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIImageView *)cacMakeImageView {
    UIImageView *iv = [UIImageView new];
    iv.userInteractionEnabled = NO;
    iv.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:iv];
    return iv;
}

- (UILabel *)cacMakeLabel {
    UILabel *lb = [UILabel new];
    lb.userInteractionEnabled = NO;
    lb.backgroundColor = [UIColor clearColor];
    lb.textAlignment = NSTextAlignmentCenter;
    // ★ v0.9.89：音量 / 耳机的「50%」是**塞进图标行槽位里**画的，而整行在
    //   「图标太多 / 数值太长」时会按 CACIconBarFrames 的规则**等比缩小**（barH 变小）。
    //   槽位随之变窄，但标签的文字宽度是 sizeToFit 出来的固定值 ——
    //   宽度一超出槽位，那个「%」就会压到**下一个图标**上（用户看到的「重叠显示 % 号」）。
    //   这里把「放不下就缩字号」的能力打开，布局层再把 frame 夹到槽位宽度内，
    //   两道一起保证文字绝不会越界。
    lb.numberOfLines = 1;
    lb.adjustsFontSizeToFitWidth = YES;
    lb.minimumScaleFactor = 0.55;          // 和布局层的「太窄就不画」阈值保持一致
    lb.lineBreakMode = NSLineBreakByClipping;
    [self addSubview:lb];
    return lb;
}

#pragma mark - 偏好

- (void)reloadFromPrefs {
    // ★ v0.9.21：主题目录改成**自动解析**（见 cacResolveThemePath）。
    //   以前这里写死 /Library/PreferenceBundles/...（非 rootless 路径），
    //   而本包装在 /var/jb/... → 素材一个都读不到 → 所有素材类图标永远画不出来。
    [self cacResolveThemePath];

    // ★ v0.9.18：默认改成**开**。用户反复反馈「图标不显示」，而这条总开关原默认是关，
    //   没动过设置的人看到的其实是系统自带那批图标（还是黑的）→ 以为功能坏了。
    //   改默认不影响已显式设置过的用户（存量值优先）。
    _showSysIcons   = [CACPrefs boolForKey:@"isShowSystemicon"   def:YES];
    _sysLockHidden  = [CACPrefs boolForKey:@"isShowSystemiconLock" def:NO];
    _sysDebugBorder = [CACPrefs boolForKey:@"isShowIconLableBorder" def:NO];
    // ★ v0.9.76：树 dump 开关。打开它就该拿到**完整证据**（决策表 + 树），
    //   而不是两份文件各写一半 —— 用户上一轮就是把 tree 发过来、决策表还留在另一个文件里。
    _sysTreeDump    = [CACPrefs boolForKey:@"isShowTimeLableBorder" def:NO];
    // ★ v0.9.17：「显示图标主色调」→「彩色图标」。1 = 每个图标用自己的颜色渲染。
    // ★ v0.9.18：键名换成全新的 `iconColorful` —— 老键 isShowSystemIconColor 在更早的
    //   版本里默认是 NO（「主色调」是可选玩法），存量 NO 会让用户一直看到黑白图标，
    //   和「要求彩色」的诉求正好相反。新键没有存量值 → 默认就是彩色。
    _sysIconColor   = [CACPrefs boolForKey:@"iconColorful" def:YES];
    // ★ v0.9.20：「跟随系统状态自动显隐」——默认 **NO**。
    //   关（默认）= 用户在「显示图标」组里开着的图标**一定**画出来，
    //   不再要求「系统这一帧正好在用这个功能」。用户的原话是「显示闹钟图标开启，
    //   我顶部实际没看到闹钟图标」——问题就出在旧逻辑拿系统 entry 判「在不在用」。
    //   开 = 回到旧行为（只有系统在用的才画），给「要跟系统一致」的人。
    _iconFollowSystem = [CACPrefs boolForKey:@"iconFollowSystem" def:YES];
    // ★ v0.9.26：耳机 / 音量数值。
    // ★ v0.9.89：**耳机电池默认改成「不显示」，与设置页的开关默认值对齐**。
    //   设置页里「耳机电池显示」的 default 一直是 NO，而这里读的是 def:YES ——
    //   没动过这个开关的人（偏好里根本没有这个键）会看到「开关是关的，状态栏却多了个 %」。
    //   那条多做出来的 % 正是用户说的「重叠显示 % 号」的一半来源：
    //   音量图标一开，行里同时出现「音量 %」和「耳机 %」两个读数。
    //   现在以**设置页为准**（这也是唯一用户看得见的真相），要显示就自己打开。
    _showHeadphonePower = [CACPrefs boolForKey:@"isShowHeadphonePower" def:NO];
    _showVolumeValue    = [CACPrefs boolForKey:@"isShowSystemVolumeValue" def:YES];
    _showVolumeIcon     = [CACPrefs boolForKey:@"isShowSystemVolume"      def:NO];
    _liveVolPct         = -1;      // 重新读偏好时作废旧读数（下一帧从探针/状态栏重新取）
    _lastVolProbe       = -1;      // ★ v0.9.74：上一拍的系统读数也一并作废
    // ★ v0.9.26：下拉控制中心是否仍展示图标（默认展示，行为与旧版一致，开了才藏）
    _showIconInControlCenter = [CACPrefs boolForKey:@"isShowIconInControlCenter" def:YES];
    _iconTextSize = [CACPrefs floatForKey:@"iconTextSize" def:8];

    // 布局：上/下、左/右、高度、间距、总缩放、展示区域、刘海避让
    _iconOriginY   = [CACPrefs floatForKey:@"iconOriginY"  def:0];
    _iconOriginX   = [CACPrefs floatForKey:@"iconOriginX"  def:0];
    _iconBarHeight = [CACPrefs floatForKey:@"iconBarHeight" def:15];
    _iconGap       = [CACPrefs floatForKey:@"iconGap"      def:4];
    // ★ v0.9.22 小图标（闹钟 / 静音 / 锁定 / 蓝牙 / 定位 / VPN / 专注 / 耳机 / 音量）
    //   的高度倍率。用户原话：「小图标如闹钟、耳机电量图标小一些」——
    //   这些指示类图标在原版状态栏里本来就比 电量 / 温度 小一圈。
    //   取 1.0 即回退成「全部一样大」（老行为）。
    _iconSmallScale = CACSmallScaleClamp([CACPrefs floatForKey:@"iconSmallScale" def:0.78]);
    _iconAvoidNotch= [CACPrefs boolForKey:@"iconAvoidNotch" def:YES];
    _iconAlign     = [CACPrefs intForKey:@"iconAligneStyle" def:1];   // 默认「左侧」
    if (_iconAlign < 1 || _iconAlign > 3) _iconAlign = 1;
    // 垂直锚点：默认 0 = 贴顶（用户要求「图标都要在最上面展示」）
    _iconAlignV    = [CACPrefs intForKey:@"iconAlignV" def:0];
    if (_iconAlignV < 0 || _iconAlignV > 2) _iconAlignV = 0;

    // 老键 iconSize 以前是「20pt × 0.25 = 5pt」这套乘法里的倍率（默认 0.25），
    // 现在高度由 iconBarHeight 直接给，iconSize 只当整体倍率。
    // 存量用户的 0.25 会让图标变成 3.75pt（几乎看不见）→ 小于 0.5 一律当 1.0。
    _iconScale     = [CACPrefs floatForKey:@"iconSize" def:1.0];
    if (!(_iconScale > 0.5)) _iconScale = 1.0;
    if (_iconScale > 3.0) _iconScale = 3.0;

    _showSignal  = [CACPrefs boolForKey:@"isShowSignal"  def:NO];
    _signalColor = [CACPrefs boolForKey:@"isShowSignalColor" def:NO];
    _sigX = [CACPrefs floatForKey:@"signalIconOriginX" def:0];
    _sigY = [CACPrefs floatForKey:@"signalIconOriginY" def:0];
    _sigSize = [CACPrefs floatForKey:@"signalIconSize" def:1.0];
    if (_sigSize <= 0) _sigSize = 1.0;

    _showSecondary = [CACPrefs boolForKey:@"isShowSecondaryCard" def:NO];
    _secX = [CACPrefs floatForKey:@"SecondaryCardIconOriginX" def:0];
    _secY = [CACPrefs floatForKey:@"SecondaryCardIconOriginY" def:0];
    _secSize = [CACPrefs floatForKey:@"secondaryCardIconSize" def:1.0];
    if (_secSize <= 0) _secSize = 1.0;

    _showData  = [CACPrefs boolForKey:@"isShowDataNetWork"  def:NO];
    _dataColor = [CACPrefs boolForKey:@"isShowDataNetWorkColor" def:NO];
    _dataX = [CACPrefs floatForKey:@"DataNetWorkIconOriginX" def:0];
    _dataY = [CACPrefs floatForKey:@"DataNetWorkIconOriginY" def:0];
    _ccOffset = [CACPrefs floatForKey:@"controlCenterOffset" def:0];
    _dataSize = [CACPrefs floatForKey:@"DataNetWorkIconSize" def:0.35];
    if (_dataSize <= 0) _dataSize = 0.35;

    _showWifi  = [CACPrefs boolForKey:@"isShowSignalWIFI"  def:NO];
    _wifiColor = [CACPrefs boolForKey:@"isShowSignalWIFIColor" def:NO];
    _wifiX = [CACPrefs floatForKey:@"wifiIconOriginX" def:0];
    _wifiY = [CACPrefs floatForKey:@"wifiIconOriginY" def:0];
    _wifiSize = [CACPrefs floatForKey:@"wifiIconSize" def:1.0];
    if (_wifiSize <= 0) _wifiSize = 1.0;

    _showBatteryIcon  = [CACPrefs boolForKey:@"isShowBatteryicon" def:NO];
    _showPct = [CACPrefs boolForKey:@"isShowBatteryiconPercentage" def:NO];
    _batteryExChange = [CACPrefs boolForKey:@"isShowBatteryExChange" def:NO];
    _batteryStyle = [CACPrefs intForKey:@"BatteryStyleImage" def:1];
    _showBatteryText  = [CACPrefs boolForKey:@"isShowBatteryText" def:NO];
    _batteryTextBFH   = [CACPrefs boolForKey:@"isShowBatteryTextBFH" def:NO];
    _batteryFrameDeep = [CACPrefs boolForKey:@"isShowYSBTBorder" def:NO];

    // ★ v0.9.69：「通用电池功能」组（电池页 items 35-48）—— 系统电池图标也响应
    _batteryFillOn    = [CACPrefs boolForKey:@"isBattteryFilling" def:NO];
    _batteryFillColor = [CACPrefs colorForKey:@"FillingColor"
                                         def:[UIColor colorWithRed:0.937 green:0.357 blue:0.612 alpha:1.0]];
    _batteryFillAlpha = [CACPrefs floatForKey:@"FillingAlpha" def:1.0];
    if (_batteryFillAlpha < 0.05) _batteryFillAlpha = 0.05;
    if (_batteryFillAlpha > 1.0)  _batteryFillAlpha = 1.0;
    _batteryBreatheOn    = [CACPrefs boolForKey:@"isShowBreathe" def:NO];
    _batteryBreatheColor = [CACPrefs colorForKey:@"breatheColor"
                                            def:[UIColor colorWithRed:0.035 green:0.859 blue:0.267 alpha:1.0]];
    _batteryBreatheSpeed = [CACPrefs floatForKey:@"breatheSpeed" def:1.4];
    if (_batteryBreatheSpeed < 0.1) _batteryBreatheSpeed = 1.4;
    // 低电量变色三件套（与 overlay 侧同键同默认；此前面板上没有这三个开关，v0.9.69 补上）
    _batteryLowColorOn   = [CACPrefs boolForKey:@"BatteryLowColor"    def:YES];
    _batteryLowThreshold = [CACPrefs intForKey:@"BatteryLowThreshold" def:20];
    if (_batteryLowThreshold < 1)   _batteryLowThreshold = 1;
    if (_batteryLowThreshold > 99)  _batteryLowThreshold = 99;
    _batteryLowColor     = [CACPrefs colorForKey:@"BatteryLowColorHex"
                                            def:[UIColor colorWithRed:1.0 green:0.231 blue:0.188 alpha:1.0]];
    _batteryLowKeep      = [CACPrefs boolForKey:@"isLongPower"     def:NO];
    _batteryLowNoColor   = [CACPrefs boolForKey:@"isShowPowerColor" def:NO];
    _batteryLowSkipChg   = [CACPrefs boolForKey:@"isCDNotLongPower" def:NO];
    _batteryTextSize  = [CACPrefs floatForKey:@"isShowBatteryTextSize" def:13];
    _pctTop  = [CACPrefs floatForKey:@"iconPercentageTextTop" def:0];
    _pctLeft = [CACPrefs floatForKey:@"iconPercentageTextleft" def:8];
    _pctSize = [CACPrefs floatForKey:@"iconPercentageTextSize" def:10];
    _batteryX = [CACPrefs floatForKey:@"batteryIconOriginX" def:0];
    _batteryY = [CACPrefs floatForKey:@"batteryIconOriginY" def:0];
    _batterySize = [CACPrefs floatForKey:@"batteryIconSize" def:1.0];
    if (_batterySize <= 0) _batterySize = 1.0;

    _fontScale = (_batteryStyle >= 3) ? 3 : (_batteryStyle == 2 ? 2 : 1);

    // 主题路径变了就清掉缓存图片（重新按新路径加载）
    if (![_themePath isEqualToString:_lastThemePath]) {
        _lastThemePath = [_themePath copy];
        [self cacClearThemeCache];
    }

    [self setNeedsLayout];
}

- (void)cacClearThemeCache {
    // 简单实现：直接复位所有 imageView，图片文件缓存交给 UIImage
    _signalView.image = nil;
    _secondaryView.image = nil;
    _dataView.image = nil;
    _wifiView.image = nil;
    _batteryBGView.image = nil;
    _batteryFillView.image = nil;
    for (UIImageView *iv in _sysIconViews) { iv.image = nil; iv.hidden = YES; }
    _lastBars = _lastWifiBars = _lastBattery = _lastSecondary = -1;
}

#pragma mark - 素材读取

// 本 dylib 自己所在目录。用途：反推越狱根目录 ——
//   别人怎么改路径都逃不掉「dylib 一定在 <root>/Library/MobileSubstrate/DynamicLibraries/」。
static NSString *cacDylibDirectory(void) {
    Dl_info info;
    if (dladdr((const void *)&cacDylibDirectory, &info) && info.dli_fname) {
        NSString *p = [NSString stringWithUTF8String:info.dli_fname];
        if (p.length) return [p stringByDeletingLastPathComponent];
    }
    return nil;
}

// 这个候选目录「能不能用」：有 System/ 子目录（并且目录里确实有东西）就算能用。
// 探测用真文件系统 —— 纯函数做不到这点，所以候选表的生成交给 CACIconHub 的
// CACThemePathCandidates()（那部分可以在模拟器里断言），这里只负责「验货」。
- (BOOL)cacThemePathUsable:(NSString *)p {
    if (p.length == 0) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:p isDirectory:&isDir] || !isDir) return NO;

    // System/ 是我们的主题包里必定存在的子目录；顺带确认它下面有素材
    NSString *sys = [p stringByAppendingPathComponent:@"System"];
    if ([fm fileExistsAtPath:sys isDirectory:&isDir] && isDir) {
        NSArray *files = [fm contentsOfDirectoryAtPath:sys error:NULL];
        if (files.count > 0) return YES;
    }
    // 用户可能换了别的主题包（只有部分子目录）→ 只要目录非空就认
    NSArray *any = [fm contentsOfDirectoryAtPath:p error:NULL];
    return any.count > 0;
}

// ★ v0.9.21 的核心修复：把主题目录**解析成一个真的存在的路径**。
//
//   背景（本项目连着咬了三轮的那个 bug）：`themePath` 的默认值写死成
//     /Library/PreferenceBundles/CACPrefs.bundle/theme
//   这是**传统越狱**（rootful）的位置；而本包由 pack.sh 打成 rootless deb，
//   实际装在
//     /var/jb/Library/PreferenceBundles/CACPrefs.bundle/theme
//   设备上那个写死的目录根本不存在 → `cacThemeImage:` 永远 nil →
//   **凡是走素材的图标（闹钟 / 方向锁 / 静音 / 定位 / VPN / 蓝牙 / 耳机 / 音量）
//   一个都画不出来**，用户看到的就是「显示闹钟图标开着，左上角什么都没有」。
//   而它编译期无提示、模拟器也复现不了（模拟器里根本没有这个 bundle）。
//
//   现在的策略：按优先级逐个候选去「验货」，第一个真的存在的就是它；
//   全都不存在时退回第一个候选（保持旧行为），并把「路径不可用」写进诊断文件，
//   同时**每个图标改用 SF Symbol 兜底**（CACIconHub 表里的 symbol 列），
//   所以即便主题目录整个丢了，开关打开也一定有东西画出来。
- (void)cacResolveThemePath {
    NSString *user = [CACPrefs stringForKey:@"themePath" def:@""];
    NSArray<NSString *> *cands = CACThemePathCandidates(user, cacDylibDirectory());

    NSString *picked = nil;
    NSUInteger pickedIdx = 0;
    for (NSUInteger i = 0; i < cands.count; i++) {
        if ([self cacThemePathUsable:cands[i]]) { picked = cands[i]; pickedIdx = i; break; }
    }

    _themePathUsable = (picked != nil);
    if (!picked) picked = cands.firstObject ?: @"";
    _themePath = [picked copy];

    _themePathNote = [NSString stringWithFormat:@"%@（第 %lu 个候选%@）",
                      _themePath, (unsigned long)(pickedIdx + 1),
                      _themePathUsable ? @"，已确认存在" : @"，**目录不存在**"];
}

// 「彩色图标」关掉时的图标颜色（= 随系统）。
//
//   用户的原话：「彩色图标打开就显示彩色，不打开就随系统显示」。
//   所以非彩色档要的不是「素材自带的灰」，而是**和系统图标同一个颜色**：
//   深色状态栏 → 白、浅色状态栏 → 黑。
//
//   取值优先级（越高越权威）：
//     ① 状态栏自己的样式属性 `currentStyleAttributes.textColor`
//        —— 系统就是拿它画那一排图标的，最准，浅色壁纸/深色壁纸都能跟上；
//     ② windowScene.statusBarManager.statusBarStyle（公开 API，映射 LightContent/DarkContent）；
//     ③ traitCollection.userInterfaceStyle（暗色模式 → 白，浅色模式 → 黑）；
//     ④ 兜底：白（状态栏绝大多数时候是深底，白比黑安全得多）。
- (UIColor *)cacStatusBarForegroundColor:(UIView *)statusBar {
    // ① 状态栏的样式属性
    for (NSString *key in @[@"currentStyleAttributes", @"styleAttributes"]) {
        id attrs = nil;
        @try { attrs = [statusBar valueForKey:key]; } @catch (NSException *e) { attrs = nil; }
        if (!attrs) continue;
        for (NSString *ck in @[@"textColor", @"foregroundColor", @"iconColor"]) {
            id c = nil;
            @try { c = [attrs valueForKey:ck]; } @catch (NSException *e) { c = nil; }
            if ([c isKindOfClass:[UIColor class]] && CGColorGetAlpha([c CGColor]) > 0.05) {
                return (UIColor *)c;
            }
        }
    }

    // ② UIStatusBarManager.statusBarStyle（iOS 13+ 公开）
    @try {
        UIWindowScene *scene = (UIWindowScene *)statusBar.window.windowScene;
        UIStatusBarStyle st = scene.statusBarManager.statusBarStyle;
        if (st == UIStatusBarStyleLightContent) return [UIColor whiteColor];
        if (st == UIStatusBarStyleDarkContent)  return [UIColor blackColor];
    } @catch (NSException *e) {}

    // ③ 外观模式（深色 → 白，浅色 → 黑）
    @try {
        UIView *ref = statusBar ?: self;
        if (ref.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor whiteColor];
        }
        return [UIColor blackColor];
    } @catch (NSException *e) {}

    // ④ 兜底
    return [UIColor whiteColor];
}

// 拼路径；文件不存在返回 nil
- (UIImage *)cacThemeImage:(NSString *)folder name:(NSString *)name {
    if (folder.length == 0 || name.length == 0 || _themePath.length == 0) return nil;
    NSString *p = [_themePath stringByAppendingPathComponent:folder];
    p = [p stringByAppendingPathComponent:name];
    if (![[NSFileManager defaultManager] fileExistsAtPath:p]) return nil;
    return [UIImage imageWithContentsOfFile:p];
}

// 取色版优先，找不到退回黑白版，最后退回**裸名**。
//
// ★ 裸名这一档是 v0.9.17 修的关键 bug：System/ 目录里的素材叫 `Alarm.png` /
//   `VPN.png` / `RotationLock.png`（没有前缀），而这里以前只试
//   `Color_Alarm.png` → `Black_Alarm.png`，两个都不存在 → 返回 nil →
//   **闹钟 / 方向锁 / VPN / 静音 / 专注 / 蓝牙 / 耳机 的图标一个都画不出来**
//   （用户看到的就是「显示图标有的没有正确显示」）。
- (UIImage *)cacThemeImage:(NSString *)folder
                  baseName:(NSString *)base
                   colored:(BOOL)colored {
    if (colored) {
        UIImage *c = [self cacThemeImage:folder name:[@"Color_" stringByAppendingString:base]];
        if (c) return c;
    }
    UIImage *b = [self cacThemeImage:folder name:[@"Black_" stringByAppendingString:base]];
    if (b) return b;
    return [self cacThemeImage:folder name:base];
}

- (UIImage *)cacBatteryFillImage:(NSInteger)pct charging:(BOOL)charging {
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    NSString *base = [NSString stringWithFormat:@"%@Battery%@Insides_%ld.png",
                      charging ? @"Color_" : @"Black_",
                      charging ? @"Charging" : @"Draining",
                      (long)pct];
    UIImage *img = [self cacThemeImage:@"Battery" name:base];
    if (img) return img;
    // 没有精确档位时退回 0
    NSString *fallback = [NSString stringWithFormat:@"%@Battery%@Insides_0.png",
                          charging ? @"Color_" : @"Black_",
                          charging ? @"Charging" : @"Draining"];
    return [self cacThemeImage:@"Battery" name:fallback];
}

#pragma mark - 刷新

- (void)updateWithStatusBar:(UIView *)statusBar {
    // ★ v0.9.70：记住这个宿主 —— 音量变化通知回来时要靠它做一次即时重绘
    _lastStatusBar = statusBar;
    // ★ v0.9.20：这里不再只算「程序化图标」，而是问「有没有任何一个用户开着的图标」。
    //   因为默认改成「显示开关 = 权威」后，图标条可能在「总开关关着、但某个图标开着」
    //   的情况下也要画出来 —— 只算电池/温度会让别的图标跟着整个视图一起被 hidden。
    BOOL any = _showSysIcons || _showSignal || _showSecondary || _showData ||
               _showWifi || _showBatteryIcon || [self cacAnyUserIconOn];
    if (!any) {
        // 「整条图标条被关掉」也要留一条记录 —— 这是「一个图标都看不到」最常见的原因之一
        if (_sysDebugBorder) {
            _iconDiag = [NSString stringWithFormat:
                @"  ✗ 整个图标条被关闭：总开关=%@  信号=%@ 副卡=%@ 数据=%@ WiFi=%@ 电池=%@  任一用户图标=%@",
                _showSysIcons ? @"开" : @"关", _showSignal ? @"开" : @"关",
                _showSecondary ? @"开" : @"关", _showData ? @"开" : @"关",
                _showWifi ? @"开" : @"关", _showBatteryIcon ? @"开" : @"关",
                [self cacAnyUserIconOn] ? @"有" : @"无"];
            [self cacMaybeDumpIconDiag];
        }
        self.hidden = YES; return;
    }
    self.hidden = NO;

    // ★ v0.9.87：先算「是不是下拉通知中心」。注意不能看自己的 window 类名 ——
    //   下拉通知中心时状态栏还是桌面那个状态栏，window 也没换（v0.9.85 就是这么判的，判不出来）。
    _inNC = CACNotificationCenterPresented();

    // 刘海几何 + 系统原图标内缩：每拍取一次 ——
    //   刘海 → 「中间」区域避让（v0.9.22 起是**矩形**，带原点）
    //   内缩 → 「左侧贴左上角 / 右侧贴右上角」的安全边距（躲开屏幕圆角，参考原版位置）
    _notchRect = [self cacNotchRect:statusBar];
    [self cacSystemClusterInsets:statusBar];

    // 电池/温度读数是 IOKit 来的，叠加层每拍都会刷一次；这里只兜一手 ——
    // 万一那条路没跑起来，图标条也不能显示 0% 或者干脆没有温度。
    if ([[CACBattery shared] percent] < 0 && [self cacAnyUserIconOn]) {
        [[CACBattery shared] refresh];
    }

    @try {
        // 锁屏隐藏（isShowSystemiconLock）
        if (_sysLockHidden && [self cacIsLockScreen]) {
            self.hidden = YES;
            return;
        }

        // ★ v0.9.26：下拉控制中心是否展示图标（isShowIconInControlCenter，默认「展示」）——
        //   关掉时，控制中心一拉下来就把整条图标条收起来（系统自己的状态栏图标不受影响）。
        if (!_showIconInControlCenter && [self cacIsControlCenterVisible]) {
            self.hidden = YES;
            return;
        }

        // ★ v0.9.90：横屏全屏 App（王者 / 横屏视频）里整条图标条收起。
        //   原因：状态栏本身不存在，图标条画在竖屏坐标里会变成屏幕左边一竖列、
        //   而且每个图标都是躺倒的 —— 用户反馈的「横屏图标倒置」就是它。
        if (CACFloatLandscapeAppFrontmost()) {
            self.hidden = YES;
            return;
        }

        id data = nil;
        @try { data = [statusBar valueForKey:@"data"]; } @catch (NSException *e) {}

        // ── 信号/数据（cellularEntry）──
        NSInteger bars = -1;
        NSString *dataType = @"";
        @try {
            id cell = [data valueForKey:@"cellularEntry"];
            if (cell) {
                id b = [cell valueForKey:@"bars"];
                if (!b) b = [cell valueForKey:@"signalStrengthBars"];
                if (b) bars = [b integerValue];
                id t = [cell valueForKey:@"displayType"];
                if (!t) t = [cell valueForKey:@"type"];
                if ([t isKindOfClass:[NSString class]]) dataType = t;
            }
        } @catch (NSException *e) {}
        if (bars < 0) bars = [self cacFallbackSignalBars:statusBar];
        if (dataType.length == 0) dataType = [self cacFallbackDataType:statusBar];

        // ── WiFi ──
        NSInteger wifiBars = -1;
        @try {
            id w = [data valueForKey:@"wifiEntry"];
            if (w) {
                id b = [w valueForKey:@"signalStrengthBars"];
                if (!b) b = [w valueForKey:@"bars"];
                if (b) wifiBars = [b integerValue];
            }
        } @catch (NSException *e) {}
        if (wifiBars < 0) wifiBars = [self cacFallbackWifiBars:statusBar];

        // ── 电池 ──
        NSInteger pct = [[CACBattery shared] percent];
        BOOL charging = [[CACBattery shared] isCharging];
        if (pct < 0) pct = (NSInteger)llround([UIDevice currentDevice].batteryLevel * 100.0);

        // ── 蓝牙耳机电量 ──
        //   ★ v0.9.28：补一路**完全不依赖状态栏**的读数（用户反馈「耳机电量数据也没获取到」）。
        //   耳机电量本来就该问蓝牙栈：`BluetoothManager.connectedDevices[].batteryLevel`。
        //   在第三方 App 里（状态栏 data 取不到、视图树里也没有耳机 item）**只有这一路能问到** ——
        //   而旧实现只读状态栏，于是耳机电量在任何「非原生状态栏」进程里都恒为「读不到」。
        NSInteger hpPct = -1;
        _hpValueSrc = nil;
        @try {
            id bt = [data valueForKey:@"bluetoothEntry"];
            if (bt) {
                id lv = [bt valueForKey:@"batteryLevel"];
                if (lv) {
                    hpPct = (NSInteger)llround([lv doubleValue] * 100.0);
                    if (hpPct >= 0) _hpValueSrc = @"状态栏 bluetoothEntry";
                }
            }
        } @catch (NSException *e) {}
        if (hpPct < 0) {
            hpPct = [self cacFallbackHeadphonePct:statusBar];
            if (hpPct >= 0) _hpValueSrc = @"状态栏耳机项";
        }
        if (hpPct < 0) {
            NSString *src = nil;
            hpPct = CACProbeHeadphonePct(&src);
            if (hpPct >= 0) _hpValueSrc = src ?: @"蓝牙设备";
        }

        // ★★★ v0.9.86：0% 一律当「没读到」。
        //   用户截图里状态栏出现两个 "0%"（音量数值 + 耳机数值），而当时**蓝牙是关着的**。
        //   原因：部分系统的 bluetoothEntry 在蓝牙关闭时仍然存在，batteryLevel 是 0，
        //   于是耳机电量被算成 0% 并跟着音量数值一起画了出来。
        //   真耳机没电到 0% 本身也不会是用户想看的读数，直接按无效处理。
        if (hpPct <= 0) hpPct = -1;

        // ── 当前音量（★ v0.9.26：音量图标后面跟的数值）──
        //   ★ v0.9.74：实时性收口（用户反馈「滑动音量，数值不跟着变」）。
        //   三路来源，优先级从高到低，且互不互相盖掉：
        //     ① 音量变化通知 —— 按下音量键 / 拖滑块那一刻的真值（同一帧就对）；
        //     ② 每拍主动问一次系统（AVSystemController → AVAudioSession）——
        //        只有「这次读数和上次读数不同」才采信。这样 AVAudioSession 在没有活动
        //        音频会话时返回的**旧缓存**就永远盖不掉刚拿到的通知值；
        //     ③ 状态栏 volumeEntry —— 前两路都拿不到时才兜底。
        NSInteger volPct = -1;
        NSString *volSrc = nil;

        if (_liveVolPct >= 0) {
            volPct = _liveVolPct;
            volSrc = @"音量变化通知";
        }

        if (_showVolumeIcon || _showVolumeValue) {
            NSString *sysSrc = nil;
            NSInteger sysPct = CACProbeVolumePct(&sysSrc);
            if (sysPct >= 0) {
                BOOL first   = (_lastVolProbe < 0);
                BOOL changed = (sysPct != _lastVolProbe);
                _lastVolProbe = sysPct;
                // 「第一次读」不算变化：此时若已经有通知值，那它比缓存读数新，不能反过来盖掉。
                if (changed && !first && sysPct != volPct) {   // 系统音量真的变了
                    _liveVolPct  = sysPct;
                    _liveVolTime = CFAbsoluteTimeGetCurrent();
                    volPct = sysPct;
                    volSrc = sysSrc ?: @"系统输出音量";
                } else if (volPct < 0) {                       // 之前没有任何值
                    volPct = sysPct;
                    volSrc = sysSrc ?: @"系统输出音量";
                    _liveVolPct  = sysPct;
                    _liveVolTime = CFAbsoluteTimeGetCurrent();
                }
            }
        }

        if (volPct < 0) {
            volPct = [self cacVolumePercent:data statusBar:statusBar];
            if (volPct >= 0) volSrc = @"状态栏 volumeEntry";
        }
        _volValueSrc = volSrc;

        // ── 副卡信号 ──
        NSInteger secBars = [self cacFallbackSecondaryBars:statusBar];
        if (secBars < 0) secBars = bars;

        [self cacRenderSignal:bars secondary:secBars dataType:dataType
                      wifiBars:wifiBars pct:pct charging:charging
                     headphone:hpPct volume:volPct statusBar:statusBar];

        // ★ v0.9.26：跟随系统显隐的诊断（用户要求：诊断信息用中文显示）。
        //   必须在 cacRenderSignal: 把本帧决策表写进 _iconDiag **之后**再追加，
        //   否则会被它整段覆盖、文件里看不到这段结论。
        if (_sysDebugBorder || _sysTreeDump || !_themePathUsable) {
            [self cacAppendFollowDiag:data];
        }
        [self setNeedsLayout];
    } @catch (NSException *e) {}
}

#pragma mark - ★ v0.9.70：系统音量变化 → 即时刷新

- (void)cacInstallVolumeObserver {
    if (_volObserverInstalled) return;
    _volObserverInstalled = YES;
    @try {
        // 这是 AVSystemController 发的**普通 NSNotification**，不需要链接 / dlopen 任何私有框架，
        // 也不需要持有它的实例；SpringBoard（图标真正显示的地方）一定会收到。
        // ★ v0.9.74：两个名字都收（不同 iOS 版本 / 不同越狱环境发的名字不一样），
        //   同一个回调里做去重，重复收到也不会多画一帧。
        for (NSString *name in @[@"AVSystemController_SystemVolumeDidChangeNotification",
                                 @"SystemVolumeDidChangeNotification"]) {
            [[NSNotificationCenter defaultCenter] addObserver:self
                                                     selector:@selector(cacSystemVolumeChanged:)
                                                         name:name
                                                       object:nil];
        }
    } @catch (NSException *e) {}
}

- (void)cacSystemVolumeChanged:(NSNotification *)note {
    // ★ v0.9.74：AVSystemController 的通知**不一定在主线程发**。
    //   旧实现直接在这里改 UILabel / setNeedsLayout —— 非主线程改 UIKit 时好时坏，
    //   真机表现就是「数字偶尔变、多数时候不动」。统一挪到主线程再做。
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self cacSystemVolumeChanged:note];
        });
        return;
    }
    @try {
        // 键名在不同系统版本上有差异，逐个试（都是 0~1 的比值）。
        id v = nil;
        for (NSString *k in @[@"AVSystemController_AudioVolumeNotificationParameter",
                              @"AVSystemController_AudioVolumeNotificationParameter_VALUE",
                              @"Volume"]) {
            v = note.userInfo[k];
            if ([v respondsToSelector:@selector(floatValue)]) break;
            v = nil;
        }
        if (![v respondsToSelector:@selector(floatValue)]) return;
        float f = [v floatValue];
        if (f < 0.0f || f > 1.001f) return;
        NSInteger pct = (NSInteger)lround(f * 100.0);

        // 同一次变化两个通知名都会来 → 值没变就不重复干活
        if (pct == _liveVolPct) return;

        _liveVolPct  = pct;
        _liveVolTime = CFAbsoluteTimeGetCurrent();

        // ① 先把文字改掉：不依赖下一次 tick，用户按下音量键就能看到数字变了
        if (_wantVolValue && !_volumeValueLabel.hidden) {
            _volumeValueLabel.text = [NSString stringWithFormat:@"%ld%%", (long)pct];
            _volumeValueLabel.textColor = _sysIconColor ? CACColorFromHex(CACVolumeColorHexValue())
                                                        : (_sysFgColor ?: [UIColor whiteColor]);
            [_volumeValueLabel sizeToFit];
            [self setNeedsLayout];
        }

        // ② 再合并一次整体重绘（数值宽度变了要挪位置；音量图标本身也可能要重画）。
        //    连按音量键时通知会连发十几个，必须合并，否则每 10ms 重排一整行。
        [self cacScheduleVolumeRefresh];
    } @catch (NSException *e) {}
}

- (void)cacScheduleVolumeRefresh {
    if (_volRefreshPending) return;
    _volRefreshPending = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) s = weakSelf;
        if (!s) return;
        s->_volRefreshPending = NO;
        UIView *host = s->_lastStatusBar;
        if (!host) return;
        @try { [s updateWithStatusBar:host]; } @catch (NSException *e) {}
    });
}

#pragma mark - 渲染

- (void)cacRenderSignal:(NSInteger)bars secondary:(NSInteger)secBars
               dataType:(NSString *)dataType wifiBars:(NSInteger)wifiBars
                    pct:(NSInteger)pct charging:(BOOL)charging
              headphone:(NSInteger)hpPct volume:(NSInteger)volPct statusBar:(UIView *)statusBar {

    // 信号
    if (_showSignal) {
        NSInteger idx = (bars < 0) ? 0 : (bars > 4 ? 4 : bars);
        UIImage *img = [self cacThemeImage:@"Cellular"
                                  baseName:[NSString stringWithFormat:@"Cellular_%ld.png", (long)idx]
                                   colored:_signalColor];
        _signalView.image = img;
        _signalView.hidden = (img == nil);
    } else {
        _signalView.hidden = YES;
    }

    // 副卡
    if (_showSecondary) {
        NSInteger idx = (secBars < 0) ? 0 : (secBars > 4 ? 4 : secBars);
        UIImage *img = [self cacThemeImage:@"Cellular2"
                                  baseName:[NSString stringWithFormat:@"Cellular_%ld.png", (long)idx]
                                   colored:_signalColor];
        _secondaryView.image = img;
        _secondaryView.hidden = (img == nil);
    } else {
        _secondaryView.hidden = YES;
    }

    // 数据图标
    if (_showData && dataType.length > 0) {
        // 4G+/5G+ 归一化到 4G/5G
        NSString *base = [dataType uppercaseString];
        if ([base hasPrefix:@"4G+"]) base = @"4G";
        if ([base hasPrefix:@"5G+"]) base = @"5G";
        NSArray *valid = @[@"3G", @"4G", @"5G", @"E", @"EDGE", @"LTE"];
        if (![valid containsObject:base]) base = @"4G";
        UIImage *img = [self cacThemeImage:@"DataNetWork" name:[base stringByAppendingString:@".png"]];
        _dataView.image = img;
        _dataView.hidden = (img == nil);
    } else {
        _dataView.hidden = YES;
    }

    // WiFi
    if (_showWifi) {
        NSInteger idx = (wifiBars < 0) ? 0 : (wifiBars > 3 ? 3 : wifiBars);
        UIImage *img = [self cacThemeImage:@"Wifi"
                                  baseName:[NSString stringWithFormat:@"Wifi_%ld.png", (long)idx]
                                   colored:_wifiColor];
        _wifiView.image = img;
        _wifiView.hidden = (img == nil);
    } else {
        _wifiView.hidden = YES;
    }

    // 电池图标
    BOOL showBat = _showBatteryIcon;
    _batteryBGView.hidden  = !showBat;
    _batteryFillView.hidden = !showBat;
    if (showBat) {
        if (!_batteryExChange) {
            _batteryBGView.image = [self cacThemeImage:@"Battery"
                                                  name:[self cacBatteryBGName:charging]];
            _batteryFillView.image = [self cacBatteryFillImage:pct charging:charging];
        } else {
            // 交换背景：框当填充，填充当框
            _batteryBGView.image = [self cacBatteryFillImage:pct charging:charging];
            _batteryFillView.image = [self cacThemeImage:@"Battery"
                                                    name:[self cacBatteryBGName:charging]];
        }

        // 电池框加深 isShowYSBTBorder：给框加一圈深色描边
        _batteryBGView.layer.borderWidth  = _batteryFrameDeep ? 1.0 : 0.0;
        _batteryBGView.layer.borderColor  = _batteryFrameDeep
            ? [UIColor colorWithWhite:0.0 alpha:0.85].CGColor : nil;
        _batteryBGView.layer.cornerRadius = _batteryFrameDeep ? 1.0 : 0.0;

        // 百分比文字
        BOOL showPct = _showPct;
        _batteryPctLabel.hidden = !showPct;
        if (showPct) {
            _batteryPctLabel.text = [NSString stringWithFormat:@"%ld%%", (long)pct];
            _batteryPctLabel.font = [UIFont systemFontOfSize:_pctSize];
            _batteryPctLabel.textColor = [UIColor whiteColor];
        }

        // 纯数字电池
        BOOL showText = _showBatteryText;
        _batteryTextLabel.hidden = !showText;
        if (showText) {
            _batteryTextLabel.text = _batteryTextBFH
                ? [NSString stringWithFormat:@"%ld%%", (long)pct]
                : [NSString stringWithFormat:@"%ld", (long)pct];
            _batteryTextLabel.font = [UIFont monospacedDigitSystemFontOfSize:_batteryTextSize
                                                                      weight:UIFontWeightMedium];
            _batteryTextLabel.textColor = [UIColor whiteColor];
        }
    }

    // 耳机电量文字（随系统耳机图标）
    //
    // ★ v0.9.25 修「蓝牙耳机电量没有数字显示」：
    //   这里以前**只设了文字和 hidden，从来没给过 frame** ——
    //   而本 view 是 `[UILabel new]` 出来的（frame = CGRectZero），
    //   零宽零高 = 屏幕上什么都不画。所有内容都对，就是看不见。
    //   现在 frame 由布局阶段 `cacLayoutValueLabels:` 给出（见 layoutSubviews 那条链）。
    //   ★ v0.9.28：这里**只决定「想不想显示」**（_wantHpValue），
    //   `hidden` 与 `frame` 统一由布局阶段 `cacLayoutValueLabelsWithWidth:height:` 一处写 ——
    //   以前 hidden 在这里写、frame 在布局里写，两处各管一半，正是「数字浮在图标行上方 /
    //   压在下一个图标上」这类问题查起来最费劲的地方（谁是权威说不清）。
    BOOL showHp = (_showHeadphonePower && hpPct >= 0);
    _wantHpValue = showHp;
    if (showHp) {
        _headphonePowerLabel.text = [NSString stringWithFormat:@"%ld%%", (long)hpPct];
        // 字号：面板「耳机电池字体」默认 8；给一个下限，免得存量值写成 0/空就变成隐形
        CGFloat fs = (_iconTextSize > 1.0) ? _iconTextSize : 8.0;
        _headphonePowerLabel.font = [UIFont monospacedDigitSystemFontOfSize:fs
                                                                    weight:UIFontWeightMedium];
        // 颜色口径与图标一致：「彩色图标」开 → 耳机图标那个绿；
        // 关（随系统）→ 状态栏前景色（深底白 / 浅底黑）。以前写死白色，浅色状态栏上会看不见。
        _headphonePowerLabel.textColor = _sysIconColor ? CACColorFromHex(0x30D158)
                                                       : (_sysFgColor ?: [UIColor whiteColor]);
    }

    // 当前音量数值（★ v0.9.26：音量图标后面跟「当前音量数值」）
    //   和耳机电量同一个坑：这里只设文字 / 字号 / 颜色，**frame 必须由布局阶段给**
    //   （UILabel new 出来是 CGRectZero，不给 frame 就是 0×0 = 屏幕上什么都没有）。
    // ★ v0.9.70：图标没开就不显示数值（否则数值会被补到整行末尾 = 蓝牙后面那个「%」）
    BOOL showVol = (_showVolumeValue && _showVolumeIcon && volPct >= 0);
    _wantVolValue = showVol;

    // ★ v0.9.86：音量数值和耳机电量同时显示且数值一样时，只保留音量那个
    //   （真机上表现为并排两个相同的 "0%" / "50%"，看着像重复渲染）。
    if (_wantVolValue && _wantHpValue && hpPct == volPct) {
        _wantHpValue = NO;
        _headphonePowerLabel.hidden = YES;
    }
    if (showVol) {
        _volumeValueLabel.text = [NSString stringWithFormat:@"%ld%%", (long)volPct];
        CGFloat fs = (_iconTextSize > 1.0) ? _iconTextSize : 8.0;
        _volumeValueLabel.font = [UIFont monospacedDigitSystemFontOfSize:fs
                                                                  weight:UIFontWeightMedium];
        // 颜色口径同图标：彩色档 = 「音量」定义表里的颜色（v0.9.70 起是青蓝 0x64D2FF），
        // 随系统档 = 状态栏前景色（深底白 / 浅底黑）。
        _volumeValueLabel.textColor = _sysIconColor ? CACColorFromHex(CACVolumeColorHexValue())
                                                    : (_sysFgColor ?: [UIColor whiteColor]);
    }

    // 系统图标（需要时生成 imageView）
    [self cacRenderSystemIcons:statusBar];
}

- (NSString *)cacBatteryBGName:(BOOL)charging {
    return charging ? @"Black_BatteryChargingBG.png" : @"Black_BatteryDrainingBG.png";
}

// 系统图标条：**状态自己判断**，不再「系统画了什么我才画什么」。
//
// ★ v0.9.17 的两处结构性修正：
//   ① 状态来源换成 `_UIStatusBarData` 的 entry（alarmEntry / vpnEntry /
//      rotationLockEntry / quietModeEntry / bluetoothEntry / locationEntry…），
//      视图树只做兜底。旧实现只认「状态栏里当前可见的 item view」，
//      于是（a）系统没画就画不出来，（b）在 App 进程里视图树形态不同就拿不到
//      → 用户看到的「只有桌面顶部才能看见，进 App 就没了」就是这个原因。
//   ② 素材按真实文件名加载（见 cacThemeImage:baseName:colored: 的裸名兜底）。
//
// 画出来之后把 ident 集合报给 CACIconFilter：它会把系统原件同步藏掉，避免重影。
// 最近一帧的「图标条决策表」——只作诊断用（见 cacMaybeDumpIconDiag）。
// ★ v0.9.23：改成**实例变量** `_iconDiag`（以前是文件级静态）。
//   理由：v0.9.23 起一个进程里会同时挂多套图标条（桌面 / 各 App 场景 / 文件夹层级），
//   静态变量会被最后刷新那一套覆盖，「我关心的那套为什么没画出来」就查不到了。

- (void)cacRenderSystemIcons:(UIView *)statusBar {
    for (UIImageView *iv in _sysIconViews) {
        iv.hidden = YES;
        iv.image = nil;
    }
    // ★ v0.9.87：下拉通知中心 → 小图标（闹钟 / 蓝牙 / 定位 / 旋转锁 / 音量…）一个都不画。
    //   放在这里而不是「更新后统一 hidden」，是因为本函数末尾会按槽位把图标显出来，
    //   晚一步藏就会被覆盖掉。
    if (_inNC) {
        _headphonePowerLabel.hidden = YES;
        _volumeValueLabel.hidden    = YES;
        return;
    }
    // ★ v0.9.22：每帧重建「槽位 → 定义下标」映射（与下面 slot 的递增严格一一对应，
    //   布局函数靠它查 small 列算小图标倍率；不清会吃到上一帧遗留的脏下标）
    if (!_sysIconDefIdx) _sysIconDefIdx = [NSMutableArray array];
    [_sysIconDefIdx removeAllObjects];

    NSMutableSet<NSString *> *drawn = [NSMutableSet set];

    id data = nil;
    @try { data = [statusBar valueForKey:@"data"]; } @catch (NSException *e) {}
    // ★ v0.9.75：开了「显示在最顶层」时，宿主是我们自己的透明窗口 ——
    //   它身上没有 `data`、也没有系统 item。数据必须回到**真状态栏**去读，
    //   否则「跟随系统」会退化成全靠探针（又会出现幽灵闹钟 / 蓝牙）。
    UIView *realSB = nil;
    if (!data) {
        realSB = [self cacFindRealStatusBar];
        if (realSB) { @try { data = [realSB valueForKey:@"data"]; } @catch (NSException *e) {} }
    }
    NSSet<NSString *> *visibleKw = [self cacVisibleKeywordSet:statusBar];
    if (visibleKw.count == 0) {
        if (!realSB) realSB = [self cacFindRealStatusBar];
        if (realSB) visibleKw = [self cacVisibleKeywordSet:realSB];
    }

    // ★ v0.9.28：本帧的「系统功能状态探针」（0.5s 缓存）。它是「跟随系统」最硬的一路依据 ——
    //   蓝牙有没有连、闹钟有没有设、耳机接没接、音量大不大，**直接问系统**，
    //   与「本进程能不能读到状态栏」完全无关（第三方 App 里前两路都拿不到，就靠它）。
    //
    //   ★ v0.9.29：**只在「跟随系统」打开时才跑探针**。
    //   `CACIconShouldDraw` 里探针只在 followSystem == YES 那条分支才被读，
    //   关掉时跑它纯属白干 —— 而且白干的是「碰系统私有状态」这种最不该随便干的活。
    //   真机出现过「点开设置直接闪退」，把探针限制在真正需要它的场景，是第一步止血。
    memset(_probes, 0xFF, sizeof(_probes));           // 默认全 -1（未知）
    size_t defCount = CACIconDefCount();
    _probesValid = (_iconFollowSystem && defCount > 0 && defCount <= kCACMaxProbes);
    if (_probesValid) {
        @try { CACProbesFillCached(_probes, defCount); }
        @catch (NSException *e) { _probesValid = NO; }   // 探针自己出问题 → 整层退回「未知」
    }

    // 「随系统」档（「彩色图标」关掉）的图标颜色：每帧取一次 ——
    // 状态栏样式会随壁纸 / 前台 App 变（深底白、浅底黑），缓存住就会有一半场景看不见。
    _sysFgColor = _sysIconColor ? nil : [self cacStatusBarForegroundColor:statusBar];

    // ★ v0.9.20：把这一帧的判定过程记下来（只有「显示调试边框」开着时才真的落盘）。
    //   用户连着两轮反馈「开关开了却看不到图标」，而这类问题**只有在设备上**才复现。
    //   有了这张表，下次拿到日志就能直接区分「没被允许 / 被判成不在用 / 素材加载失败 /
    //   布局跑到可视区外」，不用再靠猜。
    NSMutableArray<NSString *> *diag = (_sysDebugBorder || _sysTreeDump || !_themePathUsable)
                                     ? [NSMutableArray array] : nil;
    if (diag) {
        [diag addObject:[NSString stringWithFormat:
                         @"bounds=%@  总开关=%@  跟随系统=%@  垂直位置=%ld  展示区域=%ld  高=%.1f  间距=%.1f  缩放=%.2f  刘海=%@",
                         NSStringFromCGSize(self.bounds.size), _showSysIcons ? @"开" : @"关",
                         _iconFollowSystem ? @"开" : @"关", (long)_iconAlignV, (long)_iconAlign,
                         _iconBarHeight, _iconGap, _iconScale, NSStringFromCGRect(_notchRect)]];
        // ★ v0.9.21：主题目录的解析结果写进诊断 —— 「素材类图标全画不出来」的头号原因
        //   就是它指向了一个不存在的目录（rootless 路径写错），以前只能靠猜。
        [diag addObject:[NSString stringWithFormat:@"主题目录=%@", _themePathNote ?: @"(未解析)"]];
        [diag addObject:[NSString stringWithFormat:@"彩色图标=%@  随系统色=%@  任一单图标开=%@",
                         _sysIconColor ? @"开（每个图标自己的颜色）" : @"关（随系统）",
                         _sysFgColor ? (_sysFgColor == [UIColor whiteColor] ? @"白" : @"其它") : @"(彩色档不用)",
                         [self cacAnyUserIconOn] ? @"是" : @"否"]];
    }

    NSInteger slot = 0;
    BOOL anyUserOn = [self cacAnyUserIconOn];      // 有没有单独打开的图标（见闸门①）
    const CACIconDef *defs = CACIconDefs();
    for (size_t i = 0; i < CACIconDefCount(); i++) {
        const CACIconDef *d = &defs[i];
        if (!d->ident || !d->showKey) continue;
        NSString *ident = [NSString stringWithUTF8String:d->ident];
        BOOL proc = CACIconIsProcedural(d);                            // 电池 / 温度是代码画的

        // ── 四道闸门，逐关记录「卡在哪」──
        // ① 总开关：★ v0.9.18 起**程序化图标**（电池 / 温度）不受它约束；
        //    ★ v0.9.21 起补上另一半 —— **只要用户在下面单独打开了任何一个图标，
        //      就不再拿总开关拦它**。理由：总开关默认值在历史版本里是「关」，
        //      存量用户的偏好文件里很可能躺着 false；而用户的预期是
        //      「我单独打开了『显示闹钟图标』，它就一定该出现」。
        //      一个会静默覆盖单项开关的「总开关」，正是「开关开了却看不到」的元凶。
        // ② 用户开关：hideKey 开 / showKey 关 → 不画（「隐藏」永远压得住「显示」）。
        // ③ ★ v0.9.20：判定是否该画 —— 默认**只看显示开关**（见 CACIconShouldDraw）；
        //    面板打开「跟随系统状态」才回到「系统在用的才画」。
        // ④ 取图：素材 / SF Symbol 兜底 / 程序化绘制，三条路都拿不到才放弃。
        NSString *why = nil;
        if (!_showSysIcons && !proc && !anyUserOn) {
            why = @"总开关关（且没有任何单独打开的图标）";
        } else if (![self cacSystemIconAllowed:ident]) {
            why = @"用户开关（隐藏开着 / 显示关着）";
        } else if (!CACIconShouldDraw(i, data, visibleKw,
                                      [[CACIconFilter shared] liveSystemEntries],
                                      _iconFollowSystem,
                                      _probesValid ? _probes : NULL)) {
            why = @"跟随系统：这一帧系统没在用它";
        }
        NSString *src = nil;
        UIImage *img = why ? nil : [self cacSystemIconImage:d source:&src];
        if (!why && !img) {
            why = proc ? @"读不到数据（电量 / 温度）" : @"素材与 SF Symbol 兜底都拿不到";
        }
        if (diag) {
            [diag addObject:[NSString stringWithFormat:@"  %-10s %@%@",
                             d->ident, why ? @"✗ " : @"✓ 画出来",
                             why ? [NSString stringWithFormat:@"（%@）", why]
                                 : [NSString stringWithFormat:@"（来源：%@）", src ?: @"?"]]];
        }
        if (why) continue;

        // ★ v0.9.22：记录这个槽位画的是哪条定义（顺序必须与 slot 严格一致）
        [_sysIconDefIdx addObject:@(i)];
        UIImageView *iv = [self cacSysIconViewAtIndex:slot];
        iv.image = img;
        iv.hidden = NO;
        // ★ v0.9.69：记住电池那个 imageView（呼吸动画要作用于它）
        if (strcmp(d->ident, "battery") == 0) _batteryBarIconView = iv;
        // 上色：
        //   · 程序化图标（电池 / 温度）**本来就是彩色的**，不能再 tint ——
        //     它们自己已经按「彩色档 / 随系统档」取好了颜色；
        //   · 素材 / SF Symbol 两档都是模板图，颜色完全由 tintColor 决定：
        //       「彩色图标」开 → 定义表里那个图标自己的颜色；
        //       「彩色图标」关 → 随系统（深底白 / 浅底黑，_sysFgColor）。
        //   以前非彩色档把 tintColor 置 nil，等于「按素材自带的浅灰画」——
        //   用户要的是「随系统显示」，而且碰到浅色状态栏会直接看不见。
        iv.tintColor = proc ? nil
                    : (_sysIconColor ? CACColorFromHex(d->color)
                                     : (_sysFgColor ?: [UIColor whiteColor]));
        iv.layer.borderWidth = _sysDebugBorder ? 1.0 : 0.0;
        iv.layer.borderColor = _sysDebugBorder
            ? [UIColor colorWithRed:1 green:0.2 blue:0.3 alpha:0.9].CGColor : nil;
        slot++;
        [drawn addObject:ident];
    }

    if (diag) {
        [diag addObject:[NSString stringWithFormat:@"  → 本帧实际画出 %lu 个：%@",
                         (unsigned long)drawn.count,
                         drawn.count ? [[drawn.allObjects sortedArrayUsingSelector:@selector(compare:)]
                                        componentsJoinedByString:@","] : @"（空）"]];
        _iconDiag = [diag componentsJoinedByString:@"\n"];
    } else {
        _iconDiag = nil;
    }

    // ★ v0.9.69：充电呼吸（isShowBreathe + breatheColor + breatheSpeed）——
    //   放在渲染末尾：此时 _batteryBarIconView 已指向本帧的电池 imageView。
    [self cacUpdateBatteryBreathe];

    _lastDrawn = drawn.count
        ? [[drawn.allObjects sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@","]
        : @"";

    // 告诉隐藏模块「我画了这些」→ 系统原件同步让位（否则同一个图标会叠两个）
    [[CACIconFilter shared] setDrawnIdents:drawn];
}

// 充电呼吸灯（系统电池图标版）：isShowBreathe 开且正在充电 → 电池图标渐隐渐显。
// 颜色 breatheColor 作为 tintColor（template 图生效；程序化电池图本身带色，不受影响但不报错）。
// 速度 breatheSpeed（秒，一个单程）。只在「想要的状态」变化时重启动画，绝不每帧重建。
- (void)cacUpdateBatteryBreathe {
    @try {
        BOOL want = _batteryBreatheOn && [[CACBattery shared] isCharging];
        UIImageView *iv = _batteryBarIconView;
        if (want && !_batteryBreatheAnim && iv) {
            CGFloat dur = (_batteryBreatheSpeed > 0.1) ? _batteryBreatheSpeed : 1.4;
            CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
            pulse.fromValue = @(0.35);
            pulse.toValue   = @(1.0);
            pulse.duration  = dur;
            pulse.autoreverses = YES;
            pulse.repeatCount  = HUGE_VALF;
            iv.layer.opacity = 1.0;
            [iv.layer addAnimation:pulse forKey:@"cacBatteryBreathe"];
            if (_batteryBreatheColor) iv.tintColor = _batteryBreatheColor;
            _batteryBreatheAnim = YES;
        } else if (!want && _batteryBreatheAnim) {
            [iv.layer removeAnimationForKey:@"cacBatteryBreathe"];
            iv.layer.opacity = 1.0;
            _batteryBreatheAnim = NO;
        }
    } @catch (NSException *e) {}
}

// 取素材：System/ 里是裸名；兼容带 Color_/Black_ 前缀的第三方素材包。
// 两档都是模板图（颜色由 imageView.tintColor 决定，见渲染循环的上色注释）。
//
// srcOut（可为 NULL）会被写成这张图**是从哪来的**：「素材」/「SF Symbol」/「程序化」。
// 诊断文件里带上它，下次再出「看不到图标」就能一句话分清是路径问题还是别的。
- (UIImage *)cacSystemIconImage:(const CACIconDef *)d source:(NSString **)srcOut {
    if (!d) return nil;

    // ★ v0.9.18：电池 / 温度**没有素材文件**，用 Core Graphics 现画。
    //   画出来的图已经是彩色的，所以不能走 template / tint 那条路（见上面渲染循环）。
    if (CACIconIsProcedural(d)) {
        if (srcOut) *srcOut = @"程序化";
        if (d->mode && strcmp(d->mode, "battery") == 0) return [self cacBatteryBarImage];
        if (d->mode && strcmp(d->mode, "temp") == 0)    return [self cacTempBarImage];
        return nil;
    }

    UIImage *img = nil;

    // ★ v0.9.74：音量图标按当前音量**换挡**（静音 / 1 格 / 2 格 / 3 格）。
    //   素材里的 Volume.png 只有一张静态图，不管音量多大都长一个样，
    //   用户拖滑块时「图标毫无反应」。这里用 SF Symbol 的四档直接跟着音量走；
    //   颜色仍由上面的 tintColor 决定（彩色档 / 随系统档都一致）。
    if (d->ident && strcmp(d->ident, "volume") == 0 && _lastVolProbe >= 0) {
        NSString *sym = @"speaker.wave.2.fill";
        if (_lastVolProbe <= 0)       sym = @"speaker.slash.fill";
        else if (_lastVolProbe < 34)  sym = @"speaker.wave.1.fill";
        else if (_lastVolProbe < 67)  sym = @"speaker.wave.2.fill";
        else                          sym = @"speaker.wave.3.fill";
        UIImage *vimg = [UIImage systemImageNamed:sym];
        if (vimg) {
            if (srcOut) *srcOut = @"按音量换挡的 SF Symbol";
            return vimg;
        }
    }

    if (d->asset) {
        NSString *name = [NSString stringWithUTF8String:d->asset];
        img = [self cacThemeImage:@"System" name:name];
        if (!img) img = [self cacThemeImage:@"System" baseName:name colored:_sysIconColor];
        if (img && srcOut) *srcOut = @"素材";
    }

    // ★ v0.9.21：素材加载不到时**改用系统自带 SF Symbol**（定义表 symbol 列）。
    //   这一档是必需的不是锦上添花：主题目录在设备上可能整个不存在
    //   （rootless 路径写错就是这种情况，见 cacResolveThemePath），
    //   没有兜底的话「显示闹钟图标」打开后是**静默空白** —— 用户只能认为开关坏了。
    if (!img) {
        img = [self cacSymbolImage:d];
        if (img && srcOut) *srcOut = @"SF Symbol";
    }
    if (!img) return nil;

    // 两个来源都统一成模板图：素材是灰阶带 alpha 的，SF Symbol 本身也是模板图，
    // 转成 AlwaysTemplate 后颜色**完全**由 tintColor 决定 ——
    //   彩色档 = 定义表里那个图标自己的颜色；
    //   非彩色档 = 随系统（深底白 / 浅底黑，见 cacStatusBarForegroundColor:）。
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

// SF Symbol 兜底：定义表的 symbol 列可写多个候选（逗号分隔），逐个试到能拿到图为止。
// 写成候选列表是因为 SF Symbol 的名字随 iOS 版本增减（例：lock.rotation 是 iOS 15+）。
- (UIImage *)cacSymbolImage:(const CACIconDef *)d {
    if (!CACIconHasSymbol(d)) return nil;
    NSString *all = [NSString stringWithUTF8String:d->symbol];
    for (NSString *raw in [all componentsSeparatedByString:@","]) {
        NSString *nm = [raw stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (nm.length == 0) continue;
        UIImage *base = nil;
        @try { base = [UIImage systemImageNamed:nm]; } @catch (NSException *e) { base = nil; }
        if (!base) continue;
        // 给一个名义字号：符号是矢量的，布局层还会按图标高度 AspectFit 缩放，
        // 这里只决定「母图有多少像素」，给足就不会糊。
        UIImage *img = base;
        @try {
            UIImageSymbolConfiguration *cfg =
                [UIImageSymbolConfiguration configurationWithPointSize:kCACProcIconH
                                                                weight:UIFontWeightMedium];
            img = [base imageWithConfiguration:cfg] ?: base;
        } @catch (NSException *e) {}
        if (img) return img;
    }
    return nil;
}

#pragma mark - 程序化图标（电池 / 温度）

// 程序化图标的小缓存：键里带上**所有影响像素的东西**，值就是已经画好的图。
// 不缓存的话每个 tick（最快 0.5s）都要重画一遍 Core Graphics —— 场景里已经有
// 「每帧重建图片」把状态栏拖慢的先例，所以这里从一开始就带上。
static NSMutableDictionary<NSString *, UIImage *> *gProcIconCache = nil;

static UIImage *CACProcIconCached(NSString *key) {
    if (!gProcIconCache) gProcIconCache = [NSMutableDictionary dictionary];
    return gProcIconCache[key];
}

static void CACProcIconStore(NSString *key, UIImage *img) {
    if (!gProcIconCache) gProcIconCache = [NSMutableDictionary dictionary];
    if (key && img) gProcIconCache[key] = img;
}

- (UIFont *)cacProcIconFont {
    return [UIFont monospacedDigitSystemFontOfSize:19.0 weight:UIFontWeightSemibold];
}

// 电池图标（图标条版）：圆角外壳 + 电极头 + 按电量填充 + 可选百分比数字。
//
//   · 颜色：充电 = 绿；放电 ≤20% 红、≤40% 黄、其余绿（CACBatteryFillColor，纯函数）
//   · 百分比数字是否显示沿用面板里的「显示百分比」(isShowBatteryiconPercentage)
//   · 原来的「自定义电池图标」（isShowBatteryicon）画在状态栏**右侧**，是另一条路，
//     两者互不影响；这个画在图标条里（默认左上），颜色/尺寸跟着图标条走。
- (UIImage *)cacBatteryBarImage {
    NSInteger pct = [[CACBattery shared] percent];
    if (pct < 0) pct = (NSInteger)llround([UIDevice currentDevice].batteryLevel * 100.0);
    if (pct < 0)   pct = 0;
    if (pct > 100) pct = 100;
    BOOL charging = [[CACBattery shared] isCharging];
    // ★ v0.9.69：「通用电池功能」组的颜色口径（与 CACOverlayView 的电池数字完全一致）——
    //   ① 自定义填充色（isBattteryFilling + FillingColor + FillingAlpha）优先级最高；
    //   ② 其次低电量变色（BatteryLowColor 开 且 isShowPowerColor 关 且处于低电量态）：
    //      isLongPower 始终保持电量低（强制低电量态）、isCDNotLongPower 充电时不激活（充电豁免）；
    //   ③ 都不命中 → 彩色档按电量分档上色（充电绿 / ≤20 红 / ≤40 黄 / 其余绿）；
    //      非彩色档（随系统）用状态栏前景色。
    //   ★ v0.9.21 修：以前这里写死 0x000000（黑）——
    //     在深色状态栏（桌面/锁屏绝大多数时候）上等于隐形，用户看到的就是「电池图标不显示」。
    UIColor *c = nil;
    if (_batteryFillOn && _batteryFillColor) {
        c = [_batteryFillColor colorWithAlphaComponent:_batteryFillAlpha];
    } else {
        BOOL lowish = (pct <= _batteryLowThreshold) || _batteryLowKeep;
        if (_batteryLowSkipChg && charging) lowish = NO;
        if (_batteryLowColorOn && !_batteryLowNoColor && lowish) c = _batteryLowColor;
    }
    if (!c) c = _sysIconColor ? CACColorFromHex(CACBatteryFillColor(pct, charging))
                              : (_sysFgColor ?: [UIColor whiteColor]);

    NSString *cacheKey = [NSString stringWithFormat:@"bat|%ld|%d|%d|%d|%d|%d|%@",
                          (long)pct, charging ? 1 : 0, _showPct ? 1 : 0, _sysIconColor ? 1 : 0,
                          _batteryFillOn ? 1 : 0, _batteryBreatheOn ? 1 : 0,
                          cacColorKey(c)];
    UIImage *cached = CACProcIconCached(cacheKey);
    if (cached) return cached;

    const CGFloat H = kCACProcIconH;
    const CGFloat line = 3.0;
    const CGFloat bodyX = line / 2.0, bodyW = 43.0, bodyH = H - line;   // 外壳 path 的 rect
    const CGFloat nubW = 3.0, nubH = 10.0;
    const CGFloat iconW = bodyX + bodyW + nubW;

    UIFont *font = [self cacProcIconFont];
    NSString *pctText = _showPct ? [NSString stringWithFormat:@"%ld%%", (long)pct] : nil;
    CGSize ts = pctText ? [pctText sizeWithAttributes:@{NSFontAttributeName: font}] : CGSizeZero;
    CGFloat textW = pctText ? ceil(ts.width) + 4.0 : 0.0;

    CGSize size = CGSizeMake(iconW + textW, H);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);

    // 外壳（描边）
    CGRect bodyRect = CGRectMake(bodyX, line / 2.0, bodyW, bodyH);
    UIBezierPath *shell = [UIBezierPath bezierPathWithRoundedRect:bodyRect cornerRadius:6.0];
    shell.lineWidth = line;
    // ★ v0.9.28：**必须同时 setStroke 和 setFill**。
    //   这里以前只调了 `[c setStroke]` —— 描边是绿的，但下面「电极头」和「电量填充」
    //   是 `[path fill]`，用的是**当前填充色**，而 UIColor 的 setStroke **不会**改填充色，
    //   UIKit 的默认填充色是**纯黑** → 画出来的电池是「绿框 + 全黑内芯」。
    //   用户的原话就是「电池图标样式有问题」。温度计（管 + 球泡全是 fill）同理，整个是黑的。
    [c setStroke];
    [c setFill];
    [shell stroke];

    // 电极头
    CGRect nubRect = CGRectMake(bodyX + bodyW - 0.5, (H - nubH) / 2.0, nubW, nubH);
    [[UIBezierPath bezierPathWithRoundedRect:nubRect cornerRadius:1.5] fill];

    // 电量填充（内缩一个线宽）
    CGFloat innerX = bodyX + line + 1.0;
    CGFloat innerW = bodyW - (line + 1.0) * 2.0;
    CGFloat fillW  = innerW * (CGFloat)pct / 100.0;
    if (fillW > 0.8) {
        CGRect fillRect = CGRectMake(innerX, line / 2.0 + line + 1.0,
                                     fillW, bodyH - (line + 1.0) * 2.0);
        [[UIBezierPath bezierPathWithRoundedRect:fillRect cornerRadius:2.0] fill];
    }

    // 百分比
    if (pctText) {
        [pctText drawAtPoint:CGPointMake(iconW + 2.0, (H - ts.height) / 2.0)
              withAttributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: c}];
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    CACProcIconStore(cacheKey, img);
    return img;
}

// 温度图标：温度计（竖管 + 球泡，按温度上色）+ 「41.4°」。
//
//   · 读不到温度（0 / 异常值）→ 返回 nil，**整个图标不画**（绝不给用户看 0.0°）
//   · 分档配色见 CACTempColor：<35 绿 / 35~39.9 橙 / ≥40 红
//   · 温度来源与原版 DW token 完全一致（CACBattery → IOKit AppleSmartBattery.Temperature）
- (UIImage *)cacTempBarImage {
    double t = [[CACBattery shared] temperature];
    NSString *txt = CACTempText(t);           // hub 的纯函数：nil = 读不到
    if (!txt) return nil;
    // 彩色档按温度分档上色；非彩色档用状态栏前景色（同电池，见上面的说明）
    UIColor *c = _sysIconColor ? CACColorFromHex(CACTempColor(t))
                               : (_sysFgColor ?: [UIColor whiteColor]);

    NSString *cacheKey = [NSString stringWithFormat:@"tmp|%@|%d|%@", txt,
                          _sysIconColor ? 1 : 0, cacColorKey(c)];
    UIImage *cached = CACProcIconCached(cacheKey);
    if (cached) return cached;

    const CGFloat H = kCACProcIconH;
    const CGFloat stemW = 6.0, bulbD = 14.0;
    UIFont *font = [self cacProcIconFont];
    CGSize ts = [txt sizeWithAttributes:@{NSFontAttributeName: font}];

    CGFloat colW = bulbD;                                     // 温度计占宽
    CGFloat textW = ceil(ts.width) + 3.0;
    CGSize size = CGSizeMake(colW + textW, H);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);

    // ★ v0.9.28：温度计全是 `[path fill]`，所以必须显式设填充色 ——
    //   只 `[c setStroke]` 的话 UIColor 不会改填充色，默认填充是纯黑 → 画出来是个黑温度计。
    [c setFill];

    CGFloat cx = colW / 2.0;
    CGFloat bulbR = bulbD / 2.0;
    CGFloat bulbCy = H - bulbR - 1.0;

    // 球泡
    CGRect bulbRect = CGRectMake(cx - bulbR, bulbCy - bulbR, bulbD, bulbD);
    [[UIBezierPath bezierPathWithOvalInRect:bulbRect] fill];

    // 竖管（下端插进球泡里，避免两者之间出现缝）
    CGRect stemRect = CGRectMake(cx - stemW / 2.0, 1.5, stemW, bulbCy - 1.5);
    [[UIBezierPath bezierPathWithRoundedRect:stemRect cornerRadius:stemW / 2.0] fill];

    // 温度文字
    [txt drawAtPoint:CGPointMake(colW + 1.0, (H - ts.height) / 2.0)
      withAttributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: c}];

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    CACProcIconStore(cacheKey, img);
    return img;
}

// 该图标是否被用户允许显示：hide 开 = 藏（且不画）；show 关 = 不画。全走 CACIconHub 的同一张表。
//
// ★ v0.9.20：默认值**不再在这里写死 `def:YES`**，而是取定义表的 `defaultOn`。
//   改之前代码写 `def:YES`、面板里却写着 `DefaultValue=false`（音量 / 区分专注）——
//   键没写过时“面板显示关、代码当开”，是「开关状态和图标对不上」的经典来源。
//   现在两边都由 `tools/linticon.py` 在打包前核对，谁改漏了谁打包失败。
- (BOOL)cacSystemIconAllowed:(NSString *)ident {
    const CACIconDef *d = CACIconDefForIdent(ident);
    if (!d) return NO;
    if (d->hideKey &&
        [CACPrefs boolForKey:[NSString stringWithUTF8String:d->hideKey] def:NO]) return NO;
    if (d->showKey &&
        ![CACPrefs boolForKey:[NSString stringWithUTF8String:d->showKey] def:CACIconDefaultOn(d)]) return NO;

    // ★ v0.9.70：同一个功能**只画一次**（用户反馈「开启电池图标 / 温度都会显示 2 个」）。
    //   ① 电池：面板「自定义电池图标」(isShowBatteryicon) 已经在状态栏右侧画了一个，
    //      图标条里再画一个 → 两个电池。自定义开着时不画图标条里的那个。
    //   ② 温度：面板「电池温度显示」(ShowBatteryTemp) 已经在电池数字旁显示「41.4℃」，
    //      图标条里再画温度计 → 两处温度。该开关开着时不画图标条里的温度计。
    if (d->ident && strcmp(d->ident, "battery") == 0 &&
        [CACPrefs boolForKey:@"isShowBatteryicon" def:NO]) return NO;
    if (d->ident && strcmp(d->ident, "temp") == 0 &&
        [CACPrefs boolForKey:@"ShowBatteryTemp" def:NO]) return NO;
    return YES;
}

// 有没有任何一个「用户开着」的图标（含程序化）。总开关关着时整个视图要不要继续刷新，
// 就看它 —— 否则电池 / 温度这种不受总开关约束的图标会连同视图一起被 hidden 掉。
// 定义表是唯一真源：以后再加图标，这里自动跟上，不用改。
- (BOOL)cacAnyUserIconOn {
    const CACIconDef *defs = CACIconDefs();
    for (size_t i = 0; i < CACIconDefCount(); i++) {
        const CACIconDef *d = &defs[i];
        if (!d->showKey) continue;
        if (d->hideKey &&
            [CACPrefs boolForKey:[NSString stringWithUTF8String:d->hideKey] def:NO]) continue;
        if ([CACPrefs boolForKey:[NSString stringWithUTF8String:d->showKey]
                             def:CACIconDefaultOn(d)]) return YES;
    }
    return NO;
}

// 视图树兜底：把「当前可见的 item 视图」的 identifier/类名收集成关键字集合
//
// ★ v0.9.27：宿主子树里捞不到系统 item 时，**逐级扩大搜索范围**
//   （宿主 → 本视图所在窗口 → 本进程所有窗口）。
//   为什么：有些进程用的是「App 兜底宿主」（本进程找不到状态栏视图时自家窗口顶部的
//   透明条），或状态栏挂在**别的窗口**里 —— 只在宿主子树里找必然一无所获，
//   于是「跟随系统」拿不到任何依据、看着就像没生效。多扫几处，尽量把信号捞回来。
- (NSSet<NSString *> *)cacVisibleKeywordSet:(UIView *)statusBar {
    NSMutableSet<NSString *> *out = [NSMutableSet set];
    [self cacCollectKeywordsFrom:statusBar into:out];
    if (out.count == 0) [self cacCollectKeywordsFrom:self.window into:out];
    if (out.count == 0) {
        for (UIWindow *w in [self cacAllAppWindows]) {
            if (w == self.window) continue;
            [self cacCollectKeywordsFrom:w into:out];
            if (out.count) break;
        }
    }
    return out;
}

- (void)cacCollectKeywordsFrom:(UIView *)root into:(NSMutableSet<NSString *> *)out {
    if (!root || !out) return;
    for (UIView *v in [self cacVisibleSystemItems:root]) {
        NSString *ident = [self cacIdentifierOf:v];
        if ([ident isKindOfClass:[NSString class]] && ident.length) {
            [out addObject:[ident lowercaseString]];
        }
        NSString *cls = NSStringFromClass([v class]);
        if (cls.length) [out addObject:[cls lowercaseString]];
    }
}

/// ★ v0.9.75：真正的 `_UIStatusBar`（与「我们挂在哪」无关）。
/// 顶层模式 / 兜底宿主下，宿主不是状态栏，但数据（data / 系统 item）只能问它。
- (UIView *)cacFindRealStatusBar {
    Class sbClass = NSClassFromString(@"_UIStatusBar");
    for (UIWindow *w in [self cacAllAppWindows]) {
        UIView *v = [self cacSearchStatusBarIn:w depth:0 cls:sbClass];
        if (v) return v;
    }
    return nil;
}

- (UIView *)cacSearchStatusBarIn:(UIView *)v depth:(NSInteger)d cls:(Class)sbClass {
    if (!v || d > 10) return nil;
    if (sbClass && [v isKindOfClass:sbClass]) return v;
    for (UIView *sub in v.subviews) {
        UIView *r = [self cacSearchStatusBarIn:sub depth:d + 1 cls:sbClass];
        if (r) return r;
    }
    return nil;
}

// 本进程所有窗口（scene windows + 旧 API app.windows），用于扩大「系统 item」搜索范围
- (NSArray<UIWindow *> *)cacAllAppWindows {
    NSMutableArray<UIWindow *> *wins = [NSMutableArray array];
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        for (UIScene *sc in app.connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                if (w && ![wins containsObject:w]) [wins addObject:w];
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        for (UIWindow *w in app.windows) {
            if (w && ![wins containsObject:w]) [wins addObject:w];
        }
#pragma clang diagnostic pop
    } @catch (NSException *e) {}
    return wins;
}

// 在状态栏里找「当前可见」的系统图标 item 视图（只用于兜底判断，不再作为唯一依据）
- (NSArray<UIView *> *)cacVisibleSystemItems:(UIView *)statusBar {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    [self cacCollectItems:statusBar depth:0 into:out];
    return out;
}

- (void)cacCollectItems:(UIView *)view depth:(NSInteger)depth into:(NSMutableArray<UIView *> *)out {
    if (depth > 12 || out.count >= 24) return;
    @try {
        NSString *cn = NSStringFromClass([view class]);
        if (cn.length == 0) return;
        // ★ 类名条件放宽到 `StatusBar`：iOS 16/17 的 item view 叫
        //   `_UIStatusBarIndicatorLocationItemView` 这种 —— 里面**没有** `StatusBarItem`
        //   这个子串，旧条件会把绝大多数 item 直接筛掉（和 v0.9.16 那个「藏不掉定位」
        //   是同一类错误）。标识符能读出来才算数。
        if (!view.hidden && view.alpha > 0.1 && [cn containsString:@"StatusBar"]) {
            NSString *ident = [self cacIdentifierOf:view];
            if (ident.length > 0) [out addObject:view];
        }
        for (UIView *sub in view.subviews) {
            [self cacCollectItems:sub depth:depth + 1 into:out];
        }
    } @catch (NSException *e) {}
}

- (NSString *)cacIdentifierOf:(UIView *)view {
    id ident = nil;
    @try {
        id item = [view valueForKey:@"item"];
        if (item) {
            @try { ident = [item valueForKey:@"identifier"]; } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}
    if (!ident) {
        @try { ident = [view valueForKey:@"identifier"]; } @catch (NSException *e) {}
    }
    if (!ident) return nil;
    if ([ident isKindOfClass:[NSString class]]) return ident;
    @try {
        id s = [ident valueForKey:@"string"];
        if ([s isKindOfClass:[NSString class]] && [(NSString *)s length] > 0) return s;
    } @catch (NSException *e) {}
    NSString *desc = [ident description];
    if ([desc isKindOfClass:[NSString class]]) {
        return [desc stringByTrimmingCharactersInSet:
                [NSCharacterSet characterSetWithCharactersInString:@"<> \n"]];
    }
    return nil;
}

- (UIImageView *)cacSysIconViewAtIndex:(NSInteger)idx {
    while ((NSInteger)_sysIconViews.count <= idx) {
        UIImageView *iv = [self cacMakeImageView];
        iv.hidden = YES;
        [_sysIconViews addObject:iv];
    }
    return _sysIconViews[(NSUInteger)idx];
}

#pragma mark - 布局

- (void)layoutSubviews {
    [super layoutSubviews];
    @try {
        CGFloat W = self.bounds.size.width;
        CGFloat H = self.bounds.size.height;

        // ── 信号（主卡）──
        if (!_signalView.hidden && _signalView.image) {
            CGSize sz = [self cacScaledSize:_signalView.image.size scale:_sigSize];
            CGFloat x = 2 + _sigX;
            CGFloat y = (H - sz.height) / 2.0 + _sigY;
            _signalView.frame = CGRectMake(x, y, sz.width, sz.height);
        }

        // ── 副卡 ──
        if (!_secondaryView.hidden && _secondaryView.image) {
            CGSize sz = [self cacScaledSize:_secondaryView.image.size scale:_secSize];
            CGFloat x = 2 + _secX;
            CGFloat y = (H - sz.height) / 2.0 + _secY;
            if (_showSignal && !_signalView.hidden) {
                x = CGRectGetMaxX(_signalView.frame) + 3 + _secX;
            }
            _secondaryView.frame = CGRectMake(x, y, sz.width, sz.height);
        }

        // ── 数据图标 ──
        if (!_dataView.hidden && _dataView.image) {
            CGSize sz = [self cacScaledSize:_dataView.image.size scale:_dataSize];
            CGFloat x = 2 + _dataX;
            CGFloat y = (H - sz.height) / 2.0 + _dataY + _ccOffset;
            _dataView.frame = CGRectMake(x, y, sz.width, sz.height);
        }

        // ── WiFi ──
        if (!_wifiView.hidden && _wifiView.image) {
            CGSize sz = [self cacScaledSize:_wifiView.image.size scale:_wifiSize];
            CGFloat x = 2 + _wifiX;
            CGFloat y = (H - sz.height) / 2.0 + _wifiY;
            _wifiView.frame = CGRectMake(x, y, sz.width, sz.height);
        }

        // ── 电池图标（右侧）──
        if (!_batteryBGView.hidden) {
            CGSize sz = [self cacScaledSize:_batteryBGView.image.size scale:_batterySize];
            CGFloat x = W - sz.width - 2 - _batteryX;
            CGFloat y = (H - sz.height) / 2.0 + _batteryY;
            _batteryBGView.frame = CGRectMake(x, y, sz.width, sz.height);
            _batteryFillView.frame = _batteryBGView.frame;

            // 百分比文字：电池框右侧
            if (!_batteryPctLabel.hidden) {
                [_batteryPctLabel sizeToFit];
                CGFloat pw = _batteryPctLabel.bounds.size.width + 2;
                _batteryPctLabel.frame = CGRectMake(CGRectGetMinX(_batteryBGView.frame) - pw - _pctLeft,
                                                    (H - _batteryPctLabel.bounds.size.height) / 2.0 + _pctTop,
                                                    pw, _batteryPctLabel.bounds.size.height);
            }

            // 纯数字电池
            if (!_batteryTextLabel.hidden) {
                [_batteryTextLabel sizeToFit];
                CGFloat tw = _batteryTextLabel.bounds.size.width + 2;
                _batteryTextLabel.frame = CGRectMake(W - tw - 2 - _batteryX,
                                                     (H - _batteryTextLabel.bounds.size.height) / 2.0 + _batteryY,
                                                     tw, _batteryTextLabel.bounds.size.height);
            }
        }

        // ── 系统图标区（居中区域，按 iconAligneStyle 排列）──
        [self cacLayoutSystemIconsWithWidth:W height:H];

        // ★ v0.9.28：耳机电量 / 音量数值**不再单独布局**了 —— 它们现在是图标行里的
        //   「额外槽位」，由 cacLayoutSystemIconsWithWidth:height: 与图标一起排
        //   （见那边 v0.9.28 的注释：独立布局正是「数字浮在行上方 / 压住下一个图标」的来源）。
    } @catch (NSException *e) {}
}

// ★ v0.9.28：耳机电量 / 音量数值「挂在哪个图标后面」。
//
//   历史（两轮踩过的坑，千万别退回去）：
//     · v0.9.25：只设了文字 / 字号 / 颜色，**从没给过 frame** —— UILabel 是 CGRectZero，
//       0×0 = 屏幕上什么都没有（「耳机电量数字不显示」的真因）。
//     · v0.9.26：给了 frame，但 y 取 `(H - lh)/2`（**视图**竖直居中），而图标行会被
//       「避让刘海」整行下移、被 iconAlignV 顶到底 —— 于是数字**浮在图标行上方一整行**
//       （用户截图里那个飘在音量图标上面的 31% 就是这么来的）；
//       x 取 `maxX(锚点图标) + 2` 又必然**压在下一个图标上**（截图里 78% 压在耳机图标上）。
//
//   本版的口径：数值 = **紧跟锚点图标之后的额外槽位**，和图标一起交给 CACIconBarFrames
//   整行布局 —— 间距由布局保证（压不到邻居）、纵向自动与行心一致（浮不出去）。
- (UILabel *)cacValueLabelForIdent:(const char *)ident {
    if (!ident) return nil;
    if (strcmp(ident, "headphone") == 0) return _wantHpValue ? _headphonePowerLabel : nil;
    if (strcmp(ident, "volume")    == 0) return _wantVolValue  ? _volumeValueLabel    : nil;
    return nil;
}

- (CGSize)cacScaledSize:(CGSize)s scale:(CGFloat)scale {
    if (s.width < 1 || s.height < 1) return CGSizeMake(0, 0);
    return CGSizeMake(s.width * scale, s.height * scale);
}

// 图标条布局：算帧的活交给 CACIconHub 的纯函数（可在宿主机断言），这里只负责取参数。
- (void)cacLayoutSystemIconsWithWidth:(CGFloat)W height:(CGFloat)H {
    // ★ v0.9.87：通知中心里整行小图标都不画，也不参与布局（数值标签一并收起）
    if (_inNC) {
        for (UIImageView *iv in _sysIconViews) { iv.hidden = YES; }
        _headphonePowerLabel.hidden = YES;
        _volumeValueLabel.hidden    = YES;
        return;
    }
    NSMutableArray<UIImageView *> *shown = [NSMutableArray array];
    for (UIImageView *iv in _sysIconViews) {
        if (!iv.hidden && iv.image) [shown addObject:iv];
    }
    if (shown.count == 0) {
        // 「一个都没画出来」正是最需要诊断的那种情况（用户连着两轮就卡在这里）
        // ★ v0.9.28：数值标签一并藏掉 —— 它们的 hidden 只在「被排进这一行」时才置 NO，
        //   这一帧没有行就必须收起，否则会留着上一帧的 frame 停在屏幕上（脏帧）。
        _headphonePowerLabel.hidden = YES;
        _volumeValueLabel.hidden    = YES;
        [self cacAppendDiagLine:@"  → 布局：没有任何图标进入布局（全被上面的闸门挡了）"];
        [self cacMaybeDumpIconDiag];
        return;
    }

    NSMutableArray<NSNumber *> *aspects = [NSMutableArray arrayWithCapacity:shown.count];
    for (UIImageView *iv in shown) {
        CGSize sz = iv.image.size;
        CGFloat asp = (sz.width > 1 && sz.height > 1) ? (sz.width / sz.height) : 1.0;
        [aspects addObject:@(asp)];
    }

    // ★ v0.9.22：每个图标各自的高度倍率（小图标按 iconSmallScale 缩一圈），
    //   由「本帧画了哪些定义」(`_sysIconDefIdx`) 推出 —— 顺序与 shown 一一对应。
    NSMutableArray<NSNumber *> *defIdx = [NSMutableArray arrayWithCapacity:shown.count];
    for (NSUInteger k = 0; k < shown.count; k++) {
        [defIdx addObject:(k < _sysIconDefIdx.count) ? _sysIconDefIdx[k] : @(-1)];
    }
    NSArray<NSNumber *> *factors = CACIconHeightFactors(defIdx, _iconSmallScale);

    // ── ★ v0.9.28：把耳机电量 / 音量数值当成「紧随锚点图标之后的槽位」并进整行 ──
    //   为什么要并进来（而不是像以前那样单独钉一个 frame）：
    //     · 单独钉时 x = maxX(锚点图标) + 2 —— 图标间距只有 iconGap（默认 4pt），
    //       而数值本身十几 pt 宽 → 必然压在**下一个图标**上（用户截图：78% 压在耳机图标上）；
    //     · 单独钉时 y = 视图竖直居中 —— 图标行被「避让刘海」下移后，数字就浮在行上方
    //       （用户截图：31% 飘在音量图标上面一整行）。
    //   并进整行之后：间距由布局统一给（压不到邻居）、y 与同排图标共享行心（浮不出去）。
    //   槽位序列用 owner 记「这个槽是图标（≥0，shown 下标）还是标签（<0，-(序号+1)）」。
    _headphonePowerLabel.hidden = YES;      // 先全藏，被排进这一行的再显出来（唯一写入点）
    _volumeValueLabel.hidden    = YES;

    const CACIconDef *allDefs = CACIconDefs();
    size_t allCount = CACIconDefCount();
    CGFloat barHEst = MAX(_iconBarHeight * _iconScale, 4.0);

    NSMutableArray<NSNumber *> *slotAspect = [NSMutableArray arrayWithCapacity:shown.count + 2];
    NSMutableArray<NSNumber *> *slotFactor = [NSMutableArray arrayWithCapacity:shown.count + 2];
    NSMutableArray<NSNumber *> *slotOwner  = [NSMutableArray arrayWithCapacity:shown.count + 2];
    NSMutableArray<UILabel  *> *slotLabels = [NSMutableArray arrayWithCapacity:2];
    NSMutableSet<UILabel *>    *slotPlaced = [NSMutableSet setWithCapacity:2];

    // 把一个数值标签追加成一个槽位（宽高比 = 它自己的文字尺寸；高度倍率让槽高 ≈ 文字高）
    void (^appendLabelSlot)(UILabel *) = ^(UILabel *lbl) {
        if (!lbl) return;
        [lbl sizeToFit];
        CGFloat lh = MAX(lbl.bounds.size.height, 1.0);
        CGFloat lw = MAX(lbl.bounds.size.width + 2.0, 1.0);
        [slotLabels addObject:lbl];
        [slotAspect addObject:@(lw / lh)];
        [slotFactor addObject:@(lh / barHEst)];
        [slotOwner  addObject:@(-(NSInteger)slotLabels.count)];
        [slotPlaced addObject:lbl];
    };

    for (NSUInteger k = 0; k < shown.count; k++) {
        [slotAspect addObject:aspects[k]];
        [slotFactor addObject:factors[k]];
        [slotOwner  addObject:@((NSInteger)k)];

        NSInteger di = defIdx[k].integerValue;
        const CACIconDef *d = (di >= 0 && (size_t)di < allCount) ? &allDefs[(size_t)di] : NULL;
        UILabel *lbl = d ? [self cacValueLabelForIdent:d->ident] : nil;
        if (lbl) appendLabelSlot(lbl);
    }
    // ★ v0.9.70：**不再把数值补到整行末尾**。
    //   用户反馈「音量数值开启的时候，蓝牙后面有个灰色的百分号」—— 那就是这条兜底造成的：
    //   音量图标默认是关的，于是数值槽位被追加到最后一个图标（蓝牙）之后，
    //   屏幕上就成了孤零零一个「%」（数字被行内挤掉 / 颜色又不搭）。
    //   数值的语义是「这个图标的读数」：锚点图标不在，就一起不显示。
    if (_wantHpValue && ![slotPlaced containsObject:_headphonePowerLabel])
        _headphonePowerLabel.hidden = YES;
    if (_wantVolValue && ![slotPlaced containsObject:_volumeValueLabel])
        _volumeValueLabel.hidden = YES;

    NSArray<NSNumber *> *slotAspects = slotAspect;
    NSArray<NSNumber *> *slotFactors = slotFactor;

    // ★ v0.9.22：布局入参打包成结构体（见 CACIconHub.h 的 CACIconBarSpec）。
    //   刘海升级成「矩形」、两侧内缩用系统原图标实测值（躲开屏幕圆角）。
    CACIconBarSpec spec;
    spec.zone      = _iconAlign;                 // 1 左 / 2 中 / 3 右
    spec.barH      = _iconBarHeight * _iconScale;
    spec.gap       = _iconGap;
    spec.ox        = _iconOriginX;
    spec.oy        = _iconOriginY;
    spec.bounds    = CGSizeMake(W, H);
    spec.notchRect = _iconAvoidNotch ? _notchRect : CGRectZero;
    spec.vAlign    = _iconAlignV;                // 0 顶 / 1 中 / 2 底
    spec.leftInset = _sysLeftInset;              // 0 = 没测到，布局层用兜底 6pt
    spec.rightInset= _sysRightInset;

    // ★ v0.9.72：右侧「自定义电池」是**同一层里的另一块**（_batteryBGView），
    //   它贴右边缘画，而图标条 zone=右 也贴右边缘排 —— 两者各画各的、互不知情，
    //   一开「跟随系统」多出电池 / 温度两个图标时就叠在一起（用户截图：电池压温度）。
    //   这里把图标条的右边界让到电池模块左侧，从结构上保证不可能重叠。
    if (!_batteryBGView.hidden && _batteryBGView.image && W > 20.0) {
        CGFloat limit = CGRectGetMinX(_batteryBGView.frame) - 4.0;   // 电池左边再留 4pt
        if (limit > 8.0) {
            CGFloat need = W - limit;                 // 需要让出的宽度
            if (need > spec.rightInset) spec.rightInset = need;
        }
    }

    // ★ v0.9.28：整行 = 图标槽位 + 数值槽位（同一个坐标系、同一套间距）
    NSArray<NSValue *> *frames = CACIconBarFrames(slotAspects, slotFactors, spec);
    NSUInteger n = MIN(frames.count, slotOwner.count);

    for (NSUInteger i = 0; i < n; i++) {
        CGRect f = frames[i].CGRectValue;
        NSInteger owner = slotOwner[i].integerValue;
        if (owner >= 0) {
            // ── 图标槽位 ──
            if ((NSUInteger)owner >= shown.count) continue;
            shown[(NSUInteger)owner].frame = f;
            // 记录最终帧：用来判断「算出来了但落在可视区外 / 只有 0 宽高」这类隐形失败
            [self cacAppendDiagLine:[NSString stringWithFormat:@"  → 帧[%lu] %@  显示尺寸=%@",
                                     (unsigned long)i, NSStringFromCGRect(f),
                                     NSStringFromCGSize(shown[(NSUInteger)owner].bounds.size)]];
        } else {
            // ── 数值槽位（耳机电量 / 音量）──
            //   左对齐到槽位起点、**纵向取行心** —— 与同排图标共享行心，
            //   所以无论整行被「避让刘海」下移多少、被 iconAlignV 顶到哪，数字都跟着走。
            NSUInteger li = (NSUInteger)(-owner - 1);
            if (li >= slotLabels.count) continue;
            UILabel *lbl = slotLabels[li];
            [lbl sizeToFit];
            CGFloat lh = MAX(lbl.bounds.size.height, 1.0);
            CGFloat lw = MAX(lbl.bounds.size.width + 2.0, 1.0);

            // ★★★ v0.9.89：**数值标签绝不许越出自己的槽位**。
            //
            //   用户反馈：「显示音量图标会有重叠显示 % 号，然后和系统还有冲突」。
            //   机制（不是猜，是这一段的算术必然结果）：
            //     · 打开音量图标后，行里多了一个「62%」槽位；
            //     · 整行一超宽，CACIconBarFrames 会**等比缩小 barH**（见那边的 770 行）；
            //     · 标签的高度倍率是 lh/barHEst，于是它拿到的槽宽也跟着缩小；
            //     · 但下面旧代码写的是 `lbl.frame = (x, midY-lh/2, lw, lh)` ——
            //       **宽度仍用 sizeToFit 的 lw**，完全无视槽位被缩成多窄。
            //     · 结果：标签右半截（往往就是那个 %）压到下一个图标 / 下一个数值上。
            //
            //   现在：宽度夹到槽宽（配合 cacMakeLabel 里打开的 adjustsFontSizeToFitWidth
            //   自动缩字号）；缩到 0.55 倍还放不下就**整条不画** ——
            //   宁可少一个数字，也绝不画出一个孤零零的「%」。
            CGFloat slotW = CGRectGetWidth(f);
            if (slotW < 1.0) {
                lbl.hidden = YES;
                [self cacAppendDiagLine:[NSString stringWithFormat:
                    @"  ⚠️ 数值[%@] 槽宽为 0，已隐藏（防 %% 压到邻居）",
                    lbl == _headphonePowerLabel ? @"耳机电量" : @"音量"]];
                continue;
            }
            if (slotW < lw * 0.55) {
                lbl.hidden = YES;
                [self cacAppendDiagLine:[NSString stringWithFormat:
                    @"  ⚠️ 数值[%@] 槽宽 %.1f < 文字 %.1f×0.55，已隐藏（否则只剩一个 %%）",
                    lbl == _headphonePowerLabel ? @"耳机电量" : @"音量", slotW, lw]];
                continue;
            }
            CGFloat drawW = MIN(lw, slotW);
            lbl.hidden = NO;
            lbl.frame = CGRectMake(f.origin.x, CGRectGetMidY(f) - lh / 2.0, drawW, lh);
            [self cacAppendDiagLine:[NSString stringWithFormat:
                @"  → 数值[%@] %@  文本=%@（槽宽 %.1f / 文字宽 %.1f）",
                lbl == _headphonePowerLabel ? @"耳机电量" : @"音量",
                NSStringFromCGRect(lbl.frame), lbl.text ?: @"(空)", slotW, lw]];
        }
    }

    // ★ v0.9.27：布局返回的帧数 < 槽位数时（容器还没布局好 / 宽度异常等），多出来的必须**藏起来**。
    //   否则它们会保留**上一帧的旧 frame** —— 与新帧的图标叠在一起，
    //   用户看到的就是「覆盖图层 / 错位」。宁可这一帧少画几个，也绝不留脏帧。
    //   ★ v0.9.28：现在按「槽位」而不是「图标」计数（数值槽位也在里面）。
    if (frames.count < slotOwner.count) {
        for (NSUInteger i = frames.count; i < slotOwner.count; i++) {
            NSInteger owner = slotOwner[i].integerValue;
            if (owner >= 0) {
                if ((NSUInteger)owner < shown.count) shown[(NSUInteger)owner].hidden = YES;
            } else {
                NSUInteger li = (NSUInteger)(-owner - 1);
                if (li < slotLabels.count) slotLabels[li].hidden = YES;
            }
            [self cacAppendDiagLine:[NSString stringWithFormat:
                @"  ⚠️ 帧数(%lu) < 槽位数(%lu)：第 %lu 个起已隐藏（防脏帧重叠）",
                (unsigned long)frames.count, (unsigned long)slotOwner.count, (unsigned long)i]];
        }
    }
    [self cacMaybeDumpIconDiag];
}

#pragma mark - 图标条诊断落盘

// 往本帧决策表里追加一行（只有「显示调试边框」开着时才有容器，否则是空操作）
- (void)cacAppendDiagLine:(NSString *)line {
    if (!(_sysDebugBorder || _sysTreeDump) || !line) return;
    _iconDiag = _iconDiag.length
        ? [_iconDiag stringByAppendingFormat:@"\n%@", line] : line;
}

// 把「本帧图标条决策表」写到
//   /var/mobile/Library/Preferences/com.dev.callassiststatusbar.icons-<进程名>.txt
// 只在「显示调试边框」打开时写，且**最多 5 秒一次**（内容不变就不写）。
//
// ★ 为什么值得做：这类「开关开了却看不到图标」的问题**只在设备上复现**，
//   而以前只能靠用户口述 + 猜。有了这张表，一眼就能看出卡在哪一道闸门：
//   没被允许 / 被判成不在用 / 素材加载失败 / 布局落到可视区外。
- (void)cacMaybeDumpIconDiag {
    // 两种情况写盘：
    //   ① 用户打开了「显示调试边框」（想主动排查）；
    //   ② **主题目录不可用** —— 这时素材类图标必然画不出来，属于「必须留证据」，
    //      不能等用户去开那个开关（他根本不知道有它）。有了这条，下次出问题
    //      直接从文件里就能看到「主题目录解析到了哪儿、有没有存在」。
    BOOL forced = !_themePathUsable;
    if (!_sysDebugBorder && !forced) return;
    if (_iconDiag.length == 0) return;

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSTimeInterval gap = _sysDebugBorder ? 5.0 : 60.0;
    if (_lastIconDiagDump > 0 && (now - _lastIconDiagDump) < gap) return;
    if ([_iconDiag isEqualToString:_lastIconDiagText]) return;   // 内容没变不必重复写
    _lastIconDiagDump = now;

    @try {
        const char *pn = getprogname();
        NSString *proc = pn ? [NSString stringWithUTF8String:pn] : @"unknown";
        NSString *hdr = [NSString stringWithFormat:
                         @"\n\n==== %@  进程=%@  pid=%d  视图hidden=%d  宿主=%@(%p)  bounds=%@\n",
                         [NSDate date], proc, (int)getpid(), (int)self.hidden,
                         self.superview ? NSStringFromClass([self.superview class]) : @"(nil)",
                         (void *)self.superview,
                         NSStringFromCGSize(self.bounds.size)];
        NSString *all = [hdr stringByAppendingString:_iconDiag];

        NSString *path = [NSString stringWithFormat:kCACIconDiagPathFmt, proc];
        NSString *old = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL] ?: @"";
        NSString *merged = [old stringByAppendingString:all];
        if (merged.length > 200000) merged = all;      // 太大就只留最新一段
        [merged writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        _lastIconDiagText = [_iconDiag copy];
    } @catch (NSException *e) {}
}

#pragma mark - 刘海几何 / 系统原图标内缩

// 找到「真正的状态栏视图」：优先用外面传进来的 / 缓存的，其次沿 superview 往上找。
// 为什么要有这个：`visualProvider`（刘海几何的权威来源）挂在 `_UIStatusBar` 上，
// 而本视图在挂载完成前 superview 还是 nil。
- (UIView *)cacStatusBarHost:(UIView *)hint {
    @try {
        if (hint && [hint isKindOfClass:[UIView class]] && hint.window) return hint;
        UIView *v = self.superview;
        NSInteger guard = 0;
        while (v && guard++ < 8) {
            NSString *cls = NSStringFromClass([v class]);
            if ([cls isEqualToString:@"_UIStatusBar"] || [cls isEqualToString:@"UIStatusBar"]) return v;
            v = v.superview;
        }
        if (hint) return hint;
    } @catch (NSException *e) {}
    return nil;
}

// 刘海矩形**不靠猜**：`_UIStatusBar.visualProvider`
// （`_UIStatusBarVisualProvider_FixedSplit` 及其子类，如 13 Pro Max 用的 Split1080_Wide）
// 自己就实现了 `-notchSize`（CGSize）与 `-notchRect`（CGRect）—— 系统在用的权威值。
// 拿不到时由 CACNotchRectResolve 从安全区兜底推算。
//
// ★ v0.9.22 从「只有尺寸」升级成「矩形」：用户报「设置中间位置时避让刘海看不到、
//   被遮挡了」（iPhone 13 Pro Max）。旧实现只认 notchSize，拿不到就退化成「死中心」，
//   而正中就是刘海 → 图标被摄像头那块黑区盖住。现在即使 provider 什么都不给，
//   也会用「顶部安全区 ≥ 44」推出一个（**偏保守**的）刘海矩形。
- (CGRect)cacNotchRect:(UIView *)hint {
    CGRect rect = CGRectZero;
    CGSize size = CGSizeZero;
    @try {
        id host = [self cacStatusBarHost:hint];
        id vp = nil;
        @try { if (host) vp = [host valueForKey:@"visualProvider"]; } @catch (NSException *e) {}
        if (!vp) { @try { vp = [self.superview valueForKey:@"visualProvider"]; } @catch (NSException *e) {} }

        if (vp) {
            SEL selRect = NSSelectorFromString(@"notchRect");
            if ([vp respondsToSelector:selRect]) {
                CGRect (*f)(id, SEL) = (CGRect (*)(id, SEL))[vp methodForSelector:selRect];
                @try { rect = f(vp, selRect); } @catch (NSException *e) {}
            }
            SEL selSize = NSSelectorFromString(@"notchSize");
            if ([vp respondsToSelector:selSize]) {
                CGSize (*f)(id, SEL) = (CGSize (*)(id, SEL))[vp methodForSelector:selSize];
                @try { size = f(vp, selSize); } @catch (NSException *e) {}
            }
        }
    } @catch (NSException *e) {}

    // 顶部安全区：状态栏自己的最准（它就是刘海高度那一档），拿不到退回窗口的
    CGFloat top = 0;
    @try { top = self.superview.safeAreaInsets.top; } @catch (NSException *e) {}
    if (top < 1.0) { @try { top = self.window.safeAreaInsets.top; } @catch (NSException *e) {} }

    CGSize bounds = self.bounds.size;
    if (bounds.width < 10) bounds.width = [UIScreen mainScreen].bounds.size.width;
    if (bounds.height < 10) bounds.height = 47.0;

    return CACNotchRectResolve(rect, size, bounds, top);
}

/// ★ v0.9.22：量一下「系统自己那几个状态栏图标」占的左右内缩。
///
/// 用户的话：「在左边的位置时候靠左上角……右侧显示网络图标电池温度**参考原版的位置**」。
/// 原版那几个图标并不贴在屏幕物理边缘 —— iPhone 的屏幕四角是圆角，
/// y≈8pt 那一行上 x < 约 21pt 的地方**在屏幕之外**（被圆角切掉）。
/// 固定写 6pt（旧实现）就有两个毛病：
///   ① 左侧不够「贴角」，右侧也不够「贴角」；
///   ② 但真要贴到 x=1，图标会被圆角切掉一块，用户看到的是「图标缺了一角 / 看不见」。
/// 所以直接**沿用系统自己算好的内缩**：状态栏里那些非本插件的 item view，
/// 取最左的 minX 与最右的 maxX，就是原版的左右内缩。
//
// 量不到（状态栏还没建好 / 系统把 item 全藏了）时留 0，由布局层用兜底值 6pt。
- (void)cacSystemClusterInsets:(UIView *)statusBar {
    _sysLeftInset = 0;
    _sysRightInset = 0;
    UIView *host = [self cacStatusBarHost:statusBar];
    if (!host) return;
    CGFloat W = host.bounds.size.width;
    if (W < 10) return;

    CGFloat minX = CGFLOAT_MAX, maxX = -CGFLOAT_MAX;
    @try {
        for (UIView *v in host.subviews) {
            if (!v || v.hidden) continue;
            if ([v isKindOfClass:[CACIconThemeView class]]) continue;   // 自己画的图标条，不算
            NSString *cls = NSStringFromClass([v class]);
            if ([cls hasPrefix:@"CAC"]) continue;                       // 本插件其它视图也不参与
            CGRect f = v.frame;
            if (f.size.width < 1.0 || f.size.height < 1.0) continue;
            if (f.origin.x < -1.0) continue;
            if (minX > f.origin.x) minX = f.origin.x;
            if (CGRectGetMaxX(f) > maxX) maxX = CGRectGetMaxX(f);
        }
    } @catch (NSException *e) {}

    if (minX < CGFLOAT_MAX && minX >= 0.0 && minX < W * 0.4) _sysLeftInset = minX;
    if (maxX > -CGFLOAT_MAX && maxX <= W + 0.5 && (W - maxX) < W * 0.4) _sysRightInset = W - maxX;
}

#pragma mark - 数据兜底（拿不到 _UIStatusBar.data 时走视图树）

- (NSInteger)cacFallbackSignalBars:(UIView *)statusBar {
    NSInteger bars = -1;
    @try {
        id cell = [self cacFindItemView:statusBar identifiers:@[@"cellular", @"signal", @"mainBattery"]];
        id v = [cell valueForKey:@"numberOfActiveBars"];
        if (!v) v = [cell valueForKey:@"bars"];
        if (v) bars = [v integerValue];
    } @catch (NSException *e) {}
    return bars;
}

- (NSInteger)cacFallbackWifiBars:(UIView *)statusBar {
    @try {
        id w = [self cacFindItemView:statusBar identifiers:@[@"wifi"]];
        id v = [w valueForKey:@"signalStrengthBars"];
        if (!v) v = [w valueForKey:@"bars"];
        if (v) return [v integerValue];
    } @catch (NSException *e) {}
    return -1;
}

- (NSString *)cacFallbackDataType:(UIView *)statusBar {
    @try {
        id cell = [self cacFindItemView:statusBar identifiers:@[@"cellular", @"signal"]];
        id t = [cell valueForKey:@"typeString"];
        if (!t) t = [cell valueForKey:@"displayType"];
        if (!t) t = [cell valueForKey:@"text"];
        if ([t isKindOfClass:[NSString class]] && [(NSString *)t length] > 0) return t;
    } @catch (NSException *e) {}
    return @"";
}

- (NSInteger)cacFallbackSecondaryBars:(UIView *)statusBar {
    @try {
        NSArray<UIView *> *items = [self cacVisibleSystemItems:statusBar];
        for (UIView *v in items) {
            NSString *ident = [self cacIdentifierOf:v];
            NSString *l = [ident lowercaseString];
            if ([l containsString:@"secondary"] || [l containsString:@"sim2"] ||
                [l containsString:@"dual"]) {
                id b = [v valueForKey:@"bars"];
                if (!b) b = [v valueForKey:@"signalStrengthBars"];
                if (b) return [b integerValue];
            }
        }
    } @catch (NSException *e) {}
    return -1;
}

// ★ v0.9.27：耳机电量兜底。原来只找 identifier 含 "headphone" 的 item 视图、
//   且只读 `batteryLevel`（0~1）。两个坑：
//     ① 类名过滤写死 "StatusBarItem"（见 cacFindItemView:），而 iOS 16/17 的 item 视图类名是
//        `_UIStatusBarIndicatorHeadphoneItemView` —— **不含** `StatusBarItem` 子串，
//        于是这条兜底从来没命中过（和 v0.9.16「藏不掉定位」是同一类错误）；
//     ② 电量可能在 item 自己身上，也可能在它的 `batteryEntry` 里，且有的版本给的是 0~100。
//   现在：类名过滤放宽到 "StatusBar"；identifier 认 headphone/headset；两处都读、两种量纲都认。
- (NSInteger)cacFallbackHeadphonePct:(UIView *)statusBar {
    @try {
        id hp = [self cacFindItemView:statusBar identifiers:@[@"headphone", @"headset"]];
        if (!hp) return -1;
        id v = [hp valueForKey:@"batteryLevel"];
        if (!v) {
            id be = [hp valueForKey:@"batteryEntry"];
            if (be) v = [be valueForKey:@"batteryLevel"];
        }
        if (v && [v respondsToSelector:@selector(doubleValue)]) {
            double d = [v doubleValue];
            if (d > 0 && d <= 1.0)   return (NSInteger)llround(d * 100.0);   // 0~1 比值
            if (d > 1.0 && d <= 100.0) return (NSInteger)llround(d);          // 已是百分数
        }
    } @catch (NSException *e) {}
    return -1;
}

// ★ v0.9.27：音量兜底 —— `_UIStatusBarData.volumeEntry` 拿不到时（第三方 App 常见，
//   见用户日志：数据源整个不可信），直接读**系统全局输出音量**（与状态栏无关、任何进程都能读）：
//     ① AVSystemController（私有，Celestial/MediaExperience）—— 最准，优先；
//     ② AVAudioSession.outputVolume —— 公开，作后备。
// ★ v0.9.28：实现已**整体搬到 `CACProbe.h` 的 `CACProbeVolumePct()`** —— 因为音量现在有
//   两个用处（① 音量图标后面那个数值；② 「跟随系统」判定音量图标该不该出现），
//   两处必须是同一份读数。留这个薄封装只为兼容旧调用点，避免「同一语义两处实现」
//   （本项目反复栽在这一类问题上）。
- (NSInteger)cacFallbackVolumePct {
    return CACProbeVolumePct(NULL);
}

// 按 identifier 关键字找 item 视图
- (UIView *)cacFindItemView:(UIView *)view identifiers:(NSArray<NSString *> *)keywords {
    __block UIView *found = nil;
    [self cacFindItemView:view depth:0 identifiers:keywords found:&found];
    return found;
}

- (void)cacFindItemView:(UIView *)view depth:(NSInteger)depth
            identifiers:(NSArray<NSString *> *)keywords found:(UIView * __strong *)found {
    if (depth > 12 || *found) return;
    @try {
        NSString *cn = NSStringFromClass([view class]);
        // ★ v0.9.27：过滤子串从 "StatusBarItem" 放宽到 "StatusBar" —— iOS 16/17 的 item 视图
        //   类名是 `_UIStatusBarIndicatorHeadphoneItemView` / `_UIStatusBarCellularItemView` 这类，
        //   **不含** `StatusBarItem` 子串，旧条件把绝大多数 item 直接筛掉（兜底永远返回 nil）。
        //   与 cacCollectItems: 的口径保持一致。
        if (cn.length > 0 && [cn containsString:@"StatusBar"]) {
            NSString *ident = [self cacIdentifierOf:view];
            NSString *l = [ident lowercaseString];
            for (NSString *kw in keywords) {
                if ([l containsString:kw]) { *found = view; return; }
            }
        }
        for (UIView *sub in view.subviews) {
            [self cacFindItemView:sub depth:depth + 1 identifiers:keywords found:found];
            if (*found) return;
        }
    } @catch (NSException *e) {}
}

- (BOOL)cacIsLockScreen {
    @try {
        Class m = NSClassFromString(@"SBLockScreenManager");
        if (!m) return NO;
        SEL sShared = NSSelectorFromString(@"sharedInstance");
        SEL sLock = NSSelectorFromString(@"isLockScreenShowing");
        if (![m respondsToSelector:sShared]) return NO;
        id inst = ((id (*)(id, SEL))objc_msgSend)((id)m, sShared);
        if (inst && [inst respondsToSelector:sLock]) {
            return ((BOOL (*)(id, SEL))objc_msgSend)(inst, sLock);
        }
    } @catch (NSException *e) {}
    return NO;
}

// ★ v0.9.26：下拉控制中心（Control Center）是否正在显示。
//   控制中心只在 SpringBoard 进程里存在，先按进程名拦一道（与 CACIsCoverSheetView 同思路）；
//   然后看本视图所在窗口 / 视图树类名里是否带「ControlCenter / CCUI」——命中即认定在控制中心里。
- (BOOL)cacIsControlCenterVisible {
    @try {
        const char *p = getprogname();
        if (!p || strcmp(p, "SpringBoard") != 0) return NO;

        // ① 本视图所在窗口类名带 ControlCenter / CCUI
        UIWindow *w = self.window;
        if (w) {
            NSString *wc = NSStringFromClass([w class]) ?: @"";
            if ([wc containsString:@"ControlCenter"] || [wc containsString:@"CCUI"]) return YES;
        }

        // ② 沿视图树往上找（到 UIWindow 为止，免得误判普通界面）
        UIView *v = self;
        for (int i = 0; i < 16 && v; i++) {
            NSString *cls = NSStringFromClass([v class]) ?: @"";
            if ([cls containsString:@"ControlCenter"] || [cls containsString:@"CCUI"]) return YES;
            if ([v isKindOfClass:[UIWindow class]]) break;
            v = v.superview;
        }
    } @catch (NSException *e) {}
    return NO;
}

// ★ v0.9.26：当前音量（0~100）。读 `_UIStatusBarData.volumeEntry.rawValue`
//   （rawValue 是 0.0~1.0 比值，×100 即百分比）。拿不到 / 静音(rawValue=0) 返回 -1 = 未知（不显示）。
- (NSInteger)cacVolumePercent:(id)data statusBar:(UIView *)statusBar {
    @try {
        id v = [data valueForKey:@"volumeEntry"];
        if (v) {
            id rv = [v valueForKey:@"rawValue"];
            if (rv && [rv respondsToSelector:@selector(doubleValue)]) {
                double r = [rv doubleValue];
                if (r > 0) return (NSInteger)llround(r * 100.0);
            }
        }
    } @catch (NSException *e) {}
    return -1;
}

// ★ v0.9.26：跟随系统显隐的中文诊断（用户要求：处理 / 诊断信息用中文显示）。
//   追加到 _iconDiag（cacRenderSignal: 已经把本帧决策表写进去了），最终由 cacMaybeDumpIconDiag 落盘。
//   内容：数据源是否可信 + 跟随系统开关 + 每个带 entryKey 的图标「开 / 关 / 未知」三态。
- (void)cacAppendFollowDiag:(id)data {
    if (!(_sysDebugBorder || _sysTreeDump || !_themePathUsable)) return;

    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    [lines addObject:@"\n—— 跟随系统状态自动显隐 · 诊断 ——"];
    BOOL usable = CACDataUsable(data);
    NSSet<NSString *> *vk = [self cacVisibleKeywordSet:[self cacStatusBarHost:nil]];
    NSMutableArray<NSString *> *kwSample = [NSMutableArray array];
    for (NSString *kw in [[vk allObjects] sortedArrayUsingSelector:@selector(compare:)]) {
        [kwSample addObject:kw];
        if (kwSample.count >= 12) break;
    }
    [lines addObject:[NSString stringWithFormat:
        @"数据源(_UIStatusBarData) = %@（「跟随系统」的一路可信依据）",
        usable ? @"可信（existingEntryKeys 非空）"
                : @"不可信 / 取不到（第三方 App 常见）"]];
    [lines addObject:[NSString stringWithFormat:
        @"状态栏视图树 = %@（%lu 个可读条目：%@）（★ v0.9.27：数据源不可信时它才是权威）",
        vk.count ? @"可读" : @"读不到", (unsigned long)vk.count,
        kwSample.count ? [kwSample componentsJoinedByString:@","] : @"—"]];
    [lines addObject:[NSString stringWithFormat:@"跟随系统开关 = %@", _iconFollowSystem ? @"开" : @"关"]];

    // ★ v0.9.28：系统功能状态探针 —— 「跟随系统」最硬的一路依据（与状态栏可不可读无关）
    [lines addObject:@"—— 系统功能状态探针（直接问系统：蓝牙 / 闹钟 / 耳机 / 音量…）——"];
    [lines addObject:[NSString stringWithFormat:
        @"探针可用=%@（索引按定义表；问不到的一律不算数，绝不拿「问不到」当「没在用」）",
        _probesValid ? @"是" : @"否（定义表比缓存上限还长）"]];
    [lines addObject:@"各图标三态（探针：在用/不在用/问不到 ｜ entry：开/关/未知）："];
    const CACIconDef *defs = CACIconDefs();
    for (size_t i = 0; i < CACIconDefCount(); i++) {
        const CACIconDef *d = &defs[i];
        if (!d->ident) continue;
        NSString *probeTxt = @"（无探针）";
        if (_probesValid && i < kCACMaxProbes) {
            int8_t pr = _probes[i];
            probeTxt = (pr == 1) ? @"在用" : (pr == 0 ? @"不在用" : @"问不到");
        }
        NSString *entryTxt = @"—";
        if (d->entryKey) {
            NSInteger tri = CACEntryTri(data, d->entryKey);
            entryTxt = (tri == 1) ? @"开" : (tri == 0) ? @"关" : @"未知";
        }
        [lines addObject:[NSString stringWithFormat:@"  %-12s 探针=%-6@ entry=%@",
                          d->ident, probeTxt, entryTxt]];
    }

    // 两个「数值」类读数的来源 —— 「耳机电量没获取到 / 音量数值不显示」这两个反馈，
    // 有了这两行就能一句话分清是「读不到」还是「读到了但没画」。
    NSString *hpSrc = nil, *volSrc = nil;
    NSInteger hp = CACProbeHeadphonePct(&hpSrc);
    NSInteger vol = CACProbeVolumePct(&volSrc);
    [lines addObject:[NSString stringWithFormat:
        @"耳机电量 = %@（探针来源：%@ ｜ 本帧显示用来源：%@）",
        hp >= 0 ? [NSString stringWithFormat:@"%ld%%", (long)hp] : @"读不到",
        hpSrc ?: @"—", _hpValueSrc ?: @"—"]];
    [lines addObject:[NSString stringWithFormat:
        @"音量数值 = %@（探针来源：%@ ｜ 本帧显示用来源：%@）",
        vol >= 0 ? [NSString stringWithFormat:@"%ld%%", (long)vol] : @"读不到",
        volSrc ?: @"—", _volValueSrc ?: @"—"]];

    // ★ v0.9.76：三行「一句话定性」——
    //   ① 本视图到底画了什么（别拿全局并集当答案）
    //   ② 系统渲染决策钩子装没装上（装不上 → live 判据整条失效，会退回 entry/探针）
    //   ③ 系统最近问过哪些 item（「关掉了还显示」十有八九是这里挂着一条几十秒前的「开」）
    [lines addObject:[NSString stringWithFormat:@"本视图本帧画的 = %@",
                      _lastDrawn.length ? _lastDrawn : @"（空）"]];
    [lines addObject:[NSString stringWithFormat:@"系统渲染决策钩子 = %ld 个类（0 = 没装上，live 判据失效）",
                      (long)[CACIconFilter installedHookCount]]];
    [lines addObject:[NSString stringWithFormat:@"系统问过的 entry = %@",
                      [[CACIconFilter shared] liveEntriesDiag]]];

    NSString *seg = [lines componentsJoinedByString:@"\n"];
    _iconDiag = _iconDiag.length ? [_iconDiag stringByAppendingFormat:@"\n%@", seg] : seg;
}

/// ★ v0.9.76：把最近一帧的决策表交给 CACController（并进 tree-<进程>.txt）。
- (NSString *)iconDiagText {
    return _iconDiag;
}

@end
