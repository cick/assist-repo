//
//  CACCallRecord.m
//  CallAssistStatusBar v2
//
//  ★ v0.9.146：通话录音引擎（对标「电话助手」通话录音）
//
//  ── v0.9.162 采集方案大改：InCallService 进程内 AVAudioRecorder 录麦克风 ──
//  1) v0.9.160/161 走 XPC → root CallAudioService（CoreAudio tap），真机证实
//     「连得上/发得出/服务端不落盘」，且服务端无法动态注入/重签 → 此路封死。
//  2) v0.9.162 回到 AVAudioRecorder，但**采集进程从 SpringBoard 换到 InCallService**：
//     SpringBoard 无音频上下文必失败（Session activation failed 静音）；
//     InCallService 是通话界面进程、系统 telephony 音频会话在此进程是活的，
//     用 PlayAndRecord + MixWithOthers + VoiceChat 与通话共存录麦克风（单路本机声）。
//  3) 状态/号码/生命周期仍由 SpringBoard 的 CXCallObserver 维护（看全局通话），
//     通过 Darwin 通知把 start/stop 指令跨进程发给 InCallService 执行真正录音。
//     这样进程职责单一：SB 管「何时录」，InCallService 管「怎么录」。
//  4) 格式：默认 m4a(AAC)；recFormat==2 → wav(LinearPCM)。
//  5) 自动模式（recMode=0）：接通即录、挂断即存；手动模式（recMode=1）：悬浮按钮。
//
//  全部对外入口带 @try/@catch；音频失败一律静默停止 + 写日志，绝不影响通话。
//

#import "CACCallRecord.h"
#import "CACPrefs.h"
#import "CACShared.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// ★ v0.9.175：录音主目录搬到 /var/jb/usr/share/callassist/Recordings。
//   原因：MobilePhone（电话 App）沙盒读不到 /var/mobile/Library/...，
//   通话记录详情页的播放条就取不到文件；/var/jb 下已验证可读（T9 phone.dat 同父目录）。
NSString *const CACCallRecordDir = @"/var/jb/usr/share/callassist/Recordings";

static NSString *const kCACRecLogPath =
    @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.record.log";
static NSString *const kCACRecToggleNotify = @"com.dev.callassiststatusbar.rectoggle";
// ★ v0.9.162：SB ↔ InCallService 跨进程录音指令（Darwin 通知 + 沙盒共享的 state 文件传参）。
//   Darwin 通知的 userInfo 不跨进程（真机实锤），所以参数走文件。
static NSString *const kCACRecCmdStart = @"com.dev.callassiststatusbar.reccmd.start";
static NSString *const kCACRecCmdStop  = @"com.dev.callassiststatusbar.reccmd.stop";
static NSString *const kCACRecCmdFile  = @"/var/mobile/Library/CallAssist/rec_cmd.plist";

#pragma mark - 日志

static void CACRecLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [record] %@\n", [NSDate date], msg];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:kCACRecLogPath];
        if (fh) {
            [fh seekToEndOfFile];
            [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [fh closeFile];
        } else {
            [line writeToFile:kCACRecLogPath atomically:YES
                     encoding:NSUTF8StringEncoding error:NULL];
        }
    } @catch (NSException *e) {}
}

#pragma mark - 状态

static NSDate          *gStartDate  = nil;
static BOOL             gRecording  = NO;
static BOOL             gInCall     = NO;    // 当前是否有通话（CXCallObserver 维护，仅 SB）
static BOOL             gInstalled  = NO;
static NSString        *gCurrentUUID = nil;   // 当前通话 UUID
// ★ CXCallObserver 交给我们的 CXCall 是 SpringBoard 里唯一「活的」通话对象：
//   TUCallCenter.currentCall 在这个进程恒为 nil（真实通话在 InCallService）。
static id                gCurrentCXCall = nil;


static id                gObserver  = nil;   // CXCallObserver
static id                gDelegate  = nil;   // CACRecCallDelegate
static UIWindow         *gBtnWindow = nil;   // 只有按钮大小的独立小窗
static UIButton         *gRecBtn    = nil;


static NSMutableSet *gSeenUUIDs = nil;       // 见过的通话，避免重复处理
static NSMutableSet *gConnUUIDs = nil;       // 已接通
static NSMutableSet *gEndUUIDs  = nil;       // 已结束

#pragma mark - 偏好

