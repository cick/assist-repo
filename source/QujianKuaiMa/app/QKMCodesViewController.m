//
//  QKMCodesViewController.m — 取件快码 Assit / Author: AssitDev
//  取件码清单：通知抓码 / 手动添加 / 剪贴板识别，集中展示不遗漏。
//
//  ── 3.2.0 ──
//   · 卡片化：品牌色边 + 单字徽标 + 等宽大字号，背景是快递 / 驿站名字的文字遮罩。
//   · 顶部 全部 / 待取 / 已取 分段筛选，列表内不再出现「已取」分组标题。
//   · 底部按 safeArea + TabBar 补留白，最后一条不会被 TabBar 压住。
//

#import "QKMCodesViewController.h"
#import "QKMConfig.h"
#import "QKMStore.h"
#import "QKMParser.h"
#import "QKMVisual.h"

static UIColor *QKMBack(void)   { return [UIColor colorWithRed:0.957 green:0.969 blue:0.965 alpha:1.0]; }
static UIColor *QKMAccent(void) { return [UIColor colorWithRed:0.055 green:0.624 blue:0.557 alpha:1.0]; }
static UIColor *QKMInk(void)    { return [UIColor colorWithRed:0.071 green:0.125 blue:0.122 alpha:1.0]; }
static UIColor *QKMGray(void)   { return [UIColor colorWithRed:0.478 green:0.529 blue:0.522 alpha:1.0]; }
static UIColor *QKMOrange(void) { return [UIColor colorWithRed:0.94 green:0.55 blue:0.20 alpha:1.0]; }

/// 来源文案：调试通道写进来的记录不再对外显示；
/// 3.5.6：原始 bundle id（com.xs.fm / com.xunmeng.pinduoduo…）换成 App 名或「通知」
static NSString *QKMDisplaySource(NSString *s) {
    if (!s.length) return @"";
    if ([s isEqualToString:@"USB调试"] || [s isEqualToString:@"USB 调试"] ||
        [s isEqualToString:@"电脑导入"] || [s isEqualToString:@"调试"]) return @"";
    return [QKMParser friendlySource:s];
}

/// 「2026-11-13 19:33:26」→「2小时55分钟」：丰巢柜机页上那个「存放时长」
static NSString *QKMKeepSince(NSString *inTime) {
    if (![inTime isKindOfClass:[NSString class]] || inTime.length < 16) return @"";
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [[NSDateFormatter alloc] init]; f.dateFormat = @"yyyy-MM-dd HH:mm:ss"; });
    NSDate *d = [f dateFromString:inTime];
    if (!d) {
        f.dateFormat = @"yyyy-MM-dd HH:mm";
        d = [f dateFromString:inTime];
        f.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    }
    if (!d) return @"";
    NSInteger sec = (NSInteger)[[NSDate date] timeIntervalSinceDate:d];
    if (sec <= 0) return @"";
    NSInteger h = sec / 3600, m = (sec % 3600) / 60;
    if (h > 0) return [NSString stringWithFormat:@"%ld小时%ld分钟", (long)h, (long)m];
    if (m > 0) return [NSString stringWithFormat:@"%ld分钟", (long)m];
    return @"刚刚";
}

static NSString *QKMWhenText(NSDate *d) {
    if (![d isKindOfClass:[NSDate class]]) return @"";
    NSTimeInterval t = -[d timeIntervalSinceNow];
    if (t < 60) return @"刚刚";
    if (t < 3600) return [NSString stringWithFormat:@"%ld 分钟前", (long)(t / 60)];
    if (t < 86400) return [NSString stringWithFormat:@"%ld 小时前", (long)(t / 3600)];
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [[NSDateFormatter alloc] init]; f.dateFormat = @"MM-dd HH:mm"; });
    return [f stringFromDate:d];
}

#pragma mark - 手动添加（多行全文粘贴）

@interface QKMAddViewController : UIViewController
@property (nonatomic, copy) void (^onCommit)(NSString *text);
@end

@implementation QKMAddViewController {
    UITextView *_text;
    UILabel *_preview;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"添加快件短信";
    self.view.backgroundColor = QKMBack();
    self.navigationController.navigationBar.tintColor = QKMAccent();
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"收录" style:UIBarButtonItemStyleDone target:self action:@selector(commit)];

    CGFloat W = CGRectGetWidth(self.view.bounds);
    UILabel *tip = [[UILabel alloc] initWithFrame:CGRectMake(16, 92, W - 32, 36)];
    tip.text = @"把整段短信 / 配送通知粘进来，自动抓码并归类；\n也可以只手填一个取件码、货架号。";
    tip.font = [UIFont systemFontOfSize:12];
    tip.textColor = QKMGray();
    tip.numberOfLines = 2;
    [self.view addSubview:tip];

    _text = [[UITextView alloc] initWithFrame:CGRectMake(14, 134, W - 28, 224)];
    _text.font = [UIFont systemFontOfSize:15];
    _text.textColor = QKMInk();
    _text.backgroundColor = [UIColor whiteColor];
    _text.layer.cornerRadius = 14;
    _text.layer.borderColor = [UIColor colorWithRed:0.88 green:0.91 blue:0.90 alpha:1.0].CGColor;
    _text.layer.borderWidth = 1;
    _text.textContainerInset = UIEdgeInsetsMake(12, 10, 12, 10);
    _text.autocorrectionType = UITextAutocorrectionTypeNo;
    _text.text = [UIPasteboard generalPasteboard].string ?: @"";
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(textChanged:)
        name:UITextViewTextDidChangeNotification object:_text];
    [self.view addSubview:_text];

    UIButton *paste = [UIButton buttonWithType:UIButtonTypeSystem];
    paste.frame = CGRectMake(16, 366, 110, 34);
    [paste setTitle:@"重新粘贴剪贴板" forState:UIControlStateNormal];
    paste.titleLabel.font = [UIFont systemFontOfSize:13];
    [paste addTarget:self action:@selector(pasteAgain) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:paste];

    UIButton *sample = [UIButton buttonWithType:UIButtonTypeSystem];
    sample.frame = CGRectMake(W - 132, 366, 116, 34);
    [sample setTitle:@"填入示例短信" forState:UIControlStateNormal];
    sample.titleLabel.font = [UIFont systemFontOfSize:13];
    [sample addTarget:self action:@selector(fillSample) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:sample];

    _preview = [[UILabel alloc] initWithFrame:CGRectMake(16, 406, W - 32, 56)];
    _preview.font = [UIFont systemFontOfSize:13];
    _preview.textColor = QKMAccent();
    _preview.numberOfLines = 3;
    [self.view addSubview:_preview];
    [self updatePreview];
}

