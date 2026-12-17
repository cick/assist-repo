//
//  CACIslandCall.m
//  上岛适配 — 灵动岛样式来电卡（0.9.369）
//
//  硬约束（沿用 CACVideoRing 真机验证过的机制，别改）：
//   1) 自建 UIWindow：initWithWindowScene + windowLevel=Alert+12，只 hidden=NO，
//      绝不 makeKeyAndVisible（抢 key 会把锁屏密码/系统来电顶掉）。
//   2) 所有 UI 在主线程；CXCallObserver 的 delegate queue 指定主队列。
//   3) 只在 islandCallUI=1 时装；默认完全不碰系统来电界面。
//   4) 四个接听按钮（拒接 / 免提接听 / 静音接听 / 正常听筒接听）：
//      ★ 0.9.371 真机实锤：SpringBoard 里提交 CXAnswerCallAction / CXEndCallAction
//        一律回调 requesttransaction 错误 1（无效），无法真正接听/拒接。
//        现在岛上按钮只写指令文件 + Darwin 通知，由 InCallService 进程的 CACHandsFree
//        真正执行：点原生接听/拒绝键、TUCall 私有方法或 CallKit（那个进程里权限正常）。
//      · 正常接听 = answer_normal（不切音路，听筒接听）
//      · 免提接听 = answer_speaker（打本通强制免提标记后接听）
//      · 静音接听 = answer_mute（免提 + 接通后静音上行）
//      · 拒接      = decline
//   5) 0.9.371 上岛背景：islandBgEnable=1 且素材目录有图片/视频时，铺在卡片底层。
//

#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import "CACIslandCall.h"
#import "CACPrefs.h"
#import "CACShared.h"
#import "CACContacts.h"
#import "CACEdgeLight.h"   // 0.9.373：来电流光 / 边缘灯效（与设置预览共用）

static NSString *const kICLogPath =
    @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.islandcall.log";
static NSString *const kICCmdFile =
    @"/var/mobile/Library/CallAssist/island_call_cmd.plist";   // 给 InCallService 的接听/静音指令
static NSString *const kICBGDir =
    @"/var/jb/usr/share/callassist/IslandBG";                  // 0.9.371：上岛来电卡背景素材目录

static NSArray<NSString *> *ICBGExts(void) {
    return @[ @"mp4", @"mov", @"m4v", @"jpg", @"jpeg", @"png", @"heic", @"webp" ];
}

static NSString *ICBGCurrentPath(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *e in ICBGExts()) {
        NSString *p = [kICBGDir stringByAppendingPathComponent:[@"bg" stringByAppendingPathExtension:e]];
        if ([fm fileExistsAtPath:p]) return p;
    }
    NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:kICBGDir error:NULL];
    for (NSString *f in files) {
        if ([ICBGExts() containsObject:f.pathExtension.lowercaseString]) {
            return [kICBGDir stringByAppendingPathComponent:f];
        }
    }
    return nil;
}

static BOOL ICBGIsVideo(NSString *path) {
    NSString *e = path.pathExtension.lowercaseString;
    return ([e isEqualToString:@"mp4"] || [e isEqualToString:@"mov"] || [e isEqualToString:@"m4v"]);
}

#pragma mark - 0.9.373 偏好读写 / 位置 / 联系人专属匹配

/// 位置同时写 CFPreferences（设置页能读到、可清除）与镜像（CACPrefs 镜像优先）
static void ICWritePrefsBoth(NSString *key, id value) {
    @try {
        if (![key isKindOfClass:[NSString class]] || key.length == 0) return;
        CFStringRef domain = CFSTR("com.dev.callassiststatusbar");
        CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, domain);
        CFPreferencesAppSynchronize(domain);
        NSString *path = @"/var/jb/usr/share/callassist/prefs.plist";
        NSMutableDictionary *d = nil;
        NSDictionary *cur = [NSDictionary dictionaryWithContentsOfFile:path];
        if ([cur isKindOfClass:[NSDictionary class]]) d = [cur mutableCopy];
        else d = [NSMutableDictionary dictionary];
        if (value) d[key] = value; else [d removeObjectForKey:key];
        NSString *tmp = [path stringByAppendingString:@".ic.tmp"];
        if ([d writeToFile:tmp atomically:YES]) {
            NSFileManager *fm = [NSFileManager defaultManager];
            [fm removeItemAtPath:path error:NULL];
            [fm moveItemAtPath:tmp toPath:path error:NULL];
            [fm setAttributes:@{ NSFilePosixPermissions : @0644 } ofItemAtPath:path error:NULL];
        }
    } @catch (NSException *e) {}
}

/// 读保存的卡片中心点（islandPosX / islandPosY）
static BOOL ICReadSavedCenter(CGPoint *out) {
    @try {
        CFStringRef domain = CFSTR("com.dev.callassiststatusbar");
        id xv = (__bridge_transfer id)CFPreferencesCopyAppValue(CFSTR("islandPosX"), domain);
        id yv = (__bridge_transfer id)CFPreferencesCopyAppValue(CFSTR("islandPosY"), domain);
        if (![xv respondsToSelector:@selector(doubleValue)] ||
            ![yv respondsToSelector:@selector(doubleValue)]) return NO;
        CGFloat x = [xv doubleValue], y = [yv doubleValue];
        if (x < 5.0 || y < 5.0) return NO;
        if (out) *out = CGPointMake(x, y);
        return YES;
    } @catch (NSException *e) { return NO; }
}

