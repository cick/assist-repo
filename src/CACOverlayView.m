//
//  CACOverlayView.m
//  CallAssistStatusBar v2
//
//  叠加层：一块铺满状态栏的透明 UIView，负责「电量」两个模块。
//  ★ v0.9.83：状态栏网速（isStateSpeed 那一套）与非刘海机型的下半截时间/网速
//    已按要求整体删除 —— 网速只保留「悬浮窗网速」（CACFloatSpeed）。
//    时间由 CACTimeHook 直接接管系统时间标签，不走这里。
//

#import "CACOverlayView.h"
#import "CACPrefs.h"
#import "CALunar.h"
#import "CACBattery.h"
#import "CACShared.h"          // ★ v0.9.85：CACSharedProcessIsSpringBoard
#import "CACFloatingShared.h"  // ★ v0.9.87：CACNotificationCenterPresented
#import "CACTimeDSL.h"
#import <math.h>
#import <objc/message.h>
#include <unistd.h>
#include <string.h>

typedef NS_ENUM(NSInteger, CACItemTag) {
    CACItemTime    = 1,
    CACItemBattery = 3,
};

@implementation CACOverlayView {
    UILabel *_timeLabel;
    UILabel *_batteryLabel;

    // ── 时间（键名与原版面板一致）──
    BOOL      _showTime;              // isShowTimeText
    BOOL      _timeEnglish;           // isShowTimeEnglish
    BOOL      _timeCalendarEnglish;    // isCalendarEnglish（日历英文语言）
    NSInteger _timeFormat;            // timeFormat
    BOOL      _timeCustomFormat;      // isTimeFormatSwitch
    NSString *_timeFormatParma;       // timeFormatParma
    BOOL      _timeModuleIndependent; // TimeFrameSet
    BOOL      _followIsland;          // isFollowSmartIsland
    BOOL      _timeLockScreen;        // isLockScreenShowTime
    BOOL      _timeDebugBorder;       // isShowTimeLableBorder
    CGFloat   _timeScale;             // timeFrameScaling
    CGFloat   _timeLineSpacing;       // timelineSpacing
    CGFloat   _timeOffX;              // timeFrameOriginLeft
    CGFloat   _timeOffY;              // timeFrameOriginTop
    CGFloat   _timeWidth;             // timeFrameSizeWidth
    CGFloat   _timeHeight;            // timeFrameSizeHeight
    NSInteger _timeAlign;             // timeAlignment

    // ── 电池 ──
    BOOL      _showBattery, _batterySign, _batteryBold, _batteryLowColorOn;
    NSInteger _batteryPos, _batteryLowThreshold;
    CGFloat   _batteryFontSize, _batteryOffX, _batteryOffY;
    UIColor  *_batteryLowColor;
    BOOL      _showTemp, _showCurrent, _showPower;

    // ── 电池（原版灵动岛 / 扩展功能）──
    UILabel  *_islandLabel;             // 灵动岛电池文本（isShowBT / isShowBattteryAlone / isShowBTDLDW）
    UIView   *_batteryBar;              // 柱状图（isShowColumnar）
    BOOL      _isShowBT;                // isShowBT 灵动岛电池显示
    CGFloat   _btStatusX, _btStatusY, _btStatusSize;   // batteryStatusTextX/Y/Size
    BOOL      _isShowBattteryAlone;     // isShowBattteryAlone 数字电量
    CGFloat   _aloneSize;               // isShowAloneSize
    BOOL      _isShowBTDLDW;            // isShowBTDLDW 灵动岛温度+电流
    NSInteger _dldwAlign;  BOOL _dldwBorder;
    NSString *_dldwPrefix;              // batteryDWDLTextPrefix（英文逗号分割：温度前缀,电流前缀）
    CGFloat   _dldwFrameW, _dldwFrameH, _dldwTextX, _dldwTextY, _dldwTextSize;
    BOOL      _isShowBTDL, _isShowBTDW, _isShowWats;   // 电流 / 温度 / 瓦数（原版键名）
    BOOL      _isShowExChange;          // isShowExChange 交换显示位置
    BOOL      _isShowColumnar;          // isShowColumnar 柱状显示
    CGFloat   _columnarTextSize;        // columnarTextSize
    BOOL      _isShowYSBTBorder;        // isShowYSBTBorder 电池框加深
    BOOL      _isBattteryFilling;  UIColor *_fillingColor;  CGFloat _fillingAlpha;
    BOOL      _isShowBreathe;      UIColor *_breatheColor;  CGFloat _breatheSpeed;
    BOOL      _isShowPowerColor;        // isShowPowerColor 不显示低电量颜色
    BOOL      _breatheAnimating;        // 当前是否正在呼吸动画中
    BOOL      _isCDNotLongPower;        // isCDNotLongPower 充电时不激活
    BOOL      _isLowLockScrren;         // isLowLockScrren 低电量自动锁屏
    BOOL      _isLongPower;             // isLongPower 始终保持电量低
    BOOL      _isChangePower;           // isChangePower 低电量开关
    NSInteger _changePowerH, _changePowerL;   // isChangePowerH/L 阈值

    // ── 通用 ──
    BOOL      _followDark, _textBorder, _commonDebugBorder;
    UIColor  *_globalColor;
    CGFloat   _globalFontSize, _contentOffsetY;

    // 灵动岛宽度缓存
    CGFloat   _islandWidth;
}

