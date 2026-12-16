//
//  CACDialerBG.m
//  拨号键盘页背景（图片 / 视频）
//
//  ── 设计约束 ──
//   1) 只在 MobilePhone 生效，只挂 MPKeypadViewController（拨号键盘页）。
//   2) 背景插在 `view` 的最底层（index 0），再把 VC.view 的底色设透明 ——
//      数字键盘本身是透明/半透明键帽，于是背景能从键帽之间透出来；
//      不改任何子视图的层级，避免把键盘/号码显示顶掉。
//   3) 视频用 AVQueuePlayer + AVPlayerLooper 循环，**强制静音**（拨号页不该出声）。
//   4) 页面消失时暂停，回来再播；偏好改动即时生效，不用重启电话 App。
//

#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CACDialerBG.h"
#import "CACPrefs.h"

static NSString *const kDBGPrefsNotify = @"com.dev.callassiststatusbar/prefs";
static const char kDBGViewKey = 0;
static const char kDBGOrigColorKey = 0;
static const char kDBGBackdropKey  = 0;
static const NSInteger kDBGBGTag   = 0xCA7E;

#pragma mark - 素材

NSString *CACDialerBGDir(void) {
    return @"/var/jb/usr/share/callassist/DialerBG";
}

static NSArray<NSString *> *DBGExtensions(void) {
    return @[ @"mp4", @"mov", @"m4v", @"jpg", @"jpeg", @"png", @"heic", @"webp" ];
}

NSString *CACDialerBGCurrentPath(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = CACDialerBGDir();
    for (NSString *e in DBGExtensions()) {
        NSString *p = [dir stringByAppendingPathComponent:[@"bg" stringByAppendingPathExtension:e]];
        if ([fm fileExistsAtPath:p]) return p;
    }
    // 兜底：目录里任意一个素材（用户自己拷进去的）
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:dir error:NULL];
    for (NSString *f in files) {
        if ([DBGExtensions() containsObject:f.pathExtension.lowercaseString]) {
            return [dir stringByAppendingPathComponent:f];
        }
    }
    return nil;
}

static BOOL DBGIsVideo(NSString *path) {
    NSString *e = path.pathExtension.lowercaseString;
    return ([e isEqualToString:@"mp4"] || [e isEqualToString:@"mov"] || [e isEqualToString:@"m4v"]);
}

#pragma mark - 亮度（决定前景黑/白）

static CGFloat gDBGLastLum = -1.0;
CGFloat CACDialerBGLastLuminance(void) { return gDBGLastLum; }

/// 取 8x8 缩略图算平均相对亮度（Rec.709）。图片解码一次，成本可忽略。
static CGFloat DBGLuminanceOfImage(UIImage *img) {
    if (!img) return -1.0;
    const size_t W = 8, H = 8;
    unsigned char buf[W * H * 4] = {0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(buf, W, H, 8, W * 4, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return -1.0;
    CGContextDrawImage(ctx, CGRectMake(0, 0, W, H), img.CGImage);
    CGContextRelease(ctx);
    double sum = 0;
    for (size_t i = 0; i < W * H; i++) {
        sum += (0.2126 * buf[i * 4] + 0.7152 * buf[i * 4 + 1] + 0.0722 * buf[i * 4 + 2]) / 255.0;
    }
    return (CGFloat)(sum / (double)(W * H));
}

/// 视频取首帧估亮度；取不到就返回 -1（调用方按「暗」处理，白字更保险）。
static CGFloat DBGLuminanceOfVideo(NSString *path) {
    if (!path.length) return -1.0;
    @try {
        AVAsset *asset = [AVAsset assetWithURL:[NSURL fileURLWithPath:path]];
        AVAssetImageGenerator *gen = [[AVAssetImageGenerator alloc] initWithAsset:asset];
        gen.appliesPreferredTrackTransform = YES;
        gen.requestedTimeToleranceBefore = CMTimeMake(1, 10);
        gen.requestedTimeToleranceAfter  = CMTimeMake(1, 10);
        NSError *err = nil;
        CGImageRef cg = [gen copyCGImageAtTime:CMTimeMake(2, 10) actualTime:NULL error:&err];
        if (!cg) {
            cg = [gen copyCGImageAtTime:kCMTimeZero actualTime:NULL error:&err];
        }
        if (!cg) return -1.0;
        UIImage *img = [UIImage imageWithCGImage:cg];
        CGImageRelease(cg);
        return DBGLuminanceOfImage(img);
    } @catch (NSException *e) { return -1.0; }
}

#pragma mark - 日志

static void DBGLog(NSString *fmt, ...) {
    @try {
        va_list ap;
        va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [dbg] %@\n", [NSDate date], msg];
        NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-dialerbg.log"];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
        if (!fh) {
            [line writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:NULL];
            return;
        }
        [fh seekToEndOfFile];
        [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    } @catch (NSException *e) {}
}

#pragma mark - 背景视图

@interface CACDialerBGView : UIView
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIView *videoHost;
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) id looper;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, copy) NSString *path;
@property (nonatomic, assign) BOOL wantsPlay;          // 页面在屏、用户希望播放
@property (nonatomic, strong) NSTimer *watchdog;       // 每 1s 自检一次，停了就续播
@property (nonatomic, assign) NSInteger mode;
@property (nonatomic, assign) CGFloat dim;
@property (nonatomic, assign) CGFloat bgAlpha;
@property (nonatomic, assign) CGFloat lum;      // 背景平均亮度，-1 未知
@end

@implementation CACDialerBGView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor clearColor];
    self.userInteractionEnabled = NO;
    self.clipsToBounds = YES;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    _videoHost = [[UIView alloc] initWithFrame:CGRectZero];
    _videoHost.userInteractionEnabled = NO;
    _videoHost.backgroundColor = [UIColor clearColor];
    _videoHost.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_videoHost];

    _imageView = [[UIImageView alloc] initWithFrame:CGRectZero];
    _imageView.contentMode = UIViewContentModeScaleAspectFill;
    _imageView.clipsToBounds = YES;
    _imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_imageView];

    _dimView = [[UIView alloc] initWithFrame:CGRectZero];
    _dimView.backgroundColor = [UIColor blackColor];
    _dimView.userInteractionEnabled = NO;
    _dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_dimView];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _videoHost.frame = self.bounds;
    _imageView.frame = self.bounds;
    _dimView.frame = self.bounds;
    if (_playerLayer) _playerLayer.frame = _videoHost.bounds;
    _dimView.alpha = _dim;
}

- (void)teardown {
    if (_player) DBGLog(@"背景 teardown（会停掉播放器）");
    _wantsPlay = NO;
    [self stopWatchdog];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_player) [_player pause];
    [_playerLayer removeFromSuperlayer];
    _playerLayer = nil;
    _player = nil;
    _looper = nil;
    _imageView.image = nil;
    _imageView.hidden = YES;
    _videoHost.hidden = YES;
    _path = nil;
}

