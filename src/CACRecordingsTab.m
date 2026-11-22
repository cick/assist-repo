//
//  CACRecordingsTab.m
//  CallAssistStatusBar v2
//
//  v0.9.184：用「录音文件」列表替换电话 App 底部的「语音留言」Tab。
//
//  结构参考第三方录音插件：
//    标题「录音文件」+ 搜索框
//    每行：呼出/呼入箭头图标 + 「呼出-杨磊」 + 「日期:2026-11-21 22:34:54 大小:0.59MB」
//    左滑：分享（绿）/ 删除（红）
//
//  只在 MobilePhone 进程安装；Tab 由 PhoneTabBarController 管理，
//  在 viewDidAppear 里做幂等替换（第 5 个 tab，按「语音留言」标题或 Voicemail 类名定位）。
//

#import "CACRecordingsTab.h"
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <fcntl.h>
#import <unistd.h>
#import "CACPrefs.h"

static NSString *const kCRTDir      = @"/var/jb/usr/share/callassist/Recordings";
static NSString *const kCRTTrashDir = @"/var/jb/usr/share/callassist/Recordings/.Trash";
static NSString *const kCRTRecDoneNote = @"com.dev.callassiststatusbar.recdone";

// ★ 电话 App 跑在沙盒里：录音文件读得到、目录写不了，
//   rename / unlink 一律被拒（日志里的「前者不存在，或包含后者的文件夹不存在」就是这么来的）。
//   所以删除只能发指令给 root 的 CACRecDaemon 去执行。
static NSString *const kCRTFileCmdNote = @"com.dev.callassiststatusbar.filecmd";

/// ★ 电话 App 的沙盒连 /var/mobile/Library/CallAssist 都写不了
///   （那里面的 rec_cmd.plist 其实是 SpringBoard 在写），
///   所以指令只能落在**自己的临时目录**里，由 root 的 daemon 去各容器里捞。
static BOOL CRTSendFileCmd(NSString *action, NSString *path) {
    if (!action.length || !path.length) return NO;
    // ★ 电话 App 的沙盒：共享目录写不了；写偏好会被重定向到自己的容器。
    //   指令就落在**自己的 tmp**里，daemon 凭容器访问权限进来捞。
    NSDictionary *d = @{ @"action": action, @"path": path,
                         @"ts": @([[NSDate date] timeIntervalSince1970]) };
    NSString *f = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac_filecmd.plist"];
    BOOL ok = [d writeToFile:f atomically:YES];
    if (ok)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)kCRTFileCmdNote, NULL, NULL, true);
    return ok;
}

static void CRTLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [rectab] %@\n", [NSDate date], msg];
        NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-rectab.log"];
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

#pragma mark - 文件名解析

/// `呼出-杨磊_20261121-223454.m4a` → 标题 / 时间 / 方向
static NSDictionary *CRTParseName(NSString *name) {
    NSString *base = [name stringByDeletingPathExtension];
    NSString *title = base;
    NSString *stamp = @"";
    NSRange r = [base rangeOfString:@"_" options:NSBackwardsSearch];
    if (r.location != NSNotFound) {
        title = [base substringToIndex:r.location];
        stamp = [base substringFromIndex:r.location + 1];
    }

    BOOL outgoing = NO, hasDir = NO;
    if ([title hasPrefix:@"呼出-"]) { outgoing = YES; hasDir = YES; title = [title substringFromIndex:3]; }
    else if ([title hasPrefix:@"呼入-"]) { outgoing = NO; hasDir = YES; title = [title substringFromIndex:3]; }

    NSDate *date = nil;
    if (stamp.length >= 15) {
        NSDateFormatter *df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyyMMdd-HHmmss";
        date = [df dateFromString:stamp];
    }
    if (!title.length) title = @"未知号码";
    return @{ @"title": title, @"stamp": stamp, @"date": date ?: (id)[NSNull null],
              @"outgoing": @(outgoing), @"hasDir": @(hasDir), @"name": name };
}

static NSString *CRTDateText(NSDate *d) {
    static NSDateFormatter *df = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    });
    return [df stringFromDate:d];
}