/// 按「姓名 / 号码 / 后 5 位以上」匹配联系人专属灯效配置
static NSDictionary *ICEdgeContactFor(NSString *name, NSString *number) {
    NSArray *arr = [CACPrefs arrayForKey:@"islandEdgeContacts" def:nil];
    if (![arr isKindOfClass:[NSArray class]] || arr.count == 0) return nil;
    NSString *trimName = [name isKindOfClass:[NSString class]] ? name : @"";
    NSString *trimNum  = [number isKindOfClass:[NSString class]] ? number : @"";
    NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    NSString *numDigits = [[trimNum componentsSeparatedByCharactersInSet:nonDigits] componentsJoinedByString:@""];
    for (id it in arr) {
        if (![it isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *d = (NSDictionary *)it;
        id w = d[@"who"];
        if (![w isKindOfClass:[NSString class]] || [(NSString *)w length] == 0) continue;
        NSString *who = [w stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!who.length) continue;
        if (trimName.length && [who caseInsensitiveCompare:trimName] == NSOrderedSame) return d;
        if (trimNum.length && [who isEqualToString:trimNum]) return d;
        if (numDigits.length >= 5) {
            NSString *wd = [[who componentsSeparatedByCharactersInSet:nonDigits] componentsJoinedByString:@""];
            if (wd.length >= 5 && ([wd isEqualToString:numDigits] || [numDigits hasSuffix:wd])) return d;
        }
    }
    return nil;
}

/// 兼容旧的单键写法：模块（ISLAND 等）之外，配置页主键是 islandEdgeColor
static NSString *ICEdgePrefColorHex(void) {
    NSString *hex = [CACPrefs stringForKey:@"islandEdgeColor" def:CACEdgeDefaultColorHex];
    if (![hex isKindOfClass:[NSString class]] || hex.length == 0) hex = CACEdgeDefaultColorHex;
    return hex;
}

static void ICLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *body = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], body];
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
        NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:kICLogPath];
        if (h) { [h seekToEndOfFile]; [h writeData:d]; [h closeFile]; }
        else { [line writeToFile:kICLogPath atomically:YES encoding:NSUTF8StringEncoding error:NULL]; }
    } @catch (NSException *e) { (void)e; }
}

#pragma mark - 给 InCallService 的指令（接听 / 拒接 / 免提 / 静音）

/// 写命令文件 + Darwin 通知，让 InCallService 进程里的 CACHandsFree 执行接听/拒接/音路。
/// 参数只走文件：Darwin 通知 userInfo 不跨进程。
static void ICSendCommand(NSString *action, NSString *uuid, BOOL speaker, BOOL mute) {
    @try {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        d[@"action"]  = action;         // answer_normal / answer_speaker / answer_mute / decline
        d[@"uuid"]    = uuid ?: @"";
        d[@"speaker"] = @(speaker ? 1 : 0);
        d[@"mute"]    = @(mute ? 1 : 0);
        d[@"ts"]      = @([[NSDate date] timeIntervalSince1970]);
        [d writeToFile:kICCmdFile atomically:YES];
        // 0.9.376：InCallService 是沙盒进程，读不到 /var/mobile/Library/CallAssist 下的文件。
        // 把 action 直接编进 Darwin 通知名（纯 ASCII），接收方按名字分发，彻底绕开沙盒。
        NSString *note = [@"com.dev.callassiststatusbar.island.answer."
                          stringByAppendingString:action ?: @"unknown"];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)note, NULL, NULL, YES);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            CFSTR("com.dev.callassiststatusbar.island.answer"), NULL, NULL, YES);
        ICLog(@"指令已发 action=%@ note=%@ speaker=%d mute=%d", action, note, (int)speaker, (int)mute);
    } @catch (NSException *e) {
        ICLog(@"发指令异常 %@", e.reason ?: @"?");
    }
}

#pragma mark - 取来电号码（CXCall 私有字段各版本不一样，多路兜底）

static BOOL ICLooksLikeNumber(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || !s.length) return NO;
    NSCharacterSet *ok = [NSCharacterSet characterSetWithCharactersInString:@"0123456789+-() "];
    NSString *trim = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (!trim.length) return NO;
    NSInteger digits = 0;
    for (NSUInteger i = 0; i < trim.length; i++) {
        unichar c = [trim characterAtIndex:i];
        if (![ok characterIsMember:c]) return NO;
        if (c >= '0' && c <= '9') digits++;
    }
    return digits >= 3;
}

static NSString *ICHandleString(id h) {
    if (!h) return nil;
    if ([h isKindOfClass:[NSString class]]) return ICLooksLikeNumber((NSString *)h) ? (NSString *)h : nil;
    for (NSString *k in @[@"value", @"normalizedValue", @"siriDisplayName"]) {
        @try {
            id v = [h valueForKey:k];
            if ([v isKindOfClass:[NSString class]] && ICLooksLikeNumber(v)) return v;
        } @catch (NSException *e) {}
    }
    return nil;
}

static NSString *ICNumberFromCall(id ccall) {
    if (!ccall) return nil;
    for (NSString *k in @[@"callerID", @"destinationID", @"number", @"handle"]) {
        @try {
            id v = [ccall valueForKey:k];
            if ([v isKindOfClass:[NSString class]] && ICLooksLikeNumber(v)) return v;
            NSString *s = ICHandleString(v);
            if (s) return s;
        } @catch (NSException *e) {}
    }
    @try {
        id handles = [ccall valueForKey:@"remoteParticipantHandles"];
        NSArray *list = nil;
        if ([handles isKindOfClass:[NSSet class]]) list = [(NSSet *)handles allObjects];
        else if ([handles isKindOfClass:[NSArray class]]) list = handles;
        for (id h in list) {
            NSString *s = ICHandleString(h);
            if (s) return s;
        }
    } @catch (NSException *e) {}
    for (NSString *k in @[@"remoteParticipantHandle", @"remoteHandle", @"senderIdentity", @"handle"]) {
        @try {
            NSString *s = ICHandleString([ccall valueForKey:k]);
            if (s) return s;
        } @catch (NSException *e) {}
    }
    unsigned int n = 0;
    Ivar *ivars = class_copyIvarList([ccall class], &n);
    NSString *found = nil;
    for (unsigned int i = 0; i < n && !found; i++) {
        const char *nm = ivar_getName(ivars[i]);
        const char *tp = ivar_getTypeEncoding(ivars[i]);
        if (!nm || !tp || tp[0] != '@') continue;
        NSString *name = [NSString stringWithUTF8String:nm];
        if ([name rangeOfString:@"andle"].location == NSNotFound) continue;
        @try { found = ICHandleString(object_getIvar(ccall, ivars[i])); } @catch (NSException *e) {}
    }
    if (ivars) free(ivars);
    return found;
}

