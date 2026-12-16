//
//  CACAudioRoute.m
//  通话音频输出（来电 / 拨出 分别指定：跟随系统 / 听筒 / 免提）
//
//  ★ v0.9.210 重写。0.9.209 在真机上「拨出免提」没生效，原因有两层：
//    1. 日志只写 /var/mobile/Media —— InCallService 有沙盒（probe 里 media=0），
//       一条都没落下，所以之前完全看不到走到了哪一步。
//    2. 系统蜂窝通话的音频路由不在 UI 进程的 AVAudioSession 上。InCallService 里
//       的 [AVAudioSession sharedInstance] 只管它自己那条 client，真正的话音
//       路由在 callservicesd / mediaserverd。只调 overrideOutputAudioPort 是
//       不可能把外放抢过来的。
//
//  现在按「从官方到私有」的顺序逐层尝试，每一步都记日志：
//    A. TUCallCenter -setAudioRoute:forCall:（通话 UI 自己切路由走的就是这条）
//    B. AVSystemController setAttribute:forKey:@"AudioHardwareControlFlags"
//    C. AVAudioSession setCategory + overrideOutputAudioPort（旧实现，留作兜底）
//
//  另外把「什么时候算接通」从 CXCallObserver 改成「轮询 TUCallCenter」优先：
//  InCallService 里 TUCallCenter 是权威的，CXCallObserver 在部分进程回调并不稳。
//

#import "CACAudioRoute.h"
#import "CACPrefs.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>

// 全是运行时探测出来的私有选择器，ARC 无法静态判断，这条告警没有意义。
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"

static NSString *const kRouteInKey  = @"audioRouteIn";    // 来电
static NSString *const kRouteOutKey = @"audioRouteOut";   // 拨出

static id       gRouteCenter      = nil;   // TUCallCenter sharedInstance
static id       gRouteLastCall    = nil;   // 上一 tick 看到的通话
static NSTimer *gRouteTimer       = nil;
static NSString *gRouteAppliedUUID = nil;  // 这一通已经应用过的 uuid
static BOOL     gRouteDumped      = NO;    // 类方法表只 dump 一次
static BOOL     gRouteTappedOnce  = NO;    // 这通电话是否已经点过界面上的免提键
static BOOL     gForceSpeakerThisCall = NO; // ★ 免提接听：本通强制免提（接听前打标记）

#pragma mark - 日志（多路径）

static void CACRouteLog(NSString *fmt, ...) {
    @autoreleasepool {
        va_list ap;
        va_start(ap, fmt);
        NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);

        NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"?";
        NSString *line = [NSString stringWithFormat:@"%.0f [route] <%@> %@\n",
                          [[NSDate date] timeIntervalSince1970], pname, s ?: @""];
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];

        // ★ InCallService 沙盒只能写自己容器 tmp；Media 作为额外备份（可能失败）
        NSArray<NSString *> *paths = @[
            [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-route.log"],
            @"/var/mobile/Media/cac-route.log",
        ];
        for (NSString *p in paths) {
            @try {
                NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
                if (fh) {
                    [fh seekToEndOfFile];
                    [fh writeData:d];
                    [fh closeFile];
                } else {
                    [d writeToFile:p atomically:YES];
                }
            } @catch (NSException *e) {}
        }
    }
}

#pragma mark - 偏好

/// 0=跟随系统 1=听筒 2=免提
static NSInteger CACRoutePref(BOOL outgoing) {
    NSInteger v = [CACPrefs intForKey:(outgoing ? kRouteOutKey : kRouteInKey) def:0];
    if (v != 0 && v != 1 && v != 2) v = 0;
    return v;
}

static NSString *CACRouteLabel(NSInteger r) {
    return r == 1 ? @"听筒" : (r == 2 ? @"免提" : @"跟随系统");
}

#pragma mark - 运行时 API 探测