#pragma mark - 生命周期

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;

        _timeLabel    = [self cacMakeLabel:CACItemTime];
        _batteryLabel = [self cacMakeLabel:CACItemBattery];

        // 灵动岛电池文本（isShowBT / isShowBattteryAlone / isShowBTDLDW）
        _islandLabel = [self cacMakeLabel:4];
        // 柱状图（isShowColumnar）
        _batteryBar = [UIView new];
        _batteryBar.userInteractionEnabled = NO;
        _batteryBar.backgroundColor = [UIColor clearColor];
        _batteryBar.hidden = YES;
        [self addSubview:_batteryBar];

        [self reloadFromPrefs];
        [self tick];
    }
    return self;
}

- (UILabel *)cacMakeLabel:(NSInteger)tag {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.tag = tag;
    l.backgroundColor = [UIColor clearColor];
    l.textAlignment = NSTextAlignmentLeft;
    l.numberOfLines = 0;          // 允许 DSL 里的 {换行=1}
    l.lineBreakMode = NSLineBreakByClipping;
    l.userInteractionEnabled = NO;
    [self addSubview:l];
    return l;
}

// 绝不吃触摸
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil;
}

- (void)reloadFromPrefs {
    @try {
        // ── 时间（键名=原版设置面板）──
        _showTime          = [CACPrefs boolForKey:@"isShowTimeText"      def:NO];
        _timeEnglish       = [CACPrefs boolForKey:@"isShowTimeEnglish"   def:NO];
        _timeCalendarEnglish = [CACPrefs boolForKey:@"isCalendarEnglish" def:NO];
        _timeFormat        = [CACPrefs intForKey:@"timeFormat"           def:4];
        _timeCustomFormat  = [CACPrefs boolForKey:@"isTimeFormatSwitch"  def:NO];
        _timeFormatParma   = [CACPrefs stringForKey:@"timeFormatParma"
                                             def:@"{格式=HH:mm,大小=16,加粗=1}"];
        _timeModuleIndependent = [CACPrefs boolForKey:@"TimeFrameSet"        def:NO];
        _followIsland      = [CACPrefs boolForKey:@"isFollowSmartIsland" def:NO];
        _timeLockScreen    = [CACPrefs boolForKey:@"isLockScreenShowTime" def:NO];
        _timeDebugBorder   = [CACPrefs boolForKey:@"isShowTimeLableBorder" def:NO];
        _timeScale         = [CACPrefs floatForKey:@"timeFrameScaling"   def:1.0];
        _timeLineSpacing   = [CACPrefs floatForKey:@"timelineSpacing"    def:0];
        _timeOffX          = [CACPrefs floatForKey:@"timeFrameOriginLeft" def:0];
        _timeOffY          = [CACPrefs floatForKey:@"timeFrameOriginTop"  def:0];
        _timeWidth         = [CACPrefs floatForKey:@"timeFrameSizeWidth"  def:100];
        _timeHeight        = [CACPrefs floatForKey:@"timeFrameSizeHeight" def:60];
        _timeAlign         = [CACPrefs intForKey:@"timeAlignment"         def:1];

        // ── 电池（原版状态栏电池页）──
        _showBattery     = [CACPrefs boolForKey:@"ShowBattery"     def:NO];
        _batterySign     = [CACPrefs boolForKey:@"BatteryPercentSign" def:YES];
        _batteryBold     = [CACPrefs boolForKey:@"BatteryBold"     def:NO];
        _batteryLowColorOn = [CACPrefs boolForKey:@"BatteryLowColor" def:YES];
        _batteryPos      = [CACPrefs intForKey:@"BatteryPosition"  def:2];
        _batteryLowThreshold = [CACPrefs intForKey:@"BatteryLowThreshold" def:20];
        _batteryFontSize = [CACPrefs floatForKey:@"BatteryFontSize" def:14];
        _batteryLowColor = [CACPrefs colorForKey:@"BatteryLowColorHex" def:[UIColor colorWithRed:1.0 green:0.23 blue:0.19 alpha:1.0]];
        _showTemp        = [CACPrefs boolForKey:@"ShowBatteryTemp"    def:NO];
        _showCurrent     = [CACPrefs boolForKey:@"ShowBatteryCurrent" def:NO];
        _showPower       = [CACPrefs boolForKey:@"ShowBatteryPower"   def:NO];
        _batteryOffX     = [CACPrefs floatForKey:@"BatteryOffsetX"    def:0];
        _batteryOffY     = [CACPrefs floatForKey:@"BatteryOffsetY"    def:0];

        // ── 电池（原版灵动岛 / 扩展功能）──
        _isShowBT     = [CACPrefs boolForKey:@"isShowBT"         def:NO];
        _btStatusX    = [CACPrefs floatForKey:@"batteryStatusTextX"    def:26];
        _btStatusY    = [CACPrefs floatForKey:@"batteryStatusTextY"    def:38];
        _btStatusSize = [CACPrefs floatForKey:@"batteryStatusTextSize" def:8];
        _isShowBattteryAlone = [CACPrefs boolForKey:@"isShowBattteryAlone" def:NO];
        _aloneSize    = [CACPrefs floatForKey:@"isShowAloneSize" def:7.7];
        _isShowBTDLDW = [CACPrefs boolForKey:@"isShowBTDLDW" def:NO];
        _dldwAlign    = [CACPrefs intForKey:@"DLDWtextAlignment"  def:0];
        _dldwBorder   = [CACPrefs boolForKey:@"isShowDLDWLableBorder" def:NO];
        _dldwPrefix   = [CACPrefs stringForKey:@"batteryDWDLTextPrefix" def:@"🌡,🔋"];
        _dldwFrameW   = [CACPrefs floatForKey:@"batteryDWDLFrameWidth"  def:118];   // ★ v0.9.85 默认 120→118
        _dldwFrameH   = [CACPrefs floatForKey:@"batteryDWDLFrameHeight" def:15];
        _dldwTextX    = [CACPrefs floatForKey:@"batteryDWDLTextX" def:299];         // ★ v0.9.85 默认 315→299
        _dldwTextY    = [CACPrefs floatForKey:@"batteryDWDLTextY" def:1];           // ★ v0.9.85 默认 30→1
        _dldwTextSize = [CACPrefs floatForKey:@"batteryDWDLTextSize" def:8];
        _isShowBTDL   = [CACPrefs boolForKey:@"isShowBTDL"  def:NO];
        _isShowBTDW   = [CACPrefs boolForKey:@"isShowBTDW"  def:NO];
        _isShowWats   = [CACPrefs boolForKey:@"isShowWats"  def:NO];
        _isShowExChange = [CACPrefs boolForKey:@"isShowExChange" def:NO];
        _isShowColumnar = [CACPrefs boolForKey:@"isShowColumnar" def:NO];
        _columnarTextSize = [CACPrefs floatForKey:@"columnarTextSize" def:20];
        _isShowYSBTBorder = [CACPrefs boolForKey:@"isShowYSBTBorder" def:NO];
        _isBattteryFilling = [CACPrefs boolForKey:@"isBattteryFilling" def:NO];
        _fillingColor  = [CACPrefs colorForKey:@"FillingColor" def:[UIColor colorWithRed:0.94 green:0.36 blue:0.61 alpha:1.0]];
        _fillingAlpha  = [CACPrefs floatForKey:@"FillingAlpha" def:1.0];
        _isShowBreathe = [CACPrefs boolForKey:@"isShowBreathe" def:NO];
        _breatheColor  = [CACPrefs colorForKey:@"breatheColor" def:[UIColor colorWithRed:0.04 green:0.86 blue:0.27 alpha:1.0]];
        _breatheSpeed  = [CACPrefs floatForKey:@"breatheSpeed" def:1.4];
        _isShowPowerColor = [CACPrefs boolForKey:@"isShowPowerColor" def:NO];
        _isCDNotLongPower = [CACPrefs boolForKey:@"isCDNotLongPower" def:NO];
        _isLowLockScrren  = [CACPrefs boolForKey:@"isLowLockScrren"  def:NO];
        _isLongPower      = [CACPrefs boolForKey:@"isLongPower"      def:NO];
        _isChangePower    = [CACPrefs boolForKey:@"isChangePower"    def:NO];
        _changePowerH     = [CACPrefs intForKey:@"isChangePowerH"    def:90];
        _changePowerL     = [CACPrefs intForKey:@"isChangePowerL"    def:80];
        if (_changePowerH < 1) _changePowerH = 90;
        if (_changePowerL < 1) _changePowerL = 80;

        // 原版键名兼容：isShowBTDW/isShowBTDL/isShowWats 与旧键并列生效
        _showTemp    = _showTemp    || _isShowBTDW;
        _showCurrent = _showCurrent || _isShowBTDL;
        _showPower   = _showPower   || _isShowWats;

        // ── 通用（状态栏通用页）──
        _followDark      = [CACPrefs boolForKey:@"FollowDarkMode"   def:YES];
        _textBorder      = [CACPrefs boolForKey:@"TextBorder"       def:NO];
        _commonDebugBorder = [CACPrefs boolForKey:@"DebugBorder"    def:NO];
        _globalColor     = [CACPrefs colorForKey:@"GlobalTextColor" def:nil];
        _globalFontSize  = [CACPrefs floatForKey:@"GlobalFontSize"  def:0];
        _contentOffsetY  = [CACPrefs floatForKey:@"ContentOffsetY"  def:0];

        // 取值兜底
        if (_timeAlign  < 0 || _timeAlign  > 2) _timeAlign  = 1;
        if (_batteryPos < 0 || _batteryPos > 2) _batteryPos = 2;
        if (_timeFormat < 0 || _timeFormat > 16) _timeFormat = 4;   // 0~14=预设(含无格式)，15=格式十五，16=格式十六
        if (_timeScale  < 0.1) _timeScale = 0.1;
        if (_timeScale  > 4.0) _timeScale = 4.0;

        // 调试边框：时间 / 网速各自的开关，或通用页的总开关
        _timeLabel.layer.borderWidth  = (_timeDebugBorder || _commonDebugBorder) ? 1.0 : 0.0;
        _timeLabel.layer.borderColor  = [UIColor redColor].CGColor;
        self.layer.borderWidth = 0.0;

        _islandWidth = 0;      // 重新探测
        [self tick];
        [self setNeedsLayout];
    } @catch (NSException *e) {
        // 读偏好失败：保持上次配置，不清空
    }
}