- (void)textChanged:(NSNotification *)n { [self updatePreview]; }
- (void)pasteAgain { _text.text = [UIPasteboard generalPasteboard].string ?: @""; [self updatePreview]; }
- (void)fillSample {
    _text.text = @"【欢猫驿站】快递员提醒您，请凭取件码759003到丰清路2号G区韵达快递超市1柜智能柜取您的快递";
    [self updatePreview];
}

- (void)updatePreview {
    NSString *t = _text.text ?: @"";
    NSArray *codes = [QKMParser codesFromText:t];
    if (codes.count) {
        _preview.text = [NSString stringWithFormat:@"✓ 识别到 %lu 个码：%@\n归类：%@ · 来源全文 %lu 字，已保存在记录里可回看",
            (unsigned long)codes.count, [codes componentsJoinedByString:@" / "],
            [QKMParser stationFromText:t section:@""], (unsigned long)t.length];
        _preview.textColor = QKMAccent();
    } else if (t.length) {
        _preview.text = @"未识别到取件码。可检查是否为纯文本，或到「设置」里补充自定义关键词。";
        _preview.textColor = QKMOrange();
    } else {
        _preview.text = @"粘贴整段短信后，这里会实时显示识别结果。";
        _preview.textColor = QKMGray();
    }
}

- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)commit {
    NSString *text = _text.text ?: @"";
    if (!text.length) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"内容为空"
            message:@"请先粘贴短信全文，或手填一个取件码" preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    if (self.onCommit) self.onCommit(text);
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
@end

#pragma mark - 取件码卡片

/// 3.5.4：详情卡（有运单号 / 派件员）要更高一行，
/// 运单号单独一行放，右边跟一个复制按钮。只有格口的不算，保持原高度不浪费空间。
static BOOL QKMRecordHasDetail(NSDictionary *r) {
    if (![r isKindOfClass:[NSDictionary class]]) return NO;
    if ([QKMStore isReminder:r]) return NO;
    return ([r[QKMKeyWaybill] length] || [r[QKMKeyStaffPhone] length]);
}

static const CGFloat kQKMRowPlain  = 122;
static const CGFloat kQKMRowDetail = 162;

@interface QKMAppCodeCell : UITableViewCell
@property (nonatomic, assign) BOOL detailStyle;
@property (nonatomic, copy) void (^onCall)(NSString *phone);
@property (nonatomic, copy) void (^onCopyWaybill)(NSString *waybill);
- (void)configureWithRecord:(NSDictionary *)r;
@end

@implementation QKMAppCodeCell {
    UIView *_bg;
    UIView *_strip;
    UIView *_chip;
    UILabel *_chipText;
    UIImageView *_chipIcon;
    UILabel *_watermark;
    UILabel *_title;
    UILabel *_time;
    UILabel *_code;
    UILabel *_meta;
    UIImageView *_action;
    UILabel *_deadline;
    UIButton *_phoneBtn;
    UILabel *_waybill;
    UIButton *_copyBtn;
    NSString *_phoneText;
    NSString *_waybillText;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _bg = [[UIView alloc] init];
        _bg.backgroundColor = [UIColor whiteColor];
        _bg.layer.cornerRadius = 20;
        _bg.layer.borderColor = [UIColor colorWithRed:0.90 green:0.93 blue:0.92 alpha:1.0].CGColor;
        _bg.layer.borderWidth = 0.5;
        _bg.clipsToBounds = YES;
        _bg.layer.shadowColor = [UIColor colorWithRed:0.20 green:0.35 blue:0.33 alpha:1.0].CGColor;
        _bg.layer.shadowOpacity = 0.06;
        _bg.layer.shadowRadius = 8;
        _bg.layer.shadowOffset = CGSizeMake(0, 2);
        [self.contentView addSubview:_bg];

        _strip = [[UIView alloc] init];
        [_bg addSubview:_strip];

        _watermark = [[UILabel alloc] init];
        _watermark.textAlignment = NSTextAlignmentRight;
        _watermark.font = [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy];
        _watermark.adjustsFontSizeToFitWidth = YES;
        _watermark.minimumScaleFactor = 0.6;
        [_bg addSubview:_watermark];

        _chip = [[UIView alloc] init];
        _chip.layer.cornerRadius = 16;
        [_bg addSubview:_chip];
        _chipText = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 32, 32)];
        _chipText.textAlignment = NSTextAlignmentCenter;
        _chipText.textColor = [UIColor whiteColor];
        _chipText.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
        [_chip addSubview:_chipText];

        _chipIcon = [[UIImageView alloc] initWithFrame:CGRectMake(7, 7, 18, 18)];
        _chipIcon.contentMode = UIViewContentModeScaleAspectFit;
        _chipIcon.tintColor = [UIColor whiteColor];
        _chipIcon.hidden = YES;
        [_chip addSubview:_chipIcon];

        _title = [[UILabel alloc] init];
        _title.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        _title.textColor = QKMInk();
        [_bg addSubview:_title];

        _time = [[UILabel alloc] init];
        _time.font = [UIFont systemFontOfSize:10.5];
        _time.textColor = QKMGray();
        [_bg addSubview:_time];

        // 剩余时间：还剩 5 小时 / 今天 21 点前 / 已超 2 小时
        _deadline = [[UILabel alloc] init];
        _deadline.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        _deadline.textColor = QKMGray();
        _deadline.textAlignment = NSTextAlignmentRight;
        _deadline.adjustsFontSizeToFitWidth = YES;
        _deadline.minimumScaleFactor = 0.8;
        [_bg addSubview:_deadline];

        _code = [[UILabel alloc] init];
        _code.adjustsFontSizeToFitWidth = YES;
        _code.minimumScaleFactor = 0.7;
        [_bg addSubview:_code];

        _meta = [[UILabel alloc] init];
        _meta.font = [UIFont systemFontOfSize:10.5];
        _meta.textColor = QKMGray();
        _meta.lineBreakMode = NSLineBreakByTruncatingTail;
        [_bg addSubview:_meta];

        _action = [[UIImageView alloc] init];
        _action.contentMode = UIViewContentModeScaleAspectFit;
        [_bg addSubview:_action];

        // ── 3.5.4：派件员电话（点一下直接拨号）
        _phoneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        _phoneBtn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        _phoneBtn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
        _phoneBtn.hidden = YES;
        [_phoneBtn addTarget:self action:@selector(phoneTapped) forControlEvents:UIControlEventTouchUpInside];
        [_bg addSubview:_phoneBtn];

        // ── 3.5.4：运单号单独一行 + 复制按钮
        _waybill = [[UILabel alloc] init];
        _waybill.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightRegular];
        _waybill.textColor = QKMGray();
        _waybill.lineBreakMode = NSLineBreakByTruncatingTail;
        _waybill.hidden = YES;
        [_bg addSubview:_waybill];

        _copyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        _copyBtn.hidden = YES;
        @try {
            [_copyBtn setImage:[UIImage systemImageNamed:@"doc.on.doc"]
                      forState:UIControlStateNormal];
        } @catch (__unused NSException *e) {}
        [_copyBtn addTarget:self action:@selector(copyWaybillTapped) forControlEvents:UIControlEventTouchUpInside];
        [_bg addSubview:_copyBtn];
    }
    return self;
}