static NSString *CACRouteMethodList(Class c, BOOL classSide) {
    if (!c) return @"(无类)";
    unsigned int n = 0;
    Method *ms = class_copyMethodList(classSide ? object_getClass(c) : c, &n);
    NSMutableArray<NSString *> *arr = [NSMutableArray array];
    for (unsigned int i = 0; i < n; i++) {
        NSString *s = NSStringFromSelector(method_getName(ms[i]));
        NSString *l = s.lowercaseString;
        if ([l containsString:@"route"] || [l containsString:@"audio"] ||
            [l containsString:@"speaker"] || [l containsString:@"connected"] ||
            [l containsString:@"frontmost"] || [l containsString:@"currentcall"]) {
            [arr addObject:s];
        }
    }
    if (ms) free(ms);
    return arr.count ? [arr componentsJoinedByString:@", "] : @"(无匹配)";
}

/// 一次把关键类的方法表写进日志 —— 真机跑一次就知道到底有哪些私有入口可用，
/// 不用再靠猜。
static void CACRouteDumpAPIs(void) {
    if (gRouteDumped) return;
    gRouteDumped = YES;

    NSArray<NSString *> *names = @[ @"TUCallCenter", @"TUCall", @"TURoute",
                                    @"TURouteController", @"PHCall",
                                    @"TUAudioDeviceController", @"TUAudioDevice",
                                    @"AVSystemController", @"PHAudioControlsButton" ];
    for (NSString *n in names) {
        Class c = NSClassFromString(n);
        if (!c) { CACRouteLog(@"[api] %@ = 不存在", n); continue; }
        CACRouteLog(@"[api] %@ 实例方法: %@", n, CACRouteMethodList(c, NO));
        NSString *cm = CACRouteMethodList(c, YES);
        if (![cm isEqualToString:@"(无匹配)"])
            CACRouteLog(@"[api] %@ 类方法: %@", n, cm);
    }

    // AVSystemController 在 Celestial 里，先 dlopen 再找类
    if (!NSClassFromString(@"AVSystemController")) {
        void *h = dlopen("/System/Library/PrivateFrameworks/Celestial.framework/Celestial",
                         RTLD_NOW | RTLD_GLOBAL);
        CACRouteLog(@"[api] dlopen Celestial = %s", h ? "OK" : dlerror());
        Class c = NSClassFromString(@"AVSystemController");
        if (c) CACRouteLog(@"[api] dlopen 后 AVSystemController 实例方法: %@",
                           CACRouteMethodList(c, NO));
    }
}

#pragma mark - 取通话对象

static id CACRouteCenter(void) {
    static BOOL tried = NO;
    if (tried) return gRouteCenter;
    tried = YES;
    @try {
        Class c = NSClassFromString(@"TUCallCenter");
        if (c && [c respondsToSelector:@selector(sharedInstance)])
            gRouteCenter = [c performSelector:@selector(sharedInstance)];
    } @catch (NSException *e) {}
    if (!gRouteCenter) CACRouteLog(@"[call] TUCallCenter 取不到（类=%@）",
                                   NSClassFromString(@"TUCallCenter") ? @"有" : @"无");
    return gRouteCenter;
}

static id CACRouteCurrentCall(void) {
    id center = CACRouteCenter();
    if (!center) return nil;
    id call = nil;
    @try {
        if ([center respondsToSelector:@selector(frontmostCall)])
            call = [center performSelector:@selector(frontmostCall)];
    } @catch (NSException *e) {}
    if (!call) {
        @try {
            if ([center respondsToSelector:@selector(currentCall)])
                call = [center performSelector:@selector(currentCall)];
        } @catch (NSException *e) {}
    }
    if (!call) {
        @try {
            if ([center respondsToSelector:@selector(audioAndVideoCalls)]) {
                NSArray *a = [center performSelector:@selector(audioAndVideoCalls)];
                if ([a isKindOfClass:[NSArray class]] && a.count) call = a.firstObject;
            }
        } @catch (NSException *e) {}
    }
    return call;
}

