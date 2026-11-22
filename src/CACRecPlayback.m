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

/// 按通话信息挑一条录音，返回路径；没有则 nil
static NSString *RBFindRecordingPath(NSDictionary *info, id contextForLog) {
    id rawDate = info[@"date"];
    if (![rawDate isKindOfClass:[NSDate class]]) return nil;

    NSDate *callDate = (NSDate *)rawDate;
    double duration = [info[@"duration"] doubleValue];
    NSString *number = info[@"number"] ?: @"";

    double lo = [callDate timeIntervalSince1970] - 120.0;
    double hi = [callDate timeIntervalSince1970] + duration + 300.0;

    NSDictionary *best = nil;
    double bestScore = 1e18;
    for (NSDictionary *r in RBRecordingIndex()) {
        double ts = [(NSDate *)r[@"date"] timeIntervalSince1970];
        if (ts < lo || ts > hi) continue;
        BOOL numHit = RBNumbersMatch(r[@"number"], number);
        double score = fabs(ts - [callDate timeIntervalSince1970]) - (numHit ? 100000.0 : 0.0);
        if (score < bestScore) { bestScore = score; best = r; }
    }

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

static CGFloat const kRBBarWidth  = 172.0;
static CGFloat const kRBBarHeight = 34.0;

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
    _timeLab.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightRegular];
    _timeLab.textColor = [UIColor secondaryLabelColor];
    _timeLab.textAlignment = NSTextAlignmentRight;
    _timeLab.text = @"0:00";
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

    _playBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _playBtn.layer.borderWidth = 1.1;
    _playBtn.layer.borderColor = [[UIColor systemBlueColor] colorWithAlphaComponent:0.55].CGColor;
    _playBtn.tintColor = [UIColor systemBlueColor];
    UIImage *icon = [UIImage systemImageNamed:@"play.fill"];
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
    CGFloat btn = 26.0, timeW = 30.0, gap = 5.0;

    _playBtn.frame = CGRectMake(w - btn, (h - btn) / 2.0, btn, btn);
    _playBtn.layer.cornerRadius = btn / 2.0;

    _timeLab.frame = CGRectMake(w - btn - gap - timeW, 0, timeW, h);
    _slider.frame = CGRectMake(0, 0, MAX(24, w - btn - gap - timeW - gap), h);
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
    NSString *name = playing ? @"pause.fill" : @"play.fill";
    UIImage *img = [UIImage systemImageNamed:name];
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
    self.timeLab.text = [NSString stringWithFormat:@"%d:%02d", (int)cur / 60, (int)cur % 60];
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
        return;   // 列表页不接管
    }

    NSDictionary *info = RBCallInfoFromObject(cell);
    NSString *path = RBFindRecordingPath(info, cell);
    CACRecCellBar *bar = existing;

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
    nb.frame = CGRectMake(cellW - kRBBarWidth - 4, (cellH - kRBBarHeight) / 2.0,
                          kRBBarWidth, kRBBarHeight);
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
@property (nonatomic, strong) NSTimer *tick;
@property (nonatomic, assign) BOOL scrubbing;
- (instancetype)initWithPath:(NSString *)path;
- (void)stopPlayback;
@end

