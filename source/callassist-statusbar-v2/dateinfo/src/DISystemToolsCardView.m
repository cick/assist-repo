//
//  DISystemToolsCardView.m
//  由 DateInfo.dylib 反编译重建
//
//  对应原二进制 0xa9dc ~ 0xdd2c（含 4 个 C 辅助函数 0xbb70 / 0xbc34 / 0xbd40 / 0xbddc）
//
//  布局要点（数值全部来自汇编，别凭感觉改）：
//    · 行高 17.0，图标 11.5x11.5，图标 y 偏移 +2.75，标题 x=15.5
//    · 充电块高 39.0（收起）/ 56.5（展开），电池块 67.5，蓝牙块按设备数
//    · 块与块之间空 9.0，分隔线画在 y+4.25、高 0.5
//    · 工具行之间额外 2.5 的间隙，只在「前面已经有行」时加
//

#import "DISystemToolsCardView.h"
#import "DISystemSnapshot.h"
#import "DIBluetoothBatteryItem.h"
#import "DIPrefs.h"

static const double kDIRowHeight      = 17.0;
static const double kDIIconSize       = 11.5;
static const double kDIIconOffsetY    = 2.75;
static const double kDITitleX         = 15.5;
static const double kDITitleHeight    = 15.0;
static const double kDISeparatorY     = 4.25;
static const double kDISeparatorH     = 0.5;
static const double kDIBlockGap       = 9.0;
static const double kDIRowGap         = 2.5;
static const double kDIChargingH      = 39.0;
static const double kDIChargingOpenH  = 56.5;
static const double kDIBatteryH       = 67.5;

#pragma mark - 控件工厂（对应 0xbb70 / 0xbc34 / 0xbd40 / 0xbddc）

/// 0xbb70 —— SF Symbol 图标视图，12pt 配置、secondaryLabel 着色
static UIImageView *DIIconView(NSString *symbolName)
{
    UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.userInteractionEnabled = NO;
    iv.tintColor = [UIColor secondaryLabelColor];

    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:10.5
                                                        weight:UIImageSymbolWeightMedium
                                                         scale:UIImageSymbolScaleSmall];
    iv.image = [UIImage systemImageNamed:symbolName withConfiguration:cfg];
    return iv;
}

/// 0xbc34 —— 行标题：12pt Medium，secondaryLabel，左对齐，截断
static UILabel *DITitleLabel(NSString *text)
{
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    label.textColor = [UIColor secondaryLabelColor];
    label.textAlignment = NSTextAlignmentLeft;
    label.backgroundColor = [UIColor clearColor];
    label.lineBreakMode = NSLineBreakByClipping;
    return label;
}

/// 0xbd40 —— 卡片单元格：左对齐、尾截断、自动缩字（最小 0.78）
static UILabel *DICellLabel(void)
{
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.textAlignment = NSTextAlignmentLeft;
    label.backgroundColor = [UIColor clearColor];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.78;
    return label;
}

/// 0xbddc —— 行值：12pt Medium 等宽数字，labelColor，右对齐
static UILabel *DIValueLabel(void)
{
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.font = [UIFont monospacedDigitSystemFontOfSize:12.0 weight:UIFontWeightMedium];
    label.textColor = [UIColor labelColor];
    label.textAlignment = NSTextAlignmentRight;
    label.backgroundColor = [UIColor clearColor];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.78;
    return label;
}

/// 0xd590 —— 「标题 + 值」两段式富文本（标题灰、值高亮）
static NSAttributedString *DITitleValueText(NSString *title, NSString *value)
{
    NSString *safeValue = (value.length > 0) ? value : @"--";

    NSMutableAttributedString *result =
        [[NSMutableAttributedString alloc] initWithString:(title ?: @"")
                                               attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular],
            NSForegroundColorAttributeName: [UIColor secondaryLabelColor],
        }];
    NSAttributedString *valuePart =
        [[NSAttributedString alloc] initWithString:safeValue
                                        attributes:@{
            NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:12.0 weight:UIFontWeightMedium],
            NSForegroundColorAttributeName: [UIColor labelColor],
        }];
    [result appendAttributedString:valuePart];
    return result;
}

/// 0xd800 —— 指定尺寸配置的 SF Symbol
static UIImage *DISymbolImage(NSString *name)
{
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:10.5
                                                        weight:UIImageSymbolWeightMedium
                                                         scale:UIImageSymbolScaleSmall];
    return [UIImage systemImageNamed:name withConfiguration:cfg];
}