#pragma mark - 0.9.376 从 TUCallCenter 取来电号码（SpringBoard 里的 CXCall 已不存 handle）

static id ICCallNoArg(id obj, NSString *selName) {
    if (!obj) return nil;
    SEL sel = NSSelectorFromString(selName);
    if (![obj respondsToSelector:sel]) return nil;
    @try { return ((id (*)(id, SEL))[obj methodForSelector:sel])(obj, sel); }
    @catch (NSException *e) { return nil; }
}

static id ICTUSharedCenter(void) {
    Class cc = NSClassFromString(@"TUCallCenter");
    if (!cc) return nil;
    return ICCallNoArg(cc, @"sharedInstance");
}

/// 当前来电的 TUCall（SpringBoard 里 TelephonyUtilities 已加载，直接问它要 handle）
static id ICTUCurrentIncomingCall(void) {
    id center = ICTUSharedCenter();
    if (!center) return nil;
    NSArray *keys = @[ @"frontmostCall", @"incomingCall", @"frontmostAudioOrVideoCall",
                       @"currentCall", @"displayedCall" ];
    for (NSString *k in keys) {
        id c = ICCallNoArg(center, k);
        if (!c) continue;
        @try {
            if ([c respondsToSelector:NSSelectorFromString(@"isIncoming")]) {
                BOOL in = [[c valueForKey:@"isIncoming"] boolValue];
                if (!in) continue;
            }
            if ([c respondsToSelector:NSSelectorFromString(@"isOutgoing")]) {
                BOOL out = [[c valueForKey:@"isOutgoing"] boolValue];
                if (out) continue;
            }
        } @catch (NSException *e) {}
        return c;
    }
    for (NSString *k in @[ @"currentCalls", @"incomingCalls", @"currentAudioAndVideoCalls" ]) {
        id arr = ICCallNoArg(center, k);
        if (![arr isKindOfClass:[NSArray class]]) continue;
        for (id c in (NSArray *)arr) {
            @try {
                BOOL out = NO, ended = NO;
                if ([c respondsToSelector:NSSelectorFromString(@"isOutgoing")])
                    out = [[c valueForKey:@"isOutgoing"] boolValue];
                if ([c respondsToSelector:NSSelectorFromString(@"hasEnded")])
                    ended = [[c valueForKey:@"hasEnded"] boolValue];
                if (!out && !ended) return c;
            } @catch (NSException *e) {}
        }
    }
    return nil;
}

static NSString *ICTUHandleValue(id h) {
    if (!h) return nil;
    if ([h isKindOfClass:[NSString class]]) return ICLooksLikeNumber((NSString *)h) ? (NSString *)h : nil;
    for (NSString *k in @[ @"value", @"normalizedValue", @"siriDisplayName" ]) {
        @try {
            id v = [h valueForKey:k];
            if ([v isKindOfClass:[NSString class]] && ICLooksLikeNumber(v)) return v;
        } @catch (NSException *e) {}
    }
    return nil;
}

static NSString *ICTUCallNumber(id call) {
    if (!call) return nil;
    for (NSString *k in @[ @"destinationID", @"callerID", @"handle", @"remoteParticipantHandle" ]) {
        id v = nil;
        @try { v = [call valueForKey:k]; } @catch (NSException *e) { v = nil; }
        if (!v) v = ICCallNoArg(call, k);
        if (!v) continue;
        if ([v isKindOfClass:[NSString class]]) {
            if (ICLooksLikeNumber((NSString *)v)) return v;
            continue;
        }
        NSString *s = ICTUHandleValue(v);
        if (s) return s;
    }
    @try {
        id hs = [call valueForKey:@"remoteParticipantHandles"];
        NSArray *list = nil;
        if ([hs isKindOfClass:[NSSet class]]) list = [(NSSet *)hs allObjects];
        else if ([hs isKindOfClass:[NSArray class]]) list = hs;
        for (id h in list) {
            NSString *s = ICTUHandleValue(h);
            if (s) return s;
        }
    } @catch (NSException *e) {}
    return nil;
}

/// 号码兜底：SpringBoard 的 CXCall 在 iOS 16 只保留 UUID/providerIdentifier（没有 handle），
/// 真正的号码在 TUCall 上（handle.value / destinationID）。
static NSString *ICNumberFallback(void) {
    id c = ICTUCurrentIncomingCall();
    return ICTUCallNumber(c);
}

#pragma mark - 来电卡视图

@interface CACICViewController : UIViewController
@property (nonatomic, copy)   NSString *uuid;
@property (nonatomic, copy)   NSString *name;
@property (nonatomic, copy)   NSString *number;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, strong) UIView      *card;
@property (nonatomic, strong) UILabel     *nameLabel;
@property (nonatomic, strong) UILabel     *numLabel;
@property (nonatomic, strong) UILabel     *statusLabel;
@property (nonatomic, strong) UIButton    *muteBtn;
@property (nonatomic, strong) UIButton    *speakerBtn;
@property (nonatomic, strong) UIButton    *declineBtn;
@property (nonatomic, strong) UIButton    *answerBtn;
@property (nonatomic, strong) UIView      *bgHost;
@property (nonatomic, strong) UIView      *bgDim;
@property (nonatomic, strong) UIImageView *bgImageView;
@property (nonatomic, strong) AVPlayerLayer *bgLayer;
@property (nonatomic, strong) AVQueuePlayer *bgPlayer;
@property (nonatomic, strong) id            bgLooper;
// 0.9.373：位置拖动 / 来电流光
@property (nonatomic, assign) BOOL            hasCustomCenter;
@property (nonatomic, assign) CGPoint         customCenter;
@property (nonatomic, assign) BOOL            dragActive;
@property (nonatomic, assign) CGPoint         dragStartTouch;
@property (nonatomic, assign) CGPoint         dragStartCenter;
@property (nonatomic, strong) UILongPressGestureRecognizer *dragGR;
@property (nonatomic, strong) CACEdgeLightView *edgeView;
- (void)applyBackground;
- (void)stopBackground;
- (void)stopEdgeLight;
@end

static void ICHide(NSString *why);   // 前置声明（按钮动作在定义之前用）