#pragma mark - 刷新

- (void)tick {
    @try {
        [[CACBattery shared] refresh];
        NSDate *now = [NSDate date];

        // ★ v0.7.0：时间不再由叠加层画。
        //   时间已改由 CACTimeHook 直接接管系统自己的时间标签
        //   （`_UIStatusBarStringView -setText:`），这样才能做到
        //   「任意进程 / 任意界面都有」且不会和原机时间叠成两个。
        //   叠加层从今往后只负责「状态栏网速」和「电池」。
        BOOL t = NO;

        _timeVisible = t;      // 恒 NO：CACController 因此不再隐藏原机时间

        _timeLabel.attributedText    = t ? [self cacTimeText:now] : nil;

        // ★ v0.9.88：下拉通知中心（未锁屏）时，**这三块一律不画**（用户截图里划的红线）：
        //   ① 主电池文本（`_batteryLabel`，例如「81 30.9℃ -184mA -0.8W」）
        //   ② 灵动岛电池（`_islandLabel` + `_batteryBar`，例如「81%」+ 电池框）
        //   ③ 灵动岛温度 / 电流（`_islandLabel` 的 DL/DW 形态）
        //   通知中心那一层有自己的状态栏与通知卡片，我们的电池压在上面既挡内容又难看。
        //   锁屏（keybag 说已锁）不受影响 —— 充电呼吸动画要照常显示。
        // ★ v0.9.90：横屏全屏 App（王者 / 横屏视频）里**一律不画**。
        //   状态栏本来就不存在，我们的电池 / 温度文本画在竖屏坐标里会横躺成屏幕左边一列，
        //   用户看到的就是「图标倒置」。桌面横屏不算（桌面本身就还是竖屏 UI）。
        //   收起的判据很保守：必须「前台确实是某个 App」+「设备确实横过来了」两条同时成立；
        //   任何一条取不到就当没横屏（照常显示），绝不凭空把功能藏掉。
        BOOL inLandscapeApp = CACFloatLandscapeAppFrontmost();
        BOOL inNC = [self cacIsNotificationCenterOverApp] || inLandscapeApp;
        _batteryLabel.hidden         = inNC;
        _batteryLabel.attributedText = (inNC ? nil
                                        : ((_showBattery || _isShowBattteryAlone || _isShowBT)
                                           ? [self cacBatteryText] : nil));
        _islandLabel.hidden = inNC;
        _islandLabel.attributedText  = inNC ? nil : [self cacIslandBatteryText];
        _batteryBar.hidden = inNC || !_isShowColumnar || _islandLabel.attributedText.length == 0;

        [self cacUpdateBreathe];
        // 低电量自动锁屏 / 低电量模式开关（仅 SpringBoard 生效，内部节流）
        [self cacMaybeBatterySystemAction];
        [self setNeedsLayout];
    } @catch (NSException *e) {}
}