/// 0x163c4 —— 手绘蓝牙符文（12x12、线宽 1.25、圆头圆角），转成模板图供着色
static UIImage *DIBluetoothRuneImage(void)
{
    CGFloat size = 12.0;
    CGFloat lineWidth = 1.25;

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = NO;
    format.scale = [UIScreen mainScreen].scale;

    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:format];

    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGFloat cx     = size * 0.48;
        CGFloat top    = size * 0.12;
        CGFloat span   = size * 0.88 - top;
        CGFloat right  = span * 0.34 + cx;
        CGFloat left   = span * -0.30 + cx;
        CGFloat upperY = span * 0.26 + top;
        CGFloat lowerY = span * 0.74 + top;

        UIBezierPath *path = [UIBezierPath bezierPath];
        [path moveToPoint:CGPointMake(left, upperY)];
        [path addLineToPoint:CGPointMake(right, lowerY)];
        [path addLineToPoint:CGPointMake(cx, size * 0.88)];
        [path addLineToPoint:CGPointMake(cx, top)];
        [path addLineToPoint:CGPointMake(right, upperY)];
        [path addLineToPoint:CGPointMake(left, lowerY)];
        path.lineWidth = lineWidth;
        path.lineCapStyle = kCGLineCapRound;
        path.lineJoinStyle = kCGLineJoinRound;
        [[UIColor blackColor] setStroke];
        [path stroke];
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

#pragma mark -

@implementation DISystemToolsCardView

@synthesize uptimeValue = _uptimeValue, stepsIcon = _stepsIcon, batteryCellCycle = _batteryCellCycle, sepAfterBattery = _sepAfterBattery, storageValue = _storageValue, ipTitle = _ipTitle, chargingIcon = _chargingIcon, batteryHeaderTitle = _batteryHeaderTitle, uptimeIcon = _uptimeIcon, batteryCellCurrent = _batteryCellCurrent, sepTop = _sepTop, ipIcon = _ipIcon, chargingCellVoltage = _chargingCellVoltage, batteryIcon = _batteryIcon, btHeaderTitle = _btHeaderTitle, btDevicePctLabels = _btDevicePctLabels, memIcon = _memIcon, toolsMask = _toolsMask, hasValidIP = _hasValidIP, ipValue = _ipValue, batteryCellHealth = _batteryCellHealth, chargingCellMode = _chargingCellMode, btEmptyLabel = _btEmptyLabel, storageTitle = _storageTitle, cpuValue = _cpuValue, chargingMidDivider = _chargingMidDivider, thermalTitle = _thermalTitle, stepsValue = _stepsValue, batteryCellTemp = _batteryCellTemp, chargingExpanded = _chargingExpanded, btDeviceNameLabels = _btDeviceNameLabels, memTitle = _memTitle, batteryCellLevel = _batteryCellLevel, storageIcon = _storageIcon, chargingCellActual = _chargingCellActual, btDeviceCount = _btDeviceCount, uptimeTitle = _uptimeTitle, cpuTitle = _cpuTitle, thermalIcon = _thermalIcon, memValue = _memValue, sepAfterCharging = _sepAfterCharging, btIcon = _btIcon, sepAfterBluetooth = _sepAfterBluetooth, cpuIcon = _cpuIcon, chargingTitle = _chargingTitle, thermalValue = _thermalValue, chargingCellPower = _chargingCellPower, currentIPAddress = _currentIPAddress, stepsTitle = _stepsTitle, showingIPCopied = _showingIPCopied, ipRowRect = _ipRowRect, batteryMidDivider = _batteryMidDivider, lastBatteryLevel = _lastBatteryLevel, ipCopyGeneration = _ipCopyGeneration, batteryCellRemain = _batteryCellRemain;

#pragma mark - 高度

+ (double)preferredHeightForMask:(unsigned long long)mask
                chargingExpanded:(BOOL)expanded
                   btDeviceCount:(unsigned long long)deviceCount
{
    if ((mask & 0xffc) == 0) {
        return 0.0;
    }

    // 工具行：CPU / 内存 / 存储 / 温控 / IP / 步数 / 运行
    unsigned int toolRows = 0;
    for (int bit = 5; bit <= 11; bit++) {
        if ((mask >> bit) & 1ULL) {
            toolRows++;
        }
    }

    double height = 6.5;

    if ((mask >> 2) & 1ULL) {                      // 充电
        double block = expanded ? kDIChargingOpenH : kDIChargingH;
        height = block + kDIBlockGap;
        if (((mask & 0x18) | toolRows) == 0) {     // 下面什么都没有
            height = block;
        }
    }
    if ((mask >> 3) & 1ULL) {                      // 电池
        double block = height + kDIBatteryH;
        height = block + kDIBlockGap;
        if (((mask & 0x10) | toolRows) == 0) {     // 下面只有蓝牙/没有
            height = block;
        }
    }

    double result = height;

    if ((mask >> 4) & 1ULL) {                      // 蓝牙
        double block;
        if (deviceCount == 0) {
            block = height + kDIRowHeight;
        } else {
            block = (double)deviceCount * 15.5 + kDIRowHeight
                  + (double)(deviceCount - 1) * 2.0 + height;
        }
        height = block + kDIBlockGap;
        result = block;
    }

    if (toolRows != 0) {
        result = (double)toolRows * kDIRowHeight + (double)(toolRows - 1) * kDIRowGap + height;
    }

    return (double)(long long)result;
}