@implementation CACICViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:0.94];
    card.layer.cornerRadius = 28.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.shadowColor = [UIColor blackColor].CGColor;
    card.layer.shadowOpacity = 0.45;
    card.layer.shadowRadius = 18;
    card.layer.shadowOffset = CGSizeMake(0, 8);
    [self.view addSubview:card];
    self.card = card;

    self.nameLabel = [UILabel new];
    self.nameLabel.textAlignment = NSTextAlignmentCenter;
    self.nameLabel.textColor = [UIColor whiteColor];
    self.nameLabel.font = [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold];
    self.nameLabel.adjustsFontSizeToFitWidth = YES;
    self.nameLabel.minimumScaleFactor = 0.6;
    [card addSubview:self.nameLabel];

    self.numLabel = [UILabel new];
    self.numLabel.textAlignment = NSTextAlignmentCenter;
    self.numLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];
    self.numLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    self.numLabel.adjustsFontSizeToFitWidth = YES;
    [card addSubview:self.numLabel];

    self.statusLabel = [UILabel new];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.75];
    self.statusLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    self.statusLabel.text = @"";
    [card addSubview:self.statusLabel];

    self.declineBtn  = [self roundButton:[UIColor colorWithRed:1.0  green:0.23 blue:0.19 alpha:1]
                                  symbol:@"phone.down.fill" caption:@"拒接" sel:@selector(onDecline)];
    self.speakerBtn  = [self roundButton:[UIColor colorWithRed:0.16 green:0.50 blue:0.96 alpha:1]
                                  symbol:@"speaker.wave.2.fill" caption:@"免提接听" sel:@selector(onSpeaker)];
    self.muteBtn     = [self roundButton:[UIColor colorWithRed:0.95 green:0.72 blue:0.16 alpha:1]
                                  symbol:@"speaker.slash.fill" caption:@"静音接听" sel:@selector(onMute)];
    self.answerBtn   = [self roundButton:[UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:1]
                                  symbol:@"phone.fill" caption:@"正常接听" sel:@selector(onAnswer)];

    // 0.9.373：长按拖动整张卡片（受「长按拖动岛位置」开关控制；关闭时不启用，不影响按钮点击）
    UILongPressGestureRecognizer *lp =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onCardLongPress:)];
    lp.minimumPressDuration = 0.30;
    lp.allowableMovement = 14.0;
    lp.cancelsTouchesInView = YES;
    lp.enabled = NO;
    [card addGestureRecognizer:lp];
    self.dragGR = lp;
}

- (UIButton *)roundButton:(UIColor *)color symbol:(NSString *)symbol
                  caption:(NSString *)caption sel:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = color;
    b.layer.cornerRadius = 26;
    b.layer.masksToBounds = YES;
    UIImage *img = [UIImage systemImageNamed:symbol];
    if (img) {
        [b setImage:img forState:UIControlStateNormal];
        b.tintColor = [UIColor whiteColor];
        b.imageView.contentMode = UIViewContentModeScaleAspectFit;
    } else {
        [b setTitle:caption forState:UIControlStateNormal];
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    }
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    [self.card addSubview:b];

    UILabel *cap = [UILabel new];
    cap.text = caption;
    cap.textAlignment = NSTextAlignmentCenter;
    cap.textColor = [UIColor colorWithWhite:1.0 alpha:0.8];
    cap.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
    [self.card addSubview:cap];
    objc_setAssociatedObject(b, "ic.caption", cap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return b;
}

- (void)reloadContent {
    // 0.9.371：通讯录联系人 = 上面姓名、下面电话；陌生号码 = 只显示电话本身（不再姓名/号码重复两行）
    NSString *nm  = self.name.length ? self.name : @"";
    NSString *num = self.number.length ? self.number : @"";
    BOOL isContact = (nm.length > 0 && num.length > 0 && ![nm isEqualToString:num]);
    if (isContact) {
        self.nameLabel.text = nm;
        self.numLabel.text  = num;
        self.numLabel.hidden = NO;
    } else {
        NSString *only = num.length ? num : (nm.length ? nm : @"未知来电");
        self.nameLabel.text = only;
        self.numLabel.text  = @"";
        self.numLabel.hidden = YES;
    }
    self.statusLabel.text = @"";
    self.busy = NO;
    // 0.9.373：每次来电/预览都重新读保存的位置与拖动开关
    CGPoint saved = CGPointZero;
    self.hasCustomCenter = ICReadSavedCenter(&saved);
    self.customCenter = saved;
    self.dragActive = NO;
    self.card.layer.borderWidth = 0.0;
    self.dragGR.enabled = [CACPrefs boolForKey:@"islandDragEnable" def:NO];
    [self applyBackground];
    [self applyEdgeLight];
    [self.view setNeedsLayout];
}

- (void)stopBackground {
    if (self.bgPlayer) { [self.bgPlayer pause]; self.bgPlayer = nil; }
    self.bgLooper = nil;
    if (self.bgLayer) { [self.bgLayer removeFromSuperlayer]; self.bgLayer = nil; }
    if (self.bgImageView) { [self.bgImageView removeFromSuperview]; self.bgImageView = nil; }
    if (self.bgDim) { [self.bgDim removeFromSuperview]; self.bgDim = nil; }
    if (self.bgHost) { [self.bgHost removeFromSuperview]; self.bgHost = nil; }
}

/// 0.9.373：给卡片内文字加一层柔和阴影，背景透明/图片都能看清
- (void)setCardTextShadow:(BOOL)on {
    for (UIView *v in self.card.subviews) {
        if (![v isKindOfClass:[UILabel class]]) continue;
        UILabel *l = (UILabel *)v;
        l.layer.shadowColor = [UIColor blackColor].CGColor;
        l.layer.shadowOpacity = on ? 0.80f : 0.0f;
        l.layer.shadowRadius = 3.0;
        l.layer.shadowOffset = CGSizeMake(0.0, 1.0);
        l.layer.masksToBounds = NO;
    }
}