static NSString *CRTSizeText(unsigned long long bytes) {
    if (bytes >= 1024ULL * 1024ULL)
        return [NSString stringWithFormat:@"%.2fMB", bytes / 1024.0 / 1024.0];
    return [NSString stringWithFormat:@"%.2fKB", bytes / 1024.0];
}

/// 滑块圆点：白色带投影（系统默认的太细，不好抓）
static UIImage *CRTThumbImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGFloat d = 20.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(d, d)];
    img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextSetShadowWithColor(c, CGSizeMake(0, 1), 3.0,
                                    [UIColor colorWithWhite:0 alpha:0.28].CGColor);
        CGContextSetFillColorWithColor(c, [UIColor whiteColor].CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(1.5, 1.5, d - 3.0, d - 3.0));
    }];
    return img;
}

static NSString *CRTTimeText(NSTimeInterval t) {
    if (!(t > 0.05)) return @"0:00";
    int sec = (int)llround(t);
    return [NSString stringWithFormat:@"%d:%02d", sec / 60, sec % 60];
}

/// 读 m4a 时长（本地文件，同步读很快）；失败返回 0，界面显示 --:--
static NSTimeInterval CRTDurationOfPath(NSString *path) {
    if (!path.length) return 0;
    @try {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        AVURLAsset *a = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
        CMTime t = a.duration;
#pragma clang diagnostic pop
        if (CMTIME_IS_VALID(t) && t.timescale > 0) {
            double sec = CMTimeGetSeconds(t);
            if (sec > 0 && sec < 24 * 3600) return sec;
        }
    } @catch (NSException *e) {}
    return 0;
}

/// 目录里的录音，按时间倒序（新旧两个目录都扫，同名优先新目录）
static NSArray<NSDictionary *> *CRTLoadItems(void) {
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSFileManager *fm = [NSFileManager defaultManager];

    for (NSString *dir in @[ kCRTDir, @"/var/mobile/Library/CallAssist/Recordings" ]) {
        NSArray *names = [fm contentsOfDirectoryAtPath:dir error:NULL];
        for (NSString *n in names) {
            if (![[n pathExtension].lowercaseString isEqualToString:@"m4a"]) continue;
            if ([seen containsObject:n]) continue;
            NSString *path = [dir stringByAppendingPathComponent:n];
            NSDictionary *attr = [fm attributesOfItemAtPath:path error:NULL];
            if (!attr) continue;
            [seen addObject:n];
            NSMutableDictionary *d = [CRTParseName(n) mutableCopy];
            d[@"path"] = path;
            d[@"size"] = attr[NSFileSize] ?: @0;
            // 文件名里没有时间戳（老录音 / 测试文件）就退回文件修改时间，
            // 否则用「当前时间」会让它一直排在最新一条，点开听到的却是别的内容。
            if (![d[@"date"] isKindOfClass:[NSDate class]])
                d[@"date"] = attr[NSFileModificationDate] ?: [NSDate date];
            d[@"duration"] = @(CRTDurationOfPath(path));
            [out addObject:d];
        }
    }
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"date"] compare:a[@"date"]];
    }];
    return out;
}

#pragma mark - 列表页

@interface CACRecordingsViewController : UITableViewController <UISearchResultsUpdating,
                                                                AVAudioPlayerDelegate>
@property (nonatomic, strong) NSArray<NSDictionary *> *items;
@property (nonatomic, strong) NSArray<NSDictionary *> *shown;
@property (nonatomic, copy)   NSString *keyword;
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, copy)   NSString *playingPath;
@property (nonatomic, strong) NSTimer *tick;
@property (nonatomic, assign) BOOL scrolledForSearch;
/// 当前展开（显示进度条）的那条录音；一次只展开一条，其余自动折叠
@property (nonatomic, copy)   NSString *expandedPath;
- (void)reloadAll;
- (void)setExpandedPath:(NSString *)path;
@end