- (double)preferredHeight
{
    return [DISystemToolsCardView preferredHeightForMask:self.toolsMask
                                        chargingExpanded:self.chargingExpanded
                                           btDeviceCount:self.btDeviceCount];
}

#pragma mark - 初始化

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) {
        return nil;
    }

    self.userInteractionEnabled = NO;
    self.backgroundColor = [UIColor clearColor];
    self.clipsToBounds = NO;
    self.hidden = YES;

    // —— 顶部分隔线
    _sepTop = [[UIView alloc] initWithFrame:CGRectZero];
    _sepTop.userInteractionEnabled = NO;

    // —— 充电块
    _chargingIcon        = DIIconView(@"bolt.fill");
    _chargingTitle       = DITitleLabel(@"充电");
    _chargingMidDivider  = [[UIView alloc] initWithFrame:CGRectZero];
    _chargingMidDivider.userInteractionEnabled = NO;
    _chargingCellPower   = DICellLabel();
    _chargingCellMode    = DICellLabel();
    _chargingCellActual  = DICellLabel();
    _chargingCellVoltage = DICellLabel();

    // —— 电池块
    _batteryIcon        = DIIconView(@"battery.100");
    _batteryHeaderTitle = DITitleLabel(@"电池");
    _batteryMidDivider  = [[UIView alloc] initWithFrame:CGRectZero];
    _batteryMidDivider.userInteractionEnabled = NO;
    _batteryCellLevel   = DICellLabel();
    _batteryCellHealth  = DICellLabel();
    _batteryCellTemp    = DICellLabel();
    _batteryCellCycle   = DICellLabel();
    _batteryCellCurrent = DICellLabel();
    _batteryCellRemain  = DICellLabel();

    // —— 蓝牙块
    _btIcon = DIIconView(@"airpodspro");
    _btIcon.image = DIBluetoothRuneImage();
    _btHeaderTitle = DITitleLabel(@"蓝牙");

    _btEmptyLabel = DIValueLabel();
    _btEmptyLabel.text = @"无蓝牙设备";
    _btEmptyLabel.textColor = [UIColor secondaryLabelColor];

    // 最多 4 台设备，名字/电量各一组标签
    NSMutableArray *nameLabels = [NSMutableArray arrayWithCapacity:4];
    NSMutableArray *pctLabels  = [NSMutableArray arrayWithCapacity:4];
    for (int i = 0; i < 4; i++) {
        UILabel *nameLabel = DITitleLabel(@"");
        nameLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
        nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        UILabel *pctLabel = DIValueLabel();
        [nameLabels addObject:nameLabel];
        [pctLabels addObject:pctLabel];
    }
    _btDeviceNameLabels = nameLabels;
    _btDevicePctLabels  = pctLabels;

    // —— 工具行
    _cpuIcon     = DIIconView(@"cpu");
    _cpuTitle    = DITitleLabel(@"CPU");
    _cpuValue    = DIValueLabel();

    _memIcon     = DIIconView(@"memorychip");
    _memTitle    = DITitleLabel(@"内存");
    _memValue    = DIValueLabel();

    _storageIcon = DIIconView(@"internaldrive");
    _storageTitle = DITitleLabel(@"存储");
    _storageValue = DIValueLabel();

    _thermalIcon = DIIconView(@"thermometer");
    _thermalTitle = DITitleLabel(@"温控");
    _thermalValue = DIValueLabel();

    _ipIcon  = DIIconView(@"network");
    _ipTitle = DITitleLabel(@"IP");
    _ipValue = DIValueLabel();

    // IP 标题 = "IP"（12 Medium 灰） + "(点按复制)"（9.5 Regular 三级灰）
    NSMutableAttributedString *ipTitleText =
        [[NSMutableAttributedString alloc] initWithString:@"IP"
                                               attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium],
            NSForegroundColorAttributeName: [UIColor secondaryLabelColor],
        }];
    [ipTitleText appendAttributedString:
        [[NSAttributedString alloc] initWithString:@"(点按复制)"
                                        attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:9.5 weight:UIFontWeightRegular],
            NSForegroundColorAttributeName: [UIColor tertiaryLabelColor],
        }]];
    _ipTitle.attributedText = ipTitleText;

    _stepsIcon  = DIIconView(@"figure.walk");
    _stepsTitle = DITitleLabel(@"步数");
    _stepsValue = DIValueLabel();

    _uptimeIcon  = DIIconView(@"clock.arrow.circlepath");
    _uptimeTitle = DITitleLabel(@"运行");
    _uptimeValue = DIValueLabel();

    // —— 块间分隔线
    _sepAfterCharging = [[UIView alloc] initWithFrame:CGRectZero];
    _sepAfterCharging.userInteractionEnabled = NO;
    _sepAfterBattery = [[UIView alloc] initWithFrame:CGRectZero];
    _sepAfterBattery.userInteractionEnabled = NO;
    _sepAfterBluetooth = [[UIView alloc] initWithFrame:CGRectZero];
    _sepAfterBluetooth.userInteractionEnabled = NO;

    // —— 统一挂载（顺序即 z 序，与原实现一致）
    NSMutableArray<UIView *> *views = [NSMutableArray arrayWithObjects:
        _sepTop,
        _chargingIcon, _chargingTitle, _chargingMidDivider,
        _chargingCellPower, _chargingCellMode, _chargingCellActual, _chargingCellVoltage,
        _batteryIcon, _batteryHeaderTitle, _batteryMidDivider,
        _batteryCellLevel, _batteryCellHealth, _batteryCellTemp,
        _batteryCellCycle, _batteryCellCurrent, _batteryCellRemain,
        _btIcon, _btHeaderTitle, _btEmptyLabel,
        _cpuIcon, _cpuTitle, _cpuValue,
        _memIcon, _memTitle, _memValue,
        _storageIcon, _storageTitle, _storageValue,
        _thermalIcon, _thermalTitle, _thermalValue,
        _ipIcon, _ipTitle, _ipValue,
        _stepsIcon, _stepsTitle, _stepsValue,
        _uptimeIcon, _uptimeTitle, _uptimeValue,
        _sepAfterCharging, _sepAfterBattery, _sepAfterBluetooth,
        nil];
    [views addObjectsFromArray:_btDeviceNameLabels];
    [views addObjectsFromArray:_btDevicePctLabels];

    for (UIView *view in views) {
        [self addSubview:view];
    }

    _lastBatteryLevel = -1;

    [self applyStyleForDark:NO];

    return self;
}