- (void)applyBackground {
    [self stopBackground];
    self.card.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:0.94];
    self.card.layer.borderWidth = 0.0;
    if (![CACPrefs boolForKey:@"islandBgEnable" def:NO]) { [self setCardTextShadow:NO]; return; }
    NSString *path = ICBGCurrentPath();
    if (path.length == 0) { [self setCardTextShadow:NO]; return; }

    UIView *host = [[UIView alloc] initWithFrame:self.card.bounds];
    host.backgroundColor = [UIColor clearColor];
    host.layer.cornerRadius = 28.0;
    host.layer.cornerCurve = kCACornerCurveContinuous;
    host.layer.masksToBounds = YES;
    host.userInteractionEnabled = NO;
    // 0.9.373：背景透明度（越小越透、越像深色卡片，文字更清楚）
    CGFloat alpha = [CACPrefs floatForKey:@"islandBgAlpha" def:0.60];
    alpha = MAX(0.10, MIN(1.0, alpha));
    host.alpha = alpha;
    [self.card insertSubview:host atIndex:0];
    self.bgHost = host;

    if (ICBGIsVideo(path)) {
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:path]];
        AVQueuePlayer *q = [[AVQueuePlayer alloc] init];   // ★ 必须空队列再交给 looper，预装会让循环失效
        AVPlayerLooper *looper = [AVPlayerLooper playerLooperWithPlayer:q templateItem:item];
        q.muted = YES;
        AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:q];
        layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        layer.frame = host.bounds;
        [host.layer addSublayer:layer];
        self.bgPlayer = q;
        self.bgLooper = looper;
        self.bgLayer = layer;
        [q play];
    } else {
        UIImage *img = [UIImage imageWithContentsOfFile:path];
        if (img) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:img];
            iv.contentMode = UIViewContentModeScaleAspectFill;
            iv.clipsToBounds = YES;
            iv.frame = host.bounds;
            [host addSubview:iv];
            self.bgImageView = iv;
        }
    }
    UIView *dim = [[UIView alloc] initWithFrame:host.bounds];
    dim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.40];
    dim.userInteractionEnabled = NO;
    [host addSubview:dim];
    self.bgDim = dim;
    [self setCardTextShadow:YES];
}

#pragma mark - 0.9.373 来电流光 / 边缘灯效

- (void)stopEdgeLight {
    if (self.edgeView) {
        [self.edgeView stopLight];
        [self.edgeView removeFromSuperview];
        self.edgeView = nil;
    }
}

- (void)applyEdgeLight {
    if (![CACPrefs boolForKey:@"islandEdgeEnable" def:NO]) { [self stopEdgeLight]; return; }

    NSInteger mode = [CACPrefs intForKey:@"islandEdgeMode" def:1];
    NSString *hex = ICEdgePrefColorHex();
    CGFloat speed = [CACPrefs floatForKey:@"islandEdgeSpeed" def:1.0];
    CGFloat width = [CACPrefs floatForKey:@"islandEdgeWidth" def:3.0];
    CGFloat intensity = [CACPrefs floatForKey:@"islandEdgeIntensity" def:0.85];

    NSDictionary *ov = ICEdgeContactFor(self.name, self.number);
    NSString *who = @"默认";
    if (ov) {
        who = [ov[@"who"] isKindOfClass:[NSString class]] ? ov[@"who"] : @"联系人";
        id m = ov[@"mode"];
        if ([m respondsToSelector:@selector(integerValue)]) {
            NSInteger om = [m integerValue];
            if (om >= 1 && om <= 5) mode = om;
        }
        id c = ov[@"color"];
        if ([c isKindOfClass:[NSString class]] && [(NSString *)c length]) hex = c;
    }
    if (mode < 1 || mode > 5) mode = 1;
    UIColor *color = CACEdgeColorFromHex(hex, CACEdgeColorFromHex(CACEdgeDefaultColorHex, nil));
    if (!self.edgeView) {
        CACEdgeLightView *ev = [[CACEdgeLightView alloc] initWithFrame:self.card.frame];
        ev.userInteractionEnabled = NO;
        [self.view insertSubview:ev aboveSubview:self.card];
        self.edgeView = ev;
    }
    self.edgeView.frame = self.card.frame;
    [self.edgeView configureMode:mode color:color speed:speed lineWidth:width
                       intensity:intensity cornerRadius:28.0];
    ICLog(@"灯效 mode=%ld color=%@ 来源=%@", (long)mode, CACEdgeHexFromColor(color), who);
}

- (CGPoint)clampedCardCenter:(CGPoint)c size:(CGSize)cs {
    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;
    CGFloat halfW = cs.width / 2.0, halfH = cs.height / 2.0;
    CGFloat top = 0, bottom = 0;
    if (@available(iOS 11.0, *)) {
        top = self.view.safeAreaInsets.top;
        bottom = self.view.safeAreaInsets.bottom;
    }
    if (top < 20) top = 20;
    if (bottom < 8) bottom = 8;
    CGFloat minX = halfW + 6.0, maxX = W - halfW - 6.0;
    CGFloat minY = top + halfH + 4.0, maxY = H - bottom - halfH - 4.0;
    if (maxX < minX) c.x = W / 2.0;
    else c.x = MIN(MAX(c.x, minX), maxX);
    if (maxY < minY) c.y = minY;
    else c.y = MIN(MAX(c.y, minY), maxY);
    return c;
}