/// daemon 混音落盘的 Darwin 通知：录完 / 改名后立刻刷新列表
static void CRTRecDone(CFNotificationCenterRef c, void *obs, CFStringRef name,
                       const void *obj, CFDictionaryRef info) {
    CACRecordingsViewController *vc = (__bridge CACRecordingsViewController *)obs;
    dispatch_async(dispatch_get_main_queue(), ^{ [vc reloadAll]; });
}

#pragma mark - 单元格（折叠 / 展开）

static const CGFloat kCACRecRowCollapsed = 66.0;
static const CGFloat kCACRecRowExpanded  = 104.0;

/// 折叠态（和参考图一致）：两行信息 + 右侧圆形播放键
///   ↗ 呼出-10010                                   (▶)
///     日期:2026-11-22 10:43:45 大小:4.10MB
/// 展开态（点了播放才出现）：下面多一条可拖动的进度条
///     [1:23 / 5:54] ——————●———————————
@interface CACRecListCell : UITableViewCell
@property (nonatomic, copy)   NSString *path;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, copy)   NSString *sizeText;
@property (nonatomic, copy)   NSString *dateText;
@property (nonatomic, assign) BOOL expanded;
@property (nonatomic, strong) UILabel *titleLab;
@property (nonatomic, strong) UILabel *metaLab;
@property (nonatomic, strong) UILabel *timeLab;
@property (nonatomic, strong) UIImageView *dirIcon;
@property (nonatomic, strong) UIButton *playBtn;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, copy)   void (^onPlay)(void);
@property (nonatomic, copy)   void (^onSeek)(NSTimeInterval);
@property (nonatomic, assign) BOOL scrubbing;
- (void)configureWithItem:(NSDictionary *)d;
- (void)setPlaying:(BOOL)playing current:(NSTimeInterval)cur;
@end

@implementation CACRecListCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;

    _dirIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    _dirIcon.contentMode = UIViewContentModeScaleAspectFit;
    [self.contentView addSubview:_dirIcon];

    _titleLab = [[UILabel alloc] initWithFrame:CGRectZero];
    _titleLab.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _titleLab.textColor = [UIColor labelColor];
    _titleLab.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self.contentView addSubview:_titleLab];

    _metaLab = [[UILabel alloc] initWithFrame:CGRectZero];
    _metaLab.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular];
    _metaLab.textColor = [UIColor secondaryLabelColor];
    _metaLab.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.contentView addSubview:_metaLab];

    // 右侧圆形播放键：蓝色描边圆 + 蓝色三角（播放中变实心圆 + 白色暂停条）
    _playBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _playBtn.backgroundColor = [UIColor clearColor];
    _playBtn.tintColor = [UIColor systemBlueColor];
    [_playBtn addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_playBtn];

    _timeLab = [[UILabel alloc] initWithFrame:CGRectZero];
    _timeLab.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular];
    _timeLab.textColor = [UIColor secondaryLabelColor];
    _timeLab.hidden = YES;
    [self.contentView addSubview:_timeLab];

    _slider = [[UISlider alloc] initWithFrame:CGRectZero];
    _slider.minimumTrackTintColor = [UIColor systemBlueColor];
    _slider.maximumTrackTintColor = [[UIColor labelColor] colorWithAlphaComponent:0.13];
    [_slider setThumbImage:CRTThumbImage() forState:UIControlStateNormal];
    [_slider setThumbImage:CRTThumbImage() forState:UIControlStateHighlighted];
    [_slider addTarget:self action:@selector(sliderDown) forControlEvents:UIControlEventTouchDown];
    [_slider addTarget:self action:@selector(sliderMoved) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(sliderUp)
      forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside |
                       UIControlEventTouchCancel];
    _slider.hidden = YES;
    [self.contentView addSubview:_slider];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.contentView.bounds);
    CGFloat left = 16.0;
    if (!self.dirIcon.hidden) {
        self.dirIcon.frame = CGRectMake(left, 15, 17, 17);
        left = 39.0;
    }

    CGFloat btnW = 30.0;
    self.playBtn.frame = CGRectMake(w - 16.0 - btnW, 18.0, btnW, btnW);
    self.playBtn.layer.cornerRadius = btnW * 0.5;

    // 标题/日期都要给右边的圆按钮让位，否则长号码会被按钮压住
    CGFloat textW = MAX(60.0, w - left - 16.0 - btnW - 8.0);
    self.titleLab.frame = CGRectMake(left, 10.0, textW, 21.0);
    self.metaLab.frame  = CGRectMake(left, 33.0, textW, 16.0);

    BOOL ex = self.expanded;
    self.timeLab.hidden = !ex;
    self.slider.hidden  = !ex;
    if (ex) {
        self.timeLab.frame = CGRectMake(left, 66.0, 68.0, 15.0);
        self.slider.frame  = CGRectMake(left + 70.0, 57.0,
                                        MAX(60.0, w - (left + 70.0) - 16.0), 32.0);
    }
}