- (void)phoneTapped {
    if (_phoneText.length && self.onCall) self.onCall(_phoneText);
}

- (void)copyWaybillTapped {
    if (_waybillText.length && self.onCopyWaybill) self.onCopyWaybill(_waybillText);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = CGRectGetWidth(self.contentView.bounds);
    CGFloat h = self.detailStyle ? (kQKMRowDetail - 10) : (kQKMRowPlain - 10);
    CGFloat w = W - 28;
    _bg.frame = CGRectMake(14, 5, w, h);
    _strip.frame = CGRectMake(0, 0, 4, h);
    _watermark.frame = CGRectMake(w * 0.28, 32, w * 0.72 - 14, 46);
    _chip.frame = CGRectMake(16, 15, 32, 32);
    _title.frame = CGRectMake(58, 14, w - 58 - 22, 20);
    // 到期时间按实际文字宽度右对齐；时间/来源行只用它左边的空间，不重叠
    NSString *dl = _deadline.hidden ? @"" : (_deadline.text ?: @"");
    CGFloat dlW = 0;
    if (dl.length) {
        dlW = ceil([dl sizeWithAttributes:@{NSFontAttributeName: _deadline.font}].width) + 2;
        dlW = MIN(dlW, floor(w * 0.46));
    }
    _deadline.frame = CGRectMake(w - 16 - dlW, 31, dlW, 16);
    CGFloat timeRight = dlW > 0 ? (w - 16 - dlW - 10) : (w - 16);
    _time.frame = CGRectMake(58, 33, MAX(80, timeRight - 58), 15);
    _code.frame = CGRectMake(58, 53, w - 58 - 58, 35);
    _action.frame = CGRectMake(w - 36, 58, 22, 22);

    if (self.detailStyle) {
        _meta.frame = CGRectMake(58, 89, w - 58 - 16, 14);
        BOOL phone = !_phoneBtn.hidden, wb = !_waybill.hidden;
        if (phone && wb) {
            _phoneBtn.frame = CGRectMake(54, 105, w - 54 - 16, 20);
            _waybill.frame = CGRectMake(58, 127, w - 58 - 16 - 32, 16);
            _copyBtn.frame = CGRectMake(w - 16 - 30, 121, 30, 28);
        } else if (phone) {
            _phoneBtn.frame = CGRectMake(54, 109, w - 54 - 16, 22);
            _copyBtn.frame = CGRectZero;
        } else if (wb) {
            _waybill.frame = CGRectMake(58, 111, w - 58 - 16 - 32, 16);
            _copyBtn.frame = CGRectMake(w - 16 - 30, 105, 30, 28);
        }
    } else {
        _meta.frame = CGRectMake(58, 91, w - 58 - 26, 13);
        _phoneBtn.frame = CGRectZero;
        _waybill.frame = CGRectZero;
        _copyBtn.frame = CGRectZero;
    }
}

