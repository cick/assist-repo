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
#import "CACRecordName.h"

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
/// ★ v0.9.207：指令写进队列目录，一条一个文件。
///   以前所有删除都覆盖同一个 cac_filecmd.plist，批量/全选只剩最后一条有效。
static BOOL CRTSendFileCmd(NSString *action, NSString *path) {
    if (!action.length || !path.length) return NO;
    // ★ 电话 App 的沙盒：共享目录写不了；写偏好会被重定向到自己的容器。
    //   指令就落在**自己的 tmp**里，daemon 凭容器访问权限进来捞。
    NSDictionary *d = @{ @"action": action, @"path": path,
                         @"ts": @([[NSDate date] timeIntervalSince1970]) };
    static NSInteger seq = 0;
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac_filecmd.d"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *f = [dir stringByAppendingPathComponent:
                   [NSString stringWithFormat:@"%.6f-%d-%ld.plist",
                    [[NSDate date] timeIntervalSince1970], getpid(), (long)(++seq)]];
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

/// `主号-来电-张三-13800138000_20261201-113500.m4a` → 标题 / 卡 / 方向 / 时间
/// ★ v0.9.296：统一走 CACRNParse（4 段），旧文件名（3 段 / `呼出-xxx`）也能解析。
static NSDictionary *CRTParseName(NSString *name) {
    NSDictionary *p = CACRNParse(name);
    NSString *stamp   = p[@"stamp"] ?: @"";
    BOOL      full    = [p[@"isFull"] boolValue];
    NSString *card    = p[@"card"] ?: @"电话";
    NSString *dir     = p[@"dir"] ?: @"";
    NSString *contact = p[@"contact"] ?: @"未知号码";
    NSString *phone   = p[@"phone"] ?: @"";
    if ([phone isEqualToString:@"无号码"] || [phone isEqualToString:@"未知"]) phone = @"";
    if (!contact.length) contact = @"未知号码";
    // ★ v0.9.298：文件名里的联系人段退化成号码时（落盘那一刻还没拿到号码），
    //   显示前回通讯录补名字 —— 通讯录没有才继续显示号码。
    contact = CACRNResolveContact(contact, phone);

    // 标题：联系人，号码与联系人不同时补上号码（不在通讯录的名字=号码，就不重复显示）
    NSString *title = contact;
    if (full && phone.length && ![phone isEqualToString:contact])
        title = [NSString stringWithFormat:@"%@-%@", contact, phone];
    if (!title.length) title = @"未知号码";

    NSDate *date = nil;
    if (stamp.length >= 15) {
        NSDateFormatter *df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyyMMdd-HHmmss";
        date = [df dateFromString:stamp];
    }
    return @{ @"title": title, @"card": card, @"contact": contact, @"phone": phone,
              @"isFull": @(full), @"stamp": stamp, @"date": date ?: (id)[NSNull null],
              @"outgoing": @([dir isEqualToString:@"去电"]), @"hasDir": @(dir.length > 0),
              @"name": name };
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

/// 「周一」…「周日」。不依赖 locale（EEE 在部分语言下会变成 Mon / 月），
/// 录音列表里的星期必须固定中文。
static NSString *CRTWeekdayText(NSDate *d) {
    if (![d isKindOfClass:[NSDate class]]) return @"";
    static NSArray<NSString *> *names = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[@"周日", @"周一", @"周二", @"周三", @"周四", @"周五", @"周六"];
    });
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSInteger w = [cal component:NSCalendarUnitWeekday fromDate:d];   // 1=周日
    if (w < 1 || w > 7) return @"";
    return names[(NSUInteger)(w - 1)];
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