static BOOL CACRecEnabled(void) {
    return [CACPrefs boolForKey:@"recEnable" def:YES];
}
static NSInteger CACRecMode(void) {
    return [CACPrefs intForKey:@"recMode" def:0];   // 0=自动 1=手动
}
static BOOL CACRecShowStatus(void) {
    return [CACPrefs boolForKey:@"recShowStatus" def:NO];
}

#pragma mark - 号码 / 文件名

/// 尽量拿到当前通话号码。SpringBoard 里 TUCallCenter 可用；KVC 逐个试，拿不到返回 nil。
static NSString *CACRecCurrentNumber(void) {
    NSString *num = nil;
    @try {
        Class tc = NSClassFromString(@"TUCallCenter");
        if (!tc) return nil;
        id center = [tc performSelector:@selector(sharedInstance)];
        if (!center) return nil;
        id call = [center performSelector:@selector(currentCall)];
        if (!call) return nil;
        NSArray *keys = @[@"destinationID", @"displayName", @"callID", @"contactName",
                          @"number", @"callerID"];
        for (NSString *k in keys) {
            @try {
                id v = [call valueForKey:k];
                if ([v isKindOfClass:[NSString class]] && [v length] > 0) {
                    num = (NSString *)v;
                    break;
                }
            } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}
    return num;
}

/// 通话信息诊断日志：MobilePhone 沙盒写不了 Preferences，统一写到 /var/jb（已验证可写）
static void CACCallInfoLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [callinfo] %@\n", [NSDate date], msg];
        NSString *p = @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.record.log";
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
        if (fh) { [fh seekToEndOfFile]; [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [fh closeFile]; }
        else [line writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    } @catch (NSException *e) {}
}

/// 只保留看着像电话号码的字符串（纯数字 / + / 空格 / - / 括号）
static BOOL CACLooksLikeNumber(NSString *s) {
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

/// 从一条通话对象里挖号码：TUCall 的 callerID / destinationID，或 remoteParticipantHandles。
static NSString *CACRecNumberFromCall(id call) {
    if (!call) return nil;
    for (NSString *k in @[ @"callerID", @"destinationID", @"number", @"displayName" ]) {
        @try {
            id v = [call valueForKey:k];
            if ([v isKindOfClass:[NSString class]] && CACLooksLikeNumber(v)) return v;
        } @catch (NSException *e) {}
    }
    @try {
        id handles = [call valueForKey:@"remoteParticipantHandles"];
        NSArray *list = nil;
        if ([handles isKindOfClass:[NSSet class]]) list = [(NSSet *)handles allObjects];
        else if ([handles isKindOfClass:[NSArray class]]) list = handles;
        for (id h in list) {
            for (NSString *k in @[ @"value", @"normalizedValue", @"siriDisplayName", @"name" ]) {
                @try {
                    id v = [h valueForKey:k];
                    if ([v isKindOfClass:[NSString class]] && CACLooksLikeNumber(v)) return v;
                } @catch (NSException *e) {}
            }
        }
    } @catch (NSException *e) {}
    return nil;
}

/// CXHandle → 号码字符串
static NSString *CACRecStringFromHandle(id h) {
    if (!h) return nil;
    if ([h isKindOfClass:[NSString class]]) return CACLooksLikeNumber(h) ? h : nil;
    for (NSString *k in @[ @"value", @"normalizedValue", @"siriDisplayName" ]) {
        @try {
            id v = [h valueForKey:k];
            if ([v isKindOfClass:[NSString class]] && CACLooksLikeNumber(v)) return v;
        } @catch (NSException *e) {}
    }
    return nil;
}

/// 从 CXCall 里挖号码。CXCall 不公开 remoteHandle，只能走私有 ivar；
/// 字段名各系统版本略有差异，先 KVC 试几个名字，再扫 ivar 名里带 handle 的。
static NSString *CACRecNumberFromCXCall(id ccall) {
    if (!ccall) return nil;
    for (NSString *k in @[ @"remoteParticipantHandle", @"remoteHandle", @"handle", @"senderIdentity" ]) {
        @try {
            NSString *v = CACRecStringFromHandle([ccall valueForKey:k]);
            if (v) return v;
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
        @try { found = CACRecStringFromHandle(object_getIvar(ccall, ivars[i])); } @catch (NSException *e) {}
    }
    if (ivars) free(ivars);
    return found;
}

/// 取号失败时把 CXCall 的全部 ivar 打一遍现场记录，好定位字段名
static void CACDumpCXCall(id ccall) {
    if (!ccall) { CACRecLog(@"CXCall = nil"); return; }
    NSMutableString *s = [NSMutableString string];
    unsigned int n = 0;
    Ivar *ivars = class_copyIvarList([ccall class], &n);
    for (unsigned int i = 0; i < n && i < 40; i++) {
        const char *nm = ivar_getName(ivars[i]);
        const char *tp = ivar_getTypeEncoding(ivars[i]);
        if (!nm) continue;
        if (tp && tp[0] == '@') {
            id v = nil;
            @try { v = object_getIvar(ccall, ivars[i]); } @catch (NSException *e) {}
            [s appendFormat:@"%s=%@ ", nm, v ?: @"(nil)"];
        } else {
            [s appendFormat:@"%s(%s) ", nm, tp ?: "?"];
        }
    }
    if (ivars) free(ivars);
    CACRecLog(@"CXCall(%@) ivars: %@", NSStringFromClass([ccall class]), s);
}

/// 当前通话对象：currentCall 拿不到时，用通话 UUID 反查，再退到 callServices.currentCall。
static id CACRecFindCall(void) {
    Class tc = NSClassFromString(@"TUCallCenter");
    if (!tc) return nil;
    id center = [tc performSelector:@selector(sharedInstance)];
    if (!center) return nil;

    id call = nil;
    @try { call = [center performSelector:@selector(currentCall)]; } @catch (NSException *e) {}
    if (!call && gCurrentUUID.length) {
        @try {
            NSUUID *u = [[NSUUID alloc] initWithUUIDString:gCurrentUUID];
            if (u) call = [center performSelector:@selector(callWithCallUUID:) withObject:u];
        } @catch (NSException *e) {}
    }
    if (!call) {
        @try {
            id svc = [center valueForKey:@"callServices"];
            if (svc) call = [svc performSelector:@selector(currentCall)];
        } @catch (NSException *e) {}
    }
    return call;
}

/// 取当前通话的号码 / 联系人名 / 方向，给录音文件名用（「呼出-杨磊」）。
static NSDictionary *CACRecCurrentCallInfo(void) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    @try {
        id call = CACRecFindCall();
        NSString *num = CACRecNumberFromCall(call);
        NSString *name = nil;
        if (call) {
            for (NSString *k in @[ @"displayName", @"contactName", @"name" ]) {
                @try {
                    id v = [call valueForKey:k];
                    if ([v isKindOfClass:[NSString class]] && [v length] && !CACLooksLikeNumber(v)) {
                        name = v; break;
                    }
                } @catch (NSException *e) {}
            }
        }

        // ★ 号码 / 方向优先取 CXCall：SpringBoard 里 TUCallCenter.currentCall 恒为 nil，
        //   只看 TUCall 的 isOutgoing 会永远得到「呼入」，号码也恒空。
        if (![num length]) num = CACRecNumberFromCXCall(gCurrentCXCall);

        BOOL outgoing = NO, gotDir = NO;
        if (gCurrentCXCall) {
            @try {
                NSNumber *o = [gCurrentCXCall valueForKey:@"isOutgoing"];
                if ([o isKindOfClass:[NSNumber class]]) { outgoing = [o boolValue]; gotDir = YES; }
            } @catch (NSException *e) {}
        }
        if (!gotDir && call) {
            @try { outgoing = [[call valueForKey:@"isOutgoing"] boolValue]; } @catch (NSException *e) {}
        }

        out[@"number"] = num ?: @"";
        out[@"name"]   = name ?: @"";
        out[@"direction"] = outgoing ? @"呼出" : @"呼入";

        // 现场记录：号码空的时候，必须知道是「没有通话对象」还是「对象在但字段取不到」
        NSMutableString *dump = [NSMutableString string];
        if (call) {
            unsigned int count = 0;
            objc_property_t *props = class_copyPropertyList([call class], &count);
            for (unsigned int i = 0; i < count && i < 24; i++) {
                const char *pn = property_getName(props[i]);
                if (!pn) continue;
                NSString *key = [NSString stringWithUTF8String:pn];
                @try {
                    id v = [call valueForKey:key];
                    if ([v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSNumber class]])
                        [dump appendFormat:@"%@=%@ ", key, v];
                } @catch (NSException *e) {}
            }
            if (props) free(props);
        }
        CACCallInfoLog(@"进程=%@ uuid=%@ call=%@ num=%@ name=%@ dir=%@ | %@",
                       [[NSProcessInfo processInfo] processName],
                       gCurrentUUID ?: @"-",
                       call ? NSStringFromClass([call class]) : @"(nil)",
                       num ?: @"(空)", name ?: @"(空)",
                       outgoing ? @"呼出" : @"呼入", dump);
        CACDumpCXCall(gCurrentCXCall);
    } @catch (NSException *e) {
        CACCallInfoLog(@"取号异常 %@", e.reason ?: @"?");
    }
    return out;
}

#pragma mark - 指令下发（录音由 root 守护进程 CACRecDaemon 执行）

/// 把 start/stop 指令 + 参数写进共享文件，再 Darwin 通知守护进程。
/// ★ 参数必须走文件：Darwin 通知的 userInfo 不跨进程（真机实锤）。
///   与 CACRecDaemon 约定的键：action / phone / uuid
static void CACRecSendCmd(NSString *cmd, NSString *who, NSString *uuid, NSDictionary *extra) {
    @try {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        d[@"action"] = cmd;
        d[@"phone"]  = who.length ? who : @"";
        d[@"uuid"]   = uuid.length ? uuid : @"";
        if (extra) [d addEntriesFromDictionary:extra];
        d[@"ts"]     = @([[NSDate date] timeIntervalSince1970]);
        [d writeToFile:kCACRecCmdFile atomically:YES];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)([cmd isEqualToString:@"start"] ? kCACRecCmdStart : kCACRecCmdStop),
            NULL, NULL, YES);
        CACRecLog(@"CMD -> %@ phone=%@ uuid=%@", cmd, who, uuid);
    } @catch (NSException *e) {
        CACRecLog(@"sendCmd EXCEPTION: %@", e.reason ?: @"?");
    }
}

