//
//  CACVideoRing.m
//  视频来电「锁屏自绘提示」—— 换掉不可靠的系统视频来电界面
//
//  设计取舍见 CACVideoRing.h 顶部注释。这里只补充实现层面的几条硬约束：
//
//   1) 只用 NSClassFromString + NSInvocation 调 CallKit / UIKit 私有路径，
//      不 import <CallKit/CallKit.h>、不改 Makefile 的 FRAMEWORKS —— 少一次
//      「框架缺失导致 dylib 加载失败」的机会。
//   2) 窗口绝不 makeKeyAndVisible：SpringBoard 的 key window 只能是它自己的。
//      我们只要 hidden = NO 就能显示，抢 key 会把密码键盘/系统来电顶掉。
//   3) 保活靠 0.7s 的 tick：SpringBoard 有时会重排自己的窗口，重新 hidden=NO 即可。
//   4) 所有 UI 操作都在主线程；CXCallObserver 的回调队列就指定为主队列。
//

#import <UIKit/UIKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <objc/message.h>
#import "CACVideoRing.h"
#import "CACContacts.h"
#import "CACPrefs.h"
#import "CACShared.h"

static NSString *const kVRLogPath =
    @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.videoring.log";

static void VRLog(NSString *fmt, ...) {
    @try {
        va_list ap;
        va_start(ap, fmt);
        NSString *body = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], body];
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
        if (![[NSFileManager defaultManager] fileExistsAtPath:kVRLogPath]) {
            [d writeToFile:kVRLogPath atomically:YES];
        } else {
            NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:kVRLogPath];
            [h seekToEndOfFile];
            [h writeData:d];
            [h closeFile];
        }
    } @catch (NSException *e) { (void)e; }
}

#pragma mark - CallKit 动态调用

/// 通用两参调用（id 返回值）。参数可以是 nil。
/// 返回 __unsafe_unretained，避免 ARC 对 invoke 出来的裸指针做多余 retain。
static id VRInvoke(id target, SEL sel, id a1, id a2) {
    if (!target || !sel) return nil;
    NSMethodSignature *sig = [target methodSignatureForSelector:sel];
    if (!sig) return nil;
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    [inv setTarget:target];
    [inv setSelector:sel];
    if (sig.numberOfArguments > 2 && a1) [inv setArgument:&a1 atIndex:2];
    if (sig.numberOfArguments > 3 && a2) [inv setArgument:&a2 atIndex:3];
    [inv invoke];
    __unsafe_unretained id ret = nil;
    if (sig.methodReturnLength == sizeof(void *)) [inv getReturnValue:&ret];
    return ret;
}

/// 向 CallKit 提交一个动作（接听 / 挂断）。
/// actionName 传 @"CXAnswerCallAction" / @"CXEndCallAction"。
static void VRPerformAction(NSString *actionName, NSString *uuidStr, void (^cb)(BOOL ok, NSString *msg)) {
    @try {
        Class ctlCls = NSClassFromString(@"CXCallController");
        Class actCls = NSClassFromString(actionName);
        Class txCls  = NSClassFromString(@"CXTransaction");
        if (!ctlCls || !actCls || !txCls) {
            VRLog(@"动作失败：缺类 ctl=%d act=%d tx=%d",
                  ctlCls != nil, actCls != nil, txCls != nil);
            if (cb) cb(NO, @"系统不支持");
            return;
        }
        NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:uuidStr];
        if (!uuid) {
            VRLog(@"动作失败：uuid 无效 %@", uuidStr);
            if (cb) cb(NO, @"uuid 无效");
            return;
        }

        id ctl = VRInvoke((id)[ctlCls alloc],
                          NSSelectorFromString(@"initWithQueue:"),
                          dispatch_get_main_queue(), nil);
        if (!ctl) {
            if (cb) cb(NO, @"控制器创建失败");
            return;
        }

        id act = VRInvoke((id)[actCls alloc],
                          NSSelectorFromString(@"initWithCallUUID:"), uuid, nil);
        if (!act) {
            VRLog(@"动作失败：action 创建失败 %@", actionName);
            if (cb) cb(NO, @"动作创建失败");
            return;
        }

        id tx = VRInvoke((id)[txCls alloc],
                         NSSelectorFromString(@"initWithAction:"), act, nil);
        if (!tx) {
            if (cb) cb(NO, @"事务创建失败");
            return;
        }

        SEL req = NSSelectorFromString(@"requestTransaction:completion:");
        NSMethodSignature *sig = [ctl methodSignatureForSelector:req];
        if (!sig) {
            VRLog(@"动作失败：没有 requestTransaction:completion:");
            if (cb) cb(NO, @"系统不支持事务");
            return;
        }

        void (^done)(NSError *) = ^(NSError *err) {
            VRLog(@"事务回调 %@ err=%@", actionName, err ? err.localizedDescription : @"nil");
            if (cb) cb(err == nil, err ? err.localizedDescription : @"");
        };

        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        [inv setTarget:ctl];
        [inv setSelector:req];
        [inv setArgument:&tx atIndex:2];
        [inv setArgument:&done atIndex:3];
        [inv invoke];

        VRLog(@"已提交 %@ uuid=%@", actionName, uuidStr);
    } @catch (NSException *e) {
        VRLog(@"动作异常 %@: %@", actionName, e.reason ?: @"?");
        if (cb) cb(NO, e.reason ?: @"异常");
    }
}

