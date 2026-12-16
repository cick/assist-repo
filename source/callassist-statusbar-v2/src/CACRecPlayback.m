//
//  CACRecPlayback.m
//  CallAssistStatusBar v2
//
//  ★ v0.9.176：通话记录详情页 —— 每条记录「行内嵌」播放控件
//
//  ── 为什么从「底部悬浮条」改成「行内嵌」──
//  v0.9.174/175 是把一条播放条贴在详情页底部，真机验证链路全通（日志：
//  `匹配 date=... 候选=1 首选=未知号码_20261121-204311.m4a`、`✅ 已插入播放条`），
//  但形态不对：用户要的是每一条通话记录右侧各自带 进度条 + 时间 + 播放键。
//
//  ── 挂在哪 ──
//  MobilePhone 反汇编确认详情页列表行是 `MPRecentsTableViewCell`，实例变量：
//      _item                 (PHRecentsItem)   ← 这一行的通话记录
//      _callerDateLabel / _callerCountLabel / _callTypeIconView
//      _titleStackView / _subtitleStackView / _gridView
//  所以直接 hook 它的 -layoutSubviews，用自己的 accessoryView 承载播放控件：
//  系统会让出右侧宽度，左侧 日期/号码/时长 的原有布局不动。
//
//  ── 怎么对上录音 ──
//  守护进程落盘命名：<号码数字 或 未知号码>_<yyyyMMdd-HHmmss>.m4a
//  按「通话时间窗」匹配： [callDate-120s , callDate+duration+300s]
//  窗口内取「开始时间离 callDate 最近」的一条；文件名号码与通话号码对上则优先。
//
//  ── 安全边界 ──
//  1) 只在 MobilePhone 进程装钩子。
//  2) 全程 @try/@catch，失败只写日志，绝不影响电话 App。
//  3) 目录扫描结果做 2 秒缓存，避免列表滚动时每帧读盘。
//  4) 同时只播一条；cell 复用到别的通话时自动停旧的。
//

#import "CACRecPlayback.h"
#import "CACCallRecord.h"
#import "CACRecentsMerge.h"
#import "CACPrefs.h"
#import "CACRecordName.h"

#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>
#import <math.h>

static NSString *const kRBLogPath =
    @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.record.log";

static void RBLogTo(NSString *path, NSString *line) {
    @try {
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
        if (fh) {
            [fh seekToEndOfFile];
            [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [fh closeFile];
        } else {
            [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        }
    } @catch (NSException *e) {}
}

static void RBLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [recbar] %@\n", [NSDate date], msg];
        // App 沙盒写不了 /var/mobile/Library/Preferences；容器 tmp 永远可写，是主日志。
        RBLogTo([NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-recbar.log"], line);
        RBLogTo(kRBLogPath, line);
    } @catch (NSException *e) {}
}

#pragma mark - 文件名 → 时间

/// `未知号码_20261121-204311.m4a` → 2026-11-21 20:43:11
static NSDate *RBStampDate(NSString *file) {
    NSString *stem = [file stringByDeletingPathExtension];
    NSRange r = [stem rangeOfString:@"_" options:NSBackwardsSearch];
    if (r.location == NSNotFound) return nil;
    NSString *tail = [stem substringFromIndex:r.location + 1];
    if (tail.length != 15) return nil;          // yyyyMMdd-HHmmss

    static NSDateFormatter *df = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyyMMdd-HHmmss";
        df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        df.timeZone = [NSTimeZone localTimeZone];
    });
    @try { return [df dateFromString:tail]; } @catch (NSException *e) { return nil; }
}

/// 文件名前缀里的号码数字（`未知号码` → @""）
static NSString *RBNumberFromFile(NSString *file) {
    NSString *stem = [file stringByDeletingPathExtension];
    NSRange r = [stem rangeOfString:@"_" options:NSBackwardsSearch];
    if (r.location == NSNotFound) return @"";
    NSString *prefix = [stem substringToIndex:r.location];
    NSMutableString *digits = [NSMutableString string];
    for (NSUInteger i = 0; i < prefix.length; i++) {
        unichar c = [prefix characterAtIndex:i];
        if ((c >= '0' && c <= '9') || c == '+') [digits appendFormat:@"%C", c];
    }
    return digits.length >= 5 ? digits : @"";
}

/// 只保留数字，用于宽松比较（+86 / 空格 / 括号都能对上）
static NSString *RBDigitsOnly(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || s.length == 0) return @"";
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c >= '0' && c <= '9') [out appendFormat:@"%C", c];
    }
    return out;
}

static BOOL RBNumbersMatch(NSString *a, NSString *b) {
    NSString *da = RBDigitsOnly(a), *db = RBDigitsOnly(b);
    if (da.length < 5 || db.length < 5) return NO;
    if ([da isEqualToString:db]) return YES;
    if (da.length >= 7 && db.length >= 7)
        return [[da substringFromIndex:da.length - 7] isEqualToString:
                [db substringFromIndex:db.length - 7]];
    return NO;
}

#pragma mark - 录音索引（带 2 秒缓存）

/// @[{name, path, date, number}]，按时间倒序
static NSArray<NSDictionary *> *RBRecordingIndex(void) {
    static NSArray<NSDictionary *> *cached = nil;
    static NSTimeInterval cachedAt = 0;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (cached && now - cachedAt < 2.0) return cached;

    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    NSArray<NSString *> *dirs = @[ CACCallRecordDir,
                                   @"/var/mobile/Library/CallAssist/Recordings" ];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];

    for (NSString *dir in dirs) {
        NSError *err = nil;
        NSArray *names = [fm contentsOfDirectoryAtPath:dir error:&err];
        if (!names) {
            // 老目录读不到是正常的（沙盒），只记一次
            static NSMutableSet *loggedDirs = nil;
            static dispatch_once_t once;
            dispatch_once(&once, ^{ loggedDirs = [NSMutableSet set]; });
            if (![loggedDirs containsObject:dir]) {
                [loggedDirs addObject:dir];
                RBLog(@"列目录失败 %@ err=%d %@", dir, (int)err.code,
                      err.localizedDescription ?: @"?");
            }
            continue;
        }
        for (NSString *n in names) {
            if (![[n pathExtension].lowercaseString isEqualToString:@"m4a"]) continue;
            if ([seen containsObject:n]) continue;
            NSDate *d = RBStampDate(n);
            if (!d) continue;
            [seen addObject:n];
            [out addObject:@{ @"name": n,
                              @"path": [dir stringByAppendingPathComponent:n],
                              @"date": d,
                              @"number": RBNumberFromFile(n) }];
        }
    }
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"date"] compare:a[@"date"]];
    }];
    cached = [out copy];
    cachedAt = now;
    return cached;
}

// ★ v0.9.237：详情页「一条录音只挂到时间最接近的那一行」用到的前向声明
//   （定义在 RBClaimObject 附近）。
static const void *kRBPathClaimKey = &kRBPathClaimKey;
static BOOL RBPointerInTree(UIView *root, uintptr_t p);
static UIView *RBDetailsScopeForView(UIView *view);
static BOOL RBPathClaimedByOther(UIView *scope, NSString *path, UIView *owner);
static BOOL RBClaimPath(UIView *scope, NSString *path, UIView *owner);

/// 按通话信息挑一条录音，返回路径；没有则 nil
static NSString *RBFindRecordingPath(NSDictionary *info, id contextForLog, UIView *owner) {
    id rawDate = info[@"date"];
    if (![rawDate isKindOfClass:[NSDate class]]) return nil;

    NSDate *callDate = (NSDate *)rawDate;
    double duration = [info[@"duration"] doubleValue];
    NSString *number = info[@"number"] ?: @"";
    // 同一详情页里一条录音只挂到「时间最接近」的那一行：scope 是详情卡/列表
    // 所在的视图，每次进入详情都是新实例，认领记录不会跨页面残留。
    UIView *scope = owner ? RBDetailsScopeForView(owner) : nil;

    // ★ v0.9.230：窗口从 [-120s, +300s] 收到 [-20s, +45s]。
    //   0.9.227 的宽窗口会把「同一个号码相邻另一通」的录音匹配过来，
    //   合并详情里就会出现「记录和录音对不上」。我们的录音名就是开始时间
    //   （文件名里的 yyyyMMdd-HHmmss），与通话时间的偏差本来就在几秒内。
    double lo = [callDate timeIntervalSince1970] - 20.0;
    double hi = [callDate timeIntervalSince1970] + MAX(duration, 0.0) + 45.0;

    NSDictionary *best = nil;
    double bestScore = 1e18;
    for (NSDictionary *r in RBRecordingIndex()) {
        double ts = [(NSDate *)r[@"date"] timeIntervalSince1970];
        if (ts < lo || ts > hi) continue;
        NSString *rp = r[@"path"];
        // ★ v0.9.246：不再做「别的行认领过就跳过」。
        //   行是复用的、认领表挂在详情视图上，重建期间旧行指针可能还「活着」，
        //   于是新行被误挡 → 这一行直接没有播放条，表现就是随机丢失。
        //   现在只按「时间窗 + 号码」确定性挑选：同一行无论布局多少次，
        //   选出来的永远是同一条录音。
        (void)rp;
        BOOL numHit = RBNumbersMatch(r[@"number"], number);
        double score = fabs(ts - [callDate timeIntervalSince1970]) - (numHit ? 100000.0 : 0.0);
        if (score < bestScore) { bestScore = score; best = r; }
    }
    NSString *chosen = best[@"path"];
    if (chosen.length && scope) RBClaimPath(scope, chosen, owner);

    // 日志节流：每个 cell 只打一次，避免滚动刷屏
    static NSMutableSet *logged = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ logged = [NSMutableSet set]; });
    NSString *key = [NSString stringWithFormat:@"%@|%@",
                     NSStringFromClass([contextForLog class]), callDate];
    if (![logged containsObject:key] && logged.count < 40) {
        [logged addObject:key];
        RBLog(@"匹配 %@ date=%@ dur=%.0fs num=%@ → %@",
              NSStringFromClass([contextForLog class]), callDate, duration,
              number.length ? number : @"(空)",
              best ? best[@"name"] : @"(无)");
    }
    return best[@"path"];
}

#pragma mark - 从 cell / 控制器取通话信息

static id RBFirstRespondingValue(id obj, NSArray<NSString *> *keys) {
    if (!obj) return nil;
    BOOL isDict = [obj isKindOfClass:[NSDictionary class]];
    for (NSString *k in keys) {
        @try {
            id v = isDict ? [(NSDictionary *)obj objectForKey:k] : [obj valueForKey:k];
            if (v && ![v isKindOfClass:[NSNull class]]) return v;
        } @catch (NSException *e) {}
    }
    return nil;
}

/// 通话对象（CHRecentCall / PHRecentCall 之类）
static id RBCallObjectFrom(id container) {
    id call = RBFirstRespondingValue(container,
                                     @[ @"recentCall", @"call", @"recentCallItem", @"callItem" ]);
    return call;
}

/// CallHistory 的 occurrence 字典用的是这些「常量名当键」：实测
/// kCHCallOccurrenceUniqueIdKey / …DateKey / …DurationKey，普通 callUUID/date 一律取不到。
static NSArray<NSString *> *RBDateKeys(void) {
    return @[ @"kCHCallOccurrenceDateKey", @"date", @"callDate", @"startDate" ];
}
static NSArray<NSString *> *RBDurationKeys(void) {
    return @[ @"kCHCallOccurrenceDurationKey", @"duration", @"callDuration" ];
}

static NSDictionary *RBCallInfoFromObject(id host) {
    NSDate *date = nil;
    double duration = 0;
    NSString *number = @"";
    NSString *name = @"";

    id item = RBFirstRespondingValue(host, @[ @"_item", @"item", @"recentsItem" ]);
    if (!item) item = host;

    id call = RBCallObjectFrom(item);
    if (!call) call = RBCallObjectFrom(host);

    // ① 时间
    for (id src in @[ call ?: [NSNull null], item, host ]) {
        if ([src isKindOfClass:[NSNull class]]) continue;
        id d = RBFirstRespondingValue(src, RBDateKeys());
        if ([d isKindOfClass:[NSDate class]]) { date = d; break; }
    }

    // ② 时长（NSNumber 秒 / NSTimeInterval / 字符串都兼容）
    id dur = RBFirstRespondingValue(call, RBDurationKeys());
    if (!dur) dur = RBFirstRespondingValue(item, RBDurationKeys());
    if ([dur respondsToSelector:@selector(doubleValue)]) duration = [dur doubleValue];

    // ③ 号码（call 可能为 nil：occurrence 自身就是通话对象时退回 item）
    @try {
        id hs = [(call ?: item) valueForKey:@"remoteParticipantHandles"];
        if ([hs respondsToSelector:@selector(allObjects)]) hs = [hs allObjects];
        if ([hs isKindOfClass:[NSArray class]]) {
            for (id h in (NSArray *)hs) {
                NSString *v = nil;
                @try { v = [h valueForKey:@"value"]; } @catch (NSException *e) {}
                if (![v isKindOfClass:[NSString class]] || v.length == 0)
                    @try { v = [h valueForKey:@"normalizedValue"]; } @catch (NSException *e) {}
                if ([v isKindOfClass:[NSString class]] && v.length) { number = v; break; }
            }
        }
    } @catch (NSException *e) {}
    if (number.length == 0) {
        id v = RBFirstRespondingValue(call, @[ @"address", @"callerId" ]);
        if ([v isKindOfClass:[NSString class]]) number = v;
    }
    if (number.length == 0) {
        id v = RBFirstRespondingValue(item, @[ @"remoteParticipant", @"address", @"handle" ]);
        if ([v isKindOfClass:[NSString class]]) number = v;
    }

    id n = RBFirstRespondingValue(item, @[ @"displayName", @"name" ]);
    if ([n isKindOfClass:[NSString class]]) name = n;

    return @{ @"date": date ?: [NSNull null],
              @"duration": @(duration),
              @"number": number ?: @"",
              @"name": name ?: @"" };
}

#pragma mark - 行内播放控件

static const void *kRBBarKey        = &kRBBarKey;
static const void *kRBOrigAccKey    = &kRBOrigAccKey;
static const void *kRBItemClassKey  = &kRBItemClassKey;

/// ★ v0.9.259：原来 172x34，播放键只有 26pt —— 真机上老是点不中。
///   加宽到 190x40、按钮放大到 36pt，并把触摸区域再扩到 48pt（视觉不变）。
///   宽度没有加到 210：详情行的右侧还有原生时间，再宽会把时间挤掉。
static CGFloat const kRBBarWidth  = 190.0;
static CGFloat const kRBBarHeight = 40.0;

static __weak id gRBPlayingBar = nil;   // 同时只播一条

@interface CACRecCellBar : UIView <AVAudioPlayerDelegate>
@property (nonatomic, copy) NSString *path;
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, strong) UIButton *playBtn;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UILabel *timeLab;
@property (nonatomic, strong) NSTimer *tick;
@property (nonatomic, assign) BOOL scrubbing;
- (instancetype)initWithPath:(NSString *)path;
- (void)stopPlayback;
@end

@implementation CACRecCellBar

/// 14pt 的小圆点 thumb（系统默认 22pt 在这个高度里太胖）
static UIImage *RBThumbImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CGFloat d = 11.0;
        UIGraphicsImageRenderer *r =
            [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(d, d)];
        img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [[UIColor systemBlueColor] setFill];
            UIBezierPath *p = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, d, d)];
            [p fill];
        }];
        img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    });
    return img;
}