#pragma mark - 配色

- (void)applyStyleForDark:(BOOL)isDark
{
    // ★ 0.9.351+：工具卡跟随卡片主题（与气泡本体 6 套一致）。
    NSInteger theme = DICardThemeValue();
    UIColor *separatorColor = nil, *dividerColor = nil;
    switch (theme) {
        case 3: // 午夜
            separatorColor = [UIColor colorWithRed:0.40 green:0.58 blue:0.95 alpha:0.24];
            dividerColor   = [UIColor colorWithRed:0.40 green:0.58 blue:0.95 alpha:0.16];
            break;
        case 4: // 霓虹
            separatorColor = [UIColor colorWithRed:0.0 green:0.85 blue:1.0 alpha:0.30];
            dividerColor   = [UIColor colorWithRed:0.0 green:0.85 blue:1.0 alpha:0.20];
            break;
        case 5: // 液态
            separatorColor = [UIColor colorWithWhite:(isDark ? 1.0 : 0.0) alpha:(isDark ? 0.22 : 0.10)];
            dividerColor   = [UIColor colorWithWhite:(isDark ? 1.0 : 0.0) alpha:(isDark ? 0.16 : 0.08)];
            break;
        case 2: // 浅色
            separatorColor = [UIColor colorWithWhite:0.0 alpha:0.12];
            dividerColor   = [UIColor colorWithWhite:0.0 alpha:0.10];
            break;
        default: // 0/1 默认/深色玻璃
            separatorColor = isDark ? [UIColor colorWithWhite:1.0 alpha:0.16]
                                    : [UIColor colorWithWhite:0.0 alpha:0.12];
            dividerColor   = isDark ? [UIColor colorWithWhite:1.0 alpha:0.14]
                                    : [UIColor colorWithWhite:0.0 alpha:0.10];
            break;
    }
    self.sepTop.backgroundColor = separatorColor;
    self.sepAfterCharging.backgroundColor = separatorColor;
    self.sepAfterBattery.backgroundColor = separatorColor;
    self.sepAfterBluetooth.backgroundColor = separatorColor;

    self.chargingMidDivider.backgroundColor = dividerColor;
    self.batteryMidDivider.backgroundColor = dividerColor;
}

#pragma mark - 显隐