static BOOL CACRecStart(void) {
    if (gRecording) return YES;
    @try {
        if (!CACRecEnabled()) { CACRecLog(@"start skipped: recEnable=0"); return NO; }
        NSString *uuid = gCurrentUUID.length ? gCurrentUUID : [[NSUUID UUID] UUIDString];
        gCurrentUUID = uuid;
        NSDictionary *ci = CACRecCurrentCallInfo();
        // ★ 空字符串不是 nil，`?:` 不会触发兜底 —— 必须按 length 判
        NSString *who = ci[@"number"];
        if (![who isKindOfClass:[NSString class]] || !who.length) who = CACRecCurrentNumber();
        if (!who.length) who = @"";
        NSMutableDictionary *extra = [NSMutableDictionary dictionary];
        extra[@"direction"] = ci[@"direction"] ?: @"";
        if ([ci[@"name"] length]) extra[@"name"] = ci[@"name"];

        CACRecSendCmd(@"start", who, uuid, extra);
        gRecording = YES;
        gStartDate = [NSDate date];
        CACRecLog(@"START cmd queued uuid=%@ who=%@", uuid, who);
        return YES;
    } @catch (NSException *e) {
        CACRecLog(@"start EXCEPTION: %@", e.reason ?: @"?");
        gRecording = NO;
        return NO;
    }
}