/// ★ v0.9.214：这里是 0.9.210~213 崩溃的真正原因。
///   TUCall 的 isConnected / isOutgoing 返回的是**标量 BOOL**，不是对象。
///   之前写成 [[call performSelector:...] boolValue] —— performSelector: 的返回
///   值被 ARC 当成 id 去 retain / 发消息，BOOL 的 1 就被当成了 0x1 指针，
///   于是 EXC_BAD_ACCESS at 0x0000000000000001。InCallService 一起就崩、
///   被 launchd 每秒拉起一次（cac-route.log 里 [install] 一秒一行正是这个），
///   表现就是「来电/拨号界面根本打不开」。
///   标量返回值必须走 IMP 精确取，不能用 performSelector:。
static BOOL CACRouteBoolSel(id obj, SEL sel) {
    if (!obj || ![obj respondsToSelector:sel]) return NO;
    IMP imp = [obj methodForSelector:sel];
    if (!imp) return NO;
    BOOL (*fn)(id, SEL) = (BOOL (*)(id, SEL))imp;
    return fn(obj, sel);
}

static NSInteger CACRouteIntSel(id obj, SEL sel) {
    if (!obj || ![obj respondsToSelector:sel]) return 0;
    IMP imp = [obj methodForSelector:sel];
    if (!imp) return 0;
    NSInteger (*fn)(id, SEL) = (NSInteger (*)(id, SEL))imp;
    return fn(obj, sel);
}

static BOOL CACRouteCallConnected(id call) {
    if (!call) return NO;
    @try {
        return CACRouteBoolSel(call, @selector(isConnected));
    } @catch (NSException *e) {}
    return NO;
}

static BOOL CACRouteCallOutgoing(id call) {
    if (!call) return NO;
    @try {
        if ([call respondsToSelector:@selector(isOutgoing)])
            return CACRouteBoolSel(call, @selector(isOutgoing));
        if ([call respondsToSelector:@selector(direction)])
            return CACRouteIntSel(call, @selector(direction)) == 1;
    } @catch (NSException *e) {}
    return NO;
}

static NSString *CACRouteCallUUID(id call) {
    if (!call) return nil;
    @try {
        if ([call respondsToSelector:@selector(uniqueId)])
            return [[call performSelector:@selector(uniqueId)] description];
    } @catch (NSException *e) {}
    @try {
        id u = [call valueForKey:@"UUID"];
        if (u) return [u description];
    } @catch (NSException *e) {}
    return nil;
}

static id CACRouteController(void);

static NSString *CACRouteCallRouteName(id call) {
    // ★ v0.9.211：TUCall 上根本没有 audioRoute（真机 dump 确认），
    //   当前音路要从 TUCallCenter.routeController.pickedRoute 取。
    @try {
        id center = CACRouteCenter();
        id rc = [center respondsToSelector:@selector(routeController)]
                    ? [center performSelector:@selector(routeController)] : nil;
        if (rc && [rc respondsToSelector:@selector(pickedRoute)]) {
            id r = [rc performSelector:@selector(pickedRoute)];
            if (r) {
                @try {
                    if ([r respondsToSelector:@selector(uniqueIdentifier)])
                        return [[r performSelector:@selector(uniqueIdentifier)] description];
                } @catch (NSException *e) {}
                return [r description];
            }
        }
    } @catch (NSException *e) {}
    (void)call;
    return @"?";
}

static id CACRouteController(void) {
    id center = CACRouteCenter();
    if (!center) return nil;
    @try {
        if ([center respondsToSelector:@selector(routeController)])
            return [center performSelector:@selector(routeController)];
    } @catch (NSException *e) {}
    return nil;
}

#pragma mark - 策略 A：TUCallCenter.routeController（官方切音路的那条链）