#pragma mark - 通话信息

static NSString *VRProviderIdentifier(id call) {
    NSString *pid = nil;
    @try { pid = [call valueForKey:@"providerIdentifier"]; } @catch (NSException *e) {}
    if (![pid isKindOfClass:[NSString class]] || pid.length == 0) {
        @try {
            id p = [call valueForKey:@"provider"];
            id v = [p valueForKey:@"identifier"];
            if ([v isKindOfClass:[NSString class]]) pid = v;
        } @catch (NSException *e) {}
    }
    return [pid isKindOfClass:[NSString class]] ? pid : @"";
}

static NSString *VRHandleValue(id call) {
    NSString *v = nil;
    @try {
        id h = [call valueForKey:@"handle"];
        id x = [h valueForKey:@"value"];
        if ([x isKindOfClass:[NSString class]]) v = x;
    } @catch (NSException *e) {}
    if (v.length == 0) {
        @try {
            id x = [call valueForKey:@"callerId"];
            if ([x isKindOfClass:[NSString class]]) v = x;
        } @catch (NSException *e) {}
    }
    return v ?: @"";
}

static BOOL VRIsWeChat(NSString *pid) {
    if (pid.length == 0) return NO;
    NSString *p = pid.lowercaseString;
    return [p containsString:@"tencent"] || [p containsString:@"wechat"] || [p containsString:@"xin"];
}

#pragma mark - 唤醒 / 拉起微信 / 铃声

static void VRHide(NSString *why);

/// 锁屏时窗口画出来了但屏幕是黑的，用户什么都看不到 —— 必须自己点亮。
static BOOL VRScreenLocked(void) {
    @try {
        Class c = NSClassFromString(@"SBLockScreenManager");
        id mgr = [c performSelector:@selector(sharedInstance)];
        if (mgr) {
            @try {
                id v = [mgr valueForKey:@"isUILocked"];      // 锁着但屏幕已灭也算
                if (v) return [v boolValue];
            } @catch (NSException *e) {}
            id v = [mgr valueForKey:@"isLockScreenVisible"];
            if (v) return [v boolValue];
        }
    } @catch (NSException *e) {}
    return NO;
}

static void VRWakeScreen(void) {
    @try {
        Class c = NSClassFromString(@"SBBacklightController");
        id bc = [c performSelector:@selector(sharedInstance)];
        SEL sel = NSSelectorFromString(@"turnOnScreenFullyWithBacklightSource:");
        if (bc && [bc respondsToSelector:sel]) {
            NSMethodSignature *sig = [bc methodSignatureForSelector:sel];
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setTarget:bc];
            [inv setSelector:sel];
            NSInteger src = 1;
            [inv setArgument:&src atIndex:2];
            [inv invoke];
            VRLog(@"已请求点亮屏幕");
        } else {
            VRLog(@"SBBacklightController 不可用，无法点亮屏幕");
        }
    } @catch (NSException *e) {
        VRLog(@"点亮屏幕异常 %@", e.reason ?: @"?");
    }
}

/// 自绘卡的「接听」只能把微信拉到前台，真正的接听要用户在微信界面点 ——
/// 微信没有公开 API，硬造 CXAnswerCallAction 也救不了（它压根没上报 CallKit）。
static void VROpenWeChat(void) {
    @try {
        void *h = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices",
                         RTLD_LAZY);
        if (h) {
            typedef int (*LaunchFn)(CFStringRef, Boolean);
            LaunchFn fn = (LaunchFn)dlsym(h, "SBSLaunchApplicationWithIdentifier");
            if (fn) {
                int rc = fn(CFSTR("com.tencent.xin"), false);
                VRLog(@"SBSLaunchApplication 微信 rc=%d", rc);
                return;
            }
            VRLog(@"没找到 SBSLaunchApplicationWithIdentifier");
        }
    } @catch (NSException *e) {}
    @try {
        [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"weixin://"]
                                           options:@{}
                                 completionHandler:nil];
        VRLog(@"openURL weixin:// 已发起");
    } @catch (NSException *e) {
        VRLog(@"拉起微信异常 %@", e.reason ?: @"?");
    }
}

static SystemSoundID gWXRingSound = 0;
static NSTimer      *gWXRingSoundTimer = nil;

static void VRStartWeChatRingtone(void) {
    if (!gWXRingSound) {
        NSURL *u = [NSURL fileURLWithPath:@"/System/Library/Audio/UISounds/New/Sherwood_Forest.caf"];
        AudioServicesCreateSystemSoundID((__bridge CFURLRef)u, &gWXRingSound);
    }
    if (!gWXRingSound) { VRLog(@"铃声创建失败"); return; }
    AudioServicesPlaySystemSound(gWXRingSound);
    if (gWXRingSoundTimer) [gWXRingSoundTimer invalidate];
    gWXRingSoundTimer = [NSTimer scheduledTimerWithTimeInterval:2.4 repeats:YES block:^(NSTimer *t) {
        (void)t;
        AudioServicesPlaySystemSound(gWXRingSound);
    }];
    VRLog(@"微信来电铃声开始");
}