- (void)onCardLongPress:(UILongPressGestureRecognizer *)g {
    if (!g.enabled) return;
    if (g.state == UIGestureRecognizerStateBegan) {
        self.dragActive = YES;
        self.dragStartTouch = [g locationInView:self.view];
        self.dragStartCenter = self.card.center;
        self.card.layer.borderWidth = 1.5;
        self.card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.38].CGColor;
        ICLog(@"开始拖动卡片（长按）start=%.0f,%.0f", self.dragStartCenter.x, self.dragStartCenter.y);
    } else if (g.state == UIGestureRecognizerStateChanged && self.dragActive) {
        CGPoint p = [g locationInView:self.view];
        CGPoint c = CGPointMake(self.dragStartCenter.x + (p.x - self.dragStartTouch.x),
                                self.dragStartCenter.y + (p.y - self.dragStartTouch.y));
        c = [self clampedCardCenter:c size:self.card.bounds.size];
        self.card.center = c;
        if (self.edgeView) self.edgeView.frame = self.card.frame;
    } else if (g.state == UIGestureRecognizerStateEnded ||
               g.state == UIGestureRecognizerStateCancelled ||
               g.state == UIGestureRecognizerStateFailed) {
        if (!self.dragActive) return;
        self.dragActive = NO;
        self.card.layer.borderWidth = 0.0;
        CGPoint c = self.card.center;
        self.hasCustomCenter = YES;
        self.customCenter = c;
        ICWritePrefsBoth(@"islandPosX", @(c.x));
        ICWritePrefsBoth(@"islandPosY", @(c.y));
        ICLog(@"拖动保存位置 x=%.1f y=%.1f", c.x, c.y);
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat W = b.size.width;
    CGFloat cardW = MIN(360.0, W - 28.0);
    CGFloat cardH = 190.0;   // 0.9.371：四按钮 + 底部留白（原 168 太贴边，字幕都溢出卡片）
    CGFloat top = 0;
    if (@available(iOS 11.0, *)) top = self.view.safeAreaInsets.top;
    if (top < 20) top = 44;
    if (self.hasCustomCenter) {
        CGPoint c = [self clampedCardCenter:self.customCenter size:CGSizeMake(cardW, cardH)];
        self.card.frame = CGRectMake(c.x - cardW / 2.0, c.y - cardH / 2.0, cardW, cardH);
    } else {
        self.card.frame = CGRectMake((W - cardW) / 2.0, top + 8.0, cardW, cardH);
    }
    if (self.edgeView) self.edgeView.frame = self.card.frame;

    self.nameLabel.frame = CGRectMake(16, 16, cardW - 32, 30);
    self.numLabel.frame  = CGRectMake(16, 46, cardW - 32, 20);
    self.statusLabel.frame = CGRectMake(16, 68, cardW - 32, 18);

    CGFloat btn = 52;
    CGFloat gap = (cardW - 32 - btn * 4) / 3.0;
    CGFloat by = 96;
    self.declineBtn.frame = CGRectMake(16, by, btn, btn);
    self.speakerBtn.frame = CGRectMake(16 + btn + gap, by, btn, btn);
    self.muteBtn.frame    = CGRectMake(16 + (btn + gap) * 2, by, btn, btn);
    self.answerBtn.frame  = CGRectMake(16 + (btn + gap) * 3, by, btn, btn);

    NSArray *btns = @[self.declineBtn, self.speakerBtn, self.muteBtn, self.answerBtn];
    for (UIButton *bb in btns) {
        UILabel *cap = objc_getAssociatedObject(bb, "ic.caption");
        cap.frame = CGRectMake(bb.frame.origin.x - 8, by + btn + 4, btn + 16, 16);
    }
    if (self.bgHost) {
        self.bgHost.frame = self.card.bounds;
        self.bgImageView.frame = self.bgHost.bounds;
        self.bgLayer.frame = self.bgHost.bounds;
        self.bgDim.frame = self.bgHost.bounds;
    }
}

- (void)animateIn {
    self.card.alpha = 0;
    CGAffineTransform t = CGAffineTransformMakeTranslation(0, -22);
    t = CGAffineTransformScale(t, 0.9, 0.9);
    self.card.transform = t;
    [UIView animateWithDuration:0.28 delay:0
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.card.alpha = 1;
        self.card.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)setBusyStatus:(NSString *)text {
    self.busy = YES;
    self.statusLabel.text = text;
}

/// 指令发出后若几秒内还没接通/挂断（比如原始界面还没出现），把按钮解锁让用户能再点
- (void)scheduleBusyReset:(NSString *)hint delay:(NSTimeInterval)sec {
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(sec * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (ws && ws.busy) {
            ws.busy = NO;
            ws.statusLabel.text = hint;
        }
    });
}

- (void)onDecline {
    if (self.busy) return;
    [self setBusyStatus:@"正在拒接…"];
    ICLog(@"点拒接 uuid=%@", self.uuid);
    ICSendCommand(@"decline", self.uuid, NO, NO);
    [self scheduleBusyReset:@"还没挂断，可再点一次" delay:2.5];
}

- (void)onSpeaker {
    if (self.busy) return;
    [self setBusyStatus:@"正在免提接听…"];
    ICLog(@"点免提接听 uuid=%@", self.uuid);
    ICSendCommand(@"answer_speaker", self.uuid, YES, NO);
    [self scheduleBusyReset:@"还没接通，可再点一次" delay:3.5];
}

- (void)onMute {
    if (self.busy) return;
    [self setBusyStatus:@"正在静音接听…"];
    ICLog(@"点静音接听 uuid=%@", self.uuid);
    ICSendCommand(@"answer_mute", self.uuid, YES, YES);
    [self scheduleBusyReset:@"还没接通，可再点一次" delay:3.5];
}

- (void)onAnswer {
    if (self.busy) return;
    [self setBusyStatus:@"正在接听…"];
    ICLog(@"点正常接听 uuid=%@", self.uuid);
    // 正常听筒接听：不切音路，由 InCallService 走原生接听
    ICSendCommand(@"answer_normal", self.uuid, NO, NO);
    [self scheduleBusyReset:@"还没接通，可再点一次" delay:3.5];
}

@end

#pragma mark - 窗口 / 状态

static id                    gObserver   = nil;
static id                    gDelegate   = nil;
static UIWindow             *gICWin      = nil;
static CACICViewController  *gVC         = nil;
static NSString             *gShownUUID  = nil;
static NSTimer              *gTick       = nil;
static NSTimer              *gRingTimer  = nil;
static BOOL                  gInstalled  = NO;
static BOOL                  gPreview    = NO;

static UIWindowScene *ICForegroundScene(void) {
    @try {
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            if (sc.activationState == UISceneActivationStateForegroundActive)
                return (UIWindowScene *)sc;
        }
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]]) return (UIWindowScene *)sc;
        }
    } @catch (NSException *e) {}
    return nil;
}