/// ★ v0.9.211：真机 dump 出来的真实 API ——
///   TUCallCenter 上没有 setAudioRoute:forCall:，但 `routeController` 返回
///   TURouteController，后者有 routeForSpeakerEnable / routeForSpeakerDisable
///   （正是扬声器开/关该走的路由）+ pickRoute: / pickRouteWithUniqueIdentifier:。
///   系统通话界面点「免提」走的就是这一套。
static BOOL CACRouteViaRouteController(BOOL speaker) {
    id rc = CACRouteController();
    if (!rc) { CACRouteLog(@"[A] routeController 取不到"); return NO; }

    @try {
        if ([rc respondsToSelector:@selector(requeryRoutes)])
            [rc performSelector:@selector(requeryRoutes)];
    } @catch (NSException *e) {}

    id route = nil;
    @try {
        if (speaker) {
            if ([rc respondsToSelector:@selector(routeForSpeakerEnable)])
                route = [rc performSelector:@selector(routeForSpeakerEnable)];
            if (!route && [rc respondsToSelector:@selector(speakerRoute)])
                route = [rc performSelector:@selector(speakerRoute)];
        } else {
            if ([rc respondsToSelector:@selector(routeForSpeakerDisable)])
                route = [rc performSelector:@selector(routeForSpeakerDisable)];
            if (!route && [rc respondsToSelector:@selector(receiverRoute)])
                route = [rc performSelector:@selector(receiverRoute)];
        }
    } @catch (NSException *e) {
        CACRouteLog(@"[A] 取路由对象异常 %@", e.reason ?: @"?");
    }

    if (route && [rc respondsToSelector:@selector(pickRoute:)]) {
        @try {
            [rc performSelector:@selector(pickRoute:) withObject:route];
            CACRouteLog(@"[A] pickRoute: %@（speaker=%d）", route, (int)speaker);
            return YES;
        } @catch (NSException *e) {
            CACRouteLog(@"[A] pickRoute 异常 %@", e.reason ?: @"?");
        }
    }

    // 兜底：直接按唯一标识挑（"Speaker" / "Receiver"）
    NSString *uid = speaker ? @"Speaker" : @"Receiver";
    // ★ v0.9.216：来电接通瞬间 Speaker 往往还「不可用」，pickRoute: 会被直接忽略。
    //   pickRouteWhenAvailableWithUniqueIdentifier: 会等它可用再切，正是为这种场景准备的。
    SEL wa = NSSelectorFromString(@"pickRouteWhenAvailableWithUniqueIdentifier:");
    if ([rc respondsToSelector:wa]) {
        @try {
            [rc performSelector:wa withObject:uid];
            CACRouteLog(@"[A] pickRouteWhenAvailable:%@（等待可用）", uid);
        } @catch (NSException *e) {
            CACRouteLog(@"[A] pickRouteWhenAvailable 异常 %@", e.reason ?: @"?");
        }
    }
    if ([rc respondsToSelector:@selector(pickRouteWithUniqueIdentifier:)]) {
        @try {
            [rc performSelector:@selector(pickRouteWithUniqueIdentifier:) withObject:uid];
            CACRouteLog(@"[A] pickRouteWithUniqueIdentifier:%@", uid);
            return YES;
        } @catch (NSException *e) {
            CACRouteLog(@"[A] pickRouteWithUniqueIdentifier 异常 %@", e.reason ?: @"?");
        }
    }
    CACRouteLog(@"[A] routeController 上没有可用的 pick 方法");
    return NO;
}

#pragma mark - 策略 A2：TUCallCenter.audioDeviceController（选输出设备）

/// ★ v0.9.216：真机日志显示 routeController.pickRoute: 返回后 pickedRoute 仍是
///   Built-In Receiver（来电尤其明显）—— 说明这条链在 InCallService 里并不生效。
///   TUCallCenter 上还有 audioDeviceController（TUAudioDeviceController），
///   它直接管「当前输出设备」，系统通话界面的路由选择器也是走它。
///   这里把可用设备全打进日志，并按名字挑 Speaker / Receiver。
static NSString *CACRouteDeviceName(id dev) {
    if (!dev) return @"?";
    @try {
        if ([dev respondsToSelector:@selector(name)]) {
            id n = [dev performSelector:@selector(name)];
            if (n) return [n description];
        }
    } @catch (NSException *e) {}
    @try {
        if ([dev respondsToSelector:@selector(identifier)]) {
            id n = [dev performSelector:@selector(identifier)];
            if (n) return [n description];
        }
    } @catch (NSException *e) {}
    return [dev description];
}