- (void)applyMask:(unsigned long long)mask
{
    unsigned long long effective = mask & 0xffc;

    self.toolsMask = effective;
    self.hidden = (effective == 0);

    BOOL noCharging  = ((mask & 4) == 0);
    BOOL noBattery   = ((mask & 8) == 0);
    BOOL noBluetooth = ((mask & 0x10) == 0);

    self.sepTop.hidden = (effective == 0);

    self.chargingIcon.hidden        = noCharging;
    self.chargingTitle.hidden       = noCharging;
    self.chargingMidDivider.hidden  = noCharging;
    self.chargingCellPower.hidden   = noCharging;
    self.chargingCellMode.hidden    = noCharging;

    if (noCharging) {
        self.chargingCellActual.hidden  = YES;
        self.chargingCellVoltage.hidden = YES;
    } else {
        BOOL collapsed = !self.chargingExpanded;
        self.chargingCellActual.hidden  = collapsed;
        self.chargingCellVoltage.hidden = collapsed;
    }

    self.batteryIcon.hidden        = noBattery;
    self.batteryHeaderTitle.hidden = noBattery;
    self.batteryMidDivider.hidden  = noBattery;
    self.batteryCellLevel.hidden   = noBattery;
    self.batteryCellHealth.hidden  = noBattery;
    self.batteryCellTemp.hidden    = noBattery;
    self.batteryCellCycle.hidden   = noBattery;
    self.batteryCellCurrent.hidden = noBattery;
    self.batteryCellRemain.hidden  = noBattery;

    self.btIcon.hidden        = noBluetooth;
    self.btHeaderTitle.hidden = noBluetooth;

    BOOL hideEmpty = noBluetooth || (self.btDeviceCount != 0);
    self.btEmptyLabel.hidden = hideEmpty;

    for (NSUInteger i = 0; i < self.btDeviceNameLabels.count; i++) {
        BOOL hide = noBluetooth || (i >= self.btDeviceCount);
        [self.btDeviceNameLabels[i] setHidden:hide];
        [self.btDevicePctLabels[i] setHidden:hide];
    }

    BOOL noCPU     = ((mask & 0x20) == 0);
    BOOL noMemory  = ((mask & 0x40) == 0);
    BOOL noStorage = ((mask & 0x80) == 0);
    BOOL noThermal = ((mask & 0x100) == 0);
    BOOL noIP      = ((mask & 0x200) == 0);
    BOOL noUptime  = ((mask & 0x400) == 0);
    BOOL noSteps   = ((mask & 0x800) == 0);

    self.cpuIcon.hidden = noCPU;
    self.cpuTitle.hidden = noCPU;
    self.cpuValue.hidden = noCPU;

    self.memIcon.hidden = noMemory;
    self.memTitle.hidden = noMemory;
    self.memValue.hidden = noMemory;

    self.storageIcon.hidden = noStorage;
    self.storageTitle.hidden = noStorage;
    self.storageValue.hidden = noStorage;

    self.thermalIcon.hidden = noThermal;
    self.thermalTitle.hidden = noThermal;
    self.thermalValue.hidden = noThermal;

    self.ipIcon.hidden = noIP;
    self.ipTitle.hidden = noIP;
    self.ipValue.hidden = noIP;
    if (noIP) {
        _ipRowRect = CGRectZero;
    }

    self.stepsIcon.hidden = noSteps;
    self.stepsTitle.hidden = noSteps;
    self.stepsValue.hidden = noSteps;

    self.uptimeIcon.hidden = noUptime;
    self.uptimeTitle.hidden = noUptime;
    self.uptimeValue.hidden = noUptime;

    // 分隔线：只有「上面这一块在、下面还有东西」才显示
    BOOL hasBelow = ((mask & 0xff0) != 0);
    BOOL showAfterCharging;
    if (noCharging) {
        showAfterCharging = NO;
    } else if (noBattery) {
        showAfterCharging = hasBelow;
    } else {
        showAfterCharging = YES;
    }
    self.sepAfterCharging.hidden = !showAfterCharging;

    self.sepAfterBattery.hidden = !(hasBelow && !noBattery);

    BOOL belowBluetooth = ((mask & 0xfe0) != 0);
    self.sepAfterBluetooth.hidden = !(belowBluetooth && !noBluetooth);

    [self setNeedsLayout];
}

#pragma mark - 刷新数据

