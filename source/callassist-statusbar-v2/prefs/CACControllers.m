//
//  CACControllers.m
//  CallAssist 状态栏与图标 —— 设置面板控制器
//
//  机制完全照原版电话助手：
//    PreferenceLoader 入口 plist
//        entry{ bundle=CACPrefs; cell=PSLinkCell; detail=CACRootListController; isController=1 }
//    每个页面一个 PSListController 子类，各自加载【同名 plist】：
//        Root.plist                    -> CACRootListController   状态栏和图标
//        CACStatusBarTimers.plist      -> CACStatusBarTimers      时间和网速
//        CACStatusBarBattery.plist     -> CACStatusBarBattery     状态栏电池
//        CACStatusBarIcon.plist        -> CACStatusBarIcon        状态栏图标
//        CACStatusBarCommon.plist      -> CACStatusBarCommon      状态栏通用
//    上一页的 PSLinkCell 用 detail=<类名> + isController=1 推入下一页。
//
//  三个关键点：
//    ① plist 必须是 Preferences 的 items / cell / label / key 格式
//       （不是 Settings.bundle 的 PreferenceSpecifiers / Type）。
//    ② 加载出来的 specifier 数组必须写回父类 _specifiers ivar（KVC），
//       否则页面空白 —— PSListController 内部 dataSource 读的是那个 ivar。
//    ③ 开关带副标题 / 滑块 / 步进 / 多行编辑框靠 cellClass 覆写渲染，
//       行高由 CACCells 里的 CACCellHeightForSpecifier 逐条算好写回 height。
//
//  本轮新增：每个页面右上角「注销」，直接 respring SpringBoard。
//

#import "CACPrefsShim.h"
#import "CACCells.h"
#import "CACOrderEditor.h"   // ★ v0.9.295：菜单拖动排序页
#import "CACRecordName.h"    // ★ v0.9.296：录音文件统一命名
#import "../src/CACWeatherTemplates.h"   // ★ v0.9.56：彩云小组件模板（与 dylib 共用同一份定义）
#import <spawn.h>
#import <QuartzCore/QuartzCore.h>   // ★ v0.9.118 首页品牌卡渐变
#import <signal.h>
#import <math.h>
#import <CoreLocation/CoreLocation.h>
#import <objc/message.h>   // v0.9.116：PSListController 的 tableView 没导出头文件   // （v0.9.35 起 GPS 改在 dylib/SpringBoard 取，设置侧不再直接使用）
#import <objc/runtime.h>   // ★ v0.9.323：运行期子类（把 -bundle 钉到 /var/jb 的真实路径）
#import <stdarg.h>         // ★ v0.9.323：入口诊断日志
#import <AVFoundation/AVFoundation.h>   // ★ v0.9.146：录音列表播放
#import <PhotosUI/PhotosUI.h>          // ★ v0.9.282：拨号背景「从相册选择」
#import "../src/CACEdgeLight.h"        // ★ 0.9.373：来电流光（与 dylib 共用同一份动画视图）

// ★ v0.9.172：版本号单一真理。Makefile 从 control 读出后以 -DCAC_VERSION 注入，
//   设置页直接用它 —— 不再依赖 CACPrefs.bundle 的 Info.plist 手写版本
//   （那份从 0.9.148 起就没人改过，导致装的是 0.9.172 设置页还显示 0.9.148）。
#ifndef CAC_VERSION
#define CAC_VERSION "dev"
#endif

#pragma mark - 让编译器认得父类由 Preferences 框架实现的 table 代理方法
// （运行时这些实现由 Settings.app 已加载的 Preferences 框架提供，链接走 dynamic_lookup）
// ★ v0.9.68：只声明【实际会用到的】。tableView:cellForRowAtIndexPath: 绝不在子类覆写
//   （v0.9.66/67 覆写它 + getter 里反复写回数据源 = 渲染期重入 → 整页空白）。
@interface PSListController (CACTableDelegateShim)
- (UITableView *)tableView;
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath;
@end

#pragma mark - 注销（Respring）

// rootless（Dopamine）在 /var/jb 下，普通越狱在 / 下，两个都试
static void CACDoRespring(void) {
    NSArray<NSString *> *cands = @[
        @"/var/jb/usr/bin/killall",
        @"/usr/bin/killall",
        @"/var/jb/usr/bin/sbreload",
        @"/usr/bin/sbreload"
    ];

    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *path in cands) {
        if (![fm fileExistsAtPath:path]) continue;

        BOOL isSBReload = [path hasSuffix:@"sbreload"];
        const char *argvSBReload[] = { [path UTF8String], NULL };
        const char *argvKillall[]  = { [path UTF8String], "-9", "SpringBoard", NULL };

        pid_t pid = 0;
        int rc = posix_spawn(&pid, [path UTF8String], NULL, NULL,
                             (char *const *)(isSBReload ? argvSBReload : argvKillall), NULL);
        if (rc == 0) return;
    }
}

/// ★ v0.9.81：设置面板自己的版本号（Root 页「天气」下方那行「当前版本 vX.Y.Z」用它）。
/// 取的是 CACPrefs.bundle 的 CFBundleShortVersionString —— 和 deb 的 control / 设置页
/// 「关于」永远是同一个号（打包脚本三处一起改）。
static NSString *CACPrefsVersionString(void) {
    static NSString *cached = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // ★ v0.9.172：编译期注入值最可信（永远等于 deb 的 control 版本）。
        NSString *v = nil;
        @try {
            NSString *compiled = @CAC_VERSION;
            if (compiled.length && ![compiled isEqualToString:@"dev"]) v = compiled;
        } @catch (NSException *e) {}
        if (v.length == 0) @try {
            Class cls = NSClassFromString(@"CACRootListController");
            NSBundle *b = cls ? [NSBundle bundleForClass:cls] : nil;
            id raw = [b.infoDictionary objectForKey:@"CFBundleShortVersionString"];
            if ([raw isKindOfClass:[NSString class]]) v = raw;
            if (v.length == 0) {
                raw = [[NSBundle mainBundle].infoDictionary objectForKey:@"CFBundleShortVersionString"];
                if ([raw isKindOfClass:[NSString class]]) v = raw;
            }
        } @catch (NSException *e) {}
        cached = (v.length ? [v copy] : @"?");
    });
    return cached;
}

#pragma mark - 基类

@interface CACBaseListController : PSListController <UIColorPickerViewControllerDelegate, PHPickerViewControllerDelegate> {
    BOOL _cacGpsObsReady;     // GPS 结果监听是否已挂（每实例一次）
    BOOL _cacGpsSettled;      // 本次取定位是否已收到成功/失败回执（避免重复退回 IP）
    BOOL _cacPickerForIsland; // ★ 0.9.371：当前相册选择器是给「上岛背景」用的
}
// ★ 0.9.287：拨号背景页要接管取色结果，显式声明以便子类 super 调用
- (void)cacApplyPickedUIColor:(UIColor *)color;
- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController;
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController;
@end

// ★ v0.9.35：把 dylib 回传的 GPS 结果 Darwin 通知桥接成 NSNotification，便于实例方法处理。
static void CACWeatherGPSResultCB(CFNotificationCenterRef center, void *observer,
                                 CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    BOOL ok = (name && CFStringCompare(name, CFSTR("com.dev.callassiststatusbar/weatherGPSSuccess"), 0) == kCFCompareEqualTo);
    NSString *note = ok ? @"CACWeatherGPSSuccessNote" : @"CACWeatherGPSFailNote";
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:note object:nil];
    });
}

#pragma mark - 拨号背景（工具）

static NSString *CACDBGDirPath(void) {
    return @"/var/jb/usr/share/callassist/DialerBG";
}

static NSArray<NSString *> *CACDBGExts(void) {
    return @[ @"mp4", @"mov", @"m4v", @"jpg", @"jpeg", @"png", @"heic", @"webp" ];
}

static NSString *CACDBGCurrent(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = CACDBGDirPath();
    for (NSString *e in CACDBGExts()) {
        NSString *p = [dir stringByAppendingPathComponent:[@"bg" stringByAppendingPathExtension:e]];
        if ([fm fileExistsAtPath:p]) return p;
    }
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:dir error:NULL];
    for (NSString *f in files) {
        if ([CACDBGExts() containsObject:f.pathExtension.lowercaseString]) {
            return [dir stringByAppendingPathComponent:f];
        }
    }
    return nil;
}

static BOOL CACDBGIsVideo(NSString *path) {
    NSString *e = path.pathExtension.lowercaseString;
    return ([e isEqualToString:@"mp4"] || [e isEqualToString:@"mov"] || [e isEqualToString:@"m4v"]);
}

/// 视频背景在设置页右侧显示首帧缩略图（同步取帧，本地小文件，可接受）。
static UIImage *CACDBGVideoThumb(NSString *path) {
    if (!path.length) return nil;
    UIImage *img = nil;
    @try {
        AVAsset *asset = [AVAsset assetWithURL:[NSURL fileURLWithPath:path]];
        AVAssetImageGenerator *gen = [[AVAssetImageGenerator alloc] initWithAsset:asset];
        gen.appliesPreferredTrackTransform = YES;
        gen.maximumSize = CGSizeMake(160, 160);
        gen.requestedTimeToleranceBefore = CMTimeMake(1, 10);
        gen.requestedTimeToleranceAfter  = CMTimeMake(1, 10);
        NSError *err = nil;
        CGImageRef cg = [gen copyCGImageAtTime:CMTimeMake(2, 10) actualTime:NULL error:&err];
        if (!cg) cg = [gen copyCGImageAtTime:kCMTimeZero actualTime:NULL error:&err];
        if (cg) {
            img = [UIImage imageWithCGImage:cg];
            CGImageRelease(cg);
        }
    } @catch (NSException *e) {}
    return img;
}

static id CACDBGReadValue(NSString *key, id def) {
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)CACPrefsDomain);
    if (v) return (__bridge_transfer id)v;
    return def;
}

/// ★ 0.9.287：键帽文字色（与 dylib 里的默认值保持一致）
static NSString *const CACDBGKeyColorDefault = @"#7FE3FF";

static UIColor *CACDBGColorFromHex(NSString *hex) {
    if (![hex isKindOfClass:[NSString class]]) return nil;
    NSString *s = [hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (s.length != 6) return nil;
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&v]) return nil;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >>  8) & 0xFF) / 255.0
                            blue:( v        & 0xFF) / 255.0
                           alpha:1.0];
}

static UIColor *CACDBGKeyColor(void) {
    id v = CACDBGReadValue(@"dialerBGKeyColor", CACDBGKeyColorDefault);
    UIColor *c = CACDBGColorFromHex([v isKindOfClass:[NSString class]] ? v : nil);
    if (c) return c;
    return [UIColor colorWithRed:0.498 green:0.890 blue:1.0 alpha:1.0];
}

#pragma mark - 0.9.373 中英文 / 上岛来电 / 来电流光 工具

/// 界面语言跟随系统首选语言：英文系统显示 English，其余显示中文
static BOOL CACUIEnglish(void) {
    static BOOL en = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        @try {
            NSString *lang = [NSLocale preferredLanguages].firstObject ?: @"";
            en = [lang.lowercaseString hasPrefix:@"en"];
        } @catch (NSException *e) {}
    });
    return en;
}

static NSString *CACL(NSString *zh, NSString *en) {
    return CACUIEnglish() ? en : zh;
}

static id CACUIPrefValue(NSString *key) {
    if (![key isKindOfClass:[NSString class]]) return nil;
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)CACPrefsDomain);
    return (__bridge_transfer id)v;
}
static BOOL CACUIPrefBool(NSString *key, BOOL def) {
    id v = CACUIPrefValue(key);
    return v ? [v boolValue] : def;
}
static CGFloat CACUIPrefFloat(NSString *key, CGFloat def) {
    id v = CACUIPrefValue(key);
    return v ? [v doubleValue] : def;
}
static NSInteger CACUIPrefInt(NSString *key, NSInteger def) {
    id v = CACUIPrefValue(key);
    return v ? [v integerValue] : def;
}
static NSString *CACUIPrefString(NSString *key, NSString *def) {
    id v = CACUIPrefValue(key);
    return [v isKindOfClass:[NSString class]] ? (NSString *)v : def;
}
/// 写偏好 + 同步 + 导出镜像 + 发通知（写字符串 / 数组 / 数字均走这里）
static void CACUIWritePref(NSString *key, id value) {
    if (![key isKindOfClass:[NSString class]] || key.length == 0) return;
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)(value ?: @""),
                                 (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        CACDumpPrefsMirror();
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
    } @catch (NSException *e) {}
}

static NSString *CACUIEdgeColorHex(void) {
    NSString *hex = CACUIPrefString(@"islandEdgeColor", CACEdgeDefaultColorHex);
    if (![hex isKindOfClass:[NSString class]] || hex.length == 0) hex = CACEdgeDefaultColorHex;
    return hex;
}

static NSArray *CACUIEdgeContacts(void) {
    id v = CACUIPrefValue(@"islandEdgeContacts");
    return [v isKindOfClass:[NSArray class]] ? (NSArray *)v : @[];
}
static void CACUISaveEdgeContacts(NSArray *arr) {
    CACUIWritePref(@"islandEdgeContacts", arr ?: @[]);
}

/// 已保存的上岛卡中心点（islandPosX / islandPosY）
static BOOL CACUISavedIslandCenter(CGPoint *out) {
    id xv = CACUIPrefValue(@"islandPosX");
    id yv = CACUIPrefValue(@"islandPosY");
    if (![xv respondsToSelector:@selector(doubleValue)] ||
        ![yv respondsToSelector:@selector(doubleValue)]) return NO;
    CGFloat x = [xv doubleValue], y = [yv doubleValue];
    if (x < 5.0 || y < 5.0) return NO;
    if (out) *out = CGPointMake(x, y);
    return YES;
}

static void CACUIConfigureEdge(CACEdgeLightView *ev, NSInteger mode, NSString *hex,
                               CGFloat speed, CGFloat width, CGFloat intensity) {
    if (!ev) return;
    if (mode < 1 || mode > 5) mode = 1;
    UIColor *c = CACEdgeColorFromHex(hex, CACEdgeColorFromHex(CACEdgeDefaultColorHex, nil));
    [ev configureMode:mode color:c speed:speed lineWidth:width intensity:intensity cornerRadius:28.0];
}

/// 按全局偏好配置（contactIndex>=0 时用该联系人的 mode/color 覆盖）
static void CACUIConfigureEdgeByPrefs(CACEdgeLightView *ev, NSInteger contactIndex) {
    if (!ev) return;
    NSInteger mode = CACUIPrefInt(@"islandEdgeMode", 1);
    NSString *hex = CACUIEdgeColorHex();
    if (contactIndex >= 0) {
        NSArray *arr = CACUIEdgeContacts();
        if (contactIndex < (NSInteger)arr.count && [arr[(NSUInteger)contactIndex] isKindOfClass:[NSDictionary class]]) {
            NSDictionary *d = arr[(NSUInteger)contactIndex];
            id m = d[@"mode"];
            if ([m respondsToSelector:@selector(integerValue)]) {
                NSInteger mm = [m integerValue];
                if (mm >= 1 && mm <= 5) mode = mm;
            }
            id c = d[@"color"];
            if ([c isKindOfClass:[NSString class]] && [(NSString *)c length]) hex = c;
        }
    }
    CACUIConfigureEdge(ev, mode, hex,
                       CACUIPrefFloat(@"islandEdgeSpeed", 1.0),
                       CACUIPrefFloat(@"islandEdgeWidth", 3.0),
                       CACUIPrefFloat(@"islandEdgeIntensity", 0.85));
}

#pragma mark - 上岛背景（0.9.371）

static NSString *CACIBGDirPath(void) {
    return @"/var/jb/usr/share/callassist/IslandBG";
}

static NSArray<NSString *> *CACIBGExts(void) {
    return @[ @"mp4", @"mov", @"m4v", @"jpg", @"jpeg", @"png", @"heic", @"webp" ];
}

static NSString *CACIBGCurrent(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = CACIBGDirPath();
    for (NSString *e in CACIBGExts()) {
        NSString *p = [dir stringByAppendingPathComponent:[@"bg" stringByAppendingPathExtension:e]];
        if ([fm fileExistsAtPath:p]) return p;
    }
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:dir error:NULL];
    for (NSString *f in files) {
        if ([CACIBGExts() containsObject:f.pathExtension.lowercaseString]) {
            return [dir stringByAppendingPathComponent:f];
        }
    }
    return nil;
}

static BOOL CACIBGIsVideo(NSString *path) {
    NSString *e = path.pathExtension.lowercaseString;
    return ([e isEqualToString:@"mp4"] || [e isEqualToString:@"mov"] || [e isEqualToString:@"m4v"]);
}

/// 预览效果：深色底上按真实上岛卡的比例画一张不可交互的卡，图片 / 视频（循环静音）直接铺进去
@interface CACIslandBGPreviewController : UIViewController
@property (nonatomic, copy)   NSString *path;
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UIImageView *bgImageView;
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) AVQueuePlayer *player;
@property (nonatomic, strong) AVPlayerLooper *looper;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) CACEdgeLightView *edgeView;
@end

@implementation CACIslandBGPreviewController

- (UIImage *)cacSymbol:(NSString *)name {
    if (@available(iOS 13.0, *)) {
        return [UIImage systemImageNamed:name
                       withConfiguration:[UIImageSymbolConfiguration
                                           configurationWithPointSize:19.0
                                                               weight:UIImageSymbolWeightSemibold]];
    }
    return nil;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.07 alpha:1.0];

    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:0.94];
    card.layer.cornerRadius = 28.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.masksToBounds = YES;
    [self.view addSubview:card];
    self.card = card;

    if (CACIBGIsVideo(self.path)) {
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:self.path]];
        AVQueuePlayer *q = [[AVQueuePlayer alloc] init];
        AVPlayerLooper *looper = [AVPlayerLooper playerLooperWithPlayer:q templateItem:item];
        q.muted = YES;
        AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:q];
        layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        [card.layer addSublayer:layer];
        self.player = q;
        self.looper = looper;
        self.playerLayer = layer;
        [q play];
    } else {
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage imageWithContentsOfFile:self.path]];
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        [card addSubview:iv];
        self.bgImageView = iv;
    }
    // 0.9.373：背景透明度（与真实来电卡一致）
    CGFloat alpha = CACUIPrefFloat(@"islandBgAlpha", 0.60);
    alpha = MAX(0.10, MIN(1.0, alpha));
    if (self.bgImageView) self.bgImageView.alpha = alpha;
    if (self.playerLayer) self.playerLayer.opacity = (float)alpha;

    UIView *dim = [UIView new];
    dim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.40 * alpha];
    dim.userInteractionEnabled = NO;
    [card addSubview:dim];
    self.dimView = dim;

    // 0.9.373：开启「来电流光」时一起预览
    if (CACUIPrefBool(@"islandEdgeEnable", NO)) {
        CACEdgeLightView *ev = [[CACEdgeLightView alloc] initWithFrame:CGRectZero];
        ev.userInteractionEnabled = NO;
        [self.view addSubview:ev];
        self.edgeView = ev;
        CACUIConfigureEdgeByPrefs(ev, -1);
    }

    UILabel *nm = [UILabel new];
    nm.tag = 101;
    nm.text = @"测试来电（预览）";
    nm.textAlignment = NSTextAlignmentCenter;
    nm.textColor = [UIColor whiteColor];
    nm.font = [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold];
    nm.adjustsFontSizeToFitWidth = YES;
    nm.minimumScaleFactor = 0.6;
    [card addSubview:nm];

    UILabel *num = [UILabel new];
    num.tag = 102;
    num.text = @"138 0013 8000";
    num.textAlignment = NSTextAlignmentCenter;
    num.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];
    num.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    [card addSubview:num];

    NSArray<UIColor *> *colors = @[
        [UIColor colorWithRed:1.0  green:0.23 blue:0.19 alpha:1],
        [UIColor colorWithRed:0.16 green:0.50 blue:0.96 alpha:1],
        [UIColor colorWithRed:0.95 green:0.72 blue:0.16 alpha:1],
        [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:1]
    ];
    NSArray<NSString *> *symbols = @[ @"phone.down.fill", @"speaker.wave.2.fill",
                                      @"speaker.slash.fill", @"phone.fill" ];
    NSArray<NSString *> *captions = @[ @"拒接", @"免提接听", @"静音接听", @"正常接听" ];
    for (NSUInteger i = 0; i < colors.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = (NSInteger)(111 + i);
        b.backgroundColor = colors[i];
        b.layer.cornerRadius = 26.0;
        b.layer.masksToBounds = YES;
        b.userInteractionEnabled = NO;
        [b setImage:[self cacSymbol:symbols[i]] forState:UIControlStateNormal];
        b.tintColor = [UIColor whiteColor];
        b.imageView.contentMode = UIViewContentModeScaleAspectFit;
        [card addSubview:b];

        UILabel *cap = [UILabel new];
        cap.tag = (NSInteger)(121 + i);
        cap.text = captions[i];
        cap.textAlignment = NSTextAlignmentCenter;
        cap.textColor = [UIColor colorWithWhite:1.0 alpha:0.8];
        cap.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
        [card addSubview:cap];
    }

    UILabel *hint = [UILabel new];
    hint.tag = 131;
    hint.text = @"上岛来电卡 · 背景预览（仅示意，实际以接听界面为准）";
    hint.textAlignment = NSTextAlignmentCenter;
    hint.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];
    hint.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    hint.numberOfLines = 0;
    [self.view addSubview:hint];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.tag = 132;
    [close setTitle:@"关闭预览" forState:UIControlStateNormal];
    [close setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    close.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    close.layer.cornerRadius = 19.0;
    close.layer.cornerCurve = kCACornerCurveContinuous;
    [close addTarget:self action:@selector(cacClosePreview) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat W = CGRectGetWidth(self.view.bounds);
    CGFloat H = CGRectGetHeight(self.view.bounds);
    CGFloat top = 0;
    if (@available(iOS 11.0, *)) top = self.view.safeAreaInsets.top;
    if (top < 20) top = 44;
    CGFloat cardW = MIN(360.0, W - 28.0);
    CGFloat cardH = 190.0;
    self.card.frame = CGRectMake((W - cardW) / 2.0, top + 8.0, cardW, cardH);
    self.bgImageView.frame = self.card.bounds;
    self.dimView.frame = self.card.bounds;
    self.playerLayer.frame = self.card.bounds;
    if (self.edgeView) self.edgeView.frame = self.card.frame;

    UIView *nm = [self.card viewWithTag:101];
    nm.frame = CGRectMake(16, 16, cardW - 32, 30);
    UIView *num = [self.card viewWithTag:102];
    num.frame = CGRectMake(16, 46, cardW - 32, 20);

    CGFloat btn = 52.0;
    CGFloat gap = (cardW - 32 - btn * 4) / 3.0;
    CGFloat by = 96.0;
    for (NSUInteger i = 0; i < 4; i++) {
        UIView *b = [self.card viewWithTag:(NSInteger)(111 + i)];
        b.frame = CGRectMake(16 + (btn + gap) * i, by, btn, btn);
        UIView *cap = [self.card viewWithTag:(NSInteger)(121 + i)];
        cap.frame = CGRectMake(b.frame.origin.x - 8, by + btn + 4, btn + 16, 16);
    }
    UIView *hint = [self.view viewWithTag:131];
    hint.frame = CGRectMake(20, CGRectGetMaxY(self.card.frame) + 14.0, W - 40, 36.0);
    UIView *close = [self.view viewWithTag:132];
    close.frame = CGRectMake((W - 120.0) / 2.0, H - 74.0, 120.0, 38.0);
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self.player pause];
}

- (void)cacClosePreview {
    [self.player pause];
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

@implementation CACBaseListController

// 子类覆盖：返回自己要加载的 plist 名
- (NSString *)cacPlistName {
    return @"Root";
}

#pragma mark 右上角「注销」

- (void)cacInstallRespringButton {
    if (self.navigationItem.rightBarButtonItem) return;
    @try {
        UIBarButtonItem *item =
            [[UIBarButtonItem alloc] initWithTitle:@"注销"
                                             style:UIBarButtonItemStylePlain
                                            target:self
                                            action:@selector(cacRespringTapped)];
        item.tintColor = [UIColor systemBlueColor];
        self.navigationItem.rightBarButtonItem = item;
    } @catch (NSException *e) {}
}

- (void)cacRespringTapped {
    UIAlertController *a =
        [UIAlertController alertControllerWithTitle:@"注销"
                                            message:@"立即重启桌面（Respring）以使设置生效？"
                                     preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [a addAction:[UIAlertAction actionWithTitle:@"注销" style:UIAlertActionStyleDestructive
                                       handler:^(UIAlertAction *act) {
        (void)weakSelf;
        CACDoRespring();
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)viewDidLoad {
    @try { [super viewDidLoad]; } @catch (NSException *e) {}
    [self cacInstallRespringButton];
    [self cacSetupGPSResultObserver];
}

- (void)viewWillAppear:(BOOL)animated {
    @try { [super viewWillAppear:animated]; } @catch (NSException *e) {}
    [self cacInstallRespringButton];

    BOOL empty = NO;
    @try {
        NSArray *cur = [self specifiers];
        empty = (![cur isKindOfClass:[NSArray class]] || cur.count == 0);
    } @catch (NSException *e) {
        empty = YES;
    }
    if (empty) {
        @try { [self reloadSpecifiers]; } @catch (NSException *e) {}
    }
}

#pragma mark 兜底面板

- (NSArray *)cacFallbackSpecifiers {
    NSMutableArray *arr = [NSMutableArray array];
    @try {
        PSSpecifier *g = [PSSpecifier groupSpecifierWithName:@"顶栏时间Assit"];
        [g setProperty:@"plist 未能加载，这是兜底面板。请重装或注销后再试。"
                forKey:@"footerText"];
        [arr addObject:g];

        PSSpecifier *sw = [PSSpecifier preferenceSpecifierNamed:@"启用"
                                                        target:self
                                                           set:@selector(setPreferenceValue:specifier:)
                                                           get:@selector(readPreferenceValue:)
                                                        detail:nil
                                                          cell:6
                                                          edit:nil];
        [sw setProperty:@"Enabled" forKey:@"key"];
        [sw setProperty:CACPrefsDomain forKey:@"defaults"];
        [sw setProperty:@NO forKey:@"default"];
        [arr addObject:sw];

        PSSpecifier *g2 = [PSSpecifier groupSpecifierWithName:@""];
        [g2 setProperty:@"加载失败时下面这些入口仍可进入子页。" forKey:@"footerText"];
        [arr addObject:g2];

        NSArray *pages = @[ @[@"时间", @"CACStatusBarTimers"],
                            @[@"状态栏电池", @"CACStatusBarBattery"],
                            @[@"状态栏图标", @"CACStatusBarIcon"],
                            @[@"状态栏通用", @"CACStatusBarCommon"],
                            @[@"天气", @"CACStatusBarWeather"] ];
        for (NSArray *p in pages) {
            PSSpecifier *lk = [PSSpecifier preferenceSpecifierNamed:p[0]
                                                            target:self
                                                               set:nil
                                                               get:nil
                                                            detail:NSClassFromString(p[1])
                                                              cell:2       // PSLinkCell
                                                              edit:nil];
            [lk setProperty:p[1] forKey:@"detail"];
            [arr addObject:lk];
            [arr addObject:[PSSpecifier groupSpecifierWithName:@""]];
        }
    } @catch (NSException *e) {}
    return arr;
}

#pragma mark 加载

- (NSArray *)cacDecorate:(NSArray *)list {
    if (![list isKindOfClass:[NSArray class]] || list.count == 0) return list;

    for (PSSpecifier *sp in list) {
        if (![sp isKindOfClass:[PSSpecifier class]]) continue;
        @try {
            // ⓪ ★ v0.9.81：把 plist 里的 `{VERSION}` 换成真实版本号。
            //   这样「天气下面那行版本」不用每次发版手抄一遍 —— 打包时改一处，界面自动跟着走。
            for (NSString *fk in @[ @"footerText", @"label", @"title", @"FooterText", @"Title" ]) {
                id val = [sp propertyForKey:fk];
                if ([val isKindOfClass:[NSString class]] && [val rangeOfString:@"{VERSION}"].location != NSNotFound) {
                    [sp setProperty:[val stringByReplacingOccurrencesOfString:@"{VERSION}"
                                                                  withString:CACPrefsVersionString()]
                             forKey:fk];
                }
            }

            // ① 统一偏好域（胶囊入口例外：它读写 com.zhuifeng.dateinfo 域，不能被覆盖）
            NSString *spLabel = [sp propertyForKey:@"label"];
            BOOL isCapsuleEntry = ([spLabel isKindOfClass:[NSString class]] &&
                                   ([spLabel isEqualToString:@"快捷时间胶囊"] ||
                                    [spLabel isEqualToString:@"纪念日开关"]));
            if (!isCapsuleEntry) {
                [sp setProperty:CACPrefsDomain forKey:@"defaults"];
            }

            // ② cellClass 字符串若解析不到类，直接清掉，避免框架拿到 nil 类
            id cc = [sp propertyForKey:@"cellClass"];
            if ([cc isKindOfClass:[NSString class]]) {
                if (!NSClassFromString(cc)) {
                    [sp setProperty:nil forKey:@"cellClass"];
                    cc = nil;
                }
            }

            // ③ 只有自定义 cell 才逐条算行高，组标题/说明/分段保持框架原高度
            if (cc != nil) {
                CGFloat h = CACCellHeightForSpecifier(sp);
                if (h > 0) [sp setProperty:@(h) forKey:@"height"];
            }
        } @catch (NSException *e) {}
    }
    return list;
}

- (NSArray *)specifiers {
    // ① 父类已有（KVC 写回后）直接返回
    NSArray *cur = nil;
    @try { cur = [super specifiers]; } @catch (NSException *e) {}
    if ([cur isKindOfClass:[NSArray class]] && cur.count > 0) return cur;

    // ② 从 bundle 内同名 plist 加载
    NSArray *loaded = nil;
    @try {
        loaded = [self loadSpecifiersFromPlistName:[self cacPlistName] target:self];
    } @catch (NSException *e) {
        loaded = nil;
    }

    // ③ 兜底：保证页面不空白
    if (![loaded isKindOfClass:[NSArray class]] || loaded.count == 0) {
        loaded = [self cacFallbackSpecifiers];
    }

    // ④ 装饰 + 写回父类 ivar
    loaded = [self cacDecorate:loaded];
    if ([loaded isKindOfClass:[NSArray class]] && loaded.count > 0) {
        @try {
            [self setValue:loaded forKey:@"specifiers"];      // 关键：写回父类 _specifiers
        } @catch (NSException *e) {
            @try { [self reloadSpecifiers]; } @catch (NSException *e2) {}
        }
    }
    return loaded ?: @[];
}

- (UIView *)cacDialerBGThumb {
    UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 48, 48)];
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    iv.layer.cornerRadius = 9.0;
    iv.layer.cornerCurve = kCACornerCurveContinuous;
    iv.backgroundColor = [UIColor tertiarySystemFillColor];

    NSString *path = CACDBGCurrent();
    UIImage *img = nil;
    if (path.length) {
        img = CACDBGIsVideo(path) ? CACDBGVideoThumb(path)
                                  : [UIImage imageWithContentsOfFile:path];
    }
    if (img) {
        iv.image = img;
    } else {
        iv.contentMode = UIViewContentModeCenter;
        iv.image = [UIImage systemImageNamed:@"photo.on.rectangle.angled"];
        iv.tintColor = [UIColor tertiaryLabelColor];
    }
    return iv;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [super tableView:tv cellForRowAtIndexPath:ip];
    @try {
        PSSpecifier *sp = [self specifierAtIndexPath:ip];
        NSString *lab = [sp propertyForKey:@"label"];
        if ([lab isKindOfClass:[NSString class]] && [lab hasPrefix:@"选择背景"]) {
            cell.accessoryView = [self cacDialerBGThumb];
        }
    } @catch (NSException *e) {}
    return cell;
}

#pragma mark 偏好读写（强制走自己的 domain）

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    @try {
        NSString *key = [specifier propertyForKey:@"key"];
        if (![key isKindOfClass:[NSString class]] || key.length == 0) return @0;
        id v = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                               (__bridge CFStringRef)CACPrefsDomain);
        if (v == nil) v = [specifier propertyForKey:@"default"];
        return v ?: @0;
    } @catch (NSException *e) {
        return @0;
    }
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    @try {
        NSString *key = [specifier propertyForKey:@"key"];
        if (![key isKindOfClass:[NSString class]] || key.length == 0) return;
        if (value == nil) value = @"";
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)value,
                                 (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        CACDumpPrefsMirror();   // ★ v0.9.305：文本输入项也要同步镜像
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
    } @catch (NSException *e) {}
}

#pragma mark 按钮动作（对应原版「时间和网速」页的 4 个 PSButtonCell）

// 原版 plist 里的 action 是【不带冒号】的写法，而 Preferences 不同版本
// 有的按 performSelector:withObject: 调、有的按无参调 —— 两种签名都实现，
// 兜住版本差异。
- (void)pickerColorWell  { [self pickerColorWell:nil]; }
- (void)getTimeStyle     { [self getTimeStyle:nil]; }
- (void)cacFormatHelp    { [self cacFormatHelp:nil]; }
- (void)reSetOrigin      { [self reSetOrigin:nil]; }
- (void)stateSpeedResetPosition { [self stateSpeedResetPosition:nil]; }
- (void)vibrationTest           { [self vibrationTest:nil]; }
- (void)t9ReloadIndex            { [self t9ReloadIndex:nil]; }
- (void)weatherResetOrigin { [self weatherResetOrigin:nil]; }
- (void)weatherAutoLocate  { [self weatherAutoLocate:nil]; }
- (void)weatherCityList    { [self weatherCityList:nil]; }
- (void)weatherFormatHelp  { [self weatherFormatHelp:nil]; }
- (void)weatherCityManualInput { [self weatherCityManualInput:nil]; }
- (void)weatherAppSchemeList   { [self weatherAppSchemeList:nil]; }
- (void)weatherApplyCaiyunOne   { [self weatherApplyCaiyunOne:nil]; }
- (void)weatherApplyCaiyunMulti { [self weatherApplyCaiyunMulti:nil]; }
- (void)weatherApplyCaiyunMinutely { [self weatherApplyCaiyunMinutely:nil]; }
- (void)weatherApplyGradientText  { [self weatherApplyGradientText:nil]; }
- (void)weatherOpenCaiyunConsole { [self weatherOpenCaiyunConsole:nil]; }
// ★ v0.9.120：T9 / 录音 / 拦截 页新增按钮
- (void)t9ColorHelp   { [self t9ColorHelp:nil]; }
- (void)recOpenFolder { [self recOpenFolder:nil]; }
- (void)recOpenFilza  { [self recOpenFilza:nil]; }
- (void)recShareAll   { [self recShareAll:nil]; }
- (void)blkCopyDB     { [self blkCopyDB:nil]; }
- (void)dialerBGChoose  { [self dialerBGChoose:nil]; }
- (void)dialerBGPreview { [self dialerBGPreview:nil]; }
- (void)dialerBGClear   { [self dialerBGClear:nil]; }
- (void)dialerBGOpenDir { [self dialerBGOpenDir:nil]; }
- (void)islandBGChoose   { [self islandBGChoose:nil]; }
- (void)islandBGPreview  { [self islandBGPreview:nil]; }
- (void)islandBGClear    { [self islandBGClear:nil]; }
- (void)islandBGOpenDir  { [self islandBGOpenDir:nil]; }

// 统一写偏好 + 通知 dylib
- (void)cacWriteValue:(id)value forKey:(NSString *)key {
    if (![key isKindOfClass:[NSString class]] || key.length == 0) return;
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)(value ?: @""),
                                 (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
    } @catch (NSException *e) {}
}