static BOOL CACRouteViaAudioDeviceController(BOOL speaker) {
    id center = CACRouteCenter();
    if (!center) return NO;
    id adc = nil;
    @try {
        if ([center respondsToSelector:@selector(audioDeviceController)])
            adc = [center performSelector:@selector(audioDeviceController)];
    } @catch (NSException *e) {}
    if (!adc) { CACRouteLog(@"[A2] audioDeviceController 取不到"); return NO; }

    NSArray *devs = nil;
    @try {
        if ([adc respondsToSelector:@selector(availableAudioDevices)])
            devs = [adc performSelector:@selector(availableAudioDevices)];
    } @catch (NSException *e) {}
    if (![devs isKindOfClass:[NSArray class]]) { CACRouteLog(@"[A2] 无 availableAudioDevices"); return NO; }

    NSMutableArray<NSString *> *names = [NSMutableArray array];
    id target = nil;
    for (id d in devs) {
        NSString *n = CACRouteDeviceName(d);
        [names addObject:n];
        NSString *l = n.lowercaseString;
        BOOL isSpk = ([l containsString:@"speaker"] || [l containsString:@"扬声器"] || [l containsString:@"外放"]);
        BOOL isRcv = ([l containsString:@"receiver"] || [l containsString:@"听筒"] || [l containsString:@"built-in"]);
        if (speaker && isSpk) target = d;
        if (!speaker && isRcv) target = d;
    }
    CACRouteLog(@"[A2] 可用输出设备=[%@] 目标=%@", [names componentsJoinedByString:@" | "],
                target ? CACRouteDeviceName(target) : @"未找到");

    if (!target) return NO;
    if ([adc respondsToSelector:@selector(setCurrentAudioOutputDevice:)]) {
        @try {
            [adc performSelector:@selector(setCurrentAudioOutputDevice:) withObject:target];
            CACRouteLog(@"[A2] setCurrentAudioOutputDevice:%@ 已调用", CACRouteDeviceName(target));
            return YES;
        } @catch (NSException *e) {
            CACRouteLog(@"[A2] setCurrentAudioOutputDevice 异常 %@", e.reason ?: @"?");
        }
    }
    return NO;
}

#pragma mark - 策略 D：直接点通话界面上的「免提」按钮

/// 私有 API 全都试过还是切不动时，最后一招：把通话界面上那颗「免提」键
/// 当成用户点击（sendActionsForControlEvents:），走系统自己的逻辑，必然正确。
/// 只按无障碍标签匹配（扬声器 / 免提 / Speaker），且每通电话最多点一次，
/// 避免按钮不维护 selected 状态时被我们反复来回切。
static UIControl *CACRouteFindSpeakerControl(UIView *v, int depth) {
    if (!v || depth > 30) return nil;
    if ([v isKindOfClass:[UIControl class]] && !v.hidden && v.alpha > 0.05) {
        UIControl *c = (UIControl *)v;
        NSString *lbl = c.accessibilityLabel ?: @"";
        NSString *ident = c.accessibilityIdentifier ?: @"";
        NSString *s2 = [NSString stringWithFormat:@"%@ %@", lbl, ident].lowercaseString;
        if ([s2 containsString:@"扬声器"] || [s2 containsString:@"免提"] ||
            [s2 containsString:@"speaker"]) {
            return c;
        }
    }
    for (UIView *sub in v.subviews) {
        UIControl *r = CACRouteFindSpeakerControl(sub, depth + 1);
        if (r) return r;
    }
    return nil;
}

static UIWindow *CACRouteKeyWindow(void) {
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in app.connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                for (UIWindow *w in ((UIWindowScene *)sc).windows)
                    if (w.isKeyWindow && !w.hidden) return w;
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        for (UIWindow *w in app.windows) if (w.isKeyWindow && !w.hidden) return w;
#pragma clang diagnostic pop
    } @catch (NSException *e) {}
    return nil;
}