- (BOOL)updateSnapshot:(DISystemSnapshot *)snapshot
{
    if (!snapshot) {
        return NO;
    }

    BOOL layoutNeeded = NO;
    unsigned long long mask = self.toolsMask;

    if ((mask >> 2) & 1ULL) {
        BOOL connected = snapshot.isExternalConnected;

        if ((connected ? 1 : 0) != (self.chargingExpanded ? 1 : 0)) {
            self.chargingExpanded = connected;
            self.chargingCellActual.hidden  = !connected;
            self.chargingCellVoltage.hidden = !connected;
            layoutNeeded = YES;
        }

        NSString *power = snapshot.chargingText.length > 0 ? snapshot.chargingText : @"未充电";
        self.chargingCellPower.attributedText = DITitleValueText(@"功率", power);

        NSString *mode = snapshot.chargingModeText.length > 0 ? snapshot.chargingModeText : @"无";
        self.chargingCellMode.attributedText = DITitleValueText(@"方式", mode);

        if (connected) {
            NSString *actual = snapshot.chargingActualWattsText.length > 0
                ? snapshot.chargingActualWattsText : @"--";
            self.chargingCellActual.attributedText = DITitleValueText(@"实测", actual);

            NSString *voltage = snapshot.chargingVoltageText.length > 0
                ? snapshot.chargingVoltageText : @"--";
            self.chargingCellVoltage.attributedText = DITitleValueText(@"电压", voltage);
        }
    }

    mask = self.toolsMask;
    if ((mask >> 3) & 1ULL) {
        self.batteryCellLevel.attributedText =
            DITitleValueText(@"电量", snapshot.batteryLevelText);
        self.batteryCellHealth.attributedText =
            DITitleValueText(@"健康", snapshot.batteryHealthText);
        self.batteryCellTemp.attributedText =
            DITitleValueText(@"温度", snapshot.batteryTempText);
        self.batteryCellCycle.attributedText =
            DITitleValueText(@"循环", snapshot.batteryCycleText);
        self.batteryCellCurrent.attributedText =
            DITitleValueText(@"电流", snapshot.batteryCurrentText);
        self.batteryCellRemain.attributedText =
            DITitleValueText(@"容量", snapshot.batteryRemainText);

        long long level = snapshot.batteryLevelPercent;
        if (level != self.lastBatteryLevel) {
            self.lastBatteryLevel = level;

            NSString *iconName;
            if (level > 85)      iconName = @"battery.100";
            else if (level > 65) iconName = @"battery.75";
            else if (level > 35) iconName = @"battery.50";
            else if (level > 15) iconName = @"battery.25";
            else                 iconName = @"battery.0";

            self.batteryIcon.image = DISymbolImage(iconName);
            self.batteryIcon.tintColor = [UIColor secondaryLabelColor];
        }
    }

    mask = self.toolsMask;
    if ((mask >> 4) & 1ULL) {
        NSArray *devices = snapshot.bluetoothDevices ?: @[];
        NSUInteger shown = MIN(devices.count, self.btDeviceNameLabels.count);

        if (shown != self.btDeviceCount) {
            self.btDeviceCount = shown;
            self.btEmptyLabel.hidden = (shown != 0);

            for (NSUInteger i = 0; i < self.btDeviceNameLabels.count; i++) {
                BOOL hide = (i >= shown);
                [self.btDeviceNameLabels[i] setHidden:hide];
                [self.btDevicePctLabels[i] setHidden:hide];
            }
            [self setNeedsLayout];
            layoutNeeded = YES;
        }

        for (NSUInteger i = 0; i < shown; i++) {
            DIBluetoothBatteryItem *item = devices[i];
            [self.btDeviceNameLabels[i] setText:item.name];
            [self.btDevicePctLabels[i] setText:item.percentText];
        }
    }

    mask = self.toolsMask;
    if ((mask >> 5) & 1ULL) {
        self.cpuValue.text = snapshot.cpuText.length > 0 ? snapshot.cpuText : @"--";
    }

    mask = self.toolsMask;
    if ((mask >> 6) & 1ULL) {
        self.memValue.text = snapshot.memoryText.length > 0 ? snapshot.memoryText : @"--";
    }

    mask = self.toolsMask;
    if ((mask >> 7) & 1ULL) {
        self.storageValue.text = snapshot.storageText.length > 0 ? snapshot.storageText : @"--";
    }

    mask = self.toolsMask;
    if ((mask >> 8) & 1ULL) {
        self.thermalValue.text = snapshot.thermalText.length > 0 ? snapshot.thermalText : @"正常";

        long long level = snapshot.thermalLevel;
        if (level >= 3) {
            self.thermalValue.textColor = [UIColor systemRedColor];
        } else if (level == 2) {
            self.thermalValue.textColor = [UIColor systemOrangeColor];
        } else {
            self.thermalValue.textColor = [UIColor labelColor];
        }
    }

    mask = self.toolsMask;
    if ((mask >> 9) & 1ULL) {
        self.currentIPAddress = snapshot.networkIPText;
        self.hasValidIP = snapshot.hasValidNetworkIP;

        if (!self.showingIPCopied) {
            self.ipValue.text = snapshot.networkIPText.length > 0
                ? snapshot.networkIPText : @"未连接";
            self.ipValue.textColor = snapshot.hasValidNetworkIP
                ? [UIColor labelColor]
                : [UIColor secondaryLabelColor];
        }
    }

    mask = self.toolsMask;
    if ((mask >> 11) & 1ULL) {
        self.stepsValue.text = snapshot.stepsText.length > 0 ? snapshot.stepsText : @"-- 步";
    }

    mask = self.toolsMask;
    if ((mask >> 10) & 1ULL) {
        self.uptimeValue.text = snapshot.uptimeText.length > 0 ? snapshot.uptimeText : @"--";
    }

    if (layoutNeeded) {
        [self setNeedsLayout];
        return YES;
    }
    return NO;
}

#pragma mark - 点按（IP 复制）