- (instancetype)initWithPath:(NSString *)path {
    self = [super initWithFrame:CGRectMake(0, 0, kRBBarWidth, kRBBarHeight)];
    if (!self) return nil;
    _path = [path copy];
    self.backgroundColor = [UIColor clearColor];

    _timeLab = [[UILabel alloc] initWithFrame:CGRectZero];
    _timeLab.font = [UIFont monospacedDigitSystemFontOfSize:9.5 weight:UIFontWeightRegular];
    _timeLab.textColor = [UIColor secondaryLabelColor];
    _timeLab.textAlignment = NSTextAlignmentRight;
    _timeLab.text = @"0:00/0:00";
    [self addSubview:_timeLab];

    _slider = [[UISlider alloc] initWithFrame:CGRectZero];
    _slider.minimumTrackTintColor = [UIColor systemBlueColor];
    _slider.maximumTrackTintColor = [[UIColor labelColor] colorWithAlphaComponent:0.13];
    [_slider setThumbImage:RBThumbImage() forState:UIControlStateNormal];
    [_slider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [_slider addTarget:self action:@selector(sliderChanged) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(sliderTouchUp)
      forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside |
                       UIControlEventTouchCancel];
    [self addSubview:_slider];

    // ★ v0.9.259：和「录音文件」页保持同一套播放键（play.circle / pause.circle.fill），
    //   不再用 26pt 的描边小三角 —— 那个在真机上几乎点不中。
    _playBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _playBtn.backgroundColor = [UIColor clearColor];
    _playBtn.tintColor = [UIColor systemBlueColor];
    UIImageSymbolConfiguration *iconCfg =
        [UIImageSymbolConfiguration configurationWithPointSize:29 weight:UIImageSymbolWeightRegular];
    UIImage *icon = [UIImage systemImageNamed:@"play.circle" withConfiguration:iconCfg];
    if (icon) [_playBtn setImage:icon forState:UIControlStateNormal];
    else [_playBtn setTitle:@"▶" forState:UIControlStateNormal];
    [_playBtn addTarget:self action:@selector(togglePlay) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_playBtn];

    [self preparePlayer];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds), h = CGRectGetHeight(self.bounds);
    CGFloat btn = 36.0, timeW = 52.0, gap = 6.0;

    _playBtn.frame = CGRectMake(w - btn, (h - btn) / 2.0, btn, btn);
    _playBtn.layer.cornerRadius = btn / 2.0;

    _timeLab.frame = CGRectMake(w - btn - gap - timeW, 0, timeW, h);
    _slider.frame = CGRectMake(0, 0, MAX(24, w - btn - gap - timeW - gap), h);

    // ★ 不要再设 preferredSymbolConfiguration：图标尺寸已经在
    //   init / setPlayingIcon: 里用 29pt 的 configuration 定死了，
    //   这里再覆盖一次会把 play.circle 缩回 16pt，等于白改。
}

/// 视觉 36pt，触摸再往外放 6pt —— 手指偏一点也算点中。
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if ([super pointInside:point withEvent:event]) return YES;
    CGRect hit = CGRectInset(self.playBtn.frame, -6, -6);
    return CGRectContainsPoint(hit, point);
}

- (void)preparePlayer {
    NSError *err = nil;
    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithContentsOfURL:
                        [NSURL fileURLWithPath:self.path] error:&err];
    if (!p) {
        RBLog(@"⚠️ 播放器创建失败 %@ err=%@", self.path.lastPathComponent,
              err.localizedDescription ?: @"?");
        self.playBtn.enabled = NO;
        return;
    }
    p.delegate = self;
    [p prepareToPlay];
    self.player = p;
    self.slider.minimumValue = 0;
    self.slider.maximumValue = MAX(0.1, (float)p.duration);
    self.slider.value = 0;
    [self refreshTime];
}

- (void)togglePlay {
    if (!self.player) return;
    if (self.player.isPlaying) { [self pause]; return; }

    if (gRBPlayingBar && gRBPlayingBar != self) [gRBPlayingBar stopPlayback];

    if (self.player.currentTime >= self.player.duration - 0.05) {
        self.player.currentTime = 0;
        self.slider.value = 0;
    }
    @try {
        AVAudioSession *s = [AVAudioSession sharedInstance];
        [s setCategory:AVAudioSessionCategoryPlayback error:NULL];
        [s setActive:YES error:NULL];
    } @catch (NSException *e) {}

    if ([self.player play]) {
        gRBPlayingBar = self;
        [self setPlayingIcon:YES];
        [self startTick];
    }
}

- (void)pause {
    @try { [self.player pause]; } @catch (NSException *e) {}
    [self setPlayingIcon:NO];
    [self.tick invalidate]; self.tick = nil;
    if (gRBPlayingBar == self) gRBPlayingBar = nil;
}

- (void)setPlayingIcon:(BOOL)playing {
    NSString *name = playing ? @"pause.circle.fill" : @"play.circle";
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:29 weight:UIImageSymbolWeightRegular];
    UIImage *img = [UIImage systemImageNamed:name withConfiguration:cfg];
    if (img) [self.playBtn setImage:img forState:UIControlStateNormal];
    else [self.playBtn setTitle:(playing ? @"❚❚" : @"▶") forState:UIControlStateNormal];
}

- (void)startTick {
    [self.tick invalidate];
    __weak typeof(self) weakSelf = self;
    self.tick = [NSTimer scheduledTimerWithTimeInterval:0.15 repeats:YES block:^(NSTimer *t) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s.player) { [t invalidate]; return; }
        if (!s.scrubbing) s.slider.value = (float)s.player.currentTime;
        [s refreshTime];
    }];
}

- (void)refreshTime {
    double cur = self.player ? self.player.currentTime : 0;
    double dur = self.player ? self.player.duration : 0;
    self.timeLab.text = [NSString stringWithFormat:@"%d:%02d/%d:%02d",
                         (int)cur / 60, (int)cur % 60, (int)dur / 60, (int)dur % 60];
}

- (void)sliderTouchDown { self.scrubbing = YES; }
- (void)sliderChanged {
    if (self.player) self.player.currentTime = self.slider.value;
    [self refreshTime];
}
- (void)sliderTouchUp { self.scrubbing = NO; }

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    (void)player; (void)flag;
    [self setPlayingIcon:NO];
    self.slider.value = 0;
    if (self.player) self.player.currentTime = 0;
    [self refreshTime];
    [self.tick invalidate]; self.tick = nil;
    if (gRBPlayingBar == self) gRBPlayingBar = nil;
    @try {
        [[AVAudioSession sharedInstance] setActive:NO
                                      withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                            error:NULL];
    } @catch (NSException *e) {}
}

- (void)stopPlayback {
    [self.tick invalidate]; self.tick = nil;
    @try { if (self.player.isPlaying) [self.player stop]; } @catch (NSException *e) {}
    self.player.currentTime = 0;
    self.slider.value = 0;
    [self setPlayingIcon:NO];
    [self refreshTime];
    if (gRBPlayingBar == self) {
        gRBPlayingBar = nil;
        @try {
            [[AVAudioSession sharedInstance] setActive:NO
                                          withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                                error:NULL];
        } @catch (NSException *e) {}
    }
}

- (void)dealloc {
    [_tick invalidate];
    if (gRBPlayingBar == self) gRBPlayingBar = nil;
}

@end

#pragma mark - 挂到 cell 上

static void RBDetachBar(UITableViewCell *cell) {
    CACRecCellBar *bar = objc_getAssociatedObject(cell, kRBBarKey);
    if (!bar) return;
    [bar stopPlayback];
    if (cell.accessoryView == bar) cell.accessoryView = nil;
    [bar removeFromSuperview];
    objc_setAssociatedObject(cell, kRBBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

/// 只有「本次由我们设置过 accessoryView」时才还原，避免踩掉系统自带的附件视图
static void RBRestoreAccessoryIfNeeded(UITableViewCell *cell) {
    id saved = objc_getAssociatedObject(cell, kRBOrigAccKey);
    if (!saved) return;
    UIView *orig = (saved == [NSNull null]) ? nil : (UIView *)saved;
    if (cell.accessoryView != objc_getAssociatedObject(cell, kRBBarKey)) {
        cell.accessoryView = orig;
    }
    objc_setAssociatedObject(cell, kRBOrigAccKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static UIViewController *RBViewControllerFor(UIView *v) {
    UIResponder *r = v;
    int guard = 0;
    while (r && guard++ < 12) {
        if ([r isKindOfClass:[UIViewController class]]) return (UIViewController *)r;
        r = [r nextResponder];
    }
    return nil;
}

static void RBUpdateTypeTag(UIView *itemView, id call, NSDictionary *dbRec);
static void RBUpdateTypeTagIn(UIView *itemView, id call, NSDictionary *dbRec, BOOL compact);

/// 同一个 cell 类也被「最近通话」列表页复用，那里行右侧是 info 按钮。
/// 只有详情页（tableHeaderView 是联系人卡片）才接管 accessoryView，避免把 info 按钮顶掉。
static BOOL RBIsDetailContext(UITableViewCell *cell) {
    UITableView *tv = nil;
    UIView *v = cell.superview;
    int guard = 0;
    while (v && guard++ < 6) {
        if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; }
        v = v.superview;
    }
    if (!tv) return NO;

    UIView *hdr = tv.tableHeaderView;
    if (hdr && CGRectGetHeight(hdr.frame) > 130) {
        // 列表页的 header 是分段控件（矮），详情页是联系人卡片（高）
        static BOOL loggedHdr = NO;
        if (!loggedHdr) { loggedHdr = YES;
            RBLog(@"详情页判定：header 高 %.0f → 是", CGRectGetHeight(hdr.frame)); }
        return YES;
    }

    UIViewController *vc = RBViewControllerFor(tv);
    for (UIViewController *c in vc.childViewControllers) {
        if ([NSStringFromClass([c class]) containsString:@"MPRecentsContactHeader"]) return YES;
    }
    return NO;
}

static void RBConfigureCell(UITableViewCell *cell) {
    CACRecCellBar *existing = objc_getAssociatedObject(cell, kRBBarKey);
    BOOL inDetail = RBIsDetailContext(cell);
    static BOOL loggedCtx = NO;
    if (!loggedCtx) {
        loggedCtx = YES;
        UITableView *tv = nil; UIView *v = cell.superview; int g = 0;
        while (v && g++ < 6) { if ([v isKindOfClass:[UITableView class]]) { tv = (UITableView *)v; break; } v = v.superview; }
        RBLog(@"首次布局 cell=%@ 详情页=%d header高=%.0f 行数=%ld",
              NSStringFromClass([cell class]), (int)inDetail,
              tv.tableHeaderView ? CGRectGetHeight(tv.tableHeaderView.frame) : -1,
              (long)[tv numberOfRowsInSection:0]);
    }
    if (!inDetail) {
        if (existing) { RBDetachBar(cell); RBRestoreAccessoryIfNeeded(cell); }
        // ★ v0.9.250：列表页也要「去电 / 来电」彩色标记。
        //   微信语音/视频记录在列表里只有系统的小箭头图标，用户分不清方向；
        //   这里复用详情页那套 tag，但位置改成「名字右侧」（列表行比详情行矮、右侧还有时间）。
        {
            id item0 = RBFirstRespondingValue(cell, @[ @"_item", @"item" ]);
            id call0 = RBCallObjectFrom(item0) ?: item0;
            NSDictionary *dbRec0 = nil;
            NSString *u0 = nil;
            @try {
                id uv = [item0 valueForKey:@"callUUID"];
                if ([uv isKindOfClass:[NSString class]]) u0 = uv;
                else if ([uv respondsToSelector:@selector(description)]) u0 = [uv description];
            } @catch (NSException *e) {}
            if (!u0.length) {
                @try {
                    id uv = [cell valueForKey:@"callUUID"];
                    if ([uv isKindOfClass:[NSString class]]) u0 = uv;
                } @catch (NSException *e) {}
            }
            if (u0.length) dbRec0 = CACMRRecordForUUID(u0);
            @try { RBUpdateTypeTagIn(cell.contentView, call0, dbRec0, YES); } @catch (NSException *e) {}
        }
        return;   // 列表页不接管播放条
    }

    NSDictionary *info = RBCallInfoFromObject(cell);
    NSString *path = RBFindRecordingPath(info, cell, cell);
    // 索引里有、文件被删了：按「没有录音」处理，只保留原生记录。
    if (path.length && ![[NSFileManager defaultManager] fileExistsAtPath:path]) path = nil;
    CACRecCellBar *bar = existing;

    // ★ v0.9.236：详情页的 MPRecentsTableViewCell 也加方向 tag。
    {
        id item0 = RBFirstRespondingValue(cell, @[ @"_item", @"item" ]);
        id call0 = RBCallObjectFrom(item0) ?: item0;
        @try { RBUpdateTypeTag(cell.contentView, call0, nil); } @catch (NSException *e) {}
    }

    // ── 探针：只在第一次见到某种 item 类时打一次，确认取值路径正确 ──
    static NSMutableSet *probed = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ probed = [NSMutableSet set]; });
    id item = RBFirstRespondingValue(cell, @[ @"_item", @"item" ]);
    NSString *itemCls = item ? NSStringFromClass([item class]) : @"(nil)";
    if (![probed containsObject:itemCls] && probed.count < 8) {
        [probed addObject:itemCls];
        id call = RBCallObjectFrom(item);
        RBLog(@"探针 cell=%@ item=%@ call=%@ 有date=%d 有duration=%d",
              NSStringFromClass([cell class]), itemCls,
              call ? NSStringFromClass([call class]) : @"(nil)",
              [info[@"date"] isKindOfClass:[NSDate class]] ? 1 : 0,
              [info[@"duration"] doubleValue] > 0 ? 1 : 0);
    }

    if (!path) {
        if (bar) { RBDetachBar(cell); RBRestoreAccessoryIfNeeded(cell); }
        return;
    }

    if (bar && [bar.path isEqualToString:path]) {
        if (cell.accessoryView != bar) cell.accessoryView = bar;   // 系统可能清掉过
        return;
    }

    if (bar) { RBDetachBar(cell); RBRestoreAccessoryIfNeeded(cell); }

    // 首次接管前记下原有 accessoryView
    if (!objc_getAssociatedObject(cell, kRBOrigAccKey)) {
        objc_setAssociatedObject(cell, kRBOrigAccKey,
                                 cell.accessoryView ?: (id)[NSNull null],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    CACRecCellBar *nb = [[CACRecCellBar alloc] initWithPath:path];
    CGFloat cellW = CGRectGetWidth(cell.bounds), cellH = CGRectGetHeight(cell.bounds);
    // ★ v0.9.259：高度直接吃满 cell（上下各留 1pt），
    //   否则 40pt 的条在 44pt 的 cell 里只有中间一条能点，手指稍偏就落空。
    CGFloat barH = MAX(kRBBarHeight, cellH - 2.0);
    nb.frame = CGRectMake(cellW - kRBBarWidth - 4, (cellH - barH) / 2.0,
                          kRBBarWidth, barH);
    cell.accessoryView = nb;
    objc_setAssociatedObject(cell, kRBBarKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    @try {
        UIView *grid = nil;
        @try { grid = [cell valueForKey:@"_gridView"]; } @catch (NSException *e) {}
        RBLog(@"✅ 行内播放条 cell=%@ 文件=%@ cell=%.0fx%.0f content=%@ grid=%@",
              NSStringFromClass([cell class]), path.lastPathComponent,
              CGRectGetWidth(cell.bounds), CGRectGetHeight(cell.bounds),
              NSStringFromCGRect(cell.contentView.frame),
              grid ? NSStringFromCGRect(grid.frame) : @"(无)");
    } @catch (NSException *e) {}
}

#pragma mark - Swizzle

static void (*gRBOrigLayoutSubviews)(id, SEL) = NULL;
static void (*gRBOrigVCDisappear)(id, SEL, BOOL) = NULL;

static void RBLayoutSubviews(id self, SEL _cmd) {
    if (gRBOrigLayoutSubviews) gRBOrigLayoutSubviews(self, _cmd);
    @try {
        if ([self isKindOfClass:[UITableViewCell class]]) RBConfigureCell((UITableViewCell *)self);
    } @catch (NSException *e) { RBLog(@"配置异常: %@", e.reason); }
}

static void RBVCDisappear(id self, SEL _cmd, BOOL animated) {
    if (gRBOrigVCDisappear) gRBOrigVCDisappear(self, _cmd, animated);
    @try {
        if (gRBPlayingBar) [gRBPlayingBar stopPlayback];   // 离开页面就停，不后台偷跑
    } @catch (NSException *e) {}
}

/// ★ 安全 hook：若类自身没有这个方法（继承自父类），`method_setImplementation`
/// 会把**父类甚至全进程所有实例**的实现一起改掉（v0.9.174 就因此让
/// UIViewController.viewDidAppear 被全局接管，日志里冒出各种 VC）。
/// 这里先判断方法是否属于本类：不属于就 class_addMethod 加一份自己的实现。
static BOOL RBHook(Class cls, SEL sel, IMP newImp, void **origOut) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    IMP orig = method_getImplementation(m);
    if (origOut) *origOut = (void *)orig;

    unsigned int count = 0;
    Method *list = class_copyMethodList(cls, &count);
    BOOL own = NO;
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(list[i]) == sel) { own = YES; break; }
    }
    if (list) free(list);

    if (!own) {
        class_addMethod(cls, sel, newImp, method_getTypeEncoding(m));
        return YES;
    }
    method_setImplementation(m, newImp);
    return YES;
}

#pragma mark - 视图树探针（只跑一次，用来定位「通话记录」区块的真实类名）

static void RBDumpTree(UIView *v, int depth, int *budget, NSMutableString *buf) {
    if (!v || depth > 9 || *budget <= 0) return;
    NSString *cls = NSStringFromClass([v class]);
    BOOL hit = ([cls rangeOfString:@"Table"].location != NSNotFound) ||
               ([cls rangeOfString:@"Collection"].location != NSNotFound) ||
               ([cls rangeOfString:@"Cell"].location != NSNotFound) ||
               ([cls rangeOfString:@"Recent"].location != NSNotFound) ||
               ([cls rangeOfString:@"Call"].location != NSNotFound) ||
               ([cls rangeOfString:@"Contact"].location != NSNotFound) ||
               ([cls rangeOfString:@"Hosting"].location != NSNotFound) ||
               ([cls rangeOfString:@"SwiftUI"].location != NSNotFound) ||
               ([cls rangeOfString:@"Section"].location != NSNotFound);
    if (hit) {
        (*budget)--;
        for (int i = 0; i < depth; i++) [buf appendString:@"  "];
        [buf appendFormat:@"%@ %@\n", cls, NSStringFromCGRect(v.frame)];
    }
    for (UIView *s in v.subviews) RBDumpTree(s, depth + 1, budget, buf);
}

static void RBDumpVC(UIViewController *vc, const char *why) {
    @try {
        NSMutableString *buf = [NSMutableString string];
        int budget = 220;
        [buf appendFormat:@"==== 视图树 (%s) %@ ====\n", why, NSStringFromClass([vc class])];
        RBDumpTree(vc.view, 0, &budget, buf);
        if (budget <= 0) [buf appendString:@"...(截断)\n"];
        RBLog(@"%@", buf);
    } @catch (NSException *e) {}
}

#pragma mark - 类结构探针（PHRecentCallDetails*）

static void RBDumpClassInfo(Class cls, const char *tag) {
    @try {
        unsigned int ic = 0;
        Ivar *ivs = class_copyIvarList(cls, &ic);
        NSMutableString *b = [NSMutableString stringWithFormat:@"[%s] %@ ivars(%u):",
                              tag, NSStringFromClass(cls), ic];
        for (unsigned int i = 0; i < ic; i++) {
            const char *n = ivar_getName(ivs[i]);
            const char *t = ivar_getTypeEncoding(ivs[i]);
            [b appendFormat:@" %s:%s", n ? n : "?", t ? t : "?"];
        }
        if (ivs) free(ivs);
        RBLog(@"%@", b);

        unsigned int mc = 0;
        Method *ms = class_copyMethodList(cls, &mc);
        NSMutableString *mb = [NSMutableString stringWithFormat:@"[%s] methods(%u):", tag, mc];
        for (unsigned int i = 0; i < mc && i < 60; i++)
            [mb appendFormat:@" %s", sel_getName(method_getName(ms[i]))];
        if (ms) free(ms);
        RBLog(@"%@", mb);
    } @catch (NSException *e) {}
}

static void (*gRBOrigItemLayout)(id, SEL) = NULL;
static void (*gRBOrigDetailsLayout)(id, SEL) = NULL;

#pragma mark - 行内迷你播放控件（通话记录详情卡每一行）

static const void *kRBMiniKey = &kRBMiniKey;

@interface CACRecMiniBar : UIView <AVAudioPlayerDelegate>
@property (nonatomic, copy) NSString *path;
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, strong) UIButton *playBtn;
@property (nonatomic, strong) UIButton *shareBtn;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UILabel *timeLab;
@property (nonatomic, strong) UILabel *curLab;
@property (nonatomic, strong) UIView *pill;    // ★ v0.9.239 播放器组的浅灰底
@property (nonatomic, copy)   NSString *stampText;  // ★ v0.9.241 这行自己的通话时间
@property (nonatomic, strong) NSTimer *tick;
@property (nonatomic, assign) BOOL scrubbing;
- (instancetype)initWithPath:(NSString *)path;
- (void)stopPlayback;
@end