- (void)configureWithItem:(NSDictionary *)d {
    self.path = d[@"path"];
    self.duration = [d[@"duration"] doubleValue];
    self.sizeText = CRTSizeText([d[@"size"] unsignedLongLongValue]);
    self.dateText = CRTDateText(d[@"date"]);

    BOOL hasDir = [d[@"hasDir"] boolValue];
    BOOL outgoing = [d[@"outgoing"] boolValue];
    NSString *title = d[@"title"] ?: @"未知号码";
    if (hasDir) title = [NSString stringWithFormat:@"%@-%@", outgoing ? @"呼出" : @"呼入", title];
    self.titleLab.text = title;

    self.dirIcon.hidden = !hasDir;
    if (hasDir) {
        UIImageSymbolConfiguration *cfg =
            [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
        self.dirIcon.image = [UIImage systemImageNamed:(outgoing ? @"arrow.up.right" : @"arrow.down.left")
                                     withConfiguration:cfg];
        self.dirIcon.tintColor = outgoing ? [UIColor systemGreenColor] : [UIColor systemBlueColor];
    }

    // ★ 第二行固定「日期 + 大小」，不随播放变化，折叠态才和参考图一致
    self.metaLab.text = [NSString stringWithFormat:@"日期:%@ 大小:%@",
                         self.dateText ?: @"--", self.sizeText ?: @"--"];

    self.slider.minimumValue = 0;
    self.slider.maximumValue = MAX(0.1, self.duration);
    self.slider.value = 0;
    self.timeLab.text = [NSString stringWithFormat:@"0:00/%@",
                         self.duration > 0 ? CRTTimeText(self.duration) : @"--:--"];
    [self setPlaying:NO current:0];
}

- (void)setPlaying:(BOOL)playing current:(NSTimeInterval)cur {
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightRegular];
    UIImage *ic = [UIImage systemImageNamed:(playing ? @"pause.circle.fill" : @"play.circle")
                          withConfiguration:cfg];
    [self.playBtn setImage:ic forState:UIControlStateNormal];
    self.playBtn.tintColor = [UIColor systemBlueColor];

    if (!self.scrubbing) self.slider.value = (float)cur;
    self.timeLab.text = [NSString stringWithFormat:@"%@/%@",
                         CRTTimeText(cur),
                         self.duration > 0 ? CRTTimeText(self.duration) : @"--:--"];
}

- (void)playTapped {
    if (self.onPlay) self.onPlay();
}

- (void)sliderDown { self.scrubbing = YES; }

- (void)sliderMoved {
    if (self.onSeek) self.onSeek(self.slider.value);
}

- (void)sliderUp {
    self.scrubbing = NO;
    if (self.onSeek) self.onSeek(self.slider.value);
}

@end

#pragma mark - 列表控制器

@implementation CACRecordingsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"录音文件";
    self.tableView.rowHeight = kCACRecRowCollapsed;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 16, 0, 0);
    UISearchController *sc = [[UISearchController alloc] initWithSearchResultsController:nil];
    sc.searchResultsUpdater = self;
    sc.obscuresBackgroundDuringPresentation = NO;
    sc.searchBar.placeholder = @"搜索";
    self.navigationItem.searchController = sc;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadAll)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)(self), CRTRecDone,
                                    (__bridge CFStringRef)kCRTRecDoneNote, NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    [self reloadAll];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                       (__bridge const void *)(self), NULL, NULL);
    [self.tick invalidate];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadAll];       // 打完电话切回来必须重扫，否则列表停在旧数据上
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopPlayback];
}