- (void)configureWithPath:(NSString *)path mode:(NSInteger)mode dim:(CGFloat)dim alpha:(CGFloat)alpha {
    if (!path.length) { [self teardown]; return; }
    BOOL samePath = [path isEqualToString:_path ?: @""];

    _mode = mode;
    _dim = MAX(0.0, MIN(1.0, dim));
    _bgAlpha = MAX(0.0, MIN(1.0, alpha));
    self.alpha = _bgAlpha;

    if (samePath && (_player || _imageView.image)) {
        // 只是滑杆变了：不重建播放器
        _imageView.contentMode = (mode == 1) ? UIViewContentModeScaleAspectFit
                                             : UIViewContentModeScaleAspectFill;
        _playerLayer.videoGravity = (mode == 1) ? AVLayerVideoGravityResizeAspect
                                                : AVLayerVideoGravityResizeAspectFill;
        [self setNeedsLayout];
        // 同一素材重进页面：原生 layout 可能刚好把播放器停了，这里顺手续上
        if (_player && _wantsPlay && _player.rate <= 0.01) [_player play];
        return;
    }

    [self teardown];
    _path = path;

    if (DBGIsVideo(path)) {
        _videoHost.hidden = NO;
        _imageView.hidden = YES;
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:path]];
        // ★ 0.9.288：队列必须是**空的**再交给 AVPlayerLooper。
        //   以前用 queuePlayerWithItems:@[item] 先把这一条塞进队列，looper 再插自己的副本，
        //   实测在拨号页会「播一遍就停」——用户在拨号/删号后就看到画面定住。
        AVQueuePlayer *q = [[AVQueuePlayer alloc] init];
        q.muted = YES;                       // 拨号页绝不出声
        q.actionAtItemEnd = AVPlayerActionAtItemEndNone;
        _looper = [AVPlayerLooper playerLooperWithPlayer:q templateItem:item];
        _player = q;
        _playerLayer = [AVPlayerLayer playerLayerWithPlayer:q];
        _playerLayer.frame = _videoHost.bounds;
        _playerLayer.videoGravity = (mode == 1) ? AVLayerVideoGravityResizeAspect
                                                : AVLayerVideoGravityResizeAspectFill;
        [_videoHost.layer addSublayer:_playerLayer];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(playerItemEnded:)
                                                     name:AVPlayerItemDidPlayToEndTimeNotification
                                                   object:item];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(audioInterrupted:)
                                                     name:AVAudioSessionInterruptionNotification
                                                   object:nil];
        _wantsPlay = YES;
        [q play];
        [self startWatchdog];
        _lum = DBGLuminanceOfVideo(path);
        gDBGLastLum = _lum;
        // 每份素材只打一次首播状态，用于确认「到底有没有在滚」
        __weak typeof(self) ws = self;
        for (NSNumber *t in @[ @0.6, @2.5 ]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                         (int64_t)([t doubleValue] * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                __strong typeof(ws) self = ws;
                if (!self || !self->_player) return;
                DBGLog(@"视频状态 t=%.1fs rate=%.2f status=%ld 错误=%@",
                       [t doubleValue], self->_player.rate, (long)self->_player.status,
                       self->_player.error.localizedDescription ?: @"无");
            });
        }
    } else {
        _videoHost.hidden = YES;
        _imageView.hidden = NO;
        _imageView.contentMode = (mode == 1) ? UIViewContentModeScaleAspectFit
                                             : UIViewContentModeScaleAspectFill;
        UIImage *img = [UIImage imageWithContentsOfFile:path];
        _imageView.image = img;
        _lum = DBGLuminanceOfImage(img);
    }
    gDBGLastLum = _lum;
    [self setNeedsLayout];
    DBGLog(@"应用背景 %@ mode=%ld dim=%.2f alpha=%.2f 视频=%d",
           path.lastPathComponent, (long)mode, _dim, _bgAlpha, (int)DBGIsVideo(path));
}

/// 页面在屏 → 允许播放。注意：AVPlayer 会被来电、音频会话、后台切换等各种原因暂停，
/// 只在这里 play 一次不够，所以同时把自检定时器拉起来。
- (void)resume {
    _wantsPlay = YES;
    if (_player) [_player play];
    [self startWatchdog];
    DBGLog(@"背景恢复播放 rate=%.2f", _player.rate);
}

- (void)pause {
    if (_player) DBGLog(@"背景暂停：pause 被调用 rate=%.2f", _player.rate);
    _wantsPlay = NO;
    [self stopWatchdog];
    if (_player) [_player pause];
}

#pragma mark 播放保活

- (void)startWatchdog {
    if (_watchdog || !_player) return;
    __weak typeof(self) ws = self;
    _watchdog = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                repeats:YES
                                                  block:^(NSTimer *t) {
        __strong typeof(ws) self = ws;
        if (!self) { [t invalidate]; return; }
        [self watchdogTick];
    }];
}

- (void)stopWatchdog {
    [_watchdog invalidate];
    _watchdog = nil;
}

/// 真机上视频「定住」的两种情况都靠这里兜：
///   ① 音频会话被电话/微信占用 → player.rate 变 0；
///   ② AVPlayerLooper 的副本播完一轮没接上。
/// 只要页面还在屏上、状态正常，就重新 play。
- (void)watchdogTick {
    if (!_player) return;
    // ★ 0.9.291：不再看 _wantsPlay —— 真机上系统/原生会在进入拨号页 2~3 秒后
    //   把播放器 pause 掉（日志实测 rate 从 1.00 变 0）。只要背景还挂在屏上、
    //   App 在前台，就应该继续播，否则用户看到的就是「画面定住」。
    if (self.window == nil) return;                 // 页面已经不在屏上，别空转
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) return;
    if (_player.error) return;
    if (_player.status != AVPlayerStatusReadyToPlay) return;
    if (_player.rate > 0.01) return;
    // 片尾：先回到 0 再播，避免停在最后一帧
    if (_player.currentItem) {
        double dur = CMTimeGetSeconds(_player.currentItem.duration);
        double cur = CMTimeGetSeconds(_player.currentTime);
        if (dur > 0.1 && cur >= dur - 0.15) {
            [_player seekToTime:kCMTimeZero toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
        }
    }
    [_player play];
    static NSInteger sResumeLog = 0;
    if (sResumeLog < 12) {
        sResumeLog++;
        DBGLog(@"视频已暂停 → 自动续播（第 %ld 次）", (long)sResumeLog);
    }
}

- (void)playerItemEnded:(NSNotification *)note {
    (void)note;
    if (!_wantsPlay || !_player) return;
    [_player seekToTime:kCMTimeZero];
    [_player play];
    static NSInteger sEndLog = 0;
    if (sEndLog < 6) { sEndLog++; DBGLog(@"视频播到片尾 → 从头循环"); }
}

- (void)audioInterrupted:(NSNotification *)note {
    NSNumber *type = note.userInfo[AVAudioSessionInterruptionTypeKey];
    if ([type integerValue] != AVAudioSessionInterruptionTypeEnded) return;
    if (!_wantsPlay) return;
    [_player play];
    DBGLog(@"音频打断结束 → 恢复视频");
}

@end

#pragma mark - 挂载

/// 拨号页里有一层（或几层）几乎铺满屏幕、且底色不透明的容器，会把 index 0 的背景
/// 完整盖住 —— 这就是「日志说应用了背景，页面却完全没变」的原因。
/// 这里把这些「大面积不透明底色」收集起来临时清成透明，退出时按原色还原。
/// 只处理覆盖 >55% 面积、且在 3 层以内的视图，尽量不碰键帽这类小元素。
static void DBGCollectBackdrops(UIView *root, CGFloat rootArea, NSInteger depth,
                                NSMutableArray *out) {
    if (depth > 3 || rootArea <= 1.0) return;
    for (UIView *v in root.subviews) {
        if (v.tag == kDBGBGTag) continue;
        if (v.hidden || v.alpha < 0.05) continue;
        CGRect r = [v convertRect:v.bounds toView:root];
        CGFloat area = MAX(0.0, CGRectGetWidth(r)) * MAX(0.0, CGRectGetHeight(r));
        UIColor *c = v.backgroundColor;
        BOOL opaque = (c && CGColorGetAlpha(c.CGColor) > 0.02);
        if (opaque && area / rootArea > 0.55) {
            [out addObject:@{ @"v" : v, @"c" : c }];
        }
        DBGCollectBackdrops(v, rootArea, depth + 1, out);
    }
}