static void VRStopWeChatRingtone(void) {
    if (gWXRingSoundTimer) { [gWXRingSoundTimer invalidate]; gWXRingSoundTimer = nil; }
}

#pragma mark - 来电卡视图

@interface CACVRViewController : UIViewController
@property (nonatomic, copy)   NSString *uuid;
@property (nonatomic, copy)   NSString *appName;
@property (nonatomic, copy)   NSString *displayName;
@property (nonatomic, copy)   NSString *subtitle;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, assign) BOOL wechat;   // 微信来电：接听=拉起微信，不走 CXAnswerCallAction

@property (nonatomic, strong) UIVisualEffectView *blur;
@property (nonatomic, strong) UIView      *dim;
@property (nonatomic, strong) UILabel     *appLabel;
@property (nonatomic, strong) UIView      *avatar;
@property (nonatomic, strong) UILabel     *avatarLabel;
@property (nonatomic, strong) UILabel     *nameLabel;
@property (nonatomic, strong) UILabel     *subLabel;
@property (nonatomic, strong) UILabel     *statusLabel;
@property (nonatomic, strong) UIButton    *declineBtn;
@property (nonatomic, strong) UIButton    *answerBtn;
@property (nonatomic, strong) UILabel     *declineCaption;
@property (nonatomic, strong) UILabel     *answerCaption;
@end

@implementation CACVRViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    UIBlurEffect *eff = [UIBlurEffect effectWithStyle:UIBlurEffectStyleDark];
    self.blur = [[UIVisualEffectView alloc] initWithEffect:eff];
    self.blur.frame = self.view.bounds;
    self.blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.blur];

    self.dim = [[UIView alloc] initWithFrame:self.view.bounds];
    self.dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    self.dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.dim];

    self.appLabel = [UILabel new];
    self.appLabel.textAlignment = NSTextAlignmentCenter;
    self.appLabel.textColor = [UIColor colorWithWhite:1 alpha:0.72];
    self.appLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    [self.view addSubview:self.appLabel];

    self.avatar = [UIView new];
    self.avatar.backgroundColor = [UIColor colorWithRed:0.03 green:0.76 blue:0.38 alpha:1.0];
    self.avatar.layer.cornerRadius = 62;
    self.avatar.layer.masksToBounds = YES;
    [self.view addSubview:self.avatar];

    self.avatarLabel = [UILabel new];
    self.avatarLabel.textAlignment = NSTextAlignmentCenter;
    self.avatarLabel.textColor = [UIColor whiteColor];
    self.avatarLabel.font = [UIFont systemFontOfSize:52 weight:UIFontWeightRegular];
    [self.avatar addSubview:self.avatarLabel];

    self.nameLabel = [UILabel new];
    self.nameLabel.textAlignment = NSTextAlignmentCenter;
    self.nameLabel.textColor = [UIColor whiteColor];
    self.nameLabel.font = [UIFont systemFontOfSize:36 weight:UIFontWeightSemibold];
    self.nameLabel.adjustsFontSizeToFitWidth = YES;
    self.nameLabel.minimumScaleFactor = 0.5;
    [self.view addSubview:self.nameLabel];

    self.subLabel = [UILabel new];
    self.subLabel.textAlignment = NSTextAlignmentCenter;
    self.subLabel.textColor = [UIColor colorWithWhite:1 alpha:0.62];
    self.subLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightRegular];
    self.subLabel.adjustsFontSizeToFitWidth = YES;
    self.subLabel.minimumScaleFactor = 0.7;
    [self.view addSubview:self.subLabel];

    self.statusLabel = [UILabel new];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.textColor = [UIColor colorWithWhite:1 alpha:0.75];
    self.statusLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightRegular];
    self.statusLabel.text = @"";
    [self.view addSubview:self.statusLabel];

    self.declineBtn = [self roundButtonWithColor:[UIColor colorWithRed:1.0 green:0.23 blue:0.19 alpha:1]
                                          symbol:@"phone.down.fill"
                                         caption:@"拒绝"
                                        selector:@selector(onDecline)];
    self.answerBtn  = [self roundButtonWithColor:[UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:1]
                                          symbol:@"phone.fill"
                                         caption:@"接听"
                                        selector:@selector(onAnswer)];

    [self reloadContent];
}

- (UIButton *)roundButtonWithColor:(UIColor *)color
                            symbol:(NSString *)symbol
                           caption:(NSString *)caption
                          selector:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = color;
    b.layer.cornerRadius = 40;
    b.layer.masksToBounds = YES;
    UIImage *img = [UIImage systemImageNamed:symbol];
    if (img) {
        [b setImage:img forState:UIControlStateNormal];
        b.tintColor = [UIColor whiteColor];
        b.imageView.contentMode = UIViewContentModeScaleAspectFit;
    } else {
        [b setTitle:caption forState:UIControlStateNormal];
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    }
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];

    UILabel *cap = [UILabel new];
    cap.text = caption;
    cap.textAlignment = NSTextAlignmentCenter;
    cap.textColor = [UIColor colorWithWhite:1 alpha:0.72];
    cap.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
    cap.tag = 9001;
    [self.view addSubview:cap];
    objc_setAssociatedObject(b, "vr.caption", cap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return b;
}