- (void)reloadAll {
    self.items = CRTLoadItems();
    [self applyFilter];
}

- (void)applyFilter {
    NSString *k = [self.keyword stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!k.length) { self.shown = self.items; }
    else {
        NSMutableArray *a = [NSMutableArray array];
        for (NSDictionary *d in self.items) {
            @try {
                if ([d[@"title"] rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound ||
                    [d[@"name"] rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound)
                    [a addObject:d];
            } @catch (NSException *e) {}
        }
        self.shown = a;
    }
    [self.tableView reloadData];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)sc {
    self.keyword = sc.searchBar.text;
    [self applyFilter];
}

#pragma mark 数据源

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)self.shown.count;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"CRTCell2";
    CACRecListCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[CACRecListCell alloc] initWithStyle:UITableViewCellStyleDefault
                                            reuseIdentifier:cid];
    if (ip.row >= (NSInteger)self.shown.count) return cell;

    NSDictionary *d = self.shown[(NSUInteger)ip.row];
    [cell configureWithItem:d];

    BOOL mine = self.playingPath && [d[@"path"] isEqualToString:self.playingPath];
    cell.expanded = mine && self.expandedPath && [self.expandedPath isEqualToString:self.playingPath];
    [cell setPlaying:(mine && self.player.isPlaying) current:(mine ? self.player.currentTime : 0)];

    __weak typeof(self) ws = self;
    NSString *p = d[@"path"];
    cell.onPlay = ^{ [ws togglePath:p]; };
    cell.onSeek = ^(NSTimeInterval t) { [ws seek:t forPath:p]; };
    return cell;
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row < (NSInteger)self.shown.count) {
        NSDictionary *d = self.shown[(NSUInteger)ip.row];
        if (self.expandedPath && [d[@"path"] isEqualToString:self.expandedPath])
            return kCACRecRowExpanded;
    }
    return kCACRecRowCollapsed;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:NO];
    if (ip.row >= (NSInteger)self.shown.count) return;
    NSDictionary *d = self.shown[(NSUInteger)ip.row];
    [self togglePath:d[@"path"]];
}

#pragma mark 播放

/// 展开 / 折叠某一行。只改这一条的高度，带动画，不整表重载
/// （整表 reload 会打断拖动进度条）。
- (void)setExpandedPath:(NSString *)path {
    BOOL same = (!path && !self.expandedPath) ||
                (path && self.expandedPath && [path isEqualToString:self.expandedPath]);
    if (same) return;
    _expandedPath = [path copy];   // 直接用 ivar：自定义 setter 时避免 -Wunused-property-ivar

    for (UITableViewCell *c in self.tableView.visibleCells) {
        if (![c isKindOfClass:[CACRecListCell class]]) continue;
        CACRecListCell *cell = (CACRecListCell *)c;
        cell.expanded = (self.expandedPath && [cell.path isEqualToString:self.expandedPath]);
        [cell setNeedsLayout];
    }
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        [self.tableView beginUpdates];
        [self.tableView endUpdates];
    } completion:^(BOOL finished) {
        for (UITableViewCell *c in self.tableView.visibleCells) {
            if (![c isKindOfClass:[CACRecListCell class]]) continue;
            CACRecListCell *cell = (CACRecListCell *)c;
            cell.expanded = (self.expandedPath && [cell.path isEqualToString:self.expandedPath]);
            [cell setNeedsLayout];
        }
        [self updatePlaybackUI];
    }];
}