/// 把 NSDate 格式化成「2026-11-25 22:39:18」，给行内播放条用。
static NSString *RBStampTextOfDate(NSDate *d) {
    if (![d isKindOfClass:[NSDate class]]) return nil;
    static NSDateFormatter *df = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    });
    return [df stringFromDate:d];
}

static UIViewController *RBTopViewController(void) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    UIApplication *app = [UIApplication sharedApplication];
    UIWindow *win = nil;
    for (UIWindow *w in app.windows) if (w.isKeyWindow) { win = w; break; }
    if (!win) win = app.windows.firstObject;
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    if ([vc isKindOfClass:[UINavigationController class]])
        vc = [(UINavigationController *)vc topViewController] ?: vc;
    if ([vc isKindOfClass:[UITabBarController class]])
        vc = [(UITabBarController *)vc selectedViewController] ?: vc;
#pragma clang diagnostic pop
    return vc;
}

@implementation CACRecMiniBar

static UIImage *RBMiniThumb(void) {
    static UIImage *img = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CGFloat d = 10.0;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(d, d)];
        img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [[UIColor systemBlueColor] setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, d, d)] fill];
        }];
        img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    });
    return img;
}

static UIImage *RBPlayGlyph(BOOL playing);   // 手绘兜底，实现在下面

/// 和「录音文件」页完全一致的播放键图标（play.circle / pause.circle.fill）。
/// 系统符号不存在时才退回手绘三角。
static UIImage *RBPlaySymbol(BOOL playing) {
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:24
                                                        weight:UIImageSymbolWeightRegular];
    UIImage *img = [UIImage systemImageNamed:(playing ? @"pause.circle.fill" : @"play.circle")
                           withConfiguration:cfg];
    return img ?: RBPlayGlyph(playing);
}

/// 参考图那种「蓝色细边圆角矩形 + 实心三角」
static UIImage *RBPlayGlyph(BOOL playing) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(12, 12)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        [[UIColor systemBlueColor] setFill];
        if (playing) {
            CGContextFillRect(c, CGRectMake(3, 2, 2.5, 8));
            CGContextFillRect(c, CGRectMake(7, 2, 2.5, 8));
        } else {
            CGContextMoveToPoint(c, 3.5, 2);
            CGContextAddLineToPoint(c, 10, 6);
            CGContextAddLineToPoint(c, 3.5, 10);
            CGContextClosePath(c);
            CGContextFillPath(c);
        }
    }];
}

- (UIButton *)rbOutlineButtonWithWidth:(CGFloat)w height:(CGFloat)h {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, w, h);
    b.layer.borderWidth = 1.0;
    b.layer.borderColor = [UIColor systemBlueColor].CGColor;
    b.layer.cornerRadius = 4.0;
    b.tintColor = [UIColor systemBlueColor];
    [b setTitleColor:[UIColor systemBlueColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:9 weight:UIFontWeightMedium];
    return b;
}

- (instancetype)initWithPath:(NSString *)path {
    self = [super initWithFrame:CGRectMake(0, 0, 274, 26)];
    if (!self) return nil;
    _path = [path copy];
    self.backgroundColor = [UIColor clearColor];

    // ★ v0.9.239：给「分享 / 时间 / 滑条 / 播放键」这一组加浅灰圆角底，
    //   和左侧原生信息在视觉上分开；插在最底层，不参与交互。
    _pill = [[UIView alloc] initWithFrame:CGRectZero];
    _pill.backgroundColor = [UIColor secondarySystemBackgroundColor];
    _pill.layer.cornerRadius = 7.0;
    _pill.userInteractionEnabled = NO;
    [self addSubview:_pill];

    _shareBtn = [self rbOutlineButtonWithWidth:34 height:20];
    [_shareBtn setTitle:@"分享" forState:UIControlStateNormal];
    [_shareBtn addTarget:self action:@selector(shareTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_shareBtn];

    // ★ v0.9.241：分享右边补回「这行自己的通话时间」（2026-11-25 22:39:18）。
    //   0.9.235 曾因为挤掉进度条把它去掉；现在播放器组整体左移并压字号，
    //   时间按 uuid 对应的那一通取，不会出现多行同一个时间。
    _timeLab = [[UILabel alloc] initWithFrame:CGRectZero];
    _timeLab.font = [UIFont monospacedDigitSystemFontOfSize:8 weight:UIFontWeightRegular];
    _timeLab.textColor = [UIColor secondaryLabelColor];
    _timeLab.textAlignment = NSTextAlignmentLeft;
    _timeLab.lineBreakMode = NSLineBreakByClipping;
    [self addSubview:_timeLab];

    _curLab = [[UILabel alloc] initWithFrame:CGRectZero];
    _curLab.font = [UIFont monospacedDigitSystemFontOfSize:9 weight:UIFontWeightRegular];
    _curLab.textColor = [UIColor secondaryLabelColor];
    _curLab.textAlignment = NSTextAlignmentLeft;
    _curLab.text = @"[0:00]";
    [self addSubview:_curLab];

    _slider = [[UISlider alloc] initWithFrame:CGRectZero];
    _slider.minimumTrackTintColor = [UIColor systemBlueColor];
    _slider.maximumTrackTintColor = [[UIColor labelColor] colorWithAlphaComponent:0.13];
    [_slider setThumbImage:RBMiniThumb() forState:UIControlStateNormal];
    [_slider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [_slider addTarget:self action:@selector(sliderChanged) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(sliderTouchUp)
      forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside |
                       UIControlEventTouchCancel];
    [self addSubview:_slider];

    // ★ v0.9.259：通话详情这条原来是个 26x22 的描边小方键，真机上几乎点不中。
    //   直接换成「录音文件」页那套 play.circle 图标键，尺寸也放大。
    _playBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _playBtn.backgroundColor = [UIColor clearColor];
    _playBtn.tintColor = [UIColor systemBlueColor];
    [_playBtn setImage:RBPlaySymbol(NO) forState:UIControlStateNormal];
    [_playBtn addTarget:self action:@selector(togglePlay) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_playBtn];

    [self preparePlayer];
    return self;
}

- (void)setStampText:(NSString *)stampText {
    _stampText = [stampText copy];
    _timeLab.text = stampText;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds), h = CGRectGetHeight(self.bounds);
    CGFloat shareW = 30.0, playW = 26.0, curW = 32.0, gap = 4.0;

    // ★ v0.9.239：分享按钮从「整行最左（x=12）」挪到「播放器区域最左端」。
    //   原来放在 x=12，会和原生那三行信息（11:48 / 去电 / 1秒钟）叠在一起
    //   —— 用户截图里「分享」压在时间和「去电」下面就是这个原因。
    //   现在整行读作：
    //       左侧：原生时间 + 方向 + 时长      右侧：[分享][0:00] ──滑条── [▶]
    // ★ v0.9.241：多了一个「2026-11-25 22:39:18」，播放器组整体再往左压到 34%，
    //   整行读作：左侧原生信息 ｜ [分享] 2026-11-25 22:39:18 [0:00] ─滑条─ [▶]
    // ★ v0.9.246：以前按行宽百分比（w*0.34）算起点，388pt 和 372pt 两种行宽
    //   会算出不同 x，同一屏两行「分享」就错开了。改成固定左边距，
    //   只有行太窄时才回退，保证所有行左右严格对齐。
    // ★ 0.9.276：左列三行文字占 0~60，播放器从 66 起；行高 52 时灰底给到 40
    CGFloat playerX = 66.0;
    if (playerX > w - 200.0) playerX = MAX(0.0, w - 200.0);

    // 播放器这一组的浅灰圆角底（放在最底层，不挡任何控件）
    CGFloat pillH = MIN(40.0, h - 6.0);
    _pill.frame = CGRectMake(playerX - 6.0, (h - pillH) / 2.0,
                             w - (playerX - 6.0) - 2.0, pillH);
    _shareBtn.frame = CGRectMake(playerX, (h - 20.0) / 2.0, shareW, 20.0);
    _playBtn.frame = CGRectMake(w - playW - 4.0, (h - playW) / 2.0, playW, playW);

    // 时间按实际文字宽度排，放不下才截断（绝不挤到 0 宽）
    CGFloat tx = CGRectGetMaxX(_shareBtn.frame) + 5.0;
    CGFloat timeW = 0.0;
    NSString *stamp = _timeLab.text;
    if (stamp.length) {
        CGSize ts = [stamp sizeWithAttributes:@{ NSFontAttributeName: _timeLab.font }];
        timeW = ceil(ts.width) + 1.0;
        CGFloat maxW = CGRectGetMinX(_playBtn.frame) - 6.0 - curW - gap - tx;
        if (timeW > maxW) timeW = MAX(0.0, maxW);
    }
    _timeLab.frame = CGRectMake(tx, 0, timeW, h);

    CGFloat cx = tx + (timeW > 0.5 ? timeW + gap : 0.0);
    _curLab.frame = CGRectMake(cx, 0, curW, h);

    CGFloat sx = CGRectGetMaxX(_curLab.frame) + gap;
    CGFloat sw = CGRectGetMinX(_playBtn.frame) - gap - sx;
    _slider.frame = CGRectMake(sx, 0, MAX(24.0, sw), h);
}

/// 播放条是全宽透明视图：只有「分享 / 进度条 / 播放键」这些子控件接收触摸，
/// 其余透明区域放行给底层 cell，避免整行点不动。
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    for (UIView *v in self.subviews) {
        if (v.hidden || !v.userInteractionEnabled) continue;
        // 播放键再往外放 5pt —— 手指偏一点也算点中（视觉不变）
        CGRect f = v.frame;
        if (v == self.playBtn) f = CGRectInset(f, -5, -5);
        if (CGRectContainsPoint(f, point)) return YES;
    }
    return NO;
}

- (void)preparePlayer {
    NSError *err = nil;
    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithContentsOfURL:
                        [NSURL fileURLWithPath:self.path] error:&err];
    if (!p) { self.playBtn.enabled = NO; self.shareBtn.enabled = NO; return; }
    p.delegate = self;
    [p prepareToPlay];
    self.player = p;
    self.slider.minimumValue = 0;
    self.slider.maximumValue = MAX(0.1, (float)p.duration);
    self.slider.value = 0;
    [self refreshTime];
}