static BOOL CACRouteViaUIButton(BOOL speaker) {
    UIWindow *win = CACRouteKeyWindow();
    if (!win) { CACRouteLog(@"[D] 取不到窗口"); return NO; }
    UIControl *btn = CACRouteFindSpeakerControl(win, 0);
    if (!btn) { CACRouteLog(@"[D] 没找到免提按钮"); return NO; }

    CACRouteLog(@"[D] 找到免提按钮 cls=%@ label=%@ selected=%d 目标=%d",
                NSStringFromClass([btn class]), btn.accessibilityLabel ?: @"",
                (int)btn.isSelected, (int)speaker);
    if ((BOOL)btn.isSelected == speaker) return YES;    // 已经是想要的状态

    [btn sendActionsForControlEvents:UIControlEventTouchUpInside];
    CACRouteLog(@"[D] 已模拟点击免提键");
    return YES;
}

#pragma mark - 策略 B：AVSystemController

static BOOL CACRouteViaSystemController(BOOL speaker) {
    Class C = NSClassFromString(@"AVSystemController");
    if (!C) {
        dlopen("/System/Library/PrivateFrameworks/Celestial.framework/Celestial",
               RTLD_NOW | RTLD_GLOBAL);
        C = NSClassFromString(@"AVSystemController");
    }
    if (!C) { CACRouteLog(@"[B] 没有 AVSystemController"); return NO; }

    id sys = nil;
    @try {
        SEL s = NSSelectorFromString(@"sharedAVSystemController");
        if ([C respondsToSelector:s]) sys = [C performSelector:s];
    } @catch (NSException *e) {}
    if (!sys) { CACRouteLog(@"[B] sharedAVSystemController 取不到"); return NO; }

    // 这几个 key 在不同 iOS 版本上被不同 tweak 用过，全试一遍，看哪个不报错
    NSArray<NSString *> *keys = @[ @"AudioHardwareControlFlags",
                                   @"ForceSpeaker",
                                   @"OutputPortOverride",
                                   @"AudioSpeakerOverride" ];
    BOOL any = NO;
    for (NSString *k in keys) {
        @try {
            SEL s = NSSelectorFromString(@"setAttribute:forKey:error:");
            if (![sys respondsToSelector:s]) break;
            id val = speaker ? @(1) : @(0);
            // 用 NSInvocation 传 error 指针（performSelector 只能传对象）
            NSMethodSignature *sig = [sys methodSignatureForSelector:s];
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setTarget:sys];
            [inv setSelector:s];
            __unsafe_unretained id a = val;
            __unsafe_unretained NSString *key = k;
            __unsafe_unretained NSError *e = nil;
            [inv setArgument:&a atIndex:2];
            [inv setArgument:&key atIndex:3];
            [inv setArgument:&e atIndex:4];
            [inv invoke];
            BOOL ok = NO;
            if (sig.methodReturnLength == sizeof(BOOL)) [inv getReturnValue:&ok];
            CACRouteLog(@"[B] setAttribute %@=%@ → %d（err=%@）",
                        k, val, (int)ok, e.localizedDescription ?: @"无");
            if (ok) any = YES;
        } @catch (NSException *ex) {
            CACRouteLog(@"[B] setAttribute %@ 异常 %@", k, ex.reason ?: @"?");
        }
    }
    return any;
}

#pragma mark - 策略 C：AVAudioSession（旧实现）

static void CACRouteViaSession(BOOL speaker) {
    AVAudioSession *s = [AVAudioSession sharedInstance];
    NSError *e1 = nil, *e2 = nil;
    [s setCategory:AVAudioSessionCategoryPlayAndRecord
              mode:AVAudioSessionModeVoiceChat
           options:0
             error:&e1];
    [s overrideOutputAudioPort:(speaker ? AVAudioSessionPortOverrideSpeaker
                                        : AVAudioSessionPortOverrideNone)
                         error:&e2];
    CACRouteLog(@"[C] session speaker=%d catErr=%@ ovErr=%@ output=%@",
                (int)speaker, e1.localizedDescription ?: @"无", e2.localizedDescription ?: @"无",
                [s currentRoute].outputs.firstObject.portType ?: @"?");
}

#pragma mark - 应用