- (void)togglePath:(NSString *)path {
    if (!path.length) return;
    if (self.playingPath && [self.playingPath isEqualToString:path] && self.player) {
        if (self.player.isPlaying) {
            [self.player pause];
            [self stopTick];
        } else {
            [self.player play];
            [self setExpandedPath:path];    // 继续播 → 重新展开进度条
            [self startTick];
        }
        [self updatePlaybackUI];
        return;
    }

    [self stopPlayback];
    NSError *err = nil;
    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]
                                                             error:&err];
    if (!p) { CRTLog(@"播放失败 %@ err=%@", path.lastPathComponent, err.localizedDescription); return; }
    p.delegate = self;
    @try {
        AVAudioSession *s = [AVAudioSession sharedInstance];
        [s setCategory:AVAudioSessionCategoryPlayback error:NULL];
        [s setActive:YES error:NULL];
    } @catch (NSException *e) {}
    [p prepareToPlay];
    if ([p play]) {
        self.player = p;
        self.playingPath = path;
        [self setExpandedPath:path];        // 点了才展开，符合「不点就折叠」
        [self startTick];
        [self updatePlaybackUI];
        CRTLog(@"播放 %@", path.lastPathComponent);
    }
}

/// 拖进度条：只改当前这一条的时间，不重载整张表（重载会打断拖动）
- (void)seek:(NSTimeInterval)t forPath:(NSString *)path {
    if (!self.player || !self.playingPath) return;
    if (path.length && ![self.playingPath isEqualToString:path]) return;
    NSTimeInterval total = self.player.duration;
    if (total <= 0) return;
    self.player.currentTime = MAX(0.0, MIN(t, total));
    [self updatePlaybackUI];
}

- (void)startTick {
    [self.tick invalidate];
    __weak typeof(self) ws = self;
    self.tick = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) {
        [ws updatePlaybackUI];
    }];
}

- (void)stopTick {
    [self.tick invalidate];
    self.tick = nil;
}

- (void)updatePlaybackUI {
    NSTimeInterval cur = 0;
    BOOL playing = NO;
    if (self.player && self.playingPath) {
        cur = self.player.currentTime;
        playing = self.player.isPlaying;
    }
    for (UITableViewCell *c in self.tableView.visibleCells) {
        if (![c isKindOfClass:[CACRecListCell class]]) continue;
        CACRecListCell *cell = (CACRecListCell *)c;
        BOOL mine = self.playingPath && [cell.path isEqualToString:self.playingPath];
        [cell setPlaying:(mine && playing) current:(mine ? cur : 0)];
    }
}

- (void)stopPlayback {
    @try { if (self.player.isPlaying) [self.player stop]; } @catch (NSException *e) {}
    [self stopTick];
    self.player = nil;
    self.playingPath = nil;
    // 不播了就折叠回参考图那种两行样式（只留标题 / 日期大小 / 圆按钮）
    [self setExpandedPath:nil];
    @try {
        [[AVAudioSession sharedInstance] setActive:NO
                                      withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                            error:NULL];
    } @catch (NSException *e) {}
    [self updatePlaybackUI];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    (void)player; (void)flag;
    [self stopPlayback];
}

#pragma mark 左滑：分享 / 删除

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row >= (NSInteger)self.shown.count) return nil;
    NSDictionary *d = self.shown[(NSUInteger)ip.row];

    UIContextualAction *share =
        [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                title:@"分享"
                                              handler:^(UIContextualAction *a, UIView *v,
                                                        void (^done)(BOOL)) {
        [self shareItem:d source:v];
        done(YES);
    }];
    share.backgroundColor = [UIColor systemGreenColor];

    UIContextualAction *del =
        [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                title:@"删除"
                                              handler:^(UIContextualAction *a, UIView *v,
                                                        void (^done)(BOOL)) {
        [self deleteItem:d];
        done(YES);
    }];
    del.backgroundColor = [UIColor systemRedColor];

    return [UISwipeActionsConfiguration configurationWithActions:@[ del, share ]];
}