// 锁屏判定：只看窗口类名，避免误伤桌面
- (BOOL)cacIsLockScreen {
    @try {
        UIWindow *w = self.window;
        if (!w) return NO;
        NSString *wc = NSStringFromClass([w class]);
        NSString *rc = NSStringFromClass([w.rootViewController class]);
        for (NSString *n in @[wc ?: @"", rc ?: @""]) {
            if ([n containsString:@"LockScreen"] || [n containsString:@"CoverSheet"]) return YES;
        }
    } @catch (NSException *e) {}
    return NO;
}

/// 「当前是不是「下拉通知中心」（而不是真正的锁屏）」。
/// 只在 SpringBoard 里判断：同一个封面壳窗口，锁屏时 isLockScreenShowing=YES，
/// 解锁后下拉通知中心时 =NO —— 前者要显示（要呼吸），后者要隐藏。
/// 判断不了就返回 NO（照常显示），绝不因为判定失败把功能藏掉。
- (BOOL)cacIsNotificationCenterOverApp {
    // ★★★ v0.9.87：判据换成「**封面壳到底拉起来没有**」，不再看「我在哪个窗口」。
    //
    //   旧实现要求 `self.window` 的类名里带 CoverSheet —— 真机上永远不成立：
    //   下拉通知中心时，状态栏仍然是**桌面那个状态栏**（同一个 window、同一个宿主），
    //   只是上面盖了一层封面壳窗口。因此 `cacIsLockScreen` 恒为 NO，
    //   灵动岛的温度 / 电流就一直画在通知中心上（用户反馈的正是这一条）。
    //
    //   共享判定里已经做了两道保险：
    //     · 只在 SpringBoard 生效；
    //     · 先看「设备是否真的锁着」——锁屏时返回 NO（锁屏上的呼吸动画要照常显示）。
    return CACNotificationCenterPresented();
}