static void CACRecStop(BOOL save) {
    @try {
        BOOL was = gRecording;
        NSTimeInterval dur = gStartDate ? [[NSDate date] timeIntervalSinceDate:gStartDate] : 0;
        NSString *uuid = gCurrentUUID;
        // 无论本地状态如何都发一次：守护进程可能已经在录（例如 respring 丢了状态）
        CACRecSendCmd(@"stop", nil, uuid, nil);
        CACRecLog(@"STOP cmd queued uuid=%@ was=%d dur=%.1fs save=%d",
                  uuid ?: @"?", (int)was, dur, (int)save);
        gStartDate = nil;
        gCurrentUUID = nil;
        gRecording = NO;
    } @catch (NSException *e) {
        CACRecLog(@"stop EXCEPTION: %@", e.reason ?: @"?");
        gRecording = NO;
    }
}

#pragma mark - 悬浮录音按钮

static UIWindow *CACRecKeyWindow(void) {
    @try {
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                UIWindowScene *ws = (UIWindowScene *)sc;
                for (UIWindow *w in ws.windows) if (w.isKeyWindow && !w.hidden) return w;
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w.isKeyWindow && !w.hidden) return w;
        }
#pragma clang diagnostic pop
    } @catch (NSException *e) {}
    return nil;
}