- (void)configureWithRecord:(NSDictionary *)r {
    QKMBrand *brand = [QKMBrand brandForRecord:r];
    BOOL done = [r[QKMKeyDone] boolValue];
    NSDate *date = r[QKMKeyDate];

    // 3.5.6：App 液态开启时，未取卡片铺一层可读玻璃（深色字底下有实色兜着）；
    // 已取卡保持灰底不动，玻璃层要在换回实底前拆掉（cell 复用会带来旧玻璃）
    if (!done && [QKMGlass onForTarget:1]) {
        _bg.backgroundColor = [UIColor clearColor];
        [QKMGlass applyToView:_bg corner:20 tint:nil readable:YES];
    } else {
        [QKMGlass stripGlass:_bg];
        _bg.backgroundColor = done ? [UIColor colorWithRed:0.972 green:0.980 blue:0.978 alpha:1.0]
                                   : [UIColor whiteColor];
        _bg.layer.borderWidth = 0.5;
        _bg.layer.borderColor = [UIColor colorWithRed:0.90 green:0.93 blue:0.92 alpha:1.0].CGColor;
    }
    _strip.backgroundColor = done ? [UIColor colorWithRed:0.88 green:0.90 blue:0.90 alpha:1.0] : brand.color;
    _chip.backgroundColor = done ? [UIColor colorWithRed:0.88 green:0.90 blue:0.90 alpha:1.0] : brand.color;
    if (brand.generic) {
        _chipText.hidden = YES;
        _chipIcon.hidden = NO;
        _chipIcon.image = QKMSourceSymbol(r[QKMKeySource] ?: @"");
        _chipIcon.tintColor = done ? QKMGray() : [UIColor whiteColor];
    } else {
        _chipIcon.hidden = YES;
        _chipText.hidden = NO;
        _chipText.text = brand.shortName;
        _chipText.textColor = done ? QKMGray() : [UIColor whiteColor];
    }

    NSString *station = r[QKMKeyStation] ?: @"";
    NSString *title = station.length ? station : brand.name;
    if ([title isEqualToString:@"其它"] || !title.length) title = brand.name;
    _title.text = title;
    _title.textColor = done ? QKMGray() : QKMInk();

    NSString *src = QKMDisplaySource(r[QKMKeySource] ?: @"");
    if ([src isEqualToString:title]) src = @"";
    _time.text = [NSString stringWithFormat:@"%@%@%@", QKMWhenText(date), src.length ? @" · " : @"", src];

    NSString *dl = done ? @"" : [QKMParser deadlineTextForRecord:r];
    _deadline.hidden = !dl.length;
    _deadline.text = dl;
    if ([dl hasPrefix:@"已超"]) {
        _deadline.textColor = [UIColor colorWithRed:0.87 green:0.28 blue:0.25 alpha:1.0];
    } else if ([QKMParser isRecordUrgent:r]) {
        _deadline.textColor = QKMOrange();
    } else {
        _deadline.textColor = QKMGray();
    }
    [self setNeedsLayout];

    // 3.5.1：无码提醒（通知只说「有快递到柜」）用「待取件」占位，不再显示一张空白码卡
    BOOL reminder = [QKMStore isReminder:r];
    NSString *codeText = [QKMStore displayCodeForRecord:r];
    NSMutableAttributedString *as = [[NSMutableAttributedString alloc]
        initWithString:codeText attributes:@{
            NSFontAttributeName: reminder
                ? [UIFont systemFontOfSize:23 weight:UIFontWeightBold]
                : [UIFont monospacedDigitSystemFontOfSize:27 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: done ? QKMGray() : (reminder ? QKMAccent() : QKMInk()),
            NSKernAttributeName: @(reminder ? 0.6 : 1.2)
        }];
    if (done) {
        [as addAttribute:NSStrikethroughStyleAttributeName value:@(NSUnderlineStyleSingle)
                   range:NSMakeRange(0, as.length)];
        [as addAttribute:NSStrikethroughColorAttributeName value:QKMGray()
                   range:NSMakeRange(0, as.length)];
    }
    _code.attributedText = as;

    NSString *addr = r[QKMKeyAddress] ?: @"";
    NSString *cat = r[QKMKeyCategory] ?: brand.category;
    if (reminder) {
        // 提醒卡：说明这波提示来自哪些 App，点一下直接跳过去看码
        // 3.5.6：来源走对外文案（拼多多 / 支付宝 + 拼多多…），不再出现原始包名
        NSString *hint = r[QKMKeyHint] ?: @"通知提醒";
        NSInteger hits = [r[QKMKeyHits] integerValue];
        NSString *srcName = QKMDisplaySource(r[QKMKeySource] ?: @"");
        _meta.text = [NSString stringWithFormat:@"%@%@ · 来源%@ · 点一下打开",
                      hint, hits > 1 ? [NSString stringWithFormat:@"（%ld 条）", (long)hits] : @"",
                      srcName.length ? srcName : @"通知"];
    } else if (addr.length) {
        _meta.text = [NSString stringWithFormat:@"%@ · %@", cat.length ? cat : @"包裹", addr];
    } else {
        _meta.text = cat.length ? cat : @"本机记录";
    }

    // 3.5.2：从丰巢订单详情捞回来的字段，直接摊在卡片上
    //  标题行 = 柜机名；说明行 = 快递公司 · 格口；再往下 = 派件员（可拨号）+ 运单号（可复制）
    NSString *slot = r[QKMKeySlot] ?: @"";
    NSString *waybill = r[QKMKeyWaybill] ?: @"";
    NSString *inTime = r[QKMKeyInTime] ?: @"";
    NSString *phone = r[QKMKeyStaffPhone] ?: @"";
    BOOL detail = QKMRecordHasDetail(r);
    self.detailStyle = detail;

    _phoneText = phone;
    _waybillText = waybill;
    _phoneBtn.hidden = !(detail && phone.length);
    _waybill.hidden = !(detail && waybill.length);
    _copyBtn.hidden = !(detail && waybill.length);

    if (!_phoneBtn.hidden) {
        // 3.5.4：这行现在真的能点（tel: 拨号），所以文案直接写「点此拨打」
        [_phoneBtn setTitle:[NSString stringWithFormat:@"☎ 派件 %@ · 点此拨打", phone]
                   forState:UIControlStateNormal];
        [_phoneBtn setTitleColor:(done ? QKMGray() : QKMAccent()) forState:UIControlStateNormal];
    }
    if (!_waybill.hidden) {
        _waybill.text = [NSString stringWithFormat:@"运单 %@", waybill];
        _waybill.textColor = done ? QKMGray() : QKMInk();
        _copyBtn.tintColor = done ? QKMGray() : QKMAccent();
    }

    if (detail) {
        NSMutableArray *parts = [NSMutableArray array];
        if (cat.length) [parts addObject:cat];
        if (slot.length) [parts addObject:slot];
        _meta.text = [parts componentsJoinedByString:@" · "];
        if (inTime.length) {
            // 只留「时:分」，前面补一句入柜，用户一眼知道是哪天的件
            NSString *hm = inTime;
            NSRange rr = [inTime rangeOfString:@" " options:NSBackwardsSearch];
            if (rr.location != NSNotFound && inTime.length > rr.location + 1)
                hm = [inTime substringFromIndex:rr.location + 1];
            if (hm.length > 5) hm = [hm substringToIndex:5];
            // 3.5.3：顺手算出「已存放多久」—— 柜机页面上叫「存放时长」，
            // 用户最关心的其实是「还有多久开始收费」，这个数得摆出来
            NSString *keep = QKMKeepSince(inTime);
            _time.text = [NSString stringWithFormat:@"入柜 %@%@%@", hm,
                          keep.length ? [@" · 已存 " stringByAppendingString:keep] : @"",
                          src.length ? [@" · " stringByAppendingString:src] : @""];
        }
    }

    _watermark.text = brand.name;
    // 3.5.4：水印加深（原来 0.09 几乎看不见）
    _watermark.textColor = [brand.color colorWithAlphaComponent:done ? 0.08 : 0.15];

    UIImage *img = nil;
    @try {
        img = [UIImage systemImageNamed:done ? @"checkmark.circle.fill"
                                             : (reminder ? @"arrow.up.right.square.fill" : @"doc.on.doc")];
    } @catch (__unused NSException *e) {}
    _action.image = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    _action.tintColor = done ? QKMAccent() : (reminder ? QKMAccent()
                                                      : [QKMGray() colorWithAlphaComponent:0.7]);
    // detailStyle 是在这一行之后才定的，收尾再排一次版
    [self setNeedsLayout];
}

@end

#pragma mark - 清单

@interface QKMCodesViewController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) UISearchBar *search;
@property (nonatomic, strong) UISegmentedControl *filter;
@property (nonatomic, strong) UILabel *summary;
@property (nonatomic, strong) UILabel *empty;
@property (nonatomic, strong) UIView *banner;
@property (nonatomic, strong) UIView *toast;
@property (nonatomic, copy) NSArray<NSDictionary *> *pending;
@property (nonatomic, copy) NSArray<NSDictionary *> *done;
@property (nonatomic, assign) NSInteger filterMode;
@end