static BOOL ICEnsureWindow(void) {
    @try {
        UIWindowScene *ws = ICForegroundScene();
        if (!ws) { ICLog(@"无前台场景，无法建窗口"); return NO; }
        if (!gVC) gVC = [CACICViewController new];
        if (!gICWin) {
            gICWin = [[UIWindow alloc] initWithWindowScene:ws];
            gICWin.windowLevel = UIWindowLevelAlert + 12;
            gICWin.backgroundColor = [UIColor clearColor];
            ICLog(@"建来电卡窗口 level=%.0f", gICWin.windowLevel);
        } else if (gICWin.windowScene != ws) {
            gICWin.windowScene = ws;
        }
        gICWin.frame = ws.coordinateSpace.bounds;
        if (gICWin.rootViewController != gVC) gICWin.rootViewController = gVC;
        if (!gVC.view.superview) [gICWin addSubview:gVC.view];
        gICWin.hidden = NO;
        return YES;
    } @catch (NSException *e) {
        ICLog(@"建窗口异常 %@", e.reason ?: @"?");
        return NO;
    }
}

static void ICStopRing(void) {
    if (!gRingTimer) return;
    [gRingTimer invalidate];
    gRingTimer = nil;
    ICLog(@"停止待接听震动");
}

static void ICStartRing(void) {
    ICStopRing();
    gRingTimer = [NSTimer scheduledTimerWithTimeInterval:1.7 repeats:YES block:^(NSTimer *t) {
        (void)t;
        AudioServicesPlayAlertSound(kSystemSoundID_Vibrate);
        AudioServicesPlaySystemSound(1521);
    }];
    ICLog(@"开始待接听震动");
}

static void ICHide(NSString *why) {
    dispatch_async(dispatch_get_main_queue(), ^{
        ICStopRing();
        if (!gVC || !gICWin) { gShownUUID = nil; gPreview = NO; return; }
        ICLog(@"收卡（%@）", why ?: @"?");
        gShownUUID = nil;
        gPreview = NO;
        [gTick invalidate]; gTick = nil;
        UIView *v = gVC.view;
        [UIView animateWithDuration:0.18 animations:^{ v.alpha = 0; }
                         completion:^(BOOL f) {
            if (gShownUUID.length > 0 || gPreview) { v.alpha = 1; return; }
            gICWin.hidden = YES;
            v.alpha = 1;
            [gVC stopBackground];
            [gVC stopEdgeLight];
        }];
    });
}

static void ICPresent(NSString *name, NSString *number, NSString *uuid, BOOL preview) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            if (!ICEnsureWindow()) return;
            gVC.uuid = uuid;
            gVC.name = name;
            gVC.number = number;
            [gVC reloadContent];
            gICWin.hidden = NO;
            gVC.view.alpha = 1;
            gShownUUID = uuid;
            gPreview = preview;
            [gVC animateIn];
            if (!preview) ICStartRing();

            [gTick invalidate];
            gTick = [NSTimer scheduledTimerWithTimeInterval:0.7 repeats:YES block:^(NSTimer *t) {
                (void)t;
                if (gICWin.hidden) gICWin.hidden = NO;
                if (gPreview) return;
                NSString *u = gShownUUID;
                if (u.length == 0) { [t invalidate]; return; }
                @try {
                    NSArray *calls = [gObserver valueForKey:@"calls"];
                    id target = nil;
                    for (id c in calls) {
                        if ([[[c valueForKey:@"UUID"] description] isEqualToString:u]) { target = c; break; }
                    }
                    if (!target) { ICHide(@"通话对象消失"); return; }
                    BOOL ended = NO, conn = NO;
                    @try { ended = [[target valueForKey:@"hasEnded"] boolValue]; } @catch (NSException *e) {}
                    @try { conn  = [[target valueForKey:@"hasConnected"] boolValue]; } @catch (NSException *e) {}
                    if (ended) { ICHide(@"已挂断"); return; }
                    if (conn)  { ICHide(@"已接通，交回系统界面"); return; }
                    // 0.9.376：来电卡刚弹出时 TUCall 可能还没就绪，持续补取号码/联系人名
                    if (gVC.number.length == 0 && !gVC.busy) {
                        NSString *h = ICNumberFallback();
                        if (h.length) {
                            NSString *nm = CACContactNameForNumber(h);
                            gVC.number = h;
                            gVC.name = nm ?: @"";
                            [gVC reloadContent];
                            ICLog(@"补取号码 %@ name=%@", h, nm ?: @"");
                        }
                    }
                } @catch (NSException *e) {}
            }];

            if (preview) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    if (gPreview) ICHide(@"预览超时");
                });
            }
            ICLog(@"显示来电卡 name=%@ number=%@ uuid=%@", name, number, uuid);
        } @catch (NSException *e) {
            ICLog(@"显示异常 %@", e.reason ?: @"?");
        }
    });
}