static void CACRecUpdateButton(void) {
    @try {
        // 只在手动模式、通话中显示；若开了「显示录音状态」，自动模式也显示（只读反馈）
        BOOL manual = (CACRecMode() == 1);
        BOOL show = CACRecEnabled() && gInCall && (manual || CACRecShowStatus());
        if (!show) {
            gBtnWindow.hidden = YES;
            return;
        }
        if (!gBtnWindow) {
            UIWindow *key = CACRecKeyWindow();
            CGRect b = key ? key.bounds : [UIScreen mainScreen].bounds;
            // ★ 窗口只有按钮那么大 —— 绝不覆盖全屏，不会吞掉通话界面的触摸
            CGFloat w = 96.0, h = 34.0;
            CGRect frame = CGRectMake(CGRectGetWidth(b) - w - 12, 64, w, h);
            gBtnWindow = [[UIWindow alloc] initWithFrame:frame];
            gBtnWindow.windowLevel = UIWindowLevelStatusBar + 5;
            if (@available(iOS 13.0, *)) {
                if (key.windowScene) gBtnWindow.windowScene = key.windowScene;
            }
            UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
            btn.frame = gBtnWindow.bounds;
            btn.layer.cornerRadius = 17;
            btn.layer.masksToBounds = YES;
            btn.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
            btn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
            [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
            // target 用常驻的 delegate 对象，保证按钮存活期间 target 不会被释放
            [btn addTarget:gDelegate action:@selector(recButtonTapped:)
          forControlEvents:UIControlEventTouchUpInside];
            gRecBtn = btn;
            [gBtnWindow addSubview:btn];
        }
        if (gRecording) {
            [gRecBtn setTitle:@"■ 停止" forState:UIControlStateNormal];
            gRecBtn.backgroundColor = [[UIColor redColor] colorWithAlphaComponent:0.8];
        } else {
            [gRecBtn setTitle:@"● 录音" forState:UIControlStateNormal];
            gRecBtn.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
        }
        gBtnWindow.hidden = NO;
    } @catch (NSException *e) {
        CACRecLog(@"updateBtn EXCEPTION: %@", e.reason ?: @"?");
    }
}

#pragma mark - 通话生命周期（CXCallObserver）

@interface CACRecCallDelegate : NSObject
@end

@implementation CACRecCallDelegate

/// 悬浮录音按钮点击（target 常驻，按钮无需自己持有逻辑）
- (void)recButtonTapped:(id)sender {
    (void)sender;
    CACCallRecordToggle();
}

- (void)callObserver:(id)observer callChanged:(id)call {
    @try {
        if (!call) return;
        NSString *uuid = nil;
        @try { uuid = [[call valueForKey:@"UUID"] description]; } @catch (NSException *e) {}
        if (uuid.length == 0) return;

        BOOL connected = NO, ended = NO;
        @try { connected = [[call valueForKey:@"hasConnected"] boolValue]; } @catch (NSException *e) {}
        @try { ended     = [[call valueForKey:@"hasEnded"] boolValue];     } @catch (NSException *e) {}

        // 第一次见到这通电话：只登记，避免 respring 时正在通话被误判为「刚接通」
        if (![gSeenUUIDs containsObject:uuid]) {
            [gSeenUUIDs addObject:uuid];
            gCurrentUUID = uuid;
            gCurrentCXCall = call;
            if (connected) [gConnUUIDs addObject:uuid];
            if (ended)     [gEndUUIDs  addObject:uuid];
            gInCall = !ended;
            dispatch_async(dispatch_get_main_queue(), ^{ CACRecUpdateButton(); });
            return;
        }

        // ── 挂断 ──
        if (ended && ![gEndUUIDs containsObject:uuid]) {
            [gEndUUIDs addObject:uuid];
            [gConnUUIDs removeObject:uuid];
            gInCall = NO;
            gCurrentCXCall = nil;
            CACRecLog(@"CALL ENDED %@", uuid);
            if (gRecording) CACRecStop(YES);
            dispatch_async(dispatch_get_main_queue(), ^{ CACRecUpdateButton(); });
            return;
        }

        // ── 接通 ──
        if (connected && ![gConnUUIDs containsObject:uuid]) {
            [gConnUUIDs addObject:uuid];
            gCurrentUUID = uuid;
            gCurrentCXCall = call;      // 接通瞬间的 CXCall 是取号/方向的唯一来源
            gInCall = YES;
            CACRecLog(@"CALL CONNECTED %@", uuid);
            if (CACRecMode() == 0 && CACRecEnabled() && !gRecording) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    @try { if (gInCall && !gRecording) CACRecStart(); } @catch (NSException *e) {}
                });
            }
            dispatch_async(dispatch_get_main_queue(), ^{ CACRecUpdateButton(); });
        }
    } @catch (NSException *e) {
        CACRecLog(@"callChanged EXCEPTION: %@", e.reason ?: @"?");
    }
}