@implementation QKMCodesViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"取件码";
    self.view.backgroundColor = QKMBack();
    self.navigationController.navigationBar.tintColor = QKMAccent();
    self.filterMode = 1;      // 默认停在待取

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addManual)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"剪贴板" style:UIBarButtonItemStylePlain target:self action:@selector(fromPasteboard)];

    CGFloat W = CGRectGetWidth(self.view.bounds);
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 96)];
    header.backgroundColor = [UIColor clearColor];

    self.search = [[UISearchBar alloc] initWithFrame:CGRectMake(6, 2, W - 12, 44)];
    self.search.placeholder = @"搜索取件码 / 驿站 / 原文";
    self.search.delegate = self;
    self.search.backgroundImage = [UIImage new];
    self.search.searchBarStyle = UISearchBarStyleMinimal;
    [header addSubview:self.search];

    self.filter = [[UISegmentedControl alloc] initWithItems:@[@"全部", @"待取", @"已取"]];
    self.filter.frame = CGRectMake(14, 52, W - 28, 34);
    self.filter.selectedSegmentIndex = 1;
    self.filter.selectedSegmentTintColor = QKMAccent();
    self.filter.backgroundColor = [UIColor colorWithRed:0.91 green:0.94 blue:0.93 alpha:1.0];
    [self.filter setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor whiteColor]}
                               forState:UIControlStateSelected];
    [self.filter setTitleTextAttributes:@{NSForegroundColorAttributeName: QKMInk()}
                               forState:UIControlStateNormal];
    [self.filter addTarget:self action:@selector(filterChanged:) forControlEvents:UIControlEventValueChanged];
    [header addSubview:self.filter];

    self.table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    self.table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.backgroundColor = QKMBack();
    self.table.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.table.rowHeight = 122;
    self.table.tableHeaderView = header;
    self.table.showsVerticalScrollIndicator = NO;
    if (@available(iOS 11.0, *)) {
        self.table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    }
    [self.view addSubview:self.table];

    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 52)];
    self.summary = [[UILabel alloc] initWithFrame:CGRectMake(0, 8, W, 32)];
    self.summary.textAlignment = NSTextAlignmentCenter;
    self.summary.font = [UIFont systemFontOfSize:10.5];
    self.summary.textColor = QKMGray();
    self.summary.numberOfLines = 2;
    [footer addSubview:self.summary];
    self.table.tableFooterView = footer;

    self.empty = [[UILabel alloc] initWithFrame:CGRectMake(30, 200, W - 60, 60)];
    self.empty.text = @"还没有取件码\n收到短信 / 通知会自动出现在这里";
    self.empty.numberOfLines = 3;
    self.empty.textAlignment = NSTextAlignmentCenter;
    self.empty.font = [UIFont systemFontOfSize:13];
    self.empty.textColor = QKMGray();
    self.empty.hidden = YES;
    [self.view addSubview:self.empty];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(recordsChanged:)
        name:@"QKMRecordsChanged" object:nil];
    // 3.5.6：设置里开关液态 / 换透明度 / 换主题时，本页立刻按新状态重画，不用退出再进
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData)
        name:QKMPrefsLocalNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData)
        name:UIApplicationDidBecomeActiveNotification object:nil];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge const void *)self, QKMCodesChanged,
        (__bridge CFStringRef)QKMCodesDarwinNotification, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);

    [self applyInsets];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self applyInsets];
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self applyInsets];
}