static void DBGClearBackdrops(UIViewController *vc) {
    CGFloat w = CGRectGetWidth(vc.view.bounds);
    CGFloat h = CGRectGetHeight(vc.view.bounds);
    if (w < 10.0 || h < 10.0) {                      // 视图还没布局，下一轮再说
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try { DBGClearBackdrops(vc); } @catch (NSException *e) {}
        });
        return;
    }
    NSMutableArray *hits = [NSMutableArray array];
    DBGCollectBackdrops(vc.view, w * h, 0, hits);
    if (hits.count == 0) return;
    for (NSDictionary *d in hits) [(UIView *)d[@"v"] setBackgroundColor:[UIColor clearColor]];
    objc_setAssociatedObject(vc, &kDBGBackdropKey, hits, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    DBGLog(@"清理不透明底层 %lu 个（否则背景被完全遮住）", (unsigned long)hits.count);
}

static void DBGRestoreBackdrops(UIViewController *vc) {
    NSArray *saved = objc_getAssociatedObject(vc, &kDBGBackdropKey);
    for (NSDictionary *d in saved) {
        UIView *v = d[@"v"];
        UIColor *c = d[@"c"];
        if (v && c) v.backgroundColor = c;
    }
    objc_setAssociatedObject(vc, &kDBGBackdropKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void DBGDumpTree(UIView *v, NSInteger depth, NSInteger *budget) {
    if (!v || depth > 4 || *budget <= 0) return;
    (*budget)--;
    UIColor *c = v.backgroundColor;
    CGFloat a = c ? CGColorGetAlpha(c.CGColor) : -1.0;
    DBGLog(@"%@%@ %@ bg_a=%.2f hidden=%d alpha=%.2f",
           depth == 0 ? @"" : [@"" stringByPaddingToLength:depth * 2 withString:@" " startingAtIndex:0],
           NSStringFromClass([v class]), NSStringFromCGRect(v.frame),
           a, (int)v.hidden, v.alpha);
    for (UIView *sub in v.subviews) DBGDumpTree(sub, depth + 1, budget);
}

#pragma mark - 前景可读性（仅在启用背景时生效）

static const char kDBGReadKey = 0;

static NSMutableDictionary *DBGReadStore(UIViewController *vc, BOOL create) {
    NSMutableDictionary *d = objc_getAssociatedObject(vc, &kDBGReadKey);
    if (!d && create) {
        d = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(vc, &kDBGReadKey, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return d;
}

/// 原生拨号页大量用 attributedText 写死颜色，只改 textColor 是不生效的
/// （号码 "456" 一直是黑的，就是这个原因）。这里连 attributed 一起重建。
static BOOL DBGAttrHasColor(NSAttributedString *at, UIColor *c) {
    if (!at.length || !c) return NO;
    UIColor *cur = [at attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
    return ([cur isKindOfClass:[UIColor class]] && [cur isEqual:c]);
}

static void DBGForceLabelColor(UILabel *l, UIColor *fg) {
    NSAttributedString *at = l.attributedText;
    if (at.length && !DBGAttrHasColor(at, fg)) {
        NSMutableAttributedString *m = [at mutableCopy];
        [m addAttribute:NSForegroundColorAttributeName value:fg
                  range:NSMakeRange(0, m.length)];
        l.attributedText = m;
    }
    if (!(l.textColor && [l.textColor isEqual:fg])) l.textColor = fg;
}

/// ★ 0.9.287：号码其实是 UITextField（PHLCDViewTextField），而且原生在每次输入后
///   都会用自己那份 attributedText 把颜色刷回去 —— 所以这个函数必须能被反复调用。
static void DBGForceTextFieldColor(UITextField *tf, UIColor *fg) {
    if (!tf) return;
    @try {
        if (tf.attributedText.length) {
            if (!DBGAttrHasColor(tf.attributedText, fg)) {
                NSMutableAttributedString *m = [tf.attributedText mutableCopy];
                [m addAttribute:NSForegroundColorAttributeName value:fg
                          range:NSMakeRange(0, m.length)];
                tf.attributedText = m;
            }
        }
    } @catch (NSException *e) {}
    if (!(tf.textColor && [tf.textColor isEqual:fg])) tf.textColor = fg;
}

static void DBGBackupOnce(NSMutableDictionary *store, UIView *v, NSString *type) {
    NSString *k = [NSString stringWithFormat:@"%p", v];
    if (store[k]) return;
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"v"] = v;
    d[@"t"] = type;
    if ([type isEqualToString:@"L"]) {
        UILabel *l = (UILabel *)v;
        d[@"c"]  = l.textColor ?: [UIColor blackColor];
        d[@"at"] = l.attributedText ?: (id)[NSNull null];
        d[@"so"] = @(l.layer.shadowOpacity);
        d[@"sr"] = @(l.layer.shadowRadius);
        d[@"sc"] = (__bridge id)(l.layer.shadowColor ?: [UIColor clearColor].CGColor);
    } else if ([type isEqualToString:@"T"]) {
        UITextView *t = (UITextView *)v;
        NSAttributedString *at = nil;
        @try { at = [t.textStorage copy]; } @catch (NSException *e) {}
        d[@"c"]  = t.textColor ?: [UIColor blackColor];
        d[@"at"] = at ?: (id)[NSNull null];
    } else if ([type isEqualToString:@"F"]) {
        UITextField *t = (UITextField *)v;
        d[@"c"]  = t.textColor ?: [UIColor blackColor];
        d[@"at"] = t.attributedText ?: (id)[NSNull null];
        // ★ v0.9.301：号码字号拖动的基准。原生 attributedText 里可能带自己的 LCD 字体，
        //   必须记两份（tf.font / attributed 里的 font），恢复时才能一字不差。
        d[@"font"] = t.font ?: (id)[NSNull null];
        if (t.attributedText.length) {
            UIFont *af = [t.attributedText attribute:NSFontAttributeName
                                            atIndex:0 effectiveRange:NULL];
            if ([af isKindOfClass:[UIFont class]]) d[@"atFont"] = af;
        }
        d[@"so"] = @(t.layer.shadowOpacity);
        d[@"sr"] = @(t.layer.shadowRadius);
        d[@"sc"] = (__bridge id)(t.layer.shadowColor ?: [UIColor clearColor].CGColor);
    } else if ([type isEqualToString:@"B"]) {
        UIVisualEffectView *b = (UIVisualEffectView *)v;
        d[@"e"] = b.effect ?: (id)[NSNull null];
    } else if ([type isEqualToString:@"C"]) {
        id f = nil;
        @try { f = [v.layer valueForKey:@"compositingFilter"]; } @catch (NSException *e) {}
        d[@"f"] = f ?: (id)[NSNull null];
    } else if ([type isEqualToString:@"BT"]) {
        UIButton *b = (UIButton *)v;
        d[@"tc"] = [b titleColorForState:UIControlStateNormal] ?: [UIColor blackColor];
    } else if ([type isEqualToString:@"X"]) {
        d[@"tr"] = [NSValue valueWithCGAffineTransform:v.transform];
    }
    store[k] = d;
}

static void DBGRestoreGlyphs(UIView *root);

static void DBGRestoreReadability(UIViewController *vc) {
    if (vc.isViewLoaded) DBGRestoreGlyphs(vc.view);
    NSMutableDictionary *store = DBGReadStore(vc, NO);
    for (NSDictionary *d in store.allValues) {
        UIView *v = d[@"v"];
        NSString *t = d[@"t"];
        if (!v) continue;
        if ([t isEqualToString:@"L"] && [v isKindOfClass:[UILabel class]]) {
            UILabel *l = (UILabel *)v;
            id at = d[@"at"];
            UIColor *c = d[@"c"];
            if ([at isKindOfClass:[NSAttributedString class]]) l.attributedText = at;
            else if ([c isKindOfClass:[UIColor class]]) l.textColor = c;
            l.layer.shadowOpacity = [d[@"so"] floatValue];
            l.layer.shadowRadius  = [d[@"sr"] floatValue];
            id sc = d[@"sc"];
            if (sc) l.layer.shadowColor = (__bridge CGColorRef)sc;
        } else if ([t isEqualToString:@"T"] && [v isKindOfClass:[UITextView class]]) {
            UITextView *tv = (UITextView *)v;
            id at = d[@"at"];
            UIColor *c = d[@"c"];
            @try {
                if ([at isKindOfClass:[NSAttributedString class]]) [tv.textStorage setAttributedString:at];
            } @catch (NSException *e) {}
            if ([c isKindOfClass:[UIColor class]]) tv.textColor = c;
        } else if ([t isEqualToString:@"F"] && [v isKindOfClass:[UITextField class]]) {
            UITextField *tf = (UITextField *)v;
            id at = d[@"at"];
            UIColor *c = d[@"c"];
            @try {
                if ([at isKindOfClass:[NSAttributedString class]]) tf.attributedText = at;
            } @catch (NSException *e) {}
            if ([c isKindOfClass:[UIColor class]]) tf.textColor = c;
            id of = d[@"font"];
            if ([of isKindOfClass:[UIFont class]]) tf.font = of;
            tf.layer.shadowOpacity = [d[@"so"] floatValue];
            tf.layer.shadowRadius  = [d[@"sr"] floatValue];
            id sc = d[@"sc"];
            if (sc) tf.layer.shadowColor = (__bridge CGColorRef)sc;
        } else if ([t isEqualToString:@"B"] && [v isKindOfClass:[UIVisualEffectView class]]) {
            id e = d[@"e"];
            if ([e isKindOfClass:[UIVisualEffect class]]) ((UIVisualEffectView *)v).effect = e;
        } else if ([t isEqualToString:@"C"]) {
            id f = d[@"f"];
            @try {
                [v.layer setValue:([f isKindOfClass:[NSString class]] ? f : nil)
                           forKey:@"compositingFilter"];
            } @catch (NSException *e) {}
        } else if ([t isEqualToString:@"BT"] && [v isKindOfClass:[UIButton class]]) {
            UIColor *c = d[@"tc"];
            if ([c isKindOfClass:[UIColor class]]) {
                [(UIButton *)v setTitleColor:c forState:UIControlStateNormal];
            }
        } else if ([t isEqualToString:@"X"]) {
            NSValue *nv = d[@"tr"];
            if ([nv isKindOfClass:[NSValue class]]) v.transform = nv.CGAffineTransformValue;
        }
    }
    objc_setAssociatedObject(vc, &kDBGReadKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark 联系人建议条 / 数字键盘的识别

/// 真机树：每颗键是 PHHandsetDialerNumberPadButton(115x100)，里面只有一颗 85x85 的
/// 圆盘视图，**没有 UILabel** —— 数字/字母是绘制出来的，这也是「改文字颜色改不动」的原因。
static BOOL DBGIsNumberPadKey(UIView *v) {
    if (!v) return NO;
    NSString *cn = NSStringFromClass([v class]);
    return ([cn containsString:@"DialerNumberPadButton"] ||
            ([cn containsString:@"NumberPad"] && [cn containsString:@"Button"]));
}

static const char kDBGGlyphKey = 0;     // 每颗键：字形层原图 / 原透明度

/// 把字形图片染色。实测 TPNumberPadButton 的数字+字母是 225x225 RGBA 图
///（alphaInfo=1），先用目标色铺满，再用 DestinationIn 拿原图当遮罩 ——
/// 抗锯齿边缘、字体、字距全部保持原生，只是换了颜色。
static UIImage *DBGTintedGlyph(UIImage *src, UIColor *color) {
    if (!src || !color || src.size.width < 1.0) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    fmt.scale = 1.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:src.size format:fmt];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [color setFill];
        [ctx fillRect:CGRectMake(0, 0, src.size.width, src.size.height)];
        [src drawInRect:CGRectMake(0, 0, src.size.width, src.size.height)
             blendMode:kCGBlendModeDestinationIn alpha:1.0];
    }];
}

static NSMutableDictionary *DBGGlyphStore(UIView *key) {
    NSMutableDictionary *m = objc_getAssociatedObject(key, &kDBGGlyphKey);
    if (!m) {
        m = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(key, &kDBGGlyphKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return m;
}

/// ★ v0.9.301：键帽数字/字母画在 225×225 的图层 contents 上（不是 UILabel），
///   要改「文字大小」只能缩放那个字形图层。缩放基准存在键上，关背景时还原。
static void DBGScaleGlyphLayer(UIView *key, CALayer *layer) {
    if (!key || !layer) return;
    NSMutableDictionary *store = DBGGlyphStore(key);
    NSString *k = [NSString stringWithFormat:@"%p", layer];
    NSMutableDictionary *d = store[k];
    if (!d) return;                       // DBGTintGlyphLayer 会先建好 store
    if (!d[@"tr"]) d[@"tr"] = [NSValue valueWithCGAffineTransform:layer.affineTransform];

    CGFloat sc = [CACPrefs floatForKey:@"dialerBGKeyTextScale" def:1.0];
    if (!(sc > 0)) sc = 1.0;
    sc = MAX(0.55, MIN(1.90, sc));
    NSNumber *last = d[@"sc2"];
    if (last && fabs([last doubleValue] - sc) < 0.001) return;

    CGAffineTransform base = ((NSValue *)d[@"tr"]).CGAffineTransformValue;
    layer.affineTransform = CGAffineTransformScale(base, sc, sc);
    d[@"sc2"] = @(sc);
}

/// 把一层字形染成 color；原图与目标色缓存在键上，重复调用不会重复渲染。
static void DBGTintGlyphLayer(UIView *key, CALayer *layer, UIColor *color) {
    if (!key || !layer || !color) return;
    NSMutableDictionary *store = DBGGlyphStore(key);
    NSString *k = [NSString stringWithFormat:@"%p", layer];
    NSMutableDictionary *d = store[k];
    if (!d) {
        d = [NSMutableDictionary dictionary];
        d[@"layer"] = layer;
        id c = layer.contents;
        if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) {
            d[@"img"] = [UIImage imageWithCGImage:(__bridge CGImageRef)c];
        }
        d[@"opacity"] = @(layer.opacity);
        d[@"so"] = @(layer.shadowOpacity);
        d[@"sr"] = @(layer.shadowRadius);
        store[k] = d;
    }
    UIImage *orig = d[@"img"];
    if (!orig) return;
    UIImage *tinted = d[@"tint"];
    UIColor *lastColor = d[@"color"];
    if (tinted && [lastColor isEqual:color] &&
        layer.contents && (__bridge CGImageRef)layer.contents == tinted.CGImage) {
        return;                                    // 已经是这个颜色，跳过
    }
    if (!tinted || ![lastColor isEqual:color]) {
        tinted = DBGTintedGlyph(orig, color);
        if (!tinted) return;
        d[@"tint"] = tinted;
        d[@"color"] = color;
    }
    layer.contents = (__bridge id)tinted.CGImage;
    // 调试：存在 /var/jb/usr/share/callassist/.glyphdump 时，把原图/染色图各存一张，
    // 方便核对「染色后是不是仍是字形（而不是色块）」。正常使用时不会写文件。
    if ([[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb/usr/share/callassist/.glyphdump"]) {
        static BOOL sDumped = NO;
        if (!sDumped) {
            sDumped = YES;
            NSString *dir = NSTemporaryDirectory();
            [UIImagePNGRepresentation(orig)  writeToFile:[dir stringByAppendingPathComponent:@"glyph-orig.png"] atomically:YES];
            [UIImagePNGRepresentation(tinted) writeToFile:[dir stringByAppendingPathComponent:@"glyph-tint.png"] atomically:YES];
            DBGLog(@"GLYPHDUMP 已写出 %@", dir);
        }
    }
    // ★ 0.9.287：彩色字形在亮背景上会发飘，补一层很淡的黑阴影（和号码区一致）
    layer.shadowColor = [UIColor colorWithWhite:0.0 alpha:0.55].CGColor;
    layer.shadowOpacity = 0.55;
    layer.shadowRadius = 1.8;
    layer.shadowOffset = CGSizeMake(0, 0.6);
    static NSInteger sTintLog = 0;
    if (sTintLog < 24) {
        sTintLog++;
        DBGLog(@"字形染色 %@ size=%@ layer=%@", color,
               NSStringFromCGSize(tinted.size), NSStringFromClass([layer class]));
    }
}

/// 关背景时把字形图与原透明度写回去（原生图是白/深灰，必须完整还原）
static void DBGRestoreGlyphs(UIView *root) {
    if (!root) return;
    if (DBGIsNumberPadKey(root)) {
        NSMutableDictionary *store = objc_getAssociatedObject(root, &kDBGGlyphKey);
        for (NSDictionary *d in store.allValues) {
            CALayer *l = d[@"layer"];
            if (!l) continue;
            @try {
                id c = d[@"img"];
                if ([c isKindOfClass:[UIImage class]]) l.contents = (__bridge id)[(UIImage *)c CGImage];
                l.opacity = [d[@"opacity"] floatValue];
                l.shadowOpacity = [d[@"so"] floatValue];
                l.shadowRadius  = [d[@"sr"] floatValue];
                NSValue *nv = d[@"tr"];
                if ([nv isKindOfClass:[NSValue class]]) l.affineTransform = nv.CGAffineTransformValue;
            } @catch (NSException *e) {}
        }
        if (store) objc_setAssociatedObject(root, &kDBGGlyphKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    for (UIView *s in root.subviews) DBGRestoreGlyphs(s);
}

static BOOL DBGIsDeleteButton(UIView *v) {
    if (!v) return NO;
    NSString *cn = NSStringFromClass([v class]);
    return [cn containsString:@"DialerDeleteButton"];
}

static UIView *DBGFindFirstByPrefix(UIView *root, NSString *prefix, NSInteger depth) {
    if (!root || depth > 9) return nil;
    if ([NSStringFromClass([root class]) hasPrefix:prefix]) return root;
    for (UIView *s in root.subviews) {
        UIView *r = DBGFindFirstByPrefix(s, prefix, depth + 1);
        if (r) return r;
    }
    return nil;
}

#pragma mark 诊断（一次性 dump，便于以后核对真实视图树）

static void DBGLayerDump(CALayer *l, NSInteger depth, NSInteger *budget) {
    if (!l || !budget || *budget <= 0 || depth > 4) return;
    (*budget)--;
    NSString *pad = [@"" stringByPaddingToLength:(NSUInteger)(depth * 2)
                                      withString:@" " startingAtIndex:0];
    NSString *extra = @"";
    if ([l isKindOfClass:[CATextLayer class]]) {
        id s = ((CATextLayer *)l).string;
        if ([s isKindOfClass:[NSString class]]) extra = [NSString stringWithFormat:@" text=<%@>", s];
    }
    id contents = l.contents;
    NSString *ck = @"-";
    if (contents) ck = (CFGetTypeID((__bridge CFTypeRef)contents) == CGImageGetTypeID())
                        ? @"img" : NSStringFromClass([contents class]);
    UIColor *bc = l.backgroundColor ? [UIColor colorWithCGColor:l.backgroundColor] : nil;
    DBGLog(@"LAYER%@ %@ name=<%@> contents=%@ frame=%@ bg_a=%.2f%@",
           pad, NSStringFromClass([l class]), l.name ?: @"", ck,
           NSStringFromCGRect(l.frame),
           bc ? CGColorGetAlpha(bc.CGColor) : -1.0, extra);
    for (CALayer *s in l.sublayers) DBGLayerDump(s, depth + 1, budget);
}

static void DBGDumpSubtree(UIView *v, NSInteger depth, NSInteger *budget, NSString *tag) {
    if (!v || !budget || *budget <= 0 || depth > 5) return;
    (*budget)--;
    NSString *pad = [@"" stringByPaddingToLength:(NSUInteger)(depth * 2)
                                      withString:@" " startingAtIndex:0];
    NSString *extra = @"";
    if ([v isKindOfClass:[UILabel class]]) {
        UILabel *l = (UILabel *)v;
        extra = [NSString stringWithFormat:@" text=<%@> tc=%@",
                 l.text ?: @"", l.textColor];
    } else if ([v isKindOfClass:[UITextField class]]) {
        UITextField *t = (UITextField *)v;
        extra = [NSString stringWithFormat:@" tf=<%@> tc=%@ at=%lu",
                 t.text ?: @"", t.textColor, (unsigned long)t.attributedText.length];
    }
    DBGLog(@"DUMP%@ %@ %@ frame=%@%@", tag, pad, NSStringFromClass([v class]),
           NSStringFromCGRect(v.frame), extra);
    for (UIView *s in v.subviews) DBGDumpSubtree(s, depth + 1, budget, tag);
}

/// 探针：把键的类链 / ivar / 图层结构打出来（一次性），用于确认数字到底怎么画的
static void DBGProbeKeyOnce(UIView *key) {
    static BOOL done = NO;
    if (done || !key) return;
    done = YES;
    Class cls = [key class];
    for (NSInteger i = 0; i < 4 && cls; i++) {
        DBGLog(@"PROBE class[%ld]=%@ super=%@", (long)i, NSStringFromClass(cls),
               NSStringFromClass(class_getSuperclass(cls)));
        unsigned int n = 0;
        Ivar *iv = class_copyIvarList(cls, &n);
        for (unsigned int j = 0; j < n; j++) {
            const char *nm = ivar_getName(iv[j]);
            const char *tp = ivar_getTypeEncoding(iv[j]);
            DBGLog(@"  PROBE ivar %s %s", nm ? nm : "?", tp ? tp : "?");
        }
        if (iv) free(iv);
        cls = class_getSuperclass(cls);
    }
    if ([key isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)key;
        UIImage *img = [b backgroundImageForState:UIControlStateNormal];
        DBGLog(@"PROBE bgimg=%@ rendering=%ld", img ? NSStringFromCGSize(img.size) : @"(nil)",
               (long)(img ? img.renderingMode : -1));
    }
    for (NSString *k in @[ @"character", @"secondaryCharacter", @"digit" ]) {
        if ([key respondsToSelector:NSSelectorFromString(k)]) {
            @try { DBGLog(@"PROBE %@=<%@>", k, [key valueForKey:k]); }
            @catch (NSException *e) { DBGLog(@"PROBE %@ 读取失败", k); }
        }
    }
    // 字形层是 CGImage（数字+字母烧在图片里），这里把图片规格打出来：
    // 有 alpha 才能用「颜色填满 + DestinationIn」把它染成任意颜色。
    for (CALayer *l in key.layer.sublayers) {
        id c = l.contents;
        if (!c || CFGetTypeID((__bridge CFTypeRef)c) != CGImageGetTypeID()) continue;
        CGImageRef cg = (__bridge CGImageRef)c;
        DBGLog(@"PROBE glyph %zux%zu alphaInfo=%d bpc=%zu bpp=%zu opaque=%d",
               CGImageGetWidth(cg), CGImageGetHeight(cg),
               (int)CGImageGetAlphaInfo(cg),
               CGImageGetBitsPerComponent(cg), CGImageGetBitsPerPixel(cg),
               (int)CGImageIsMask(cg) * -1);
    }

    NSInteger budget = 45;
    DBGLog(@"PROBE layers of key ======");
    DBGLayerDump(key.layer, 0, &budget);
    UIView *disc = key.subviews.firstObject;
    if (disc) {
        budget = 25;
        DBGLog(@"PROBE layers of disc ======");
        DBGLayerDump(disc.layer, 0, &budget);
    }
}

static UITextField *DBGNumberField(UIViewController *vc);

static void DBGDumpKeypadOnce(UIViewController *vc) {
    static BOOL done = NO;
    if (done || !vc || !vc.isViewLoaded) return;
    done = YES;
    NSInteger budget = 60;
    UIView *lcd = DBGFindFirstByPrefix(vc.view, @"PHHandsetDialerLCDView", 0);
    DBGLog(@"DUMP-LCD ======");
    if (lcd) DBGDumpSubtree(lcd, 0, &budget, @"L");
    budget = 30;
    UIView *key = DBGFindFirstByPrefix(vc.view, @"PHHandsetDialerNumberPadButton", 0);
    DBGLog(@"DUMP-KEY ======");
    if (key) {
        DBGDumpSubtree(key, 0, &budget, @"K");
        DBGProbeKeyOnce(key);
    }
}

#pragma mark 键帽上色 / 号码白字

/// 给一颗键上色。★ 0.9.287 真机探针结论：键里**没有 UILabel**，数字是绘制在
/// 图层 contents 上的，所以这里走「自绘标签覆盖」：把原生数字盖掉不现实，
/// 改为在键上叠一层同位置的文字（隐藏原生文字由 DBGKeyOverlay 负责）。
static void DBGColorizeKey(UIView *key, UIColor *color, NSMutableDictionary *store) {
    (void)store;
    id normal = nil, highlighted = nil;
    @try {
        normal      = [key valueForKey:@"_glyphLayer"];
        highlighted = [key valueForKey:@"_highlightedGlyphLayer"];
    } @catch (NSException *e) { return; }
    if ([normal isKindOfClass:[CALayer class]]) {
        DBGTintGlyphLayer(key, normal, color);
        DBGScaleGlyphLayer(key, normal);
    }
    if ([highlighted isKindOfClass:[CALayer class]]) {
        DBGTintGlyphLayer(key, highlighted, color);
        DBGScaleGlyphLayer(key, highlighted);
    }
}

/// 遍历所有数字键
static void DBGColorizeKeypad(UIView *root, UIColor *color,
                              NSMutableDictionary *store, int *count) {
    if (!root) return;
    if (DBGIsNumberPadKey(root)) {
        DBGColorizeKey(root, color, store);
        (*count)++;
        return;
    }
    for (UIView *s in root.subviews) DBGColorizeKeypad(s, color, store, count);
}

/// 删除键（✕）原生只有 11.7pt，用户嫌小 —— 放大到约 18.7pt。
/// 只动「装 ✕ 的小方块」的 transform，不改 frame，原生排版不会打架。
static void DBGEnlargeDeleteButton(UIView *btn, NSMutableDictionary *store) {
    UIView *glyph = nil;
    CGFloat best = 0.0;
    for (UIView *sub in btn.subviews) {
        CGFloat w = CGRectGetWidth(sub.bounds), h = CGRectGetHeight(sub.bounds);
        if (w < 5.0 || w > 34.0 || h < 5.0 || h > 34.0) continue;
        if (w * h > best) { best = w * h; glyph = sub; }
    }
    if (!glyph) return;
    DBGBackupOnce(store, glyph, @"X");
    glyph.transform = CGAffineTransformMakeScale(1.6, 1.6);
}

static void DBGStyleDeleteButtons(UIView *root, NSMutableDictionary *store, int *count) {
    if (!root) return;
    if (DBGIsDeleteButton(root)) {
        DBGEnlargeDeleteButton(root, store);
        (*count)++;
        return;
    }
    for (UIView *s in root.subviews) DBGStyleDeleteButtons(s, store, count);
}

/// 号码所在的文本框：PHHandsetDialerLCDView._numberTextField
static UITextField *DBGNumberField(UIViewController *vc) {
    if (!vc || !vc.isViewLoaded) return nil;
    UIView *lcd = DBGFindFirstByPrefix(vc.view, @"PHHandsetDialerLCDView", 0);
    if (!lcd) return nil;
    id tf = nil;
    @try { tf = [lcd valueForKey:@"_numberTextField"]; } @catch (NSException *e) {}
    return [tf isKindOfClass:[UITextField class]] ? (UITextField *)tf : nil;
}

/// ★ v0.9.301：顶部号码字号。原生每次输入都会重刷 attributedText，所以这里
///   按「原始字体 × 缩放」重新算绝对字号（不是累乘），重复调用不会越拖越大。
static void DBGForceNumberFont(UITextField *tf, NSMutableDictionary *store) {
    if (!tf) return;
    DBGBackupOnce(store, tf, @"F");
    NSString *sk = [NSString stringWithFormat:@"%p", tf];
    NSMutableDictionary *d = store[sk];
    UIFont *baseFont = d[@"atFont"];
    UIFont *plainFont = d[@"font"];
    if (![baseFont isKindOfClass:[UIFont class]]) baseFont = plainFont;
    if (![baseFont isKindOfClass:[UIFont class]]) return;

    CGFloat sc = [CACPrefs floatForKey:@"dialerBGNumScale" def:1.0];
    if (!(sc > 0)) sc = 1.0;
    sc = MAX(0.60, MIN(2.20, sc));
    UIFont *want = (fabs(sc - 1.0) < 0.001) ? baseFont
                 : [baseFont fontWithSize:baseFont.pointSize * sc];
    if (!want) return;

    if (![tf.font isEqual:want]) tf.font = want;
    // ★ 每帧都会进来（原生输入后重刷颜色），字号已经对上就别再动 attributedText，
    //   否则光标会跳、还会把主线程拖慢。
    if (tf.attributedText.length) {
        UIFont *cur = [tf.attributedText attribute:NSFontAttributeName
                                          atIndex:0 effectiveRange:NULL];
        if (![cur isEqual:want]) {
            NSMutableAttributedString *m = [tf.attributedText mutableCopy];
            __block BOOL found = NO;
            [m enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, m.length)
                          options:0 usingBlock:^(id value, NSRange range, BOOL *stop) {
                if ([value isKindOfClass:[UIFont class]]) {
                    found = YES;
                    [m addAttribute:NSFontAttributeName value:want range:range];
                }
            }];
            if (!found) [m addAttribute:NSFontAttributeName value:want range:NSMakeRange(0, m.length)];
            tf.attributedText = m;
        }
    }
}

static void DBGForceNumberField(UIViewController *vc, UIColor *fg) {
    UITextField *tf = DBGNumberField(vc);
    if (!tf) return;
    DBGForceTextFieldColor(tf, fg);
    @try { DBGForceNumberFont(tf, DBGReadStore(vc, YES)); } @catch (NSException *e) {}
    if (tf.layer.shadowOpacity < 0.5) {
        tf.layer.shadowColor = [UIColor colorWithWhite:0.0 alpha:0.6].CGColor;
        tf.layer.shadowOpacity = 0.6;
        tf.layer.shadowRadius = 2.2;
        tf.layer.shadowOffset = CGSizeMake(0, 0.6);
    }
}

/// ★ 0.9.287：只在「号码显示区（PHHandsetDialerLCDView）」里改白字。
///   v0.9.286 是整页递归改白 —— 那样会把下方的联系人建议条（头像 + 姓名 + 号码
///   + "8 个"）和它的毛玻璃一起改掉，用户明确要求那里保持原生配色。收窄后
///   建议条、通讯录条、底部工具栏完全不受影响。
static void DBGTintLCD(UIView *v, UIColor *fg, UIColor *shadow,
                       NSMutableDictionary *store, NSInteger depth) {
    if (!v || depth > 6) return;
    for (UIView *sub in v.subviews) {
        if ([sub isKindOfClass:[UITextField class]]) continue;      // 号码单独处理
        if ([sub isKindOfClass:[UIVisualEffectView class]]) continue; // 毛玻璃不动
        if ([sub isKindOfClass:[UILabel class]]) {
            UILabel *l = (UILabel *)sub;
            if (l.text.length || l.attributedText.length) {
                DBGBackupOnce(store, sub, @"L");
                DBGForceLabelColor(l, fg);
                l.layer.shadowColor = shadow.CGColor;
                l.layer.shadowOpacity = 0.9;
                l.layer.shadowRadius = 2.0;
                l.layer.shadowOffset = CGSizeMake(0, 0.5);
            }
        } else if ([sub isKindOfClass:[UIButton class]]) {
            UIButton *b = (UIButton *)sub;
            DBGBackupOnce(store, b, @"BT");
            [b setTitleColor:fg forState:UIControlStateNormal];
            DBGForceLabelColor(b.titleLabel, fg);
            b.tintColor = fg;
        }
        DBGTintLCD(sub, fg, shadow, store, depth + 1);
    }
}

/// 背景一换，可读性跟着变。★ 0.9.287 定稿的分工（严格按用户标注）：
///   · 顶部号码 → 白色（原生黑字，压在壁纸上完全看不见）
///   · 号码区的「添加号码 / 主号 / 联系人名」→ 白色 + 柔和黑阴影
///   · T9 九宫格数字 / 字母 → 用户可选颜色（默认冰川蓝）
///   · 删除键 ✕ → 放大 1.6 倍
///   · 联系人建议条 / 其它区域 → **一律不动**
///   · 关闭「启用拨号背景」→ 按备份整体还原
static void DBGApplyReadability(UIViewController *vc, CGFloat lum) {
    if (!vc || !vc.isViewLoaded) return;
    if (lum < 0.0) lum = 0.12;
    UIColor *fg = [UIColor colorWithWhite:1.00 alpha:0.99];
    UIColor *sh = [UIColor colorWithWhite:0.00 alpha:0.72];
    // 默认「冰川蓝」：暖色照片上对比度最高，又明显区别于原生白
    UIColor *keyColor = [CACPrefs colorForKey:@"dialerBGKeyColor"
                                          def:[UIColor colorWithRed:0.498 green:0.890
                                                              blue:1.000 alpha:1.0]];

    NSMutableDictionary *store = DBGReadStore(vc, YES);
    UIView *root = vc.view;

    // ① 号码区白字
    UIView *lcd = DBGFindFirstByPrefix(root, @"PHHandsetDialerLCDView", 0);
    if (lcd) DBGTintLCD(lcd, fg, sh, store, 0);
    UITextField *tf = DBGNumberField(vc);
    if (tf) {
        DBGBackupOnce(store, tf, @"F");
        DBGForceTextFieldColor(tf, fg);
        DBGForceNumberFont(tf, store);
    }

    // ② 键帽彩色 + 删除键放大
    int keyCount = 0, delCount = 0;
    DBGColorizeKeypad(root, keyColor, store, &keyCount);
    DBGStyleDeleteButtons(root, store, &delCount);

    gDBGLastLum = lum;
    DBGLog(@"可读性：亮度=%.2f 键帽=%d 删除键=%d 号码=%@ 键色=%@ 键字=%.2f 号码字=%.2f",
           lum, keyCount, delCount, tf ? @"有" : @"无",
           [CACPrefs stringForKey:@"dialerBGKeyColor" def:@"(默认)"],
           [CACPrefs floatForKey:@"dialerBGKeyTextScale" def:1.0],
           [CACPrefs floatForKey:@"dialerBGNumScale" def:1.0]);
}

static void DBGDetach(UIViewController *vc) {
    CACDialerBGView *bg = objc_getAssociatedObject(vc, &kDBGViewKey);
    if (!bg) return;
    [bg teardown];
    [bg removeFromSuperview];
    objc_setAssociatedObject(vc, &kDBGViewKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIColor *orig = objc_getAssociatedObject(vc, &kDBGOrigColorKey);
    if (orig) vc.view.backgroundColor = orig;
    DBGRestoreBackdrops(vc);
    DBGRestoreReadability(vc);
    DBGLog(@"已移除拨号背景");
}

static void DBGAttach(UIViewController *vc) {
    if (!vc || !vc.isViewLoaded) return;

    BOOL on = [CACPrefs boolForKey:@"dialerBGEnable" def:NO];
    NSString *path = CACDialerBGCurrentPath();
    if (!on || !path.length) {
        DBGDetach(vc);
        return;
    }

    if (!objc_getAssociatedObject(vc, &kDBGOrigColorKey)) {
        objc_setAssociatedObject(vc, &kDBGOrigColorKey, vc.view.backgroundColor ?: [UIColor clearColor],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // 让 VC 自己的白底透明，背景才能从键帽之间透出来
    vc.view.backgroundColor = [UIColor clearColor];

    CACDialerBGView *bg = objc_getAssociatedObject(vc, &kDBGViewKey);
    if (!bg || bg.superview != vc.view) {
        bg = [[CACDialerBGView alloc] initWithFrame:vc.view.bounds];
        bg.tag = kDBGBGTag;
        objc_setAssociatedObject(vc, &kDBGViewKey, bg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [vc.view insertSubview:bg atIndex:0];
        DBGLog(@"挂载拨号背景到 %@ view=%@", NSStringFromClass([vc class]),
               NSStringFromCGRect(vc.view.bounds));
        DBGClearBackdrops(vc);
        static BOOL sDumped = NO;
        if (!sDumped) {
            sDumped = YES;
            NSInteger budget = 60;
            DBGDumpTree(vc.view, 0, &budget);
        }
    } else if (!objc_getAssociatedObject(vc, &kDBGBackdropKey)) {
        // 原生重建了子视图（切页回来常常会）：重新清一次
        DBGClearBackdrops(vc);
    }
    bg.frame = vc.view.bounds;
    NSInteger mode = (NSInteger)[CACPrefs intForKey:@"dialerBGMode" def:0];
    CGFloat dim = [CACPrefs floatForKey:@"dialerBGDim" def:0.15];
    CGFloat alpha = [CACPrefs floatForKey:@"dialerBGAlpha" def:1.0];
    [bg configureWithPath:path mode:mode dim:dim alpha:alpha];
    [vc.view sendSubviewToBack:bg];
    DBGApplyReadability(vc, bg.lum);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @try { DBGDumpKeypadOnce(vc); } @catch (NSException *e) {}
    });
}

static UIViewController *DBGFindIn(UIViewController *vc, Class kp, NSInteger depth);

/// 当前正在显示的拨号页（找不到就返回 nil）
static UIViewController *DBGVisibleKeypad(void) {
    Class kp = NSClassFromString(@"MPKeypadViewController");
    if (!kp) return nil;
    @try {
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                    UIViewController *hit = DBGFindIn(w.rootViewController, kp, 0);
                    if (hit) return hit;
                }
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            UIViewController *hit = DBGFindIn(w.rootViewController, kp, 0);
            if (hit) return hit;
        }
#pragma clang diagnostic pop
    } @catch (NSException *e) {}
    return nil;
}

static UIViewController *DBGFindIn(UIViewController *vc, Class kp, NSInteger depth) {
    if (!vc || depth > 8) return nil;
    if ([vc isKindOfClass:kp]) return vc;
    for (UIViewController *c in vc.childViewControllers) {
        UIViewController *r = DBGFindIn(c, kp, depth + 1);
        if (r) return r;
    }
    return nil;
}

#pragma mark - Hook

static void (*gDBGOrigVDL)(id, SEL) = NULL;
static void (*gDBGOrigVDA)(id, SEL, BOOL) = NULL;
static void (*gDBGOrigVDD)(id, SEL, BOOL) = NULL;
static void (*gDBGOrigVDLD)(id, SEL) = NULL;

static void DBGViewDidLoad(id self, SEL _cmd) {
    if (gDBGOrigVDL) gDBGOrigVDL(self, _cmd);
    @try { DBGAttach((UIViewController *)self); } @catch (NSException *e) {}
}

static void DBGViewDidAppear(id self, SEL _cmd, BOOL animated) {
    if (gDBGOrigVDA) gDBGOrigVDA(self, _cmd, animated);
    @try {
        DBGAttach((UIViewController *)self);
        CACDialerBGView *bg = objc_getAssociatedObject(self, &kDBGViewKey);
        [bg resume];
    } @catch (NSException *e) {}
}

static void DBGViewDidDisappear(id self, SEL _cmd, BOOL animated) {
    if (gDBGOrigVDD) gDBGOrigVDD(self, _cmd, animated);
    @try {
        CACDialerBGView *bg = objc_getAssociatedObject(self, &kDBGViewKey);
        DBGLog(@"拨号页 viewDidDisappear → 暂停背景");
        [bg pause];
    } @catch (NSException *e) {}
}

static void DBGViewDidLayout(id self, SEL _cmd) {
    if (gDBGOrigVDLD) gDBGOrigVDLD(self, _cmd);
    @try {
        UIViewController *vc = (UIViewController *)self;
        CACDialerBGView *bg = objc_getAssociatedObject(self, &kDBGViewKey);
        if (bg && bg.superview == vc.view) {
            bg.frame = vc.view.bounds;
            // ★ 0.9.287：号码在每次输入后都会被原生重刷颜色 —— 每帧补一次，
            //   只碰一个 textField（颜色已经对了会直接 return），成本可忽略。
            @try { DBGForceNumberField(vc, [UIColor colorWithWhite:1.0 alpha:0.99]); }
            @catch (NSException *e) {}
            // 字形层同样可能被原生重刷，这里按「颜色没变就跳过」的方式补一次
            @try {
                UIColor *kc = [CACPrefs colorForKey:@"dialerBGKeyColor"
                                                 def:[UIColor colorWithRed:0.498 green:0.890
                                                                     blue:1.000 alpha:1.0]];
                int n = 0;
                DBGColorizeKeypad(vc.view, kc, nil, &n);
            } @catch (NSException *e) {}
            // 原生每次排版都可能把 textColor / 毛玻璃样式刷回去，这里节流重涂
            static NSTimeInterval sLast = 0;
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            if (now - sLast > 0.5) {
                sLast = now;
                DBGApplyReadability(vc, bg.lum);
            }
        }
    } @catch (NSException *e) {}
}

#pragma mark - 刷新

static void DBGRefresh(void) {
    @try {
        UIViewController *vc = DBGVisibleKeypad();
        if (vc) DBGAttach(vc);
    } @catch (NSException *e) { DBGLog(@"刷新异常 %@", e.reason); }
}

static void DBGPrefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name,
                            const void *object, CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{ DBGRefresh(); });
}

void CACDialerBGInstall(void) {
    static BOOL installed = NO;
    if (installed) return;

    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"";
    if (![bid isEqualToString:@"com.apple.mobilephone"] &&
        ![pname isEqualToString:@"MobilePhone"]) return;

    Class kp = NSClassFromString(@"MPKeypadViewController");
    if (!kp) { DBGLog(@"MPKeypadViewController 不存在，跳过"); return; }
    installed = YES;

    Method m;
    m = class_getInstanceMethod(kp, @selector(viewDidLoad));
    if (m) { gDBGOrigVDL = (void *)method_getImplementation(m);
             method_setImplementation(m, (IMP)DBGViewDidLoad); }
    m = class_getInstanceMethod(kp, @selector(viewDidAppear:));
    if (m) { gDBGOrigVDA = (void *)method_getImplementation(m);
             method_setImplementation(m, (IMP)DBGViewDidAppear); }
    m = class_getInstanceMethod(kp, @selector(viewDidDisappear:));
    if (m) { gDBGOrigVDD = (void *)method_getImplementation(m);
             method_setImplementation(m, (IMP)DBGViewDidDisappear); }
    m = class_getInstanceMethod(kp, @selector(viewDidLayoutSubviews));
    if (m) { gDBGOrigVDLD = (void *)method_getImplementation(m);
             method_setImplementation(m, (IMP)DBGViewDidLayout); }

    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                    &DBGPrefsChanged, (__bridge CFStringRef)kDBGPrefsNotify,
                                    NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ DBGRefresh(); });

    // ── 调试用：设备上存在 marker 时自动切到拨号页并巡检播放状态 ──
    //    正常使用时 marker 不存在，完全不会触发。
    if ([[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb/usr/share/callassist/.openkeypad"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UITabBarController *tb = nil;
            @try {
                for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                    if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                    for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                        UIViewController *r = w.rootViewController;
                        if ([r isKindOfClass:[UITabBarController class]]) { tb = (UITabBarController *)r; break; }
                        for (UIViewController *c in r.childViewControllers) {
                            if ([c isKindOfClass:[UITabBarController class]]) { tb = (UITabBarController *)c; break; }
                        }
                        if (tb) break;
                    }
                    if (tb) break;
                }
            } @catch (NSException *e) {}
            if (tb && tb.viewControllers.count > 2) {
                tb.selectedIndex = 2;
                DBGLog(@"调试：已切到拨号页（共 %lu 个 tab）", (unsigned long)tb.viewControllers.count);
            } else {
                DBGLog(@"调试：没找到 tabBar（tb=%p n=%lu）", tb,
                       (unsigned long)(tb ? tb.viewControllers.count : 0));
            }
            for (NSNumber *t in @[ @3.0, @9.0, @18.0, @30.0 ]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                             (int64_t)([t doubleValue] * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    UIViewController *kp = DBGVisibleKeypad();
                    CACDialerBGView *bg = kp ? objc_getAssociatedObject(kp, &kDBGViewKey) : nil;
                    double dur = bg.player.currentItem ? CMTimeGetSeconds(bg.player.currentItem.duration) : 0;
                    double cur = bg.player ? CMTimeGetSeconds(bg.player.currentTime) : 0;
                    DBGLog(@"视频巡检 t=%.0fs 拨号页=%d bg=%d rate=%.2f %.1f/%.1fs 循环=%d",
                           [t doubleValue], kp != nil, bg != nil, bg.player.rate, cur, dur,
                           bg.looper != nil);
                });
            }
        });
    }
    DBGLog(@"已安装（enable=%d path=%@）",
           (int)[CACPrefs boolForKey:@"dialerBGEnable" def:NO],
           CACDialerBGCurrentPath() ?: @"(无素材)");
}