- (void)reloadContent {
    self.appLabel.text = self.appName.length ? self.appName : @"视频通话";
    self.nameLabel.text = self.displayName.length ? self.displayName : @"未知来电";
    self.subLabel.text = self.subtitle;
    NSString *first = self.displayName.length ? [self.displayName substringToIndex:1] : @"?";
    self.avatarLabel.text = first;
    self.statusLabel.text = @"";
    self.busy = NO;
    [self.view setNeedsLayout];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat W = b.size.width;
    CGFloat H = b.size.height;
    CGFloat safeTop = self.view.safeAreaInsets.top;
    CGFloat safeBottom = self.view.safeAreaInsets.bottom;
    if (safeTop < 20) safeTop = 44;

    self.blur.frame = b;
    self.dim.frame = b;

    self.appLabel.frame = CGRectMake(24, safeTop + 26, W - 48, 22);

    CGFloat av = 124;
    self.avatar.frame = CGRectMake((W - av) / 2, safeTop + 76, av, av);
    self.avatar.layer.cornerRadius = av / 2;
    self.avatarLabel.frame = CGRectMake(0, 0, av, av);

    CGFloat nameY = CGRectGetMaxY(self.avatar.frame) + 34;
    self.nameLabel.frame = CGRectMake(32, nameY, W - 64, 44);
    self.subLabel.frame  = CGRectMake(40, nameY + 50, W - 80, 22);

    CGFloat btn = 80;
    CGFloat gap = 96;
    CGFloat by = H - safeBottom - 132;
    self.declineBtn.frame = CGRectMake(W / 2 - gap / 2 - btn, by, btn, btn);
    self.answerBtn.frame  = CGRectMake(W / 2 + gap / 2,       by, btn, btn);
    self.declineBtn.layer.cornerRadius = btn / 2;
    self.answerBtn.layer.cornerRadius  = btn / 2;

    UILabel *dc = objc_getAssociatedObject(self.declineBtn, "vr.caption");
    UILabel *ac = objc_getAssociatedObject(self.answerBtn,  "vr.caption");
    dc.frame = CGRectMake(self.declineBtn.frame.origin.x, by + btn + 10, btn, 18);
    ac.frame = CGRectMake(self.answerBtn.frame.origin.x,  by + btn + 10, btn, 18);

    self.statusLabel.frame = CGRectMake(30, by - 46, W - 60, 20);
}

- (void)animateIn {
    self.view.alpha = 0;
    CGAffineTransform t = CGAffineTransformMakeTranslation(0, 26);
    self.view.transform = t;
    [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.view.alpha = 1;
        self.view.transform = CGAffineTransformIdentity;
    } completion:nil];

    // 接听键轻微呼吸，提示「可以点」
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    pulse.fromValue = @1.0;
    pulse.toValue   = @1.06;
    pulse.duration  = 0.9;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    [self.answerBtn.layer addAnimation:pulse forKey:@"vr.pulse"];
}

- (void)onDecline {
    if (self.busy) return;
    self.busy = YES;
    if (self.wechat) {
        // 微信没有可调的挂断接口：这里只收起自绘卡，微信自己的响铃/界面不受影响
        self.statusLabel.text = @"已拒绝";
        VRLog(@"微信来电：拒绝（收起自绘卡）");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ VRHide(@"微信来电-已拒绝"); });
        return;
    }
    self.statusLabel.text = @"正在挂断…";
    VRLog(@"用户点拒绝 uuid=%@", self.uuid);
    __weak typeof(self) weakSelf = self;
    VRPerformAction(@"CXEndCallAction", self.uuid, ^(BOOL ok, NSString *msg) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) {
                weakSelf.busy = NO;
                weakSelf.statusLabel.text = [NSString stringWithFormat:@"挂断失败：%@", msg ?: @"未知"];
            }
        });
    });
}

- (void)onAnswer {
    if (self.busy) return;
    self.busy = YES;
    if (self.wechat) {
        self.statusLabel.text = @"正在打开微信…";
        VRLog(@"微信来电：接听 -> 拉起微信");
        VROpenWeChat();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ VRHide(@"微信来电-已接听"); });
        return;
    }
    self.statusLabel.text = @"正在接听…";
    VRLog(@"用户点接听 uuid=%@", self.uuid);
    __weak typeof(self) weakSelf = self;
    VRPerformAction(@"CXAnswerCallAction", self.uuid, ^(BOOL ok, NSString *msg) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) {
                weakSelf.busy = NO;
                weakSelf.statusLabel.text = [NSString stringWithFormat:@"接听失败：%@", msg ?: @"未知"];
            }
        });
    });
}