/// ★ v0.9.202：设置里一改「星期文字颜色」就重画列表 ——
/// 电话 App 不用重开，退回设置再进来就是新颜色。
static void CRTListPrefsChanged(CFNotificationCenterRef c, void *obs, CFStringRef name,
                                const void *obj, CFDictionaryRef info) {
    CACRecordingsViewController *vc = (__bridge CACRecordingsViewController *)obs;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [vc.tableView reloadData]; } @catch (NSException *e) {}
    });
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
    NSString *card = d[@"card"] ?: @"";
    if ([d[@"isFull"] boolValue] && card.length) {
        // ★ v0.9.296：与文件名同构 —— 主号-去电-张三-13800138000
        title = [NSString stringWithFormat:@"%@-%@-%@", card, outgoing ? @"去电" : @"来电", title];
    } else if (hasDir) {
        title = [NSString stringWithFormat:@"%@-%@", outgoing ? @"呼出" : @"呼入", title];
    }
    self.titleLab.text = title;

    self.dirIcon.hidden = !hasDir;
    if (hasDir) {
        UIImageSymbolConfiguration *cfg =
            [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
        self.dirIcon.image = [UIImage systemImageNamed:(outgoing ? @"arrow.up.right" : @"arrow.down.left")
                                     withConfiguration:cfg];
        self.dirIcon.tintColor = outgoing ? [UIColor systemGreenColor] : [UIColor systemBlueColor];
    }

    // ★ 第二行固定「日期 + 星期 + 大小」，不随播放变化，折叠态才和参考图一致。
    //   v0.9.202：星期几用设置里 recWeekColor 的颜色单独着色（默认橙）。
    NSString *week = CRTWeekdayText(d[@"date"]);
    NSString *meta = week.length
        ? [NSString stringWithFormat:@"日期:%@ %@ 大小:%@", self.dateText ?: @"--", week, self.sizeText ?: @"--"]
        : [NSString stringWithFormat:@"日期:%@ 大小:%@", self.dateText ?: @"--", self.sizeText ?: @"--"];
    UIFont  *metaFont = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular];
    UIColor *metaColor = [UIColor secondaryLabelColor];
    NSMutableAttributedString *as =
        [[NSMutableAttributedString alloc] initWithString:meta
                                               attributes:@{ NSFontAttributeName: metaFont,
                                                             NSForegroundColorAttributeName: metaColor }];
    if (week.length) {
        NSRange wr = [meta rangeOfString:week options:NSBackwardsSearch];
        if (wr.location != NSNotFound) {
            UIColor *wc = [CACPrefs colorForKey:@"recWeekColor"
                                            def:[UIColor systemOrangeColor]] ?: [UIColor systemOrangeColor];
            [as addAttributes:@{
                NSForegroundColorAttributeName: wc,
                NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:11
                                                                     weight:UIFontWeightSemibold],
            } range:wr];
        }
    }
    self.metaLab.attributedText = as;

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
    // ★ v0.9.202：星期颜色改完立即生效
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)(self), CRTListPrefsChanged,
                                    CFSTR("com.dev.callassiststatusbar/prefs"), NULL,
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
    // ★ v0.9.207：标题里带条数（用户要求「录音文件里也要统计条数」）
    self.title = [NSString stringWithFormat:@"录音文件（%lu 条）", (unsigned long)self.items.count];
    // ★ v0.9.205：条数变化才记一行，用来区分「tab 被系统顶掉」和「列表真的读不到文件」
    static NSInteger lastCount = -1;
    NSInteger n = (NSInteger)self.items.count;
    if (n != lastCount) {
        lastCount = n;
        CRTLog(@"列表刷新 %ld 条（目录 %@）", (long)n, kCRTDir);
    }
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
    // ★ v0.9.297：分享名必须与落盘规则一致【卡】-【方向】-【联系人】-【电话】_时间戳，
    //   而且一律按解析出来的四个字段重建，不再直接复用原文件名 ——
    //   历史文件的卡段可能被写成「电话」（微信录音），重建才会变成「微信音频」。
    NSString *card    = d[@"card"] ?: @"电话";
    NSString *contact = d[@"contact"] ?: (d[@"title"] ?: @"未知号码");
    NSString *phone   = d[@"phone"] ?: @"";
    NSDate   *when    = [d[@"date"] isKindOfClass:[NSDate class]] ? d[@"date"] : [NSDate date];
    contact = CACRNResolveContact(contact, phone);      // ★ v0.9.298 通讯录补名
    NSString *nice = CACRNBaseNameFull(card, d[@"outgoing"] && [d[@"outgoing"] boolValue] ? @"去电" : @"来电",
                                       contact, phone, when);
    nice = [nice stringByAppendingPathExtension:@"m4a"];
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
// ★ v0.9.198：开关必须「立即」生效，所以替换时把原 tab 的 VC / 标题 / 图标存起来，关掉时原样还原。
static const void *kCRTOrigVCs   = &kCRTOrigVCs;
static const void *kCRTOrigTitle = &kCRTOrigTitle;
static const void *kCRTOrigImage = &kCRTOrigImage;