- (BOOL)handleTapAtLocalPoint:(CGPoint)point
{
    unsigned long long mask = self.toolsMask;
    if (!((mask >> 9) & 1ULL) || !self.hasValidIP) {
        return NO;
    }
    if (self.currentIPAddress.length == 0) {
        return NO;
    }
    if (CGRectIsEmpty(_ipRowRect)) {
        return NO;
    }

    // 命中区向外扩：左右 6，上下 4
    CGRect hitRect = CGRectInset(_ipRowRect, -6.0, -4.0);
    if (!CGRectContainsPoint(hitRect, point)) {
        return NO;
    }

    [UIPasteboard generalPasteboard].string = self.currentIPAddress;
    NSLog(@"[DateInfo] 复制本机IP | %@", self.currentIPAddress);

    UIImpactFeedbackGenerator *generator =
        [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [generator impactOccurred];

    unsigned long long generation = self.ipCopyGeneration + 1;
    self.ipCopyGeneration = generation;
    self.showingIPCopied = YES;

    self.ipValue.text = @"已复制";
    self.ipValue.textColor = [UIColor systemGreenColor];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (strongSelf.ipCopyGeneration != generation) {
            return;
        }
        strongSelf.showingIPCopied = NO;
        strongSelf.ipValue.text = strongSelf.currentIPAddress.length > 0
            ? strongSelf.currentIPAddress : @"未连接";
        strongSelf.ipValue.textColor = strongSelf.hasValidIP
            ? [UIColor labelColor]
            : [UIColor secondaryLabelColor];
    });

    return YES;
}

#pragma mark - 单行布局

- (void)di_layoutRowAtY:(double)y
                  width:(double)width
                   icon:(id)icon
                  title:(id)title
                  value:(id)value
{
    UIView *iconView   = icon;
    UILabel *titleLabel = title;
    UILabel *valueLabel = value;

    iconView.frame = CGRectMake(0, y + kDIIconOffsetY, kDIIconSize, kDIIconSize);

    double titleWidth = (double)(long long)[titleLabel sizeThatFits:CGSizeMake(width * 0.65, kDIRowHeight)].width;
    if (titleWidth <= 28.0) {
        titleWidth = 28.0;
    }
    titleLabel.frame = CGRectMake(kDITitleX, y, titleWidth, kDIRowHeight);

    double valueX = titleWidth + kDITitleX + 4.0;
    double valueW = width - valueX;
    if (valueW <= 0.0) {
        valueW = 0.0;
    }
    valueLabel.frame = CGRectMake(valueX, y, valueW, kDIRowHeight);
}