- (void)shareItem:(NSDictionary *)d source:(UIView *)src {
    NSString *nice = [NSString stringWithFormat:@"%@-%@.m4a", d[@"title"],
                      [CRTDateText(d[@"date"]) stringByReplacingOccurrencesOfString:@":"
                                                                        withString:@"-"]];
    nice = [nice stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:nice];
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:tmp error:NULL];
    NSError *err = nil;
    if (![fm copyItemAtPath:d[@"path"] toPath:tmp error:&err]) {
        CRTLog(@"分享复制失败 err=%@", err.localizedDescription);
        return;
    }
    UIActivityViewController *av =
        [[UIActivityViewController alloc] initWithActivityItems:@[ [NSURL fileURLWithPath:tmp] ]
                                          applicationActivities:nil];
    av.popoverPresentationController.sourceView = src;
    av.popoverPresentationController.sourceRect = src.bounds;
    [self presentViewController:av animated:YES completion:nil];
    CRTLog(@"分享 %@", nice);
}

/// 删除：列表先乐观移除（点一下立刻消失），文件操作随后异步做。
/// 顺序：本地挪 .Trash → 本地直接删 → 交给 daemon（沙盒拦死时的兜底）。
- (void)deleteItem:(NSDictionary *)d {
    NSString *path = d[@"path"];
    if (!path.length) return;

    NSMutableArray *kept = [NSMutableArray array];
    for (NSDictionary *it in self.items) {
        if (![it[@"path"] isEqualToString:path]) [kept addObject:it];
    }
    self.items = kept;

    if (self.playingPath && [self.playingPath isEqualToString:path]) [self stopPlayback];
    if (self.expandedPath && [self.expandedPath isEqualToString:path])
        [self setExpandedPath:nil];
    [self applyFilter];                     // 立刻从列表消失

    NSString *name = d[@"name"] ?: [path lastPathComponent];
    dispatch_async(dispatch_get_main_queue(), ^{
        NSFileManager *fm = [NSFileManager defaultManager];

        // ① 先试挪进同目录 .Trash（可恢复）
        NSString *trash = [[path stringByDeletingLastPathComponent]
                           stringByAppendingPathComponent:@".Trash"];
        [fm createDirectoryAtPath:trash withIntermediateDirectories:YES attributes:nil error:NULL];
        NSString *dst = [trash stringByAppendingPathComponent:[path lastPathComponent]];
        [fm removeItemAtPath:dst error:NULL];
        if ([fm moveItemAtPath:path toPath:dst error:NULL]) {
            CRTLog(@"删除(移到 .Trash) %@", name);
            [self reloadAll];
            return;
        }

        // ② 挪不动就直接删
        if ([fm removeItemAtPath:path error:NULL]) {
            CRTLog(@"删除(直接删) %@", name);
            [self reloadAll];
            return;
        }

        // ③ 沙盒拦死了：把指令写进自己的 tmp，让 daemon 进来执行
        CRTSendFileCmd(@"delete", path);
        CRTLog(@"删除(已交给 daemon) %@", name);
    });
}
@end

#pragma mark - 替换语音留言 Tab

static BOOL CRTHook(Class cls, SEL sel, IMP newImp, void **origOut) {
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
    if (!own) { class_addMethod(cls, sel, newImp, method_getTypeEncoding(m)); return YES; }
    method_setImplementation(m, newImp);
    return YES;
}

static BOOL gCRTPatched = NO;