/// TabBar 半透明会盖住列表尾部，按安全区补留白
- (void)applyInsets {
    CGFloat bottom = 0, top = 0;
    if (@available(iOS 11.0, *)) {
        bottom = self.view.safeAreaInsets.bottom;
        top = self.view.safeAreaInsets.top;
    }
    self.table.contentInset = UIEdgeInsetsMake(top, 0, bottom + 16, 0);
    self.table.scrollIndicatorInsets = UIEdgeInsetsMake(top, 0, bottom + 16, 0);
    self.empty.center = CGPointMake(CGRectGetWidth(self.view.bounds) / 2,
                                    CGRectGetHeight(self.view.bounds) * 0.42);
}

- (void)dealloc {
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge const void *)self, (__bridge CFStringRef)QKMCodesDarwinNotification, NULL);
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

static void QKMCodesChanged(CFNotificationCenterRef center, void *observer,
                            CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    [(__bridge QKMCodesViewController *)observer reloadData];
}

- (void)recordsChanged:(NSNotification *)n {
    NSArray *added = n.userInfo[@"added"];
    if (added.count) {
        NSDictionary *r = added.firstObject;
        if (![QKMStore isReminder:r]) {    // 提醒没有码，不弹「新取件码」横幅
            [self showBanner:r[QKMKeyCode] ?: @"" station:r[QKMKeyStation] ?: @"本机"];
        }
    }
    [self reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadData];
    [self dumpCardsIfRequested];
}

#pragma mark 卡片自检（真机上核对「订单详情字段到底有没有摊到卡片上」）

- (NSString *)shotDir { return @"/var/mobile/Media/Downloads/QujianKuaiMa"; }

- (void)dumpLabels:(UIView *)v depth:(NSInteger)d into:(NSMutableString *)out {
    if (d > 6) return;
    NSString *pad = [@"" stringByPaddingToLength:(NSUInteger)(d * 2)
                                      withString:@" " startingAtIndex:0];
    for (UIView *s in v.subviews) {
        NSString *txt = nil;
        if ([s isKindOfClass:[UILabel class]]) txt = [(UILabel *)s text];
        else if ([s isKindOfClass:[UIButton class]])
            txt = [(UIButton *)s titleForState:UIControlStateNormal];
        if (!txt.length && [s isKindOfClass:[UILabel class]])
            txt = [(UILabel *)s attributedText].string;
        [out appendFormat:@"%@%@ %@%@\n", pad, NSStringFromClass([s class]),
            NSStringFromCGRect(s.frame), txt.length ? [@" " stringByAppendingString:txt] : @""];
        [self dumpLabels:s depth:d + 1 into:out];
    }
}

/// 设备上 touch cards.flag 后打开「取件码」页，就会把每张卡片上真实显示的文字写出来，
/// 用来核对丰巢 / 菜鸟的订单详情字段有没有正确落到卡片上（截图在这台机器上取不到）。
- (void)dumpCardsIfRequested {
    NSString *flag = [[self shotDir] stringByAppendingPathComponent:@"cards.flag"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:flag]) return;
    [[NSFileManager defaultManager] removeItemAtPath:flag error:nil];
    __weak typeof(self) wself = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(wself) self = wself;
        if (!self) return;
        NSMutableString *out = [NSMutableString string];
        [out appendFormat:@"待取=%lu 已取=%lu 偏移=%.0f 行高=%.0f\n",
            (unsigned long)self.pending.count, (unsigned long)self.done.count,
            self.table.contentOffset.y, self.table.rowHeight];
        for (UITableViewCell *c in self.table.visibleCells) {
            NSIndexPath *ip = [self.table indexPathForCell:c];
            [out appendFormat:@"\n--- 第 %ld 张 frame=%@ ---\n", (long)ip.row,
                NSStringFromCGRect(c.frame)];
            [self dumpLabels:c.contentView depth:1 into:out];
        }
        [out writeToFile:[[self shotDir] stringByAppendingPathComponent:@"codes_tree.txt"]
               atomically:YES encoding:NSUTF8StringEncoding error:nil];
    });
}

- (void)reloadData {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[QKMStore shared] reload];
        [[QKMStore shared] prune];
        NSString *q = self.search.text ?: @"";
        NSMutableArray *p = [NSMutableArray array], *d = [NSMutableArray array];
        for (NSDictionary *r in [[QKMStore shared] records]) {
            NSString *hay = [NSString stringWithFormat:@"%@ %@ %@ %@",
                r[QKMKeyCode] ?: @"", r[QKMKeyStation] ?: @"",
                r[QKMKeyCategory] ?: @"", r[QKMKeyRaw] ?: @""];
            if (q.length && [hay rangeOfString:q options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
            if ([r[QKMKeyDone] boolValue]) [d addObject:r]; else [p addObject:r];
        }
        self.pending = p;
        self.done = d;
        [self.table reloadData];
        self.empty.hidden = (p.count + d.count) > 0;
        NSUInteger due = 0;
        NSDate *tomorrow = [[NSCalendar currentCalendar]
            startOfDayForDate:[NSDate dateWithTimeIntervalSinceNow:86400]];
        for (NSDictionary *r in p) {
            if ([[QKMParser deadlineForRecord:r] compare:tomorrow] == NSOrderedAscending) due++;
        }
        self.summary.text = [NSString stringWithFormat:
            @"未取 %lu 件 · 今日到期 %lu 件 · 已取 %lu · 仅存本机",
            (unsigned long)p.count, (unsigned long)due, (unsigned long)d.count];
    });
}