/// ★ v0.9.56：批量写偏好，**只发一次**通知 ——
/// 一次操作（比如「选城市」）要写 5 个键，逐个走 cacWriteValue: 会连发 5 次
/// 全量重载通知，dylib 那边就要重跑 5 次 reloadFromPrefs。
- (void)cacWriteDict:(NSDictionary *)kv {
    if (![kv isKindOfClass:[NSDictionary class]] || kv.count == 0) return;
    @try {
        [kv enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) {
            if (![k isKindOfClass:[NSString class]] || ![k length]) return;
            CFPreferencesSetAppValue((__bridge CFStringRef)k,
                                     (__bridge CFPropertyListRef)(v ?: @""),
                                     (__bridge CFStringRef)CACPrefsDomain);
        }];
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
    } @catch (NSException *e) {}
}

/// ★ v0.9.56：「选城市 / 手动输入城市」统一走这里 —— 写城市名 + 切到「手动城市」模式
/// （weatherLocMode=1）并**清掉 GPS/IP 坐标**。
/// 清坐标是关键：否则 dylib 那边仍按旧坐标取数，用户改了城市却一直显示上一个城市的天气。
- (void)cacSetManualCity:(NSString *)city {
    if (![city isKindOfClass:[NSString class]] || city.length == 0) return;
    [self cacWriteDict:@{ @"weatherCity"    : city,
                          @"weatherLocMode" : @1,   // 1 = 手动城市
                          @"weatherLat"     : @0,   // ★ 作废旧坐标
                          @"weatherLon"     : @0,
                          @"weatherGpsCity" : @"" }];
    [self cacReloadKey:@"weatherCity"];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"CACWeatherCityChangedNote" object:nil];
}

// 把 timeFormatParma 里的某个参数写进去（不存在就追加）
- (NSString *)cacSetParam:(NSString *)key
                    value:(NSString *)value
                inFormatDSL:(NSString *)dsl {
    NSString *body = [dsl isKindOfClass:[NSString class]] ? dsl : @"";
    NSRange r = [body rangeOfString:@"{"];
    if (r.location == NSNotFound) return body;
    NSRange close = [body rangeOfString:@"}" options:0
                                  range:NSMakeRange(r.location, body.length - r.location)];
    if (close.location == NSNotFound) return body;

    NSString *inner = [body substringWithRange:NSMakeRange(r.location + 1, close.location - r.location - 1)];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    BOOL replaced = NO;
    for (NSString *raw in [inner componentsSeparatedByString:@","]) {
        NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (t.length == 0) continue;
        NSRange eq = [t rangeOfString:@"="];
        NSString *k = (eq.location == NSNotFound) ? t : [t substringToIndex:eq.location];
        if ([[k stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] isEqualToString:key]) {
            [parts addObject:[NSString stringWithFormat:@"%@=%@", key, value]];
            replaced = YES;
        } else {
            [parts addObject:t];
        }
    }
    if (!replaced) [parts addObject:[NSString stringWithFormat:@"%@=%@", key, value]];

    NSString *newInner = [parts componentsJoinedByString:@","];
    return [NSString stringWithFormat:@"%@%@%@",
            [body substringToIndex:r.location + 1], newInner, [body substringFromIndex:close.location]];
}

- (NSString *)cacCurrentTimeDSL {
    id v = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)@"timeFormatParma",
                                                           (__bridge CFStringRef)CACPrefsDomain);
    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) return v;
    return @"{格式=HH:mm,大小=16,加粗=1}";
}

// 写完之后刷新对应单元格
- (void)cacReloadKey:(NSString *)key {
    @try {
        for (PSSpecifier *sp in [self specifiers]) {
            NSString *k = [sp propertyForKey:@"key"];
            if ([k isKindOfClass:[NSString class]] && [k isEqualToString:key]) {
                [self reloadSpecifier:sp animated:YES];
                return;
            }
        }
    } @catch (NSException *e) {}
}

#pragma mark 拾取参考颜色

- (void)pickerColorWell:(PSSpecifier *)specifier {
    (void)specifier;
    if (@available(iOS 14.0, *)) {
        UIColorPickerViewController *p = [UIColorPickerViewController new];
        p.supportsAlpha = NO;
        p.delegate = self;
        p.modalPresentationStyle = UIModalPresentationPopover;
        p.popoverPresentationController.sourceView = self.view;
        p.popoverPresentationController.sourceRect =
            CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
        [self presentViewController:p animated:YES completion:nil];
        return;
    }
    // iOS 14 以下：退化成手输 #RRGGBB
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"拾取参考颜色"
                                                               message:@"输入 #RRGGBB"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"#ffff00";
        tf.text = @"#ffff00";
    }];
    __weak typeof(self) weakSelf = self;
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault
                                       handler:^(UIAlertAction *act) {
        NSString *hex = a.textFields.firstObject.text ?: @"";
        [weakSelf cacApplyPickedColor:hex];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark UIColorPickerViewControllerDelegate

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController {
    [self cacApplyPickedUIColor:viewController.selectedColor];
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController {
    [self cacApplyPickedUIColor:viewController.selectedColor];
}

- (void)cacApplyPickedUIColor:(UIColor *)color {
    if (!color) return;
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return;
    NSString *hex = [NSString stringWithFormat:@"#%02X%02X%02X",
                     (unsigned)(lround(r * 255)), (unsigned)(lround(g * 255)), (unsigned)(lround(b * 255))];
    NSString *dsl = [self cacSetParam:@"颜色" value:hex inFormatDSL:[self cacCurrentTimeDSL]];
    [self cacWriteValue:dsl forKey:@"timeFormatParma"];
    [self cacReloadKey:@"timeFormatParma"];
}

- (void)cacApplyPickedColor:(NSString *)hex {
    NSString *h = [hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![h hasPrefix:@"#"]) h = [@"#" stringByAppendingString:h];
    if (h.length != 7) {
        [self cacToast:@"颜色格式不对，应为 #RRGGBB"];
        return;
    }
    NSString *dsl = [self cacSetParam:@"颜色" value:h inFormatDSL:[self cacCurrentTimeDSL]];
    [self cacWriteValue:dsl forKey:@"timeFormatParma"];
    [self cacReloadKey:@"timeFormatParma"];
    [self cacToast:[NSString stringWithFormat:@"已写入 颜色=%@", h]];
}

#pragma mark 在线格式样式（离线内置列表，原版是联网拉取）

- (void)getTimeStyle:(PSSpecifier *)specifier {
    (void)specifier;

    // ★ 这两条长格式串必须提成局部变量：
    //   直接写成 NSArray 字面量里相邻的 @"..." 会触发
    //   -Wobjc-string-concatenation（编译器以为你漏了逗号），而本工程开了 -Werror。
    // ★★ v0.9.4：胶囊色卡模型 = 空格段带背景色向右扩展（背景右=N），
    //   覆盖后面的文字。底色只挂在自己这段的 CTRun 上，不跨段。
    NSString *pillThreeLine =
        @"{格式= ,大小=8.5,背景颜色=#d71345,圆角方向=全部,圆角弧度=3,背景右=18,背景上=0.5,背景下=0.5}"
         "{格式=SC,大小=8,文字颜色=#fffffb,加粗=1,偏移=1.6}"
         "{格式= HH:mm ,大小=15,加粗=0.3,换行=1}"
         "{格式=MM/dd N1N2  ,大小=9,加粗=0.5,字距=-0.4}"
         "{格式= ,大小=9,背景颜色=#1e90ff,圆角方向=全部,圆角弧度=3,背景右=17,背景上=0.5,背景下=0.3}"
         "{格式=E,大小=8,文字颜色=#fffffb,加粗=0,偏移=1.2}"
         "{换行=1}"
         "{格式= ,大小=9,背景颜色=#1EC466,圆角方向=全部,圆角弧度=3,背景右=62,背景上=-4,背景下=4.6}"
         "{格式=距离NLJR天,大小=8.5,文字颜色=#fffffb,加粗=0.5,偏移=-2.3}";
    NSString *pillTwoCell =
        @"{格式= ,大小=10,背景颜色=#cd3333,圆角方向=全部,圆角弧度=3,背景右=45,背景上=1,背景下=1}"
         "{格式=HH:mm,大小=18,加粗=1,文字颜色=#ffffff}"
         "{格式= ,大小=10,背景颜色=#ff8c00,圆角方向=全部,圆角弧度=3,背景右=20,背景上=1,背景下=1}"
         "{格式=E1,大小=10,加粗=1,文字颜色=#ffffff}";

    NSString *fmt6 =
        @"{格式= ,大小=8.5,背景颜色=#d71345,圆角方向=全部,圆角弧度=3,背景右=18,背景上=0.5,背景下=0.5}"
        @"{格式=SC,大小=8,文字颜色=#fffffb,加粗=1,偏移=1.6}"
        @"{格式= HH:mm ,大小=15,加粗=0.3,换行=1}"
        @"{格式=MM/dd N1N2  ,大小=9,加粗=0.5,字距=-0.4}"
        @"{格式= ,大小=9,背景颜色=#1e90ff,圆角方向=全部,圆角弧度=3,背景右=17,背景上=0.5,背景下=0.3}"
        @"{格式=E,大小=8,文字颜色=#fffffb,加粗=0,偏移=1.2}"
        @"{换行=1}"
        @"{格式= ,大小=9,背景颜色=#1EC466,圆角方向=全部,圆角弧度=3,背景右=62,背景上=-4,背景下=4.6}"
        @"{格式=距离NLJR天,大小=8.5,文字颜色=#fffffb,加粗=0.5,偏移=-2.3}";
    NSString *fmt7 =
        @"{格式= ,大小=8.5,背景颜色=#d71345,圆角方向=全部,圆角弧度=3,背景右=18,背景上=0.5,背景下=0.5}"
        @"{格式=a,大小=8,文字颜色=#fffffb,加粗=1,偏移=1.5}"
        @"{格式= HH:mm ,大小=16,加粗=0.3,换行=1}"
        @"{格式=MM/ddN1N2 ,大小=9,加粗=0,字距=-0.4}"
        @"{格式= ,大小=9,背景颜色=#1e90ff,圆角方向=全部,圆角弧度=3,背景右=17,背景上=0.5,背景下=0.3}"
        @"{格式=E,大小=8,文字颜色=#fffffb,加粗=0,偏移=0.6}"
        @"{换行=1}"
        @"{格式=距离NLJR天|GLJR天,大小=8,加粗=0,偏移=-4}";
    NSString *fmt8 =
        @"{格式=  周,大小=10,文字颜色=#ffffff,偏移=-1.5,字距=-9.9,加粗=1,"
        @"背景颜色=#FF3D00,背景透明=1,圆角方向=全部,圆角弧度=2.5,背景右=10,背景上=-3,背景下=16}"
        @"{格式=     MM/dd,大小=10,加粗=0.5}"
        @"{格式= N1N2,大小=9,加粗=0.8}"
        @"{换行=1}"
        @"{格式=E1 ,文字颜色=#ffffff,大小=10,偏移=1,字距=-9,加粗=1}"
        @"{格式=   HH:mm:ss,大小=15.5,加粗=0.5,偏移=-1}";

    NSArray<NSArray<NSString *> *> *styles = @[
        @[@"格式一 · 24小时", @"{格式=HH:mm,大小=16,加粗=1}"],
        @[@"格式二 · 12小时+状语", @"{格式=h:mm,大小=16,加粗=1}{格式=a,大小=10,加粗=1}"],
        @[@"格式三 · 时间+周几", @"{格式=HH:mm,大小=16,加粗=1}{格式=E,大小=11,加粗=1}"],
        @[@"格式四 · 日期/时间两行", @"{格式=MM/dd,大小=11,加粗=1}{换行=1}{格式=HH:mm,大小=18,加粗=1}"],
        @[@"格式五 · 官方参考（三行）",
          @"{格式=MM/dd N1N2,大小=9,加粗=1,换行=1}{换行=1}{格式=HH:mm ,大小=22,加粗=1,字距=-0.8}{格式=E,大小=9,加粗=1,换行=1,偏移=9}{格式=a,大小=9,加粗=1,偏移=13}"],
        @[@"格式六 · 彩色胶囊（时辰/三行）", fmt6],
        @[@"格式七 · 状语+双倒计时", fmt7],
        @[@"格式八 · 周几胶囊+带秒", fmt8],
        @[@"彩色胶囊 · 三行（时辰/时间/节日）", pillThreeLine],
        @[@"彩色胶囊 · 一行两格", pillTwoCell],
        @[@"时辰 · 农历", @"{格式=SC ,大小=14,加粗=1}{格式=N1N2,大小=12,加粗=1}"],
        @[@"节日倒计时", @"{格式=距离NLJR天,大小=12,加粗=1}"],
    ];

    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"在线格式样式"
                                                              message:@"选择一个内置样式写入「格式串」"
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSArray<NSString *> *s in styles) {
        [a addAction:[UIAlertAction actionWithTitle:s[0] style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *act) {
            [weakSelf cacWriteValue:s[1] forKey:@"timeFormatParma"];
            [weakSelf cacWriteValue:@YES forKey:@"isTimeFormatSwitch"];
            [weakSelf cacReloadKey:@"timeFormatParma"];
            [weakSelf cacToast:@"已写入并打开「自定格式开关」"];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark 时间格式说明

- (void)cacFormatHelp:(PSSpecifier *)specifier {
    (void)specifier;
    NSString *txt =
    @"重要说明(自定义时间格式)\n"
     "/*********** 自定义格式关键字 ***********/\n"
     "HH = 24小时    h = 12小时    mm = 分钟\n"
     "MM = 月份      dd = 日\n"
     "E = 周几   E1 = 周几的几   EEEE = 星期几\n"
     "N1 = 农历月    N2 = 农历日    N = 农历月日\n"
     "N4 = 农历年(生肖)   SC = 时辰   SC1 = 时辰首字\n"
     "a = 时间状语(凌晨 拂晓 黎明 黄昏 正午等)\n"
     "DW = 电池温度    DL = 电池当前电流\n\n"
     "/*********** 格式参数设置 ***********/\n"
     "{} 里面为要显示的内容，可以无限制设置\n"
     "NLJR 为农历节日倒计时天数  例如:NLJR=春节:30天\n"
     "GLJR 为公历节日倒计时天数  例如:GLJR=情人节:30天\n\n"
     "大小 = 字体大小      例如:大小=12\n"
     "颜色 = 颜色          例如:颜色=#ffff00\n"
     "     （旧写法「文字颜色」同样支持）\n"
     "颜色二 = 自适应颜色\n"
     "加粗 = 粗细，-1 至 1 可调   例如:加粗=0.5\n"
     "E1 = 取星期的天数   例如:礼拜E1=礼拜一\n"
     "格式 = 具体内容     例如:格式=MM/dd 显示为 12/20\n"
     "换行 = 增加显示行数  例如:{换行=1} 显示1行\n"
     "偏移 = 上下距离，正数向上，负数向下  例如:偏移=8.5\n"
     "字距 = 字符间距，正负可调   例如:字距=-0.8\n\n"
     "/*********** 背景（彩色胶囊）***********/\n"
     "★ 胶囊做法：在文字前面放一个空格段，给它设背景颜色 + 背景右=N，\n"
     "  底色就会向右扩展 N 点，把后面的文字包进彩色胶囊里。\n"
     "  也可把背景颜色直接写在文字段上（底色紧贴文字）。\n\n"
     "背景颜色 = 这一段的底色   例如:背景颜色=#d71345\n"
     "背景左/背景上/背景右/背景下 = 底色向外扩出的距离\n"
     "     正数=向外扩、负数=向内收   例如:背景右=18\n"
     "圆角方向 = 全部 / 左上 右上 左下 右下 / 上 下 左 右 / 无\n"
     "圆角弧度 = 圆角大小   例如:圆角弧度=3\n"
     "边框颜色 = 描边色    边框粗细 = 描边线宽\n"
     "背景透明 / 边框透明 = 不透明度，0~1，1=完全不透明（默认）\n\n"
     "设置样式时多个参数用英文逗号“,”隔开\n"
     "{格式=MM月dd日,大小=12}\n\n"
     "【彩色胶囊参考格式】\n"
     "{格式= ,大小=8.5,背景颜色=#d71345,圆角方向=全部,圆角弧度=3,背景右=18,背景上=0.5,背景下=0.5}"
     "{格式=SC,大小=8,文字颜色=#fffffb,加粗=1,偏移=1.6}"
     "{格式= HH:mm ,大小=15,加粗=0.3,换行=1}"
     "{格式=MM/dd N1N2  ,大小=9,加粗=0.5,字距=-0.4}"
     "{格式= ,大小=9,背景颜色=#1e90ff,圆角方向=全部,圆角弧度=3,背景右=17,背景上=0.5,背景下=0.3}"
     "{格式=E,大小=8,文字颜色=#fffffb,加粗=0,偏移=1.2}\n\n"
     "【纯文字参考格式】\n"
     "{格式=MM/dd N1N2,大小=9,换行=1}{换行=1}"
     "{格式=HH:mm ,大小=22,加粗=0.5,字距=-0.8}"
     "{格式=E,大小=9,加粗=1,换行=1,偏移=9}"
     "{格式=a,大小=9,加粗=1,偏移=13}";

    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"时间格式说明"
                                                               message:txt
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"我知道了" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark 恢复默认位置

- (void)reSetOrigin:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)@"WinSpeedOrigin", NULL,
                                 (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
        [self cacToast:@"悬浮窗位置已恢复默认"];
    } @catch (NSException *e) {}
}

// ★ v0.9.104：状态栏网速「恢复默认位置」
//   只清位置/宽高四个键，不动开关和其它样式 —— 用户点这个按钮的意图是
//   「摆歪了，先回到能看见的地方」，不是「把我所有设置清空」。
// ★ v0.9.107：测试振动。
//   设置面板是独立进程，本身没有振动权限/上下文；发一条 Darwin 通知，
//   由 SpringBoard 里的 CACVibration 按当前偏好振一次 —— 这样「测试」看到的
//   就是真实通话时的那一记振动，而不是另一个近似的实现。
- (void)vibrationTest:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.dev.callassiststatusbar.vibtest"),
                                             NULL, NULL, true);
        [self cacToast:@"已发送测试振动"];
    } @catch (NSException *e) {}
}

// ★ v0.9.115：T9「重建联系人索引」。
//   索引建在 MobilePhone 进程里（通讯录遍历 + 拼音转换），设置面板够不到，
//   所以发一条 Darwin 通知让电话进程自己重建。
- (void)t9ReloadIndex:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.dev.callassiststatusbar.t9reload"),
                                             NULL, NULL, true);
        [self cacToast:@"已通知电话进程重建索引（下次打开拨号盘生效）"];
    } @catch (NSException *e) {}
}

#pragma mark - v0.9.120 新增按钮

// 录音目录：与守护进程 / dylib 约定同一个路径，几处必须一致。
// ★ v0.9.175：主目录搬到 /var/jb/usr/share/callassist/Recordings ——
//   电话 App（MobilePhone）沙盒读不到 /var/mobile/Library/...，播放条就取不到文件；
//   /var/jb 下的路径已验证可读（T9 的 phone.dat 就在同一个父目录）。
//   老目录继续扫（兼容升级前录的文件），不删不搬。
static NSString * const CACRecordDir       = @"/var/jb/usr/share/callassist/Recordings";
static NSString * const CACRecordDirLegacy = @"/var/mobile/Library/CallAssist/Recordings";

static NSArray<NSString *> *CACRecordDirs(void) {
    return @[ CACRecordDir, CACRecordDirLegacy ];
}

/// ★ 设置 App 也在沙盒里：录音文件读得到、目录写不了，rename / unlink 会被拒。
///   删除统一发指令给 root 的 CACRecDaemon 执行（它不受沙盒限制）。
static BOOL CACTrashFileViaDaemon(NSString *path) {
    if (!path.length) return NO;
    NSDictionary *cmd = @{ @"action": @"delete", @"path": path,
                           @"ts": @([[NSDate date] timeIntervalSince1970]) };
    // ★ v0.9.207：一条指令一个文件。之前共用一个 cac_filecmd.plist，
    //   全选删除时后面的把前面的覆盖掉，实际只删掉一条。
    static NSInteger seq = 0;
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac_filecmd.d"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *f = [dir stringByAppendingPathComponent:
                   [NSString stringWithFormat:@"%.6f-%d-%ld.plist",
                    [[NSDate date] timeIntervalSince1970], getpid(), (long)(++seq)]];
    BOOL ok = [cmd writeToFile:f atomically:YES];
    if (ok)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.dev.callassiststatusbar.filecmd"),
                                             NULL, NULL, true);
    return ok;
}

/// 同名文件优先取主目录，其次老目录（v0.9.185 起统一走 CACRecAbsPath）

- (void)t9ColorHelp:(PSSpecifier *)specifier {
    (void)specifier;
    NSString *msg = @"填 6 位十六进制颜色，例如：\n"
                    @"#007AFF  系统蓝\n"
                    @"#34C759  系统绿\n"
                    @"#FF9500  系统橙\n"
                    @"#FF3B30  系统红\n"
                    @"#AF52DE  系统紫\n\n"
                    @"留空表示使用系统默认高亮色。";
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"颜色代码说明"
                                                              message:msg
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)recOpenFolder:(PSSpecifier *)specifier {
    (void)specifier;
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:CACRecordDir withIntermediateDirectories:YES attributes:nil error:NULL];

    NSMutableArray *names = [NSMutableArray array];
    for (NSString *d in CACRecordDirs()) {
        NSArray *files = [fm contentsOfDirectoryAtPath:d error:NULL] ?: @[];
        for (NSString *f in files) {
            if (!([f hasSuffix:@".m4a"] || [f hasSuffix:@".mp3"] || [f hasSuffix:@".wav"])) continue;
            if (![names containsObject:f]) [names addObject:f];
        }
    }
    NSString *msg = names.count
        ? [NSString stringWithFormat:@"共 %lu 个录音：\n\n%@",
           (unsigned long)names.count, [names componentsJoinedByString:@"\n"]]
        : @"还没有录音文件。\n开启「启用通话录音」后，通话结束会自动保存在这里。";
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"录音文件"
                                                              message:msg
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)recOpenFilza:(PSSpecifier *)specifier {
    (void)specifier;
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:CACRecordDir withIntermediateDirectories:YES attributes:nil error:NULL];
    [fm setAttributes:@{ NSFilePosixPermissions : @0777 } ofItemAtPath:CACRecordDir error:NULL];

    // 0.9.385：修复点击没反应 —— 最新录音文件名里带中文，旧代码
    // [NSURL URLWithString:@"filza://view/.../主号-来电-...m4a"] 返回 nil，
    // 于是 if (u) 不成立，静默什么都不做。这里必须做 percent 编码；
    // 并依次尝试「最新文件 → 目录 → 解析符号链接后的真实路径」，全失败才弹窗。
    NSString *newest = nil;
    NSDate *bestDate = nil;
    NSArray *names = [fm contentsOfDirectoryAtPath:CACRecordDir error:NULL] ?: @[];
    for (NSString *n in names) {
        if ([n hasPrefix:@"."]) continue;
        NSString *full = [CACRecordDir stringByAppendingPathComponent:n];
        NSDictionary *attr = [fm attributesOfItemAtPath:full error:NULL];
        if (![attr[NSFileType] isEqualToString:NSFileTypeRegular]) continue;
        NSDate *m = attr[NSFileModificationDate];
        if (!bestDate || (m && [m compare:bestDate] == NSOrderedDescending)) {
            bestDate = m; newest = full;
        }
    }
    NSString *realDir = [CACRecordDir stringByResolvingSymlinksInPath] ?: CACRecordDir;
    NSString *realNewest = newest.length ? [newest stringByResolvingSymlinksInPath] : nil;
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    if (newest.length) [paths addObject:newest];
    [paths addObject:CACRecordDir];
    if (realNewest.length && ![paths containsObject:realNewest]) [paths addObject:realNewest];
    if (realDir.length && ![paths containsObject:realDir]) [paths addObject:realDir];

    NSCharacterSet *allow = [NSCharacterSet URLPathAllowedCharacterSet];
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    for (NSString *p in paths) {
        NSString *enc = [p stringByAddingPercentEncodingWithAllowedCharacters:allow];
        if (!enc.length) continue;
        NSURL *u = [NSURL URLWithString:[@"filza://view" stringByAppendingString:enc]];
        if (u && ![urls containsObject:u]) [urls addObject:u];
    }
    if (urls.count == 0) { [self cacToast:@"录音目录不可用"]; return; }

    __weak typeof(self) ws = self;
    __block NSInteger attempt = 0;
    __block void (^tryNext)(void) = nil;
    tryNext = ^{
        if (attempt >= (NSInteger)urls.count) {
            tryNext = nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                UIPasteboard.generalPasteboard.string = CACRecordDir;
                UIAlertController *a = [UIAlertController
                    alertControllerWithTitle:@"打不开 Filza"
                                     message:[NSString stringWithFormat:@"请确认已安装 Filza；录音目录已复制到剪贴板：\n%@", CACRecordDir]
                              preferredStyle:UIAlertControllerStyleAlert];
                [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
                [ws presentViewController:a animated:YES completion:nil];
            });
            return;
        }
        NSURL *u = urls[(NSUInteger)attempt++];
        @try {
            [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:^(BOOL success) {
                if (success) { tryNext = nil; return; }
                dispatch_async(dispatch_get_main_queue(), ^{ if (tryNext) tryNext(); });
            }];
        } @catch (NSException *e) {
            if (tryNext) tryNext();
        }
    };
    dispatch_async(dispatch_get_main_queue(), ^{ if (tryNext) tryNext(); });
}

- (void)recShareAll:(PSSpecifier *)specifier {
    (void)specifier;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray *urls = [NSMutableArray array];
    for (NSString *d in CACRecordDirs()) {
        NSArray *files = [fm contentsOfDirectoryAtPath:d error:NULL] ?: @[];
        for (NSString *f in files) {
            if (!([f hasSuffix:@".m4a"] || [f hasSuffix:@".mp3"] || [f hasSuffix:@".wav"])) continue;
            [urls addObject:[NSURL fileURLWithPath:[d stringByAppendingPathComponent:f]]];
        }
    }
    if (urls.count == 0) { [self cacToast:@"没有可分享的录音"]; return; }

    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:urls
                                                                     applicationActivities:nil];
    @try {
        vc.popoverPresentationController.sourceView = self.view;
        vc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds),
                                                                 CGRectGetMidY(self.view.bounds), 1, 1);
        [self presentViewController:vc animated:YES completion:nil];
    } @catch (NSException *e) {}
}

- (BOOL)cacImportDialerBG:(NSURL *)url error:(NSError **)outErr {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = CACDBGDirPath();
    if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES
                        attributes:nil error:outErr]) return NO;
    for (NSString *e in CACDBGExts()) {
        [fm removeItemAtPath:[dir stringByAppendingPathComponent:
                              [@"bg" stringByAppendingPathExtension:e]] error:NULL];
    }
    NSString *ext = url.pathExtension.lowercaseString;
    if (!ext.length || ![CACDBGExts() containsObject:ext]) ext = @"mp4";
    NSString *dst = [dir stringByAppendingPathComponent:[@"bg" stringByAppendingPathExtension:ext]];
    if (![fm copyItemAtURL:url toURL:[NSURL fileURLWithPath:dst] error:outErr]) return NO;
    [fm setAttributes:@{ NSFilePosixPermissions : @0644 } ofItemAtPath:dst error:NULL];
    return YES;
}