/// 从文件名 `未知号码_20261121-223454.m4a` 取录音开始时间，输出 `2026-11-21 22:34:54`
static NSString *RBStampTextOfPath(NSString *path) {
    NSString *base = [[path lastPathComponent] stringByDeletingPathExtension];
    NSString *tail = [[base componentsSeparatedByString:@"_"] lastObject];
    if (tail.length >= 15) {
        NSString *d = [tail substringToIndex:8];
        NSString *t = [tail substringFromIndex:9];
        if (d.length == 8 && t.length >= 6 &&
            [d rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location == NSNotFound) {
            return [NSString stringWithFormat:@"%@-%@-%@ %@:%@:%@",
                    [d substringToIndex:4], [d substringWithRange:NSMakeRange(4, 2)], [d substringFromIndex:6],
                    [t substringToIndex:2], [t substringWithRange:NSMakeRange(2, 2)], [t substringFromIndex:4]];
        }
    }
    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    NSDate *dt = attr[NSFileModificationDate];
    if (!dt) return @"";
    static NSDateFormatter *df = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    });
    return [df stringFromDate:dt];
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

    _shareBtn = [self rbOutlineButtonWithWidth:34 height:20];
    [_shareBtn setTitle:@"分享" forState:UIControlStateNormal];
    [_shareBtn addTarget:self action:@selector(shareTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_shareBtn];

    _timeLab = [[UILabel alloc] initWithFrame:CGRectZero];
    _timeLab.font = [UIFont monospacedDigitSystemFontOfSize:8.5 weight:UIFontWeightRegular];
    _timeLab.textColor = [UIColor secondaryLabelColor];
    _timeLab.textAlignment = NSTextAlignmentLeft;
    _timeLab.text = RBStampTextOfPath(path);
    _timeLab.adjustsFontSizeToFitWidth = YES;
    _timeLab.minimumScaleFactor = 0.8;
    [self addSubview:_timeLab];

    _curLab = [[UILabel alloc] initWithFrame:CGRectZero];
    _curLab.font = [UIFont monospacedDigitSystemFontOfSize:9 weight:UIFontWeightRegular];
    _curLab.textColor = [UIColor secondaryLabelColor];
    _curLab.textAlignment = NSTextAlignmentRight;
    _curLab.text = @"0:00";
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

    _playBtn = [self rbOutlineButtonWithWidth:26 height:22];
    [_playBtn setImage:RBPlayGlyph(NO) forState:UIControlStateNormal];
    [_playBtn addTarget:self action:@selector(togglePlay) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_playBtn];

    [self preparePlayer];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds), h = CGRectGetHeight(self.bounds);
    CGFloat shareW = 34.0, timeW = 92.0, curW = 24.0, playW = 26.0, gap = 4.0;
    _shareBtn.frame = CGRectMake(0, (h - 20) / 2.0, shareW, 20);
    _timeLab.frame = CGRectMake(shareW + gap, 0, timeW, h);
    _curLab.frame  = CGRectMake(shareW + gap + timeW + gap, 0, curW, h);
    _playBtn.frame = CGRectMake(w - playW, (h - 22) / 2.0, playW, 22);
    CGFloat sx = CGRectGetMaxX(_curLab.frame) + gap;
    _slider.frame = CGRectMake(sx, 0, MAX(30, CGRectGetMinX(_playBtn.frame) - gap - sx), h);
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
    [self.playBtn setImage:RBPlayGlyph(playing) forState:UIControlStateNormal];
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
    self.curLab.text = [NSString stringWithFormat:@"%d:%02d", (int)cur / 60, (int)cur % 60];
}

- (void)sliderTouchDown { self.scrubbing = YES; }
- (void)sliderChanged {
    if (self.player) self.player.currentTime = self.slider.value;
    [self refreshTime];
}
- (void)sliderTouchUp { self.scrubbing = NO; }

/// 分享：复制成带完整时间戳的文件名再弹分享面板（原文件不动）
- (void)shareTapped:(UIButton *)sender {
    NSString *stamp = RBStampTextOfPath(self.path);
    NSString *nice = stamp.length
        ? [NSString stringWithFormat:@"通话录音 %@.m4a",
           [stamp stringByReplacingOccurrencesOfString:@":" withString:@"-"]]
        : [self.path lastPathComponent];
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
              @"uniqueID", @"identifier", @"callIdentifier", @"callUUIDString", @"ID" ];
}