- (void)filterChanged:(UISegmentedControl *)s {
    self.filterMode = s.selectedSegmentIndex;
    [self.table reloadData];
}

#pragma mark - Table

- (NSArray<NSDictionary *> *)rows {
    if (self.filterMode == 1) return self.pending ?: @[];
    if (self.filterMode == 2) return self.done ?: @[];
    return [(self.pending ?: @[]) arrayByAddingObjectsFromArray:(self.done ?: @[])];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 1; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return (NSInteger)[self rows].count; }

- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)ip {
    NSArray *rows = [self rows];
    if (ip.row >= (NSInteger)rows.count) return kQKMRowPlain;
    return QKMRecordHasDetail(rows[ip.row]) ? kQKMRowDetail : kQKMRowPlain;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    QKMAppCodeCell *c = [t dequeueReusableCellWithIdentifier:@"code"];
    if (!c) c = [[QKMAppCodeCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"code"];
    NSArray *rows = [self rows];
    if (ip.row < (NSInteger)rows.count) [c configureWithRecord:rows[ip.row]];
    __weak typeof(self) wself = self;
    c.onCall = ^(NSString *phone) { [wself callPhone:phone]; };
    c.onCopyWaybill = ^(NSString *waybill) { [wself copyWaybill:waybill]; };
    return c;
}

/// 3.5.4：派件员电话点一下直接拨出去
- (void)callPhone:(NSString *)phone {
    NSMutableString *digits = [NSMutableString string];
    for (NSUInteger i = 0; i < phone.length; i++) {
        unichar ch = [phone characterAtIndex:i];
        if (ch >= '0' && ch <= '9') [digits appendFormat:@"%C", ch];
    }
    if (digits.length < 5) { [self toast:@"这个号码不完整，没法拨号"]; return; }
    NSURL *url = [NSURL URLWithString:[@"tel://" stringByAppendingString:digits]];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL ok) {
        if (!ok) dispatch_async(dispatch_get_main_queue(), ^{
            [self toast:[NSString stringWithFormat:@"拨号失败，号码 %@", digits]];
        });
    }];
}

- (void)copyWaybill:(NSString *)waybill {
    if (!waybill.length) return;
    [UIPasteboard generalPasteboard].string = waybill;
    [self toast:[NSString stringWithFormat:@"已复制运单 %@", waybill]];
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    NSArray *rows = [self rows];
    if (ip.row >= (NSInteger)rows.count) return;
    NSDictionary *r = rows[ip.row];

    // 提醒卡没有码：点一下直接跳去对应 App 看码，别再去复制一个空字符串
    if ([QKMStore isReminder:r]) {
        [self openAppForRecord:r];
        return;
    }
    NSString *code = [QKMStore displayCodeForRecord:r];
    if (!code.length || [code isEqualToString:@"待取件"]) { [self openAppForRecord:r]; return; }
    [UIPasteboard generalPasteboard].string = code;
    [self toast:[NSString stringWithFormat:@"已复制 %@", code]];
}

/// 按来源 / 驿站依次尝试打开候选 App，全失败提示一下
- (void)openAppForRecord:(NSDictionary *)r {
    NSArray<NSString *> *cands = [QKMConfig openCandidatesForStation:r[QKMKeyStation]
                                                              source:r[QKMKeySource]];
    if (!cands.count) { [self toast:@"没有可跳转的 App"]; return; }
    // 3.5.2：进丰巢的同时让丰巢里的探针走一趟「订单 → 待取件 → 详情」，
    // 把取件码 / 柜机 / 格口 / 运单号取回来，卡片会自动变成真码。
    for (NSString *u in cands) {
        if ([u containsString:@"hiveconsumer"] || [u containsString:@"fcbox"]) {
            [self startHiveHarvest];
            break;
        }
    }
    [self tryOpen:cands index:0 record:r];
}

- (void)postProbeAct:(NSString *)act {
    NSString *nm = [@"com.assitdev.qkm.act." stringByAppendingString:act];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)nm, NULL, NULL, true);
}

- (void)startHiveHarvest {
    // 打开丰巢后由丰巢里的探针自己找「待取件 → 订单详情」，不用这边盲点坐标
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [self postProbeAct:@"harvest"]; });
}