#pragma mark - 总布局

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0.0) {
        return;
    }

    unsigned long long mask = self.toolsMask;
    if (mask == 0) {
        return;
    }

    self.sepTop.frame = CGRectMake(0, 0, width, kDISeparatorH);

    double centerX = width * 0.5;
    double leftW   = centerX - 7.0;
    if (leftW <= 0.0) leftW = 0.0;
    double rightX  = centerX + 7.0;
    double rightW  = width - rightX;
    if (rightW <= 0.0) rightW = 0.0;

    BOOL hasCharging  = ((mask >> 2) & 1ULL) != 0;
    BOOL hasBattery   = ((mask >> 3) & 1ULL) != 0;
    BOOL hasBluetooth = ((mask >> 4) & 1ULL) != 0;
    BOOL hasToolRows  = ((mask & 0xfe0) != 0);

    double y = 6.5;

    // —— 充电块
    if (hasCharging) {
        self.chargingIcon.frame = CGRectMake(0, 8.0, kDIIconSize, kDIIconSize);
        self.chargingTitle.frame = CGRectMake(kDITitleX, 6.5, width - kDITitleX - 4.0, kDITitleHeight);

        self.chargingCellPower.frame = CGRectMake(0, 23.0, leftW, 15.5);
        self.chargingCellMode.frame  = CGRectMake(rightX, 23.0, rightW, 15.5);

        if (!self.chargingExpanded) {
            self.chargingCellActual.frame  = CGRectZero;
            self.chargingCellVoltage.frame = CGRectZero;
            self.chargingMidDivider.frame = CGRectMake(centerX - 0.25, 25.0, 0.5, 11.5);
            y = kDIChargingH;
        } else {
            self.chargingCellActual.frame  = CGRectMake(0, 40.0, leftW, 15.5);
            self.chargingCellVoltage.frame = CGRectMake(rightX, 40.0, rightW, 15.5);
            self.chargingMidDivider.frame = CGRectMake(centerX - 0.25, 25.0, 0.5, 29.0);
            y = kDIChargingOpenH;
        }

        if (hasBattery || hasBluetooth || hasToolRows) {
            self.sepAfterCharging.frame = CGRectMake(0, y + kDISeparatorY, width, kDISeparatorH);
            y += kDIBlockGap;
        }
    }

    // —— 电池块
    if (hasBattery) {
        self.batteryIcon.frame = CGRectMake(0, y + 1.75, kDIIconSize, kDIIconSize);
        self.batteryHeaderTitle.frame = CGRectMake(kDITitleX, y, width - kDITitleX - 4.0, kDITitleHeight);

        double row1 = y + 15.0 + 2.0;
        double row2 = row1 + 15.5 + 2.0;
        double row3 = row2 + 15.5 + 2.0;

        double dividerH = ((row3 + 15.5) - row1) - 4.0;
        if (dividerH <= 8.0) {
            dividerH = 8.0;
        }
        self.batteryMidDivider.frame = CGRectMake(centerX - 0.25, row1 + 2.0, 0.5, dividerH);

        self.batteryCellLevel.frame   = CGRectMake(0, row1, leftW, 15.5);
        self.batteryCellHealth.frame  = CGRectMake(rightX, row1, rightW, 15.5);
        self.batteryCellTemp.frame    = CGRectMake(0, row2, leftW, 15.5);
        self.batteryCellCycle.frame   = CGRectMake(rightX, row2, rightW, 15.5);
        self.batteryCellCurrent.frame = CGRectMake(0, row3, leftW, 15.5);
        self.batteryCellRemain.frame  = CGRectMake(rightX, row3, rightW, 15.5);

        y += kDIBatteryH;

        if (hasBluetooth || hasToolRows) {
            self.sepAfterBattery.frame = CGRectMake(0, y + kDISeparatorY, width, kDISeparatorH);
            y += kDIBlockGap;
        }
    }

    // —— 蓝牙块
    if (hasBluetooth) {
        double blockHeight;

        if (self.btDeviceCount == 0) {
            [self di_layoutRowAtY:y width:width icon:self.btIcon title:self.btHeaderTitle value:self.btEmptyLabel];
            blockHeight = kDIRowHeight;
        } else {
            self.btIcon.frame = CGRectMake(0, y + 1.75, kDIIconSize, kDIIconSize);
            self.btHeaderTitle.frame = CGRectMake(kDITitleX, y, width - kDITitleX - 4.0, kDITitleHeight);

            for (NSUInteger i = 0; i < self.btDeviceCount; i++) {
                double rowY = (double)i * 17.5 + y + 15.0 + 2.0;
                [self.btDeviceNameLabels[i] setFrame:CGRectMake(0, rowY, width - 36.0 - 6.0, 15.5)];
                [self.btDevicePctLabels[i] setFrame:CGRectMake(width - 36.0, rowY, 36.0, 15.5)];
            }

            blockHeight = (double)self.btDeviceCount * 15.5 + kDIRowHeight
                        + (double)(self.btDeviceCount - 1) * 2.0;
        }

        y += blockHeight;

        if (hasToolRows) {
            self.sepAfterBluetooth.frame = CGRectMake(0, y + kDISeparatorY, width, kDISeparatorH);
            y += kDIBlockGap;
        }
    }

    // —— 工具行
    _ipRowRect = CGRectZero;

    BOOL firstToolRow = YES;

    if ((mask >> 5) & 1ULL) {
        [self di_layoutRowAtY:y width:width icon:self.cpuIcon title:self.cpuTitle value:self.cpuValue];
        y += kDIRowHeight;
        firstToolRow = NO;
    }
    if ((mask >> 6) & 1ULL) {
        if (!firstToolRow) y += kDIRowGap;
        [self di_layoutRowAtY:y width:width icon:self.memIcon title:self.memTitle value:self.memValue];
        y += kDIRowHeight;
        firstToolRow = NO;
    }
    if ((mask >> 7) & 1ULL) {
        if (!firstToolRow) y += kDIRowGap;
        [self di_layoutRowAtY:y width:width icon:self.storageIcon title:self.storageTitle value:self.storageValue];
        y += kDIRowHeight;
        firstToolRow = NO;
    }
    if ((mask >> 8) & 1ULL) {
        if (!firstToolRow) y += kDIRowGap;
        [self di_layoutRowAtY:y width:width icon:self.thermalIcon title:self.thermalTitle value:self.thermalValue];
        y += kDIRowHeight;
        firstToolRow = NO;
    }
    if ((mask >> 9) & 1ULL) {
        if (!firstToolRow) y += kDIRowGap;
        [self di_layoutRowAtY:y width:width icon:self.ipIcon title:self.ipTitle value:self.ipValue];
        _ipRowRect = CGRectMake(0, y, width, kDIRowHeight);
        y += kDIRowHeight;
        firstToolRow = NO;
    }
    if ((mask >> 11) & 1ULL) {
        if (!firstToolRow) y += kDIRowGap;
        [self di_layoutRowAtY:y width:width icon:self.stepsIcon title:self.stepsTitle value:self.stepsValue];
        y += kDIRowHeight;
        firstToolRow = NO;
    }
    if ((mask >> 10) & 1ULL) {
        if (!firstToolRow) y += kDIRowGap;
        [self di_layoutRowAtY:y width:width icon:self.uptimeIcon title:self.uptimeTitle value:self.uptimeValue];
    }
}

@end