#pragma mark - 颜色

- (UIColor *)cacDefaultColor {
    if (_globalColor) return _globalColor;
    return _followDark ? [UIColor labelColor] : [UIColor whiteColor];
}

#pragma mark - 时间

- (NSAttributedString *)cacTimeText:(NSDate *)now {
    // 「自定格式开关」打开 → 用 timeFormatParma；
    // 否则用「格式一~五 / 无格式」内置预设
    NSString *dsl = _timeCustomFormat ? _timeFormatParma
                                      : [CACTimeDSL presetDSLAtIndex:_timeFormat];

    // 注意：v0.8.0 起时间不再由叠加层绘制（改由 CACTimeHook 接管系统时间标签），
    //       这里保留只为兼容编译。v0.9.0 的 DSL 不再接受 scale/sizeDelta
    //       （原版是 1:1 单位制），整体缩放改由 CACTimeHook 用 transform 做。
    NSAttributedString *built = [CACTimeDSL attributedFromDSL:dsl
                                                        date:now
                                                 lineSpacing:_timeLineSpacing
                                                   alignment:_timeAlign
                                                    baseSize:16.0
                                                    defaultColor:[self cacDefaultColor]
                                                     english:_timeEnglish
                                              calendarEnglish:_timeCalendarEnglish];
    NSMutableAttributedString *a = [built mutableCopy];
    if (!a || a.length == 0) return nil;
    [self cacApplyStroke:a];
    return a;
}

// 描边：负值 = 描边 + 填充
- (void)cacApplyStroke:(NSMutableAttributedString *)a {
    if (!a || a.length == 0) return;
    if (!_textBorder) return;
    UIColor *stroke = _followDark ? [UIColor blackColor] : [UIColor whiteColor];
    NSRange full = NSMakeRange(0, a.length);
    [a addAttribute:NSStrokeColorAttributeName value:stroke range:full];
    [a addAttribute:NSStrokeWidthAttributeName value:@(-2.0) range:full];
}

#pragma mark - 电池

- (NSAttributedString *)cacBatteryText {
    CACBattery *b = [CACBattery shared];

    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (b.percent >= 0) {
        [parts addObject:[NSString stringWithFormat:@"%ld%@", (long)b.percent, _batterySign ? @"%" : @""]];
    }
    NSString *tmp = (_showTemp    && b.temperature != 0) ? [NSString stringWithFormat:@"%.1f℃", b.temperature] : nil;
    NSString *cur = (_showCurrent && b.current != 0)     ? [NSString stringWithFormat:@"%ldmA", (long)b.current] : nil;
    NSString *wat = (_showPower   && fabs(b.watt) > 0.01)? [NSString stringWithFormat:@"%.1fW", b.watt] : nil;
    // 原版 isShowExChange：交换显示位置 —— 温度与电流互相对调
    if (_isShowExChange && tmp && cur) { NSString *x = tmp; tmp = cur; cur = x; }
    if (tmp) [parts addObject:tmp];
    if (cur) [parts addObject:cur];
    if (wat) [parts addObject:wat];

    if (parts.count == 0) return nil;
    NSString *s = [parts componentsJoinedByString:@" "];

    // 颜色优先级：自定义填充色 > 低电量变色（除非开了 isShowPowerColor）> 默认
    // isLongPower（始终保持电量低）强制按低电量变色；
    // isCDNotLongPower（充电时不激活）充电时跳过低电量变色。
    UIColor *color = nil;
    BOOL lowish = (b.percent >= 0 && b.percent <= _batteryLowThreshold) || _isLongPower;
    if (_isCDNotLongPower && b.charging) lowish = NO;
    if (_isBattteryFilling && _fillingColor) {
        color = [_fillingColor colorWithAlphaComponent:_fillingAlpha];
    } else if (_batteryLowColorOn && !_isShowPowerColor && lowish) {
        color = _batteryLowColor;
    }

    // 字号：isShowBattteryAlone（数字电量）用 isShowAloneSize
    CGFloat size = _batteryFontSize;
    if (_isShowBattteryAlone && _aloneSize > 0) size = _aloneSize;
    if (size < 1) size = 14;

    UIFont *font = _batteryBold ? [UIFont systemFontOfSize:size weight:UIFontWeightSemibold]
                                : [UIFont systemFontOfSize:size];
    NSMutableAttributedString *a =
    [[NSAttributedString alloc] initWithString:s
                                    attributes:@{NSFontAttributeName: font,
                                                 NSForegroundColorAttributeName: color ?: [self cacDefaultColor]}].mutableCopy;
    [self cacApplyStroke:a];
    return a;
}