- (void)tryOpen:(NSArray<NSString *> *)cands index:(NSUInteger)i record:(NSDictionary *)r {
    if (i >= cands.count) {
        [self toast:[NSString stringWithFormat:@"没装 %@，可在设置里改链接",
                     r[QKMKeyStation] ?: @"对应 App"]];
        return;
    }
    NSURL *u = [NSURL URLWithString:cands[i]];
    if (!u) { [self tryOpen:cands index:i + 1 record:r]; return; }
    __weak typeof(self) wself = self;
    [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:^(BOOL ok) {
        if (!ok) [wself tryOpen:cands index:i + 1 record:r];
    }];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)t
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    NSArray *rows = [self rows];
    if (ip.row >= (NSInteger)rows.count) return nil;
    NSDictionary *r = rows[ip.row];
    NSString *rid = r[QKMKeyID] ?: @"";
    BOOL done = [r[QKMKeyDone] boolValue];

    UIContextualAction *toggle = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleNormal
        title:done ? @"恢复待取" : @"已取"
        handler:^(UIContextualAction *a, UIView *v, void (^ok)(BOOL)) {
            [[QKMStore shared] setDone:!done forID:rid];
            [self reloadData]; ok(YES);
        }];
    toggle.backgroundColor = QKMAccent();

    UIContextualAction *del = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除"
        handler:^(UIContextualAction *a, UIView *v, void (^ok)(BOOL)) {
            [[QKMStore shared] removeID:rid];
            [self reloadData]; ok(YES);
        }];
    UISwipeActionsConfiguration *cfg = [UISwipeActionsConfiguration configurationWithActions:@[del, toggle]];
    cfg.performsFirstActionWithFullSwipe = NO;
    return cfg;
}

#pragma mark - 提示（横幅 + toast）

/// 3.5.4：提示条改到底部。
/// 原来 toast 钉在 y=60，正好压住「取件码」标题和右上角 + 号（用户反馈遮挡 UI）；
/// 横幅同理。现在都浮在 TabBar 上方，任何页面状态下都不会挡住标题和分段控件。
- (CGFloat)safeBottomInset {
    CGFloat b = 0;
    if (@available(iOS 11.0, *)) b = self.view.safeAreaInsets.bottom;
    return MAX(b, 34);
}

- (void)showBanner:(NSString *)code station:(NSString *)station {
    if (![QKMConfig masterEnabled] || ![QKMConfig bannerEnabled]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.banner removeFromSuperview];
        CGFloat W = CGRectGetWidth(self.view.bounds);
        CGFloat H = CGRectGetHeight(self.view.bounds);
        CGFloat targetY = H - [self safeBottomInset] - 140;
        UIView *b = [[UIView alloc] initWithFrame:CGRectMake(12, targetY + 90, W - 24, 66)];
        b.backgroundColor = QKMAccent();
        b.layer.cornerRadius = 16;
        UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(16, 8, W - 52, 18)];
        t.text = [NSString stringWithFormat:@"新取件码 · %@ · 点一下即可复制", station ?: @"本机"];
        t.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.9];
        t.font = [UIFont systemFontOfSize:11];
        [b addSubview:t];
        UILabel *c = [[UILabel alloc] initWithFrame:CGRectMake(16, 28, W - 52, 30)];
        c.text = code;
        c.textColor = [UIColor whiteColor];
        c.font = [UIFont monospacedDigitSystemFontOfSize:21 weight:UIFontWeightBold];
        [b addSubview:c];
        [self.view addSubview:b];
        self.banner = b;
        [UIView animateWithDuration:0.3 animations:^{ b.frame = CGRectMake(12, targetY, W - 24, 66); }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.2 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.3 animations:^{
                b.frame = CGRectMake(12, targetY + 90, W - 24, 66);
            } completion:^(BOOL ok) { [b removeFromSuperview]; if (self.banner == b) self.banner = nil; }];
        });
    });
}

- (void)toast:(NSString *)text {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.toast removeFromSuperview];
        CGFloat W = CGRectGetWidth(self.view.bounds);
        CGFloat H = CGRectGetHeight(self.view.bounds);
        CGFloat y = H - [self safeBottomInset] - 62;
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(30, y, W - 60, 38)];
        l.text = text;
        l.font = [UIFont systemFontOfSize:13];
        l.textColor = [UIColor whiteColor];
        l.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.82];
        l.layer.cornerRadius = 19;
        l.clipsToBounds = YES;
        l.textAlignment = NSTextAlignmentCenter;
        l.adjustsFontSizeToFitWidth = YES;
        l.minimumScaleFactor = 0.8;
        l.layer.zPosition = 1000;
        [self.view addSubview:l];
        self.toast = l;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{ [l removeFromSuperview]; if (self.toast == l) self.toast = nil; });
    });
}

#pragma mark - 操作

- (void)addManual {
    QKMAddViewController *v = [[QKMAddViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    v.onCommit = ^(NSString *text) { [weakSelf commitText:text source:@"手动"]; };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:v];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)fromPasteboard {
    NSString *text = [UIPasteboard generalPasteboard].string ?: @"";
    if (!text.length) { [self toast:@"剪贴板是空的"]; return; }
    [self commitText:text source:@"剪贴板"];
}

- (void)commitText:(NSString *)text source:(NSString *)source {
    NSArray *codes = [QKMParser codesFromText:text];
    NSInteger n = [[QKMStore shared] ingestText:text section:@"" source:source force:YES];
    if (n > 0) {
        [self showBanner:(codes.firstObject ?: [NSString stringWithFormat:@"新增 %ld 条", (long)n])
                 station:source];
        [self toast:[NSString stringWithFormat:@"✓ 已收录 %ld 条 · %@",
            (long)n, [QKMParser stationFromText:text section:@""]]];
    } else if (codes.count == 0) {
        [self toast:@"✗ 没识别到取件码，可在设置里加自定义关键词"];
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"没识别到取件码"
            message:[NSString stringWithFormat:@"读入 %lu 个字符：\n%@\n\n可粘贴含「取件码 XXXX」「货架号 3-2-1056」「凭 XXXX 取件」的全文，或只填一个码。",
                (unsigned long)text.length, text.length > 120 ? [text substringToIndex:120] : text]
            preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
    } else {
        [self toast:@"该取件码已存在（48 小时内去重）"];
    }
    [QKMConfig postCodesChanged];
    [self reloadData];
}

- (void)searchBar:(UISearchBar *)s textDidChange:(NSString *)text { [self reloadData]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)s { [s resignFirstResponder]; }

@end