- (void)dialerBGChoose:(PSSpecifier *)specifier {
    (void)specifier;
    _cacPickerForIsland = NO;
    PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
    cfg.filter = [PHPickerFilter anyFilterMatchingSubfilters:
                  @[ PHPickerFilter.imagesFilter, PHPickerFilter.videosFilter ]];
    cfg.selectionLimit = 1;
    PHPickerViewController *p = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    p.delegate = self;
    @try {
        [self presentViewController:p animated:YES completion:nil];
    } @catch (NSException *e) {
        [self cacToast:@"打不开相册选择器"];
    }
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    BOOL forIsland = _cacPickerForIsland;
    _cacPickerForIsland = NO;
    if (results.count == 0) return;
    PHPickerResult *r = results.firstObject;
    NSItemProvider *prov = r.itemProvider;
    BOOL movie = [prov hasItemConformingToTypeIdentifier:@"public.movie"];
    NSString *typeId = movie ? @"public.movie" : @"public.image";
    __weak typeof(self) ws = self;
    [prov loadFileRepresentationForTypeIdentifier:typeId
                                completionHandler:^(NSURL *url, NSError *error) {
        if (!url) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [ws cacToast:[NSString stringWithFormat:@"读取素材失败：%@",
                              error.localizedDescription ?: @"未知错误"]];
            });
            return;
        }
        NSError *err = nil;
        BOOL ok = forIsland ? [ws cacImportIslandBG:url error:&err]
                            : [ws cacImportDialerBG:url error:&err];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) {
                [ws cacToast:[NSString stringWithFormat:@"写入素材目录失败：%@",
                              err.localizedDescription ?: @"权限不足"]];
                return;
            }
            [ws cacWriteValue:@YES forKey:(forIsland ? @"islandBgEnable" : @"dialerBGEnable")];
            CACDumpPrefsMirror();
            [ws reloadSpecifiers];
            [ws cacToast:(forIsland ? @"已设为上岛背景，可点「预览效果」查看"
                                    : @"已应用，去「拨号键盘」看看效果")];
        });
    }];
}

- (void)dialerBGPreview:(PSSpecifier *)specifier {
    (void)specifier;
    NSString *path = CACDBGCurrent();
    if (!path.length) { [self cacToast:@"还没有背景素材，先点「选择背景」"]; return; }

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor blackColor];
    vc.modalPresentationStyle = UIModalPresentationFullScreen;

    CGFloat dim = [CACDBGReadValue(@"dialerBGDim", @0.15) doubleValue];
    CGFloat alpha = [CACDBGReadValue(@"dialerBGAlpha", @1.0) doubleValue];
    NSInteger mode = [CACDBGReadValue(@"dialerBGMode", @0) integerValue];

    UIView *host = [[UIView alloc] initWithFrame:vc.view.bounds];
    host.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    host.alpha = MAX(0.0, MIN(1.0, alpha));
    host.clipsToBounds = YES;
    [vc.view addSubview:host];

    if (CACDBGIsVideo(path)) {
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:path]];
        AVQueuePlayer *q = [AVQueuePlayer queuePlayerWithItems:@[ item ]];
        q.muted = YES;
        AVPlayerLooper *looper = [AVPlayerLooper playerLooperWithPlayer:q templateItem:item];
        AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:q];
        layer.frame = host.bounds;
        layer.videoGravity = (mode == 1) ? AVLayerVideoGravityResizeAspect
                                         : AVLayerVideoGravityResizeAspectFill;
        [host.layer addSublayer:layer];
        [q play];
        objc_setAssociatedObject(vc, "cacDBGPreviewPlayer", q, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(vc, "cacDBGPreviewLooper", looper, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        UIImageView *iv = [[UIImageView alloc] initWithFrame:host.bounds];
        iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        iv.contentMode = (mode == 1) ? UIViewContentModeScaleAspectFit
                                     : UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        iv.image = [UIImage imageWithContentsOfFile:path];
        [host addSubview:iv];
    }

    UIView *dimV = [[UIView alloc] initWithFrame:vc.view.bounds];
    dimV.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    dimV.backgroundColor = [UIColor blackColor];
    dimV.alpha = MAX(0.0, MIN(1.0, dim));
    dimV.userInteractionEnabled = NO;
    [vc.view addSubview:dimV];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(CGRectGetWidth(vc.view.bounds) - 78.0, 52.0, 62.0, 40.0);
    close.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [close setTitle:@"关闭" forState:UIControlStateNormal];
    [close setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [close addTarget:self action:@selector(cacCloseDialerPreview)
    forControlEvents:UIControlEventTouchUpInside];
    [vc.view addSubview:close];

    @try {
        [self presentViewController:vc animated:YES completion:nil];
    } @catch (NSException *e) {}
}

- (void)cacCloseDialerPreview {
    @try { [self dismissViewControllerAnimated:YES completion:nil]; } @catch (NSException *e) {}
}

- (void)dialerBGClear:(PSSpecifier *)specifier {
    (void)specifier;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = CACDBGDirPath();
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:dir error:NULL] ?: @[];
    NSUInteger n = 0;
    for (NSString *f in files) {
        if (![CACDBGExts() containsObject:f.pathExtension.lowercaseString]) continue;
        if ([fm removeItemAtPath:[dir stringByAppendingPathComponent:f] error:NULL]) n++;
    }
    [self cacWriteDict:@{ @"dialerBGEnable" : @NO }];
    [self reloadSpecifiers];
    [self cacToast:[NSString stringWithFormat:@"已清理 %lu 个素材，并关闭拨号背景",
                    (unsigned long)n]];
}

- (void)dialerBGOpenDir:(PSSpecifier *)specifier {
    (void)specifier;
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:CACDBGDirPath() withIntermediateDirectories:YES attributes:nil error:NULL];
    NSURL *u = [NSURL URLWithString:[@"filza://" stringByAppendingString:CACDBGDirPath()]];
    @try {
        if (u) [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
    } @catch (NSException *e) {}
}

#pragma mark 上岛背景（0.9.371）

- (BOOL)cacImportIslandBG:(NSURL *)url error:(NSError **)outErr {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = CACIBGDirPath();
    if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:outErr]) return NO;
    [fm setAttributes:@{ NSFilePosixPermissions : @0777 } ofItemAtPath:dir error:NULL];
    for (NSString *e in CACIBGExts()) {
        [fm removeItemAtPath:[dir stringByAppendingPathComponent:
                              [@"bg" stringByAppendingPathExtension:e]] error:NULL];
    }
    NSString *ext = url.pathExtension.lowercaseString;
    if (!ext.length || ![CACIBGExts() containsObject:ext]) ext = @"mp4";
    NSString *dst = [dir stringByAppendingPathComponent:[@"bg" stringByAppendingPathExtension:ext]];
    if (![fm copyItemAtURL:url toURL:[NSURL fileURLWithPath:dst] error:outErr]) return NO;
    [fm setAttributes:@{ NSFilePosixPermissions : @0644 } ofItemAtPath:dst error:NULL];
    return YES;
}

- (void)islandBGChoose:(PSSpecifier *)specifier {
    (void)specifier;
    _cacPickerForIsland = YES;
    PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
    cfg.filter = [PHPickerFilter anyFilterMatchingSubfilters:
                  @[ PHPickerFilter.imagesFilter, PHPickerFilter.videosFilter ]];
    cfg.selectionLimit = 1;
    PHPickerViewController *p = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    p.delegate = self;
    @try {
        [self presentViewController:p animated:YES completion:nil];
    } @catch (NSException *e) {
        _cacPickerForIsland = NO;
        [self cacToast:@"打不开相册选择器"];
    }
}

- (void)islandBGPreview:(PSSpecifier *)specifier {
    (void)specifier;
    NSString *path = CACIBGCurrent();
    if (!path.length) { [self cacToast:@"还没有背景素材，先点「选择背景 / 视频」"]; return; }
    CACIslandBGPreviewController *vc = [CACIslandBGPreviewController new];
    vc.path = path;
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    @try {
        [self presentViewController:vc animated:YES completion:nil];
    } @catch (NSException *e) {
        [self cacToast:@"打不开预览"];
    }
}

- (void)islandBGClear:(PSSpecifier *)specifier {
    (void)specifier;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = CACIBGDirPath();
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:dir error:NULL] ?: @[];
    NSUInteger n = 0;
    for (NSString *f in files) {
        if (![CACIBGExts() containsObject:f.pathExtension.lowercaseString]) continue;
        if ([fm removeItemAtPath:[dir stringByAppendingPathComponent:f] error:NULL]) n++;
    }
    [self cacWriteValue:@NO forKey:@"islandBgEnable"];
    CACDumpPrefsMirror();
    [self reloadSpecifiers];
    [self cacToast:[NSString stringWithFormat:@"已清理 %lu 个素材，并关闭上岛背景", (unsigned long)n]];
}

- (void)islandBGOpenDir:(PSSpecifier *)specifier {
    (void)specifier;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = CACIBGDirPath();
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    [fm setAttributes:@{ NSFilePosixPermissions : @0777 } ofItemAtPath:dir error:NULL];
    NSURL *u = [NSURL URLWithString:[@"filza://" stringByAppendingString:dir]];
    if (!u) { [self cacToast:@"打不开文件管理器"]; return; }
    __weak typeof(self) ws = self;
    @try {
        [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:^(BOOL success) {
            if (success) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                UIAlertController *a = [UIAlertController
                    alertControllerWithTitle:@"打不开 Filza"
                                     message:[NSString stringWithFormat:@"请先安装 Filza，或手动前往素材目录：\n%@", dir]
                              preferredStyle:UIAlertControllerStyleAlert];
                [a addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
                [ws presentViewController:a animated:YES completion:nil];
            });
        }];
    } @catch (NSException *e) {}
}

- (void)blkCopyDB:(PSSpecifier *)specifier {
    (void)specifier;
    NSString *msg = @"骚扰拦截需要在「管家类」App 里先把号码库写入数据库，"
                    @"本插件再从这里读取。\n\n"
                    @"如果还没安装管家类 App，这个开关暂时不会生效。";
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"复制数据库"
                                                              message:msg
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)stateSpeedResetPosition:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        for (NSString *k in @[@"stateSpeedOriginX", @"stateSpeedOriginY",
                              @"stateSpeedWidth",   @"stateSpeedHeight"]) {
            CFPreferencesSetAppValue((__bridge CFStringRef)k, NULL,
                                     (__bridge CFStringRef)CACPrefsDomain);
        }
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
        [self cacToast:@"状态栏网速位置已恢复默认"];
    } @catch (NSException *e) {}
}

- (void)weatherResetOrigin:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)@"weatherOrigin", NULL,
                                 (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
        [self cacToast:@"天气位置已恢复默认"];
    } @catch (NSException *e) {}
}

// ★ v0.9.36：悬浮时间窗「恢复默认位置」
- (void)floatTimeResetOrigin      { [self floatTimeResetOrigin:nil]; }
- (void)floatTimeResetOrigin:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)@"FloatTimeOrigin", NULL,
                                 (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
        [self cacToast:@"悬浮时间窗位置已恢复默认"];
    } @catch (NSException *e) {}
}

- (void)cacToast:(NSString *)msg {
    @try {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:nil
                                                                   message:msg
                                                            preferredStyle:UIAlertControllerStyleAlert];
        [self presentViewController:a animated:YES completion:^{
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [a dismissViewControllerAnimated:YES completion:nil];
            });
        }];
    } @catch (NSException *e) {}
}

#pragma mark 天气：获取定位（GPS，优先）/ IP（兜底）

/// ★ v0.9.35：「获取定位（GPS）」按钮。
///   设置面板 bundle 跑在 Preferences.app 里，而它**没有**定位权限（无 usage description），
///   在设置里直接调 CoreLocation 会被系统直接拒绝（这就是上一版「授权失败」的根因）。
///   所以这里只发一个 Darwin 通知，真正取 GPS 的是 dylib 里、跑在 SpringBoard 进程的那一份
///   （系统进程有定位能力、不弹 App 级授权窗）。拿到坐标后 dylib 回两个通知：
///     · weatherGPSSuccess → 弹成功、读回城市名
///     · weatherGPSFail    → 退回 IP 定位
- (void)weatherAutoLocate:(PSSpecifier *)specifier {
    (void)specifier;
    _cacGpsSettled = NO;
    // ★ v0.9.56：切回「自动定位」模式，并在拿到坐标前先作废旧坐标 ——
    //   否则 dylib 会拿上一次的旧坐标继续取数（表现：「点了定位，天气却没换」）。
    [self cacWriteDict:@{ @"weatherLocMode" : @0,
                          @"weatherLat"     : @0,
                          @"weatherLon"     : @0,
                          @"weatherGpsCity" : @"" }];
    [self cacToast:@"正在获取定位（GPS）…"];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)@"com.dev.callassiststatusbar/weatherGPSRequest",
                                         NULL, NULL, true);
    // 兜底：14 秒没回执（极少数情况 SpringBoard 没在跑）就退回 IP
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(cacGPSFallback) object:nil];
    [self performSelector:@selector(cacGPSFallback) withObject:nil afterDelay:14.0];
}

- (void)cacGPSFallback {
    if (_cacGpsSettled) return;
    _cacGpsSettled = YES;
    [self cacToast:@"GPS 无响应，改用 IP 定位…"];
    [self cacLocateViaIP];
}

#pragma mark GPS 结果回调（dylib 经 Darwin 通知回传）

- (void)cacSetupGPSResultObserver {
    if (_cacGpsObsReady) return;
    _cacGpsObsReady = YES;
    @try {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(cacWeatherGPSSuccess:)
                                                     name:@"CACWeatherGPSSuccessNote"
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(cacWeatherGPSFail:)
                                                     name:@"CACWeatherGPSFailNote"
                                                   object:nil];
        // Darwin → NSNotification 桥（进程级只装一次）
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL, &CACWeatherGPSResultCB,
                                            (__bridge CFStringRef)@"com.dev.callassiststatusbar/weatherGPSSuccess",
                                            NULL, CFNotificationSuspensionBehaviorCoalesce);
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL, &CACWeatherGPSResultCB,
                                            (__bridge CFStringRef)@"com.dev.callassiststatusbar/weatherGPSFail",
                                            NULL, CFNotificationSuspensionBehaviorCoalesce);
        });
    } @catch (NSException *e) {}
}

- (BOOL)cacIsVisible {
    return (self.isViewLoaded && self.view.window != nil);
}

- (void)cacWeatherGPSSuccess:(NSNotification *)n {
    if (![self cacIsVisible]) return;
    _cacGpsSettled = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(cacGPSFallback) object:nil];
    NSString *city = (__bridge_transfer NSString *)CFPreferencesCopyAppValue(
                            (__bridge CFStringRef)@"weatherCity",
                            (__bridge CFStringRef)CACPrefsDomain) ?: @"";
    [self cacToast:[NSString stringWithFormat:@"GPS 定位成功：%@", city]];
    [self cacReloadKey:@"weatherCity"];
}

- (void)cacWeatherGPSFail:(NSNotification *)n {
    if (![self cacIsVisible]) return;
    _cacGpsSettled = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(cacGPSFallback) object:nil];
    [self cacToast:@"GPS 定位不可用，已改用 IP 定位"];
    [self cacLocateViaIP];
}

#pragma mark 天气：IP 定位（★ v0.9.49 多接口兜底）

//  老实现只有一个 `whois.pconline.com.cn/ipJson.jsp?ip=`，两个隐患：
//    ① **漏了 `json=true`** —— 该接口不带这个参数会返回
//       `if(window.IPCallBack){IPCallBack({...});}` 的 JS 包装；
//    ② 单点依赖，接口一变/被墙，整条 IP 定位就静默失败。
//  用户看到的正是「GPS 和 IP 定位都识别不到位置」。
//  现在：5 个接口依次试，谁先给出城市名就用谁；能拿到经纬度的直接写坐标，
//  让天气端跳过地理编码（又快又准）。

/// 从字典里按候选键取第一个非空字符串（不同接口字段名不一样）
static NSString *CACPickString(NSDictionary *d, NSArray<NSString *> *keys) {
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    for (NSString *k in keys) {
        id v = d[k];
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return (NSString *)v;
    }
    return nil;
}

/// 从字典里按候选键取第一个非零数值（纬度/经度）
static double CACPickDouble(NSDictionary *d, NSArray<NSString *> *keys) {
    if (![d isKindOfClass:[NSDictionary class]]) return 0.0;
    for (NSString *k in keys) {
        id v = d[k];
        if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v doubleValue];
        if ([v isKindOfClass:[NSString class]]) {
            double x = [(NSString *)v doubleValue];
            if (x != 0.0) return x;
        }
    }
    return 0.0;
}

/// 定位诊断日志（写在插件偏好目录；写不进去也不影响功能）
- (void)cacLocateLog:(NSString *)fmt, ... {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], msg];
        NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
        NSArray<NSString *> *paths = @[
            @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.location.log",
            [NSTemporaryDirectory() stringByAppendingPathComponent:@"callassist-location.log"]
        ];
        for (NSString *path in paths) {
            if (!path) continue;
            NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
            if (fh) {
                @try { [fh seekToEndOfFile]; [fh writeData:data]; [fh closeFile]; return; }
                @catch (NSException *e) { @try { [fh closeFile]; } @catch (NSException *e2) {} }
            } else if ([data writeToFile:path atomically:NO]) {
                return;
            }
        }
    } @catch (NSException *e) {}
}

- (void)cacLocateViaIP {
    NSArray<NSString *> *eps = @[
        // ① 太平洋电脑网（国内最准；**必须带 json=true**，返回 GBK）
        @"https://whois.pconline.com.cn/ipJson.jsp?ip=&json=true",
        // ② realip.cc（国内可直连，且带经纬度）
        @"https://realip.cc/",
        // ③ ipwhois.app（HTTPS，带经纬度）
        @"https://ipwhois.app/json/?format=json",
        // ④ ipapi.co（HTTPS，带经纬度）
        @"https://ipapi.co/json/",
        // ⑤ freeipapi（HTTPS，带经纬度）
        @"https://freeipapi.com/api/json",
    ];
    [self cacLocateLog:@"[loc] ---- IP 定位开始（GPS 已不可用）----"];
    [self cacLocateTryEndpoints:eps idx:0];
}

/// 依次试接口；第 i 个失败就试 i+1，全失败才报错
- (void)cacLocateTryEndpoints:(NSArray<NSString *> *)eps idx:(NSUInteger)i {
    if (i >= eps.count) {
        [self cacLocateLog:@"[loc] 全部 %lu 个 IP 接口都没拿到城市", (unsigned long)eps.count];
        [self cacToast:@"IP 定位失败，请检查网络"];
        return;
    }
    NSString *urlStr = eps[i];
    NSURL *u = [NSURL URLWithString:urlStr];
    if (!u) { [self cacLocateTryEndpoints:eps idx:i + 1]; return; }

    [self cacLocateLog:@"[loc] 试 %@", urlStr];
    NSURLRequest *req = [NSURLRequest requestWithURL:u
                                         cachePolicy:NSURLRequestReloadIgnoringCacheData
                                     timeoutInterval:8];
    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        __strong typeof(weakSelf) ss = weakSelf;
        if (!ss) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                if (e) {
                    [ss cacLocateLog:@"[loc] 网络错误 %@ → %@", urlStr, e.localizedDescription];
                    [ss cacLocateTryEndpoints:eps idx:i + 1]; return;
                }
                NSString *raw = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
                if (!raw) raw = [[NSString alloc] initWithData:d encoding:0x80000632]; // GBK
                if (!raw || raw.length == 0) {
                    [ss cacLocateLog:@"[loc] 返回空/解码失败 %@", urlStr];
                    [ss cacLocateTryEndpoints:eps idx:i + 1]; return;
                }
                // 抽出 JSON 对象（pconline 会包一层 JS，realip.cc 等直接是裸 JSON）
                NSString *jsonStr = raw;
                NSRange ob = [raw rangeOfString:@"{"];
                NSRange cb = [raw rangeOfString:@"}" options:NSBackwardsSearch];
                if (ob.location != NSNotFound && cb.location != NSNotFound && cb.location > ob.location)
                    jsonStr = [raw substringWithRange:NSMakeRange(ob.location, cb.location - ob.location + 1)];

                id j = [NSJSONSerialization JSONObjectWithData:
                            [jsonStr dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
                NSDictionary *jd = [j isKindOfClass:[NSDictionary class]] ? (NSDictionary *)j : nil;

                NSString *city = CACPickString(jd, @[@"city", @"city_name", @"cityName",
                                                     @"pro", @"province", @"region"]);
                double lat = CACPickDouble(jd, @[@"latitude", @"lat"]);
                double lon = CACPickDouble(jd, @[@"longitude", @"lon", @"lng"]);
                BOOL hasCoord = (lat != 0.0 && lon != 0.0);

                if (city.length == 0 && !hasCoord) {
                    [ss cacLocateLog:@"[loc] 没解析出城市/坐标 %@（原文前 80 字：%@）",
                                    urlStr, [raw substringToIndex:MIN((NSUInteger)80, raw.length)]];
                    [ss cacLocateTryEndpoints:eps idx:i + 1]; return;
                }
                if (city.length == 0) city = [NSString stringWithFormat:@"%.3f,%.3f", lat, lon];

                // 去掉行政后缀，交给 open-meteo 解析更稳
                NSArray<NSString *> *suf = @[@"自治区", @"特别行政区", @"市辖区",
                                             @"市", @"区", @"县", @"省"];
                for (NSString *sfx in suf) {
                    if ([city hasSuffix:sfx] && city.length > sfx.length)
                        city = [city substringToIndex:city.length - sfx.length];
                }

                NSMutableDictionary *kv = [NSMutableDictionary dictionary];
                kv[@"weatherLocMode"] = @0;      // ★ v0.9.56：切回「自动定位」
                kv[@"weatherCity"]    = city;
                if (hasCoord) {
                    // ★ 有坐标就直接用，天气端会跳过地理编码（也绕开「城市名解析不出来」）
                    kv[@"weatherLat"]     = @(lat);
                    kv[@"weatherLon"]     = @(lon);
                    kv[@"weatherGpsCity"] = city;
                } else {
                    kv[@"weatherLat"]     = @0;
                    kv[@"weatherLon"]     = @0;
                    kv[@"weatherGpsCity"] = @"";
                }
                [ss cacWriteDict:kv];
                [ss cacReloadKey:@"weatherCity"];
                [ss cacLocateLog:@"[loc] 成功 %@ → city=%@ lat=%.4f lon=%.4f（%d 个接口里第 %lu 个）",
                                urlStr, city, lat, lon, (unsigned long)eps.count, (unsigned long)(i + 1)];
                [ss cacToast:[NSString stringWithFormat:@"已定位到 %@", city]];
            } @catch (NSException *ex) {
                [ss cacLocateLog:@"[loc] 解析异常 %@：%@", urlStr, ex];
                [ss cacLocateTryEndpoints:eps idx:i + 1];
            }
        });
    }];
    [task resume];
}

#pragma mark 天气：选择省市

- (void)weatherCityList:(PSSpecifier *)specifier {
    (void)specifier;
    NSArray<NSString *> *cities = @[
        // 直辖市 / 特别行政区 / 港澳台
        @"北京", @"上海", @"天津", @"重庆", @"香港", @"澳门", @"台北", @"台湾",
        // 河北
        @"石家庄", @"保定", @"唐山", @"廊坊", @"邯郸", @"秦皇岛", @"张家口", @"承德", @"沧州", @"邢台", @"衡水",
        // 山西
        @"太原", @"大同", @"临汾", @"运城", @"晋中", @"长治", @"晋城", @"忻州", @"朔州", @"阳泉", @"吕梁",
        // 内蒙古
        @"呼和浩特", @"包头", @"鄂尔多斯", @"赤峰", @"呼伦贝尔", @"通辽", @"乌兰察布", @"巴彦淖尔", @"乌海", @"满洲里",
        // 辽宁
        @"沈阳", @"大连", @"鞍山", @"锦州", @"抚顺", @"营口", @"盘锦", @"丹东", @"朝阳", @"本溪", @"辽阳", @"葫芦岛",
        // 吉林
        @"长春", @"吉林", @"延吉", @"四平", @"松原", @"通化", @"白城", @"辽源", @"白山",
        // 黑龙江
        @"哈尔滨", @"大庆", @"齐齐哈尔", @"牡丹江", @"佳木斯", @"绥化", @"鸡西", @"双鸭山", @"鹤岗", @"伊春", @"黑河", @"七台河",
        // 江苏
        @"南京", @"苏州", @"无锡", @"常州", @"徐州", @"南通", @"扬州", @"盐城", @"泰州", @"镇江", @"淮安", @"连云港", @"宿迁",
        // 浙江
        @"杭州", @"宁波", @"温州", @"嘉兴", @"湖州", @"绍兴", @"金华", @"衢州", @"台州", @"丽水", @"义乌",
        // 安徽
        @"合肥", @"芜湖", @"蚌埠", @"马鞍山", @"安庆", @"阜阳", @"淮南", @"淮北", @"铜陵", @"黄山", @"滁州", @"宿州", @"六安", @"亳州", @"宣城", @"池州",
        // 福建
        @"福州", @"厦门", @"泉州", @"漳州", @"莆田", @"宁德", @"龙岩", @"三明", @"南平",
        // 江西
        @"南昌", @"赣州", @"九江", @"上饶", @"宜春", @"吉安", @"抚州", @"景德镇", @"萍乡", @"新余", @"鹰潭",
        // 山东
        @"济南", @"青岛", @"烟台", @"潍坊", @"临沂", @"淄博", @"济宁", @"泰安", @"威海", @"东营", @"聊城", @"德州", @"菏泽", @"滨州", @"枣庄", @"日照", @"莱芜",
        // 河南
        @"郑州", @"洛阳", @"开封", @"南阳", @"许昌", @"新乡", @"焦作", @"平顶山", @"信阳", @"安阳", @"商丘", @"周口", @"驻马店", @"濮阳", @"鹤壁", @"漯河", @"三门峡", @"济源",
        // 湖北
        @"武汉", @"宜昌", @"襄阳", @"荆州", @"黄冈", @"孝感", @"黄石", @"十堰", @"咸宁", @"荆门", @"鄂州", @"随州", @"恩施",
        // 湖南
        @"长沙", @"株洲", @"湘潭", @"衡阳", @"岳阳", @"常德", @"益阳", @"娄底", @"邵阳", @"郴州", @"永州", @"怀化", @"张家界", @"湘西",
        // 广东
        @"广州", @"深圳", @"东莞", @"佛山", @"珠海", @"中山", @"惠州", @"江门", @"肇庆", @"汕头", @"湛江", @"茂名", @"揭阳", @"梅州", @"韶关", @"清远", @"阳江", @"河源", @"潮州", @"汕尾", @"云浮",
        // 广西
        @"南宁", @"柳州", @"桂林", @"北海", @"梧州", @"玉林", @"钦州", @"百色", @"贵港", @"防城港", @"崇左", @"贺州", @"河池", @"来宾",
        // 海南
        @"海口", @"三亚", @"三沙", @"儋州", @"琼海", @"文昌", @"万宁", @"东方",
        // 四川
        @"成都", @"绵阳", @"德阳", @"南充", @"宜宾", @"泸州", @"达州", @"乐山", @"内江", @"自贡", @"攀枝花", @"广元", @"遂宁", @"广安", @"眉山", @"资阳", @"凉山", @"雅安", @"甘孜", @"阿坝",
        // 贵州
        @"贵阳", @"遵义", @"六盘水", @"安顺", @"毕节", @"铜仁", @"黔东南", @"黔南", @"黔西南",
        // 云南
        @"昆明", @"大理", @"曲靖", @"玉溪", @"丽江", @"红河", @"楚雄", @"保山", @"文山", @"普洱", @"西双版纳", @"昭通", @"临沧", @"德宏", @"怒江", @"迪庆",
        // 西藏
        @"拉萨", @"日喀则", @"昌都", @"林芝", @"山南", @"那曲", @"阿里",
        // 陕西
        @"西安", @"咸阳", @"宝鸡", @"渭南", @"汉中", @"安康", @"榆林", @"延安", @"商洛", @"铜川",
        // 甘肃
        @"兰州", @"天水", @"白银", @"庆阳", @"平凉", @"酒泉", @"张掖", @"武威", @"定西", @"金昌", @"嘉峪关", @"陇南", @"临夏", @"甘南",
        // 青海
        @"西宁", @"海东", @"格尔木", @"德令哈", @"玉树", @"果洛", @"海西", @"海北", @"黄南",
        // 宁夏
        @"银川", @"石嘴山", @"吴忠", @"固原", @"中卫",
        // 新疆
        @"乌鲁木齐", @"克拉玛依", @"吐鲁番", @"哈密", @"昌吉", @"博尔塔拉", @"巴音郭楞", @"阿克苏", @"克孜勒苏", @"喀什", @"和田", @"伊犁", @"塔城", @"阿勒泰",
        // 常见区县 / 街道级（街道级定位更准）
        @"浦东新区", @"海淀", @"朝阳", @"龙岗", @"宝安", @"番禺", @"萧山", @"余杭", @"鄞州", @"鼓楼", @"玄武",
        // 海外常用
        @"纽约", @"伦敦", @"东京", @"新加坡", @"洛杉矶", @"悉尼", @"多伦多", @"温哥华", @"巴黎", @"旧金山"
    ];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"选择省市"
                                                              message:@"点选后将写入「城市」并刷新天气"
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *c in cities) {
        [a addAction:[UIAlertAction actionWithTitle:c style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *act) {
                // ★ v0.9.56：选城市 = 切「手动城市」模式 + 清掉旧坐标（见 cacSetManualCity:）
                [weakSelf cacSetManualCity:c];
                [weakSelf cacToast:[NSString stringWithFormat:@"已选择 %@", c]];
            }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)weatherCityManualInput:(PSSpecifier *)specifier {
    (void)specifier;
    NSString *cur = (__bridge_transfer NSString *)CFPreferencesCopyAppValue(
        (__bridge CFStringRef)@"weatherCity", (__bridge CFStringRef)CACPrefsDomain);
    if (![cur isKindOfClass:[NSString class]] || cur.length == 0) cur = @"北京";

    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"手动输入城市"
                                                              message:@"输入任意城市名（如 杭州、纽约、浦东新区），写入后将刷新天气"
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = cur;
        tf.placeholder = @"城市名";
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        // ★ v0.9.48：地名不该被自动纠错 / 首字母大写吃掉
        tf.autocorrectionType     = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.keyboardType           = UIKeyboardTypeDefault;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [a addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *act) {
            (void)act;
            UITextField *tf = a.textFields.firstObject;
            NSString *c = [tf.text stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (c.length == 0) { [weakSelf cacToast:@"城市名不能为空"]; return; }
            // ★ v0.9.56：手动输入也是「手动城市」模式（清旧坐标，避免被 GPS 坐标顶掉）
            [weakSelf cacSetManualCity:c];
            [weakSelf cacToast:[NSString stringWithFormat:@"已设置城市：%@", c]];
        }]];
    // ★ v0.9.48：部分宿主里 alert 的输入框不会自动成为第一响应者 —— 弹出来了却敲不进字。
    //   弹完显式点一次（用 weak 拿 alert，避免 block 反向持有它）。
    __weak UIAlertController *weakA = a;
    [self presentViewController:a animated:YES completion:^{
        [weakA.textFields.firstObject becomeFirstResponder];
    }];
}

