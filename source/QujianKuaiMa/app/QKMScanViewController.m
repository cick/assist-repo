//
//  QKMScanViewController.m — 取件快码 Assit
//
//  为什么要有这个页面：
//    3.4.9 真机复核：丰巢已抓到真深链 hiveconsumer://system/controlcenter/scan，
//    能直达扫码取件页；菜鸟没有公开扫码路由且阻止 tweak 注入，仍只能拉起 App 首页。
//    所以本机扫码继续保留作为兜底：直接开摄像头，扫到就解析入库。
//
//  识别范围：二维码 / Code128 / Code39 / EAN13 / EAN8 / ITF14 / PDF417
//  识别到的内容先走 QKMParser 正则（可能是一整段柜机链接），解析不出取件码时，
//  如果内容本身就是一个 4~20 位的纯码，直接原样入库，保证「扫了不会白扫」。
//
//  ── 3.5.6 柜机链接型二维码 ──
//   丰巢柜机屏幕上的「取件二维码」是一段链接（h5.fcbox.com / hiveconsumer:// …），
//   不是一段纯文本 —— 原来直接判「不是取件码」，用户扫了等于白扫。现在：
//    ① 链接 query 里按认识的键名（pickcode / code / pc …）提取取件码，直接入库；
//    ② 键名不认识就在所有参数值里挑最长的一段纯数字；
//    ③ 实在没有 → 弹「打开链接 / 复制 / 继续扫描」，不再晾着用户。
//

#import "QKMScanViewController.h"
#import "QKMStore.h"
#import "QKMParser.h"
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <QuartzCore/QuartzCore.h>

@interface QKMScanViewController () <AVCaptureMetadataOutputObjectsDelegate>
@end

@implementation QKMScanViewController {
    AVCaptureSession          *_session;
    AVCaptureVideoPreviewLayer *_preview;
    dispatch_queue_t           _queue;
    UIView                    *_frameBox;
    CAShapeLayer              *_corners;
    UIView                    *_scanLine;
    UILabel                   *_hint;
    UIButton                  *_torch;
    UIView                    *_resultCard;
    BOOL                       _handled;
    BOOL                       _torchOn;
}

#pragma mark - 生命周期

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    _queue = dispatch_queue_create("qkm.scan", DISPATCH_QUEUE_SERIAL);
    [self buildUI];
    [self requestAndStart];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (_session && !_session.isRunning) {
        dispatch_async(_queue, ^{ [self->_session startRunning]; });
    }
    [self startScanLine];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopAll];
}

- (void)dealloc {
    [self stopAll];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // 摄像头预览层不参与 AutoLayout，旋转 / 尺寸变化时手动跟着走
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _preview.frame = self.view.layer.bounds;
    [CATransaction commit];
}

- (void)stopAll {
    if (_session && _session.isRunning) {
        dispatch_async(_queue, ^{
            [self->_session stopRunning];
        });
    }
    [_scanLine.layer removeAllAnimations];
}

#pragma mark - 界面