/// 目标路由是否已经真的生效（以 routeController.pickedRoute 为准）
static BOOL CACRouteReached(BOOL speaker) {
    NSString *r = CACRouteCallRouteName(nil);
    if (!r.length || [r isEqualToString:@"?"]) return NO;
    NSString *l = r.lowercaseString;
    if (speaker) return [l containsString:@"speaker"];
    return [l containsString:@"receiver"];
}

static void CACRouteApply(id call, BOOL outgoing, NSString *why) {
    NSInteger r = CACRoutePref(outgoing);
    // ★ 免提接听：本通强制免提 —— 只作用于来电，且优先于「来电音路」偏好
    //   （优先级：本通免提接听 > 原有来电设置；拨出永远只走原有设置）
    BOOL forced = (gForceSpeakerThisCall && !outgoing);
    if (forced) r = 2;
    if (r == 0) {
        CACRouteLog(@"[route] %@ 跟随系统（不干预，%@）",
                    outgoing ? @"拨出" : @"来电", why);
        return;
    }
    BOOL speaker = (r == 2);

    CACRouteLog(@"[route] %@ → %@%@（%@），当前通话路由=%@",
                outgoing ? @"拨出" : @"来电", CACRouteLabel(r),
                forced ? @"【免提接听强制】" : @"", why,
                CACRouteCallRouteName(call));

    BOOL okA = NO, okA2 = NO, okB = NO;
    @try { okA = CACRouteViaRouteController(speaker); } @catch (NSException *e) {}
    // ★ v0.9.216：pickRoute 在来电里经常「返回了但没生效」，改为优先用
    //   TUCallCenter.audioDeviceController 直接挑输出设备
    @try { okA2 = CACRouteViaAudioDeviceController(speaker); } @catch (NSException *e) {}
    @try { okB = CACRouteViaSystemController(speaker); } @catch (NSException *e) {}
    CACRouteViaSession(speaker);

    CACRouteLog(@"[route] 结果 A(routeController)=%d A2(deviceController)=%d B(system)=%d 现在路由=%@",
                (int)okA, (int)okA2, (int)okB, CACRouteCallRouteName(call));
}

/// 分步重试：来电接通的头几秒音频链路还在切换，一次没生效很正常。
/// 每步先看 pickedRoute 有没有到位，到位就停（不再干扰用户手动切换）。
static void CACRouteAttempt(id call, BOOL outgoing, NSString *why, int step);

static void CACRouteSchedule(id call, BOOL outgoing, int step) {
    static const double kDelays[] = { 0.8, 1.6, 3.0, 5.0, 7.5 };   // 5 步
    if (step >= (int)(sizeof(kDelays) / sizeof(kDelays[0]))) {
        CACRouteLog(@"[route] 重试结束，最终路由=%@", CACRouteCallRouteName(call));
        return;
    }
    int64_t ns = (int64_t)(kDelays[step] * NSEC_PER_SEC);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, ns), dispatch_get_main_queue(), ^{
        CACRouteAttempt(call, outgoing, [NSString stringWithFormat:@"接通 %.1fs", kDelays[step]], step);
    });
}

static void CACRouteAttempt(id call, BOOL outgoing, NSString *why, int step) {
    @autoreleasepool {
        @try {
            if (!call) return;
            NSInteger r = CACRoutePref(outgoing);
            // ★ 免提接听强制：来电优先，覆盖偏好
            BOOL forced = (gForceSpeakerThisCall && !outgoing);
            if (forced) r = 2;
            if (r == 0) {
                CACRouteLog(@"[route] %@ 跟随系统（不干预，%@）", outgoing ? @"拨出" : @"来电", why);
                return;
            }
            BOOL speaker = (r == 2);
            if (step > 0 && CACRouteReached(speaker)) {
                CACRouteLog(@"[route] 已生效（%@，路由=%@），停止重试", why, CACRouteCallRouteName(call));
                return;
            }
            CACRouteApply(call, outgoing, why);

            // ★ v0.9.216：私有 API 全都没把路由抢过来时，最后点一次界面上的免提键。
            //   每通电话只点一次（按钮不维护 selected 状态时反复点会来回切）。
            if (step >= 1 && !gRouteTappedOnce && !CACRouteReached(speaker)) {
                gRouteTappedOnce = YES;
                @try { CACRouteViaUIButton(speaker); } @catch (NSException *e) {
                    CACRouteLog(@"[D] 异常 %@", e.reason ?: @"?");
                }
            }
            CACRouteSchedule(call, outgoing, step + 1);
        } @catch (NSException *e) {
            CACRouteLog(@"[route] attempt 异常 %@", e.reason ?: @"?");
        }
    }
}