#pragma mark 已装 App 的 URL Scheme（v0.9.48）

/// 推入「已装 App 的 URL Scheme」列表页：点整行 / 右侧「打开」= 拉起该 App，
/// 右侧「复制」= 把它的 URL Scheme 复制到剪贴板（可直接粘回上面的「第三方天气 URL Scheme」）。
///
/// 为什么是「按钮 + 代码 push」，而不是 plist 里的 detail 子页：
///   该页的行是运行时枚举出来的，没有对应 plist；而按钮 action 在两条路径
///   （items / PreferenceSpecifiers 镜像）里都是同一个 selector，不受框架读哪份定义影响。
- (void)weatherAppSchemeList:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        Class cls = NSClassFromString(@"CACAppSchemeListController");
        if (!cls) { [self cacToast:@"列表页类没找到（装包不完整？）"]; return; }
        UIViewController *vc = (UIViewController *)[[cls alloc] init];
        if (!vc) { [self cacToast:@"列表页创建失败"]; return; }
        vc.title = @"已装 App 的 URL Scheme";

        UINavigationController *nav = self.navigationController;
        if (nav) [nav pushViewController:vc animated:YES];
        else     [self presentViewController:vc animated:YES completion:nil];
    } @catch (NSException *e) {
        [self cacToast:@"列表页打开失败"];
    }
}

#pragma mark 天气：申请彩云 Token

/// ★ v0.9.56：一键打开彩云开放平台（申请 / 查看 Token）。
///   旧域名 console.caiyunapp.com 已失效、dashboard.caiyunapp.com 会 302 到 platform，
///   所以这里直接用最终地址。
- (void)weatherOpenCaiyunConsole:(PSSpecifier *)specifier {
    (void)specifier;
    NSURL *u = [NSURL URLWithString:kCACCaiyunConsoleURL];   // 宏本身已是 @「…」字面量
    if (!u) { [self cacToast:@"地址无效"]; return; }
    [[UIApplication sharedApplication] openURL:u options:@{}
      completionHandler:^(BOOL ok) {
        if (!ok) [self cacToast:@"打开失败，请手动访问 platform.caiyunapp.com"];
    }];
    [self cacToast:@"已打开彩云开放平台（注册后免费领 Token）"];
}

#pragma mark 天气：格式代码说明

- (void)weatherFormatHelp:(PSSpecifier *)specifier {
    (void)specifier;
    NSString *txt =
    @"天气格式代码（开启「启用背景格式」后生效）\n\n"
    "语法与时间格式一致：{格式=内容,大小=…,加粗=…,文字颜色=…,背景颜色=…,背景透明=…,圆角弧度=…}\n"
    "一行写一个 {..} 就行（{} 外面的回车 = 换行；也可显式写 {换行=1}）。\n"
    "★ 「天气显示方式」选【一行显示】时，所有换行（含回车、{换行=1}）一律并入一行；"
    "选【多行显示】才按换行分行。段与段之间会自动补一个空格。\n\n"
    "★ 裸词关键字（与原版一致，不带花括号）：\n"
    "  icon=图标   city=当前城市   dqtq=当前天气   dqwd=当前温度\n"
    "  zgwd=最高温度   zdwd=最低温度   jygl=降雨概率（纯数字）\n"
    "  mrtq=明日天气   mrzg=明日最高   mrzd=明日最低   mrjy=明日降雨概率\n"
    "  中文别名同样可用：城市 区县 图标 天气 温度 湿度 风速\n\n"
    "★ 带符号 / 组合形式（省得手拼单位）：\n"
    "  最高 = 31°      最低 = 26°      最高最低 = 26°/31°（低在前）\n"
    "  降雨 = 65%      空气值 = 良 52\n\n"
    "★ 彩云专属（数据源选彩云 + 填了自己的 Token 后才有值）：\n"
    "  cykp=一句话预报   txwd=体感温度   aqi=空气质量   pm25=PM2.5   空气/质量=优/良\n"
    "  ⚠️ `体感` 与 `txwd` 是**同一个值**的两个 token，不要写成「体感txwd°」（会展开成「3030°」）；\n"
    "     同理 城市/天气/湿度/风速 这些词**本身就是 token**，当不了文字标签用。\n\n"
    "★ 彩云小组件要素（v0.9.57 新增，对齐彩云 iOS 小组件能展示的字段）：\n"
    "  能见度 = 能见度25km       气压 = 1008hPa        云量 = 云60%\n"
    "  风向 = 西南风             风级 = 微风           降水描述 = 未来两小时不会下雨\n"
    "  日出 = 日出 06:30         日落 = 日落 18:20     紫外线 = 紫外线弱\n"
    "  穿衣 / 舒适度 / 洗车 / 感冒 = 对应生活指数文字\n"
    "  ⚠️ 拿不到数据的 token 会展开成**空串**（不会画出 0 / -1 这种假数据），\n"
    "     所以不开彩云时这些字段会自然消失，不用为两个数据源各写一套模板。\n\n"
    "★ 文字颜色：段里**不写**「文字颜色=」就跟随设置里的「文字颜色」（默认白色）；\n"
    "   想分段配色再自己写 文字颜色=#ffcc00 这类。模板已不再写死颜色，改设置里的颜色会立刻全生效。\n"
    "★ 悬浮窗底色深浅：用上面新增的「背景不透明度」滑块（0~100，100 = 保持模板设定）。\n\n"
    "★ 懒得自己写？点上面两个「套用模板」按钮，会自动写好格式串 + 打开「启用背景格式」+ 切好显示方式：\n"
    "  · 一行版：城市 + 彩色图标 + 大号温度 + 「天气 高低温」压成一行，最像彩云 iOS 小组件。\n"
    "  · 多行版：城市 / 图标+大字温度 / 天气+高低温 / 体感·湿度·风速 / 空气值·紫外线，共五行卡片。\n\n"
    "★ 悬浮窗手势：\n"
    "  双击 = 打开彩云天气网页（默认 https://caiyunapp.com/h5/ ，可在设置里改）\n"
    "  三击 = 关闭悬浮窗（到设置里把开关关一下再开即恢复）\n"
    "  四击 = 顶部弹出语音播报气泡（仿彩云天气那条白底播报，可在「滚动播报与缩放」里关掉）\n"
    "  长按 = 打开你在「长按打开天气 App」里选定的应用\n"
    "  拖动 = 调整位置\n\n"
    "★ 滚动播报 / 整体缩放（设置 → 天气 → 滚动播报与缩放）：\n"
    "  · 单行模式 = 可设「单行滚动方向」：竖向上滚（逐条）/ 横向从左往右 / 横向从右往左（经典跑马灯）；今日 / 明日 / 高低温 / 空气 / 湿度 循环滚动，速度可调（4~200 像素/秒）。\n"
    "  · 多行模式 = 开启「显示明日天气」时左右翻页：第 1 页今日、第 2 页明日，按速度自动左滑翻页，也能手动左右滑动翻页（当前数据仅今天+明天两页）；关闭「显示明日天气」则多行只显示今日静态卡片。\n"
    "  · 整体缩放：整张卡片放大缩小（40%~200%，100% = 原始大小）。\n"
    "  · 四击播报天气：悬浮窗上连点四下，卡片顶部弹出播报气泡**并用语音朗读**当前天气（与三击/双击互不冲突）。\n"
    "  · 五击停靠小图标：开启「五击停靠小图标」后，悬浮窗上连点五下，卡片吸附收起成屏幕边上的小图标（显示天气 emoji + 温度），点这个小图标即可弹回展开（类似 FV 悬浮视频小图标靠边）；「停靠位置」选小图标贴在 上边 / 左边 / 右边。\n"
    "  · 贴边半隐藏 + 可拖动：小图标默认**贴边半隐藏**（「贴边隐藏比例」可调，0=整颗露出、50=半隐藏、75=只露一小条）；停靠后**直接拖动小图标**即可换位置，松手自动吸附到最近的边（上 / 左 / 右），沿边位置会被记住。";
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"天气格式说明"
                                                               message:txt
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"我知道了" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark 天气：一键套用「彩云小组件」模板

/// ★ v0.9.55：一键套用彩云天气小组件版式。
///   一次写三个偏好 —— 格式串 / 打开「启用背景格式」/ 设好显示方式（一行 or 多行），
///   用户不用再手拼格式串、也不用记得先去开开关。
- (void)weatherApplyCaiyunOne:(PSSpecifier *)specifier   { (void)specifier; [self cacApplyWeatherTemplate:0]; }
- (void)weatherApplyCaiyunMulti:(PSSpecifier *)specifier { (void)specifier; [self cacApplyWeatherTemplate:1]; }
/// ★ v0.9.71：分钟级降水模板（降水提醒 + 120 分钟柱状图 + 强度/峰值/概率）
- (void)weatherApplyCaiyunMinutely:(PSSpecifier *)specifier { (void)specifier; [self cacApplyWeatherTemplate:2]; }

/// mode 0 = 一行版（三个 {..} **同行**书写 → 恒为一行，与「天气显示方式」无关）
/// mode 1 = 多行版（四个 {..} 之间是**真换行** → 四行卡片）
/// mode 2 = 分钟级降水（三行：提醒 / 柱状图 / 数值）
- (void)cacApplyWeatherTemplate:(NSInteger)mode {
    @try {
        // ★ v0.9.56：模板本体已抽到 src/CACWeatherTemplates.h —— dylib 与设置面板
        //   共用同一份定义，杜绝「两边各写一份、改一处漏一处」造成的版式分叉。
        NSString *dsl = (mode == 2) ? kCACWeatherTplCaiyunMinutely
                      : (mode == 1) ? kCACWeatherTplCaiyunMulti
                                    : kCACWeatherTplCaiyunOne;
        // ① 格式串（与 dylib 共用 src/CACWeatherTemplates.h 里的同一份定义，不会再分叉）
        CFPreferencesSetAppValue((__bridge CFStringRef)@"weatherFormatDSL",
                                 (__bridge CFStringRef)dsl,
                                 (__bridge CFStringRef)CACPrefsDomain);
        // ② 打开「启用背景格式」—— 不开的话格式串根本不生效，用户会以为按钮没反应
        CFPreferencesSetAppValue((__bridge CFStringRef)@"weatherUseFormat",
                                 (__bridge CFPropertyListRef)@YES,
                                 (__bridge CFStringRef)CACPrefsDomain);
        // ③ 显示方式：一行版顺手切「一行显示」，多行 / 分钟级切「多行显示」
        CFPreferencesSetAppValue((__bridge CFStringRef)@"weatherLineMode",
                                 (__bridge CFPropertyListRef)@(mode == 0 ? 0 : 1),
                                 (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
        NSString *msg = nil;
        if (mode == 2) {
            // 分钟级降水必须走彩云 /minutely —— 没填 Token 时模板能用，但只有文字没有走势图。
            // 这里**不拦着**（用户可能马上就去填），只把话说清楚。
            id tv = (__bridge_transfer id)CFPreferencesCopyAppValue(
                        (__bridge CFStringRef)@"weatherCaiyunToken",
                        (__bridge CFStringRef)CACPrefsDomain);
            BOOL hasTok = ([tv isKindOfClass:[NSString class]] && [(NSString *)tv length] > 0);
            msg = hasTok ? @"已套用「彩云 · 分钟级降水」模板"
                         : @"已套用「分钟级降水」模板 · 未填彩云 Token 时只有文字、无走势图";
        } else {
            msg = (mode == 1) ? @"已套用「彩云小组件 · 多行」模板"
                              : @"已套用「彩云小组件 · 一行」模板";
        }
        [self cacToast:msg];
        // 页面上的「天气格式代码」编辑器 / 显示方式分段读的是本地缓存，刷一下才看得到新值
        [self performSelector:@selector(reloadSpecifiers) withObject:nil afterDelay:1.3];
    } @catch (NSException *e) {}
}

/// ★ v0.9.71：一键套用 3 色渐变文字（橙 → 白 → 青）。
/// 只是往「文字颜色」里写一串逗号分隔的色值，用户之后仍可自己改每一档。
- (void)weatherApplyGradientText:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        [self cacWriteDict:@{ @"weatherTextColor" : @"#FF9A3C,#FFFFFF,#4FD1FF" }];
        [self cacToast:@"已套用渐变文字：橙 → 白 → 青（可自行改成任意多色）"];
        [self performSelector:@selector(reloadSpecifiers) withObject:nil afterDelay:1.3];
    } @catch (NSException *e) {}
}

@end

#pragma mark - 状态栏和图标（根页）

#pragma mark - 首页顶部品牌卡（v0.9.119）

/// ★ v0.9.119：卡片原来按 `tv.bounds` 算宽度，但 section header 会被系统
/// 再做一次水平缩进，结果卡片被顶到屏幕右侧、右圆角直接出屏（真机截图可见）。
/// 改成子类化：所有子视图在 `layoutSubviews` 里按 **自己的 bounds** 排，
/// 系统给多宽就用多宽，永远对称居中。
@interface CACBannerView : UIView
@end

@implementation CACBannerView {
    UIView          *_card;
    CAGradientLayer *_grad;
    UIView          *_iconBox;
    UIImageView     *_icon;
    UILabel         *_title;
    UILabel         *_sub;
    UILabel         *_sub2;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor clearColor];

    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.layer.cornerRadius  = 18.0;
    _card.layer.masksToBounds = YES;
    _card.backgroundColor     = [UIColor systemBlueColor];
    [self addSubview:_card];

    _grad = [CAGradientLayer layer];
    _grad.colors = @[ (id)[UIColor colorWithRed:0.36 green:0.50 blue:0.98 alpha:1.0].CGColor,
                      (id)[UIColor colorWithRed:0.22 green:0.33 blue:0.87 alpha:1.0].CGColor ];
    _grad.startPoint = CGPointMake(0.0, 0.0);
    _grad.endPoint   = CGPointMake(1.0, 1.0);
    [_card.layer insertSublayer:_grad atIndex:0];

    _iconBox = [[UIView alloc] initWithFrame:CGRectZero];
    _iconBox.backgroundColor    = [[UIColor whiteColor] colorWithAlphaComponent:0.22];
    _iconBox.layer.cornerRadius = 11.0;
    [_card addSubview:_iconBox];

    _icon = [[UIImageView alloc] initWithFrame:CGRectZero];
    _icon.contentMode = UIViewContentModeScaleAspectFit;
    _icon.tintColor   = [UIColor whiteColor];
    if (@available(iOS 13.0, *)) {
        _icon.image = [UIImage systemImageNamed:@"phone.fill"
                              withConfiguration:[UIImageSymbolConfiguration
                                                  configurationWithPointSize:16.0
                                                                      weight:UIImageSymbolWeightBold]];
    }
    [_iconBox addSubview:_icon];

    _title = [[UILabel alloc] initWithFrame:CGRectZero];
    _title.text      = @"顶栏时间";
    _title.font      = [UIFont systemFontOfSize:24.0 weight:UIFontWeightBold];
    _title.textColor = [UIColor whiteColor];
    [_card addSubview:_title];

    _sub = [[UILabel alloc] initWithFrame:CGRectZero];
    _sub.text      = @"TimeAssit  By：DevAssist";
    _sub.font      = [UIFont systemFontOfSize:12.5];
    _sub.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.88];
    [_card addSubview:_sub];

    _sub2 = [[UILabel alloc] initWithFrame:CGRectZero];
    _sub2.text      = @"状态栏时间 · 电池 · 图标 · 天气 · 拨号键盘";
    _sub2.font      = [UIFont systemFontOfSize:12.0];
    _sub2.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.70];
    _sub2.adjustsFontSizeToFitWidth = YES;
    _sub2.minimumScaleFactor = 0.78;
    [_card addSubview:_sub2];

    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds);
    if (w <= 1.0) return;

    CGFloat inset = 20.0;
    CGFloat cw = w - inset * 2.0;
    if (cw < 100.0) cw = w;

    _card.frame = CGRectMake(inset, 6.0, cw, 104.0);
    _grad.frame = _card.bounds;

    CGFloat ch = CGRectGetHeight(_card.bounds);
    _iconBox.frame = CGRectMake(16.0, (ch - 38.0) / 2.0 - 4.0, 38.0, 38.0);
    _icon.frame    = CGRectMake(8.0, 8.0, 22.0, 22.0);

    CGFloat tx = 68.0;
    CGFloat tw = MAX(60.0, cw - tx - 14.0);
    _title.frame = CGRectMake(tx, 16.0, tw, 30.0);
    _sub.frame   = CGRectMake(tx, 46.0, tw, 16.0);
    _sub2.frame  = CGRectMake(tx, 64.0, tw, 16.0);
}

@end

#pragma mark - 0.9.373 上岛来电目录（配置页）

static BOOL CACICIsGroupSp(PSSpecifier *sp) {
    @try {
        id cell = [sp propertyForKey:@"cell"];
        id type = [sp propertyForKey:@"Type"];
        if ([cell isKindOfClass:[NSString class]] && [cell isEqualToString:@"PSGroupCell"]) return YES;
        if ([type isKindOfClass:[NSString class]] && [type isEqualToString:@"PSGroupSpecifier"]) return YES;
    } @catch (NSException *e) {}
    return NO;
}

@interface CACIslandCall : CACBaseListController {
    NSArray *_icAllSpecs;
    BOOL _icBgOnLast;
}
- (void)cacIslandPrefsMaybeChanged;
@end

static void CACIslandCallPrefsCB(CFNotificationCenterRef center, void *observer,
                                 CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)name; (void)object; (void)info;
    CACIslandCall *self = (__bridge CACIslandCall *)observer;
    if (!self) return;
    [self cacIslandPrefsMaybeChanged];
}

@implementation CACIslandCall

- (NSString *)cacPlistName { return @"CACIslandCall"; }

- (void)viewDidLoad {
    @try { [super viewDidLoad]; } @catch (NSException *e) {}
    self.title = CACL(@"上岛来电", @"Island Call");
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)(self),
                                    CACIslandCallPrefsCB,
                                    (__bridge CFStringRef)CACPrefsNotify,
                                    NULL,
                                    CFNotificationSuspensionBehaviorCoalesce);
    _icBgOnLast = CACUIPrefBool(@"islandBgEnable", NO);
    [self cacIslandLocalizeAndApply];
}

- (void)dealloc {
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                       (__bridge const void *)(self),
                                       (__bridge CFStringRef)CACPrefsNotify,
                                       NULL);
}

- (void)viewWillAppear:(BOOL)animated {
    @try { [super viewWillAppear:animated]; } @catch (NSException *e) {}
    self.title = CACL(@"上岛来电", @"Island Call");
    [self cacIslandLocalizeAndApply];
}

- (void)reloadSpecifiers {
    _icAllSpecs = nil;
    @try { [super reloadSpecifiers]; } @catch (NSException *e) {}
    [self cacIslandLocalizeAndApply];
}

- (void)cacIslandPrefsMaybeChanged {
    BOOL on = CACUIPrefBool(@"islandBgEnable", NO);
    if (on == _icBgOnLast) return;
    _icBgOnLast = on;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [self reloadSpecifiers]; } @catch (NSException *e) {}
    });
}

- (void)cacIslandLocalizeSpecifier:(PSSpecifier *)sp {
    NSString *key = [sp propertyForKey:@"key"];
    NSString *act = [sp propertyForKey:@"action"];
    NSString *lab = [sp propertyForKey:@"label"];

    if (CACICIsGroupSp(sp)) {
        if (![lab isKindOfClass:[NSString class]]) return;
        if (!CACUIEnglish()) return;
        if ([lab isEqualToString:@"上岛来电"]) {
            [sp setProperty:@"Island Call" forKey:@"label"];
            [sp setProperty:@"When “Island Call Card” is on, incoming calls show an island-style card (Decline / Speaker / Mute / Answer). Use the options below to pick a photo or video background, adjust opacity and set the card position."
                     forKey:@"footerText"];
        } else if ([lab isEqualToString:@"来电卡位置"]) {
            [sp setProperty:@"Card Position" forKey:@"label"];
            [sp setProperty:@"Turn on the switch, then long-press the call card (or Preview) for about 0.3 s and drag it anywhere. The new position is remembered and restored on the next call or preview."
                     forKey:@"footerText"];
        } else if ([lab isEqualToString:@"来电流光"]) {
            [sp setProperty:@"Edge Light" forKey:@"label"];
            [sp setProperty:@"Animated glow around the incoming call card: Comet, Breath, Spread, Double Trail and Rainbow, with custom color and parameters, per-contact effects and live preview."
                     forKey:@"footerText"];
        }
        return;
    }
    if (!CACUIEnglish()) return;
    if ([key isEqualToString:@"islandCallUI"]) {
        [sp setProperty:@"Island Call Card" forKey:@"label"];
        [sp setProperty:@"Show an island-style incoming call card with Decline / Speaker / Mute / Answer"
                 forKey:@"subtitle"];
    } else if ([key isEqualToString:@"islandBgEnable"]) {
        [sp setProperty:@"Enable Island Background" forKey:@"label"];
        [sp setProperty:@"Use a photo or video behind the incoming call card; the options below appear when on"
                 forKey:@"subtitle"];
    } else if ([key isEqualToString:@"islandBgAlpha"]) {
        [sp setProperty:@"Background Opacity" forKey:@"label"];
        [sp setProperty:@"Lower = more transparent and text stays clear; higher = stronger background (0.4–0.7 recommended)"
                 forKey:@"subtitle"];
    } else if ([act isEqualToString:@"islandBGPreview"]) {
        [sp setProperty:@"Preview" forKey:@"label"];
        [sp setProperty:@"Preview the call card with current background, opacity and edge light" forKey:@"subtitle"];
    } else if ([act isEqualToString:@"islandBGClear"]) {
        [sp setProperty:@"Clear Background" forKey:@"label"];
        [sp setProperty:@"Delete background files and turn off Island Background" forKey:@"subtitle"];
    } else if ([act isEqualToString:@"islandBGOpenDir"]) {
        [sp setProperty:@"Open Materials Folder" forKey:@"label"];
        [sp setProperty:@"Open /var/jb/usr/share/callassist/IslandBG in Filza" forKey:@"subtitle"];
    } else if ([key isEqualToString:@"islandDragEnable"]) {
        [sp setProperty:@"Drag Card Position" forKey:@"label"];
        [sp setProperty:@"Long-press the call card (~0.3 s) and drag it anywhere; the new position is remembered"
                 forKey:@"subtitle"];
    } else if ([act isEqualToString:@"islandPosReset"]) {
        [sp setProperty:@"Reset to Default Position" forKey:@"label"];
    } else if ([act isEqualToString:@"islandBGChoose"]) {
        [sp setProperty:@"Choose Background / Video" forKey:@"label"];
    } else if ([act isEqualToString:@"islandBGPreview"] == NO && [sp propertyForKey:@"label"] != nil &&
               [[sp propertyForKey:@"label"] isEqualToString:@"来电流光（来电边缘灯效）"]) {
        [sp setProperty:@"Edge Light (Incoming Call Glow)" forKey:@"label"];
    }
}

- (void)cacIslandLocalizeAndApply {
    if (![_icAllSpecs isKindOfClass:[NSArray class]] || _icAllSpecs.count == 0) {
        NSArray *all = nil;
        @try { all = [super specifiers]; } @catch (NSException *e) { all = nil; }
        if (![all isKindOfClass:[NSArray class]] || all.count == 0) return;
        _icAllSpecs = all;
    }
    BOOL bgOn = CACUIPrefBool(@"islandBgEnable", NO);
    _icBgOnLast = bgOn;
    NSString *cur = CACIBGCurrent();
    NSString *chooseSub = cur.length
        ? [NSString stringWithFormat:CACL(@"当前素材：%@（点此可更换）", @"Current file: %@ (tap to change)"),
           cur.lastPathComponent]
        : CACL(@"从相册选一张图片或一段视频作为上岛来电卡背景",
               @"Pick a photo or video from Photos as the card background");

    NSMutableArray *vis = [NSMutableArray arrayWithCapacity:_icAllSpecs.count];
    for (PSSpecifier *sp in _icAllSpecs) {
        if (![sp isKindOfClass:[PSSpecifier class]]) { [vis addObject:sp]; continue; }
        NSString *act = nil, *key = nil;
        @try { act = [sp propertyForKey:@"action"]; } @catch (NSException *e) {}
        @try { key = [sp propertyForKey:@"key"]; } @catch (NSException *e) {}
        [self cacIslandLocalizeSpecifier:sp];

        BOOL isBgRow = ([act isKindOfClass:[NSString class]] && [act hasPrefix:@"islandBG"]) ||
                       ([key isEqualToString:@"islandBgAlpha"]);
        if (isBgRow && !bgOn) continue;

        if ([act isKindOfClass:[NSString class]] && [act isEqualToString:@"islandBGChoose"]) {
            [sp setProperty:chooseSub forKey:@"subtitle"];
        } else if ([act isKindOfClass:[NSString class]] && [act isEqualToString:@"islandPosReset"]) {
            CGPoint c = CGPointZero;
            BOOL has = CACUISavedIslandCenter(&c);
            NSString *sub = has
                ? [NSString stringWithFormat:CACL(@"当前保存位置：%.0f, %.0f（点此恢复默认）",
                                                 @"Saved position: %.0f, %.0f (tap to reset)"), c.x, c.y]
                : CACL(@"当前为默认位置（屏幕顶部居中）", @"Currently at the default position (top center)");
            [sp setProperty:sub forKey:@"subtitle"];
        }
        [vis addObject:sp];
    }
    @try { [self setValue:vis forKey:@"specifiers"]; } @catch (NSException *e) { return; }
    @try { [[self tableView] reloadData]; } @catch (NSException *e) {}
}

- (void)islandPosReset { [self islandPosReset:nil]; }
- (void)islandPosReset:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        CFStringRef domain = (__bridge CFStringRef)CACPrefsDomain;
        CFPreferencesSetAppValue(CFSTR("islandPosX"), NULL, domain);
        CFPreferencesSetAppValue(CFSTR("islandPosY"), NULL, domain);
        CFPreferencesAppSynchronize(domain);
        CACDumpPrefsMirror();
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.dev.callassiststatusbar.island.resetpos"),
                                             NULL, NULL, true);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
        [self reloadSpecifiers];
        [self cacToast:CACL(@"位置已恢复默认", @"Position reset to default")];
    } @catch (NSException *e) {}
}

@end

#pragma mark - 0.9.373 来电流光：实时预览页

@interface CACIslandEdgePreviewController : UIViewController <UIColorPickerViewControllerDelegate>
@property (nonatomic, assign) NSInteger contactIndex;   // -1 = 全局默认效果
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) CACEdgeLightView *edgeView;
@property (nonatomic, strong) UILabel *titleLab;
@property (nonatomic, strong) UILabel *subLab;
@property (nonatomic, strong) UIButton *closeBtn;
@property (nonatomic, strong) UISegmentedControl *modeSeg;
@property (nonatomic, strong) UIButton *colorBtn;
@property (nonatomic, strong) UIView *colorDot;
@property (nonatomic, strong) NSArray<UIView *> *sliderRows;
@property (nonatomic, strong) UILabel *widthVal;
@property (nonatomic, strong) UILabel *intenVal;
@property (nonatomic, strong) UILabel *hintLab;
@end

@implementation CACIslandEdgePreviewController {
    NSInteger _mode;
    NSString *_colorHex;
    CGFloat _speed, _width, _intensity;
    NSString *_contactWho;
}