/// 替换策略：**保留系统原来的 PHVoicemailNavigationController 实例**，只把它的 root 换掉。
/// 之前是整个 tab 换成自建 UINavigationController，点 tab 时 PhoneTabBarController 会断言/抛异常
/// （崩溃栈：UITabBarController _setSelectedViewControllerAndNotify: → MobilePhone 4 帧 → NSException），
/// 保类不改类型就绕开了它的类型判断，tabBarItem 也还在原 VC 上，不用搬。
static void CRTPatchTabBar(UITabBarController *tbc) {
    if (![CACPrefs boolForKey:@"recTabEnable" def:YES]) return;
    NSArray<UIViewController *> *vcs = tbc.viewControllers;
    if (vcs.count == 0) return;

    NSUInteger idx = NSNotFound;
    for (NSUInteger i = 0; i < vcs.count; i++) {
        UIViewController *vc = vcs[i];
        NSString *title = vc.tabBarItem.title ?: @"";
        NSString *clsName = NSStringFromClass([vc class]);
        if ([title containsString:@"语音"] || [clsName containsString:@"Voicemail"]) { idx = i; break; }
    }
    if (idx == NSNotFound) idx = vcs.count - 1;

    UIViewController *slot = vcs[idx];
    if (![slot isKindOfClass:[UINavigationController class]]) {
        CRTLog(@"第 %lu 个 tab 不是导航控制器（%@），跳过", (unsigned long)idx,
               NSStringFromClass([slot class]));
        return;
    }
    UINavigationController *nav = (UINavigationController *)slot;
    if ([nav.viewControllers.firstObject isKindOfClass:[CACRecordingsViewController class]]) return;  // 已替换

    CACRecordingsViewController *list = [[CACRecordingsViewController alloc] init];
    [nav setViewControllers:@[ list ] animated:NO];
    nav.tabBarItem.title = @"录音文件";
    if (@available(iOS 13.0, *))
        nav.tabBarItem.image = [UIImage systemImageNamed:@"waveform"];

    if (!gCRTPatched) {
        gCRTPatched = YES;
        CRTLog(@"已在原导航控制器内换成录音文件（第 %lu 个，类=%@）",
               (unsigned long)idx, NSStringFromClass([nav class]));
    }
}

static void (*gCRTOrigVDA)(id, SEL, BOOL) = NULL;

static void CRTViewDidAppear(id self, SEL _cmd, BOOL animated) {
    if (gCRTOrigVDA) gCRTOrigVDA(self, _cmd, animated);
    @try { CRTPatchTabBar((UITabBarController *)self); }
    @catch (NSException *e) { CRTLog(@"替换异常 %@", e.reason); }
}

static void (*gCRTOrigVDL)(id, SEL) = NULL;

static void CRTViewDidLoad(id self, SEL _cmd) {
    if (gCRTOrigVDL) gCRTOrigVDL(self, _cmd);
    @try { CRTPatchTabBar((UITabBarController *)self); }
    @catch (NSException *e) { CRTLog(@"替换异常(load) %@", e.reason); }
}

/// MobilePhone 沙盒写不了 /var/mobile/Library/Preferences（CACCrash 的固定路径），
/// 这里换到 /var/jb/usr/share/callassist/，Tab 切换崩溃时能直接读到异常原因。
static void CACMPUncaughtHandler(NSException *e) {
    @try {
        NSString *s = [NSString stringWithFormat:@"\n=== %@ %@ pid=%d\n原因：%@\n调用栈：\n%@\n",
                       [NSDate date], e.name ?: @"(无名)", getpid(), e.reason ?: @"(无原因)",
                       [[e callStackSymbols] componentsJoinedByString:@"\n"]];
        int fd = open("/var/jb/usr/share/callassist/crash-MobilePhone.log",
                      O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (fd >= 0) {
            const char *u = [s UTF8String];
            if (u) write(fd, u, strlen(u));
            close(fd);
        }
    } @catch (NSException *x) {}
}

void CACRecordingsTabInstall(void) {
    static BOOL installed = NO;
    if (installed) return;
    installed = YES;

    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"";
    if (![bid isEqualToString:@"com.apple.mobilephone"] &&
        ![pname isEqualToString:@"MobilePhone"]) {
        installed = NO;
        return;
    }
    Class cls = NSClassFromString(@"PhoneTabBarController");
    if (!cls) {
        CRTLog(@"⚠️ PhoneTabBarController 不存在，无法替换语音留言");
        installed = NO;
        return;
    }
    NSSetUncaughtExceptionHandler(&CACMPUncaughtHandler);
    CRTHook(cls, @selector(viewDidAppear:), (IMP)CRTViewDidAppear,
            (void **)&gCRTOrigVDA);
    CRTHook(cls, @selector(viewDidLoad), (IMP)CRTViewDidLoad,
            (void **)&gCRTOrigVDL);
    CRTLog(@"已安装（recTabEnable=%d）",
           (int)[CACPrefs boolForKey:@"recTabEnable" def:YES]);
}