// 灵动岛电池文本：isShowBTDLDW（温度+电流，带前缀/盒子）/ isShowBattteryAlone（数字电量）/ isShowBT
- (NSAttributedString *)cacIslandBatteryText {
    CACBattery *b = [CACBattery shared];

    if (_isShowBTDLDW) {
        // batteryDWDLTextPrefix 默认 "🌡,🔋"：第 1 个是温度前缀，第 2 个是电流前缀
        NSArray<NSString *> *ps = [_dldwPrefix componentsSeparatedByString:@","];
        NSString *pt = ps.firstObject
            ? [[ps firstObject] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
        NSString *pc = (ps.count > 1)
            ? [[ps objectAtIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : pt;
        NSMutableString *s = [NSMutableString string];
        if (b.temperature != 0) [s appendFormat:@"%@%.1f", pt, b.temperature];
        if (b.current != 0) {
            if (s.length > 0) [s appendString:@"  "];
            [s appendFormat:@"%@%ld", pc, (long)b.current];
        }
        if (s.length == 0) return nil;
        UIFont *font = [UIFont systemFontOfSize:(_dldwTextSize > 1 ? _dldwTextSize : 8)];
        NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
        p.alignment = (_dldwAlign == 2) ? NSTextAlignmentRight
                    : (_dldwAlign == 1) ? NSTextAlignmentCenter
                                        : NSTextAlignmentLeft;
        return [[NSAttributedString alloc] initWithString:s
                                              attributes:@{NSFontAttributeName: font,
                                                           NSForegroundColorAttributeName: [self cacDefaultColor],
                                                           NSParagraphStyleAttributeName: p}];
    }

    if (_isShowBattteryAlone || _isShowBT) {
        if (b.percent < 0) return nil;
        CGFloat size = _isShowBattteryAlone ? (_aloneSize   > 0 ? _aloneSize   : 7.7)
                                            : (_btStatusSize > 1 ? _btStatusSize : 8);
        NSString *txt = [NSString stringWithFormat:@"%ld%@", (long)b.percent, _batterySign ? @"%" : @""];
        UIFont *font = [UIFont systemFontOfSize:size];
        UIColor *color = [self cacBatteryColorForPercent:b.percent charging:b.charging];
        return [[NSAttributedString alloc] initWithString:txt
                                              attributes:@{NSFontAttributeName: font,
                                                           NSForegroundColorAttributeName: color}];
    }
    return nil;
}

// 电池颜色：自定义填充色 > 低电量变色（isLongPower 强制 / isCDNotLongPower 充电时豁免）
- (UIColor *)cacBatteryColorForPercent:(NSInteger)percent charging:(BOOL)charging {
    if (_isBattteryFilling && _fillingColor) {
        return [_fillingColor colorWithAlphaComponent:_fillingAlpha];
    }
    BOOL lowish = (percent >= 0 && percent <= _batteryLowThreshold) || _isLongPower;
    if (_isCDNotLongPower && charging) lowish = NO;
    if (_batteryLowColorOn && !_isShowPowerColor && lowish) {
        return _batteryLowColor;
    }
    return [self cacDefaultColor];
}

// 充电呼吸灯：isShowBreathe + breatheColor + breatheSpeed
// ★ v0.9.85：用户要求「锁屏充电呼吸增加一个动画」——
//   以前只有状态栏那一行电池文字在呼吸，灵动岛电池（isShowBT）是死的。
//   现在同一个呼吸同时作用到灵动岛电池（含锁屏上显示的那块），
//   颜色用 breatheColor 打一层 tint，节奏仍由 breatheSpeed 控制。
- (void)cacUpdateBreathe {
    BOOL want = _isShowBreathe && [[CACBattery shared] isCharging];
    NSMutableArray<UIView *> *targets = [NSMutableArray arrayWithObject:_batteryLabel];
    if (_isShowBT && _islandLabel && !_islandLabel.hidden) [targets addObject:_islandLabel];

    if (want && !_breatheAnimating) {
        CGFloat dur = _breatheSpeed > 0.1 ? _breatheSpeed : 1.4;
        for (UIView *v in targets) {
            CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
            pulse.fromValue = @(0.35);
            pulse.toValue   = @(1.0);
            pulse.duration  = dur;
            pulse.autoreverses = YES;
            pulse.repeatCount  = HUGE_VALF;
            pulse.timingFunction =
                [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            v.layer.opacity = 1.0;
            [v.layer addAnimation:pulse forKey:@"cacBreathe"];
        }
        _breatheAnimating = YES;
    } else if (!want && _breatheAnimating) {
        for (UIView *v in @[_batteryLabel, _islandLabel]) {
            if (!v) continue;
            [v.layer removeAnimationForKey:@"cacBreathe"];
            v.layer.opacity = 1.0;
        }
        _breatheAnimating = NO;
    }
}

#pragma mark - 布局

- (NSArray<UILabel *> *)cacLabelsSorted {
    // 状态栏里三个模块都靠左排布（原版也是左上角一块）
    NSMutableArray *a = [NSMutableArray arrayWithCapacity:2];
    if (_timeLabel.attributedText.length    > 0) [a addObject:_timeLabel];
    if (_batteryLabel.attributedText.length > 0) [a addObject:_batteryLabel];
    return a;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    @try {
        CGFloat W = CGRectGetWidth(self.bounds);
        CGFloat H = CGRectGetHeight(self.bounds);
        if (W <= 0 || H <= 0) return;

        // ── 时间：独立盒子（宽/高/左右/上下/对齐）──
        if (_timeLabel.attributedText.length > 0) {
            CGFloat bw = (_timeWidth  > 1) ? _timeWidth  : 100.0;
            CGFloat bh = (_timeHeight > 1) ? _timeHeight : 60.0;
            CGFloat x  = _timeOffX;

            if (_followIsland) {
                CGFloat iw = [self cacIslandWidthInWidth:W];
                x = (W - iw) / 2.0 - bw - 4.0;
            } else if (_timeAlign == 1) {
                // 居中：把盒子中心落在「原生时间中心」附近，与原版默认表现一致
                CGRect f = CGRectMake(x, 0, bw, bh);
                CGFloat mid = CGRectGetMidX(f);
                if (mid < bw / 2.0) mid = bw / 2.0;
                x = mid - bw / 2.0 + _timeOffX;
            } else if (_timeAlign == 2) {
                x = W - _timeOffX - bw;
            }

            _timeLabel.textAlignment = (_timeAlign == 0) ? NSTextAlignmentLeft
                                     : (_timeAlign == 2) ? NSTextAlignmentRight
                                                         : NSTextAlignmentCenter;
            _timeLabel.frame = CGRectMake(x, (H - bh) / 2.0 + _timeOffY + _contentOffsetY, bw, bh);
        }

        // ── 电量：贴右 ──
        if (_batteryLabel.attributedText.length > 0) {
            CGSize sz = [_batteryLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
            if (sz.width  < 1) sz.width  = 1;
            if (sz.height < 1) sz.height = 1;
            CGFloat x = (_batteryPos == 2) ? (W - sz.width - 8.0)
                      : (_batteryPos == 0) ? 8.0
                                           : (W - sz.width) / 2.0;
            _batteryLabel.frame = CGRectMake(x + _batteryOffX,
                                             (H - sz.height) / 2.0 + _batteryOffY + _contentOffsetY,
                                             sz.width, sz.height);
        }

        // ── 灵动岛电池文本 + 柱状图（isShowBT / isShowBattteryAlone / isShowBTDLDW / isShowColumnar）──
        if (_islandLabel.attributedText.length > 0) {
            _islandLabel.hidden = NO;
            if (_isShowBTDLDW) {
                CGFloat bw = (_dldwFrameW > 10) ? _dldwFrameW : 120.0;
                CGFloat bh = (_dldwFrameH > 10) ? _dldwFrameH : 15.0;
                _islandLabel.frame = CGRectMake(_dldwTextX, _dldwTextY, bw, bh);
                _islandLabel.layer.borderWidth  = _dldwBorder ? 1.0 : 0.0;
                _islandLabel.layer.borderColor  = [UIColor redColor].CGColor;
            } else {
                _islandLabel.layer.borderWidth = 0.0;
                CGSize isz = [_islandLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
                if (isz.width  < 1) isz.width  = 1;
                if (isz.height < 1) isz.height = 1;
                CGFloat cx = W / 2.0;                      // 灵动岛中心
                _islandLabel.frame = CGRectMake(cx - isz.width / 2.0 + _btStatusX,
                                                _btStatusY, isz.width, isz.height);
                // 柱状图：紧贴灵动岛电池文字右侧
                if (_isShowColumnar && !_batteryBar.hidden) {
                    [self cacLayoutColumnarBarAtX:CGRectGetMaxX(_islandLabel.frame)
                                               y:CGRectGetMidY(_islandLabel.frame)];
                }
            }
        } else {
            _islandLabel.hidden = YES;
            _batteryBar.hidden = YES;
        }

    } @catch (NSException *e) {}
}

// 探测灵动岛宽度：在状态栏里找一个水平居中、宽度 > 90、高度 < 56 的子视图
- (CGFloat)cacIslandWidthInWidth:(CGFloat)W {
    if (_islandWidth > 1) return _islandWidth;
    CGFloat best = 0;
    @try {
        for (UIView *v in self.superview.subviews) {
            if (v == self) continue;
            CGRect f = v.frame;
            if (f.size.width  < 90.0) continue;
            if (f.size.height > 56.0) continue;
            CGFloat cx = CGRectGetMidX(f);
            if (fabs(cx - W / 2.0) > 24.0) continue;
            if (f.size.width > best) best = f.size.width;
        }
    } @catch (NSException *e) {}
    if (best < 1) best = 120.0;      // 兜底：iPhone 14/15 Pro 传感器区约 120pt
    _islandWidth = best;
    return best;
}

// 柱状图：竖直分段电量条（isShowColumnar），段数 = 电量百分比/10，亮度随电量递增
- (void)cacLayoutColumnarBarAtX:(CGFloat)x y:(CGFloat)cy {
    NSInteger segs = 10;
    CGFloat h  = (_columnarTextSize > 1 ? _columnarTextSize : 20.0);
    CGFloat w  = 7.0;
    CGFloat gap = 1.5;
    CGFloat segH = (h - (segs - 1) * gap) / segs;
    if (segH < 1.0) { segH = 1.0; h = segs * segH + (segs - 1) * gap; }
    CGFloat totalH = segs * segH + (segs - 1) * gap;

    CACBattery *b = [CACBattery shared];
    NSInteger lit = (b.percent >= 0) ? (NSInteger)round(b.percent / 100.0 * segs) : 0;
    if (lit > segs) lit = segs;

    UIColor *fill = _fillingColor ? [_fillingColor colorWithAlphaComponent:_fillingAlpha]
                                  : [self cacBatteryColorForPercent:b.percent charging:b.charging];

    _batteryBar.frame = CGRectMake(x + 3.0, cy - totalH / 2.0, w, totalH);

    while (_batteryBar.subviews.count < segs) {
        UIView *seg = [UIView new];
        seg.userInteractionEnabled = NO;
        [_batteryBar addSubview:seg];
    }
    for (NSInteger i = 0; i < segs; i++) {
        UIView *seg = _batteryBar.subviews[(NSUInteger)i];
        CGFloat yy = totalH - (i + 1) * segH - i * gap;
        seg.frame = CGRectMake(0, yy, w, segH);
        seg.layer.cornerRadius = segH / 2.0;
        seg.backgroundColor = (i < lit) ? fill : [fill colorWithAlphaComponent:0.15];
    }
}

// 低电量自动锁屏 / 低电量模式自动开关（原版 isLowLockScrren / isChangePower）
// 仅 SpringBoard 生效；内部 10 秒节流 + 状态去重，避免反复调用系统私有 API。
- (void)cacMaybeBatterySystemAction {
    if (!_isLowLockScrren && !_isChangePower) return;
    @try {
        const char *pn = getprogname();
        if (!pn || strcmp(pn, "SpringBoard") != 0) return;
        CACBattery *b = [CACBattery shared];
        NSInteger p = b.percent;
        if (p < 0) return;

        static NSInteger lastP = -1;
        static NSTimeInterval lastRun = 0;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (lastRun > 0 && (now - lastRun) < 10.0 && p == lastP) return;
        lastRun = now;
        BOOL changed = (p != lastP);
        lastP = p;

        // ① 低电量自动锁屏：低于 5% 时锁屏
        if (_isLowLockScrren && changed && p <= 5) {
            id mgr = [NSClassFromString(@"SBLockScreenManager") valueForKey:@"sharedInstance"];
            SEL sel = NSSelectorFromString(@"lockUIFromSource:withOptions:");
            if (mgr && [mgr respondsToSelector:sel]) {
                ((void (*)(id, SEL, int, id))objc_msgSend)(mgr, sel, 0, nil);
            }
        }

        // ② 低电量开关：低于 isChangePowerL 开启、高于 isChangePowerH 关闭
        if (_isChangePower && changed) {
            id mgr = [NSClassFromString(@"SBLowPowerModeManager") valueForKey:@"sharedInstance"];
            SEL sel = NSSelectorFromString(@"setLowPowerModeEnabled:");
            if (mgr && [mgr respondsToSelector:sel]) {
                BOOL target = (p <= _changePowerL) ? YES : (p >= _changePowerH) ? NO : NO;
                if (p <= _changePowerL) target = YES;
                else if (p >= _changePowerH) target = NO;
                if (p <= _changePowerL || p >= _changePowerH) {
                    ((void (*)(id, SEL, BOOL))objc_msgSend)(mgr, sel, target);
                }
            }
        }
    } @catch (NSException *e) {}
}

@end