@end

#pragma mark - 对外入口

/// 手动切换通知的 Darwin 回调（收到后切主线程执行）
static void CACRecToggleNotifyCallback(CFNotificationCenterRef center,
                                       void *observer,
                                       CFStringRef name,
                                       const void *object,
                                       CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { CACCallRecordToggle(); } @catch (NSException *e) {}
    });
}

void CACCallRecordInstall(void) {
    if (gInstalled) return;
    gInstalled = YES;

    @try {
        // 只有 SpringBoard 需要下发指令；采集在 root 守护进程里，与本进程无关。
        if (!CACSharedProcessIsSpringBoard()) return;

        gSeenUUIDs = [NSMutableSet set];
        gConnUUIDs = [NSMutableSet set];
        gEndUUIDs  = [NSMutableSet set];

        // 从守护进程的状态文件恢复"正在录音"，并确认守护进程真的活着
        @try {
            NSDictionary *st = [NSDictionary dictionaryWithContentsOfFile:
                                @"/var/mobile/Library/CallAssist/rec_state.plist"];
            pid_t dpid = [st[@"pid"] intValue];
            // ★ kill(pid,0) 对 root 进程从 SpringBoard 调用会返回 EPERM，
            //   但 EPERM 同样说明进程存在 —— 不能只判 ==0。
            BOOL alive = NO;
            if (dpid > 0) { errno = 0; alive = (kill(dpid, 0) == 0) || (errno == EPERM); }
            if (!alive) {
                CACRecLog(@"⚠️ 守护进程未运行（pid=%@）——录音不会生效，检查 LaunchDaemon",
                          st[@"pid"] ?: @"nil");
                gRecording = NO;
            } else if ([st[@"recording"] boolValue]) {
                gRecording = YES;
                gStartDate = [NSDate dateWithTimeIntervalSince1970:[st[@"startedAt"] doubleValue]];
                CACRecLog(@"恢复录音状态: on（守护进程 pid=%d 存活）", dpid);
            } else {
                CACRecLog(@"守护进程就绪 pid=%d", dpid);
            }
        } @catch (NSException *e) {}

        Class obsCls = NSClassFromString(@"CXCallObserver");
        if (obsCls) {
            gDelegate = [CACRecCallDelegate new];
            gObserver = [[obsCls alloc] init];
            if (gObserver) {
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
            }
        }

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        &CACRecToggleNotifyCallback,
                                        (__bridge CFStringRef)kCACRecToggleNotify,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        CACRecLog(@"INSTALLED role=command enable=%d mode=%ld observer=%d",
                  (int)CACRecEnabled(), (long)CACRecMode(), (int)(gObserver != nil));
    } @catch (NSException *e) {
        CACRecLog(@"install EXCEPTION: %@", e.reason ?: @"?");
    }
}

void CACCallRecordHandlePrefsChanged(void) {
    @try {
        if (!gInstalled) return;
        if (!CACSharedProcessIsSpringBoard()) return;
        CACRecLog(@"prefs changed: enable=%d mode=%ld", (int)CACRecEnabled(), (long)CACRecMode());
        if (!CACRecEnabled() && gRecording) CACRecStop(YES);
        dispatch_async(dispatch_get_main_queue(), ^{ CACRecUpdateButton(); });
    } @catch (NSException *e) {}
}

void CACCallRecordToggle(void) {
    @try {
        if (!CACRecEnabled()) { CACRecLog(@"toggle ignored: disabled"); return; }
        if (gRecording) {
            CACRecLog(@"toggle -> STOP");
            CACRecStop(YES);
        } else {
            CACRecLog(@"toggle -> START (inCall=%d)", (int)gInCall);
            CACRecStart();
        }
        dispatch_async(dispatch_get_main_queue(), ^{ CACRecUpdateButton(); });
    } @catch (NSException *e) {
        CACRecLog(@"toggle EXCEPTION: %@", e.reason ?: @"?");
    }
}

BOOL CACCallRecordIsRecording(void) {
    return gRecording;
}