- (UIImage *)cacEdgeSymbol:(NSString *)name {
    if (@available(iOS 13.0, *)) {
        return [UIImage systemImageNamed:name
                       withConfiguration:[UIImageSymbolConfiguration
                                           configurationWithPointSize:19.0
                                                               weight:UIImageSymbolWeightSemibold]];
    }
    return nil;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.055 green:0.065 blue:0.090 alpha:1.0];

    // 读当前参数（联系人专属模式：mode/color 取该联系人，speed/width/intensity 仍为全局）
    _mode = CACUIPrefInt(@"islandEdgeMode", 1);
    _colorHex = [CACUIEdgeColorHex() copy];
    _speed = CACUIPrefFloat(@"islandEdgeSpeed", 1.0);
    _width = CACUIPrefFloat(@"islandEdgeWidth", 3.0);
    _intensity = CACUIPrefFloat(@"islandEdgeIntensity", 0.85);
    if (self.contactIndex >= 0) {
        NSArray *arr = CACUIEdgeContacts();
        if (self.contactIndex < (NSInteger)arr.count && [arr[(NSUInteger)self.contactIndex] isKindOfClass:[NSDictionary class]]) {
            NSDictionary *d = arr[(NSUInteger)self.contactIndex];
            id w = d[@"who"];
            _contactWho = [w isKindOfClass:[NSString class]] ? [w copy] : @"?";
            id m = d[@"mode"];
            if ([m respondsToSelector:@selector(integerValue)]) {
                NSInteger mm = [m integerValue];
                if (mm >= 1 && mm <= 5) _mode = mm;
            }
            id c = d[@"color"];
            if ([c isKindOfClass:[NSString class]] && [(NSString *)c length]) _colorHex = [(NSString *)c copy];
        }
    }
    if (_mode < 1 || _mode > 5) _mode = 1;
    if (_speed < 0.3 || _speed > 3.0) _speed = 1.0;
    if (_width < 1.5 || _width > 8.0) _width = 3.0;
    if (_intensity < 0.2 || _intensity > 1.0) _intensity = 0.85;

    // 顶部标题 / 关闭
    self.titleLab = [UILabel new];
    self.titleLab.text = CACL(@"实时预览", @"Live Preview");
    self.titleLab.textColor = [UIColor whiteColor];
    self.titleLab.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    [self.view addSubview:self.titleLab];

    self.subLab = [UILabel new];
    if (self.contactIndex >= 0) {
        self.subLab.text = [NSString stringWithFormat:CACL(@"联系人专属：%@", @"Contact effect: %@"),
                            _contactWho ?: @"?"];
    } else {
        self.subLab.text = CACL(@"默认效果（全局）", @"Default effect (global)");
    }
    self.subLab.textColor = [UIColor colorWithWhite:1.0 alpha:0.6];
    self.subLab.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    [self.view addSubview:self.subLab];

    self.closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.closeBtn setTitle:CACL(@"关闭", @"Close") forState:UIControlStateNormal];
    [self.closeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.closeBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    self.closeBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    self.closeBtn.layer.cornerRadius = 16.0;
    [self.closeBtn addTarget:self action:@selector(cacEdgeClosePreview) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.closeBtn];

    // 演示卡片
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:0.94];
    card.layer.cornerRadius = 28.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.masksToBounds = YES;
    [self.view addSubview:card];
    self.card = card;

    UILabel *nm = [UILabel new];
    nm.tag = 301;
    nm.text = CACL(@"测试来电（预览）", @"Test Call (Preview)");
    nm.textAlignment = NSTextAlignmentCenter;
    nm.textColor = [UIColor whiteColor];
    nm.font = [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold];
    nm.adjustsFontSizeToFitWidth = YES;
    nm.minimumScaleFactor = 0.6;
    [card addSubview:nm];

    UILabel *num = [UILabel new];
    num.tag = 302;
    num.text = @"138 0013 8000";
    num.textAlignment = NSTextAlignmentCenter;
    num.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];
    num.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    [card addSubview:num];

    NSArray<UIColor *> *colors = @[
        [UIColor colorWithRed:1.0  green:0.23 blue:0.19 alpha:1],
        [UIColor colorWithRed:0.16 green:0.50 blue:0.96 alpha:1],
        [UIColor colorWithRed:0.95 green:0.72 blue:0.16 alpha:1],
        [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:1]
    ];
    NSArray<NSString *> *symbols = @[ @"phone.down.fill", @"speaker.wave.2.fill",
                                      @"speaker.slash.fill", @"phone.fill" ];
    NSArray<NSString *> *captions = @[
        CACL(@"拒接", @"Decline"), CACL(@"免提接听", @"Speaker"),
        CACL(@"静音接听", @"Mute"), CACL(@"正常接听", @"Answer")
    ];
    for (NSUInteger i = 0; i < colors.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = (NSInteger)(311 + i);
        b.backgroundColor = colors[i];
        b.layer.cornerRadius = 26.0;
        b.layer.masksToBounds = YES;
        b.userInteractionEnabled = NO;
        [b setImage:[self cacEdgeSymbol:symbols[i]] forState:UIControlStateNormal];
        b.tintColor = [UIColor whiteColor];
        b.imageView.contentMode = UIViewContentModeScaleAspectFit;
        [card addSubview:b];

        UILabel *cap = [UILabel new];
        cap.tag = (NSInteger)(321 + i);
        cap.text = captions[i];
        cap.textAlignment = NSTextAlignmentCenter;
        cap.textColor = [UIColor colorWithWhite:1.0 alpha:0.82];
        cap.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
        [card addSubview:cap];
    }

    // 边缘灯效（盖在卡片上方、同位置）
    CACEdgeLightView *ev = [[CACEdgeLightView alloc] initWithFrame:CGRectZero];
    ev.userInteractionEnabled = NO;
    [self.view addSubview:ev];
    self.edgeView = ev;

    // 动画类型
    NSMutableArray *titles = [NSMutableArray array];
    for (NSInteger m = 1; m <= 5; m++) [titles addObject:CACEdgeModeTitle(m, CACUIEnglish())];
    self.modeSeg = [[UISegmentedControl alloc] initWithItems:titles];
    self.modeSeg.selectedSegmentIndex = _mode - 1;
    self.modeSeg.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    [self.modeSeg addTarget:self action:@selector(cacEdgeModeChanged:)
           forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.modeSeg];

    // 颜色按钮
    self.colorBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.colorBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    self.colorBtn.layer.cornerRadius = 12.0;
    [self.colorBtn addTarget:self action:@selector(cacEdgePickColor)
            forControlEvents:UIControlEventTouchUpInside];
    UILabel *cl = [UILabel new];
    cl.tag = 401;
    cl.text = CACL(@"灯光颜色", @"Glow Color");
    cl.textColor = [UIColor whiteColor];
    cl.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    cl.userInteractionEnabled = NO;
    [self.colorBtn addSubview:cl];
    UIView *dot = [UIView new];
    dot.tag = 402;
    dot.layer.cornerRadius = 13.0;
    dot.layer.borderWidth = 2.0;
    dot.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    dot.userInteractionEnabled = NO;
    [self.colorBtn addSubview:dot];
    self.colorDot = dot;
    [self.view addSubview:self.colorBtn];

    // 三个滑块
    NSMutableArray *rows = [NSMutableArray array];
    [rows addObject:[self cacEdgeRow:CACL(@"动画速度", @"Speed") min:0.3 max:3.0 val:_speed tag:1]];
    [rows addObject:[self cacEdgeRow:CACL(@"灯带粗细", @"Thickness") min:1.5 max:8.0 val:_width tag:2]];
    [rows addObject:[self cacEdgeRow:CACL(@"光晕强度", @"Glow") min:0.2 max:1.0 val:_intensity tag:3]];
    self.sliderRows = rows;
    for (UIView *r in rows) [self.view addSubview:r];

    self.hintLab = [UILabel new];
    self.hintLab.text = (self.contactIndex >= 0)
        ? CACL(@"联系人专属只覆盖动画和颜色；速度 / 粗细 / 光晕为全局设置。调整会即时保存。",
               @"Contact effect overrides animation and color only; speed / thickness / glow are global. Changes save instantly.")
        : CACL(@"调整会即时保存，来电时按这套参数显示。",
               @"Changes save instantly and apply to incoming calls.");
    self.hintLab.textAlignment = NSTextAlignmentCenter;
    self.hintLab.numberOfLines = 0;
    self.hintLab.textColor = [UIColor colorWithWhite:1.0 alpha:0.5];
    self.hintLab.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    [self.view addSubview:self.hintLab];

    [self cacEdgeRefreshControls];
    [self cacEdgeApplyToView];
}

- (UIView *)cacEdgeRow:(NSString *)title min:(CGFloat)mn max:(CGFloat)mx val:(CGFloat)v tag:(NSInteger)tag {
    UIView *row = [UIView new];
    row.backgroundColor = [UIColor clearColor];

    UILabel *t = [UILabel new];
    t.tag = 201;
    t.text = title;
    t.textColor = [UIColor colorWithWhite:1.0 alpha:0.9];
    t.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [row addSubview:t];

    UILabel *val = [UILabel new];
    val.tag = 202;
    val.text = [NSString stringWithFormat:@"%.2f", v];
    val.textAlignment = NSTextAlignmentRight;
    val.textColor = [UIColor colorWithWhite:1.0 alpha:0.7];
    val.font = [UIFont monospacedDigitSystemFontOfSize:14 weight:UIFontWeightRegular];
    [row addSubview:val];

    UISlider *sl = [UISlider new];
    sl.tag = tag;
    sl.minimumValue = mn;
    sl.maximumValue = mx;
    sl.value = v;
    sl.minimumTrackTintColor = [UIColor colorWithRed:0.20 green:0.78 blue:1.0 alpha:1.0];
    [sl addTarget:self action:@selector(cacEdgeSliderChanged:) forControlEvents:UIControlEventValueChanged];
    [row addSubview:sl];
    return row;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat W = CGRectGetWidth(self.view.bounds);
    CGFloat H = CGRectGetHeight(self.view.bounds);
    CGFloat top = 0, bottom = 0;
    if (@available(iOS 11.0, *)) {
        top = self.view.safeAreaInsets.top;
        bottom = self.view.safeAreaInsets.bottom;
    }
    if (top < 20) top = 44;
    if (bottom < 12) bottom = 12;

    self.titleLab.frame = CGRectMake(16, top + 4, W - 100, 28);
    self.subLab.frame = CGRectMake(16, top + 34, W - 100, 18);
    self.closeBtn.frame = CGRectMake(W - 76, top + 8, 60, 34);

    CGFloat cardW = MIN(360.0, W - 28.0);
    CGFloat cardH = 190.0;
    CGFloat cardY = top + 62.0;
    self.card.frame = CGRectMake((W - cardW) / 2.0, cardY, cardW, cardH);
    if (self.edgeView) self.edgeView.frame = self.card.frame;

    UIView *nm = [self.card viewWithTag:301];
    nm.frame = CGRectMake(16, 16, cardW - 32, 30);
    UIView *num = [self.card viewWithTag:302];
    num.frame = CGRectMake(16, 46, cardW - 32, 20);
    CGFloat btn = 52.0;
    CGFloat gap = (cardW - 32 - btn * 4) / 3.0;
    CGFloat by = 96.0;
    for (NSUInteger i = 0; i < 4; i++) {
        UIView *b = [self.card viewWithTag:(NSInteger)(311 + i)];
        b.frame = CGRectMake(16 + (btn + gap) * i, by, btn, btn);
        UIView *cap = [self.card viewWithTag:(NSInteger)(321 + i)];
        cap.frame = CGRectMake(b.frame.origin.x - 8, by + btn + 4, btn + 16, 16);
    }

    CGFloat y = cardY + cardH + 16.0;
    self.modeSeg.frame = CGRectMake(16, y, W - 32, 34);
    y += 34.0 + 12.0;
    self.colorBtn.frame = CGRectMake(16, y, W - 32, 44);
    UIView *cl = [self.colorBtn viewWithTag:401];
    cl.frame = CGRectMake(16, 8, 200, 28);
    self.colorDot.frame = CGRectMake(CGRectGetWidth(self.colorBtn.bounds) - 42, 9, 26, 26);
    y += 44.0 + 10.0;

    for (UIView *row in self.sliderRows) {
        row.frame = CGRectMake(16, y, W - 32, 40);
        UIView *t = [row viewWithTag:201];
        t.frame = CGRectMake(0, 0, 180, 18);
        UIView *val = [row viewWithTag:202];
        val.frame = CGRectMake(CGRectGetWidth(row.bounds) - 80, 0, 80, 18);
        UIView *sl = [row viewWithTag:1];
        if (!sl) sl = [row viewWithTag:2];
        if (!sl) sl = [row viewWithTag:3];
        sl.frame = CGRectMake(0, 16, CGRectGetWidth(row.bounds), 24);
        y += 40.0;
    }
    self.hintLab.frame = CGRectMake(16, MAX(y + 6.0, H - bottom - 44.0), W - 32, 36);
}

- (void)cacEdgeRefreshControls {
    self.colorDot.backgroundColor = CACEdgeColorFromHex(_colorHex, CACEdgeColorFromHex(CACEdgeDefaultColorHex, nil));
    for (UIView *row in self.sliderRows) {
        UIView *val = [row viewWithTag:202];
        UISlider *sl = [row viewWithTag:1];
        if (!sl) sl = [row viewWithTag:2];
        if (!sl) sl = [row viewWithTag:3];
        if (![val isKindOfClass:[UILabel class]] || ![sl isKindOfClass:[UISlider class]]) continue;
        sl.value = sl.value;
        ((UILabel *)val).text = [NSString stringWithFormat:@"%.2f", sl.value];
    }
}

- (void)cacEdgeApplyToView {
    CACUIConfigureEdge(self.edgeView, _mode, _colorHex, _speed, _width, _intensity);
    self.colorDot.backgroundColor = CACEdgeColorFromHex(_colorHex, CACEdgeColorFromHex(CACEdgeDefaultColorHex, nil));
}

- (void)cacEdgeUpdateContactMode:(NSInteger)mode color:(NSString *)hex {
    NSArray *arr = CACUIEdgeContacts();
    if (self.contactIndex < 0 || self.contactIndex >= (NSInteger)arr.count) return;
    if (![arr[(NSUInteger)self.contactIndex] isKindOfClass:[NSDictionary class]]) return;
    NSMutableDictionary *d = [arr[(NSUInteger)self.contactIndex] mutableCopy];
    if (mode >= 1 && mode <= 5) d[@"mode"] = @(mode);
    if ([hex isKindOfClass:[NSString class]] && hex.length) d[@"color"] = hex;
    NSMutableArray *out = [arr mutableCopy];
    out[(NSUInteger)self.contactIndex] = d;
    CACUISaveEdgeContacts(out);
}

- (void)cacEdgeModeChanged:(UISegmentedControl *)seg {
    NSInteger m = seg.selectedSegmentIndex + 1;
    if (m < 1 || m > 5) m = 1;
    _mode = m;
    if (self.contactIndex >= 0) [self cacEdgeUpdateContactMode:_mode color:nil];
    else CACUIWritePref(@"islandEdgeMode", @(_mode));
    [self cacEdgeApplyToView];
}

- (void)cacEdgeSliderChanged:(UISlider *)sl {
    if (sl.tag == 1) {
        _speed = sl.value;
        CACUIWritePref(@"islandEdgeSpeed", @(_speed));
    } else if (sl.tag == 2) {
        _width = sl.value;
        CACUIWritePref(@"islandEdgeWidth", @(_width));
    } else {
        _intensity = sl.value;
        CACUIWritePref(@"islandEdgeIntensity", @(_intensity));
    }
    for (UIView *row in self.sliderRows) {
        UISlider *s = [row viewWithTag:sl.tag];
        if (s != sl) continue;
        UIView *val = [row viewWithTag:202];
        if ([val isKindOfClass:[UILabel class]]) ((UILabel *)val).text = [NSString stringWithFormat:@"%.2f", sl.value];
        break;
    }
    [self cacEdgeApplyToView];
}

- (void)cacEdgePickColor {
    UIColorPickerViewController *p = [UIColorPickerViewController new];
    p.supportsAlpha = NO;
    p.selectedColor = CACEdgeColorFromHex(_colorHex, CACEdgeColorFromHex(CACEdgeDefaultColorHex, nil));
    p.delegate = self;
    p.modalPresentationStyle = UIModalPresentationPopover;
    p.popoverPresentationController.sourceView = self.colorBtn;
    p.popoverPresentationController.sourceRect = self.colorBtn.bounds;
    @try { [self presentViewController:p animated:YES completion:nil]; }
    @catch (NSException *e) {}
}

- (void)cacEdgeSetPickedColor:(UIColor *)color {
    if (!color) return;
    NSString *hex = CACEdgeHexFromColor(color);
    _colorHex = [hex copy];
    if (self.contactIndex >= 0) [self cacEdgeUpdateContactMode:0 color:_colorHex];
    else CACUIWritePref(@"islandEdgeColor", _colorHex);
    [self cacEdgeApplyToView];
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController {
    [self cacEdgeSetPickedColor:viewController.selectedColor];
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController {
    [self cacEdgeSetPickedColor:viewController.selectedColor];
}

- (void)cacEdgeClosePreview {
    [self.edgeView stopLight];
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - 0.9.373 来电流光配置页

@interface CACIslandEdge : CACBaseListController {
    NSArray *_edgeAllSpecs;
    NSInteger _edgeColorTarget;
}
@end

@implementation CACIslandEdge

- (NSString *)cacPlistName { return @"CACIslandEdge"; }

- (void)viewDidLoad {
    @try { [super viewDidLoad]; } @catch (NSException *e) {}
    self.title = CACL(@"来电流光", @"Edge Light");
    _edgeColorTarget = -1;
}

- (void)viewWillAppear:(BOOL)animated {
    @try { [super viewWillAppear:animated]; } @catch (NSException *e) {}
    self.title = CACL(@"来电流光", @"Edge Light");
    _edgeColorTarget = -1;
    // 从预览页返回：刷新颜色 / 联系人行
    [self reloadSpecifiers];
}

- (void)reloadSpecifiers {
    _edgeAllSpecs = nil;
    @try { [super reloadSpecifiers]; } @catch (NSException *e) {}
    [self cacEdgeLocalizeAndRebuild];
}

- (void)cacEdgeLocalizeSpecifier:(PSSpecifier *)sp {
    NSString *key = nil, *act = nil;
    @try { key = [sp propertyForKey:@"key"]; } @catch (NSException *e) {}
    @try { act = [sp propertyForKey:@"action"]; } @catch (NSException *e) {}
    NSString *hex = CACUIEdgeColorHex();

    if (CACICIsGroupSp(sp)) {
        if (!CACUIEnglish()) return;
        NSString *lab = [sp propertyForKey:@"label"];
        if (![lab isKindOfClass:[NSString class]]) return;
        if ([lab isEqualToString:@"来电流光 · 来电边缘灯效"]) {
            [sp setProperty:@"Edge Light · Incoming Call Glow" forKey:@"label"];
            [sp setProperty:@"A flowing light around the incoming call card. Five animations: Comet, Breath, Spread, Double Trail and Rainbow. Color, speed, thickness and glow apply to all calls; add per-contact overrides below. Rainbow uses a seven-color gradient and ignores the color setting."
                     forKey:@"footerText"];
        } else if ([lab isEqualToString:@"联系人专属效果"]) {
            [sp setProperty:@"Contact-Specific Effects" forKey:@"label"];
            [sp setProperty:@"Give specific contacts their own animation and color. When a call matches the name or number, the contact effect overrides the default animation; speed, thickness and glow stay global. Tap a contact row to preview, edit or delete."
                     forKey:@"footerText"];
        }
        return;
    }
    BOOL en = CACUIEnglish();
    if ([key isEqualToString:@"islandEdgeEnable"]) {
        if (en) {
            [sp setProperty:@"Enable Edge Light" forKey:@"label"];
            [sp setProperty:@"Draw the selected animation around the call card (requires Island Call Card)"
                     forKey:@"subtitle"];
        }
    } else if ([key isEqualToString:@"islandEdgeMode"]) {
        [sp setProperty:en ? @"Animation" : @"动画类型" forKey:@"label"];
        if (en) {
            [sp setProperty:@[ @"Comet", @"Breath", @"Spread", @"Double", @"Rainbow" ] forKey:@"validTitles"];
            [sp setProperty:@[ @"Comet", @"Breath", @"Spread", @"Double", @"Rainbow" ] forKey:@"Titles"];
            [sp setProperty:@[ @1, @2, @3, @4, @5 ] forKey:@"validValues"];
            [sp setProperty:@[ @1, @2, @3, @4, @5 ] forKey:@"Values"];
        }
    } else if ([act isEqualToString:@"islandEdgeColorPick"]) {
        if (en) [sp setProperty:@"Glow Color" forKey:@"label"];
        NSString *sub = en
            ? [NSString stringWithFormat:@"Current: %@ · Tap to pick any color (Rainbow uses the seven-color gradient and ignores this)", hex]
            : [NSString stringWithFormat:@"当前：%@ · 点选任意颜色（彩虹模式使用七色渐变，不使用该颜色）", hex];
        [sp setProperty:sub forKey:@"subtitle"];
    } else if ([key isEqualToString:@"islandEdgeSpeed"]) {
        if (en) {
            [sp setProperty:@"Animation Speed" forKey:@"label"];
            [sp setProperty:@"1.0 = standard; drag right for faster, left for slower" forKey:@"subtitle"];
        }
    } else if ([key isEqualToString:@"islandEdgeWidth"]) {
        if (en) {
            [sp setProperty:@"Glow Thickness" forKey:@"label"];
            [sp setProperty:@"Thickness of the stroke and light trail (1.5–8.0)" forKey:@"subtitle"];
        }
    } else if ([key isEqualToString:@"islandEdgeIntensity"]) {
        if (en) {
            [sp setProperty:@"Glow Intensity" forKey:@"label"];
            [sp setProperty:@"Brightness of the outer glow (0.2–1.0)" forKey:@"subtitle"];
        }
    } else if ([act isEqualToString:@"islandEdgePreview"]) {
        if (en) {
            [sp setProperty:@"Live Preview" forKey:@"label"];
            [sp setProperty:@"Open the live preview: switch animations and drag sliders to see changes instantly"
                     forKey:@"subtitle"];
        }
    } else if ([act isEqualToString:@"islandEdgeAddContact"]) {
        if (en) {
            [sp setProperty:@"Add Contact" forKey:@"label"];
            [sp setProperty:@"Enter a contact name or phone number as shown on incoming calls" forKey:@"subtitle"];
        }
    } else if ([act isEqualToString:@"islandEdgeClearContacts"]) {
        if (en) {
            [sp setProperty:@"Clear All Contact Effects" forKey:@"label"];
            [sp setProperty:@"Remove every contact-specific effect (the default animation is kept)" forKey:@"subtitle"];
        }
    }
}

- (void)cacEdgeLocalizeAndRebuild {
    if (![_edgeAllSpecs isKindOfClass:[NSArray class]] || _edgeAllSpecs.count == 0) {
        NSArray *all = nil;
        @try { all = [super specifiers]; } @catch (NSException *e) { all = nil; }
        if (![all isKindOfClass:[NSArray class]] || all.count == 0) return;
        _edgeAllSpecs = all;
    }
    NSArray *contacts = CACUIEdgeContacts();
    BOOL en = CACUIEnglish();
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:_edgeAllSpecs.count + contacts.count];
    for (PSSpecifier *sp in _edgeAllSpecs) {
        if (![sp isKindOfClass:[PSSpecifier class]]) { [out addObject:sp]; continue; }
        [self cacEdgeLocalizeSpecifier:sp];
        NSString *act = nil;
        @try { act = [sp propertyForKey:@"action"]; } @catch (NSException *e) {}
        if ([act isKindOfClass:[NSString class]] && [act isEqualToString:@"islandEdgeAddContact"]) {
            for (NSUInteger i = 0; i < contacts.count; i++) {
                if (![contacts[i] isKindOfClass:[NSDictionary class]]) continue;
                NSDictionary *d = contacts[i];
                NSString *who = [d[@"who"] isKindOfClass:[NSString class]] ? d[@"who"] : @"?";
                NSInteger mode = 1;
                id mv = d[@"mode"];
                if ([mv respondsToSelector:@selector(integerValue)]) mode = [mv integerValue];
                if (mode < 1 || mode > 5) mode = 1;
                NSString *hx = [d[@"color"] isKindOfClass:[NSString class]] ? d[@"color"] : CACEdgeDefaultColorHex;
                NSString *title = [NSString stringWithFormat:@"%@%@  ·  %@  ·  %@",
                                   CACL(@"联系人：", @"Contact: "), who,
                                   CACEdgeModeTitle(mode, en), hx];
                PSSpecifier *cs = [PSSpecifier preferenceSpecifierNamed:title
                                                                 target:self
                                                                    set:nil
                                                                    get:nil
                                                                 detail:nil
                                                                   cell:13   // PSButtonCell
                                                                   edit:nil];
                [cs setProperty:@(i) forKey:@"cacEdgeContactIndex"];
                [cs setProperty:CACPrefsDomain forKey:@"defaults"];
                [out addObject:cs];
            }
        }
        [out addObject:sp];
    }
    @try { [self setValue:out forKey:@"specifiers"]; } @catch (NSException *e) { return; }
    @try { [[self tableView] reloadData]; } @catch (NSException *e) {}
}

- (void)cacEdgeContactSheet:(NSInteger)idx {
    NSArray *arr = CACUIEdgeContacts();
    if (idx < 0 || idx >= (NSInteger)arr.count) return;
    if (![arr[(NSUInteger)idx] isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *d = arr[(NSUInteger)idx];
    NSString *who = [d[@"who"] isKindOfClass:[NSString class]] ? d[@"who"] : @"?";
    NSInteger mode = 1;
    id mv = d[@"mode"];
    if ([mv respondsToSelector:@selector(integerValue)]) mode = [mv integerValue];
    if (mode < 1 || mode > 5) mode = 1;
    NSString *hx = [d[@"color"] isKindOfClass:[NSString class]] ? d[@"color"] : CACEdgeDefaultColorHex;

    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:[NSString stringWithFormat:CACL(@"联系人专属：%@", @"Contact effect: %@"), who]
                         message:[NSString stringWithFormat:CACL(@"当前：%@ · %@", @"Current: %@ · %@"),
                                  CACEdgeModeTitle(mode, CACUIEnglish()), hx]
                  preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) ws = self;
    [a addAction:[UIAlertAction actionWithTitle:CACL(@"实时预览并编辑", @"Live Preview & Edit")
                                          style:UIAlertActionStyleDefault
                                        handler:^(UIAlertAction *act) {
        (void)act;
        [ws cacEdgeOpenPreviewWithContact:idx];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:CACL(@"删除该联系人专属", @"Delete Contact Effect")
                                          style:UIAlertActionStyleDestructive
                                        handler:^(UIAlertAction *act) {
        (void)act;
        [ws cacEdgeDeleteContact:idx];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:CACL(@"取消", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)cacEdgeOpenPreviewWithContact:(NSInteger)idx {
    CACIslandEdgePreviewController *vc = [CACIslandEdgePreviewController new];
    vc.contactIndex = idx;
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    @try { [self presentViewController:vc animated:YES completion:nil]; }
    @catch (NSException *e) {}
}

- (void)cacEdgeDeleteContact:(NSInteger)idx {
    NSMutableArray *arr = [CACUIEdgeContacts() mutableCopy];
    if (idx < 0 || idx >= (NSInteger)arr.count) return;
    [arr removeObjectAtIndex:(NSUInteger)idx];
    CACUISaveEdgeContacts(arr);
    [self reloadSpecifiers];
    [self cacToast:CACL(@"已删除该联系人专属效果", @"Contact effect deleted")];
}

- (void)cacEdgeDispatchAction:(NSString *)act specifier:(PSSpecifier *)sp {
    SEL sel = NSSelectorFromString([act stringByAppendingString:@":"]);
    if ([self respondsToSelector:sel]) {
        ((void (*)(id, SEL, id))objc_msgSend)(self, sel, sp);
    }
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    PSSpecifier *sp = nil;
    @try { sp = [self specifierAtIndexPath:ip]; } @catch (NSException *e) { sp = nil; }
    id idxObj = nil;
    NSString *act = nil;
    @try { idxObj = [sp propertyForKey:@"cacEdgeContactIndex"]; } @catch (NSException *e) {}
    @try { act = [sp propertyForKey:@"action"]; } @catch (NSException *e) {}
    if ([idxObj respondsToSelector:@selector(integerValue)]) {
        [tv deselectRowAtIndexPath:ip animated:YES];
        NSInteger idx = [idxObj integerValue];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self cacEdgeContactSheet:idx];
        });
        return;
    }
    if ([act isKindOfClass:[NSString class]] && [act hasPrefix:@"islandEdge"]) {
        [tv deselectRowAtIndexPath:ip animated:YES];
        [self cacEdgeDispatchAction:act specifier:sp];
        return;
    }
    @try { [super tableView:tv didSelectRowAtIndexPath:ip]; } @catch (NSException *e) {}
}

#pragma mark 来电流光按钮动作（带参 / 无参两种签名都实现）

- (void)islandEdgePreview { [self islandEdgePreview:nil]; }
- (void)islandEdgePreview:(PSSpecifier *)specifier {
    (void)specifier;
    [self cacEdgeOpenPreviewWithContact:-1];
}

- (void)islandEdgeColorPick { [self islandEdgeColorPick:nil]; }
- (void)islandEdgeColorPick:(PSSpecifier *)specifier {
    (void)specifier;
    _edgeColorTarget = -1;
    UIColorPickerViewController *p = [UIColorPickerViewController new];
    p.supportsAlpha = NO;
    p.selectedColor = CACEdgeColorFromHex(CACUIEdgeColorHex(), CACEdgeColorFromHex(CACEdgeDefaultColorHex, nil));
    p.delegate = self;
    p.modalPresentationStyle = UIModalPresentationPopover;
    p.popoverPresentationController.sourceView = self.view;
    p.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    @try { [self presentViewController:p animated:YES completion:nil]; }
    @catch (NSException *e) {}
}

- (void)cacApplyPickedUIColor:(UIColor *)color {
    if (!color) return;
    NSString *hex = CACEdgeHexFromColor(color);
    NSInteger target = _edgeColorTarget;
    _edgeColorTarget = -1;
    if (target >= 0) {
        NSMutableArray *arr = [CACUIEdgeContacts() mutableCopy];
        if (target < (NSInteger)arr.count && [arr[(NSUInteger)target] isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *d = [arr[(NSUInteger)target] mutableCopy];
            d[@"color"] = hex;
            arr[(NSUInteger)target] = d;
            CACUISaveEdgeContacts(arr);
        }
    } else {
        CACUIWritePref(@"islandEdgeColor", hex);
    }
    [self reloadSpecifiers];
}

- (void)islandEdgeAddContact { [self islandEdgeAddContact:nil]; }
- (void)islandEdgeAddContact:(PSSpecifier *)specifier {
    (void)specifier;
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:CACL(@"添加联系人专属", @"Add Contact Effect")
                         message:CACL(@"输入联系人姓名或电话号码（与通讯录 / 来电显示一致）",
                                      @"Enter the contact name or phone number as shown on incoming calls")
                  preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = CACL(@"姓名或号码", @"Name or number");
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    __weak typeof(self) ws = self;
    [a addAction:[UIAlertAction actionWithTitle:CACL(@"取消", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:CACL(@"添加", @"Add") style:UIAlertActionStyleDefault
                                       handler:^(UIAlertAction *act) {
        (void)act;
        NSString *who = [a.textFields.firstObject.text
                         stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
        dispatch_async(dispatch_get_main_queue(), ^{ [ws cacEdgeAddContactWho:who]; });
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)cacEdgeAddContactWho:(NSString *)who {
    if (![who isKindOfClass:[NSString class]] || who.length == 0) {
        [self cacToast:CACL(@"请填写联系人姓名或号码", @"Enter a name or phone number")];
        return;
    }
    NSMutableArray *arr = [CACUIEdgeContacts() mutableCopy];
    for (id it in arr) {
        if (![it isKindOfClass:[NSDictionary class]]) continue;
        id w = it[@"who"];
        if ([w isKindOfClass:[NSString class]] && [(NSString *)w caseInsensitiveCompare:who] == NSOrderedSame) {
            [self cacToast:CACL(@"该联系人已存在，点它那一行可编辑", @"This contact already exists; tap its row to edit")];
            return;
        }
    }
    NSInteger mode = CACUIPrefInt(@"islandEdgeMode", 1);
    if (mode < 1 || mode > 5) mode = 1;
    NSString *hex = CACUIEdgeColorHex();
    [arr addObject:@{ @"who": who, @"mode": @(mode), @"color": hex }];
    CACUISaveEdgeContacts(arr);
    [self reloadSpecifiers];
    [self cacToast:[NSString stringWithFormat:CACL(@"已添加 %@ 的专属效果，点它那一行可改动画 / 颜色", @"Added effect for %@; tap its row to change animation / color"), who]];
}

- (void)islandEdgeClearContacts { [self islandEdgeClearContacts:nil]; }
- (void)islandEdgeClearContacts:(PSSpecifier *)specifier {
    (void)specifier;
    if (CACUIEdgeContacts().count == 0) {
        [self cacToast:CACL(@"还没有配置联系人专属效果", @"No contact-specific effects yet")];
        return;
    }
    UIAlertController *a = [UIAlertController
        alertControllerWithTitle:CACL(@"清除全部联系人专属？", @"Clear all contact effects?")
                         message:CACL(@"只会删除联系人专属配置，不影响默认动画 / 颜色。",
                                      @"This only removes contact-specific overrides; the default animation and color are kept.")
                  preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) ws = self;
    [a addAction:[UIAlertAction actionWithTitle:CACL(@"取消", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:CACL(@"清除", @"Clear") style:UIAlertActionStyleDestructive
                                       handler:^(UIAlertAction *act) {
        (void)act;
        CACUISaveEdgeContacts(@[]);
        [ws reloadSpecifiers];
        [ws cacToast:CACL(@"已清除全部联系人专属效果", @"All contact effects cleared")];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

@end

// ★ 0.9.346：胶囊页工具函数定义在文件后部，这里前置声明供根页自动跳转使用
static void CACDILog(NSString *fmt, ...);
static Class CACDateInfoHostClass(void);

@interface CACRootListController : CACBaseListController {
    NSArray *_cacAllRootSpecs;      // 全量 specifier（含上岛背景的隐藏行）
    BOOL _cacIslandOnLast;          // 上次看到的 islandBgEnable（变了才重排）
}
- (void)cacIslandVisibilityMaybeChanged;
@end

static void CACRootPrefsCallback(CFNotificationCenterRef center, void *observer,
                                 CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)name; (void)object; (void)info;
    CACRootListController *self = (__bridge CACRootListController *)observer;
    if (!self) return;
    [self cacIslandVisibilityMaybeChanged];
}

/// ★ 0.9.347：长按气泡卡片 → Darwin 通知直接让 Preferences push 胶囊页。
///   PreferenceLoader 加载本 bundle 时会走 +load，此时 Preferences 进程已就绪；
///   收到通知后延迟到主线程，从当前顶层 navigationController push，不依赖根页生命周期。
static CFStringRef const kCACOpenDateInfoNote = CFSTR("com.dev.callassiststatusbar.OpenDateInfo");
static void CACOpenDateInfoCallback(CFNotificationCenterRef center, void *observer,
                                    CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIApplication *app = [UIApplication sharedApplication];
            UIWindow *key = nil;
            for (UIScene *scene in app.connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                if (scene.activationState != UISceneActivationStateForegroundActive) continue;
                for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                    if (w.isKeyWindow) { key = w; break; }
                }
                if (key) break;
            }
            if (!key) return;
            UIViewController *top = key.rootViewController;
            NSInteger guard = 0;
            while (top.presentedViewController && guard++ < 8) top = top.presentedViewController;
            UINavigationController *nav = nil;
            if ([top isKindOfClass:[UINavigationController class]]) nav = (UINavigationController *)top;
            else if ([top respondsToSelector:@selector(navigationController)]) nav = top.navigationController;
            if (!nav) { CACDILog(@"自动打开胶囊页：找不到 navigationController"); return; }
            Class cls = CACDateInfoHostClass();
            if (!cls) { CACDILog(@"自动打开胶囊页：控制器解析失败"); return; }
            id vc = [[cls alloc] init];
            if (!vc) return;
            @try { [vc setTitle:@"快捷时间胶囊"]; } @catch (NSException *e) {}
            @try { [vc loadViewIfNeeded]; } @catch (NSException *e) {}
            CACDILog(@"Darwin 通知 → push 胶囊页 %@", NSStringFromClass(cls));
            [nav pushViewController:vc animated:YES];
        } @catch (NSException *e) {
            CACDILog(@"Darwin 通知打开胶囊页异常 %@", e);
        }
    });
}

/// 0.9.377：纪念日面板「＋ 添加」→ 让 Preferences push 纪念日/考试管理页
static CFStringRef const kCACOpenHolidaysNote = CFSTR("com.dev.callassiststatusbar.OpenHolidays");
static void CACOpenHolidaysCallback(CFNotificationCenterRef center, void *observer,
                                    CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIApplication *app = [UIApplication sharedApplication];
            UIWindow *key = nil;
            for (UIScene *scene in app.connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                if (scene.activationState != UISceneActivationStateForegroundActive) continue;
                for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                    if (w.isKeyWindow) { key = w; break; }
                }
                if (key) break;
            }
            if (!key) return;
            UIViewController *top = key.rootViewController;
            NSInteger guard = 0;
            while (top.presentedViewController && guard++ < 8) top = top.presentedViewController;
            UINavigationController *nav = nil;
            if ([top isKindOfClass:[UINavigationController class]]) nav = (UINavigationController *)top;
            else if ([top respondsToSelector:@selector(navigationController)]) nav = top.navigationController;
            if (!nav) return;
            Class cls = NSClassFromString(@"CACHolidayListController");
            if (!cls) { CACDILog(@"打开纪念日页：控制器类未找到"); return; }
            id vc = [[cls alloc] init];
            [nav pushViewController:vc animated:YES];
            CACDILog(@"Darwin 通知 → push 纪念日/考试管理页");
        } @catch (NSException *e) {
            CACDILog(@"打开纪念日页异常 %@", e);
        }
    });
}

@implementation CACRootListController
+ (void)load {
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL, CACOpenDateInfoCallback, kCACOpenDateInfoNote,
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL, CACOpenHolidaysCallback, kCACOpenHolidaysNote,
                                    NULL, CFNotificationSuspensionBehaviorCoalesce);
}
- (NSString *)cacPlistName { return @"Root"; }

// ★ v0.9.116：整页重做成原版「电话助手」首页的样子 ——
//   顶部一个大标题，下面是若干张白色圆角卡片，左边彩色图标、右边 chevron。
//   这里只负责三件事：① 大标题 section header；② 去掉组内分割线；
//   ③ 把版本号写进第一组的 footer。
- (void)viewDidLoad {
    @try { [super viewDidLoad]; } @catch (NSException *e) {}

    @try { self.title = @"电话助手"; } @catch (NSException *e) {}

    // 卡片之间已经留了 8pt 空隙，再画系统分割线就成了「虚线框」
    @try {
        SEL s = @selector(tableView);
        if ([self respondsToSelector:s]) {
            UITableView *tv = ((id (*)(id, SEL))objc_msgSend)(self, s);
            if ([tv isKindOfClass:[UITableView class]]) {
                tv.separatorStyle = UITableViewCellSeparatorStyleNone;
                tv.backgroundColor = [UIColor systemGroupedBackgroundColor];
            }
        }
    } @catch (NSException *e) {}

    [self cacRespringButton];
    [self cacCenterIcon];
    [self cacLocalizeIslandLink];
    [self cacApplyVersionFooter];
    // ★ 0.9.371：上岛背景开关联动 —— 开关打开才显示「选择背景 / 视频 / 预览 / 清理 / 素材目录」
    _cacIslandOnLast = [self cacIslandBGOn];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)(self),
                                    CACRootPrefsCallback,
                                    (__bridge CFStringRef)CACPrefsNotify,
                                    NULL,
                                    CFNotificationSuspensionBehaviorCoalesce);
    [self cacApplyIslandVisibility];
    // ★ 0.9.346：长按气泡卡片开的 Preferences 会带一个标记文件，
    //   根页出现后自动 push 到「快捷时间胶囊」配置页（直接从根页 push，不用先进状态栏和图标页）。
    [self cacCheckAutoOpenDateInfo];
}

- (void)dealloc {
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                       (__bridge const void *)(self),
                                       (__bridge CFStringRef)CACPrefsNotify,
                                       NULL);
}

#pragma mark 上岛背景：按开关显隐素材行（0.9.371）

- (BOOL)cacIslandBGOn {
    @try {
        CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)@"islandBgEnable",
                                                        (__bridge CFStringRef)CACPrefsDomain);
        if (v) {
            id o = (__bridge_transfer id)v;
            return [o respondsToSelector:@selector(boolValue)] ? [o boolValue] : NO;
        }
    } @catch (NSException *e) {}
    return NO;
}

- (void)cacIslandVisibilityMaybeChanged {
    BOOL on = [self cacIslandBGOn];
    if (on == _cacIslandOnLast) return;
    _cacIslandOnLast = on;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [self reloadSpecifiers]; } @catch (NSException *e) {}
    });
}