/// 这一行对应哪一通电话：item 的 `_callUUID` 去父视图 callOccurrences 里精确匹配
static id RBCallForItemView(UIView *itemView) {
    NSString *uuid = nil;
    @try { uuid = RBStringOf([itemView valueForKey:@"callUUID"]); } @catch (NSException *e) {}
    if (!uuid.length) @try { uuid = RBStringOf([itemView valueForKey:@"UUID"]); } @catch (NSException *e) {}

    UIView *details = itemView.superview;
    id occs = nil;
    @try { occs = [details valueForKey:@"callOccurrences"]; } @catch (NSException *e) {}
    if (![occs isKindOfClass:[NSArray class]]) occs = nil;
    if (!occs) @try { occs = [details valueForKey:@"summaries"]; } @catch (NSException *e) {}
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

#pragma mark - 挂到每一行

static void RBConfigureItemView(UIView *itemView) {
    id call = RBCallForItemView(itemView);

    // 只有详情区里确实只有一行时，才允许退到父视图的 recentCall；
    // 多行共用同一个 recentCall 会让每一行都显示同一条录音（实测踩过）。
    if (!call) {
        NSUInteger rows = 0;
        for (UIView *v in itemView.superview.subviews)
            if ([v isKindOfClass:NSClassFromString(@"PHRecentCallDetailsItemView")]) rows++;
        if (rows <= 1) {
            @try { call = [itemView.superview valueForKey:@"recentCall"]; } @catch (NSException *e) {}
        }
    }

    NSString *path = nil;
    if (call) {
        NSDictionary *info = RBCallInfoFromObject(call);
        // occurrence 是字典、时间取不到时，退回这一行自己的 date
        if (![info[@"date"] isKindOfClass:[NSDate class]]) {
            id d = RBFirstRespondingValue(itemView, RBDateKeys());
            if ([d isKindOfClass:[NSDate class]]) {
                NSMutableDictionary *m = [info mutableCopy];
                m[@"date"] = d;
                info = m;
            }
        }
        path = RBFindRecordingPath(info, itemView);
    }

    if (call && !path) {
        static int missLog = 0;
        if (missLog < 8) {
            missLog++;
            NSDictionary *info = RBCallInfoFromObject(call);
            RBLog(@"[Item] 有通话但无录音匹配 date=%@ dur=%@ num=%@",
                  info[@"date"], info[@"duration"], info[@"number"]);
        }
    }

    CACRecMiniBar *bar = objc_getAssociatedObject(itemView, kRBMiniKey);
    if (!path) {
        if (bar) {
            [bar stopPlayback];
            [bar removeFromSuperview];
            objc_setAssociatedObject(itemView, kRBMiniKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (bar && [bar.path isEqualToString:path]) return;
    if (bar) { [bar stopPlayback]; [bar removeFromSuperview]; }

    CACRecMiniBar *nb = [[CACRecMiniBar alloc] initWithPath:path];
    CGFloat h = CGRectGetHeight(itemView.bounds);
    CGFloat w = MIN(274.0, CGRectGetWidth(itemView.bounds) - 98.0);
    nb.frame = CGRectMake(CGRectGetWidth(itemView.bounds) - w - 6, (h - 26) / 2.0, w, 26);
    nb.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                          UIViewAutoresizingFlexibleTopMargin |
                          UIViewAutoresizingFlexibleBottomMargin;
    [itemView addSubview:nb];
    objc_setAssociatedObject(itemView, kRBMiniKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    RBLog(@"✅ 行内播放条 %@ 行宽=%.0f", path.lastPathComponent, CGRectGetWidth(itemView.bounds));
}

static void RBItemLayout(id self, SEL _cmd) {
    if (gRBOrigItemLayout) gRBOrigItemLayout(self, _cmd);
    @try { RBConfigureItemView((UIView *)self); }
    @catch (NSException *e) { RBLog(@"ItemView 配置异常: %@", e.reason); }
}

static void RBDetailsLayout(id self, SEL _cmd) {
    if (gRBOrigDetailsLayout) gRBOrigDetailsLayout(self, _cmd);
    static BOOL done = NO;
    if (done) return;
    done = YES;
    RBDumpClassInfo([self class], "DetailsView");
}

static void (*gRBOrigCNAppear)(id, SEL, BOOL) = NULL;
static void (*gRBOrigCNDisappear)(id, SEL, BOOL) = NULL;

static void RBCNDisappear(id self, SEL _cmd, BOOL animated) {
    if (gRBOrigCNDisappear) gRBOrigCNDisappear(self, _cmd, animated);
    @try { if (gRBPlayingBar) [gRBPlayingBar stopPlayback]; } @catch (NSException *e) {}
}
static void (*gRBOrigHdrAppear)(id, SEL, BOOL) = NULL;

static void RBCNAppear(id self, SEL _cmd, BOOL animated) {
    if (gRBOrigCNAppear) gRBOrigCNAppear(self, _cmd, animated);
    static BOOL done = NO;
    if (done) return;
    done = YES;
    RBDumpVC((UIViewController *)self, "CNContactContent");
}

static void RBHdrAppear(id self, SEL _cmd, BOOL animated) {
    if (gRBOrigHdrAppear) gRBOrigHdrAppear(self, _cmd, animated);
    static BOOL done = NO;
    if (done) return;
    done = YES;
    RBDumpVC((UIViewController *)self, "MPRecentsContactHeader");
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