- (void)togglePlay {
    if (!self.player) return;
    if (self.player.isPlaying) {
        @try { [self.player pause]; } @catch (NSException *e) {}
        [self setPlayingIcon:NO];
        [self.tick invalidate]; self.tick = nil;
        if (gRBPlayingBar == self) gRBPlayingBar = nil;
        return;
    }
    if (gRBPlayingBar && gRBPlayingBar != self) [gRBPlayingBar stopPlayback];

    if (self.player.currentTime >= self.player.duration - 0.05) {
        self.player.currentTime = 0;
        self.slider.value = 0;
    }
    @try {
        AVAudioSession *s = [AVAudioSession sharedInstance];
        [s setCategory:AVAudioSessionCategoryPlayback error:NULL];
        [s setActive:YES error:NULL];
    } @catch (NSException *e) {}

    if ([self.player play]) {
        gRBPlayingBar = self;
        [self setPlayingIcon:YES];
        [self startTick];
    }
}

- (void)setPlayingIcon:(BOOL)playing {
    [self.playBtn setImage:RBPlaySymbol(playing) forState:UIControlStateNormal];
}

- (void)startTick {
    [self.tick invalidate];
    __weak typeof(self) weakSelf = self;
    self.tick = [NSTimer scheduledTimerWithTimeInterval:0.15 repeats:YES block:^(NSTimer *t) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s.player) { [t invalidate]; return; }
        if (!s.scrubbing) s.slider.value = (float)s.player.currentTime;
        [s refreshTime];
    }];
}

- (void)refreshTime {
    double cur = self.player ? self.player.currentTime : 0;
    self.curLab.text = [NSString stringWithFormat:@"[%d:%02d]", (int)cur / 60, (int)cur % 60];
}

- (void)sliderTouchDown { self.scrubbing = YES; }
- (void)sliderChanged {
    if (self.player) self.player.currentTime = self.slider.value;
    [self refreshTime];
}
- (void)sliderTouchUp { self.scrubbing = NO; }

/// 分享：复制成带完整时间戳的文件名再弹分享面板（原文件不动）
- (void)shareTapped:(UIButton *)sender {
    // ★ v0.9.296：分享名 = 落盘规则【卡】-【方向】-【联系人】-【电话】_时间戳。
    //   4 段新文件直接复用；历史文件（3 段 / `呼出-xxx` / `未知号码_xxx`）现场重组。
    NSString *base = [[self.path lastPathComponent] stringByDeletingPathExtension];
    NSDictionary *parsed = CACRNParse(base);
    NSString *stamp = parsed[@"stamp"];
    NSDate *when = [NSDate date];
    if (stamp.length >= 15) {
        NSDateFormatter *df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyyMMdd-HHmmss";
        when = [df dateFromString:stamp] ?: when;
    }
    NSString *card    = parsed[@"card"] ?: @"电话";
    NSString *dir     = parsed[@"dir"] ?: @"来电";
    NSString *contact = parsed[@"contact"] ?: @"通话录音";
    NSString *phone   = parsed[@"phone"] ?: @"";
    // ★ v0.9.298：一律重建 + 通讯录补名 —— 只在「不是 4 段」时重建的话，
    //   像 副号-去电-15850592449-15850592449 这种名字永远是号码。
    contact = CACRNResolveContact(contact, phone);
    NSString *nice = CACRNBaseNameFull(card, dir, contact, phone, when);
    nice = [nice stringByAppendingPathExtension:@"m4a"];
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:nice];
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:tmp error:NULL];
    NSError *err = nil;
    if (![fm copyItemAtPath:self.path toPath:tmp error:&err]) {
        RBLog(@"分享复制失败 %@ err=%@", tmp, err.localizedDescription);
        return;
    }
    UIActivityViewController *av =
        [[UIActivityViewController alloc] initWithActivityItems:@[ [NSURL fileURLWithPath:tmp] ]
                                          applicationActivities:nil];
    av.popoverPresentationController.sourceView = sender;
    av.popoverPresentationController.sourceRect = sender.bounds;
    UIViewController *top = RBTopViewController();
    if (top) {
        [top presentViewController:av animated:YES completion:nil];
        RBLog(@"分享 %@", nice);
    } else {
        RBLog(@"分享失败：找不到顶层控制器");
    }
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    (void)player; (void)flag;
    [self setPlayingIcon:NO];
    self.slider.value = 0;
    if (self.player) self.player.currentTime = 0;
    [self refreshTime];
    [self.tick invalidate]; self.tick = nil;
    if (gRBPlayingBar == self) gRBPlayingBar = nil;
    @try {
        [[AVAudioSession sharedInstance] setActive:NO
                                      withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                            error:NULL];
    } @catch (NSException *e) {}
}

- (void)stopPlayback {
    [self.tick invalidate]; self.tick = nil;
    @try { if (self.player.isPlaying) [self.player stop]; } @catch (NSException *e) {}
    self.player.currentTime = 0;
    self.slider.value = 0;
    [self setPlayingIcon:NO];
    [self refreshTime];
    if (gRBPlayingBar == self) {
        gRBPlayingBar = nil;
        @try {
            [[AVAudioSession sharedInstance] setActive:NO
                                          withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                                error:NULL];
        } @catch (NSException *e) {}
    }
}

- (void)dealloc { [_tick invalidate]; if (gRBPlayingBar == self) gRBPlayingBar = nil; }

@end

#pragma mark - 这一行对应哪一通电话

static NSString *RBStringOf(id v) {
    if ([v isKindOfClass:[NSUUID class]]) return [(NSUUID *)v UUIDString];
    if ([v isKindOfClass:[NSString class]]) return v;
    if (v && ![v isKindOfClass:[NSNull class]]) return [v description];
    return nil;
}

/// occurrence 里 UUID 的可能键名（实测是 __NSFrozenDictionaryM，不能只试 callUUID）
static NSArray<NSString *> *RBUUIDKeys(void) {
    return @[ @"kCHCallOccurrenceUniqueIdKey", @"callUUID", @"UUID", @"uniqueId",
              @"uniqueID", @"identifier", @"callIdentifier", @"callUUIDString", @"ID",
              @"uniqueIdentifier" ];
}

static const void *kRBClaimKey = &kRBClaimKey;

/// 同一个通话对象只允许被一行认领：合并详情里两行的 callUUID 可能完全相同
/// （都是分组头那通），不做认领就会出现「每行都挂同一份录音」。
static BOOL RBPointerInTree(UIView *root, uintptr_t p) {
    if (!root || p == 0) return NO;
    if ((uintptr_t)(__bridge void *)root == p) return YES;
    for (UIView *v in root.subviews) {
        if (RBPointerInTree(v, p)) return YES;
    }
    return NO;
}

/// 详情页所在的「作用域视图」：认领记录挂在它身上。
/// item view 路径 → 详情卡 PHRecentCallDetailsView（每次进详情都是新实例）；
/// cell 路径 → 所在 UITableView。都是进详情才创建/重建，不会跨页面残留。
static UIView *RBDetailsScopeForView(UIView *view) {
    UIView *v = view;
    while (v) {
        if ([NSStringFromClass([v class]) isEqualToString:@"PHRecentCallDetailsView"]) return v;
        v = v.superview;
    }
    v = view;
    while (v) {
        if ([v isKindOfClass:[UITableView class]]) return v;
        v = v.superview;
    }
    return view;
}

/// path 是否已被本详情里「另一行还活着的」认领（本行自己领过的不算）。
__attribute__((unused)) static BOOL RBPathClaimedByOther(UIView *scope, NSString *path, UIView *owner) {
    if (!scope || !path.length) return NO;
    NSMutableDictionary *m = objc_getAssociatedObject(scope, kRBPathClaimKey);
    if (![m isKindOfClass:[NSMutableDictionary class]]) return NO;
    NSNumber *cur = m[path];
    if (![cur isKindOfClass:[NSNumber class]]) return NO;
    uintptr_t p = (uintptr_t)[cur unsignedLongLongValue];
    if (p == (uintptr_t)(__bridge void *)owner) return NO;   // 本行自己的
    return RBPointerInTree(scope, p);                          // 别行还在树上
}