- (void)reloadSpecifiers {
    _cacAllRootSpecs = nil;
    @try { [super reloadSpecifiers]; } @catch (NSException *e) {}
    [self cacApplyIslandVisibility];
}

- (void)cacApplyIslandVisibility {
    if (![_cacAllRootSpecs isKindOfClass:[NSArray class]] || _cacAllRootSpecs.count == 0) {
        NSArray *all = nil;
        @try { all = [super specifiers]; } @catch (NSException *e) { all = nil; }
        if (![all isKindOfClass:[NSArray class]] || all.count == 0) return;
        _cacAllRootSpecs = all;
    }
    BOOL on = [self cacIslandBGOn];
    _cacIslandOnLast = on;
    NSMutableArray *vis = [NSMutableArray arrayWithCapacity:_cacAllRootSpecs.count];
    for (PSSpecifier *sp in _cacAllRootSpecs) {
        if (![sp isKindOfClass:[PSSpecifier class]]) { [vis addObject:sp]; continue; }
        NSString *act = nil;
        @try { act = [sp propertyForKey:@"action"]; } @catch (NSException *e) { act = nil; }
        BOOL isIslandRow = ([act isKindOfClass:[NSString class]] && [act hasPrefix:@"islandBG"]);
        if (isIslandRow) {
            if (!on) continue;
            if ([act isEqualToString:@"islandBGChoose"]) {
                NSString *cur = CACIBGCurrent();
                NSString *sub = cur.length
                    ? [NSString stringWithFormat:@"当前素材：%@（点此可更换）", cur.lastPathComponent]
                    : @"从相册选一张图片或一段视频作为上岛来电卡背景";
                @try { [sp setProperty:sub forKey:@"subtitle"]; } @catch (NSException *e) {}
            }
        }
        [vis addObject:sp];
    }
    @try { [self setValue:vis forKey:@"specifiers"]; } @catch (NSException *e) { return; }
    @try { [[self tableView] reloadData]; } @catch (NSException *e) {}
}

/// 上岛背景的 4 个按钮行用自定义卡片 cell，选中动作由这里分发
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    PSSpecifier *sp = nil;
    @try { sp = [self specifierAtIndexPath:ip]; } @catch (NSException *e) { sp = nil; }
    NSString *act = nil;
    @try { act = [sp propertyForKey:@"action"]; } @catch (NSException *e) { act = nil; }
    if ([act isKindOfClass:[NSString class]] && [act hasPrefix:@"islandBG"]) {
        @try { [tv deselectRowAtIndexPath:ip animated:YES]; } @catch (NSException *e) {}
        SEL sel = NSSelectorFromString([act stringByAppendingString:@":"]);
        if ([self respondsToSelector:sel]) {
            ((void (*)(id, SEL, id))objc_msgSend)(self, sel, sp);
        }
        return;
    }
    @try { [super tableView:tv didSelectRowAtIndexPath:ip]; } @catch (NSException *e) {}
}

- (void)cacCheckAutoOpenDateInfo {
    NSString *flag = @"/var/mobile/Library/Preferences/cac_auto_open_dateinfo.flag";
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:flag]) return;
    NSDate *mtime = [[fm attributesOfItemAtPath:flag error:nil] objectForKey:NSFileModificationDate];
    NSTimeInterval age = mtime ? -[mtime timeIntervalSinceNow] : 9999;
    [fm removeItemAtPath:flag error:nil];           // 一次性消费，避免重复 push
    // ★ 0.9.347：从长按到 Preferences 冷启动完成常需 10~20s，15s 会把标记误判过期丢掉
    CACDILog(@"检测到自动打开胶囊页标记 age=%.1f", age);
    if (age > 90.0) return;                          // 太久的标记不响应
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        Class cls = CACDateInfoHostClass();
        if (!cls) { CACDILog(@"自动打开胶囊页：控制器解析失败"); return; }
        CACDILog(@"自动打开胶囊页：开始 push 控制器 %@", NSStringFromClass(cls));
        id vc = nil;
        @try { vc = [[cls alloc] init]; } @catch (NSException *e) { CACDILog(@"自动打开胶囊页 alloc 异常 %@", e); }
        if (!vc) return;
        @try { [vc setTitle:@"快捷时间胶囊"]; } @catch (NSException *e) {}
        @try { [vc loadViewIfNeeded]; } @catch (NSException *e) {}
        @try { [self.navigationController pushViewController:vc animated:YES]; }
        @catch (NSException *e) { CACDILog(@"自动打开胶囊页 push 异常 %@", e); }
    });
}

// ★ v0.9.117：参考图导航栏正中间是一个蓝色圆角方块 + 白色话筒（App 图标），
//   不是文字标题。这里照做；万一被 PSListController 重置，viewWillAppear 会补一次。
- (void)cacCenterIcon {
    @try {
        UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 30.0, 30.0)];
        box.backgroundColor = [UIColor systemBlueColor];
        box.layer.cornerRadius = 8.0;
        box.layer.masksToBounds = YES;

        UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(6.0, 6.0, 18.0, 18.0)];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.tintColor = [UIColor whiteColor];
        if (@available(iOS 13.0, *)) {
            iv.image = [UIImage systemImageNamed:@"phone.fill"
                              withConfiguration:[UIImageSymbolConfiguration
                                                  configurationWithPointSize:15.0
                                                                      weight:UIImageSymbolWeightBold]];
        }
        [box addSubview:iv];
        self.navigationItem.titleView = box;
    } @catch (NSException *e) {}
}

/// ★ 0.9.373：英文系统下根页「上岛来电」入口显示英文
- (void)cacLocalizeIslandLink {
    if (!CACUIEnglish()) return;
    @try {
        for (PSSpecifier *sp in [self specifiers]) {
            NSString *d = nil;
            @try { d = [sp propertyForKey:@"detail"]; } @catch (NSException *e) {}
            if (![d isKindOfClass:[NSString class]] || d.length == 0) {
                @try { d = [sp propertyForKey:@"File"]; } @catch (NSException *e) {}
            }
            if (![d isKindOfClass:[NSString class]] || ![d isEqualToString:@"CACIslandCall"]) continue;
            [sp setProperty:@"Island Call" forKey:@"label"];
            [sp setProperty:@"Island Call" forKey:@"Title"];
            [sp setProperty:@"Island card · Background opacity · Drag position · Edge light" forKey:@"subtitle"];
        }
    } @catch (NSException *e) {}
}

- (void)viewWillAppear:(BOOL)animated {
    @try { [super viewWillAppear:animated]; } @catch (NSException *e) {}
    [self cacCenterIcon];
    [self cacStripSeparators];
    [self cacLocalizeIslandLink];
    // ★ 0.9.346：设置页已经开着时，长按卡片只激活本页不会走 viewDidLoad
    [self cacCheckAutoOpenDateInfo];
}

// ★ v0.9.118：viewDidLoad 那次 tableView 可能还没建出来（PSListController 是懒加载），
//   结果 separatorStyle 没设上 —— 真机截图里卡片之间还留着一条条系统分割线。
//   这里在页面真的要出现时再补一次。
- (void)cacStripSeparators {
    @try {
        SEL s = @selector(tableView);
        if (![self respondsToSelector:s]) return;
        UITableView *tv = ((id (*)(id, SEL))objc_msgSend)(self, s);
        if (![tv isKindOfClass:[UITableView class]]) return;
        tv.separatorStyle = UITableViewCellSeparatorStyleNone;
        tv.backgroundColor = [UIColor systemGroupedBackgroundColor];
    } @catch (NSException *e) {}
}

// 兜底：即使 specifier 的 height 没被 Preferences 读到，行高也按 96 走。
// 根页只有「卡片」这一类行，没有需要 44 的普通行，所以直接返回是安全的。
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return 96.0;
}

#pragma mark 右上角「注销」
// ★ v0.9.117：对齐原版首页右上角的「注销」。
//   设置面板进程（Preferences）没有权限 kill SpringBoard，
//   所以这里只投一条 Darwin 通知，由注入在 SpringBoard 里的 dylib 自行 exit(0)。
- (void)cacRespringButton {
    @try {
        UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithTitle:@"注销"
                                                                style:UIBarButtonItemStylePlain
                                                               target:self
                                                               action:@selector(cacDoRespring:)];
        self.navigationItem.rightBarButtonItem = item;
    } @catch (NSException *e) {}
}

- (void)cacDoRespring:(id)sender {
    @try {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.dev.callassiststatusbar.respring"),
                                             NULL, NULL, true);
    } @catch (NSException *e) {}
}

#pragma mark 大标题

- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)section {
    if (section == 0) return 116.0;
    return 28.0;
}

- (UIView *)tableView:(UITableView *)tv viewForHeaderInSection:(NSInteger)section {
    if (section != 0) return nil;
    CGFloat w = CGRectGetWidth(tv.bounds);
    if (w <= 0) w = 375.0;
    CACBannerView *v = [[CACBannerView alloc] initWithFrame:CGRectMake(0.0, 0.0, w, 116.0)];
    return v;
}

- (CGFloat)tableView:(UITableView *)tv heightForFooterInSection:(NSInteger)section {
    if (section == 0) return 64.0;
    return 20.0;
}

#pragma mark 版本 footer

- (void)cacApplyVersionFooter {
    // ★ v0.9.172：统一走 CACPrefsVersionString()（编译期注入，和 deb 版本一致）
    NSString *ver = CACPrefsVersionString();
    if (![ver isKindOfClass:[NSString class]] || ver.length == 0) ver = @"?";

    NSString *text = [NSString stringWithFormat:
        @"当前版本 v%@\n仿「电话助手」状态栏与图标模块 · 仅供学习研究（不含激活 / 授权逻辑）", ver];

    @try {
        for (PSSpecifier *sp in [self specifiers]) {
            BOOL isGroup = NO;
            @try {
                id cell = [sp propertyForKey:@"cell"];
                id type = [sp propertyForKey:@"Type"];
                isGroup = ([cell isKindOfClass:[NSString class]] && [cell isEqualToString:@"PSGroupCell"]) ||
                          ([type isKindOfClass:[NSString class]] && [type isEqualToString:@"PSGroupSpecifier"]);
            } @catch (NSException *e) {}

            BOOL wanted = NO;
            @try { wanted = [[sp propertyForKey:@"cacVersionFooter"] boolValue]; } @catch (NSException *e) {}
            if (!wanted && !isGroup) continue;

            [sp setProperty:text forKey:@"footerText"];
            [sp setProperty:text forKey:@"FooterText"];
            if (wanted) break;          // 显式标了就用它，否则第一个 group 兜底
        }
    } @catch (NSException *e) {}
}
@end

#pragma mark - 时间和网速

/// ★ v0.9.98：设置项按「动画主题」分流。
///   约定：键名前缀决定它属于哪个主题，不属于任何主题的（-1）始终显示。
///   用前缀而不是 plist 自定义键，是因为 loader 不一定把自定义键透传给 PSSpecifier。
static NSInteger CACDockThemeForPrefsKey(NSString *k) {
    if (![k isKindOfClass:[NSString class]]) return -1;
    if ([k hasPrefix:@"timeFloatEye"])    return 0;   // 小眼睛
    if ([k hasPrefix:@"timeFloatShip"])   return 1;   // 星舰
    if ([k hasPrefix:@"timeFloatCat"])    return 2;   // 猫咪
    if ([k hasPrefix:@"timeFloatRobot"])  return 3;   // 机器人
    if ([k hasPrefix:@"timeFloatMedusa"]) return 4;   // 水母
    if ([k hasPrefix:@"timeFloatGhost"])  return 5;   // 幽灵
    if ([k hasPrefix:@"timeFloatHeart"])  return 6;   // 爱心
    if ([k hasPrefix:@"timeFloatNeon"])   return 7;   // 霓虹
    if ([k hasPrefix:@"timeFloatJelly"])  return 8;   // 果冻
    if ([k hasPrefix:@"timeFloatAurora"]) return 9;   // 极光
    if ([k hasPrefix:@"timeFloatGalaxy"]) return 10;  // 星河
    if ([k hasPrefix:@"timeFloatPulse"])  return 11;  // 脉冲
    // ★ v0.9.102：4 个「玩」主题
    if ([k hasPrefix:@"timeFloatRunner"])  return 12;  // 小人
    if ([k hasPrefix:@"timeFloatBounce"])  return 13;  // 弹球
    if ([k hasPrefix:@"timeFloatFirefly"]) return 14;  // 萤火
    if ([k hasPrefix:@"timeFloatRain"])    return 15;  // 雨夜
    return -1;
}

@interface CACStatusBarTimers : CACBaseListController {
    NSArray *_cacAllSpecs;               // 全量 specifier（plist 原始顺序，不含折叠开关行）
    NSDictionary *_cacCollapsibleMeta;   // 组标题 -> @{@"collapsed":@(BOOL), @"foldKey":@"cacFoldG<n>"}
    NSSet *_cacAllGroupTitles;           // 本页所有组标题（判定分组边界）
    NSInteger _cacLastTheme;             // ★ v0.9.98：上一次看到的动画主题（变了才重排）
}
- (void)cacThemeMaybeChanged;
@end

static void CACThemePrefsCallback(CFNotificationCenterRef center, void *observer,
                                  CFStringRef name, const void *object, CFDictionaryRef info) {
    CACStatusBarTimers *self = (__bridge CACStatusBarTimers *)observer;
    if (!self) return;
    [self cacThemeMaybeChanged];
}

@implementation CACStatusBarTimers
- (NSString *)cacPlistName { return @"CACStatusBarTimers"; }

#pragma mark - 折叠分组（v0.9.68 安全版）
//
// ★ v0.9.66 / v0.9.67「菜单整页空白」事故根因与修复：
//   父类 PSListController 的 dataSource 直读 _specifiers ivar。v0.9.66/67 在
//   -specifiers getter 覆写里【每次被调用】都执行 setValue:forKey:@"specifiers"，
//   同时 tableView:cellForRowAtIndexPath: 覆写里又调 [self specifiers] ——
//   表格渲染期间反复写回数据源，触发框架内部重入/异常；异常被 @try 吞掉后
//   每个 cell 都走「空 cell」兜底，整页看起来就是空白。
//
// v0.9.68 起强制安全约束：
//   ① 绝不覆写 -specifiers getter（数据源写入只走基类原有的一次性加载路径）；
//   ② 绝不覆写 tableView:cellForRowAtIndexPath:；
//   ③ 只在 viewDidLoad / reloadSpecifiers / 开关回调里【一次性】写回 _specifiers，
//      写完立即 reloadData 让父类按新列表重新查询；
//   ④ 任何一步失败都直接放弃折叠（按全量原样显示）——结构上保证页面绝不空白。

- (void)viewDidLoad {
    @try { [super viewDidLoad]; } @catch (NSException *e) {}
    _cacLastTheme = [self cacDockThemeValue];
    // ★ v0.9.98：主题选择器是直接写 CFPreferences 的（不走 setter），这里靠通知重排。
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)(self),
                                    CACThemePrefsCallback,
                                    (__bridge CFStringRef)CACPrefsNotify,
                                    NULL,
                                    CFNotificationSuspensionBehaviorCoalesce);
    [self cacApplyFold];
}

- (void)dealloc {
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                       (__bridge const void *)(self),
                                       (__bridge CFStringRef)CACPrefsNotify,
                                       NULL);
}

/// 当前动画主题（0 小眼睛 … 6 爱心），越界一律按小眼睛处理
- (NSInteger)cacDockThemeValue {
    NSInteger t = 0;
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)@"timeFloatDockTheme",
                                                    (__bridge CFStringRef)CACPrefsDomain);
    if (v) {
        if (CFGetTypeID(v) == CFNumberGetTypeID()) {
            int n = 0;
            if (CFNumberGetValue((CFNumberRef)v, kCFNumberIntType, &n)) t = n;
        }
        CFRelease(v);
    }
    if (t < 0 || t > 15) t = 0;   // ★ v0.9.102：上限跟着 CACDockTheme 最后一号走
    return t;
}

/// 通知回调：只有主题真的变了才重排（滑块 / 开关的抖动通知一律忽略）
- (void)cacThemeMaybeChanged {
    NSInteger t = [self cacDockThemeValue];
    if (t == _cacLastTheme) return;
    _cacLastTheme = t;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self cacApplyFold];
    });
}

- (void)reloadSpecifiers {
    _cacAllSpecs = nil;                       // 让 cacApplyFold 重读父类的新全量列表
    @try { [super reloadSpecifiers]; } @catch (NSException *e) {}
    [self cacApplyFold];
}

#pragma mark 元数据（直接读 bundle plist，不依赖 loader 是否透传自定义键）

/// 组标题 -> {collapsed=默认是否收起, foldKey=持久化键}；同时收集本页所有组标题
- (NSDictionary *)cacCollapsibleMeta {
    if (_cacCollapsibleMeta) return _cacCollapsibleMeta;
    NSMutableDictionary *meta = [NSMutableDictionary dictionary];
    NSMutableSet *groupTitles = [NSMutableSet set];
    @try {
        NSString *name = [self cacPlistName];
        NSBundle *b = [NSBundle bundleForClass:[self class]];
        NSString *path = [b pathForResource:name ofType:@"plist"];
        if (path.length == 0) {
            path = [[b bundlePath] stringByAppendingPathComponent:
                    [NSString stringWithFormat:@"%@.plist", name]];
        }
        NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:path];
        NSArray *specs = plist[@"PreferenceSpecifiers"] ?: plist[@"items"];
        NSInteger gidx = -1;
        for (NSDictionary *d in specs) {
            if (![d isKindOfClass:[NSDictionary class]]) continue;
            id type = d[@"Type"] ?: d[@"cell"];
            BOOL isGroup = ([type isKindOfClass:[NSString class]] &&
                            ([type isEqualToString:@"PSGroupSpecifier"] ||
                             [type isEqualToString:@"PSGroupCell"]));
            NSString *title = d[@"Title"] ?: d[@"label"];
            if (![title isKindOfClass:[NSString class]]) title = nil;
            if (isGroup) {
                gidx++;
                if (title.length > 0) [groupTitles addObject:title];
            }
            id col = d[@"collapsible"];
            if (!col) continue;
            BOOL isCol = ([col isKindOfClass:[NSNumber class]] && [col boolValue]) ||
                         ([col isKindOfClass:[NSString class]] && [col boolValue]);
            if (!isCol) continue;
            if (title.length == 0) continue;
            BOOL def = NO;
            id cd = d[@"collapsed"];
            if ([cd isKindOfClass:[NSNumber class]]) def = [cd boolValue];
            else if ([cd isKindOfClass:[NSString class]]) def = [cd boolValue];
            meta[title] = @{ @"collapsed" : @(def),
                             @"foldKey"  : [NSString stringWithFormat:@"cacFoldG%ld", (long)gidx] };
        }
    } @catch (NSException *e) {}
    _cacCollapsibleMeta = meta;
    _cacAllGroupTitles = groupTitles;
    return meta;
}

/// 是否分组头（标题命中本页组标题，或 cell 为 PSGroupCell）
- (BOOL)cacIsGroup:(PSSpecifier *)sp {
    NSString *base = [self cacBaseTitleForGroup:sp];
    if (base.length > 0 && _cacAllGroupTitles && [_cacAllGroupTitles containsObject:base]) return YES;
    id cell = nil;
    @try { cell = [sp propertyForKey:@"cell"]; } @catch (NSException *e) {}
    if ([cell isKindOfClass:[NSNumber class]] && [cell integerValue] == 0) return YES;
    if ([cell isKindOfClass:[NSString class]] && [cell isEqualToString:@"PSGroupCell"]) return YES;
    return NO;
}

/// 取分组头的基准标题（固化一次，避免重复处理时累积）
- (NSString *)cacBaseTitleForGroup:(PSSpecifier *)sp {
    id b = nil;
    @try { b = [sp propertyForKey:@"cacBaseTitle"]; } @catch (NSException *e) {}
    if ([b isKindOfClass:[NSString class]] && [b length] > 0) return b;
    for (NSString *k in @[@"label", @"title", @"name"]) {
        @try { b = [sp propertyForKey:k]; } @catch (NSException *e) { b = nil; }
        if ([b isKindOfClass:[NSString class]] && [b length] > 0) {
            [sp setProperty:b forKey:@"cacBaseTitle"];
            return b;
        }
    }
    return @"";
}

/// 该组当前是否收起：prefs 持久化值为准，从未设置过取 plist 的 collapsed 默认
- (BOOL)cacCollapsedForGroupTitle:(NSString *)title {
    NSDictionary *m = [self cacCollapsibleMeta][title];
    if (![m isKindOfClass:[NSDictionary class]]) return NO;
    BOOL def = NO;
    id cd = m[@"collapsed"];
    if ([cd isKindOfClass:[NSNumber class]]) def = [cd boolValue];
    NSString *fk = m[@"foldKey"];
    if ([fk isKindOfClass:[NSString class]] && fk.length > 0) {
        id v = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)fk,
                                                              (__bridge CFStringRef)CACPrefsDomain);
        if (v != nil) {
            BOOL expanded = [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : NO;
            return !expanded;
        }
    }
    return def;
}

/// 折叠开关行（常驻可见）：PSSwitchCell(cell=6)，开关态持久化在 prefs
- (PSSpecifier *)cacToggleSpecifierForGroupTitle:(NSString *)title collapsed:(BOOL)collapsed {
    NSString *fk = [self cacCollapsibleMeta][title][@"foldKey"];
    if (![fk isKindOfClass:[NSString class]] || fk.length == 0) fk = @"cacFoldG0";
    NSString *shown = collapsed ? [NSString stringWithFormat:@"展开「%@」设置", title]
                                : [NSString stringWithFormat:@"收起「%@」设置", title];
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:shown
                                                    target:self
                                                       set:@selector(setPreferenceValue:specifier:)
                                                       get:@selector(readPreferenceValue:)
                                                    detail:nil
                                                      cell:6        // PSSwitchCell
                                                      edit:nil];
    [sp setProperty:fk forKey:@"key"];
    [sp setProperty:CACPrefsDomain forKey:@"defaults"];
    [sp setProperty:@(!collapsed) forKey:@"default"];      // 未设置过时的开关态
    [sp setProperty:title forKey:@"cacFoldGroup"];
    return sp;
}

/// 全量 -> 可见（幂等：已是折叠开关行的条目跳过，防止重复插入）
- (NSArray *)cacVisibleSpecifiers {
    NSArray *all = _cacAllSpecs;
    if (![all isKindOfClass:[NSArray class]] || all.count == 0) return all;
    NSDictionary *meta = [self cacCollapsibleMeta];
    NSInteger curTheme = [self cacDockThemeValue];
    BOOL hiding = NO;
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:all.count + meta.count];
    for (PSSpecifier *sp in all) {
        if (![sp isKindOfClass:[PSSpecifier class]]) { [out addObject:sp]; continue; }
        NSString *k = nil;
        @try { k = [sp propertyForKey:@"key"]; } @catch (NSException *e) { k = nil; }
        if ([k isKindOfClass:[NSString class]] && [k hasPrefix:@"cacFoldG"]) continue;   // 幂等
        if ([self cacIsGroup:sp]) {
            [out addObject:sp];
            NSString *base = [self cacBaseTitleForGroup:sp];
            if (meta[base] != nil) {
                BOOL collapsed = [self cacCollapsedForGroupTitle:base];
                [out addObject:[self cacToggleSpecifierForGroupTitle:base collapsed:collapsed]];
                hiding = collapsed;
            } else {
                hiding = NO;
            }
        } else {
            // ★ v0.9.98：只显示当前主题那一组设置
            NSInteger need = CACDockThemeForPrefsKey(k);
            if (need >= 0 && need != curTheme) continue;
            if (!hiding) [out addObject:sp];
        }
    }
    return out;
}

/// 一次性应用折叠：读全量 -> 过滤 -> 写回 _specifiers -> reloadData。
/// 任何异常/异常结果都直接放弃（页面按全量原样显示），保证绝不空白。
- (void)cacApplyFold {
    // ★ v0.9.98：即使本页没有可折叠组，也要按主题过滤（主题设置是动态显示的核心）
    if (![_cacAllSpecs isKindOfClass:[NSArray class]] || _cacAllSpecs.count == 0) {
        NSArray *all = nil;
        @try { all = [super specifiers]; } @catch (NSException *e) { all = nil; }
        if (![all isKindOfClass:[NSArray class]] || all.count == 0) return;
        _cacAllSpecs = all;
    }
    NSArray *visible = nil;
    @try { visible = [self cacVisibleSpecifiers]; } @catch (NSException *e) { visible = nil; }
    if (![visible isKindOfClass:[NSArray class]] || visible.count == 0) return;
    @try { [self setValue:visible forKey:@"specifiers"]; } @catch (NSException *e) { return; }
    @try { [[self tableView] reloadData]; } @catch (NSException *e) {}
}

/// 在【当前已安装的列表】里按 (section, row) 找 specifier（组=section，其余=row）
- (PSSpecifier *)cacInstalledSpecifierAtIndexPath:(NSIndexPath *)ip {
    NSArray *list = nil;
    @try { list = [super specifiers]; } @catch (NSException *e) { return nil; }
    if (![list isKindOfClass:[NSArray class]]) return nil;
    NSInteger section = -1, row = 0;
    for (PSSpecifier *sp in list) {
        if (![sp isKindOfClass:[PSSpecifier class]]) continue;
        if ([self cacIsGroup:sp]) {
            section++;
            row = 0;
        } else {
            if (section == ip.section && row == ip.row) return sp;
            row++;
        }
    }
    return nil;
}