#pragma mark - 轮询

static void CACRouteTick(void) {
    @autoreleasepool {
        @try {
            id call = CACRouteCurrentCall();

            // ★ v0.9.214：拿到的东西必须是 TUCall 系的实例，否则一律不碰
            //   （历史崩溃就是对着 0x1 发消息；这里再兜一层，宁可不动也不能崩）
            if (call && ![NSStringFromClass(object_getClass(call)) containsString:@"Call"])
                call = nil;

            if (!call) {
                if (gRouteLastCall) {
                    CACRouteLog(@"[call] 通话结束，复位（强制免提=%d）", (int)gForceSpeakerThisCall);
                    gRouteAppliedUUID = nil;
                    gRouteLastCall = nil;
                    gForceSpeakerThisCall = NO;  // ★ 免提接听只作用本通，通话结束复位
                }
                return;
            }

            NSString *uuid = CACRouteCallUUID(call) ?: @"?";
            BOOL connected = CACRouteCallConnected(call);
            if (call != gRouteLastCall) {
                gRouteLastCall = call;
                CACRouteLog(@"[call] 发现通话 uuid=%@ connected=%d outgoing=%d 路由=%@",
                            uuid, (int)connected, (int)CACRouteCallOutgoing(call),
                            CACRouteCallRouteName(call));
            }
            if (!connected) return;
            if ([uuid isEqualToString:gRouteAppliedUUID]) return;

            gRouteAppliedUUID = uuid;
            gRouteTappedOnce = NO;
            BOOL outgoing = CACRouteCallOutgoing(call);
            CACRouteLog(@"[call] 接通 uuid=%@（%@）", uuid, outgoing ? @"拨出" : @"来电");

            // ★ v0.9.216：从 0.8s 起步、5 步重试（到 7.5s），每步验证 pickedRoute，
            //   生效即停。来电接通的头几秒系统还在切音频链路，0.4s 时切必然被吞掉。
            CACRouteSchedule(call, outgoing, 0);
        } @catch (NSException *e) {
            CACRouteLog(@"[call] tick 异常 %@", e.reason ?: @"?");
        }
    }
}

#pragma mark - 安装

void CACAudioRouteForceSpeakerForCurrentCall(void) {
    gForceSpeakerThisCall = YES;
    // 让「已经打过 appliedUUID」的通话也能重新走一遍切路（本通强制免提要抢回来）
    gRouteAppliedUUID = nil;
    gRouteTappedOnce  = NO;
    CACRouteLog(@"[route] ★ 免提接听已标记：本通强制免提（忽略来电音路偏好）");
}

void CACAudioRouteInstall(void) {
    static BOOL installed = NO;
    if (installed) return;
    installed = YES;

    CACRouteLog(@"[install] 来电=%@ 拨出=%@ path=%@",
                CACRouteLabel(CACRoutePref(NO)), CACRouteLabel(CACRoutePref(YES)),
                NSTemporaryDirectory());

    CACRouteDumpAPIs();

    @try {
        // 首次立刻探一次，日志里就能看到「当前有没有通话、路由是什么」
        id call = CACRouteCurrentCall();
        CACRouteLog(@"[install] TUCallCenter=%@ 当前通话=%@",
                    CACRouteCenter() ? @"有" : @"无", call ? CACRouteCallUUID(call) : @"无");
    } @catch (NSException *e) {}

    gRouteTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES
                                                    block:^(NSTimer *t) { (void)t; CACRouteTick(); }];
    [[NSRunLoop mainRunLoop] addTimer:gRouteTimer forMode:NSRunLoopCommonModes];
}