@end

/// 前向声明（VRShow / 测试回调都在定义之前用）
static void VRPresent(NSString *appName, NSString *name, NSString *sub,
                      NSString *uuid, BOOL isTest, BOOL wechat);

#pragma mark - 观察者

/// CXCallObserverDelegate。只用 id + KVC，不 import CallKit。
@interface CACVRDelegate : NSObject
@end

@implementation CACVRDelegate
- (void)callObserver:(id)observer callChanged:(id)call {
    (void)observer;
    CACVideoRingFeed(call);
}
@end

/// 调试入口：`notifyutil -p com.dev.callassiststatusbar.vrtest` 立刻预览来电卡。
/// 真实来电不可控，样式/层级/排版得先能自检，不然每次都要等别人打电话。
static void VRTestCallback(CFNotificationCenterRef center, void *observer,
                           CFStringRef name, const void *object,
                           CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        VRLog(@"测试触发");
        VRPresent(@"微信视频通话（预览）", @"测试来电", @"仅预览样式，30 秒后自动收起",
                  @"VR-TEST-0000", YES, NO);
    });
}

#pragma mark - 窗口 / 状态

static id             gObserver   = nil;
static id             gDelegate   = nil;
static UIWindow      *gHostWindow = nil;   // 来电卡当前挂在哪个系统窗口上
static CACVRViewController *gVC   = nil;
static NSString      *gShownUUID  = nil;
static BOOL           gShownIsTest = NO;
static BOOL           gShownWeChat = NO;
static NSTimeInterval gWXShownTs   = 0;
static NSTimer       *gTick       = nil;
static NSTimer       *gRingTimer  = nil;   // ★ v0.9.241 持续震动（待接听期间）
static BOOL           gInstalled  = NO;

/// ★ v0.9.239：不再自建 UIWindow，直接挂到「系统当前最上层的全屏窗口」上。
///   0.9.232~234 用自建 UIWindow（level 2000 万），真机上出现「卡没画出来、
///   原生界面又被压住」—— SpringBoard 对非系统窗口有自己的排序与回收逻辑。
///   挂到已有窗口就没有层级问题：它在哪层我们就在哪层，再 bringToFront。
static UIWindow *VRHostWindow(void) {
    @try {
        NSMutableArray *wins = [NSMutableArray array];
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]])
                [wins addObjectsFromArray:((UIWindowScene *)sc).windows];
        }
        if (wins.count == 0)
            [wins addObjectsFromArray:[UIApplication sharedApplication].windows];

        CGSize screen = [UIScreen mainScreen].bounds.size;

        // ★ 绝不能挂到插件自己的 CACFloatWindow 上：它重写了 hitTest，只让那个
        //   小方块吃触摸，其余全穿透 —— 来电卡的接听/拒绝按钮会完全点不动。
        //   所以第一轮排除类名以 CAC 开头的窗口；实在没有系统窗口才退回（至少能看见）。
        for (int pass = 0; pass < 2; pass++) {
            UIWindow *best = nil;
            CGFloat bestLevel = -1e9;
            for (UIWindow *w in wins) {
                if (w.hidden || w.alpha < 0.05) continue;
                if (w.bounds.size.width < screen.width - 1.0) continue;   // 只要全屏窗口
                // ★ v0.9.253：SBRecordingIndicatorWindow / 状态条这类窗口宽度是全屏、
                //   高度只有几十点，挂上去卡会被裁掉。必须要求「真正全屏」。
                if (w.bounds.size.height < screen.height * 0.85) continue;
                if (pass == 0 && [NSStringFromClass([w class]) hasPrefix:@"CAC"]) continue;
                if (w.windowLevel > bestLevel) { bestLevel = w.windowLevel; best = w; }
            }
            if (best) return best;
        }
        return nil;
    } @catch (NSException *e) {
        VRLog(@"取宿主窗口异常 %@", e.reason ?: @"?");
        return nil;
    }
}


static id VRCallByUUID(NSString *uuid) {
    if (uuid.length == 0) return nil;
    @try {
        NSArray *calls = [gObserver valueForKey:@"calls"];
        for (id c in calls) {
            NSString *u = [[c valueForKey:@"UUID"] description];
            if ([u isEqualToString:uuid]) return c;
        }
    } @catch (NSException *e) {}
    return nil;
}

#pragma mark - 待接听震动

static void VRStopRingLoop(void);

/// ★ v0.9.241：微信视频来电走 CallKit 时，系统那条视频界面是坏的（黑屏），
///   连带「来电铃声/震动」也只响一下 —— 用户看到卡了，但手机安静下来，
///   等于不知道还在响。这里在来电卡显示期间自己按系统来电节奏循环震动，
///   直到接听/挂断/超时收起；测试预览不震。
static void VRStartRingLoop(void) {
    VRStopRingLoop();
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
    gRingTimer = [NSTimer scheduledTimerWithTimeInterval:1.8 repeats:YES block:^(NSTimer *t) {
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
    }];
    VRLog(@"开始持续震动（1.8s/次，待接听）");
}