#pragma mark 开关 / 点击

/// 折叠开关的 setter：先落盘（super），再重算可见列表
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = nil;
    @try { key = [specifier propertyForKey:@"key"]; } @catch (NSException *e) { key = nil; }
    if ([key isKindOfClass:[NSString class]] && [key hasPrefix:@"cacFoldG"]) {
        @try { [super setPreferenceValue:value specifier:specifier]; } @catch (NSException *e) {}
        [self cacApplyFold];
        return;
    }
    @try { [super setPreferenceValue:value specifier:specifier]; } @catch (NSException *e) {}
}

/// 兜底：万一折叠开关行不是以 switch 形态渲染（而是可点击行），点它也要能切换
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    PSSpecifier *sp = [self cacInstalledSpecifierAtIndexPath:indexPath];
    NSString *key = nil;
    @try { key = [sp propertyForKey:@"key"]; } @catch (NSException *e) { key = nil; }
    if ([key isKindOfClass:[NSString class]] && [key hasPrefix:@"cacFoldG"]) {
        NSString *group = nil;
        @try { group = [sp propertyForKey:@"cacFoldGroup"]; } @catch (NSException *e) { group = nil; }
        BOOL collapsed = [self cacCollapsedForGroupTitle:group];
        [self setPreferenceValue:@(!collapsed) specifier:sp];      // 落盘 + 重算
        @try { [tableView deselectRowAtIndexPath:indexPath animated:YES]; } @catch (NSException *e) {}
        return;
    }
    @try { [super tableView:tableView didSelectRowAtIndexPath:indexPath]; } @catch (NSException *e) {}
}
@end

#pragma mark - 状态栏电池

@interface CACStatusBarBattery : CACBaseListController
@end

@implementation CACStatusBarBattery
- (NSString *)cacPlistName { return @"CACStatusBarBattery"; }
@end

#pragma mark - 状态栏图标

@interface CACStatusBarIcon : CACBaseListController
@end

@implementation CACStatusBarIcon
- (NSString *)cacPlistName { return @"CACStatusBarIcon"; }
@end

#pragma mark - 状态栏通用

@interface CACStatusBarCommon : CACBaseListController
@end

@implementation CACStatusBarCommon
- (NSString *)cacPlistName { return @"CACStatusBarCommon"; }
@end

#pragma mark - 天气（v0.9.36 独立成模块，放在「状态栏通用」下方）

@interface CACStatusBarWeather : CACBaseListController
@end

@implementation CACStatusBarWeather
- (NSString *)cacPlistName { return @"CACStatusBarWeather"; }
@end

#pragma mark - 快捷时间胶囊（DateInfoPrefs）入口

// ★ v0.9.323：嵌套 bundle 不能再交给 Preferences 自己解析。
//   Preferences 处理 spec 的 bundle= 时找的是 /Library/PreferenceBundles/<name>.bundle，
//   而 rootless（Dopamine）的真实路径是 /var/jb/Library/PreferenceBundles/ ——
//   /Library 在只读系统卷上、也没有 PreferenceBundles 目录，于是只能拿到 nil bundle，
//   页面就只剩一句「There was an error loading the preference bundle for 快捷时间胶囊: (null)」。
//   （0.9.321 只预加载了类，所以能 push 出标题，但内容仍然加载失败。）
//   正解：入口不再带 bundle/detail 让系统去猜，改成本页自己 load bundle、自己 push 控制器。

static NSString *const kCACDateInfoBundlePath = @"/var/jb/Library/PreferenceBundles/DateInfoPrefs.bundle";

static void CACDILog(NSString *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSString *line = [s stringByAppendingString:@"\n"];
    NSString *p = @"/var/mobile/Library/Preferences/cac_dateinfo.log";
    NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
    if (fh) {
        @try { [fh seekToEndOfFile]; [fh writeData:d]; [fh closeFile]; }
        @catch (NSException *e) {}
    } else {
        [d writeToFile:p atomically:YES];
    }
}

static NSBundle *CACDateInfoBundle(void) {
    static NSBundle *cached = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray<NSString *> *cands = @[ kCACDateInfoBundlePath,
                                        @"/Library/PreferenceBundles/DateInfoPrefs.bundle" ];
        NSFileManager *fm = [NSFileManager defaultManager];
        for (NSString *path in cands) {
            BOOL isDir = NO;
            if (![fm fileExistsAtPath:path isDirectory:&isDir] || !isDir) continue;
            NSBundle *b = [NSBundle bundleWithPath:path];
            if (!b) { CACDILog(@"bundleWithPath 返回 nil：%@", path); continue; }
            BOOL ok = [b isLoaded] ? YES : [b load];
            CACDILog(@"bundle %@ loaded=%d id=%@", path, (int)ok, [b bundleIdentifier]);
            if (ok) { cached = b; break; }
        }
    });
    return cached;
}

static Class CACDateInfoRootClass(void) {
    Class cls = NSClassFromString(@"DIRootListController");
    if (cls) return cls;
    CACDateInfoBundle();                       // 类在 bundle 里，先 load 再解析
    return NSClassFromString(@"DIRootListController");
}

/// 运行期子类：把 -bundle 钉死到我们自己加载的那份 bundle。
/// PSListController 读 Root.plist、按 bundle 解析 cellClass 都走 -bundle，
/// 只有这样才能绕开 Preferences 那套写死 /Library 的路径解析。
/// 0.9.377：在胶囊设置页动态追加我们的条目（不依赖第三方 bundle 里的 Root.plist）
static PSSpecifier *CACDIIntroSwitch(id target, NSString *label, NSString *key,
                                     BOOL def, NSString *footer) {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:label
                                                     target:target
                                                        set:@selector(setPreferenceValue:specifier:)
                                                        get:@selector(readPreferenceValue:)
                                                     detail:nil
                                                       cell:6   // PSSwitchCell
                                                        edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:@"com.zhuifeng.dateinfo" forKey:@"defaults"];
    [sp setProperty:@(def) forKey:@"default"];
    [sp setProperty:@"com.zhuifeng.dateinfo/Changed" forKey:@"PostNotification"];
    if (footer.length) [sp setProperty:footer forKey:@"footerText"];
    return sp;
}

/// 0.9.385：通用选项按钮（替代 PSListItemsController，避免它在第三方 bundle 里
/// prepareSpecifiersMetadata 转发崩溃）；点击后 push 自带的单选列表。
static PSSpecifier *CACDIIntroChoice(id target, NSString *label, NSString *key,
                                     NSArray *titles, NSArray *values, NSString *footer) {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:label
                                                     target:target
                                                        set:nil
                                                        get:@selector(readPreferenceValue:)
                                                     detail:nil
                                                       cell:13   // PSButtonCell
                                                        edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:@"com.zhuifeng.dateinfo" forKey:@"defaults"];
    [sp setProperty:@(0) forKey:@"default"];
    [sp setProperty:titles forKey:@"cacTitles"];
    [sp setProperty:values forKey:@"cacValues"];
    [sp setProperty:@"pickOption" forKey:@"action"];
    [sp setProperty:@"com.zhuifeng.dateinfo/Changed" forKey:@"PostNotification"];
    if (footer.length) [sp setProperty:footer forKey:@"footerText"];
    return sp;
}

/// 0.9.379：文本输入 cell（个性名称）。注意 PSEditTextCell 是 8，不是 4
/// （4 是 PSTitleValueCell，只能看不能改，这就是之前个性名称无法修改的原因）。
static PSSpecifier *CACDIIntroText(id target, NSString *label, NSString *key,
                                   NSString *placeholder, NSString *footer) {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:label
                                                     target:target
                                                        set:@selector(setPreferenceValue:specifier:)
                                                        get:@selector(readPreferenceValue:)
                                                     detail:nil
                                                       cell:8   // PSEditTextCell
                                                        edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:@"com.zhuifeng.dateinfo" forKey:@"defaults"];
    [sp setProperty:@"" forKey:@"default"];
    [sp setProperty:placeholder forKey:@"placeholder"];
    [sp setProperty:@"com.zhuifeng.dateinfo/Changed" forKey:@"PostNotification"];
    if (footer.length) [sp setProperty:footer forKey:@"footerText"];
    return sp;
}

/// 0.9.388：带默认值的文本输入 cell（万年历网址等）
static PSSpecifier *CACDIIntroTextDef(id target, NSString *label, NSString *key,
                                      NSString *def, NSString *placeholder, NSString *footer) {
    PSSpecifier *sp = CACDIIntroText(target, label, key, placeholder, footer);
    if (def.length) {
        [sp setProperty:def forKey:@"default"];
        [sp setProperty:def forKey:@"placeholder"];
    }
    return sp;
}

/// 0.9.385：自带单选列表（充电动画 / 触发方式等），读写 com.zhuifeng.dateinfo
@interface CACDIPickController : UITableViewController
@property (nonatomic, copy) NSString *prefKey;
@property (nonatomic, copy) NSString *pageTitle;
@property (nonatomic, copy) NSArray<NSString *> *titles;
@property (nonatomic, copy) NSArray *values;
@property (nonatomic, copy) NSString *footerNote;
@end

@implementation CACDIPickController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.pageTitle.length ? self.pageTitle : @"选择";
    self.tableView.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.tableView.rowHeight = 50.0;
    if (self.footerNote.length) {
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, UIScreen.mainScreen.bounds.size.width, 60)];
        l.text = self.footerNote;
        l.numberOfLines = 0;
        l.font = [UIFont systemFontOfSize:12];
        l.textColor = [UIColor secondaryLabelColor];
        l.textAlignment = NSTextAlignmentCenter;
        l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        self.tableView.tableFooterView = l;
    }
}

- (NSArray *)activeValues {
    if (self.values.count == self.titles.count) return self.values;
    NSMutableArray *a = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.titles.count; i++) [a addObject:@(i)];
    return a;
}

- (id)currentValue {
    CFPreferencesAppSynchronize(CFSTR("com.zhuifeng.dateinfo"));
    id v = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)self.prefKey,
                                                           CFSTR("com.zhuifeng.dateinfo"));
    return v;
}

- (NSInteger)rowForCurrentValue {
    id cur = [self currentValue];
    if (!cur) return NSNotFound;
    NSArray *vals = [self activeValues];
    for (NSUInteger i = 0; i < vals.count; i++) {
        id v = vals[i];
        if ([v respondsToSelector:@selector(integerValue)] && [cur respondsToSelector:@selector(integerValue)]) {
            if ([v integerValue] == [cur integerValue]) return (NSInteger)i;
        }
        if ([v isKindOfClass:[NSString class]] && [cur isKindOfClass:[NSString class]] &&
            [(NSString *)v isEqualToString:(NSString *)cur]) return (NSInteger)i;
    }
    return NSNotFound;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.titles.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"cacdipick";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
    cell.textLabel.text = indexPath.row < (NSInteger)self.titles.count ? self.titles[indexPath.row] : @"";
    cell.textLabel.font = [UIFont systemFontOfSize:16];
    cell.textLabel.textColor = [UIColor labelColor];
    cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    NSInteger cur = [self rowForCurrentValue];
    cell.accessoryType = (cur == indexPath.row) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.tintColor = [UIColor systemIndigoColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray *vals = [self activeValues];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)vals.count) return;
    id val = vals[indexPath.row];
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)self.prefKey,
                                 (__bridge CFPropertyListRef)(val ?: @0),
                                 CFSTR("com.zhuifeng.dateinfo"));
        CFPreferencesAppSynchronize(CFSTR("com.zhuifeng.dateinfo"));
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.zhuifeng.dateinfo/Changed"), NULL, NULL, true);
    } @catch (NSException *e) {}
    [self.navigationController popViewControllerAnimated:YES];
}
@end

/// 0.9.385：注入条目的统一读写目标。第三方 DIRootListController 没有可靠的
/// read/setPreferenceValue 实现（文本、选项都写不进去），这里自己读写 dateinfo 域。
@interface CACDIPrefTarget : NSObject
@property (nonatomic, weak) UIViewController *host;
@property (nonatomic, weak) PSSpecifier *lastChoiceSpec;
+ (instancetype)shared;
- (id)readPreferenceValue:(PSSpecifier *)specifier;
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier;
- (void)pickOption;
- (void)pickOption:(PSSpecifier *)specifier;
@end

@implementation CACDIPrefTarget
+ (instancetype)shared {
    static CACDIPrefTarget *t = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [[CACDIPrefTarget alloc] init]; });
    return t;
}
- (id)readPreferenceValue:(PSSpecifier *)specifier {
    // 记住最近一次被读取的「选项」条目：Preferences 某些版本调 action 时不带 specifier 参数
    if ([[specifier propertyForKey:@"cacTitles"] isKindOfClass:[NSArray class]])
        self.lastChoiceSpec = specifier;
    NSString *key = [specifier propertyForKey:@"key"];
    if (![key isKindOfClass:[NSString class]] || key.length == 0) return nil;
    CFPreferencesAppSynchronize(CFSTR("com.zhuifeng.dateinfo"));
    id v = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                           CFSTR("com.zhuifeng.dateinfo"));
    if (v == nil) v = [specifier propertyForKey:@"default"];
    return v ?: @0;
}
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (![key isKindOfClass:[NSString class]] || key.length == 0) return;
    if (value == nil) value = @"";
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)value,
                                 CFSTR("com.zhuifeng.dateinfo"));
        CFPreferencesAppSynchronize(CFSTR("com.zhuifeng.dateinfo"));
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.zhuifeng.dateinfo/Changed"), NULL, NULL, true);
    } @catch (NSException *e) {}
}
- (void)pickOption { [self pickOption:self.lastChoiceSpec]; }
- (void)pickOption:(PSSpecifier *)specifier {
    if (![specifier isKindOfClass:[PSSpecifier class]]) specifier = self.lastChoiceSpec;
    if (![specifier isKindOfClass:[PSSpecifier class]]) return;
    NSString *key = [specifier propertyForKey:@"key"];
    NSArray *titles = [specifier propertyForKey:@"cacTitles"];
    NSArray *values = [specifier propertyForKey:@"cacValues"];
    if (![titles isKindOfClass:[NSArray class]] || titles.count == 0) return;
    CACDIPickController *vc = [[CACDIPickController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    vc.prefKey = key;
    NSString *label = [specifier propertyForKey:@"label"];
    if (![label isKindOfClass:[NSString class]] || label.length == 0) {
        @try { label = [specifier valueForKey:@"name"]; } @catch (NSException *e) { label = nil; }
    }
    vc.pageTitle = label;
    vc.titles = titles;
    vc.values = [values isKindOfClass:[NSArray class]] ? values : nil;
    vc.footerNote = [specifier propertyForKey:@"footerText"];
    UIViewController *from = self.host;
    if (!from) {
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                if (w.isKeyWindow) { from = w.rootViewController; break; }
            }
            if (from) break;
        }
    }
    UINavigationController *nav = from.navigationController;
    if (nav) { [nav pushViewController:vc animated:YES]; return; }
    if (from) {
        UINavigationController *wrap = [[UINavigationController alloc] initWithRootViewController:vc];
        [from presentViewController:wrap animated:YES completion:nil];
    }
}
@end

static Class CACDateInfoHostClass(void) {
    static Class host = Nil;
    static dispatch_once_t once;
    Class base = CACDateInfoRootClass();
    if (!base) return Nil;
    dispatch_once(&once, ^{
        NSBundle *b = CACDateInfoBundle();
        Class c = objc_allocateClassPair(base, "CACDateInfoHostController", 0);
        if (!c) { CACDILog(@"objc_allocateClassPair 失败（可能已注册）"); host = base; return; }
        class_addMethod(c, @selector(bundle),
                        imp_implementationWithBlock(^NSBundle *(id _self) { return b; }), "@@:");
        class_addMethod(c, @selector(plistName),
                        imp_implementationWithBlock(^NSString *(id _self) { return @"Root"; }), "@@:");

        // ★ 0.9.388：PSButtonCell 的 action 在 Preferences 里经常不派发（「充电动画」「上岛触发方式」
        //   点了没反应），在 didSelectRow 里直接兜底：带 cacTitles 的条目一律打开自建单选列表。
        Method dm = class_getInstanceMethod(base, @selector(tableView:didSelectRowAtIndexPath:));
        IMP origDid = dm ? method_getImplementation(dm) : NULL;
        class_addMethod(c, @selector(tableView:didSelectRowAtIndexPath:),
            imp_implementationWithBlock(^(id _self, UITableView *tv, NSIndexPath *ip) {
                @try { [[_self view] endEditing:YES]; } @catch (NSException *e) {}
                PSSpecifier *sp = nil;
                @try { sp = [_self specifierAtIndexPath:ip]; } @catch (NSException *e) { sp = nil; }
                if ([sp isKindOfClass:[PSSpecifier class]]) {
                    id titles = [sp propertyForKey:@"cacTitles"];
                    NSString *act = nil;
                    @try { act = [sp propertyForKey:@"action"]; } @catch (NSException *e) { act = nil; }
                    BOOL isChoice = ([titles isKindOfClass:[NSArray class]] && [(NSArray *)titles count] > 0) ||
                                    ([act isKindOfClass:[NSString class]] && [act isEqualToString:@"pickOption"]);
                    if (isChoice) {
                        @try { [tv deselectRowAtIndexPath:ip animated:YES]; } @catch (NSException *e) {}
                        [[CACDIPrefTarget shared] pickOption:sp];
                        return;
                    }
                }
                if (origDid) {
                    ((void (*)(id, SEL, UITableView *, NSIndexPath *))origDid)(_self, @selector(tableView:didSelectRowAtIndexPath:), tv, ip);
                }
            }), "v@:@@");

        // specifiers 必须包一层：base 的实现负责读 Root.plist，我们在结果里插自己的条目。
        Method sm = class_getInstanceMethod(base, @selector(specifiers));
        IMP origSpecs = sm ? method_getImplementation(sm) : NULL;
        if (origSpecs) {
            class_addMethod(c, @selector(specifiers),
                imp_implementationWithBlock(^NSArray *(id _self) {
                    NSArray *loaded = ((NSArray *(*)(id, SEL))origSpecs)(_self, @selector(specifiers));
                    // 同一份原始 specifiers 必须返回同一个数组对象，否则表格 reload 会错乱
                    static NSArray *sLastLoaded = nil;
                    static NSMutableArray *sInjected = nil;
                    if (sLastLoaded == loaded && sInjected) return sInjected;

                    NSMutableArray *list = [loaded isKindOfClass:[NSArray class]]
                        ? [loaded mutableCopy] : [NSMutableArray array];

                    // 已注入过就原样返回（PSListController 可能多次调 specifiers）
                    for (PSSpecifier *ex in list) {
                        if ([[ex propertyForKey:@"key"] isEqual:@"CACBubbleIslandEnabled"]) {
                            sLastLoaded = loaded;
                            sInjected = list;
                            return list;
                        }
                    }

                    NSMutableArray *clean = [NSMutableArray array];
                    NSInteger ins = NSNotFound;
                    for (PSSpecifier *sp in list) {
                        if (![sp isKindOfClass:[PSSpecifier class]]) { [clean addObject:sp]; continue; }
                        NSString *lb = [sp propertyForKey:@"label"];
                        NSString *pk = [sp propertyForKey:@"key"];
                        // 0.9.381：纪念日整组从快捷时间胶囊移出。
                        // 第三方 Root.plist 里同时有开关、管理链接和「纪念日弹窗」设置，
                        // 不能只过滤其中一个链接，否则页面底部仍会残留半组入口。
                        BOOL anniversaryLabel = ([lb isKindOfClass:[NSString class]] &&
                            ([lb rangeOfString:@"纪念日"].location != NSNotFound ||
                             [lb rangeOfString:@"考试"].location != NSNotFound));
                        BOOL anniversaryKey = ([pk isKindOfClass:[NSString class]] &&
                            ([pk isEqualToString:@"CACHolidayCustomEnabled"] ||
                             [pk isEqualToString:@"CACPopupTheme"] ||
                             [pk isEqualToString:@"CACPopupBgMode"] ||
                             [pk isEqualToString:@"CACPopupBgColor"] ||
                             [pk isEqualToString:@"CACPopupBgImage"] ||
                             [pk isEqualToString:@"CACSnoozeMinutes"] ||
                             [pk isEqualToString:@"CACPopupShowNote"]));
                        if (anniversaryLabel || anniversaryKey) continue;
                        [clean addObject:sp];
                        if ([lb isKindOfClass:[NSString class]] && [lb isEqualToString:@"上岛适配"]) {
                            ins = clean.count;
                        }
                    }

                    CACDIPrefTarget *tgt = [CACDIPrefTarget shared];
                    tgt.host = (UIViewController *)_self;
                    NSArray *groupItems = @[
                        [PSSpecifier groupSpecifierWithName:@"上岛显示"],
                        CACDIIntroSwitch(tgt, @"胶囊气泡上岛（居中）", @"CACBubbleIslandEnabled", NO,
                                         @"开启后气泡居中显示在灵动岛下方，箭头指向岛中心。"),
                        CACDIIntroChoice(tgt, @"上岛触发方式", @"CACBubbleTapMode",
                                         @[@"单击显示", @"双击显示"], @[@0, @1],
                                         @"点这里选择气泡的触发方式：单击显示 / 双击显示。"),
                        // 0.9.379 个性名称：开关 + 输入，显示在时间卡片顶部
                        [PSSpecifier groupSpecifierWithName:@"个性名称"],
                        CACDIIntroSwitch(tgt, @"显示个性名称", @"CACNicknameEnabled", NO,
                                         @"开启后在时间卡片顶部展示你填写的个性名称；关闭后顶部自动收起，其他内容向上排列。"),
                        CACDIIntroText(tgt, @"个性名称", @"CACNicknameText",
                                       @"例如：航哥的时光", @"点一下直接修改文字；填写后请打开「显示个性名称」开关。"),
                        // 0.9.380 充电信息：只在充电时显示，曲线换成小动画
                        [PSSpecifier groupSpecifierWithName:@"充电信息"],
                        CACDIIntroSwitch(tgt, @"显示充电信息", @"CACChargeInfoEnabled", YES,
                                         @"仅在正在充电时显示：充电中（功率/电流）、预计充满时间与充电动画。"),
                        CACDIIntroChoice(tgt, @"充电动画", @"CACChargeAnimStyle",
                                         @[@"闪电跳动", @"电池充能", @"流光穿梭", @"能量波纹", @"星光闪烁",
                                           @"彩虹脉冲", @"能量漩涡", @"心跳脉冲", @"均衡律动", @"星轨环绕"],
                                         @[@0, @1, @2, @3, @4, @5, @6, @7, @8, @9],
                                         @"点这里可以选择 10 种充电动画效果。"),
                        // 0.9.379 万年历：点时间弹完整万年历
                        [PSSpecifier groupSpecifierWithName:@"万年历"],
                        CACDIIntroSwitch(tgt, @"点击时间弹万年历", @"CACCalendarEnabled", YES,
                                         @"开启后点击时间卡片上的日期或时间，弹出完整版万年历（公历/农历/黄历宜忌）。"),
                        CACDIIntroTextDef(tgt, @"万年历网址", @"CACCalendarWebURL",
                                          @"https://mobile.51wnl-cq.com/huangli_tab_h5/",
                                          @"https://mobile.51wnl-cq.com/huangli_tab_h5/",
                                          @"点击时间弹出的万年历将打开此网址；默认 https://mobile.51wnl-cq.com/huangli_tab_h5/ ，可修改为其他万年历网址（支持 {date} 占位，替换为所选日期 yyyy-MM-dd）。留空恢复默认。"),
                    ];
                    if (ins == NSNotFound) ins = clean.count;
                    [clean insertObjects:groupItems
                               atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(ins, groupItems.count)]];

                    // 0.9.384：过滤后的数组必须写回 _specifiers，否则表格仍按第三方
                    // 原始 plist 渲染，纪念日两个菜单看起来「没移除」。
                    @try { [_self setValue:clean forKey:@"specifiers"]; } @catch (NSException *e2) {}
                    CACDILog(@"已注入上岛/触发/充电/万年历条目 count=%lu", (unsigned long)clean.count);
                    sLastLoaded = loaded;
                    sInjected = clean;
                    return clean;
                }), "@@:");
        }
        objc_registerClassPair(c);
        host = c;
    });
    return host ?: base;
}

static void CACDIAlert(UIViewController *host, NSString *title, NSString *msg) {
    @try {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:title
                                                                  message:msg
                                                           preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
        [host presentViewController:ac animated:YES completion:nil];
    } @catch (NSException *e) {}
}

#pragma mark - 状态栏和图标（v0.9.119 聚合页）

extern void CACHolidayPresentManager(UIViewController *from);

@interface CACStatusBarHome : CACBaseListController
@end

@implementation CACStatusBarHome
- (NSString *)cacPlistName { return @"CACStatusBarHome"; }

- (void)viewDidLoad {
    @try { [super viewDidLoad]; } @catch (NSException *e) {}
    // 提前把 bundle 预热，点进去就能立刻出内容（也方便日志里看加载结果）
    CACDateInfoBundle();
}

/// 入口：自己 load、自己 push
- (void)cacOpenDateInfoPage {
    Class cls = CACDateInfoHostClass();
    if (!cls) {
        CACDILog(@"DIRootListController 解析失败，bundle=%@", CACDateInfoBundle());
        CACDIAlert(self, @"胶囊设置打不开", @"没找到 DateInfoPrefs.bundle 或其控制器类，请重装插件后再试。");
        return;
    }

    id vc = nil;
    @try { vc = [[cls alloc] init]; }
    @catch (NSException *e) { CACDILog(@"alloc/init 异常：%@", e); }
    if (!vc) {
        CACDIAlert(self, @"胶囊设置打不开", @"控制器创建失败，详情见 cac_dateinfo.log。");
        return;
    }

    @try { [vc setTitle:@"快捷时间胶囊"]; } @catch (NSException *e) {}
    @try { [vc loadViewIfNeeded]; } @catch (NSException *e) { CACDILog(@"loadView 异常：%@", e); }

    @try {
        NSArray *sps = nil;
        if ([vc respondsToSelector:@selector(specifiers)]) sps = [vc performSelector:@selector(specifiers)];
        CACDILog(@"push %@ specifiers=%lu", NSStringFromClass([vc class]), (unsigned long)sps.count);
    } @catch (NSException *e) { CACDILog(@"取 specifiers 异常：%@", e); }

    @try { [self.navigationController pushViewController:vc animated:YES]; }
    @catch (NSException *e) {
        CACDILog(@"push 异常：%@", e);
        CACDIAlert(self, @"胶囊设置打不开", @"页面跳转失败，详情见 cac_dateinfo.log。");
    }
}

/// 0.9.380：纪念日开关虽然放在本页，但数据域仍是 DateInfo，气泡也读这个域。
- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if ([key isKindOfClass:[NSString class]] && [key isEqualToString:@"CACHolidayCustomEnabled"]) {
        CFPreferencesAppSynchronize(CFSTR("com.zhuifeng.dateinfo"));
        id v = (__bridge_transfer id)CFPreferencesCopyAppValue(
            (__bridge CFStringRef)key, CFSTR("com.zhuifeng.dateinfo"));
        return v ?: @YES;
    }
    return [super readPreferenceValue:specifier];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if ([key isKindOfClass:[NSString class]] && [key isEqualToString:@"CACHolidayCustomEnabled"]) {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)(value ?: @YES),
                                 CFSTR("com.zhuifeng.dateinfo"));
        CFPreferencesAppSynchronize(CFSTR("com.zhuifeng.dateinfo"));
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.zhuifeng.dateinfo/Changed"),
                                             NULL, NULL, true);
        return;
    }
    [super setPreferenceValue:value specifier:specifier];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    PSSpecifier *sp = nil;
    @try { sp = [self specifierAtIndexPath:indexPath]; } @catch (NSException *e) { sp = nil; }
    NSString *label = nil;
    @try { label = [sp propertyForKey:@"label"]; } @catch (NSException *e) { label = nil; }
    if ([label isKindOfClass:[NSString class]] && [label isEqualToString:@"快捷时间胶囊"]) {
        @try { [tableView deselectRowAtIndexPath:indexPath animated:YES]; } @catch (NSException *e) {}
        [self cacOpenDateInfoPage];
        return;
    }
    if ([label isKindOfClass:[NSString class]] && [label isEqualToString:@"纪念日卡片"]) {
        @try { [tableView deselectRowAtIndexPath:indexPath animated:YES]; } @catch (NSException *e) {}
        // 0.9.383：不再 push PSListController 壳页（其空 specifiers 会触发
        // prepareSpecifiersMetadata 异常导致设置闪退），直接以 sheet 弹出管理页。
        CACHolidayPresentManager(self);
        return;
    }
    @try { [super tableView:tableView didSelectRowAtIndexPath:indexPath]; } @catch (NSException *e) {}
}
@end

#pragma mark - 其他增强设置（v0.9.119）

@interface CACExtras : CACBaseListController
@end

@implementation CACExtras
- (NSString *)cacPlistName { return @"CACExtras"; }
@end

#pragma mark - 振动设置（v0.9.120：之前只有 plist、没有控制器，页面整片空白）

@interface CACVibration : CACBaseListController
@end

@implementation CACVibration
- (NSString *)cacPlistName { return @"CACVibration"; }
@end

#pragma mark - 通话录音设置（v0.9.120）

#pragma mark - v0.9.185 录音列表（选择 / 全选 / 批量分享·删除 / 底部播放条）

/// 录音可能落在新 / 旧两个目录，按名字找回真实绝对路径
static NSString *CACRecAbsPath(NSString *name) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *d in CACRecordDirs()) {
        NSString *p = [d stringByAppendingPathComponent:name];
        if ([fm fileExistsAtPath:p]) return p;
    }
    return [CACRecordDir stringByAppendingPathComponent:name];
}

static NSString *CACRecDateText(NSDate *d) {
    static NSDateFormatter *df = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    });
    return d ? [df stringFromDate:d] : @"-";
}

static NSString *CACRecSizeText(unsigned long long b) {
    if (b >= 1024ULL * 1024ULL) return [NSString stringWithFormat:@"%.2fMB", b / 1024.0 / 1024.0];
    return [NSString stringWithFormat:@"%.2fKB", b / 1024.0];
}

/// `呼出-杨磊_20261121-223454.m4a` → {title, date, size, outgoing, hasDir}
static NSDictionary *CACRecItem(NSString *name) {
    NSString *path = CACRecAbsPath(name);
    NSDictionary *p = CACRNParse(name);
    NSString *stamp = p[@"stamp"] ?: @"";
    BOOL full = [p[@"isFull"] boolValue];
    NSString *card = p[@"card"] ?: @"电话";
    NSString *dir = p[@"dir"] ?: @"";
    NSString *contact = p[@"contact"] ?: @"未知号码";
    NSString *phone = p[@"phone"] ?: @"";
    if ([phone isEqualToString:@"无号码"] || [phone isEqualToString:@"未知"]) phone = @"";
    if (!contact.length) contact = @"未知号码";
    contact = CACRNResolveContact(contact, phone);      // ★ v0.9.298 通讯录补名

    // ★ v0.9.296：标题与文件名同构 —— 联系人，号码不同时补在后面
    NSString *title = contact;
    if (full && phone.length && ![phone isEqualToString:contact])
        title = [NSString stringWithFormat:@"%@-%@", contact, phone];

    NSDate *date = nil;
    if (stamp.length >= 15) {
        static NSDateFormatter *raw = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            raw = [[NSDateFormatter alloc] init];
            raw.dateFormat = @"yyyyMMdd-HHmmss";
        });
        date = [raw dateFromString:stamp];
    }
    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    if (!date) date = attr[NSFileModificationDate];
    unsigned long long size = [attr[NSFileSize] unsignedLongLongValue];
    if (!title.length) title = @"未知号码";

    return @{ @"name": name, @"path": path, @"title": title,
              @"card": card, @"contact": contact, @"phone": phone, @"isFull": @(full),
              @"date": date ?: [NSDate date], @"size": @(size),
              @"outgoing": @([dir isEqualToString:@"去电"]), @"hasDir": @(dir.length > 0) };
}