/// 认领一条录音归本行所有（已被本行认领则幂等返回 YES）。
static BOOL RBClaimPath(UIView *scope, NSString *path, UIView *owner) {
    if (!scope || !path.length || !owner) return NO;
    NSMutableDictionary *m = objc_getAssociatedObject(scope, kRBPathClaimKey);
    if (![m isKindOfClass:[NSMutableDictionary class]]) {
        m = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(scope, kRBPathClaimKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    uintptr_t selfp = (uintptr_t)(__bridge void *)owner;
    NSNumber *cur = m[path];
    if ([cur isKindOfClass:[NSNumber class]]) {
        uintptr_t p = (uintptr_t)[cur unsignedLongLongValue];
        if (p == selfp) return YES;                 // 本行已领，允许复用
        if (RBPointerInTree(scope, p)) return NO;   // 别行还在，不能抢
    }
    m[path] = @((unsigned long long)selfp);
    return YES;
}

static BOOL RBClaimObject(id details, id obj, UIView *item) {
    if (!details || !obj || !item) return NO;
    NSMutableDictionary *m = objc_getAssociatedObject(details, kRBClaimKey);
    if (![m isKindOfClass:[NSMutableDictionary class]]) {
        m = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(details, kRBClaimKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSString *k = [NSString stringWithFormat:@"%p", obj];
    NSNumber *owner = m[k];
    if ([owner isKindOfClass:[NSNumber class]]) {
        // ★ v0.9.231：这里以前写的是
        //      NSValue *owner = ...; if (owner) return (owner.nonretainedObjectValue == item);
        //   真机崩溃报告（MobilePhone-2026-11-26-0002xx.ips）：
        //      EXC_BAD_ACCESS at 0x20
        //      objc_retain ← RBClaimObject(CACRecPlayback.m:1087) ← RBItemLayout
        //   原因：nonretainedObjectValue 返回的是「裸指针」，ARC 会对这个返回值
        //   做 objc_retainAutoreleasedReturnValue —— 上一轮详情页的行一旦被复用/释放，
        //   存进去的指针就是野的，retain 时读到 isa 立刻段错误。
        //   现在改存 uintptr_t（NSNumber），只做整数比较，永不碰对象内存。
        uintptr_t p = (uintptr_t)[owner unsignedLongLongValue];
        if (p == (uintptr_t)(__bridge void *)item) return YES;
        // 旧主还活着（仍在本详情的视图树里）→ 这通电话真的已经被它认领
        if (RBPointerInTree((UIView *)details, p)) return NO;
        // 旧主已释放：这是残留条目，直接覆盖，避免野指针 + 内存复用误判
    }
    m[k] = @((unsigned long long)(uintptr_t)(__bridge void *)item);
    return YES;
}

/// 这一行对应哪一通电话：item 的 `_callUUID` 去父视图 callOccurrences 里精确匹配
static id RBCallForItemView(UIView *itemView) {
    // ★ v0.9.230：先看这一行自己有没有「本行通话对象」。真机日志里合并详情
    //   两行的 callUUID 完全相同（都是分组头那通），只按 UUID 匹配会把同一份
    //   录音挂到每一行上，所以每行自带的 summary/occurrence 优先级最高。
    for (NSString *k in @[ @"_summary", @"summary", @"_occurrence", @"occurrence",
                           @"_call", @"call", @"_recentCallItem" ]) {
        id v = nil;
        @try { v = [itemView valueForKey:k]; } @catch (NSException *e) {}
        if (!v || [v isKindOfClass:[NSNull class]] || v == itemView) continue;
        id d = RBFirstRespondingValue(v, RBDateKeys());
        if ([d isKindOfClass:[NSDate class]]) {
            if (!RBClaimObject(itemView.superview, v, itemView)) continue;  // 已被别的行认领
            static int rowLog = 0;
            if (rowLog < 12) {
                rowLog++;
                RBLog(@"[Item] 行内对象 %@ date=%@ dur=%@", k, d,
                      RBFirstRespondingValue(v, RBDurationKeys()) ?: @"-");
            }
            return v;
        }
    }

    NSString *uuid = nil;
    @try { uuid = RBStringOf([itemView valueForKey:@"callUUID"]); } @catch (NSException *e) {}
    if (!uuid.length) @try { uuid = RBStringOf([itemView valueForKey:@"UUID"]); } @catch (NSException *e) {}

    UIView *details = itemView.superview;
    // ★ v0.9.228：归纳后 summaries 里是 CHRecentCall 对象（不是 occurrence 字典），
    //   优先按它匹配；只有拿不到时才退回 callOccurrences（原生单通）。
    id occs = nil;
    @try { occs = [details valueForKey:@"summaries"]; } @catch (NSException *e) {}
    if (![occs isKindOfClass:[NSArray class]] || [(NSArray *)occs count] == 0) {
        occs = nil;
        @try { occs = [details valueForKey:@"callOccurrences"]; } @catch (NSException *e) {}
    }
    if (![occs isKindOfClass:[NSArray class]]) occs = nil;

    id exact = nil;
    if (uuid.length && occs) {
        NSArray *keys = RBUUIDKeys();
        for (id o in occs) {
            for (NSString *k in keys) {
                NSString *u = RBStringOf(RBFirstRespondingValue(o, @[ k ]));
                if (u && [u caseInsensitiveCompare:uuid] == NSOrderedSame) { exact = o; break; }
            }
            if (exact) break;
        }
    }

    if (exact && !RBClaimObject(details, exact, itemView)) exact = nil;   // 两行 UUID 相同时退到按序
    NSString *how = exact ? @"UUID" : @"-";

    // 兜底：UUID 键名对不上时，按「第几行 ↔ 第几个 occurrence」取，绝不回退到父视图的同一个 recentCall
    if (!exact && [(NSArray *)occs count] > 0) {
        NSUInteger idx = 0;
        for (UIView *v in details.subviews) {
            if (v == itemView) break;
            if ([v isKindOfClass:NSClassFromString(@"PHRecentCallDetailsItemView")]) idx++;
        }
        if (idx < [occs count]) { exact = occs[idx]; how = @"按序"; }
    }

    static int logged = 0;
    if (logged < 10) {
        logged++;
        id sample = [occs count] ? [occs firstObject] : nil;
        NSString *keys = @"-", *desc = @"-";
        if ([sample isKindOfClass:[NSDictionary class]]) {
            keys = [[(NSDictionary *)sample allKeys] componentsJoinedByString:@","];
            desc = [[sample description] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
            if (desc.length > 500) desc = [[desc substringToIndex:500] stringByAppendingString:@"…"];
        }
        NSString *d0 = @"-";
        @try { d0 = [[RBFirstRespondingValue(sample, RBDateKeys()) description] copy]; } @catch (NSException *e) {}
        RBLog(@"[Item] uuid=%@ occs=%lu 命中=%@ 方式=%@ sample.class=%@ keys=[%@] date=%@ desc=%@",
              uuid ?: @"(nil)", (unsigned long)[occs count],
              exact ? NSStringFromClass([exact class]) : @"(未命中)", how,
              sample ? NSStringFromClass([sample class]) : @"(nil)", keys, d0 ?: @"-", desc);
    }
    return exact;
}

#pragma mark - 来电/去电彩色 tag

typedef NS_ENUM(NSInteger, RBDirection) {
    RBDirectionUnknown = 0,
    RBDirectionIncoming,
    RBDirectionOutgoing,
    RBDirectionMissed,
    RBDirectionDeclined,
};

static NSArray<NSString *> *RBTypeKeys(void) {
    // ★ v0.9.241：这里以前把 `callType` 放在第一位，是方向判反的根因。
    //   CHRecentCall.callType 是「业务类型」（1=电话 2=FaceTime 音频 3=FaceTime 视频），
    //   不是方向；映射表把 1 当「来电」，于是**所有普通电话都被标成来电**——
    //   用户截图里 15:44 拨 10086 未接通，被画成蓝色「来电 已通话」就是这个。
    //   方向只认 originated / callCategory，绝不碰 callType。
    return @[ @"callOccurrenceType", @"kCHCallOccurrenceTypeKey",
              @"kCHRecentCallTypeKey", @"callCategory" ];
}

/// 安全读 BOOL（KVC 取不到就返回 NO，不抛异常）
static BOOL RBReadBoolValue(id obj, NSString *key, BOOL *out) {
    if (!obj || !key.length) return NO;
    id v = nil;
    @try { v = [obj valueForKey:key]; } @catch (NSException *e) { return NO; }
    if (![v isKindOfClass:[NSNumber class]]) return NO;
    if (out) *out = [(NSNumber *)v boolValue];
    return YES;
}

static RBDirection RBDirectionOfTypeValue(id v) {
    if (!v || [v isKindOfClass:[NSNull class]]) return RBDirectionUnknown;
    if ([v isKindOfClass:[NSString class]]) {
        NSString *s = [(NSString *)v lowercaseString];
        if ([s containsString:@"out"] || [s containsString:@"去电"] || [s containsString:@"拨出"]) return RBDirectionOutgoing;
        if ([s containsString:@"miss"] || [s containsString:@"未接"]) return RBDirectionMissed;
        if ([s containsString:@"declin"] || [s containsString:@"cancel"] || [s containsString:@"取消"]) return RBDirectionDeclined;
        if ([s containsString:@"in"] || [s containsString:@"来电"]) return RBDirectionIncoming;
        return RBDirectionUnknown;
    }
    NSInteger n = [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : -1;
    // CHRecentCallType / CHCallOccurrenceType：
    // 1=来电 2=去电 3=未接 4=已取消
    switch (n) {
        case 1: return RBDirectionIncoming;
        case 2: return RBDirectionOutgoing;
        case 3: return RBDirectionMissed;
        case 4: return RBDirectionDeclined;
        default: break;
    }
    return RBDirectionUnknown;
}

static RBDirection RBDirectionOfCall(id call) {
    if (!call) return RBDirectionUnknown;

    // ① 最可靠：originated（CHRecentCall 真实字段，对应数据库 ZORIGINATED）。
    //    TUCall 一侧叫 isOutgoing / outgoing，三个都试。
    BOOL out = NO, got = NO;
    // ★ v0.9.242：CHRecentCall 真正暴露的是 `mobileOriginated`（KVC
    //   `originated` 在真机上会抛「未定义键」被吞掉），先读它。
    got = RBReadBoolValue(call, @"mobileOriginated", &out);
    if (!got) got = RBReadBoolValue(call, @"originated", &out);
    if (!got) got = RBReadBoolValue(call, @"isOutgoing", &out);
    if (!got) got = RBReadBoolValue(call, @"outgoing", &out);

    if (got) {
        BOOL answered = YES, aGot = NO;
        aGot = RBReadBoolValue(call, @"answered", &answered);
        if (!aGot) aGot = RBReadBoolValue(call, @"hasConnected", &answered);

        // ★ v0.9.242：真机 CHRecentCall 在「呼出且已接通」时 answered 仍可能是 0，
        //   只看 answered 会把所有打通的电话都判成「已取消」，彩色 tag 直接消失。
        //   时长 > 0.5s 一定是接通了。
        if (aGot && !answered) {
            id dv = nil;
            @try { dv = [call valueForKey:@"duration"]; } @catch (NSException *e) {}
            if ([dv respondsToSelector:@selector(doubleValue)] && [dv doubleValue] > 0.5)
                answered = YES;
        }
        if (!out) {
            // 来电：没接通 = 未接（原生文案「未接来电」，不加彩色 tag）
            if (aGot && !answered) return RBDirectionMissed;
            return RBDirectionIncoming;
        }
        // 呼出：未接通 = 已取消，同样交给原生文案，不加彩色 tag
        if (aGot && !answered) return RBDirectionDeclined;
        return RBDirectionOutgoing;
    }

    // ② occurrence 字典 / 类型枚举
    id v = RBFirstRespondingValue(call, RBTypeKeys());
    RBDirection d = RBDirectionOfTypeValue(v);
    if (d != RBDirectionUnknown) return d;

    // ③ 分组通话：看 callOccurrences 里有没有方向信息
    id occs = nil;
    @try { occs = [call valueForKey:@"callOccurrences"]; } @catch (NSException *e) {}
    if ([occs isKindOfClass:[NSArray class]] && [(NSArray *)occs count]) {
        for (id occ in (NSArray *)occs) {
            d = RBDirectionOfTypeValue(RBFirstRespondingValue(occ, RBTypeKeys()));
            if (d != RBDirectionUnknown) return d;
        }
    }
    return RBDirectionUnknown;
}

/// 在详情卡这一行里找「今天 20:24 / 昨天 18:52」这类日期标签。
static UILabel *RBFindDateLabel(UIView *root, UIView *itemView) {
    if (!root) return nil;
    if ([root isKindOfClass:[UILabel class]] && root.tag != 0xCA7B) {
        UILabel *l = (UILabel *)root;
        NSString *t = l.text;
        if (t.length &&
            ([t containsString:@"今天"] || [t containsString:@"昨天"] ||
             [t containsString:@"星期"] || [t containsString:@"上午"] ||
             [t containsString:@"下午"] || [t containsString:@":"])) {
            CGRect r = [l convertRect:l.bounds toView:itemView];
            if (CGRectGetMidY(r) < CGRectGetHeight(itemView.bounds) * 0.62) return l;
        }
    }
    for (UIView *v in root.subviews) {
        UILabel *l = RBFindDateLabel(v, itemView);
        if (l) return l;
    }
    return nil;
}

static UILabel *RBTypeTagLabel(UIView *itemView) {
    for (UIView *v in itemView.subviews) {
        if (v.tag == 0xCA7A && [v isKindOfClass:[UILabel class]]) return (UILabel *)v;
    }
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.tag = 0xCA7A;
    l.font = [UIFont systemFontOfSize:9 weight:UIFontWeightSemibold];
    l.textColor = [UIColor whiteColor];
    l.textAlignment = NSTextAlignmentCenter;
    l.layer.cornerRadius = 3.0;
    l.clipsToBounds = YES;
    l.userInteractionEnabled = NO;
    [itemView addSubview:l];
    return l;
}

/// 方向字段全拿不到时的兜底：扫描这行已有的原生 label，
/// 找「去电/来电/未接/已取消」这类方向文案。有些 iOS 版本 itemView 拿到的
/// call 对象不暴露 isOutgoing / callType，但原生 label 已经写好了方向，
/// 读它就能确定 tag 颜色（绿=去电 / 蓝=来电）。
static RBDirection RBDirectionFromNativeLabels(UIView *view) {
    if (!view) return RBDirectionUnknown;
    for (UIView *sub in view.subviews) {
        if (sub.tag == 0xCA7A || sub.tag == 0xCA7B) continue;   // 跳过我们自己画的 tag / 时长
        if ([sub isKindOfClass:[UILabel class]]) {
            NSString *t = ((UILabel *)sub).text;
            if (!t.length) continue;
            if ([t containsString:@"去电"] || [t containsString:@"拨出"] || [t containsString:@"呼出"])
                return RBDirectionOutgoing;
            if ([t containsString:@"未接"]) return RBDirectionMissed;
            if ([t containsString:@"已取消"] || [t containsString:@"拒接"]) return RBDirectionDeclined;
            if ([t containsString:@"来电"] || [t containsString:@"呼入"]) return RBDirectionIncoming;
        }
        RBDirection d = RBDirectionFromNativeLabels(sub);
        if (d != RBDirectionUnknown) return d;
    }
    return RBDirectionUnknown;
}

/// 原生状态文案（去电/来电/已取消通话）。我们显示自己的彩色 tag 时把它藏掉，
/// 避免同一行出现「去电 去电」两份；tag 不显示的行再还原回去。
static void RBSetNativeStatusHidden(UIView *itemView, BOOL hidden) {
    @try {
        id sl = [itemView valueForKey:@"_statusLabel"];
        if ([sl isKindOfClass:[UILabel class]]) ((UILabel *)sl).hidden = hidden;
    } @catch (NSException *e) {}
}

/// 列表行里找「联系人名字」label：字号大、位置靠左。
static UILabel *RBTypeTagPrimaryLabel(UIView *root) {
    UILabel *best = nil;
    CGFloat bestScore = -1e18;
    for (UIView *v in root.subviews) {
        if ([v isKindOfClass:[UILabel class]] && v.tag != 0xCA7A && v.tag != 0xCA7B) {
            UILabel *l = (UILabel *)v;
            NSString *t = l.text ?: l.attributedText.string;
            if (t.length) {
                CGRect r = [l convertRect:l.bounds toView:root];
                CGFloat sc = l.font.pointSize * 10.0 - CGRectGetMinX(r);
                if (sc > bestScore) { bestScore = sc; best = l; }
            }
        }
        UILabel *sub = RBTypeTagPrimaryLabel(v);
        if (sub) {
            CGRect r = [sub convertRect:sub.bounds toView:root];
            CGFloat sc = sub.font.pointSize * 10.0 - CGRectGetMinX(r);
            if (sc > bestScore) { bestScore = sc; best = sub; }
        }
    }
    return best;
}

static void RBUpdateTypeTagIn(UIView *itemView, id call, NSDictionary *dbRec, BOOL compact) {
    UILabel *tag = RBTypeTagLabel(itemView);
    RBDirection d = RBDirectionOfCall(call);
    // ★ v0.9.244：详情里的「数据库独有行」没有 CHRecentCall，方向只能靠
    //   这一行的 DB 状态：2=去电已接通 4=来电已接通 8=未接 16=已取消。
    //   以前这类行走「读原生 label」兜底，一旦原生文案还没布局就整行没 tag。
    if (d == RBDirectionUnknown && [dbRec isKindOfClass:[NSDictionary class]]) {
        NSInteger st = [dbRec[@"status"] integerValue];
        if (st == 2) d = RBDirectionOutgoing;
        else if (st == 4) d = RBDirectionIncoming;
        else if (st == 8) d = RBDirectionMissed;
        else if (st == 16) d = RBDirectionDeclined;
    }
    if (d == RBDirectionUnknown) {
        // 兜底：call 对象不暴露方向字段时，从这行原生 label（“去电/来电…”）读
        d = RBDirectionFromNativeLabels(itemView);
    }
    if (d == RBDirectionUnknown) {
        tag.hidden = YES;
        RBSetNativeStatusHidden(itemView, NO);
        for (NSString *k in @[ @"_callTypeIconView", @"_callTypeImageView", @"_typeIconView" ]) {
            UIView *v = nil;
            @try { v = [itemView valueForKey:k]; } @catch (NSException *e) {}
            if ([v isKindOfClass:[UIView class]]) v.hidden = NO;
        }
        return;
    }

    NSString *text = nil;
    UIColor *bg = nil;
    switch (d) {
        case RBDirectionOutgoing: text = @"去电"; bg = [UIColor systemGreenColor]; break;
        case RBDirectionIncoming: text = @"来电"; bg = [UIColor systemBlueColor]; break;
        case RBDirectionMissed:
            // 0.9.279：未接也给 tag（红），不再让原生「未接来电」和 23:13 叠在一行
            text = @"未接来电"; bg = [UIColor systemRedColor]; break;
        case RBDirectionDeclined:
            // 「已取消通话」5 个字会把左列撑爆，用「已取消」（灰）
            text = @"已取消"; bg = [UIColor systemGrayColor]; break;
        default: tag.hidden = YES; RBSetNativeStatusHidden(itemView, NO); return;
    }

    // ★ v0.9.245：用户要的是「白字绿底」的去电 tag。0.9.242 为了躲原生文案
    //   把 tag 整块藏掉，结果 tag 直接消失（「去电的 tag 白色绿底不见了」）。
    //   现在反过来：tag 照常显示，把原生同义文案藏掉，既不重复也不重叠。
    tag.hidden = NO;
    RBSetNativeStatusHidden(itemView, YES);
    tag.text = text;
    tag.backgroundColor = bg;
    CGSize ts = [text sizeWithAttributes:@{ NSFontAttributeName: tag.font }];
    CGFloat w = ceil(ts.width) + 8.0, h = 16.0;

    CGFloat x = 96.0, y = 6.0;
    UILabel *date = compact ? nil : RBFindDateLabel(itemView, itemView);
    if (compact) {
        // 列表行：tag 紧跟名字，纵向与名字居中
        UILabel *name = RBTypeTagPrimaryLabel(itemView);
        if (name) {
            CGRect r = [name convertRect:name.bounds toView:itemView];
            x = CGRectGetMaxX(r) + 6.0;
            y = CGRectGetMidY(r) - h / 2.0;
        } else {
            x = 12.0;
            y = 6.0;
        }
        CGFloat maxX = CGRectGetWidth(itemView.bounds) - w - 8.0;
        if (x > maxX) x = MAX(8.0, maxX);
    } else if (date) {
        CGRect r = [date convertRect:date.bounds toView:itemView];
        // 原生日期 label 的 frame 常常是整行宽，按文字实际宽度算 tag 位置，
        // 否则 tag 会被推到很靠右的地方。
        UIFont *df = date.font ?: [UIFont systemFontOfSize:12];
        NSString *dtext = date.text ?: date.attributedText.string;
        CGFloat tw = [dtext sizeWithAttributes:@{ NSFontAttributeName: df }].width;
        CGFloat tx = CGRectGetMinX(r);
        if (date.textAlignment == NSTextAlignmentCenter)
            tx += (CGRectGetWidth(r) - tw) / 2.0;
        else if (date.textAlignment == NSTextAlignmentRight)
            tx += CGRectGetWidth(r) - tw;
        x = tx + tw + 5.0;
        y = CGRectGetMidY(r) - h / 2.0;
    }

    // 不压到右侧播放器（列表行没有播放条，跳过）
    if (!compact) {
        CGFloat playerX = floor(CGRectGetWidth(itemView.bounds) * 0.52);
        if (x + w > playerX - 4.0) x = MAX(8.0, playerX - 4.0 - w);
    }
    if (x + w > CGRectGetWidth(itemView.bounds) - 8.0)
        x = MAX(8.0, CGRectGetWidth(itemView.bounds) - 8.0 - w);

    tag.frame = CGRectMake(round(x), round(y), w, h);

    // 原生那把小电话图标和 tag 重复，能拿到就藏掉
    for (NSString *k in @[ @"_callTypeIconView", @"_callTypeImageView", @"_typeIconView" ]) {
        UIView *v = nil;
        @try { v = [itemView valueForKey:k]; } @catch (NSException *e) {}
        if ([v isKindOfClass:[UIView class]] && v != tag) v.hidden = YES;
    }
}

static void RBUpdateTypeTag(UIView *itemView, id call, NSDictionary *dbRec) {
    RBUpdateTypeTagIn(itemView, call, dbRec, NO);
}

static const void *kRBDurKey  = &kRBDurKey;
static const void *kRBPathKey = &kRBPathKey;
static const void *kRBDurInfoKey = &kRBDurInfoKey;   // 通话记录库里的时长（没录音时兜底）
static const void *kRBDbTriedKey = &kRBDbTriedKey;   // 这一行查过库了（失败也不再重复查）
static const void *kRBDurTriedKey = &kRBDurTriedKey; // 这一行读过音频文件了（失败也不再读）

/// 微信 VoIP 通话系统不下发 duration，原生那一行「时长」是空的。
/// 这些行都有录音文件，用文件实际时长兜底（AVAudioPlayer 读头，结果缓存在 item 上）。
static double RBAudioDurationAtPath(NSString *path) {
    if (!path.length) return 0;
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) return 0;
    NSError *err = nil;
    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]
                                                             error:&err];
    if (!p) return 0;
    double s = p.duration;
    return (s > 0 && isfinite(s)) ? s : 0;
}

static NSString *RBDurationText(double sec) {
    if (sec <= 0) return nil;
    NSInteger s = (NSInteger)llround(sec);
    if (s < 60) return [NSString stringWithFormat:@"%ld秒钟", (long)s];
    return [NSString stringWithFormat:@"%ld分%ld秒", (long)(s / 60), (long)(s % 60)];
}

/// 原生给的是「4秒钟 / 1分20秒」这类真实时长；微信 VoIP 行常是空、空格、或 "0:00" 占位，
/// 这些都要用录音文件时长替换掉。
static BOOL RBTextLooksLikeDuration(NSString *t) {
    if (!t.length) return NO;
    NSString *s0 = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!s0.length) return NO;
    if ([s0 isEqualToString:@"0:00"] || [s0 isEqualToString:@"00:00"]) return NO;
    if ([s0 containsString:@"秒"] || [s0 containsString:@"分"]) return YES;
    return NO;
}

/// ★ v0.9.298：微信 VoIP 那几行的 `durationAndDataText` 是空串，原生
///   `addDurationAndDataSubview` 直接不建 `_durationAndDataLabel`，
///   于是左列「时间 / 方向 / 时长」的第三行整块缺失 —— 用户看到的就是
///   「来电下面空着，没有时长」。原生 label 不存在时自己补一个，位置字号照原生来。
static UILabel *RBDurationLabel(UIView *item, BOOL create) {
    UILabel *native = nil;
    @try { native = [item valueForKey:@"durationAndDataLabel"]; } @catch (NSException *e) {}
    UILabel *mine = nil;
    for (UIView *v in item.subviews) {
        if (v.tag == 0xCA7B && [v isKindOfClass:[UILabel class]]) { mine = (UILabel *)v; break; }
    }
    if (native) {
        if (mine) mine.hidden = YES;      // 原生有，就别再显示我们自己那份
        return native;
    }
    if (mine || !create) return mine;
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(0, 38.0, 60.0, 13.0)];
    l.tag = 0xCA7B;
    l.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightRegular];
    l.textColor = [UIColor secondaryLabelColor];
    l.textAlignment = NSTextAlignmentLeft;
    l.numberOfLines = 1;
    l.userInteractionEnabled = NO;
    l.backgroundColor = [UIColor clearColor];
    [item addSubview:l];
    return l;
}