static void VRStopRingLoop(void) {
    if (!gRingTimer) return;
    [gRingTimer invalidate];
    gRingTimer = nil;
    VRLog(@"停止震动");
}

static void VRHide(NSString *why) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!gVC || !gVC.view.superview) {
            gShownUUID = nil; gShownIsTest = NO; gHostWindow = nil;
            gShownWeChat = NO; VRStopWeChatRingtone();
            return;
        }
        VRLog(@"收起来电卡（%@）", why ?: @"?");
        gShownUUID = nil;
        gHostWindow = nil;
        gShownWeChat = NO;
        VRStopRingLoop();
        VRStopWeChatRingtone();
        [gTick invalidate];
        gTick = nil;
        UIView *ov = gVC.view;
        [UIView animateWithDuration:0.18 animations:^{
            ov.alpha = 0;
        } completion:^(BOOL f) {
            if (gShownUUID.length > 0) { ov.alpha = 1; return; }   // 期间又来了一通
            [ov removeFromSuperview];
            ov.alpha = 1;
            gShownIsTest = NO;
        }];
    });
}

/// 把「谁打来的」解析成三段文字，再交给 VRPresent 画出来。
static void VRShow(id call, NSString *uuid) {
    NSString *pid    = VRProviderIdentifier(call);
    NSString *handle = VRHandleValue(call);
    BOOL wx = VRIsWeChat(pid);

    NSString *appName = wx ? @"微信视频通话" : @"视频通话";
    if (!wx && pid.length) {
        NSString *last = [[pid componentsSeparatedByString:@"."] lastObject];
        if (last.length && ![last isEqualToString:@"xin"]) {
            appName = [NSString stringWithFormat:@"%@ 视频通话", last];
        }
    }

    NSString *name = nil;
    if (handle.length) name = CACContactNameForNumber(handle);
    if (name.length == 0) name = handle;
    if (name.length == 0) name = @"未知来电";

    NSString *sub = nil;
    if (handle.length && ![name isEqualToString:handle]) sub = handle;
    if (sub.length == 0) sub = wx ? @"微信" : @"来电";

    VRPresent(appName, name, sub, uuid, NO, NO);
}

static void VRPresent(NSString *appName, NSString *name, NSString *sub,
                      NSString *uuid, BOOL isTest, BOOL wechat) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIWindow *host = VRHostWindow();
            if (!host) { VRLog(@"没有可用的系统窗口，来电卡无法显示"); return; }

            if (!gVC) gVC = [CACVRViewController new];
            gVC.uuid        = uuid;
            gVC.appName     = appName;
            gVC.displayName = name;
            gVC.subtitle    = sub;
            gVC.wechat      = wechat;
            [gVC reloadContent];

            UIView *ov = gVC.view;
            if (ov.superview != host) {
                [ov removeFromSuperview];
                ov.frame = host.bounds;
                ov.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                      UIViewAutoresizingFlexibleHeight;
                [host addSubview:ov];
            }
            ov.alpha = 1;
            [host bringSubviewToFront:ov];

            gHostWindow  = host;
            gShownUUID   = uuid;
            gShownIsTest = isTest;
            gShownWeChat = wechat;
            [gVC animateIn];

            // 真来电才震动；预览不震
            if (!isTest) VRStartRingLoop();
            // ★ 微信来电在锁屏时微信自己不响（连震动都没有），铃声必须由我们补。
            //   解锁时微信界面/铃声可能正常，再响一遍会双重奏 —— 只锁屏响铃。
            if (wechat) {
                // 锁屏时屏幕常是灭的：必须先点亮，否则卡画出来也看不见。
                VRWakeScreen();
                if (VRScreenLocked()) VRStartWeChatRingtone();
                VRLog(@"微信来电卡 locked=%d", (int)VRScreenLocked());
            }

            if (isTest) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    if (gShownIsTest && [gShownUUID isEqualToString:uuid]) VRHide(@"测试超时");
                });
            }
            // ★ 微信进程可能被系统回收、状态通知也可能丢；卡是全屏的，
            //   不设上限会把锁屏/桌面永久盖住 —— 60 秒强制收。
            if (wechat) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(60 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    if (gShownWeChat && [gShownUUID isEqualToString:uuid]) VRHide(@"微信来电超时");
                });
            }

            NSMutableString *winDesc = [NSMutableString string];
            @try {
                for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                    if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                    for (UIWindow *w in ((UIWindowScene *)sc).windows)
                        [winDesc appendFormat:@"%@(%.0f,%.0fx%.0f,h=%d) ",
                         NSStringFromClass([w class]), w.windowLevel,
                         w.bounds.size.width, w.bounds.size.height, (int)w.hidden];
                }
            } @catch (NSException *e) {}
            VRLog(@"显示来电卡 app=%@ name=%@ sub=%@ uuid=%@ host=%@ level=%.0f windows=[%@]",
                  appName, name, sub, uuid, NSStringFromClass([host class]), host.windowLevel, winDesc);

            [gTick invalidate];
            gTick = [NSTimer scheduledTimerWithTimeInterval:0.7 repeats:YES block:^(NSTimer *t) {
                NSString *u = gShownUUID;
                if (u.length == 0) { [t invalidate]; return; }

                // 系统可能重建窗口 / 把别的视图贴到我们上面：重新挂一次并置顶。
                UIWindow *h = VRHostWindow();
                if (h) {
                    if (gVC.view.superview != h) {
                        [gVC.view removeFromSuperview];
                        gVC.view.frame = h.bounds;
                        [h addSubview:gVC.view];
                        VRLog(@"宿主窗口变化，重新挂载 -> %@", NSStringFromClass([h class]));
                    }
                    [h bringSubviewToFront:gVC.view];
                    gHostWindow = h;
                }

                if (gShownIsTest) return;
                if (gShownWeChat) return;   // 微信来电没有 CXCall，靠状态通知收起
                id c = VRCallByUUID(u);
                if (!c) { VRHide(@"通话对象消失"); return; }
                BOOL ended = NO, conn = NO;
                @try { ended = [[c valueForKey:@"hasEnded"] boolValue]; } @catch (NSException *e) {}
                @try { conn  = [[c valueForKey:@"hasConnected"] boolValue]; } @catch (NSException *e) {}
                if (ended) { VRHide(@"已挂断"); return; }
                if (conn)  { VRHide(@"已接通，交回系统界面"); return; }
            }];
        } @catch (NSException *e) {
            VRLog(@"显示异常 %@", e.reason ?: @"?");
        }
    });
}