- (void)buildUI {
    CGFloat W = CGRectGetWidth(self.view.bounds);
    CGFloat H = CGRectGetHeight(self.view.bounds);
    CGFloat side = MIN(W - 72, 300);
    CGFloat top = H * 0.24;

    // 顶部标题
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(24, top - 74, W - 48, 26)];
    title.text = @"扫一扫 · 取件柜 / 驿站码";
    title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    title.textColor = [UIColor whiteColor];
    title.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:title];

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(24, top - 46, W - 48, 20)];
    sub.text = @"对准二维码或条形码，识别到取件码会自动入库";
    sub.font = [UIFont systemFontOfSize:12];
    sub.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.62];
    sub.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:sub];

    // 取景框
    _frameBox = [[UIView alloc] initWithFrame:CGRectMake((W - side) / 2, top, side, side)];
    _frameBox.layer.cornerRadius = 26;
    _frameBox.layer.borderWidth = 1;
    _frameBox.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.28].CGColor;
    [self.view addSubview:_frameBox];

    // 四角高亮
    _corners = [CAShapeLayer layer];
    _corners.frame = _frameBox.bounds;
    _corners.path = [self cornerPath:CGRectMake(0, 0, side, side) radius:26 len:34].CGPath;
    _corners.strokeColor = [UIColor colorWithRed:0.16 green:0.82 blue:0.62 alpha:1.0].CGColor;
    _corners.fillColor = [UIColor clearColor].CGColor;
    _corners.lineWidth = 3;
    _corners.lineCap = kCALineCapRound;
    [_frameBox.layer addSublayer:_corners];

    // 扫描线
    _scanLine = [[UIView alloc] initWithFrame:CGRectMake(16, 20, side - 32, 2)];
    _scanLine.backgroundColor = [UIColor colorWithRed:0.16 green:0.82 blue:0.62 alpha:0.9];
    _scanLine.layer.shadowColor = _scanLine.backgroundColor.CGColor;
    _scanLine.layer.shadowOpacity = 0.9;
    _scanLine.layer.shadowRadius = 6;
    _scanLine.layer.shadowOffset = CGSizeZero;
    [_frameBox addSubview:_scanLine];

    // 提示
    _hint = [[UILabel alloc] initWithFrame:CGRectMake(24, CGRectGetMaxY(_frameBox.frame) + 22, W - 48, 20)];
    _hint.text = @"识别中…";
    _hint.font = [UIFont systemFontOfSize:12];
    _hint.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.55];
    _hint.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_hint];

    // 关闭
    UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
    close.frame = CGRectMake(16, top - 92, 36, 36);
    close.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.14];
    close.layer.cornerRadius = 18;
    UIImage *x = [UIImage systemImageNamed:@"xmark"];
    [close setImage:[x imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    close.tintColor = [UIColor whiteColor];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];

    // 手电筒
    _torch = [UIButton buttonWithType:UIButtonTypeCustom];
    _torch.frame = CGRectMake((W - 52) / 2, CGRectGetMaxY(_frameBox.frame) + 58, 52, 52);
    _torch.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.14];
    _torch.layer.cornerRadius = 26;
    UIImage *b = [UIImage systemImageNamed:@"bolt.fill"];
    [_torch setImage:[b imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    _torch.tintColor = [UIColor whiteColor];
    [_torch addTarget:self action:@selector(torchTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_torch];
}

/// 只画四个角的 L 形
- (UIBezierPath *)cornerPath:(CGRect)r radius:(CGFloat)rad len:(CGFloat)len {
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat minX = CGRectGetMinX(r), minY = CGRectGetMinY(r);
    CGFloat maxX = CGRectGetMaxX(r), maxY = CGRectGetMaxY(r);

    [p moveToPoint:CGPointMake(minX, minY + rad + len)];
    [p addLineToPoint:CGPointMake(minX, minY + rad)];
    [p addArcWithCenter:CGPointMake(minX + rad, minY + rad) radius:rad
             startAngle:M_PI endAngle:M_PI * 1.5 clockwise:YES];
    [p addLineToPoint:CGPointMake(minX + rad + len, minY)];

    [p moveToPoint:CGPointMake(maxX - rad - len, minY)];
    [p addLineToPoint:CGPointMake(maxX - rad, minY)];
    [p addArcWithCenter:CGPointMake(maxX - rad, minY + rad) radius:rad
             startAngle:M_PI * 1.5 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(maxX, minY + rad + len)];

    [p moveToPoint:CGPointMake(maxX, maxY - rad - len)];
    [p addLineToPoint:CGPointMake(maxX, maxY - rad)];
    [p addArcWithCenter:CGPointMake(maxX - rad, maxY - rad) radius:rad
             startAngle:0 endAngle:M_PI * 0.5 clockwise:YES];
    [p addLineToPoint:CGPointMake(maxX - rad - len, maxY)];

    [p moveToPoint:CGPointMake(minX + rad + len, maxY)];
    [p addLineToPoint:CGPointMake(minX + rad, maxY)];
    [p addArcWithCenter:CGPointMake(minX + rad, maxY - rad) radius:rad
             startAngle:M_PI * 0.5 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(minX, maxY - rad - len)];
    return p;
}

- (void)startScanLine {
    CGRect b = _frameBox.bounds;
    [_scanLine.layer removeAllAnimations];
    _scanLine.frame = CGRectMake(16, 20, b.size.width - 32, 2);
    [UIView animateWithDuration:2.0 delay:0 options:UIViewAnimationOptionRepeat | UIViewAnimationOptionCurveLinear
                     animations:^{
        self->_scanLine.frame = CGRectMake(16, b.size.height - 22, b.size.width - 32, 2);
    } completion:nil];
}

#pragma mark - 摄像头

- (void)requestAndStart {
    AVAuthorizationStatus st = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
    if (st == AVAuthorizationStatusDenied || st == AVAuthorizationStatusRestricted) {
        [self showFailure:@"相机权限未开启" detail:@"到「设置 → 取件快码 → 相机」里打开即可，本机扫码不会上传任何画面。"];
        return;
    }
    if (st == AVAuthorizationStatusNotDetermined) {
        __weak typeof(self) wself = self;
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (granted) [wself startSession];
                else [wself showFailure:@"相机权限被拒绝" detail:@"到「设置 → 取件快码 → 相机」里打开即可。"];
            });
        }];
        return;
    }
    [self startSession];
}