static void RBEnsureItemDuration(UIView *item, NSString *path, double fallbackSec) {
    UILabel *d = RBDurationLabel(item, YES);
    if (!d) return;
    NSString *cur = d.text.length ? d.text : d.attributedText.string;
    if (RBTextLooksLikeDuration(cur)) return;     // 原生的真实时长优先

    NSNumber *cached = objc_getAssociatedObject(item, kRBDurKey);
    double sec = cached ? cached.doubleValue : 0;
    BOOL tried = objc_getAssociatedObject(item, kRBDurTriedKey) != nil;
    if (sec <= 0 && !tried && path.length) {
        sec = RBAudioDurationAtPath(path);
        // 读不到也记一笔，避免每次 layout 都重新开一次音频文件
        objc_setAssociatedObject(item, kRBDurKey, @(sec > 0 ? sec : -1),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(item, kRBDurTriedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (sec < 0) sec = 0;
    // ★ v0.9.297：没有录音文件（被删 / 名字对不上 / 本来就没录）时，
    //   用通话记录库里的真实时长兜底。微信来电原生 ZDURATION 常是 0，
    //   详情里那一行以前就永远是空的。
    if (sec <= 0 && fallbackSec > 0.5) sec = fallbackSec;
    NSString *txt = RBDurationText(sec);
    static int dbg = 0;
    if (dbg < 6) {
        dbg++;
        RBLog(@"[dur] 原生='%@' path=%@ 文件=%.1fs -> %@", cur ?: @"(nil)",
              path.lastPathComponent, sec, txt ?: @"(空)");
    }
    if (!txt) return;
    d.attributedText = nil;
    d.text = txt;
    d.hidden = NO;
    d.alpha = 1.0;
}

/// 分享按钮移到最左后，原生「9秒钟」如果也在 x=0 就会被压住，帮它让开。
__attribute__((unused))
static void RBAvoidNativeDurationOverlap(UIView *root, UIView *itemView) {
    for (UIView *v in root.subviews) {
        if ([v isKindOfClass:[UILabel class]] && v.tag != 0xCA7A && v.tag != 0xCA7B) {
            UILabel *l = (UILabel *)v;
            NSString *t = l.text ?: l.attributedText.string;
            if ([t containsString:@"秒"] || [t containsString:@"分钟"]) {
                CGRect r = [l convertRect:l.bounds toView:itemView];
                if (CGRectGetMinX(r) < 50.0) {
                    CGRect f = l.frame;
                    f.origin.x += (52.0 - CGRectGetMinX(r));
                    l.frame = f;
                }
                return;
            }
        }
        RBAvoidNativeDurationOverlap(v, itemView);
    }
}

#pragma mark - 挂到每一行

static void RBConfigureItemView(UIView *itemView) {
    id call = RBCallForItemView(itemView);

    // ★ v0.9.242：详情里「数据库独有的老记录」没有 CHRecentCall 对象，
    //   按 itemView.callUUID 取回 DB 记录（date/duration/number），
    //   行内播放条才能照常按时间窗匹配到录音。
    NSDictionary *dbRec = nil;
    NSString *rowUUID = nil;
    @try { rowUUID = RBStringOf([itemView valueForKey:@"callUUID"]); } @catch (NSException *e) {}
    if (rowUUID.length) dbRec = CACMRRecordForUUID(rowUUID);

    // 只有详情区里确实只有一行时，才允许退到父视图的 recentCall；
    // 多行共用同一个 recentCall 会让每一行都显示同一条录音（实测踩过）。
    if (!call && !dbRec) {
        NSUInteger rows = 0;
        for (UIView *v in itemView.superview.subviews)
            if ([v isKindOfClass:NSClassFromString(@"PHRecentCallDetailsItemView")]) rows++;
        if (rows <= 1) {
            @try { call = [itemView.superview valueForKey:@"recentCall"]; } @catch (NSException *e) {}
        }
    }

    // ★ v0.9.297：详情里只有一通电话时不会走合并，拿不到 occurrence uuid →
    //   dbRec 为 nil。微信 VoIP 的原生 CHRecentCall 不带时长，那一行就是空的。
    //   这里按「时间 + 号码」补查一次库（每行只查一次，失败也标记）。
    if (!dbRec && !objc_getAssociatedObject(itemView, kRBDbTriedKey)) {
        objc_setAssociatedObject(itemView, kRBDbTriedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (call) {
            @try { dbRec = CACMRRecordForCall(call); } @catch (NSException *e) {}
        }
    }

    // ★ v0.9.235：无论有没有录音，都按通话方向给这一行加彩色 tag：
    //   去电=绿色，来电=蓝色，未接/已取消=灰色。没有录音时只保留原生记录。
    @try { RBUpdateTypeTag(itemView, call, dbRec); } @catch (NSException *e) {}
    // v0.9.239：分享按钮已移到右侧播放器组，原生时长不再需要让位
    (void)0;

    NSString *path = nil;
    NSDictionary *info = nil;
    double durInfo = 0;
    if (call || dbRec) {
        // v0.9.244：DB 记录就是这一行自己的数据（uuid 一一对应），
        // 时间/时长优先用它；拿不到才退回 CHRecentCall。
        info = dbRec ?: RBCallInfoFromObject(call);
        // occurrence 是字典、时间取不到时，退回这一行自己的 date
        if (![info[@"date"] isKindOfClass:[NSDate class]]) {
            id d = RBFirstRespondingValue(itemView, RBDateKeys());
            if ([d isKindOfClass:[NSDate class]]) {
                NSMutableDictionary *m = [info mutableCopy];
                m[@"date"] = d;
                info = m;
            }
        }
        // ★ v0.9.227：合并后的详情里「未接来电」行（时长 0）不能挂播放条。
        //   否则时间窗兜底会把同号码接通那通的录音匹配过来，三行看起来一模一样。
        // 0.9.227 用「已经布局出来的行数」判断，首行配置时其它行还没加进来，
        // 于是未接来电（时长 0）也被挂上播放条。这里改看数据源条数。
        NSUInteger detailRows = 0;
        id sums = nil;
        @try { sums = [itemView.superview valueForKey:@"summaries"]; } @catch (NSException *e) {}
        if ([sums isKindOfClass:[NSArray class]]) detailRows = [(NSArray *)sums count];
        if (detailRows <= 1) {
            @try { sums = [itemView.superview valueForKey:@"callOccurrences"]; } @catch (NSException *e) {}
            if ([sums isKindOfClass:[NSArray class]]) detailRows = [(NSArray *)sums count];
        }
        double durSec = [info[@"duration"] doubleValue];
        durInfo = durSec;
        // ★ v0.9.297：微信来电的原生记录 ZDURATION 常为 0，但 ZANSWERED=1（接通了）。
        //   以前一律当「未接来电」跳过 → 那一行既没有播放条也没有时长。
        NSInteger st = [info[@"status"] integerValue];
        BOOL answered = (st == 2 || st == 4);
        if (detailRows > 1 && durSec <= 0.5 && !answered) {
            static int missRows = 0;
            if (missRows < 8) {
                missRows++;
                RBLog(@"[Item] 未接来电行不挂播放条 date=%@ dur=%.1f", info[@"date"], durSec);
            }
        } else {
            path = RBFindRecordingPath(info, itemView, itemView);
        }
    }

    // 索引里有、文件被删了：按「没有录音」处理，只保留原生记录。
    if (path.length && ![[NSFileManager defaultManager] fileExistsAtPath:path]) path = nil;

    if ((call || dbRec) && !path) {
        static int missLog = 0;
        if (missLog < 8) {
            missLog++;
            NSDictionary *logInfo = call ? RBCallInfoFromObject(call) : dbRec;
            RBLog(@"[Item] 有通话但无录音匹配 date=%@ dur=%@ num=%@",
                  logInfo[@"date"], logInfo[@"duration"], logInfo[@"number"]);
        }
    }

    // ★ v0.9.241：时间只认「这一行自己被 uuid 匹配到的那一通」（call 就是
    //   RBCallForItemView 的精确结果）。以前从父视图的 _recentCall 取，
    //   同一个分组里所有行都会显示同一时间，用户看到的「对不上」就是这个。
    NSDate *rowDate = nil;
    if ([dbRec[@"date"] isKindOfClass:[NSDate class]]) rowDate = dbRec[@"date"];
    id dv0 = RBFirstRespondingValue(call, RBDateKeys());
    if ([dv0 isKindOfClass:[NSDate class]]) rowDate = dv0;
    if (!rowDate) {
        id dv1 = RBFirstRespondingValue(itemView, RBDateKeys());
        if ([dv1 isKindOfClass:[NSDate class]]) rowDate = dv1;
    }
    NSString *stamp = RBStampTextOfDate(rowDate);

    objc_setAssociatedObject(itemView, kRBPathKey, path, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(itemView, kRBDurInfoKey, @(durInfo),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try { RBEnsureItemDuration(itemView, path, durInfo); } @catch (NSException *e) {}

    CACRecMiniBar *bar = objc_getAssociatedObject(itemView, kRBMiniKey);
    if (!path) {
        if (bar) {
            [bar stopPlayback];
            [bar removeFromSuperview];
            objc_setAssociatedObject(itemView, kRBMiniKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (bar && [bar.path isEqualToString:path]) {
        bar.stampText = stamp;   // 复用已有播放条也要把时间刷成本行的
        CGFloat hh = CGRectGetHeight(itemView.bounds);
        if (fabs(CGRectGetHeight(bar.frame) - hh) > 0.5 ||
            fabs(CGRectGetWidth(bar.frame) - CGRectGetWidth(itemView.bounds)) > 0.5) {
            bar.frame = CGRectMake(0, 0, CGRectGetWidth(itemView.bounds), hh);
        }
        // ★ v0.9.246：系统重建详情行子视图时会把我们的播放条一起摘掉，
        //   但关联对象还留着。以前这里直接 return → 条永远回不来，
        //   用户看到的就是「同一行有时有录音、有时没有」。
        if (bar.superview != itemView) {
            [bar removeFromSuperview];
            CGFloat h2 = CGRectGetHeight(itemView.bounds);
            bar.frame = CGRectMake(0, 0, CGRectGetWidth(itemView.bounds), h2);
            bar.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                   UIViewAutoresizingFlexibleHeight;
            [itemView addSubview:bar];
            RBLog(@"播放条重新挂回 %@", path.lastPathComponent);
        }
        return;
    }
    if (bar) { [bar stopPlayback]; [bar removeFromSuperview]; }

    CACRecMiniBar *nb = [[CACRecMiniBar alloc] initWithPath:path];
    nb.stampText = stamp;
    CGFloat h = CGRectGetHeight(itemView.bounds);
    // ★ 0.9.276：左列已被我们接管成「时间/去电/时长」竖排，播放条必须整行铺满，
    //   起点由内部 layoutSubviews 的 playerX 决定（66pt），不能再贴 item 底部。
    nb.frame = CGRectMake(0, 0, CGRectGetWidth(itemView.bounds), h);
    nb.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [itemView addSubview:nb];
    objc_setAssociatedObject(itemView, kRBMiniKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    RBLog(@"✅ 行内播放条 %@ 行宽=%.0f", path.lastPathComponent, CGRectGetWidth(itemView.bounds));
}

/// ★ v0.9.259：`PHRecentCallDetailsItemView` 实测只有 14pt 高，而播放条 26pt 垂在它下面。
///   超出父视图 bounds 的那 16pt，UIKit 的命中测试根本不会进来 —— 用户看到条在那儿，
///   手指按上去却没反应，这才是「播放键老是点不到」的真正原因（不只是按钮小）。
///   这里在 item 上补一层兜底：super 没命中时，把落在播放条可见区域内的点转给播放条。
#pragma mark - 按日期分组（详情列表，0.9.269）

// 原生行距 30.333、行高 14.333 是固定的；日期标题只能在两组之间**插一段**，
// 因此整块视图必须长高（每多一天 +34pt），再让外层自适应 cell 重新量高。
static const CGFloat kDGItemH     = 52.0;   // 行本身高度（左列三行：时间/方向/时长）
static const CGFloat kDGRowPitch  = 56.0;   // 行与行之间（含 4pt 呼吸）
static const CGFloat kDGTopPad    = 50.0;     // 原生给第一组标题预留的高度
static const CGFloat kDGHeaderH   = 50.0;     // 卡片内标题区（日期 + 今天 星期六）
static const CGFloat kDGBottomPad = 14.0;
static const CGFloat kDGCardInset = 8.0;      // 卡片到内容区左右边距
static const CGFloat kDGCardGap   = 12.0;     // 卡片之间露出的灰底
static const CGFloat kDGCardRadius = 12.0;
static const CGFloat kDGRowInset  = 12.0;     // 记录行在卡片内再缩进
static const CGFloat kDGCardBottom = 4.0;
static const NSInteger kDGTagHeader = 0xCA7C;
static const NSInteger kDGTagCard   = 0xCA7D;
/// 增高失败（约束没压住原生）就不再做分组偏移，保证页面永远不被裁切
static BOOL gDGNoGrowth = NO;

static NSDateComponents *RBDGDayParts(NSDate *d) {
    if (!d) return nil;
    return [[NSCalendar currentCalendar] components:(NSCalendarUnitYear | NSCalendarUnitMonth |
                                                      NSCalendarUnitDay | NSCalendarUnitWeekday) fromDate:d];
}

static NSString *RBDGDayKey(NSDate *d) {
    NSDateComponents *c = RBDGDayParts(d);
    if (!c) return nil;
    return [NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)c.year, (long)c.month, (long)c.day];
}

static NSString *RBDGDateText(NSDate *d) {
    NSDateComponents *c = RBDGDayParts(d);
    return c ? [NSString stringWithFormat:@"%ld年%ld月%ld日", (long)c.year, (long)c.month, (long)c.day] : @"";
}

static NSString *RBDGWeekText(NSDate *d) {
    NSDateComponents *c = RBDGDayParts(d);
    if (!c) return @"";
    NSArray *names = @[ @"星期日", @"星期一", @"星期二", @"星期三", @"星期四", @"星期五", @"星期六" ];
    NSInteger w = c.weekday;
    if (w < 1 || w > 7) return @"";
    return names[w - 1];
}

/// 副标题：今天 星期六 / 昨天 星期五 / 星期四
static NSString *RBDGSubText(NSDate *d) {
    NSString *key = RBDGDayKey(d);
    if (!key) return @"";
    NSString *today = RBDGDayKey([NSDate date]);
    NSString *yest = RBDGDayKey([NSDate dateWithTimeIntervalSinceNow:-86400.0]);
    NSString *week = RBDGWeekText(d);
    if ([key isEqualToString:today]) return [NSString stringWithFormat:@"今天 %@", week];
    if ([key isEqualToString:yest])  return [NSString stringWithFormat:@"昨天 %@", week];
    return week;
}

/// 两行居中：第一行日期、第二行「今天 星期六」
static void RBDGStyleHeader(UILabel *lab, NSDate *date) {
    NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
    ps.alignment = NSTextAlignmentCenter;
    ps.lineSpacing = 2.0;
    NSMutableAttributedString *as =
        [[NSMutableAttributedString alloc] initWithString:RBDGDateText(date) attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:16.5 weight:UIFontWeightSemibold],
            NSForegroundColorAttributeName: [UIColor labelColor],
            NSParagraphStyleAttributeName: ps
        }];
    NSString *sub = RBDGSubText(date);
    if (sub.length) {
        [as appendAttributedString:[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:sub]
                                                                   attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular],
            NSForegroundColorAttributeName: [UIColor secondaryLabelColor],
            NSParagraphStyleAttributeName: ps
        }]];
    }
    lab.attributedText = as;
    lab.numberOfLines = 2;
    lab.textAlignment = NSTextAlignmentCenter;
    lab.tag = kDGTagHeader;
}

/// 这一行自己的通话时间：优先查我们自己的数据库（uuid 一一对应），退回 KVC 日期键
static NSDate *RBDGRowDate(UIView *item) {
    NSString *uuid = nil;
    @try { uuid = [item valueForKey:@"callUUID"]; } @catch (NSException *e) {}
    if ([uuid isKindOfClass:[NSString class]] && uuid.length) {
        NSDictionary *rec = CACMRRecordForUUID(uuid);
        id d = rec[@"date"];
        if ([d isKindOfClass:[NSDate class]]) return d;
    }
    id kd = RBFirstRespondingValue(item, RBDateKeys());
    if ([kd isKindOfClass:[NSDate class]]) return kd;
    return nil;
}

static void RBDGApply(UIView *details) {
    if (!details) return;
    static BOOL busy = NO;
    if (busy) return;
    busy = YES;
    @try {
        // 整块底色换成系统分组灰，白卡片才浮得出来（设计稿：卡片之间露灰）
        UIColor *dgGray = [UIColor systemGroupedBackgroundColor];
        details.backgroundColor = dgGray;

        // ★ v0.9.301：截图里中间白卡左右那两条「小白条」不是卡片，是原生承载详情的
        //   UITableViewCell / contentView 的白底 —— details 只有 372pt，cell 有 412pt，
        //   左右各 20pt 的白底从 details 两侧漏出来。把这一格连 contentView 一起刷成
        //   和系统分组灰同色，白条就消失；只处理 details 的祖先 cell，不碰别的 cell。
        @try {
            UITableViewCell *host = nil;
            for (UIView *q = details.superview; q; q = q.superview) {
                if ([q isKindOfClass:[UITableViewCell class]]) { host = (UITableViewCell *)q; break; }
            }
            if (host) {
                host.backgroundColor = dgGray;
                host.contentView.backgroundColor = dgGray;
            }
        } @catch (NSException *e) {}

        // 原生结构：UILabel(日期) 和 PHRecentCallDetailsItemView **交替**出现。
        // 日期标签每行一个，但原生全堆在 (0,22) —— 这就是用户看到的“重叠”。
        NSMutableArray *items = [NSMutableArray array];
        NSMutableArray *labels = [NSMutableArray array];
        UILabel *pending = nil;
        for (UIView *v in details.subviews) {
            if ([v isKindOfClass:[UILabel class]]) { pending = (UILabel *)v; continue; }
            if ([NSStringFromClass([v class]) isEqualToString:@"PHRecentCallDetailsItemView"]) {
                [items addObject:v];
                [labels addObject:(pending ?: (id)[NSNull null])];
                pending = nil;
            }
        }
        NSUInteger n = items.count;
        if (n == 0) return;

        NSMutableArray *dates = [NSMutableArray arrayWithCapacity:n];
        NSDate *last = nil;
        for (UIView *it in items) {
            NSDate *d = RBDGRowDate(it);
            if (!d) d = last;
            [dates addObject:(d ?: (id)[NSNull null])];
            if (d) last = d;
        }
        NSDate *next = nil;
        for (NSInteger i = (NSInteger)n - 1; i >= 0; i--) {
            if (![dates[i] isKindOfClass:[NSDate class]]) {
                if (next) dates[i] = next;
            } else {
                next = dates[i];
            }
        }

        CGFloat w = CGRectGetWidth(details.bounds);
        if (w < 100.0) w = 372.0;
        CGFloat cardW = w - kDGCardInset * 2.0;
        if (cardW < 100.0) cardW = 100.0;

        // ① 分组（同一天连续若干行）
        NSMutableArray *gStart = [NSMutableArray array];
        NSMutableArray *gDate  = [NSMutableArray array];
        NSString *prevKey = nil;
        for (NSUInteger i = 0; i < n; i++) {
            NSDate *d = [dates[i] isKindOfClass:[NSDate class]] ? dates[i] : nil;
            NSString *key = RBDGDayKey(d) ?: @"?";
            if (!prevKey || ![key isEqualToString:prevKey]) {
                [gStart addObject:@(i)];
                [gDate addObject:(d ?: (id)[NSNull null])];
                prevKey = key;
            }
        }
        NSUInteger groups = gStart.count;
        if (groups == 0) return;

        // ② 完整排法（一组一张卡）需要的高度
        CGFloat needH = 6.0;
        for (NSUInteger g = 0; g < groups; g++) {
            NSUInteger s0 = [gStart[g] unsignedIntegerValue];
            NSUInteger e0 = (g + 1 < groups) ? [gStart[g + 1] unsignedIntegerValue] : n;
            needH += kDGHeaderH + (CGFloat)(e0 - s0) * kDGRowPitch + kDGCardBottom;
            if (g + 1 < groups) needH += kDGCardGap;
        }
        needH += kDGBottomPad;

        CGFloat oldH = CGRectGetHeight(details.frame);
        BOOL canOffset = !gDGNoGrowth && (oldH + 1.0 >= needH);
        BOOL compact = !canOffset;      // 高度还没到位：全塞一张卡，绝不裁行
        CGFloat compactH = kDGTopPad + (CGFloat)n * kDGRowPitch + kDGCardBottom;

        // ③ 卡片背景（复用，数量按组）
        NSUInteger cardNeed = compact ? 1 : groups;
        NSMutableArray *cards = [NSMutableArray array];
        for (UIView *v in details.subviews) if (v.tag == kDGTagCard) [cards addObject:v];
        for (NSUInteger i = 0; i < cardNeed; i++) {
            UIView *card = nil;
            if (i < cards.count) {
                card = cards[i];
            } else {
                card = [[UIView alloc] initWithFrame:CGRectZero];
                card.tag = kDGTagCard;
                card.userInteractionEnabled = NO;
                card.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
                card.layer.cornerRadius = kDGCardRadius;
                card.layer.cornerCurve = kCACornerCurveContinuous;
                [details insertSubview:card atIndex:0];
                [cards addObject:card];
            }
            card.hidden = NO;
        }
        for (NSUInteger i = cardNeed; i < cards.count; i++) ((UIView *)cards[i]).hidden = YES;

        // ④ 摆位
        CGFloat cardTop = 6.0;
        CGFloat lastRowY = kDGTopPad;
        for (NSUInteger g = 0; g < groups; g++) {
            NSUInteger s0 = [gStart[g] unsignedIntegerValue];
            NSUInteger e0 = (g + 1 < groups) ? [gStart[g + 1] unsignedIntegerValue] : n;
            NSDate *gd = [gDate[g] isKindOfClass:[NSDate class]] ? gDate[g] : nil;

            CGFloat cTop = compact ? 6.0 : cardTop;
            CGFloat cH   = compact ? compactH
                                   : (kDGHeaderH + (CGFloat)(e0 - s0) * kDGRowPitch + kDGCardBottom);
            UIView *card = (g < cards.count) ? cards[g] : nil;
            if (card && !card.hidden) card.frame = CGRectMake(kDGCardInset, cTop, cardW, cH);

            // 标题：每天只留第一行的 label 当组标题
            id labObj = labels[s0];
            UILabel *lab = [labObj isKindOfClass:[UILabel class]] ? labObj : nil;
            if (lab) {
                if (g == 0 || !compact) {
                    RBDGStyleHeader(lab, gd);
                    lab.hidden = NO;
                    lab.frame = CGRectMake(kDGCardInset + kDGRowInset, cTop + 8.0,
                                           cardW - kDGRowInset * 2.0, kDGHeaderH - 12.0);
                } else {
                    lab.hidden = YES;
                }
            }

            for (NSUInteger i = s0; i < e0; i++) {
                UIView *iv = items[i];
                CGFloat ry, ix, iw;
                if (compact) {
                    ry = kDGTopPad + (CGFloat)i * kDGRowPitch;
                    ix = CGRectGetMinX(iv.frame);
                    iw = CGRectGetWidth(iv.frame);
                } else {
                    ry = cTop + kDGHeaderH + (CGFloat)(i - s0) * kDGRowPitch;
                    ix = kDGCardInset + kDGRowInset;
                    iw = w - (kDGCardInset + kDGRowInset) * 2.0;
                }
                // ★ 绝不把行压成 14pt：item 内部是「时间 / 去电 / 时长」三行竖排，
                //   压扁后三行会叠在一起（截图里 4秒钟 压住下一行 22:41 就是这个）。
                CGFloat ih = CGRectGetHeight(iv.frame);
                if (ih < kDGItemH) ih = kDGItemH;   // 原生只有 29pt，必须撑到 52
                iv.frame = CGRectMake(ix, ry, iw, ih);
                lastRowY = ry;
                if (i > s0) {
                    id o = labels[i];
                    if ([o isKindOfClass:[UILabel class]]) ((UILabel *)o).hidden = YES;
                }
            }

            if (!compact) cardTop = cTop + cH + kDGCardGap;
        }

        {
            static int sDbg = 0;
            if (sDbg < 4) {
                sDbg++;
                NSString *r0 = items.count ? NSStringFromCGRect(((UIView *)items[0]).frame) : @"-";
                NSString *c0 = cards.count ? NSStringFromCGRect(((UIView *)cards[0]).frame) : @"-";
                RBLog(@"[dg2] w=%.1f oldH=%.1f need=%.1f 组=%lu 行=%lu 首行=%@ 首卡=%@ pitch=%.1f",
                      w, oldH, needH, (unsigned long)groups, (unsigned long)n, r0, c0, kDGRowPitch);
            }
        }

        if (needH > oldH + 1.0 && !gDGNoGrowth) {
            // ★ 0.9.274：同一个目标高度只请求一次。
            //   否则 layoutSubviews → 改 frame/endUpdates → 又触发 layout 的闭环，
            //   每秒重排几十次把主线程钉死，用户看到的是“详情页点不动 / 进不去”。
            static __weak UIView *sGrowView = nil;
            static CGFloat sGrowTarget = -1.0;
            static BOOL sGrowDone = NO;
            if (sGrowView != details) { sGrowView = details; sGrowTarget = -1.0; sGrowDone = NO; }
            if (sGrowDone && fabs(sGrowTarget - needH) < 0.5) return;
            sGrowTarget = needH;
            sGrowDone = YES;

            // ⑤ 只增高：用 required 约束钉住（原生直接赋 frame，autolayout 会在下一轮覆盖回来）
            static __weak UIView *sConstrainedView = nil;
            static NSLayoutConstraint *sHeightCon = nil;
            if (sConstrainedView != details) {
                if (sHeightCon && sHeightCon.isActive) sHeightCon.active = NO;
                sConstrainedView = details;
                sHeightCon = [details.heightAnchor constraintEqualToConstant:needH];
                sHeightCon.priority = UILayoutPriorityRequired;
                sHeightCon.active = YES;
            } else if (sHeightCon) {
                sHeightCon.constant = needH;
            }
            CGRect f = details.frame;
            f.size.height = needH;
            details.frame = f;
            UIView *sup0 = details.superview;
            CGRect wf = sup0.frame;
            if (fabs(wf.size.height - needH) > 0.5) {
                wf.size.height = needH;
                sup0.frame = wf;
            }

            RBLog(@"[dg] 需要增高 行数=%lu 组数=%lu 当前=%.1f 目标=%.1f 可排版=%d",
                  (unsigned long)n, (unsigned long)groups, oldH, needH, (int)canOffset);

            UITableView *tv = nil;
            for (UIView *p = details.superview; p; p = p.superview) {
                if ([p isKindOfClass:[UITableView class]]) { tv = (UITableView *)p; break; }
            }
            if (tv) {
                __weak UITableView *weakTV = tv;
                dispatch_async(dispatch_get_main_queue(), ^{
                    UITableView *t = weakTV;
                    if (!t) return;
                    [UIView performWithoutAnimation:^{ [t beginUpdates]; [t endUpdates]; }];
                });
            }
            __weak UIView *weakDetails = details;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                UIView *d = weakDetails;
                if (!d) return;
                CGFloat h = CGRectGetHeight(d.frame);
                UIView *wp = d.superview;
                UIView *cv = wp.superview;
                UIView *cell = cv.superview;
                RBLog(@"[dg] 1.2s 复核 details=%.1f wrapper=%.1f cell=%.1f 目标=%.1f 行末=%.1f",
                      h, CGRectGetHeight(wp.frame), CGRectGetHeight(cell.frame), needH, lastRowY);
                if (h + 1.0 < needH) {
                    // 原生把高度写回去了：放弃“分组占位”，改成紧凑排法，宁可没有组间标题也不能裁行
                    gDGNoGrowth = YES;
                    RBLog(@"[dg] ⚠️ 增高没生效，退回紧凑排法");
                    [d setNeedsLayout];
                }
            });
        }
    } @catch (NSException *e) {
        RBLog(@"[dg] 分组异常 %@", e.reason ?: @"?");
    } @finally {
        busy = NO;
    }
}


/// ★ 0.9.276：原生把「时间 / 去电 / 时长」三行塞进 14pt 高的行里，靠 AutoLayout
///   互相挤压，结果三行叠在一起。这里直接把三个 label 从约束里摘出来，改成
///   固定 frame 的竖排（与用户给的设计稿一致：大字时间、绿底方向、灰色时长）。
/// 把「相对 item」的矩形换算到控件实际父视图的坐标系再赋值，
/// 有些原生 label 不在 item 直属层级，直接写 frame 会偏移。
static void RBSetFrameInItem(UIView *item, UIView *v, CGRect r) {
    if (!v) return;
    if (v.superview && v.superview != item) r = [item convertRect:r toView:v.superview];
    v.frame = r;
}

static void RBFreeLabelLayout(UIView *lab) {
    if (!lab) return;
    UIView *host = lab.superview;
    NSMutableArray *del = [NSMutableArray array];
    if (host) {
        for (NSLayoutConstraint *c in host.constraints) {
            if (c.firstItem == lab || c.secondItem == lab) [del addObject:c];
        }
        if (del.count) [host removeConstraints:del];
    }
    if (lab.constraints.count) [lab removeConstraints:lab.constraints];
    lab.translatesAutoresizingMaskIntoConstraints = YES;
}

static void RBLayoutItemLeftColumn(UIView *item) {
    CGFloat h = CGRectGetHeight(item.bounds);
    if (h < 40.0) return;              // 行还没被撑高，等下一轮
    UILabel *t = nil, *s = nil, *d = nil;
    @try { t = [item valueForKey:@"timeLabel"]; } @catch (NSException *e) {}
    @try { s = [item valueForKey:@"statusLabel"]; } @catch (NSException *e) {}
    // ★ v0.9.298：微信 VoIP 行原生没有 _durationAndDataLabel，这里补一个
    d = RBDurationLabel(item, YES);
    if (!t && !s && !d) return;

    static const void *kFreed = &kFreed;
    if (!objc_getAssociatedObject(item, kFreed)) {
        RBFreeLabelLayout(t);
        RBFreeLabelLayout(s);
        RBFreeLabelLayout(d);
        objc_setAssociatedObject(item, kFreed, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    const CGFloat colW = 60.0;
    if (t) {
        t.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightRegular];
        t.textColor = [UIColor labelColor];
        t.textAlignment = NSTextAlignmentLeft;
        t.numberOfLines = 1;
        RBSetFrameInItem(item, t, CGRectMake(0, 0, colW, 21.0));
    }
    // ★ 绿底「去电」是我们自己画的 RBTypeTagLabel（原生 statusLabel 已被隐藏），
    //   上一版改错对象，绿块才会跑到播放条边上。
    UILabel *tag = RBTypeTagLabel(item);
    if (tag && !tag.hidden && tag.text.length) {
        tag.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
        tag.textColor = [UIColor whiteColor];
        tag.textAlignment = NSTextAlignmentCenter;
        CGSize ts = [tag.text sizeWithAttributes:@{ NSFontAttributeName: tag.font }];
        CGFloat tw = MIN(colW, MAX(31.0, ceil(ts.width) + 10.0));
        RBSetFrameInItem(item, tag, CGRectMake(0, 21.5, tw, 15.0));
        tag.layer.cornerRadius = 3.0;
        tag.layer.masksToBounds = YES;
    }
    if (d) {
        NSString *p0 = objc_getAssociatedObject(item, kRBPathKey);
        double fb = [objc_getAssociatedObject(item, kRBDurInfoKey) doubleValue];
        @try { RBEnsureItemDuration(item, p0, fb); } @catch (NSException *e) {}
        d.hidden = (d.text.length == 0);
        d.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightRegular];
        d.textColor = [UIColor secondaryLabelColor];
        d.textAlignment = NSTextAlignmentLeft;
        d.numberOfLines = 1;
        RBSetFrameInItem(item, d, CGRectMake(0, 38.0, colW, 13.0));
    }
}

static UIView *(*gRBOrigItemHit)(id, SEL, CGPoint, UIEvent *) = NULL;

static UIView *RBItemHitTest(UIView *self, SEL _cmd, CGPoint point, UIEvent *event) {
    if (gRBOrigItemHit) {
        UIView *v = gRBOrigItemHit(self, _cmd, point, event);
        if (v) return v;
    }
    CACRecMiniBar *bar = objc_getAssociatedObject(self, kRBMiniKey);
    if (bar && bar.superview == self && !bar.hidden) {
        CGPoint p = [bar convertPoint:point fromView:self];
        if ([bar pointInside:p withEvent:event]) {
            UIView *hit = [bar hitTest:p withEvent:event];
            if (hit) return hit;
        }
    }
    return nil;
}

static void RBItemLayout(id self, SEL _cmd) {
    if (gRBOrigItemLayout) gRBOrigItemLayout(self, _cmd);
    static BOOL dumpedItem = NO;
    if (!dumpedItem) { dumpedItem = YES; RBDumpClassInfo([self class], "ItemView"); }
    @try { RBConfigureItemView((UIView *)self); }
    @catch (NSException *e) { RBLog(@"ItemView 配置异常: %@", e.reason); }
    @try { RBLayoutItemLeftColumn((UIView *)self); }
    @catch (NSException *e) { RBLog(@"ItemView 左列异常: %@", e.reason); }
}

static void RBDetailsLayout(id self, SEL _cmd) {
    if (gRBOrigDetailsLayout) gRBOrigDetailsLayout(self, _cmd);
    static BOOL done = NO;
    if (!done) {
        done = YES;
        RBDumpClassInfo([self class], "DetailsView");
    }
    // 每次布局后都重新按日期分组（原生会重排子视图，必须自己再压一遍）
    @try {
        if ([CACPrefs boolForKey:@"recDateGroup" def:YES]) {
            RBDGApply((UIView *)self);
        } else {
            UIView *d = (UIView *)self;
            d.backgroundColor = [UIColor clearColor];
            for (UIView *v in [d.subviews copy]) if (v.tag == kDGTagCard) [v removeFromSuperview];
        }
    } @catch (NSException *e) {
        RBLog(@"[dg] 入口异常 %@", e.reason ?: @"?");
    }
}

static void (*gRBOrigCNAppear)(id, SEL, BOOL) = NULL;
static void (*gRBOrigCNDisappear)(id, SEL, BOOL) = NULL;

static void RBCNDisappear(id self, SEL _cmd, BOOL animated) {
    if (gRBOrigCNDisappear) gRBOrigCNDisappear(self, _cmd, animated);
    @try { if (gRBPlayingBar) [gRBPlayingBar stopPlayback]; } @catch (NSException *e) {}
}
static void RBDiagDetail(UIViewController *vc);

static void (*gRBOrigHdrAppear)(id, SEL, BOOL) = NULL;

static void RBCNAppear(id self, SEL _cmd, BOOL animated) {
    if (gRBOrigCNAppear) gRBOrigCNAppear(self, _cmd, animated);
    static BOOL done = NO;
    if (done) return;
    done = YES;
    RBDumpVC((UIViewController *)self, "CNContactContent");
    RBDiagDetail((UIViewController *)self);
}

static void RBHdrAppear(id self, SEL _cmd, BOOL animated) {
    if (gRBOrigHdrAppear) gRBOrigHdrAppear(self, _cmd, animated);
    static BOOL done = NO;
    if (done) return;
    done = YES;
    RBDumpVC((UIViewController *)self, "MPRecentsContactHeader");
}

#pragma mark - 0.9.268 诊断：详情列表真实结构（只读，不改布局）

/// 不加任何类名过滤，把所有子视图连同 UILabel 文本一起打出来。
/// 之前 `RBDumpTree` 只打类名含 Recent/Call/Cell 的，日期标题那行整个被过滤掉了。
static void RBDiagDumpAll(UIView *v, int depth, NSMutableString *buf) {
    if (!v || depth > 5) return;
    for (int i = 0; i < depth; i++) [buf appendString:@"  "];
    [buf appendFormat:@"%@ %@", NSStringFromClass([v class]), NSStringFromCGRect(v.frame)];
    if ([v isKindOfClass:[UILabel class]]) {
        UILabel *l = (UILabel *)v;
        NSString *t = l.text;
        if (!t.length) t = l.attributedText.string;
        if (t.length) [buf appendFormat:@" 「%@」fs=%.1f al=%ld", t, l.font.pointSize, (long)l.textAlignment];
    } else if ([v isKindOfClass:[UIButton class]]) {
        NSString *t = [(UIButton *)v titleForState:UIControlStateNormal];
        if (t.length) [buf appendFormat:@" 「%@」", t];
    }
    [buf appendFormat:@" hid=%d a=%.2f\n", (int)v.hidden, v.alpha];
    for (UIView *s in v.subviews) RBDiagDumpAll(s, depth + 1, buf);
}

static UIView *RBDiagFindDetails(UIView *root) {
    if (!root) return nil;
    if ([NSStringFromClass([root class]) isEqualToString:@"PHRecentCallDetailsView"]) return root;
    for (UIView *s in root.subviews) {
        UIView *r = RBDiagFindDetails(s);
        if (r) return r;
    }
    return nil;
}

static void RBDiagDetail(UIViewController *vc) {
    @try {
        UIView *details = RBDiagFindDetails(vc.view);
        NSMutableString *buf = [NSMutableString string];
        [buf appendString:@"==== [diag] 详情列表真实结构 ====\n"];
        if (!details) {
            [buf appendString:@"没找到 PHRecentCallDetailsView\n"];
            RBLog(@"%@", buf);
            return;
        }
        [buf appendString:@"-- 全量子树 --\n"];
        RBDiagDumpAll(details, 0, buf);

        [buf appendString:@"-- summaries --\n"];
        id sums = nil;
        @try { sums = [details valueForKey:@"summaries"]; } @catch (NSException *e) {}
        [buf appendFormat:@"summaries class=%@ count=%lu\n",
             sums ? NSStringFromClass([sums class]) : @"(nil)",
             (unsigned long)([sums isKindOfClass:[NSArray class]] ? [(NSArray *)sums count] : 0)];
        if ([sums isKindOfClass:[NSArray class]]) {
            NSArray *arr = (NSArray *)sums;
            for (NSUInteger i = 0; i < arr.count && i < 40; i++) {
                id o = arr[i];
                [buf appendFormat:@"  #%lu %@", (unsigned long)i, NSStringFromClass([o class])];
                for (NSString *k in @[@"date", @"callDate", @"startDate", @"time", @"dateText"]) {
                    @try {
                        id val = [o valueForKey:k];
                        if (val) [buf appendFormat:@" %@=%@", k, val];
                    } @catch (NSException *e) {}
                }
                @try {
                    id occ = [o valueForKey:@"callOccurrences"];
                    if (occ) [buf appendFormat:@" occs=%lu", (unsigned long)[occ count]];
                } @catch (NSException *e) {}
                [buf appendString:@"\n"];
            }
        }

        [buf appendString:@"-- 每行归属日期 --\n"];
        int idx = 0;
        for (UIView *v in details.subviews) {
            NSString *cn = NSStringFromClass([v class]);
            if (![cn isEqualToString:@"PHRecentCallDetailsItemView"]) continue;
            NSString *uuid = nil, *timeText = nil;
            @try { uuid = [v valueForKey:@"callUUID"]; } @catch (NSException *e) {}
            @try { timeText = [v valueForKey:@"timeText"]; } @catch (NSException *e) {}
            id kvDate = RBFirstRespondingValue(v, RBDateKeys());
            NSDictionary *dbRec = uuid.length ? CACMRRecordForUUID(uuid) : nil;
            id dbDate = dbRec[@"date"];
            [buf appendFormat:@"  [%d] y=%.1f uuid=%@ time=%@ kvcDate=%@ dbDate=%@\n",
                 idx++, v.frame.origin.y, uuid ?: @"(空)", timeText ?: @"(空)",
                 ([kvDate isKindOfClass:[NSDate class]] ? kvDate : @"-"),
                 ([dbDate isKindOfClass:[NSDate class]] ? dbDate : @"-")];
        }

        [buf appendString:@"-- 祖先链 --\n"];
        UIView *p = details;
        for (int i = 0; i < 6 && p; i++) {
            [buf appendFormat:@"%@ frame=%@ bounds=%@\n", NSStringFromClass([p class]),
                 NSStringFromCGRect(p.frame), NSStringFromCGRect(p.bounds)];
            if ([p isKindOfClass:[UITableView class]]) {
                UITableView *tv = (UITableView *)p;
                [buf appendFormat:@"   rowHeight=%.1f contentSize=%.0fx%.0f delegate=%@ 段数=%ld\n",
                     tv.rowHeight, tv.contentSize.width, tv.contentSize.height,
                     NSStringFromClass([tv.delegate class]), (long)[tv numberOfSections]];
            }
            p = p.superview;
        }
        RBLog(@"%@", buf);
    } @catch (NSException *e) {
        RBLog(@"[diag] 异常 %@", e.reason ?: @"?");
    }
}

#pragma mark - 对外入口

void CACRecPlaybackInstall(void) {
    static BOOL installed = NO;
    if (installed) return;
    installed = YES;

    @try {
        NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
        NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"";
        if (![bid isEqualToString:@"com.apple.mobilephone"] &&
            ![pname isEqualToString:@"MobilePhone"]) {
            installed = NO;
            return;   // 只在电话 App 里装
        }

        Class cellCls = NSClassFromString(@"MPRecentsTableViewCell");
        if (!cellCls) {
            RBLog(@"⚠️ MPRecentsTableViewCell 不存在，行内播放条无法挂载");
            installed = NO;
            return;
        }

        BOOL a = RBHook(cellCls, @selector(layoutSubviews), (IMP)RBLayoutSubviews,
                        (void **)&gRBOrigLayoutSubviews);

        // 聊天页/详情页退出时停播
        Class vcCls = NSClassFromString(@"MPRecentsTableViewController");
        BOOL b = NO;
        if (vcCls) {
            b = RBHook(vcCls, @selector(viewWillDisappear:), (IMP)RBVCDisappear,
                       (void **)&gRBOrigVCDisappear);
        }

        Class cnCls = NSClassFromString(@"CNContactContentUnitaryViewController");
        BOOL c1 = cnCls ? RBHook(cnCls, @selector(viewDidAppear:), (IMP)RBCNAppear,
                                  (void **)&gRBOrigCNAppear) : NO;
        if (cnCls) RBHook(cnCls, @selector(viewWillDisappear:), (IMP)RBCNDisappear,
                          (void **)&gRBOrigCNDisappear);
        Class itemCls = NSClassFromString(@"PHRecentCallDetailsItemView");
        BOOL c3 = itemCls ? RBHook(itemCls, @selector(layoutSubviews), (IMP)RBItemLayout,
                                   (void **)&gRBOrigItemLayout) : NO;
        if (itemCls) RBHook(itemCls, @selector(hitTest:withEvent:), (IMP)RBItemHitTest,
                            (void **)&gRBOrigItemHit);
        Class detailsCls = NSClassFromString(@"PHRecentCallDetailsView");
        BOOL c4 = detailsCls ? RBHook(detailsCls, @selector(layoutSubviews), (IMP)RBDetailsLayout,
                                      (void **)&gRBOrigDetailsLayout) : NO;

        Class hdrCls = NSClassFromString(@"MPRecentsContactHeaderViewController");
        BOOL c2 = hdrCls ? RBHook(hdrCls, @selector(viewDidAppear:), (IMP)RBHdrAppear,
                                   (void **)&gRBOrigHdrAppear) : NO;

        RBLog(@"INSTALLED(v4 探针) pid=%d cell=%@ layout=%d vc=%d cn=%d hdr=%d item=%d details=%d dir=%@",
              getpid(), NSStringFromClass(cellCls), (int)a, (int)b,
              (int)c1, (int)c2, (int)c3, (int)c4, CACCallRecordDir);
    } @catch (NSException *e) {
        RBLog(@"install 异常: %@", e.reason);
    }
}