#pragma mark - 对外

void CACVideoRingFeed(id call) {
    if (!gInstalled || !call) return;
    @try {
        NSString *uuid = [[call valueForKey:@"UUID"] description];
        if (uuid.length == 0) return;

        BOOL ended = NO, conn = NO, out = NO, video = NO;
        @try { ended = [[call valueForKey:@"hasEnded"]     boolValue]; } @catch (NSException *e) {}
        @try { conn  = [[call valueForKey:@"hasConnected"] boolValue]; } @catch (NSException *e) {}
        @try { out   = [[call valueForKey:@"isOutgoing"]   boolValue]; } @catch (NSException *e) {}
        @try { video = [[call valueForKey:@"hasVideo"]     boolValue]; } @catch (NSException *e) {}

        NSString *pid = VRProviderIdentifier(call);
        VRLog(@"CALL video=%d out=%d conn=%d ended=%d provider=%@ handle=%@ uuid=%@",
              (int)video, (int)out, (int)conn, (int)ended, pid, VRHandleValue(call), uuid);

        if (ended || conn) {
            if ([uuid isEqualToString:gShownUUID]) VRHide(ended ? @"已结束" : @"已接通");
            return;
        }
        if (!video || out) return;
        // ★ v0.9.235：默认交回系统/微信原生来电界面。
        //   0.9.232 起这里默认自绘全屏来电卡，结果在部分机型上把微信视频来电
        //   原本的锁屏/解锁提示整块盖掉（卡没画出来、原生界面又被压在下面）。
        //   官方原版并不接管视频来电界面，原生提示是正常的；所以默认关闭，
        //   只有显式写入 videoRingUI=1 才启用这套兜底卡。
        if (![CACPrefs boolForKey:@"videoRingUI" def:YES]) return;
        if ([uuid isEqualToString:gShownUUID] &&
            gVC && gVC.view.superview) return;

        VRShow(call, uuid);
    } @catch (NSException *e) {
        VRLog(@"feed 异常 %@", e.reason ?: @"?");
    }
}

BOOL CACVideoRingIsShowing(void) {
    return (gShownUUID.length > 0 && gVC && gVC.view.superview);
}

#pragma mark - 微信来电（v0.9.253）

#define kWXStateMirror @"/var/mobile/Library/CallAssist/wxstate.plist"
static NSTimeInterval gWXMirrorMtime = 0;

void CACVideoRingShowWeChat(NSString *name, NSString *kind) {
    NSString *nm = name.length ? name : @"微信来电";
    NSString *app = @"微信来电";
    if ([kind isEqualToString:@"video"]) app = @"微信视频通话";
    else if ([kind isEqualToString:@"voice"]) app = @"微信语音通话";
    NSString *uuid = [NSString stringWithFormat:@"WX-%.0f", [[NSDate date] timeIntervalSince1970]];
    VRLog(@"微信来电卡 name=%@ kind=%@", nm, kind ?: @"?");
    VRPresent(app, nm, @"微信", uuid, NO, YES);
}

void CACVideoRingHideForWeChat(void) {
    if (gShownWeChat) VRHide(@"微信状态结束");
}