- (void)startSession {
    if (_session) { dispatch_async(_queue, ^{ [self->_session startRunning]; }); return; }
    AVCaptureDevice *dev = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    if (!dev) { [self showFailure:@"找不到摄像头" detail:@"这台设备没有可用的后置摄像头。"]; return; }

    NSError *err = nil;
    AVCaptureDeviceInput *in = [AVCaptureDeviceInput deviceInputWithDevice:dev error:&err];
    if (!in || err) { [self showFailure:@"摄像头打开失败" detail:err.localizedDescription ?: @"未知错误"]; return; }

    _session = [[AVCaptureSession alloc] init];
    [_session beginConfiguration];
    if ([_session canAddInput:in]) [_session addInput:in];

    AVCaptureMetadataOutput *out = [[AVCaptureMetadataOutput alloc] init];
    if ([_session canAddOutput:out]) {
        [_session addOutput:out];
        [out setMetadataObjectsDelegate:self queue:dispatch_get_main_queue()];
        NSMutableArray *types = [NSMutableArray array];
        NSArray *want = @[AVMetadataObjectTypeQRCode, AVMetadataObjectTypeCode128Code,
                          AVMetadataObjectTypeCode39Code, AVMetadataObjectTypeEAN13Code,
                          AVMetadataObjectTypeEAN8Code, AVMetadataObjectTypeITF14Code,
                          AVMetadataObjectTypePDF417Code];
        for (NSString *t in want) if ([out.availableMetadataObjectTypes containsObject:t]) [types addObject:t];
        if (types.count) out.metadataObjectTypes = types;
    }
    [_session setSessionPreset:AVCaptureSessionPresetHigh];
    [_session commitConfiguration];

    _preview = [AVCaptureVideoPreviewLayer layerWithSession:_session];
    _preview.videoGravity = AVLayerVideoGravityResizeAspectFill;
    _preview.frame = self.view.layer.bounds;
    [self.view.layer insertSublayer:_preview atIndex:0];

    dispatch_async(_queue, ^{ [self->_session startRunning]; });
    _hint.text = @"识别中…";
}