#pragma mark 行

@interface CACRecCell : UITableViewCell
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UIImageView *checkView;
@property (nonatomic, strong) UILabel *titleLab;
@property (nonatomic, strong) UILabel *subLab;
@property (nonatomic, assign) BOOL selecting;
@property (nonatomic, assign) BOOL picked;
@end

@implementation CACRecCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_iconView];

        _checkView = [[UIImageView alloc] init];
        _checkView.contentMode = UIViewContentModeScaleAspectFit;
        _checkView.hidden = YES;
        [self.contentView addSubview:_checkView];

        _titleLab = [[UILabel alloc] init];
        _titleLab.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        _titleLab.textColor = [UIColor labelColor];
        _titleLab.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_titleLab];

        _subLab = [[UILabel alloc] init];
        _subLab.font = [UIFont systemFontOfSize:11];
        _subLab.textColor = [UIColor secondaryLabelColor];
        _subLab.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_subLab];
    }
    return self;
}

- (void)setSelecting:(BOOL)selecting {
    _selecting = selecting;
    _checkView.hidden = !selecting;
    [self setNeedsLayout];
}

- (void)setPicked:(BOOL)picked {
    _picked = picked;
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *cfg =
            [UIImageSymbolConfiguration configurationWithPointSize:21 weight:UIImageSymbolWeightMedium];
        _checkView.image = [UIImage systemImageNamed:(picked ? @"checkmark.circle.fill" : @"circle")
                                   withConfiguration:cfg];
        _checkView.tintColor = picked ? [UIColor systemBlueColor] : [UIColor tertiaryLabelColor];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h  = CGRectGetHeight(self.contentView.bounds);
    CGFloat w  = CGRectGetWidth(self.contentView.bounds);
    CGFloat ix = _selecting ? 44.0 : 15.0;

    _checkView.frame = CGRectMake(12, (h - 24) / 2.0, 24, 24);
    _iconView.frame  = CGRectMake(ix, (h - 26) / 2.0, 26, 26);
    CGFloat tx = ix + 26 + 10;
    _titleLab.frame = CGRectMake(tx, 9, MAX(40, w - tx - 14), 21);
    _subLab.frame   = CGRectMake(tx, 30, MAX(40, w - tx - 14), 16);
}

@end

#pragma mark 列表

@interface CACRecordListController : UIViewController <UITableViewDataSource, UITableViewDelegate,
                                                      AVAudioPlayerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<NSDictionary *> *items;
@property (nonatomic, strong) NSMutableSet<NSString *> *picked;
@property (nonatomic, assign) BOOL selecting;
@property (nonatomic, strong) UIBarButtonItem *allItem;

@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, copy)   NSString *playingPath;
@property (nonatomic, strong) NSTimer *tick;
@property (nonatomic, assign) BOOL scrubbing;

@property (nonatomic, strong) UIView *bar;
@property (nonatomic, strong) UILabel *barTitle;
@property (nonatomic, strong) UILabel *barTime;
@property (nonatomic, strong) UIButton *barPlay;
@property (nonatomic, strong) UISlider *barSlider;
@property (nonatomic, strong) UIToolbar *bottomBar;
- (void)cacReload;
@end

/// ★ v0.9.203：daemon 真删完 / 移进 .Trash 后会发 recdone，
/// 列表收到就重扫 —— 用户不用退出重进才能看到删除结果。
static void CACRecListDone(CFNotificationCenterRef c, void *obs, CFStringRef name,
                           const void *obj, CFDictionaryRef info) {
    CACRecordListController *vc = (__bridge CACRecordListController *)obs;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [vc cacReload]; } @catch (NSException *e) {}
    });
}

@implementation CACRecordListController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"录音文件";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.picked = [NSMutableSet set];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 58;
    [self.view addSubview:self.tableView];

    [self cacBuildBar];
    [self cacBuildBottomBar];
    [self cacSetSelecting:NO];
    // ★ v0.9.203：daemon 删完立刻重扫
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)(self), CACRecListDone,
                                    CFSTR("com.dev.callassiststatusbar.recdone"), NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    [self cacReload];

    // 弹窗进来时没有返回按钮，给个关闭（push 进来就不用）
    if (self.navigationController.presentingViewController || self.presentingViewController) {
        self.navigationItem.leftBarButtonItem =
            [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                          target:self action:@selector(cacDone)];
    }
}

- (void)dealloc {
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                       (__bridge const void *)(self), NULL, NULL);
    [self.tick invalidate];
}

- (void)cacDone {
    [self cacStop];
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = CGRectGetWidth(self.view.bounds);
    CGFloat h = CGRectGetHeight(self.view.bounds);
    CGFloat bottom = self.view.safeAreaInsets.bottom;
    self.bar.frame = CGRectMake(0, h - 84 - bottom, w, 84 + bottom);
    self.bottomBar.frame = CGRectMake(0, h - 49 - bottom, w, 49 + bottom);
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 96 + bottom, 0);
    [self cacLayoutBar];
}

- (void)cacReload {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:CACRecordDir withIntermediateDirectories:YES attributes:nil error:NULL];

    NSMutableArray *names = [NSMutableArray array];
    for (NSString *d in CACRecordDirs()) {
        NSArray *all = [fm contentsOfDirectoryAtPath:d error:NULL] ?: @[];
        for (NSString *f in all) {
            // 0.9.385：与「查看录音文件 / 分享」保持一致，m4a/mp3/wav 都列出
            NSString *ext = [f pathExtension].lowercaseString;
            if (([ext isEqualToString:@"m4a"] || [ext isEqualToString:@"mp3"] ||
                 [ext isEqualToString:@"wav"]) && ![names containsObject:f])
                [names addObject:f];
        }
    }
    NSMutableArray *items = [NSMutableArray array];
    for (NSString *n in names) [items addObject:CACRecItem(n)];
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"date"] compare:a[@"date"]];
    }];
    self.items = items;

    // 已删掉的条目从选中集合里剔除
    NSMutableSet *alive = [NSMutableSet set];
    for (NSDictionary *d in items) [alive addObject:d[@"path"]];
    [self.picked intersectSet:alive];

    self.title = [NSString stringWithFormat:@"录音文件（%lu 条）", (unsigned long)items.count];
    [self.tableView reloadData];
    [self cacRefreshBar];
}

#pragma mark 选择模式

- (void)cacSetSelecting:(BOOL)selecting {
    self.selecting = selecting;
    if (!selecting) [self.picked removeAllObjects];

    if (selecting) {
        UIBarButtonItem *done =
            [[UIBarButtonItem alloc] initWithTitle:@"完成" style:UIBarButtonItemStyleDone
                                            target:self action:@selector(cacExitSelect)];
        self.allItem =
            [[UIBarButtonItem alloc] initWithTitle:@"全选" style:UIBarButtonItemStylePlain
                                            target:self action:@selector(cacToggleAll)];
        self.navigationItem.rightBarButtonItems = @[ done, self.allItem ];
        self.bottomBar.hidden = NO;
        [self.view bringSubviewToFront:self.bottomBar];
        self.bar.hidden = YES;
        [self cacStop];
    } else {
        self.allItem = nil;
        self.navigationItem.rightBarButtonItems =
            @[ [[UIBarButtonItem alloc] initWithTitle:@"选择" style:UIBarButtonItemStylePlain
                                               target:self action:@selector(cacEnterSelect)] ];
        self.bottomBar.hidden = YES;
        self.bar.hidden = NO;
    }
    [self.tableView reloadData];
}

- (void)cacEnterSelect { [self cacSetSelecting:YES]; }
- (void)cacExitSelect  { [self cacSetSelecting:NO]; }

- (void)cacToggleAll {
    BOOL all = (self.items.count > 0 && self.picked.count == self.items.count);
    [self.picked removeAllObjects];
    if (!all) for (NSDictionary *d in self.items) [self.picked addObject:d[@"path"]];
    self.allItem.title = all ? @"全选" : @"取消全选";
    [self.tableView reloadData];
}

#pragma mark 底部条

- (void)cacBuildBottomBar {
    self.bottomBar = [[UIToolbar alloc] initWithFrame:CGRectZero];
    self.bottomBar.hidden = YES;
    UIBarButtonItem *del =
        [[UIBarButtonItem alloc] initWithTitle:@"删除" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(cacDeletePicked)];
    UIBarButtonItem *flex =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace
                                                      target:nil action:nil];
    UIBarButtonItem *share =
        [[UIBarButtonItem alloc] initWithTitle:@"分享" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(cacSharePicked)];
    self.bottomBar.items = @[ del, flex, share ];
    self.bottomBar.tintColor = [UIColor systemBlueColor];
    [self.view addSubview:self.bottomBar];
}

- (void)cacBuildBar {
    self.bar = [[UIView alloc] initWithFrame:CGRectZero];
    self.bar.backgroundColor = [UIColor systemBackgroundColor];

    UIView *line = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 1, 0.5)];
    line.backgroundColor = [UIColor separatorColor];
    line.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.bar addSubview:line];

    self.barTitle = [[UILabel alloc] init];
    self.barTitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.barTitle.text = @"未播放录音";
    [self.bar addSubview:self.barTitle];

    self.barTime = [[UILabel alloc] init];
    self.barTime.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightRegular];
    self.barTime.textColor = [UIColor secondaryLabelColor];
    self.barTime.text = @"0:00 / 0:00 - 0.00MB";
    [self.bar addSubview:self.barTime];

    self.barSlider = [[UISlider alloc] init];
    self.barSlider.minimumTrackTintColor = [UIColor systemBlueColor];
    [self.barSlider addTarget:self action:@selector(cacSliderDown) forControlEvents:UIControlEventTouchDown];
    [self.barSlider addTarget:self action:@selector(cacSliderChanged) forControlEvents:UIControlEventValueChanged];
    [self.barSlider addTarget:self action:@selector(cacSliderUp)
             forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside |
                              UIControlEventTouchCancel];
    [self.bar addSubview:self.barSlider];

    self.barPlay = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.barPlay setImage:[UIImage systemImageNamed:@"play.circle.fill"] forState:UIControlStateNormal];
    self.barPlay.tintColor = [UIColor labelColor];
    [self.barPlay addTarget:self action:@selector(cacBarPlayTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.bar addSubview:self.barPlay];

    [self.view addSubview:self.bar];
}

- (void)cacLayoutBar {
    CGFloat w = CGRectGetWidth(self.bar.bounds);
    self.barTitle.frame = CGRectMake(16, 8, w - 90, 20);
    self.barTime.frame  = CGRectMake(16, 28, w - 90, 14);
    self.barPlay.frame  = CGRectMake(w - 58, 10, 40, 40);
    self.barSlider.frame = CGRectMake(14, 54, w - 28, 24);
}

- (void)cacRefreshBar {
    if (!self.playingPath) {
        self.barTitle.text = @"未播放录音";
        self.barTime.text = @"0:00 / 0:00 - 0.00MB";
        self.barSlider.value = 0;
        [self.barPlay setImage:[UIImage systemImageNamed:@"play.circle.fill"] forState:UIControlStateNormal];
        return;
    }
    NSDictionary *d = nil;
    for (NSDictionary *it in self.items)
        if ([it[@"path"] isEqualToString:self.playingPath]) { d = it; break; }

    double cur = self.player ? self.player.currentTime : 0;
    double dur = self.player ? self.player.duration : 0;
    self.barTitle.text = d[@"title"] ?: @"录音";
    self.barTime.text = [NSString stringWithFormat:@"%d:%02d / %d:%02d - %@",
                         (int)cur / 60, (int)cur % 60, (int)dur / 60, (int)dur % 60,
                         CACRecSizeText([d[@"size"] unsignedLongLongValue])];
    if (!self.scrubbing) {
        self.barSlider.maximumValue = MAX(0.1, (float)dur);
        self.barSlider.value = (float)cur;
    }
    BOOL playing = self.player.isPlaying;
    [self.barPlay setImage:[UIImage systemImageNamed:(playing ? @"pause.circle.fill" : @"play.circle.fill")]
                  forState:UIControlStateNormal];
}

- (void)cacSliderDown { self.scrubbing = YES; }
- (void)cacSliderChanged {
    if (self.player) self.player.currentTime = self.barSlider.value;
    [self cacRefreshBar];
}
- (void)cacSliderUp { self.scrubbing = NO; }

- (void)cacBarPlayTapped {
    if (!self.playingPath) {
        NSDictionary *first = self.items.firstObject;
        if (first) [self cacPlayItem:first];
        return;
    }
    if (self.player.isPlaying) {
        [self.player pause];
        [self.tick invalidate]; self.tick = nil;
    } else {
        if (self.player.currentTime >= self.player.duration - 0.05) self.player.currentTime = 0;
        [self.player play];
        [self cacStartTick];
    }
    [self cacRefreshBar];
}

- (void)cacStartTick {
    [self.tick invalidate];
    __weak typeof(self) weakSelf = self;
    self.tick = [NSTimer scheduledTimerWithTimeInterval:0.2 repeats:YES block:^(NSTimer *t) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s) { [t invalidate]; return; }
        if (!s.player.isPlaying) { [t invalidate]; s.tick = nil; }
        [s cacRefreshBar];
    }];
}

#pragma mark 播放

- (void)cacPlayItem:(NSDictionary *)d {
    NSString *path = d[@"path"];
    if ([path isEqualToString:self.playingPath] && self.player) {
        if (self.player.isPlaying) { [self.player pause]; [self.tick invalidate]; self.tick = nil; }
        else {
            if (self.player.currentTime >= self.player.duration - 0.05) self.player.currentTime = 0;
            [self.player play];
            [self cacStartTick];
        }
        [self cacRefreshBar];
        return;
    }
    [self cacStop];
    NSError *err = nil;
    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]
                                                             error:&err];
    if (!p) return;
    p.delegate = self;
    @try {
        AVAudioSession *sess = [AVAudioSession sharedInstance];
        [sess setCategory:AVAudioSessionCategoryPlayback error:NULL];
        [sess setActive:YES error:NULL];
    } @catch (NSException *e) {}
    if ([p play]) {
        self.player = p;
        self.playingPath = path;
        [self cacStartTick];
        [self cacRefreshBar];
    }
}

- (void)cacStop {
    [self.tick invalidate]; self.tick = nil;
    @try { if (self.player.isPlaying) [self.player stop]; } @catch (NSException *e) {}
    self.player = nil;
    self.playingPath = nil;
    @try {
        [[AVAudioSession sharedInstance] setActive:NO
                                      withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                            error:NULL];
    } @catch (NSException *e) {}
    [self cacRefreshBar];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    (void)player; (void)flag;
    [self.tick invalidate]; self.tick = nil;
    if (self.player) self.player.currentTime = 0;
    [self cacRefreshBar];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self cacStop];
}

#pragma mark 数据源

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"CACRecCell";
    CACRecCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[CACRecCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];

    NSDictionary *d = self.items[(NSUInteger)ip.row];
    BOOL outgoing = [d[@"outgoing"] boolValue];

    NSString *card = d[@"card"];
    if ([d[@"isFull"] boolValue] && card.length) {
        // ★ v0.9.296：与文件名一致 —— 主号-去电-张三-13800138000
        cell.titleLab.text = [NSString stringWithFormat:@"%@-%@-%@",
                              card, outgoing ? @"去电" : @"来电", d[@"title"]];
    } else if ([d[@"hasDir"] boolValue]) {
        cell.titleLab.text = [NSString stringWithFormat:@"%@-%@",
                              outgoing ? @"呼出" : @"呼入", d[@"title"]];
    } else {
        cell.titleLab.text = d[@"title"];
    }
    cell.subLab.text = [NSString stringWithFormat:@"日期:%@ 大小:%@",
                        CACRecDateText(d[@"date"]),
                        CACRecSizeText([d[@"size"] unsignedLongLongValue])];

    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *cfg =
            [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightBold];
        cell.iconView.image = [UIImage systemImageNamed:(outgoing ? @"arrow.up.right" : @"arrow.down.left")
                                      withConfiguration:cfg];
        cell.iconView.tintColor = outgoing ? [UIColor systemGreenColor] : [UIColor systemBlueColor];
    }

    cell.selecting = self.selecting;
    cell.picked = [self.picked containsObject:d[@"path"]];
    cell.accessoryType = UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.row >= (NSInteger)self.items.count) return;
    NSDictionary *d = self.items[(NSUInteger)ip.row];

    if (self.selecting) {
        if ([self.picked containsObject:d[@"path"]]) [self.picked removeObject:d[@"path"]];
        else [self.picked addObject:d[@"path"]];
        self.allItem.title = (self.items.count > 0 && self.picked.count == self.items.count)
                             ? @"取消全选" : @"全选";
        [tv reloadRowsAtIndexPaths:@[ ip ] withRowAnimation:UITableViewRowAnimationNone];
        return;
    }
    [self cacPlayItem:d];
}

#pragma mark 左滑

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (self.selecting) return nil;
    if (ip.row >= (NSInteger)self.items.count) return nil;
    NSDictionary *d = self.items[(NSUInteger)ip.row];

    UIContextualAction *share =
        [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                title:@"分享"
                                              handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        [self cacShareItems:@[ d ] source:v];
        done(YES);
    }];
    share.backgroundColor = [UIColor systemGreenColor];

    UIContextualAction *del =
        [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                title:@"删除"
                                              handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        [self cacTrashItems:@[ d ]];
        done(YES);
    }];
    del.backgroundColor = [UIColor systemRedColor];

    return [UISwipeActionsConfiguration configurationWithActions:@[ del, share ]];
}

#pragma mark 批量操作

- (NSArray<NSDictionary *> *)cacPickedItems {
    NSMutableArray *a = [NSMutableArray array];
    for (NSDictionary *d in self.items)
        if ([self.picked containsObject:d[@"path"]]) [a addObject:d];
    return a;
}

- (void)cacDeletePicked {
    NSArray *sel = [self cacPickedItems];
    if (!sel.count) return;
    [self cacTrashItems:sel];
    [self cacSetSelecting:NO];
}

/// 删除不是真删：交给 daemon 挪进 `.Trash`，误删还能捞
- (void)cacTrashItems:(NSArray<NSDictionary *> *)items {
    NSMutableSet<NSString *> *paths = [NSMutableSet set];
    for (NSDictionary *d in items) {
        if ([d[@"path"] isEqualToString:self.playingPath]) [self cacStop];
        if ([d[@"path"] isKindOfClass:[NSString class]]) {
            [paths addObject:d[@"path"]];
            CACTrashFileViaDaemon(d[@"path"]);
        }
    }
    // ★ v0.9.203：先乐观移除 —— 点「删除」立刻从列表消失（以前要等 daemon，
    //   0.6s 内没删完就重扫回来，看起来像「删不掉」）。
    NSMutableArray<NSDictionary *> *kept = [NSMutableArray array];
    for (NSDictionary *d in self.items)
        if (![paths containsObject:d[@"path"]]) [kept addObject:d];
    self.items = kept;
    [self.tableView reloadData];
    [self cacRefreshBar];
    // daemon 真删完还会发 recdone 再刷一次；这里只是兜底（删失败时文件会重新出现）。
    // ★ v0.9.208：兜底时间从 0.9s 放宽到 2.5s —— 全选十几条时 daemon 要逐条处理，
    //   0.9s 就重扫会把还没删完的文件又列回来，看起来像「删不掉」。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [self cacReload]; });
}

- (void)cacSharePicked {
    NSArray *sel = [self cacPickedItems];
    if (!sel.count) return;
    [self cacShareItems:sel source:self.bottomBar];
}

- (void)cacShareItems:(NSArray<NSDictionary *> *)items source:(UIView *)src {
    NSMutableArray *urls = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSDictionary *d in items) {
        // ★ v0.9.296：分享名 = 落盘规则【卡】-【方向】-【联系人】-【电话】_时间戳
        // ★ v0.9.297：分享名一律按解析出来的四个字段重建（历史文件卡段可能是「电话」）
        NSString *ph0 = d[@"phone"] ?: @"";
        NSString *stem = CACRNBaseNameFull(d[@"card"] ?: @"电话",
                                           [d[@"outgoing"] boolValue] ? @"去电" : @"来电",
                                           CACRNResolveContact(d[@"contact"] ?: (d[@"title"] ?: @"未知号码"), ph0),
                                           ph0,
                                           [d[@"date"] isKindOfClass:[NSDate class]] ? d[@"date"] : [NSDate date]);
        NSString *nice = [stem stringByAppendingPathExtension:@"m4a"];
        NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:nice];
        [fm removeItemAtPath:tmp error:NULL];
        if ([fm copyItemAtPath:d[@"path"] toPath:tmp error:NULL])
            [urls addObject:[NSURL fileURLWithPath:tmp]];
    }
    if (!urls.count) return;

    UIActivityViewController *av =
        [[UIActivityViewController alloc] initWithActivityItems:urls applicationActivities:nil];
    av.popoverPresentationController.sourceView = src ?: self.view;
    av.popoverPresentationController.sourceRect = src ? src.bounds : CGRectMake(0, 0, 1, 1);
    [self presentViewController:av animated:YES completion:nil];
}

@end

@interface CACCallRecord : CACBaseListController
@end

@interface CACSuspendBar : CACBaseListController
@end

@implementation CACSuspendBar
- (NSString *)cacPlistName { return @"CACSuspendBar"; }
- (void)suspendSortOrder { [self suspendSortOrder:nil]; }

/// ★ v0.9.295：悬浮底栏菜单拖动排序（只写 suspendTabOrder）
- (void)suspendSortOrder:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        CACOrderEditorController *vc = [CACOrderEditorController new];
        vc.prefKey = @"suspendTabOrder";
        vc.headText = @"这里调整的是「悬浮底栏」胶囊里的菜单顺序，只在启用悬浮底栏时生效；关闭悬浮底栏后，底部标签用「通话录音设置 → 底部菜单排序」里另一套顺序，两者互不干扰。";
        UINavigationController *nav = self.navigationController;
        if (nav) [nav pushViewController:vc animated:YES];
        else {
            UINavigationController *wrap = [[UINavigationController alloc] initWithRootViewController:vc];
            [self presentViewController:wrap animated:YES completion:nil];
        }
    } @catch (NSException *e) {}
}
@end

@interface CACDialerBG : CACBaseListController
@property (nonatomic, assign) BOOL cacPickingKeyColor;
@end

@implementation CACDialerBG
- (NSString *)cacPlistName { return @"CACDialerBG"; }

#pragma mark 字号 / 透明度恢复默认

/// ★ v0.9.301：三个滑块共用一套偏好。写完后必须先导出镜像 —— MobilePhone
///   沙盒里读的是 /var/jb/usr/share/callassist/prefs.plist，只写 CFPreferences
///   在拨号页是读不到的。再补一次通知，确保 dylib 拿到的是新镜像。
- (void)dialerBGTuningReset { [self dialerBGTuningReset:nil]; }

- (void)dialerBGTuningReset:(PSSpecifier *)specifier {
    (void)specifier;
    [self cacWriteDict:@{ @"dialerBGKeyTextScale": @1.0,
                          @"t9GlassAlpha":         @0.35,
                          @"dialerBGNumScale":     @1.0 }];
    CACDumpPrefsMirror();
    [self cacWriteValue:@1.0 forKey:@"dialerBGNumScale"];
    [self reloadSpecifiers];
    [self cacToast:@"已恢复默认字号与透明度"];
}

#pragma mark 键帽文字颜色

- (UIView *)cacKeyColorSwatch {
    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 26, 26)];
    dot.backgroundColor = CACDBGKeyColor();
    dot.layer.cornerRadius = 13.0;
    dot.layer.cornerCurve = kCACornerCurveContinuous;
    dot.layer.borderWidth = 0.8;
    dot.layer.borderColor = [UIColor separatorColor].CGColor;
    dot.userInteractionEnabled = NO;
    return dot;
}

- (void)dialerBGKeyColorPick { [self dialerBGKeyColorPick:nil]; }

- (void)dialerBGKeyColorPick:(PSSpecifier *)specifier {
    (void)specifier;
    NSArray<NSArray<NSString *> *> *presets = @[
        @[ @"冰川蓝", @"#7FE3FF" ],
        @[ @"暖金",   @"#FFD166" ],
        @[ @"薄荷绿", @"#5EF2B2" ],
        @[ @"樱粉",   @"#FF9EC4" ],
        @[ @"薰衣草", @"#BFA8FF" ],
        @[ @"珊瑚橙", @"#FF8A65" ],
        @[ @"纯白",   @"#FFFFFF" ],
    ];
    UIAlertController *a =
        [UIAlertController alertControllerWithTitle:@"键帽文字颜色"
                                            message:@"仅「启用拨号背景」时生效，关闭后自动还原原生配色"
                                     preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSArray<NSString *> *p in presets) {
        NSString *name = p[0], *hex = p[1];
        [a addAction:[UIAlertAction actionWithTitle:name
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *act) {
            __strong typeof(weakSelf) self = weakSelf;
            [self cacWriteValue:hex forKey:@"dialerBGKeyColor"];
            [self reloadSpecifiers];
            [self cacToast:[NSString stringWithFormat:@"键帽颜色已设为 %@", name]];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"自定义颜色…"
                                          style:UIAlertActionStyleDefault
                                        handler:^(UIAlertAction *act) {
        __strong typeof(weakSelf) self = weakSelf;
        [self cacPresentKeyColorPicker];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"恢复默认（冰川蓝）"
                                          style:UIAlertActionStyleDestructive
                                        handler:^(UIAlertAction *act) {
        __strong typeof(weakSelf) self = weakSelf;
        [self cacWriteValue:@"" forKey:@"dialerBGKeyColor"];
        [self reloadSpecifiers];
        [self cacToast:@"已恢复默认颜色"];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect =
        CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)cacPresentKeyColorPicker {
    if (@available(iOS 14.0, *)) {
        UIColorPickerViewController *p = [UIColorPickerViewController new];
        p.supportsAlpha = NO;
        p.selectedColor = CACDBGKeyColor();
        p.delegate = self;
        self.cacPickingKeyColor = YES;
        p.modalPresentationStyle = UIModalPresentationPopover;
        p.popoverPresentationController.sourceView = self.view;
        p.popoverPresentationController.sourceRect =
            CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
        [self presentViewController:p animated:YES completion:nil];
        return;
    }
    [self cacToast:@"当前系统版本不支持取色器"];
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController {
    if (self.cacPickingKeyColor) return;      // 拖动过程中不写，松手再落盘，避免反复刷新
    [super colorPickerViewControllerDidSelectColor:viewController];
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController {
    [super colorPickerViewControllerDidFinish:viewController];
    self.cacPickingKeyColor = NO;
}

- (void)cacApplyPickedUIColor:(UIColor *)color {
    if (!self.cacPickingKeyColor) { [super cacApplyPickedUIColor:color]; return; }
    if (!color) return;
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return;
    NSString *hex = [NSString stringWithFormat:@"#%02X%02X%02X",
                     (unsigned)lround(r * 255), (unsigned)lround(g * 255), (unsigned)lround(b * 255)];
    [self cacWriteValue:hex forKey:@"dialerBGKeyColor"];
    [self reloadSpecifiers];
    [self cacToast:[NSString stringWithFormat:@"键帽颜色已设为 %@", hex]];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [super tableView:tv cellForRowAtIndexPath:ip];
    @try {
        PSSpecifier *sp = [self specifierAtIndexPath:ip];
        NSString *lab = [sp propertyForKey:@"label"];
        if ([lab isKindOfClass:[NSString class]] && [lab hasPrefix:@"键帽文字颜色"]) {
            cell.accessoryView = [self cacKeyColorSwatch];
        }
    } @catch (NSException *e) {}
    return cell;
}
@end

@implementation CACCallRecord
- (NSString *)cacPlistName { return @"CACCallRecord"; }
- (void)recTabSortOrder { [self recTabSortOrder:nil]; }

/// 0.9.385：PSButtonCell 的 action 在部分 Preferences 版本里没有派发，
/// 这里在 didSelect 里直接兜底，保证「转到 Filza 目录 / 查看录音文件 / 分享」一定能点。
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    PSSpecifier *sp = nil;
    @try { sp = [self specifierAtIndexPath:ip]; } @catch (NSException *e) { sp = nil; }
    NSString *act = nil;
    @try { act = [sp propertyForKey:@"action"]; } @catch (NSException *e) { act = nil; }
    if ([act isKindOfClass:[NSString class]] && act.length) {
        if ([act isEqualToString:@"recOpenFilza"]) {
            [tv deselectRowAtIndexPath:ip animated:YES];
            [self recOpenFilza:sp];
            return;
        }
        if ([act isEqualToString:@"recOpenFolder"]) {
            [tv deselectRowAtIndexPath:ip animated:YES];
            [self recOpenFolder:sp];
            return;
        }
        if ([act isEqualToString:@"recShareAll"]) {
            [tv deselectRowAtIndexPath:ip animated:YES];
            [self recShareAll:sp];
            return;
        }
    }
    [super tableView:tv didSelectRowAtIndexPath:ip];
}

/// ★ v0.9.146：从纯文字弹窗升级为可播放 / 删除的录音列表
- (void)recOpenFolder:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        CACRecordListController *vc = [CACRecordListController new];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [self presentViewController:nav animated:YES completion:nil];
    } @catch (NSException *e) {}
}

/// ★ v0.9.295：原生底栏菜单拖动排序（只写 recTabOrder，关闭悬浮底栏后生效）
- (void)recTabSortOrder:(PSSpecifier *)specifier {
    (void)specifier;
    @try {
        CACOrderEditorController *vc = [CACOrderEditorController new];
        vc.prefKey = @"recTabOrder";
        vc.headText = @"这里调整的是关闭悬浮底栏后，电话 App 原生底部标签的顺序；启用悬浮底栏时由「悬浮底栏 → 菜单排序」里另一套顺序接管，两者互不干扰。";
        UINavigationController *nav = self.navigationController;
        if (nav) [nav pushViewController:vc animated:YES];
        else {
            UINavigationController *wrap = [[UINavigationController alloc] initWithRootViewController:vc];
            [self presentViewController:wrap animated:YES completion:nil];
        }
    } @catch (NSException *e) {}
}
@end

#pragma mark - 电话短信设置（v0.9.120）

@interface CACPhoneSMS : CACBaseListController
@end

@implementation CACPhoneSMS
- (NSString *)cacPlistName { return @"CACPhoneSMS"; }
@end

#pragma mark - 骚扰拦截设置（v0.9.120）

@interface CACBlock : CACBaseListController
@end

@implementation CACBlock
- (NSString *)cacPlistName { return @"CACBlock"; }
@end

#pragma mark - 拼音 T9 拨号盘（v0.9.115）

@interface CACPinYing : CACBaseListController
@end

@implementation CACPinYing
- (NSString *)cacPlistName { return @"CACPinYing"; }
@end