/// 还原成系统的「语音留言」
static void CRTRestoreTab(UITabBarController *tbc) {
    for (UIViewController *vc in tbc.viewControllers) {
        NSArray *orig = objc_getAssociatedObject(vc, kCRTOrigVCs);
        if (!orig) continue;
        if ([vc isKindOfClass:[UINavigationController class]]) {
            [(UINavigationController *)vc setViewControllers:orig animated:NO];
        }
        NSString *t  = objc_getAssociatedObject(vc, kCRTOrigTitle);
        UIImage  *im = objc_getAssociatedObject(vc, kCRTOrigImage);
        vc.tabBarItem.title = t;
        vc.tabBarItem.image = im;
        objc_setAssociatedObject(vc, kCRTOrigVCs,   nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(vc, kCRTOrigTitle, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(vc, kCRTOrigImage, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CRTLog(@"开关关闭 → 已还原「%@」", t ?: @"(nil)");
    }
}

/// 录音文件 Tab 的总开关：以「集成录音管理」recManage 为准（默认开）。
/// 老配置只写过 recTabEnable 的，仍然按老键生效 —— 两个键在设置侧是同步写的。
static BOOL CRTTabEnabled(void) {
    if ([CACPrefs hasKey:@"recManage"]) return [CACPrefs boolForKey:@"recManage" def:YES];
    return [CACPrefs boolForKey:@"recTabEnable" def:YES];
}

// ★ v0.9.207：隐藏「个人收藏」标签页（TrollRecorder 同款开关）。
static const void *kCRTFavVC  = &kCRTFavVC;
static const void *kCRTFavIdx = &kCRTFavIdx;

static BOOL CRTIsFavoritesVC(UIViewController *vc) {
    if (!vc) return NO;
    // ★ v0.9.210：放宽到「类名 / 导航栈顶类名 / tab 标题 / 导航栏标题」四处找。
    //   之前只看 vc 自己的类名 + tabBarItem.title —— iOS 16 里 tab 装的通常是
    //   UINavigationController，标题由里面那个 VC 设，tabBarItem.title 可能是 nil，
    //   于是永远判不中、日志里连一行「隐藏个人收藏」都没有。
    NSMutableArray<NSString *> *hay = [NSMutableArray array];
    [hay addObject:NSStringFromClass([vc class]) ?: @""];
    [hay addObject:vc.tabBarItem.title ?: @""];
    [hay addObject:vc.title ?: @""];
    [hay addObject:vc.tabBarItem.accessibilityLabel ?: @""];
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UIViewController *top = ((UINavigationController *)vc).viewControllers.firstObject;
        if (top) {
            [hay addObject:NSStringFromClass([top class]) ?: @""];
            [hay addObject:top.title ?: @""];
            [hay addObject:top.tabBarItem.title ?: @""];
            [hay addObject:top.navigationItem.title ?: @""];
        }
    }
    for (NSString *s in hay) {
        NSString *l = s.lowercaseString;
        if (!l.length) continue;
        if ([l containsString:@"favorite"]) return YES;
        if ([l containsString:@"收藏"] || [l containsString:@"常用"]) return YES;
    }
    return NO;
}

/// 把当前 tab 结构写进日志（限频 3 秒）。收藏为什么没藏掉，看这一行就够了。
static void CRTDumpTabs(UITabBarController *tbc, NSString *tag) {
    static NSTimeInterval last = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - last < 3.0) return;
    last = now;

    NSMutableString *s = [NSMutableString stringWithFormat:
        @"[tabs] %@ count=%lu selected=%ld items=%lu\n",
        tag, (unsigned long)tbc.viewControllers.count,
        (long)tbc.selectedIndex, (unsigned long)tbc.tabBar.items.count];
    NSUInteger i = 0;
    for (UIViewController *vc in tbc.viewControllers) {
        NSString *topCls = @"-";
        NSString *topTitle = @"-";
        if ([vc isKindOfClass:[UINavigationController class]]) {
            UIViewController *t = ((UINavigationController *)vc).viewControllers.firstObject;
            topCls = t ? NSStringFromClass([t class]) : @"(空栈)";
            topTitle = t.title ?: @"(nil)";
        }
        [s appendFormat:@"  #%lu cls=%@ itemTitle='%@' title='%@' top=%@/%@\n",
         (unsigned long)i, NSStringFromClass([vc class]),
         vc.tabBarItem.title ?: @"(nil)", vc.title ?: @"(nil)", topCls, topTitle];
        i++;
    }
    for (UITabBarItem *it in tbc.tabBar.items) {
        [s appendFormat:@"  item '%@' tag=%ld enabled=%d\n",
         it.title ?: @"(nil)", (long)it.tag, (int)it.enabled];
    }
    CRTLog(@"%@", s);
}

/// ★ v0.9.214：以前恢复靠 objc_setAssociatedObject 挂在 tbc 上，
///   而 tbc 一重建（App 重启 / 系统重新装配）关联对象就没了 → 开关关掉也回不来，
///   这就是「关都关不掉」。改成静态持有系统装配时的完整数组，同进程内随时能还原。
static NSArray<UIViewController *> *gCRTFavOriginVCs = nil;
static NSUInteger gCRTFavOriginIdx = 0;

/// hide=YES 时把收藏 tab 摘掉；hide=NO 时插回原位。
/// 系统每次重建 viewControllers 都会把收藏装回去，所以这里只在「该藏却没藏」时才动手。
static void CRTApplyFavorites(UITabBarController *tbc, BOOL hide) {
    @try {
        NSArray<UIViewController *> *cur = tbc.viewControllers;
        if (cur.count == 0) return;
        NSMutableArray<UIViewController *> *vcs = [cur mutableCopy];

        if (hide) {
            NSUInteger idx = NSNotFound;
            for (NSUInteger i = 0; i < vcs.count; i++) {
                if (CRTIsFavoritesVC(vcs[i])) { idx = i; break; }
            }
            if (idx == NSNotFound) {
                // ★ v0.9.210：以前这里静默 return，导致「开关打开但收藏还在」时
                //   日志里一条线索都没有。现在明确记一笔（限频交给 dump 那边）。
                static NSTimeInterval lastMiss = 0;
                NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
                if (now - lastMiss > 5.0) {
                    lastMiss = now;
                    CRTLog(@"要隐藏收藏，但没在 viewControllers 里认出来");
                }
                return;                                        // 已经藏好了
            }
            // ★ v0.9.208：如果当前正停在「个人收藏」页，先切到第一个 tab 再摘，
            //   否则把正在显示的 VC 从 tabbar 里摘掉，MobilePhone 有概率抛异常。
            if (tbc.selectedViewController == vcs[idx] && vcs.count > 1) {
                tbc.selectedIndex = 0;
            }
            objc_setAssociatedObject(tbc, kCRTFavVC, vcs[idx], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(tbc, kCRTFavIdx, @(idx), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            // 记下系统装配时的完整数组，供「关掉开关」时原样还原
            gCRTFavOriginVCs = [cur copy];
            gCRTFavOriginIdx = idx;

            NSInteger selBefore = (NSInteger)tbc.selectedIndex;
            [vcs removeObjectAtIndex:idx];
            tbc.viewControllers = vcs;

            // ★ v0.9.214：摘掉之后 selectedIndex 会错位/越界 —— 这正是
            //   0.9.210~212「看不到拨号键盘」的真正原因（系统记住的选中项
            //   指向了不存在的下标，tab 内容是空白）。这里显式钳回去。
            NSInteger sel = selBefore;
            if (sel == (NSInteger)idx) sel = (idx > 0 ? (NSInteger)idx - 1 : 0);
            else if (sel > (NSInteger)idx) sel -= 1;
            if (sel < 0 || sel >= (NSInteger)vcs.count) sel = 0;
            tbc.selectedIndex = (NSUInteger)sel;
            CRTLog(@"隐藏「个人收藏」tab（原第 %lu 个，剩 %lu 个，选中 %ld→%ld）",
                   (unsigned long)idx, (unsigned long)vcs.count,
                   (long)selBefore, (long)sel);
        } else {
            UIViewController *saved = objc_getAssociatedObject(tbc, kCRTFavVC);

            if (!saved) {
                // 关联对象丢了（tbc 重建过）：用系统装配时记下的完整数组原样还原
                if (gCRTFavOriginVCs.count && gCRTFavOriginVCs.count == cur.count + 1) {
                    NSInteger selBefore = (NSInteger)tbc.selectedIndex;
                    tbc.viewControllers = gCRTFavOriginVCs;
                    NSInteger sel = selBefore;
                    if (sel >= (NSInteger)gCRTFavOriginIdx) sel += 1;
                    if (sel < 0 || sel >= (NSInteger)gCRTFavOriginVCs.count) sel = 0;
                    tbc.selectedIndex = (NSUInteger)sel;
                    CRTLog(@"恢复「个人收藏」tab（用装配缓存，%lu 个）",
                           (unsigned long)gCRTFavOriginVCs.count);
                }
                return;
            }
            if ([vcs containsObject:saved]) {
                objc_setAssociatedObject(tbc, kCRTFavVC, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                return;
            }
            NSNumber *n = objc_getAssociatedObject(tbc, kCRTFavIdx);
            NSUInteger at = MIN(n.unsignedIntegerValue, vcs.count);
            [vcs insertObject:saved atIndex:at];
            tbc.viewControllers = vcs;
            objc_setAssociatedObject(tbc, kCRTFavVC, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CRTLog(@"恢复「个人收藏」tab 到第 %lu 个", (unsigned long)at);
        }
    } @catch (NSException *e) {
        CRTLog(@"收藏 tab 处理异常 %@", e.reason ?: @"?");
    }
}

#pragma mark - 隐藏通讯录 / 隐藏录音文件 tab（v0.9.293，各自独立）
static const void *kCRTHiddenTabs = &kCRTHiddenTabs;   // 关联到 tbc：@{@"C":{vc,idx}, @"R":{vc,idx}}

static BOOL CRTVCIsContacts(UIViewController *vc) {
    if (!vc) return NO;
    NSString *cn = NSStringFromClass([vc class]) ?: @"";
    if ([cn containsString:@"PHContactsViewController"]) return YES;
    if ([cn containsString:@"Contacts"] && [cn containsString:@"ViewController"]) return YES;
    NSMutableArray *hay = [NSMutableArray arrayWithObjects:cn, vc.title ?: @"", vc.tabBarItem.title ?: @"", nil];
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UIViewController *top = ((UINavigationController *)vc).viewControllers.firstObject;
        if (top) { [hay addObject:NSStringFromClass([top class])]; [hay addObject:top.title ?: @""]; }
    }
    for (NSString *t in hay) {
        NSString *l = t.lowercaseString;
        if ([l containsString:@"通讯录"] || [l containsString:@"通訊錄"] ||
            [l containsString:@"contacts"]) return YES;
    }
    return NO;
}

static BOOL CRTVCIsRecordingsTab(UIViewController *vc) {
    if (!vc) return NO;
    NSString *cn = NSStringFromClass([vc class]) ?: @"";
    NSMutableArray *hay = [NSMutableArray arrayWithObjects:cn, vc.title ?: @"", vc.tabBarItem.title ?: @"", nil];
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UIViewController *top = ((UINavigationController *)vc).viewControllers.firstObject;
        if (top) { [hay addObject:NSStringFromClass([top class])]; [hay addObject:top.title ?: @""]; }
    }
    for (NSString *t in hay) {
        NSString *l = t.lowercaseString;
        if ([l containsString:@"voicemail"] || [l containsString:@"录音文件"] ||
            [l containsString:@"語音留言"] || [l containsString:@"语音留言"]) return YES;
    }
    return NO;
}


#pragma mark - 原生底栏拖动排序（v0.9.295）

/// 把 tab VC 归到四类之一（与设置页 recTabOrder 的 id 一致）
static NSString *CRTOrderKeyOfVC(UIViewController *vc) {
    if (!vc) return nil;
    if (CRTVCIsContacts(vc))       return @"contacts";
    if (CRTVCIsRecordingsTab(vc))  return @"recordings";
    NSString *cn = NSStringFromClass([vc class]) ?: @"";
    NSMutableArray *hay = [NSMutableArray arrayWithObjects:cn, vc.title ?: @"", vc.tabBarItem.title ?: @"", nil];
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UIViewController *top = ((UINavigationController *)vc).viewControllers.firstObject;
        if (top) { [hay addObject:NSStringFromClass([top class])]; [hay addObject:top.title ?: @""]; }
    }
    for (NSString *t in hay) {
        NSString *l = t.lowercaseString;
        if ([l containsString:@"recents"] || [l containsString:@"最近通话"]) return @"recents";
        if ([l containsString:@"keypad"]  || [l containsString:@"拨号键盘"]) return @"keypad";
    }
    return nil;
}

/// ★ 只在悬浮底栏关闭时按 recTabOrder 重排原生 tab。悬浮栏开启时原生 tab 是透明的，
///   顺序无所谓，交给胶囊自己的 suspendTabOrder，避免两套排序互相打架。
///   幂等：已经是目标顺序就不动，避免每 1.5s 定时器反复 setViewControllers 引起闪烁。
static void CRTApplyTabOrder(UITabBarController *tbc) {
    if ([CACPrefs boolForKey:@"suspendBar" def:YES]) return;
    NSArray *raw = [CACPrefs arrayForKey:@"recTabOrder" def:nil];
    if (![raw isKindOfClass:[NSArray class]] || raw.count < 2) return;
    NSArray<UIViewController *> *cur = tbc.viewControllers;
    if (cur.count < 2) return;

    NSUInteger selBefore = (NSInteger)tbc.selectedIndex;
    UIViewController *selVC = (selBefore < cur.count) ? cur[selBefore] : nil;

    NSMutableArray<UIViewController *> *sorted = [NSMutableArray array];
    // 先按用户顺序放
    for (NSString *key in raw) {
        if (![key isKindOfClass:[NSString class]]) continue;
        for (UIViewController *vc in cur) {
            if ([sorted containsObject:vc]) continue;
            NSString *k = CRTOrderKeyOfVC(vc);
            if (k && [k isEqualToString:key]) { [sorted addObject:vc]; break; }
        }
    }
    // 没识别出来的 tab 按原相对顺序追加到末尾，绝不丢 tab
    for (UIViewController *vc in cur) {
        if (![sorted containsObject:vc]) [sorted addObject:vc];
    }
    if (sorted.count != cur.count) return;             // 异常保护
    BOOL same = YES;
    for (NSUInteger i = 0; i < cur.count; i++) {
        if (cur[i] != sorted[i]) { same = NO; break; }
    }
    if (same) return;                                   // 已经排好，不重复 set

    @try {
        tbc.viewControllers = sorted;
        // 保持选中同一个 VC（而不是同一个下标）
        NSUInteger newSel = selVC ? [sorted indexOfObject:selVC] : NSNotFound;
        if (newSel == NSNotFound || newSel >= sorted.count) newSel = 0;
        tbc.selectedIndex = newSel;
        CRTLog(@"按 recTabOrder 重排原生 tab：选中 %lu→%lu（%lu 项）",
               (unsigned long)selBefore, (unsigned long)newSel, (unsigned long)sorted.count);
    } @catch (NSException *e) {
        CRTLog(@"recTabOrder 重排异常 %@", e.reason ?: @"?");
    }
}

/// hide=YES 摘掉对应 tab；hide=NO 插回原位。selectedIndex 全程钳制，避免空白页。
static void CRTApplyHideTab(UITabBarController *tbc, BOOL contacts, BOOL hide) {
    if (!tbc) return;
    @try {
        NSArray *cur = tbc.viewControllers;
        if (!cur.count) return;
        NSMutableArray *vcs = [cur mutableCopy];
        NSUInteger idx = NSNotFound;
        for (NSUInteger i = 0; i < vcs.count; i++) {
            BOOL hit = contacts ? CRTVCIsContacts(vcs[i]) : CRTVCIsRecordingsTab(vcs[i]);
            if (hit) { idx = i; break; }
        }
        NSString *key = contacts ? @"C" : @"R";
        NSString *label = contacts ? @"通讯录" : @"录音文件";
        NSMutableDictionary *hidden = objc_getAssociatedObject(tbc, kCRTHiddenTabs);
        if (!hidden) {
            hidden = [NSMutableDictionary dictionary];
            objc_setAssociatedObject(tbc, kCRTHiddenTabs, hidden, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        NSInteger selBefore = (NSInteger)tbc.selectedIndex;

        if (hide) {
            if (idx == NSNotFound) return;              // 已经藏好
            UIViewController *victim = vcs[idx];
            hidden[key] = @{ @"vc": victim, @"idx": @(idx) };
            [vcs removeObjectAtIndex:idx];
            tbc.viewControllers = vcs;
            NSInteger sel = selBefore;
            if (sel == (NSInteger)idx) sel = (idx > 0 ? (NSInteger)idx - 1 : 0);
            else if (sel > (NSInteger)idx) sel -= 1;
            if (sel < 0 || sel >= (NSInteger)vcs.count) sel = 0;
            tbc.selectedIndex = (NSUInteger)sel;
            CRTLog(@"隐藏「%@」tab（原第 %lu 个，剩 %lu，选中 %ld→%ld）",
                   label, (unsigned long)idx, (unsigned long)vcs.count, (long)selBefore, (long)sel);
        } else {
            NSDictionary *saved = hidden[key];
            if (!saved) return;                          // 没藏过 / tbc 重建过（系统已还原）
            UIViewController *vc = saved[@"vc"];
            if ([vcs containsObject:vc]) { [hidden removeObjectForKey:key]; return; }
            NSUInteger at = MIN([saved[@"idx"] unsignedIntegerValue], vcs.count);
            [vcs insertObject:vc atIndex:at];
            tbc.viewControllers = vcs;
            NSInteger sel = selBefore;
            if (sel >= (NSInteger)at) sel += 1;
            if (sel < 0 || sel >= (NSInteger)vcs.count) sel = 0;
            tbc.selectedIndex = (NSUInteger)sel;
            [hidden removeObjectForKey:key];
            CRTLog(@"恢复「%@」tab 到第 %lu 个（选中 %ld→%ld）",
                   label, (unsigned long)at, (long)selBefore, (long)sel);
        }
    } @catch (NSException *e) {
        CRTLog(@"隐藏 tab 异常 %@", e.reason ?: @"?");
    }
}

/// ★ v0.9.211：真机上这台 iOS 16 的电话 App **没有「个人收藏」tab**
///   （底部只有 最近通话 / 通讯录 / 拨号键盘 / 语音留言 四项），
///   「个人收藏」是「最近通话」页顶部那一行头像条（PHFavoritesViewController /
///   tableView 的 tableHeaderView）。所以隐藏必须落到那个 view 上，
///   摘 tab 的老逻辑在 iOS 16 上永远认不出来。
static BOOL CRTViewLooksFavorites(UIView *v) {
    if (!v) return NO;
    NSMutableString *hay = [NSMutableString stringWithString:NSStringFromClass([v class])];
    if (v.accessibilityLabel.length)      [hay appendFormat:@" %@", v.accessibilityLabel];
    if (v.accessibilityIdentifier.length) [hay appendFormat:@" %@", v.accessibilityIdentifier];
    NSString *l = hay.lowercaseString;
    return ([l containsString:@"favorite"] || [l containsString:@"收藏"]);
}

static UITableView *CRTFindTableView(UIView *v, int depth) {
    if (!v || depth > 6) return nil;
    if ([v isKindOfClass:[UITableView class]]) return (UITableView *)v;
    for (UIView *s in v.subviews) {
        UITableView *t = CRTFindTableView(s, depth + 1);
        if (t) return t;
    }
    return nil;
}

static const void *kCRTFavRowH = &kCRTFavRowH;

/// 在「最近通话」页里把收藏那一行藏掉 / 还原。
static void CRTApplyFavoritesRow(UITabBarController *tbc, BOOL hide) {
    if (!tbc) return;
    for (UIViewController *vc in tbc.viewControllers) {
        NSArray<UIViewController *> *stack = @[ vc ];
        if ([vc isKindOfClass:[UINavigationController class]])
            stack = ((UINavigationController *)vc).viewControllers;
        for (UIViewController *c in stack) {
            NSString *cn = NSStringFromClass([c class]);
            if (![cn containsString:@"Recents"]) continue;

            // ① 收藏行如果是嵌进来的子控制器
            for (UIViewController *ch in c.childViewControllers) {
                if (!(CRTViewLooksFavorites(ch.view) || CRTIsFavoritesVC(ch))) continue;
                if (ch.view.hidden == hide) continue;
                ch.view.hidden = hide;
                CRTLog(@"[fav-row] child %@ hidden=%d", NSStringFromClass([ch class]), (int)hide);
            }

            // ② 收藏行如果是 tableView 的 tableHeaderView
            UITableView *tv = CRTFindTableView(c.view, 0);
            UIView *hv = tv.tableHeaderView;
            if (hv && CRTViewLooksFavorites(hv)) {
                if (hide) {
                    if (hv.hidden && objc_getAssociatedObject(hv, kCRTFavRowH)) continue; // 已收好
                    if (!objc_getAssociatedObject(hv, kCRTFavRowH)) {
                        objc_setAssociatedObject(hv, kCRTFavRowH, @(hv.frame.size.height),
                                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    }
                    hv.hidden = YES;
                    CGRect f = hv.frame;
                    f.size.height = 0;
                    hv.frame = f;
                    tv.tableHeaderView = hv;      // 重新赋值才会重排
                    CRTLog(@"[fav-row] tableHeaderView %@ 已收成 0（原高 %@）",
                           NSStringFromClass([hv class]), objc_getAssociatedObject(hv, kCRTFavRowH));
                } else {
                    NSNumber *h = objc_getAssociatedObject(hv, kCRTFavRowH);
                    if (h) {
                        CGRect f = hv.frame;
                        f.size.height = h.doubleValue;
                        hv.frame = f;
                        hv.hidden = NO;
                        tv.tableHeaderView = hv;
                        objc_setAssociatedObject(hv, kCRTFavRowH, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        CRTLog(@"[fav-row] tableHeaderView 已还原高度 %.1f", h.doubleValue);
                    }
                }
            }
        }
    }
}

/// 把「最近通话」页的结构写进日志（限频 5 秒），收藏行到底长什么样一看就知道。
static void CRTDumpRecents(UITabBarController *tbc) {
    static NSTimeInterval last = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - last < 5.0) return;
    last = now;

    for (UIViewController *vc in tbc.viewControllers) {
        NSArray<UIViewController *> *stack = @[ vc ];
        if ([vc isKindOfClass:[UINavigationController class]])
            stack = ((UINavigationController *)vc).viewControllers;
        for (UIViewController *c in stack) {
            NSString *cn = NSStringFromClass([c class]);
            if (![cn containsString:@"Recents"]) continue;

            NSMutableString *s = [NSMutableString stringWithFormat:@"[recents] %@\n", cn];
            for (UIViewController *ch in c.childViewControllers) {
                [s appendFormat:@"  child %@ view=%@ frame=%@ hidden=%d\n",
                 NSStringFromClass([ch class]), NSStringFromClass([ch.view class]),
                 NSStringFromCGRect(ch.view.frame), (int)ch.view.hidden];
            }
            UITableView *tv = CRTFindTableView(c.view, 0);
            [s appendFormat:@"  tableView=%@ header=%@ frame=%@\n",
             tv ? NSStringFromClass([tv class]) : @"(无)",
             tv.tableHeaderView ? NSStringFromClass([tv.tableHeaderView class]) : @"(无)",
             tv.tableHeaderView ? NSStringFromCGRect(tv.tableHeaderView.frame) : @"-"];
            if (tv.tableHeaderView) {
                NSInteger n = 0;
                for (UIView *v in tv.tableHeaderView.subviews) {
                    if (n++ > 12) break;
                    [s appendFormat:@"    hsub %@ frame=%@ label='%@'\n",
                     NSStringFromClass([v class]), NSStringFromCGRect(v.frame),
                     v.accessibilityLabel ?: @""];
                }
            }
            CRTLog(@"%@", s);
        }
    }
}

static void CRTPatchTabBar(UITabBarController *tbc) {
    // ★ v0.9.294 职责拆分：悬浮底栏开启时，底栏由胶囊接管，
    //   「通话录音设置」里的隐藏开关只管关闭胶囊后的原生底栏，此刻一律不摘原生 tab，
    //   否则索引会错位、胶囊面板与录音入口都会对不上。
    BOOL suspended = [CACPrefs boolForKey:@"suspendBar" def:YES];
    BOOL hideFav = suspended ? NO : [CACPrefs boolForKey:@"recHideFavorites" def:NO];
    BOOL hideContacts = suspended ? NO : [CACPrefs boolForKey:@"recHideContacts" def:NO];
    BOOL hideRecordings = suspended ? NO : [CACPrefs boolForKey:@"recHideRecordings" def:NO];

    if (!CRTTabEnabled()) {
        CRTRestoreTab(tbc);
        CRTApplyFavorites(tbc, NO);
        CRTApplyFavoritesRow(tbc, NO);
        CRTApplyHideTab(tbc, YES, hideContacts);
        CRTApplyHideTab(tbc, NO, hideRecordings);
        if (!suspended) CRTApplyTabOrder(tbc);   // v0.9.295 排序放在隐藏之后
        return;
    }
    CRTDumpTabs(tbc, @"patch");
    // ★ v0.9.211：iOS 16 的「个人收藏」不在 tab 上，在「最近通话」页顶部
    CRTApplyFavoritesRow(tbc, hideFav);
    CRTDumpRecents(tbc);
    // ★ v0.9.207：先把「个人收藏」按开关藏 / 显，再取一次 vcs
    CRTApplyFavorites(tbc, hideFav);
    CRTApplyHideTab(tbc, YES, hideContacts);
    CRTApplyHideTab(tbc, NO, hideRecordings);
    if (!suspended) CRTApplyTabOrder(tbc);       // v0.9.295 排序放在隐藏之后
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
    UIViewController *top = nav.viewControllers.firstObject;
    if ([top isKindOfClass:[CACRecordingsViewController class]]) return;  // 已替换

    // ★ v0.9.205：被系统换回去了要能看见（限频 2 秒，避免守护定时器刷屏）。
    //   通话 App 划掉重开时，系统偶尔会在我们 patch 之后再 setViewControllers:
    //   一次，把「录音文件」顶掉 —— 用户看到的就是空的系统语音留言。
    {
        static NSTimeInterval lastLog = 0;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - lastLog > 2.0) {
            lastLog = now;
            CRTLog(@"重新接管第 %lu 个 tab（当前是 %@，将被替换）",
                   (unsigned long)idx, NSStringFromClass([top class]));
        }
    }

    // 第一次替换前留底（之后每次开/关都靠它）
    if (!objc_getAssociatedObject(nav, kCRTOrigVCs)) {
        objc_setAssociatedObject(nav, kCRTOrigVCs, nav.viewControllers,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(nav, kCRTOrigTitle, nav.tabBarItem.title ?: @"语音留言",
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(nav, kCRTOrigImage, nav.tabBarItem.image,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    CACRecordingsViewController *list = [[CACRecordingsViewController alloc] init];
    [nav setViewControllers:@[ list ] animated:NO];
    nav.tabBarItem.title = @"录音文件";
    if (@available(iOS 13.0, *))
        nav.tabBarItem.image = [UIImage systemImageNamed:@"waveform"];

    if (!gCRTPatched) {
        gCRTPatched = YES;
        CRTLog(@"已在原导航控制器内换成录音文件（第 %lu 个，类=%@，top=%@，vc=%lu）",
               (unsigned long)idx, NSStringFromClass([nav class]),
               NSStringFromClass([nav.viewControllers.firstObject class]),
               (unsigned long)nav.viewControllers.count);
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

#pragma mark - 开关即时生效（v0.9.198）

static UITabBarController *CRTFindTabBarIn(UIViewController *vc, int depth) {
    if (!vc || depth > 8) return nil;
    if ([vc isKindOfClass:[UITabBarController class]]) return (UITabBarController *)vc;
    UIViewController *p = vc.presentedViewController;
    if (p) { UITabBarController *t = CRTFindTabBarIn(p, depth + 1); if (t) return t; }
    for (UIViewController *c in vc.childViewControllers) {
        UITabBarController *t = CRTFindTabBarIn(c, depth + 1);
        if (t) return t;
    }
    return nil;
}

static UITabBarController *CRTLiveTabBar(void) {
    @try {
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                    UITabBarController *t = CRTFindTabBarIn(w.rootViewController, 0);
                    if (t) return t;
                }
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            UITabBarController *t = CRTFindTabBarIn(w.rootViewController, 0);
            if (t) return t;
        }
#pragma clang diagnostic pop
    } @catch (NSException *e) {}
    return nil;
}

static void CRTApplyPrefNow(void) {
    UITabBarController *tbc = CRTLiveTabBar();
    if (!tbc) { CRTLog(@"开关变化：当前没有 tab bar（页面还没建好）"); return; }
    @try { CRTPatchTabBar(tbc); }
    @catch (NSException *e) { CRTLog(@"开关变化应用异常 %@", e.reason); }
}

static void CRTPrefsChangedCB(CFNotificationCenterRef center, void *observer, CFStringRef name,
                              const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{ CRTApplyPrefNow(); });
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
    // ★ v0.9.213：撤掉装配阶段的 tab 过滤（会改 tab 数量 → 拨号页异常）。
    // ★ v0.9.198：监听偏好变化 → 立即开/关，不用重开电话 App
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    &CRTPrefsChangedCB,
                                    CFSTR("com.dev.callassiststatusbar/prefs"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);

    // ★ v0.9.202：启动后主动补一次 patch。
    //   viewDidLoad / viewDidAppear 通常够用，但冷启动时 TabBar 可能在这些钩子之后
    //   才完成装配（表现为「重装后要手动点一下开关才出现录音文件」），这里兜底。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @try { CRTApplyPrefNow(); } @catch (NSException *e) {}
    });

    // ★ v0.9.205：常驻守护。通话 App 从后台划掉再打开时，系统会在我们的
    //   viewDidLoad/viewDidAppear 之后**再 setViewControllers: 一次**，把刚换上的
    //   「录音文件」顶回系统语音留言 —— 用户看到的就是「录音文件没有数据」，
    //   必须去插件里把开关关一次再开才恢复。这里每 1.5 秒核对一次，被顶掉就重接。
    //   已替换时 CRTPatchTabBar 第一行就 return，开销可以忽略。
    [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:YES block:^(NSTimer *t) {
        @autoreleasepool {
            @try {
                UITabBarController *tbc = CRTLiveTabBar();
                if (tbc) CRTPatchTabBar(tbc);
            } @catch (NSException *e) {}
        }
    }];

    CRTLog(@"已安装（recManage=%d recTabEnable=%d）",
           (int)[CACPrefs boolForKey:@"recManage" def:YES],
           (int)[CACPrefs boolForKey:@"recTabEnable" def:YES]);
}