/// 供 CXCallObserver delegate 喂进来：只看「语音 / 呼入 / 未接通 / 未结束」
static void ICFeed(id call) {
    if (!gInstalled || !call) return;
    if (gPreview) return;   // 预览期间不接真实来电，避免样式预览被打断（0.9.369）
    @try {
        BOOL ended = NO, conn = NO, out = NO, video = NO;
        @try { ended = [[call valueForKey:@"hasEnded"] boolValue]; } @catch (NSException *e) {}
        @try { conn  = [[call valueForKey:@"hasConnected"] boolValue]; } @catch (NSException *e) {}
        @try { out   = [[call valueForKey:@"isOutgoing"] boolValue]; } @catch (NSException *e) {}
        @try { video = [[call valueForKey:@"hasVideo"] boolValue]; } @catch (NSException *e) {}

        NSString *uuid = [[call valueForKey:@"UUID"] description];
        if (uuid.length == 0) return;
        if (ended || conn) {
            if ([uuid isEqualToString:gShownUUID]) ICHide(ended ? @"已结束" : @"已接通");
            return;
        }
        if (video || out) return;   // 视频/呼出 不接管
        if ([uuid isEqualToString:gShownUUID] && gVC && gVC.view.superview) return;

        NSString *handle = ICNumberFromCall(call) ?: @"";
        if (handle.length == 0) {
            // 0.9.376：CXCall 在 iOS 16 不存 handle，改从 TUCallCenter 取号码
            handle = ICNumberFallback() ?: @"";
            if (handle.length) ICLog(@"TUCall 兜底取号 %@", handle);
        }
        NSString *name = handle.length ? CACContactNameForNumber(handle) : nil;
        NSString *sub = handle;
        if (name.length == 0 && handle.length == 0) {
            // 微信等第三方 VoIP 的 CXCall 常常没有 handle：读守护进程镜像的微信来电状态补姓名
            NSDictionary *wx = [NSDictionary dictionaryWithContentsOfFile:
                                @"/var/mobile/Library/CallAssist/wxstate.plist"];
            if ([wx isKindOfClass:[NSDictionary class]]) {
                double ts = [wx[@"ts"] doubleValue];
                double now = [[NSDate date] timeIntervalSince1970];
                BOOL incoming = [wx[@"incoming"] boolValue];
                NSString *phase = [wx[@"phase"] isKindOfClass:[NSString class]] ? wx[@"phase"] : @"";
                if (ts > 0 && now - ts < 15.0 && incoming && [phase isEqualToString:@"ring"]) {
                    id nm = wx[@"name"];
                    if ([nm isKindOfClass:[NSString class]] && [(NSString *)nm length]) name = nm;
                    NSString *kind = [wx[@"kind"] isKindOfClass:[NSString class]] ? wx[@"kind"] : @"voice";
                    sub = [kind isEqualToString:@"video"] ? @"微信视频来电" : @"微信语音来电";
                }
            }
        }
        // 0.9.371：不把号码塞进 name —— 联系人才有姓名，陌生号码走单行显示
        ICPresent(name ?: @"", sub ?: @"", uuid, NO);
    } @catch (NSException *e) {
        ICLog(@"feed 异常 %@", e.reason ?: @"?");
    }
}

#pragma mark - 观察者

@interface CACICDelegate : NSObject
@end
@implementation CACICDelegate
- (void)callObserver:(id)observer callChanged:(id)call {
    (void)observer;
    ICFeed(call);
}
@end

#pragma mark - 调试通知

/// 调试：把来电卡离屏渲染成 PNG（锁屏也能看），落 SpringBoard 可写目录。
static void ICShot(NSString *tag) {
    @try {
        if (!gVC || !gICWin) { ICLog(@"截图失败：卡片不存在"); return; }
        CGSize sz = gICWin.bounds.size;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz];
        UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            @try { [gICWin.layer renderInContext:ctx.CGContext]; }
            @catch (NSException *e) { ICLog(@"render 失败 %@", e.reason ?: @"?"); }
        }];
        NSData *png = UIImagePNGRepresentation(img);
        NSString *fn = [NSString stringWithFormat:@"/var/mobile/Library/Preferences/island-shot-%@.png", tag ?: @"x"];
        if ([png writeToFile:fn atomically:YES]) {
            ICLog(@"截图 %@ bytes=%lu", fn, (unsigned long)png.length);
        } else ICLog(@"截图写入失败");
    } @catch (NSException *e) { ICLog(@"截图异常 %@", e.reason ?: @"?"); }
}

static void ICShotCallback(CFNotificationCenterRef center, void *observer,
                           CFStringRef name, const void *object,
                           CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        ICShot([NSString stringWithFormat:@"%.0f", [[NSDate date] timeIntervalSince1970]]);
    });
}

static void ICTestCallback(CFNotificationCenterRef center, void *observer,
                           CFStringRef name, const void *object,
                           CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    CACIslandCallPreview();
}

void CACIslandCallPreview(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        ICLog(@"调试预览");
        ICPresent(@"测试来电（预览）", @"138 0013 8000", @"IC-TEST-0000", YES);
    });
}

#pragma mark - 恢复默认位置（设置页按钮 0.9.373）

static void ICResetPosCallback(CFNotificationCenterRef center, void *observer,
                               CFStringRef name, const void *object,
                               CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!gVC) return;
        gVC.hasCustomCenter = NO;
        gVC.customCenter = CGPointZero;
        [gVC.view setNeedsLayout];
        [gVC.view layoutIfNeeded];
        if (gVC.edgeView) gVC.edgeView.frame = gVC.card.frame;
        ICLog(@"收到恢复默认位置通知");
    });
}

#pragma mark - 对外

void CACIslandCallInstall(void) {
    if (gInstalled) return;
    if (!CACSharedProcessIsSpringBoard()) return;
    if (![CACPrefs boolForKey:@"islandCallUI" def:NO]) {
        ICLog(@"未启用（islandCallUI=0）");
        return;
    }
    gInstalled = YES;
    ICLog(@"安装（islandCallUI=1）");

    @try {
        Class obsCls = NSClassFromString(@"CXCallObserver");
        if (!obsCls) { ICLog(@"无 CXCallObserver"); return; }
        gDelegate = [CACICDelegate new];
        gObserver = [[obsCls alloc] init];
        SEL sel = NSSelectorFromString(@"setDelegate:queue:");
        if (gObserver && [gObserver respondsToSelector:sel]) {
            NSMethodSignature *sig = [gObserver methodSignatureForSelector:sel];
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setTarget:gObserver]; [inv setSelector:sel];
            id d = gDelegate; id q = dispatch_get_main_queue();
            [inv setArgument:&d atIndex:2]; [inv setArgument:&q atIndex:3];
            [inv invoke];
        }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL, &ICTestCallback,
                                        CFSTR("com.dev.callassiststatusbar.island.test"),
                                        NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL, &ICShotCallback,
                                        CFSTR("com.dev.callassiststatusbar.island.shot"),
                                        NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL, &ICResetPosCallback,
                                        CFSTR("com.dev.callassiststatusbar.island.resetpos"),
                                        NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        // 装好后把「已经在响铃」的语音来电补画出来
        @try {
            NSArray *calls = [gObserver valueForKey:@"calls"];
            for (id c in calls) ICFeed(c);
        } @catch (NSException *e) {}
    } @catch (NSException *e) {
        ICLog(@"安装异常 %@", e.reason ?: @"?");
    }
}