/// 读守护进程镜像出来的微信状态：
///   phase=ring    → 弹出锁屏来电卡（只对 incoming）
///   phase=talking → 已接通，收起卡
///   phase=idle    → 已结束，收起卡
static void VRHandleWXState(void) {
    @try {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kWXStateMirror];
        if (![d isKindOfClass:[NSDictionary class]]) return;
        double ts = [d[@"ts"] doubleValue];
        double now = [[NSDate date] timeIntervalSince1970];
        if (ts <= 0 || now - ts > 120) return;

        NSString *phase = [d[@"phase"] isKindOfClass:[NSString class]] ? d[@"phase"] : @"idle";
        BOOL incoming = [d[@"incoming"] boolValue];
        NSString *nm = [d[@"name"] isKindOfClass:[NSString class]] ? d[@"name"] : nil;
        NSString *kd = [d[@"kind"] isKindOfClass:[NSString class]] ? d[@"kind"] : nil;
        VRLog(@"微信状态 phase=%@ name=%@ kind=%@ incoming=%d ts=%.0f",
              phase, nm ?: @"-", kd ?: @"-", (int)incoming, ts);

        if ([phase isEqualToString:@"ring"] && incoming) {
            if (gShownWeChat && CACVideoRingIsShowing()) return;
            if (fabs(ts - gWXShownTs) < 1.0 && CACVideoRingIsShowing()) return;
            gWXShownTs = ts;
            CACVideoRingShowWeChat(nm, kd);
        } else if (gShownWeChat) {
            VRHide([NSString stringWithFormat:@"微信状态=%@", phase]);
        }
    } @catch (NSException *e) {
        VRLog(@"微信状态处理异常 %@", e.reason ?: @"?");
    }
}

static void VRWXStateCallback(CFNotificationCenterRef center, void *observer,
                              CFStringRef name, const void *object,
                              CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{ VRHandleWXState(); });
}

void CACVideoRingInstall(void) {
    if (gInstalled) return;
    if (!CACSharedProcessIsSpringBoard()) return;
    // ★ v0.9.235：默认不安装。官方原版从不接管视频来电界面，
    //   微信/系统自己的锁屏与解锁提示本来就是好的；继续挂一层 2000 万层级的
    //   全屏窗口只会增加「原生界面被盖住」的风险。
    //   需要自绘卡兜底时，在偏好里写 videoRingUI=1。
    if (![CACPrefs boolForKey:@"videoRingUI" def:YES]) {
        VRLog(@"已跳过：videoRingUI 被显式关闭");
        return;
    }
    gInstalled = YES;

    @try {
        Class obsCls = NSClassFromString(@"CXCallObserver");
        if (!obsCls) { VRLog(@"没有 CXCallObserver"); return; }
        gDelegate = [CACVRDelegate new];
        gObserver = [[obsCls alloc] init];
        if (!gObserver) { VRLog(@"CXCallObserver 创建失败"); return; }

        SEL sel = NSSelectorFromString(@"setDelegate:queue:");
        if ([gObserver respondsToSelector:sel]) {
            NSMethodSignature *sig = [gObserver methodSignatureForSelector:sel];
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setTarget:gObserver];
            [inv setSelector:sel];
            id d = gDelegate;
            id q = dispatch_get_main_queue();
            [inv setArgument:&d atIndex:2];
            [inv setArgument:&q atIndex:3];
            [inv invoke];
        }

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        &VRTestCallback,
                                        CFSTR("com.dev.callassiststatusbar.vrtest"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        // ★ v0.9.253：微信来电。Darwin 通知在部分 rootless 环境会丢，
        //   再加一条 1s 的 mtime 轮询兜底（只 stat 一个文件，开销可忽略）。
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        &VRWXStateCallback,
                                        CFSTR("com.dev.callassiststatusbar.wxstate.ready"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
            (void)t;
            NSDictionary *attr = [[NSFileManager defaultManager]
                                  attributesOfItemAtPath:kWXStateMirror error:NULL];
            if (!attr) return;
            NSTimeInterval m = [attr[NSFileModificationDate] timeIntervalSince1970];
            if (m <= gWXMirrorMtime + 0.01) return;
            gWXMirrorMtime = m;
            VRHandleWXState();
        }];

        // ★ 预览触发（文件版）：Darwin 通知在部分 rootless 环境发不进去，
        //   所以同时留一个文件通道 —— 把 vrtest.trigger 放进去，2 秒内就会弹预览卡。
        //   只在启动后 10 分钟内轮询（300 × 2s），之后自动停，不长期耗电。
        __block int probeTicks = 0;
        [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *t) {
            probeTicks++;
            if (probeTicks > 300) { [t invalidate]; return; }
            NSString *p = @"/var/mobile/Library/CallAssist/vrtest.trigger";
            if (![[NSFileManager defaultManager] fileExistsAtPath:p]) return;
            [[NSFileManager defaultManager] removeItemAtPath:p error:nil];
            VRLog(@"文件触发预览");
            VRPresent(@"微信视频通话（预览）", @"测试来电",
                      @"仅预览样式，30 秒后自动收起", @"VR-TEST-0000", YES, NO);
        }];

        // 装好后先把「已经在响铃」的视频通话补画出来（respring / 插件重装常见）
        @try {
            NSArray *calls = [gObserver valueForKey:@"calls"];
            VRLog(@"安装完成，当前通话 %lu 个", (unsigned long)calls.count);
            for (id c in calls) CACVideoRingFeed(c);
        } @catch (NSException *e) {}
    } @catch (NSException *e) {
        VRLog(@"安装异常 %@", e.reason ?: @"?");
    }
}