- (void)torchTapped {
    AVCaptureDevice *dev = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    if (![dev hasTorch]) return;
    [dev lockForConfiguration:nil];
    _torchOn = !_torchOn;
    dev.torchMode = _torchOn ? AVCaptureTorchModeOn : AVCaptureTorchModeOff;
    [dev unlockForConfiguration];
    _torch.backgroundColor = _torchOn
        ? [UIColor colorWithRed:0.16 green:0.82 blue:0.62 alpha:0.9]
        : [[UIColor whiteColor] colorWithAlphaComponent:0.14];
}

#pragma mark - 识别

- (void)captureOutput:(AVCaptureOutput *)output
didOutputMetadataObjects:(NSArray<AVMetadataObject *> *)metadataObjects
       fromConnection:(AVCaptureConnection *)connection {
    if (_handled) return;
    for (AVMetadataObject *obj in metadataObjects) {
        if (![obj isKindOfClass:[AVMetadataMachineReadableCodeObject class]]) continue;
        NSString *payload = ((AVMetadataMachineReadableCodeObject *)obj).stringValue;
        if (!payload.length) continue;
        _handled = YES;
        [self handlePayload:payload];
        return;
    }
}

- (void)handlePayload:(NSString *)payload {
    AudioServicesPlaySystemSound(1519);   // 轻度震动反馈
    dispatch_async(_queue, ^{ [self->_session stopRunning]; });

    NSString *raw = [payload stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    // 3.5.6：柜机 / 驿站屏幕上的取件二维码基本是一段链接，先按链接处理
    if (raw.length > 8 && [raw rangeOfString:@"://"].location != NSNotFound) {
        [self handleLinkPayload:raw];
        return;
    }

    NSInteger added = [[QKMStore shared] ingestText:payload section:@"" source:@"扫码" force:YES];
    NSArray *codes = [QKMParser codesFromText:payload];

    // 兜底：柜机二维码有时就是一段纯码，正则抓不到就直接原样收下
    if (added == 0 && codes.count == 0) {
        BOOL plain = (raw.length >= 4 && raw.length <= 20);
        if (plain) {
            NSCharacterSet *ok = [NSCharacterSet alphanumericCharacterSet];
            for (NSUInteger i = 0; i < raw.length && plain; i++) {
                if (![ok characterIsMember:[raw characterAtIndex:i]]) plain = NO;
            }
        }
        if (plain && [[QKMStore shared] addManualCode:raw station:@"" raw:payload source:@"扫码"]) added = 1;
    }

    NSString *code = codes.count ? [codes componentsJoinedByString:@" / "] : payload;
    [self showSuccess:added code:code raw:payload];
}

#pragma mark - 链接型二维码（柜机 / 驿站屏幕）

/// 像不像一个取件码：3~20 位、字母数字连字符、至少有一个数字
- (BOOL)looksLikeScanCode:(NSString *)v {
    if (![v isKindOfClass:[NSString class]]) return NO;
    NSString *s = [v stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (s.length < 3 || s.length > 20) return NO;
    NSUInteger digits = 0;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar ch = [s characterAtIndex:i];
        if (ch >= '0' && ch <= '9') { digits++; continue; }
        if (!((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') || ch == '-')) return NO;
    }
    return digits > 0;   // 纯字母串（可能是 token / 订单号）不当码
}

/// 从链接 query 里提取取件码：① 认识的键名优先；② 最长的纯数字参数值
- (NSString *)codeFromLink:(NSURL *)u {
    if (!u) return nil;
    NSString *query = u.query;
    if (!query.length) return nil;
    NSMutableDictionary *kv = [NSMutableDictionary dictionary];
    for (NSString *pair in [query componentsSeparatedByString:@"&"]) {
        NSRange eq = [pair rangeOfString:@"="];
        if (eq.location == NSNotFound || eq.location == 0) continue;
        NSString *k = [[pair substringToIndex:eq.location]
            stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding] ?: @"";
        NSString *v = [[pair substringFromIndex:eq.location + 1]
            stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding] ?: @"";
        if (k.length) kv[k.lowercaseString] = v;
    }
    for (NSString *k in @[@"pickcode", @"pickupcode", @"pcode", @"code",
                          @"pc", @"qrcode", @"c", @"num"]) {
        NSString *v = kv[k];
        if ([self looksLikeScanCode:v]) return v;
    }
    NSString *best = nil;
    for (NSString *v in kv.allValues) {
        if (![self looksLikeScanCode:v]) continue;
        BOOL digitsOnly = YES;
        for (NSUInteger i = 0; i < v.length; i++) {
            unichar ch = [v characterAtIndex:i];
            if (ch < '0' || ch > '9') { digitsOnly = NO; break; }
        }
        if (digitsOnly && v.length >= 3 && v.length <= 16 && v.length > best.length) best = v;
    }
    return best;
}

/// 链接域名 → 驿站 / 柜机归类
- (NSString *)stationForHost:(NSString *)host {
    NSString *h = (host ?: @"").lowercaseString;
    if ([h containsString:@"fcbox"] || [h containsString:@"hive"]) return @"丰巢快递柜";
    if ([h containsString:@"cainiao"]) return @"菜鸟驿站";
    if ([h containsString:@"meituan"]) return @"美团外卖";
    if ([h containsString:@"ele"])     return @"饿了么";
    return @"扫码取件";
}

- (void)handleLinkPayload:(NSString *)raw {
    NSURL *u = [NSURL URLWithString:raw];
    NSString *code = [self codeFromLink:u];
    if (code.length) {
        // 从柜机二维码里提取到了取件码：直接入库（重复码 addManualCode 会拦下）
        BOOL added = [[QKMStore shared] addManualCode:code
                                              station:[self stationForHost:u.host]
                                                  raw:raw
                                               source:@"扫码"];
        [self showResultCard:YES
                       title:(added ? @"已入库" : @"清单里已有这条码")
                      detail:(added ? @"从柜机二维码提取的取件码，可在「取件码」列表里查看"
                                    : @"同一个码 48 小时内不会重复入库")
                        code:code
                         raw:raw
                finishAdded:(added ? 1 : 0)
                 autoFinish:1.5];
        return;
    }
    // 没有可直接入库的码：链接交给用户，不再报「不是取件码」
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"扫到一段链接"
        message:@"这个二维码里没有可直接入库的取件码，多半是柜机 / 驿站的取件页面链接。\n可以直接打开，或复制后到对应 App 里粘贴使用。"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"打开链接" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *x) {
            [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
            [self finishWithAdded:0 code:raw raw:raw];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"复制链接" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *x) {
            [UIPasteboard generalPasteboard].string = raw;
            [self finishWithAdded:0 code:raw raw:raw];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"继续扫描" style:UIAlertActionStyleCancel
        handler:^(__unused UIAlertAction *x) { [self resumeScanning]; }]];
    [self presentViewController:a animated:YES completion:nil];
    _hint.text = @"扫到一段链接";
}

/// 用户选择不处理这条链接：把取景框恢复回来继续扫
- (void)resumeScanning {
    [_resultCard removeFromSuperview];
    _resultCard = nil;
    _handled = NO;
    _hint.text = @"识别中…";
    [self startScanLine];
    if (_session && !_session.isRunning) {
        dispatch_async(_queue, ^{ [self->_session startRunning]; });
    }
}

#pragma mark - 结果

- (void)showSuccess:(NSInteger)added code:(NSString *)code raw:(NSString *)raw {
    [self showResultCard:(added > 0)
                   title:(added > 0
                          ? [NSString stringWithFormat:@"已入库 %ld 条", (long)added]
                          : @"不是取件码")
                  detail:(added > 0 ? @"可在「取件码」列表里查看"
                                    : @"换个角度再扫一次，或手动复制短信添加")
                    code:code
                     raw:raw
            finishAdded:(added > 0 ? added : 0)
             autoFinish:(added > 0 ? 1.2 : 1.6)];
}

- (void)showResultCard:(BOOL)ok
                 title:(NSString *)title
                detail:(NSString *)detail
                  code:(NSString *)code
                   raw:(NSString *)raw
           finishAdded:(NSInteger)finishAdded
            autoFinish:(NSTimeInterval)delay {
    _hint.text = ok ? @"已入库" : @"没有识别到新的取件码";

    CGFloat W = CGRectGetWidth(self.view.bounds);
    _resultCard = [[UIView alloc] initWithFrame:CGRectMake(28, 0, W - 56, 132)];
    _resultCard.backgroundColor = [UIColor whiteColor];
    _resultCard.layer.cornerRadius = 22;
    _resultCard.center = CGPointMake(W / 2, CGRectGetHeight(self.view.bounds) * 0.52);
    [self.view addSubview:_resultCard];

    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(20, 20, 34, 34)];
    dot.layer.cornerRadius = 17;
    dot.backgroundColor = ok ? [UIColor colorWithRed:0.16 green:0.82 blue:0.62 alpha:1.0]
                             : [UIColor colorWithRed:0.95 green:0.60 blue:0.16 alpha:1.0];
    [_resultCard addSubview:dot];

    UILabel *mark = [[UILabel alloc] initWithFrame:dot.bounds];
    mark.text = ok ? @"✓" : @"!";
    mark.textColor = [UIColor whiteColor];
    mark.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    mark.textAlignment = NSTextAlignmentCenter;
    [dot addSubview:mark];

    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(66, 20, CGRectGetWidth(_resultCard.bounds) - 86, 22)];
    t.text = title;
    t.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    t.textColor = [UIColor colorWithRed:0.10 green:0.16 blue:0.15 alpha:1.0];
    [_resultCard addSubview:t];

    UILabel *c = [[UILabel alloc] initWithFrame:CGRectMake(20, 62, CGRectGetWidth(_resultCard.bounds) - 40, 26)];
    c.text = code.length > 40 ? [code substringToIndex:40] : code;
    c.font = [UIFont monospacedSystemFontOfSize:17 weight:UIFontWeightBold];
    c.textColor = [UIColor colorWithRed:0.10 green:0.16 blue:0.15 alpha:1.0];
    c.adjustsFontSizeToFitWidth = YES;
    c.minimumScaleFactor = 0.6;
    [_resultCard addSubview:c];

    UILabel *d = [[UILabel alloc] initWithFrame:CGRectMake(20, 92, CGRectGetWidth(_resultCard.bounds) - 40, 18)];
    d.text = detail;
    d.font = [UIFont systemFontOfSize:11.5];
    d.textColor = [UIColor colorWithRed:0.42 green:0.48 blue:0.47 alpha:1.0];
    [_resultCard addSubview:d];

    _resultCard.transform = CGAffineTransformMakeScale(0.9, 0.9);
    _resultCard.alpha = 0;
    [UIView animateWithDuration:0.22 animations:^{
        self->_resultCard.transform = CGAffineTransformIdentity;
        self->_resultCard.alpha = 1;
    }];

    __weak typeof(self) wself = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [wself finishWithAdded:finishAdded code:code ?: @"" raw:raw ?: @""];
    });
}

- (void)showFailure:(NSString *)title detail:(NSString *)detail {
    _hint.text = title;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
        message:detail preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault
                                        handler:^(UIAlertAction *x) { [self closeTapped]; }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)closeTapped {
    [self finishWithAdded:0 code:@"" raw:@""];
}

- (void)finishWithAdded:(NSInteger)added code:(NSString *)code raw:(NSString *)raw {
    [self stopAll];
    if (self.onFinish) self.onFinish(added, code ?: @"", raw ?: @"");
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
