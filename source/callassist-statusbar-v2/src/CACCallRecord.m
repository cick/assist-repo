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
#import "CACContacts.h"
#import "CACAudioRoute.h"
#import "CACPrefs.h"
#import "CACShared.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <notify.h>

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
// ★ v0.9.223：微信进程 → SpringBoard 的自动录音信号（userInfo 不跨进程，只传信号本身）
static NSString *const kCACWXRecStart  = @"com.dev.callassiststatusbar.wxrec.start";
static NSString *const kCACWXRecStop   = @"com.dev.callassiststatusbar.wxrec.stop";

#pragma mark - 日志

static void CACRecLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        // ★ v0.9.199：带上进程名 —— 之前 InCallService 的日志一条都看不到，
        //   原因是它写不了 /var/mobile/Library/Preferences（沙盒），而且日志里也没标进程。
        //   现在三个路径全试：全局偏好、自己容器 tmp、共享目录 Media，能写哪个写哪个。
        NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"?";
        NSString *line = [NSString stringWithFormat:@"%@ [record] <%@> %@\n", [NSDate date], pname, msg];
        NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
        NSArray<NSString *> *paths = @[
            kCACRecLogPath,
            [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac-reclog.txt"],
            @"/var/mobile/Media/cac-reclog.txt",
        ];
        for (NSString *lp in paths) {
            @try {
                NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:lp];
                if (fh) {
                    [fh seekToEndOfFile];
                    [fh writeData:data];
                    [fh closeFile];
                } else {
                    [data writeToFile:lp atomically:YES];
                }
            } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}
}

#pragma mark - 状态

static NSDate          *gStartDate  = nil;
static BOOL             gRecording  = NO;
static BOOL             gPrepared   = NO;   // v0.9.207：已下发 prepare（队列在跑，未接通）
static BOOL             gInCall     = NO;    // 当前是否有通话（CXCallObserver 维护，仅 SB）
static BOOL             gInstalled  = NO;
static NSString        *gCurrentUUID = nil;   // 当前通话 UUID
// ★ CXCallObserver 交给我们的 CXCall 是 SpringBoard 里唯一「活的」通话对象：
//   TUCallCenter.currentCall 在这个进程恒为 nil（真实通话在 InCallService）。
static id                gCurrentCXCall = nil;

// ★ v0.9.251：微信「去电」（从微信里拨打）根本不进 CallKit —— SB 里既没有 CXCall，
//   系统也不会往 CallHistoryDB 写记录。所以录音只能靠微信进程通知触发，
//   通话记录也只能由我们自己补一条进库，否则「最近通话」永远看不到。
static BOOL             gWXCallActive   = NO;
static BOOL             gWXCallOutgoing = NO;
static NSString        *gWXCallWho      = nil;
static NSString        *gWXCallKind     = nil;   // 微信视频 / 微信语音
static NSTimeInterval   gWXCallStart    = 0;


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

        // ★ v0.9.206：通讯录优先。TUCall 的 displayName 经常直接给号码（系统没匹配上
        //   通讯录，或号码带 +86 存得和来电不一致），这里用 daemon 导出的「号码→名字」
        //   表兜一层；命中就用名字给录音命名，不命中保持号码。
        if (![name length] && [num length]) {
            NSString *cn = CACContactNameForNumber(num);
            if ([cn isKindOfClass:[NSString class]] && cn.length) {
                name = cn;
                CACCallInfoLog(@"通讯录命中 %@ -> %@", num, cn);
            }
        }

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
            (__bridge CFStringRef)([cmd isEqualToString:@"stop"] ? kCACRecCmdStop : kCACRecCmdStart),
            NULL, NULL, YES);
        CACRecLog(@"CMD -> %@ phone=%@ uuid=%@", cmd, who, uuid);
    } @catch (NSException *e) {
        CACRecLog(@"sendCmd EXCEPTION: %@", e.reason ?: @"?");
    }
}

/// ★ v0.9.207：拨号 / 来电响铃阶段就先把 daemon 的采集队列拉起来。
///   接通那一刻只补一个 mark，音频从接通前就在连续写入，收尾按 mark 裁掉前面那段。
static NSString *CACRecPickNumber(NSDictionary *ci) {
    NSString *who = ci[@"number"];
    if (![who isKindOfClass:[NSString class]] || !who.length) who = CACRecCurrentNumber();
    return who.length ? who : @"";
}

/// ★ v0.9.228：微信视频/语音属于第三方 VoIP，响铃阶段**绝不能预录**——
///   守护进程一 setActive:YES 就会把微信的音频/麦克风链路顶掉，微信视频来电
///   于是只震动、不弹界面（语音走系统铃声通道看起来正常）。
///   这里在 SpringBoard 侧直接看 CXCall 的 provider / hasVideo，不依赖
///   通话记录库（锁屏时可能读不到）也不依赖微信进程有没有被重启。
static NSString *CACRecProviderOf(id ccall) {
    if (!ccall) return nil;
    id p = nil;
    @try { p = [ccall valueForKey:@"provider"]; } @catch (NSException *e) {}
    if (p) {
        for (NSString *k in @[ @"identifier", @"bundleIdentifier", @"name" ]) {
            @try {
                id v = [p valueForKey:k];
                if ([v isKindOfClass:[NSString class]] && [v length]) return (NSString *)v;
            } @catch (NSException *e) {}
        }
    }
    for (NSString *k in @[ @"providerIdentifier", @"bundleIdentifier" ]) {
        @try {
            id v = [ccall valueForKey:k];
            if ([v isKindOfClass:[NSString class]] && [v length]) return (NSString *)v;
        } @catch (NSException *e) {}
    }
    return nil;
}

static BOOL CACRecIsVideoCall(id ccall) {
    if (!ccall) return NO;
    BOOL v = NO;
    @try { v = [[ccall valueForKey:@"hasVideo"] boolValue]; } @catch (NSException *e) {}
    if (!v) @try { v = [[ccall valueForKey:@"isVideo"] boolValue]; } @catch (NSException *e) {}
    return v;
}

/// 需要跳过预录。
///
/// ★ v0.9.237：改成「原生蜂窝音频通话（呼出 + 呼入）都预录」。
///
///   0.9.235 为了彻底避开微信视频来电，一刀切把「所有来电」都改成不预录，
///   只呼出才预热采集队列。结果呼入原生通话接通后才冷启动录音：
///   激活 AVAudioSession + 建 AudioQueue 要 1s+，开头的话直接丢了，
///   用户反馈「录音有延迟、开头缺失」。
///
///   现在的判断只看 provider：**只有 com.apple.telephony 的原生蜂窝音频
///   通话才预录**（呼出拨号时、呼入响铃时都预热队列，接通瞬间只打帧标记）；
///   第三方 VoIP（微信 provider 是 com.tencent.xin 那一类）/ 视频通话 /
///   provider 未知 一律不预录。原生蜂窝的音频会话由系统独立管理，守护进程
///   用 MixWithOthers 不会抢它，所以呼入预录安全；微信那种自己起音频会话的
///   才会被抢，仍然跳过。这样既不复发微信问题，又把呼入录音开头补回来。
static BOOL CACRecSkipPreroll(id ccall, NSString **why) {
    if (!ccall) {
        if (why) *why = @"无通话对象";
        return YES;
    }

    // 视频通话一律不预录（响铃阶段激活采集会干扰视频链路）
    if (CACRecIsVideoCall(ccall)) {
        if (why) *why = @"视频通话";
        return YES;
    }

    NSString *pid = CACRecProviderOf(ccall);
    BOOL native = pid.length && [pid.lowercaseString hasPrefix:@"com.apple.telephony"];
    if (!native) {
        if (why) *why = pid.length
            ? [NSString stringWithFormat:@"非原生 provider=%@", pid]
            : @"provider 未知（保守跳过）";
        return YES;
    }

    // 原生蜂窝音频通话：呼出/呼入都在拨号/响铃阶段预热采集队列，
    // 接通瞬间只打帧标记 → 开头一个样本都不丢。
    if (why) *why = pid;
    return NO;
}

static BOOL CACRecPrepare(void) {
    if (gRecording || gPrepared) return YES;
    @try {
        if (!CACRecEnabled()) return NO;
        if (CACRecMode() != 0) return NO;          // 手动模式不预录
        NSString *uuid = gCurrentUUID.length ? gCurrentUUID : [[NSUUID UUID] UUIDString];
        gCurrentUUID = uuid;
        NSDictionary *ci = CACRecCurrentCallInfo();
        NSMutableDictionary *extra = [NSMutableDictionary dictionary];
        extra[@"direction"] = ci[@"direction"] ?: @"";
        if ([ci[@"name"] length]) extra[@"name"] = ci[@"name"];
        CACRecSendCmd(@"prepare", CACRecPickNumber(ci), uuid, extra);
        gPrepared = YES;
        gStartDate = [NSDate date];
        CACRecLog(@"PREPARE cmd queued uuid=%@", uuid);
        return YES;
    } @catch (NSException *e) {
        CACRecLog(@"prepare EXCEPTION: %@", e.reason ?: @"?");
        return NO;
    }
}

static BOOL CACRecStart(void);

static void CACRecMark(void) {
    if (gRecording) return;
    @try {
        if (!gPrepared) { CACRecStart(); return; }
        CACRecSendCmd(@"mark", nil, gCurrentUUID, nil);
        gRecording = YES;
        if (!gStartDate) gStartDate = [NSDate date];
        CACRecLog(@"MARK cmd queued uuid=%@", gCurrentUUID ?: @"?");
    } @catch (NSException *e) {
        CACRecLog(@"mark EXCEPTION: %@", e.reason ?: @"?");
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

        // ★ v0.9.229：微信来电不再靠注入微信进程识别，改看 CallKit 的 provider。
        //   方向位直接写「微信视频 / 微信语音」，daemon 用它做文件名前缀。
        NSString *prov = CACRecProviderOf(gCurrentCXCall);
        if (prov.length && ![prov hasPrefix:@"com.apple"]) {
            extra[@"direction"] = CACRecIsVideoCall(gCurrentCXCall) ? @"微信视频" : @"微信语音";
            extra[@"provider"] = prov;
            CACRecLog(@"第三方通话 provider=%@ -> %@", prov, extra[@"direction"]);
        }

        CACRecSendCmd(@"start", who, uuid, extra);
        gRecording = YES;
        gPrepared = NO;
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
        gPrepared = NO;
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

/// ★ v0.9.198：InCallService 接管了 FaceTime 位置时，每 0.6 秒发一次心跳；
///   SpringBoard 侧收到就隐藏自己的悬浮红点，避免一屏两个圆点。
static NSString *const kCACFaceBeatNote = @"com.dev.callassiststatusbar.facebeat";
static NSTimeInterval   gFaceBeat = 0;

static void CACFaceBeatCB(CFNotificationCenterRef center, void *observer, CFStringRef name,
                          const void *object, CFDictionaryRef userInfo) {
    gFaceBeat = [NSDate timeIntervalSinceReferenceDate];
}

/// ★ v0.9.207：录音按钮 1:1 复刻 TrollRecorder。
///   白（浅灰）圆底 + 红色同心圆图标（外环 + 中心点）；未录音时是同一个图标、蓝色；
///   录音中图标转红并带红色呼吸光晕。之前的「红点 + 呼吸缩放」全部废弃。
static UIColor *CACRecTintBlue(void) {
    return [UIColor colorWithRed:0.039 green:0.518 blue:1.0 alpha:1.0];   // #0A84FF
}
static UIColor *CACRecTintRed(void) {
    return [UIColor colorWithRed:1.0 green:0.271 blue:0.227 alpha:1.0];   // #FF453A
}

static CAShapeLayer *CACRecLayer(UIButton *dot, NSString *name, BOOL fill) {
    for (CALayer *l in dot.layer.sublayers) {
        if ([l.name isEqualToString:name] && [l isKindOfClass:[CAShapeLayer class]])
            return (CAShapeLayer *)l;
    }
    CAShapeLayer *l = [CAShapeLayer layer];
    l.name = name;
    l.frame = dot.bounds;
    l.fillColor = fill ? [UIColor whiteColor].CGColor : [UIColor clearColor].CGColor;
    l.strokeColor = [UIColor whiteColor].CGColor;
    l.contentsScale = [UIScreen mainScreen].scale;
    [dot.layer addSublayer:l];
    return l;
}

static void CACRecStyleDot(UIButton *dot, BOOL recording) {
    if (!dot) return;
    CGFloat side = CGRectGetWidth(dot.bounds) > 0 ? CGRectGetWidth(dot.bounds) : 56.0;
    UIColor *tint = recording ? CACRecTintRed() : CACRecTintBlue();

    // 白底圆（略透，压在深色通话背景上不刺眼）
    // ★ 必须用 shape layer 画：masksToBounds=NO 时 backgroundColor+cornerRadius 不会变圆
    dot.backgroundColor = [UIColor clearColor];
    dot.layer.masksToBounds = NO;
    dot.layer.borderWidth = 0.0;
    dot.layer.borderColor = [UIColor clearColor].CGColor;
    dot.imageView.image = nil;
    [dot setTitle:@"" forState:UIControlStateNormal];

    CGPoint c = CGPointMake(side / 2.0, side / 2.0);
    CAShapeLayer *disc = CACRecLayer(dot, @"cacDisc", YES);
    disc.fillColor = [UIColor colorWithWhite:0.95 alpha:0.94].CGColor;
    disc.path = [UIBezierPath bezierPathWithArcCenter:c radius:side / 2.0
                                           startAngle:0 endAngle:(CGFloat)(2 * M_PI)
                                             clockwise:YES].CGPath;
    // 外环
    // ★ v0.9.208：按 TrollRecorder 录屏实测比例（以按钮宽为 1）：
    //   外环半径 0.284、线宽 0.058、中心实心点半径 0.125，环与点之间留空。
    CAShapeLayer *ring = CACRecLayer(dot, @"cacRing", NO);
    ring.lineWidth = MAX(1.5, side * 0.058);
    ring.strokeColor = tint.CGColor;
    ring.path = [UIBezierPath bezierPathWithArcCenter:c
                                               radius:side * 0.284
                                           startAngle:0 endAngle:(CGFloat)(2 * M_PI)
                                             clockwise:YES].CGPath;
    // 中心点
    CAShapeLayer *core = CACRecLayer(dot, @"cacCore", YES);
    core.fillColor = tint.CGColor;
    core.path = [UIBezierPath bezierPathWithArcCenter:c
                                               radius:side * 0.125
                                           startAngle:0 endAngle:(CGFloat)(2 * M_PI)
                                             clockwise:YES].CGPath;

    // 红色呼吸光晕（只有录音中）—— 挂在不透明白圆上才会真的投影
    disc.shadowColor = tint.CGColor;
    disc.shadowOffset = CGSizeZero;
    disc.shadowRadius = side * 0.16;
    if (recording) {
        disc.shadowOpacity = 0.55;
        if (![disc animationForKey:@"cacRecGlow"]) {
            CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"shadowOpacity"];
            a.fromValue = @0.28;
            a.toValue   = @0.88;
            a.duration  = 1.15;
            a.autoreverses = YES;
            a.repeatCount = HUGE_VALF;
            a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            [disc addAnimation:a forKey:@"cacRecGlow"];
        }
        // 中心点极轻微的呼吸（1.0↔1.06），不抢光晕
        if (![core animationForKey:@"cacCorePulse"]) {
            CABasicAnimation *p = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
            p.fromValue = @1.0; p.toValue = @1.06;
            p.duration = 1.15; p.autoreverses = YES; p.repeatCount = HUGE_VALF;
            p.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            [core addAnimation:p forKey:@"cacCorePulse"];
        }
    } else {
        disc.shadowOpacity = 0.0;
        [disc removeAnimationForKey:@"cacRecGlow"];
        [dot.layer removeAnimationForKey:@"cacRecGlow"];
        [dot.layer removeAnimationForKey:@"cacRecPulse"];
        [core removeAnimationForKey:@"cacCorePulse"];
    }
}

static void CACRecUpdateButton(void) {
    @try {
        // ★ v0.9.198：红点本身就是「录音状态」，自动 / 手动模式都在通话中显示；
        //   若「集成录音按钮」已在通话界面接管 FaceTime 位置（有心跳），就隐藏这个悬浮点。
        BOOL faceOk = ([CACPrefs boolForKey:@"recButton" def:NO] && gFaceBeat > 0 &&
                       ([NSDate timeIntervalSinceReferenceDate] - gFaceBeat) < 2.0);
        // 自动模式下「没在录音」时默认不画灰点（界面干净），开「显示录音状态」才画；
        // 手动模式必须常显（否则用户不知道能点哪）；录音中一律实心红。
        BOOL autoIdle = (CACRecMode() == 0) && !gRecording && !CACRecShowStatus();
        BOOL show = CACRecEnabled() && gInCall && !faceOk && !autoIdle;
        if (!show) {
            gBtnWindow.hidden = YES;
            return;
        }
        if (!gBtnWindow) {
            UIWindow *key = CACRecKeyWindow();
            CGRect b = key ? key.bounds : [UIScreen mainScreen].bounds;
            // ★ 窗口只有按钮那么大 —— 绝不覆盖全屏，不会吞掉通话界面的触摸
            CGFloat w = 56.0, h = 56.0;
            CGRect frame = CGRectMake(CGRectGetWidth(b) - w - 14, 62, w, h);
            gBtnWindow = [[UIWindow alloc] initWithFrame:frame];
            gBtnWindow.windowLevel = UIWindowLevelStatusBar + 5;
            if (@available(iOS 13.0, *)) {
                if (key.windowScene) gBtnWindow.windowScene = key.windowScene;
            }
            UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
            btn.frame = gBtnWindow.bounds;
            btn.layer.cornerRadius = w / 2.0;
            btn.layer.masksToBounds = NO;   // 呼吸光晕要露在外面
            // target 用常驻的 delegate 对象，保证按钮存活期间 target 不会被释放
            [btn addTarget:gDelegate action:@selector(recButtonTapped:)
          forControlEvents:UIControlEventTouchUpInside];
            gRecBtn = btn;
            [gBtnWindow addSubview:btn];
        }
        CACRecStyleDot(gRecBtn, gRecording);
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
            // ★ v0.9.207：一看到通话（呼出拨号 / 来电响铃）就让采集队列跑起来
            // ★ v0.9.228：第三方 VoIP（微信）/ 视频通话除外 —— 抢音频会话会毁掉
            //   对方的来电界面与铃声
            if (!ended && !connected) {
                NSString *why = nil;
                BOOL skip = CACRecSkipPreroll(call, &why);
                CACRecLog(@"CALL provider/video 判定 skip=%d (%@) uuid=%@",
                          (int)skip, why ?: @"?", uuid);
                if (!skip) {
                    @try { CACRecPrepare(); } @catch (NSException *e) {}
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{ CACRecUpdateButton(); });
            return;
        }

        // ── 挂断 ──
        if (ended && ![gEndUUIDs containsObject:uuid]) {
            [gEndUUIDs addObject:uuid];
            [gConnUUIDs removeObject:uuid];
            gInCall = NO;
            gCurrentCXCall = nil;
            CACRecLog(@"CALL ENDED %@ (recording=%d prepared=%d)",
                      uuid, (int)gRecording, (int)gPrepared);
            // ★ v0.9.216：以前只看 gRecording —— 未接来电 / 响铃中挂断时它还是 NO，
            //   于是 stop 永远不发，守护进程的会话就一直挂着（之后所有通话都被
            //   「已在录音，忽略 start」吃掉，什么都不录）。现在只要准备过就发。
            if (gRecording || gPrepared) CACRecStop(YES);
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
                // ★ v0.9.207：不再等 0.8s —— 队列已在 prepare 阶段跑起来，这里只打标记
                @try { CACRecMark(); } @catch (NSException *e) {}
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

#pragma mark - 通话界面「录音」按钮（替换 FaceTime）v0.9.199

static NSString *const kCACRecStatePath = @"/var/mobile/Library/CallAssist/rec_state.plist";
static __weak UIControl *gFaceOriginal = nil;
static UIButton  *gFaceDot  = nil;
static NSTimer   *gFaceTimer = nil;
static NSTimeInterval gFaceLastDump = 0;
static BOOL gFaceLoggedOverlay = NO;

/// 录音状态：优先 daemon 的状态文件；读不到就依次试共享目录 / 自己的 tmp。
static BOOL gFaceLocalRec = NO;   // 文件读不到时才用：点一下翻一下，至少看得见

static BOOL CACFaceRecordingState(void) {
    NSArray<NSString *> *paths = @[
        kCACRecStatePath,
        @"/var/mobile/Media/callassist/rec_state.plist",
        [NSTemporaryDirectory() stringByAppendingPathComponent:@"cac_rec_state.plist"],
    ];
    for (NSString *p in paths) {
        NSDictionary *st = [NSDictionary dictionaryWithContentsOfFile:p];
        if (st) return [st[@"recording"] boolValue];   // 文件是权威
    }
    return gFaceLocalRec;
}

static void CACFaceRestore(void) {
    if (gFaceOriginal) { gFaceOriginal.hidden = NO; gFaceOriginal = nil; }
    if (gFaceDot) { [gFaceDot removeFromSuperview]; gFaceDot = nil; }
    gFaceLoggedOverlay = NO;
}

/// InCallService 里 CACRecKeyWindow 常常拿不到（它的 window 不是 scene key），
/// 这里从所有 window 里挑一个真正可见、有 rootViewController 的。
static UIWindow *CACFaceHostWindow(void) {
    NSMutableArray<UIWindow *> *all = [NSMutableArray array];
    @try {
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                [all addObjectsFromArray:((UIWindowScene *)sc).windows];
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        [all addObjectsFromArray:[UIApplication sharedApplication].windows];
#pragma clang diagnostic pop
    } @catch (NSException *e) {}
    UIWindow *best = nil;
    for (UIWindow *w in all) {
        if (w.hidden || w.alpha < 0.01) continue;
        if (!w.rootViewController) continue;
        if (@available(iOS 13.0, *)) {
            if (w.windowScene &&
                w.windowScene.activationState != UISceneActivationStateForegroundActive) continue;
        }
        if (w.isKeyWindow) return w;
        if (!best || w.windowLevel >= best.windowLevel) best = w;
    }
    return best;
}

static BOOL CACFaceValidSize(UIView *v) {
    CGSize sz = v.bounds.size;
    return sz.width >= 20 && sz.width <= 220 && sz.height >= 20 && sz.height <= 220;
}

/// ★ v0.9.231：当前是不是视频通话（含视频来电）。
///
/// 背景：`CACFaceLooksLikeFaceTime()` 认按钮时把「视频 / video」也算命中，
/// 这套规则是给**音频通话**界面里那个 FaceTime 键用的。视频通话界面本身
/// 到处是「视频」字样的控件（本地预览、摄像头开关），一旦命中就会
/// `hidden = YES` 把系统自己的控件藏掉 —— 微信视频来电黑屏正是这样来的。
/// 所以视频通话期间：**不认、不藏、不替换**，并把之前藏过的控件还原。
/// ★ v0.9.235：视图层兜底判定（见 CACFaceWindowLooksLikeVideo 的实现）。
static BOOL CACFaceWindowLooksLikeVideo(void);
static UIView *CACFindViewByClassName(UIView *root, NSString *cls, int depth);

static BOOL CACFaceAnyVideoCall(void) {
    // ★ v0.9.235：先看界面本身。
    //   TUCallCenter 在 InCallService 里偶尔拿不到当前 call（尤其第三方 VoIP
    //   的锁屏来电），只看 hasVideo 会漏判，随后 CACFaceTick 就会把视频界面上
    //   的控件当成 FaceTime 键 hidden=YES —— 微信视频来电「黑屏/没界面」。
    if (CACFaceWindowLooksLikeVideo()) return YES;
    @try {
        Class cc = NSClassFromString(@"TUCallCenter");
        if (!cc) return NO;
        SEL sh = NSSelectorFromString(@"sharedInstance");
        if (![cc respondsToSelector:sh]) return NO;
        id center = nil;
        @try {
            IMP imp = [cc methodForSelector:sh];
            if (imp) center = ((id (*)(id, SEL))imp)(cc, sh);
        } @catch (NSException *e) {}
        if (!center) return NO;
        NSArray *calls = nil;
        for (NSString *k in @[@"currentAudioAndVideoCalls", @"currentCalls", @"calls"]) {
            @try {
                id v = [center valueForKey:k];
                if ([v isKindOfClass:[NSArray class]] && [(NSArray *)v count]) { calls = v; break; }
            } @catch (NSException *e) {}
        }
        for (id c in calls) {
            @try { if ([[c valueForKey:@"hasVideo"] boolValue]) return YES; } @catch (NSException *e) {}
        }
    } @catch (NSException *e) {}
    return NO;
}

/// ★ v0.9.208：把按钮「图标自身的无障碍名」也纳入识别。
///   iOS 16 通话界面的按钮是 PHAudioControlsButton，标题是无障碍标签，
///   但有些情况下系统只把名字挂在 UIImage 上，只看 view 会漏。
static NSString *CACFaceViewText(UIView *v) {
    NSMutableString *s = [NSMutableString string];
    if (v.accessibilityLabel.length)      [s appendFormat:@" %@", v.accessibilityLabel];
    if (v.accessibilityIdentifier.length) [s appendFormat:@" %@", v.accessibilityIdentifier];
    if (v.accessibilityHint.length)       [s appendFormat:@" %@", v.accessibilityHint];
    if ([v isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)v;
        UIImage *img = [b imageForState:UIControlStateNormal] ?: [b imageForState:UIControlStateSelected];
        if (img.accessibilityIdentifier.length) [s appendFormat:@" %@", img.accessibilityIdentifier];
        if (img.accessibilityLabel.length)      [s appendFormat:@" %@", img.accessibilityLabel];
    }
    // 官方类：PHAudioControlsButton 的 controlType 是判断「这是哪个按钮」的权威字段
    if ([v respondsToSelector:NSSelectorFromString(@"controlType")]) {
        @try {
            id t = [v valueForKey:@"controlType"];
            if (t) [s appendFormat:@" controlType=%@", t];
        } @catch (NSException *e) {}
    }
    return s;
}

/// 认 FaceTime 按钮：无障碍标签（FaceTime / 视频）+ 图标名 + 类名兜底。
static BOOL CACFaceLooksLikeFaceTime(UIView *v) {
    NSString *hay = [NSString stringWithFormat:@"%@ %@",
                     CACFaceViewText(v), NSStringFromClass([v class])].lowercaseString;
    if (hay.length < 4) return NO;
    if ([hay containsString:@"facetime"]) return YES;
    if ([hay containsString:@"视频"])      return YES;
    if ([hay containsString:@"video"])     return YES;   // video.fill / 视频通话 都命中
    return NO;
}

static UIView *CACFindViewByClassName(UIView *root, NSString *cls, int depth) {
    if (!root || depth > 60) return nil;
    if ([NSStringFromClass([root class]) isEqualToString:cls]) return root;
    for (UIView *v in root.subviews) {
        UIView *r = CACFindViewByClassName(v, cls, depth + 1);
        if (r) return r;
    }
    return nil;
}

/// ★ v0.9.235：从界面本身判断「当前是不是视频来电/视频通话」。
///
/// 官方原版（CallAssist 2.9.7）在 InCallService 里 hook 的正是这几个视频 VoIP 类：
///   VideoVoipReceiverView / VideoVoipCallerView / VoIPReceiverViewController /
///   VoIPCallerViewController
/// 它们只在视频来电/视频通话时出现在窗口树里，比 TUCallCenter.hasVideo 可靠。
/// 一旦命中，录音键替换与免提接听都必须完全放手，绝不能再 hidden / 插视图。
static BOOL CACFaceWindowLooksLikeVideo(void) {
    static NSArray<NSString *> *kVideoClasses = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        kVideoClasses = @[ @"VideoVoipReceiverView", @"VideoVoipCallerView",
                           @"VoIPReceiverViewController", @"VoIPCallerViewController",
                           @"PHVideoCallViewController", @"PHVideoCallControlsView" ];
    });

    NSMutableArray<UIWindow *> *wins = [NSMutableArray array];
    @try {
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                [wins addObjectsFromArray:((UIWindowScene *)sc).windows];
            }
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        [wins addObjectsFromArray:[UIApplication sharedApplication].windows];
#pragma clang diagnostic pop
    } @catch (NSException *e) {}

    for (UIWindow *w in wins) {
        if (w.hidden || w.alpha < 0.05) continue;
        NSString *vcName = NSStringFromClass([w.rootViewController class]);
        for (NSString *cn in kVideoClasses) {
            if ([vcName isEqualToString:cn]) return YES;
            if (CACFindViewByClassName(w, cn, 0)) return YES;
        }
    }
    return NO;
}

static UIControl *CACFaceFindIn(UIView *root, int depth) {
    if (!root || depth > 40) return nil;
    if ([root isKindOfClass:[UIControl class]] && root.tag != 0xCAFE &&
        CACFaceValidSize(root) && CACFaceLooksLikeFaceTime(root)) {
        return (UIControl *)root;
    }
    for (UIView *v in root.subviews) {
        UIControl *r = CACFaceFindIn(v, depth + 1);
        if (r) return r;
    }
    return nil;
}

/// ★ v0.9.208：优先在官方容器 PHAudioCallControlsView 里找。
/// ★ v0.9.235：**删掉「全窗口兜底」**。
///
///   以前找不到官方容器时会 CACFaceFindIn(win) 全窗口扫「视频/video」关键字，
///   而视频来电界面本身到处是这种字样的控件 —— 一旦命中就 hidden=YES，
///   微信视频来电会直接黑屏/没有可点界面。这与官方原版的做法相反：
///   官方原版只在 PHAudioCallViewController / PHAudioCallControlsView 这层
///   通话控件里做替换，从不碰任意窗口里的视频控件。
///   现在只认官方音频控件容器；认不到就退化成右上角悬浮录音点，
///   视觉上不 hiding 任何系统控件。
static UIControl *CACFaceFind(UIWindow *win) {
    UIView *controls = CACFindViewByClassName(win, @"PHAudioCallControlsView", 0);
    if (controls) {
        UIControl *b = CACFaceFindIn(controls, 0);
        if (b) return b;
    }
    UIView *bar = CACFindViewByClassName(win, @"PHBottomBar", 0);
    if (bar) {
        UIControl *b = CACFaceFindIn(bar, 0);
        if (b) return b;
    }
    return nil;
}

static NSMutableString *gDumpBuf = nil;
static NSInteger        gDumpCount = 0;

static void CACFaceDumpWalk(UIView *v, int d) {
    if (!v || !gDumpBuf || gDumpCount > 500 || d > 30) return;
    if ([v isKindOfClass:[UIControl class]] ||
        v.accessibilityLabel.length || v.accessibilityIdentifier.length) {
        gDumpCount++;
        [gDumpBuf appendFormat:@"%*s%@ label='%@' id='%@' frame=%@ hidden=%d\n",
         (d * 2), "", NSStringFromClass([v class]),
         v.accessibilityLabel ?: @"", v.accessibilityIdentifier ?: @"",
         NSStringFromCGRect([v convertRect:v.bounds toView:nil]), (int)v.hidden];
    }
    for (UIView *c in v.subviews) CACFaceDumpWalk(c, d + 1);
}

/// 视图树快照：只在「没认到 FaceTime 按钮」时写，用来定位真机上那个按钮长什么样。
static void CACFaceDumpTree(UIWindow *win) {
    @try {
        NSMutableString *s = [NSMutableString string];
        [s appendFormat:@"[incall] pid=%d pname=%@ bid=%@ win=%@ bounds=%@\n",
         getpid(), [[NSProcessInfo processInfo] processName] ?: @"?",
         [[NSBundle mainBundle] bundleIdentifier] ?: @"?",
         NSStringFromClass([win class]), NSStringFromCGRect(win.bounds)];
        gDumpBuf = s;
        gDumpCount = 0;
        CACFaceDumpWalk(win, 0);
        gDumpBuf = nil;
        NSData *d = [s dataUsingEncoding:NSUTF8StringEncoding];
        [d writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"ui_tree.txt"] atomically:YES];
        [d writeToFile:@"/var/mobile/Media/cac-ui-tree.txt" atomically:YES];
    } @catch (NSException *e) {}
}

/// ★ v0.9.208：官方的通话控制容器单独落一份快照。
///   里面每个 PHAudioControlsButton 都带 controlType —— 这是判断
///   「哪个按钮是 FaceTime」最权威的字段，真机跑一次就能定死。
static void CACFaceDumpControls(UIWindow *win) {
    @try {
        UIView *controls = CACFindViewByClassName(win, @"PHAudioCallControlsView", 0);
        if (!controls) return;
        NSMutableString *s = [NSMutableString string];
        [s appendFormat:@"[controls] %@ frame=%@\n",
         NSStringFromClass([controls class]),
         NSStringFromCGRect([controls convertRect:controls.bounds toView:nil])];
        NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:controls];
        NSInteger n = 0;
        while (stack.count && n < 120) {
            UIView *v = stack.firstObject;
            [stack removeObjectAtIndex:0];
            n++;
            [s appendFormat:@"%@ frame=%@ hidden=%d label='%@' id='%@' %@\n",
             NSStringFromClass([v class]),
             NSStringFromCGRect([v convertRect:v.bounds toView:nil]),
             (int)v.hidden,
             v.accessibilityLabel ?: @"",
             v.accessibilityIdentifier ?: @"",
             CACFaceViewText(v)];
            [stack addObjectsFromArray:v.subviews];
        }
        NSData *d = [s dataUsingEncoding:NSUTF8StringEncoding];
        [d writeToFile:@"/var/mobile/Media/cac-controls.txt" atomically:YES];
    } @catch (NSException *e) {}
}

// ★ v0.9.208：接管官方「请求发起视频通话」的回调。
//   音频通话界面右下角那个 FaceTime 按钮，点下去最终走到这个方法
//   （PHAudioCallViewController 实现 audioCallControlsViewControllerRequestedVideoPresentation:）。
//   我们把这一格改成录音键：录音按钮开关打开时，点它不再发起视频通话，而是切换录音。
static IMP gOrigVideoPres = NULL;

static void CACVideoPresHook(id self, SEL _cmd, id ctrl) {
    @try {
        // ★ v0.9.235：视频通话期间绝不拦截「发起/升级视频」的回调。
        //   这个 hook 本来是给音频通话界面的 FaceTime 键改录音键用的；
        //   如果系统在视频来电里也走这条回调，拦截就等于把视频界面掐掉，
        //   表现正是锁屏/解锁都不弹视频来电。视频通话一律放行给系统。
        if (CACFaceAnyVideoCall()) {
            CACRecLog(@"[incall] 视频通话 → 放行系统视频回调（不改为录音键）");
        } else if ([CACPrefs boolForKey:@"recButton" def:YES] && CACRecEnabled()) {
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                 (__bridge CFStringRef)kCACRecToggleNotify,
                                                 NULL, NULL, true);
            CACRecLog(@"[incall] 按下通话界面录音键 → 切换录音（已拦截视频通话请求）");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (gFaceDot) CACRecStyleDot(gFaceDot, CACFaceRecordingState());
            });
            return;
        }
    } @catch (NSException *e) {}
    if (gOrigVideoPres) ((void (*)(id, SEL, id))gOrigVideoPres)(self, _cmd, ctrl);
}

static void CACInstallVideoHook(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    SEL sel = NSSelectorFromString(@"audioCallControlsViewControllerRequestedVideoPresentation:");
    NSArray<NSString *> *names = @[ @"PHAudioCallViewController",
                                    @"PHAudioCallControlsViewController",
                                    @"PHInCallRootViewController" ];
    for (NSString *n in names) {
        Class c = NSClassFromString(n);
        if (!c) continue;
        Method m = class_getInstanceMethod(c, sel);
        if (!m) continue;
        gOrigVideoPres = method_getImplementation(m);
        method_setImplementation(m, (IMP)CACVideoPresHook);
        CACRecLog(@"[incall] 已接管 %@ 的视频通话回调（FaceTime 位置改录音键）", n);
        return;
    }
    CACRecLog(@"[incall] 未找到视频通话回调实现类，仅做视觉替换");
}

static UIButton *CACFaceMakeDot(CGRect frame, UIView *parent) {
    UIButton *dot = [UIButton buttonWithType:UIButtonTypeCustom];
    dot.tag = 0xCAFE;
    dot.frame = frame;
    [dot addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
        (void)a;
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)kCACRecToggleNotify,
                                             NULL, NULL, true);
        gFaceLocalRec = !CACFaceRecordingState();
        if (gFaceDot) CACRecStyleDot(gFaceDot, gFaceLocalRec);
    }] forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:dot];
    return dot;
}

static void CACFaceTick(void) {
    @try {
        if (![CACPrefs boolForKey:@"recButton" def:YES] || !CACRecEnabled()) {
            CACFaceRestore();
            return;
        }
        // ★ v0.9.231：视频通话不参与「FaceTime 位置改录音键」。
        //   以前这里会在视频界面上按「视频/video」关键字隐藏系统控件，
        //   微信视频来电因此黑屏 / 看不到画面。视频通话只还原、不动手。
        if (CACFaceAnyVideoCall()) {
            static int vlog = 0;
            if (vlog < 4) { vlog++; CACRecLog(@"[incall] 视频通话 → 不替换系统控件（已还原）"); }
            CACFaceRestore();
            return;
        }
        UIWindow *win = CACFaceHostWindow();
        if (!win) return;

        UIControl *ft = CACFaceFind(win);
        if (ft) {
            if (gFaceOriginal != ft) {
                CACFaceRestore();
                gFaceOriginal = ft;
                ft.hidden = YES;
                gFaceDot = CACFaceMakeDot(ft.frame, ft.superview);
                gFaceDot.autoresizingMask = ft.autoresizingMask;
                CACRecLog(@"[incall] 已接管 FaceTime 按钮 frame=%@ super=%@",
                          NSStringFromCGRect(ft.frame), NSStringFromClass([ft.superview class]));
            }
            CACRecStyleDot(gFaceDot, CACFaceRecordingState());
            notify_post(kCACFaceBeatNote.UTF8String);
        } else {
            // 没认到 FaceTime 按钮也要能用：在窗口右上角挂一个同款圆点。
            // 同时把视图树存下来，下一版按真机层级精确适配。
            if (gFaceOriginal) { gFaceOriginal.hidden = NO; gFaceOriginal = nil; }
            BOOL needNew = (gFaceDot == nil || gFaceDot.superview != win);
            if (needNew) {
                if (gFaceDot) [gFaceDot removeFromSuperview];
                CGRect b = win.bounds;
                CGFloat top = 66;
                if (@available(iOS 11.0, *)) top = win.safeAreaInsets.top + 52;
                gFaceDot = CACFaceMakeDot(CGRectMake(b.size.width - 30 - 16, top, 30, 30), win);
                if (!gFaceLoggedOverlay) {
                    gFaceLoggedOverlay = YES;
                    CACRecLog(@"[incall] 未找到 FaceTime 按钮，改用右上角悬浮点 win=%@ bounds=%@",
                              NSStringFromClass([win class]), NSStringFromCGRect(b));
                    CACRecLog(@"[incall] state A=%@(%d) B=%@(%d) C=%@(%d)",
                              kCACRecStatePath,
                              (int)[[NSFileManager defaultManager] isReadableFileAtPath:kCACRecStatePath],
                              @"/var/mobile/Media/callassist/rec_state.plist",
                              (int)[[NSFileManager defaultManager] isReadableFileAtPath:@"/var/mobile/Media/callassist/rec_state.plist"],
                              @"tmp/cac_rec_state.plist",
                              (int)[[NSFileManager defaultManager] isReadableFileAtPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"cac_rec_state.plist"]]);
                }
            }
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            if (now - gFaceLastDump > 8.0) {
                gFaceLastDump = now;
                CACFaceDumpTree(win);
                CACFaceDumpControls(win);   // ★ v0.9.208：官方控件容器单独记一份
            }
            CACRecStyleDot(gFaceDot, CACFaceRecordingState());
            notify_post(kCACFaceBeatNote.UTF8String);
        }
    } @catch (NSException *e) {
        CACRecLog(@"[incall] tick EXCEPTION %@", e.reason ?: @"?");
    }
}

void CACRecInCallUIInstall(void) {
    static BOOL installed = NO;
    if (installed) return;
    NSString *pname = [[NSProcessInfo processInfo] processName] ?: @"";
    NSString *bid   = ([[NSBundle mainBundle] bundleIdentifier] ?: @"").lowercaseString;

    // ★ v0.9.199：进入函数先记一行，日志走多路径回退，能看到才算真的生效
    NSFileManager *fm = [NSFileManager defaultManager];
    CACRecLog(@"[incall] probe pname=%@ bid=%@ recButton=%d stateA=%d stateB=%d media=%d",
              pname, bid ?: @"?", (int)[CACPrefs boolForKey:@"recButton" def:NO],
              (int)[fm isReadableFileAtPath:kCACRecStatePath],
              (int)[fm isReadableFileAtPath:@"/var/mobile/Media/callassist/rec_state.plist"],
              (int)[fm isReadableFileAtPath:@"/var/mobile/Media"]);

    if (!([pname isEqualToString:@"InCallService"] ||
          [bid isEqualToString:@"com.apple.incallservice"])) return;
    installed = YES;

    CACInstallVideoHook();
    // ★ v0.9.209：通话音频输出（来电/拨出 分别 跟随系统/听筒/免提）
    @try { CACAudioRouteInstall(); } @catch (NSException *e) {}
    gFaceTimer = [NSTimer scheduledTimerWithTimeInterval:0.6 repeats:YES
                                                   block:^(NSTimer *t) { (void)t; CACFaceTick(); }];
    [[NSRunLoop mainRunLoop] addTimer:gFaceTimer forMode:NSRunLoopCommonModes];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ CACFaceTick(); });
    CACRecLog(@"[incall] UI installed recButton=%d", (int)[CACPrefs boolForKey:@"recButton" def:NO]);
}

#pragma mark - 微信视频自动录音（微信进程发通知，这里下指令给 daemon）

/// ★ v0.9.253：微信进程把「来电/去电、语音/视频、对端名字」写在它自己容器的
///   cac-wxstate.plist；守护进程镜像到 Library/CallAssist。这里优先读镜像。
static NSDictionary *CACWXReadState(void) {
    double now = [[NSDate date] timeIntervalSince1970];

    // ① 直接读微信容器的原始文件：守护进程镜像最多慢 1 秒，而去电没有 PushKit
    //    预置状态，慢这一秒就会把上一通的「来电/名字」套到这一通上（tag 全错）。
    @try {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *base = @"/var/mobile/Containers/Data/Application";
        NSArray *dirs = [fm contentsOfDirectoryAtPath:base error:NULL];
        NSDictionary *best = nil;
        double bestTs = 0;
        for (NSString *d in dirs) {
            NSString *p = [[base stringByAppendingPathComponent:d]
                           stringByAppendingPathComponent:@"tmp/cac-wxstate.plist"];
            NSDictionary *x = [NSDictionary dictionaryWithContentsOfFile:p];
            if (![x isKindOfClass:[NSDictionary class]]) continue;
            double ts = [x[@"ts"] doubleValue];
            if (ts <= 0 || now - ts > 600) continue;
            if (ts > bestTs) { bestTs = ts; best = x; }
        }
        if (best) return best;
    } @catch (NSException *e) {}

    // ② 守护进程镜像（微信容器读不到时的兜底）
    NSArray *paths = @[@"/var/mobile/Library/CallAssist/wxstate.plist",
                       @"/var/mobile/Media/cac-wxstate.plist"];
    for (NSString *p in paths) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:p];
        if (![d isKindOfClass:[NSDictionary class]]) continue;
        double ts = [d[@"ts"] doubleValue];
        if (ts > 0 && now - ts > 600) continue;
        return d;
    }
    return nil;
}

static void CACWXRecStartCallback(CFNotificationCenterRef center, void *observer,
                                  CFStringRef name, const void *object,
                                  CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            if (gInCall || gRecording || gPrepared) {
                CACRecLog(@"[wxrec] START 忽略：电话中=%d 录音中=%d 预录中=%d",
                          (int)gInCall, (int)gRecording, (int)gPrepared);
                return;
            }
            // ★ v0.9.253：微信进程只在真正接通（PlayAndRecord + VoiceChat/VideoChat）
            //   时才发这条通知，所以这里**不再看 CXCall** —— 微信来电/去电都不进
            //   CallKit，用 CXCall 判断只会把正常通话全挡掉（0.9.252 的真机日志：
            //   「START 忽略：通话尚未接通」，实际是已接通的微信语音）。
            NSDictionary *wxst = CACWXReadState();
            BOOL incoming = [wxst[@"incoming"] boolValue];
            NSString *kindRaw = [wxst[@"kind"] isKindOfClass:[NSString class]] ? wxst[@"kind"] : nil;
            BOOL video = [kindRaw isEqualToString:@"video"];
            NSString *who = [wxst[@"name"] isKindOfClass:[NSString class]] ? wxst[@"name"] : nil;
            if (who.length > 32) who = [who substringToIndex:32];
            if (!who.length) {
                @try {
                    NSString *nm = [NSString stringWithContentsOfFile:@"/var/mobile/Media/cac-wxname.txt"
                                                            encoding:NSUTF8StringEncoding error:NULL];
                    nm = [nm stringByTrimmingCharactersInSet:
                          [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    if (nm.length && nm.length <= 32) who = nm;
                } @catch (NSException *e) {}
            }
            if (!who.length) who = @"微信通话";
            NSString *direction = video ? @"微信视频" : @"微信语音";

            NSString *uuid = [[NSUUID UUID] UUIDString];
            gCurrentUUID = uuid;
            gCurrentCXCall = nil;
            gWXCallActive = YES;
            gWXCallOutgoing = !incoming;
            gWXCallStart = [[NSDate date] timeIntervalSince1970];
            gWXCallWho = [who copy];
            gWXCallKind = [direction copy];
            CACRecSendCmd(@"start", who, uuid,
                          @{ @"direction": direction,
                             @"provider": @"com.tencent.xin",
                             @"incoming": @(incoming) });
            gRecording = YES;
            gPrepared = NO;
            gStartDate = [NSDate date];
            CACRecLog(@"[wxrec] START %@ uuid=%@ who=%@ incoming=%d state=%@",
                      direction, uuid, who, (int)incoming, wxst ?: @"(nil)");
            CACRecUpdateButton();
        } @catch (NSException *e) {
            CACRecLog(@"[wxrec] start EXCEPTION %@", e.reason ?: @"?");
        }
    });
}

static void CACWXRecStopCallback(CFNotificationCenterRef center, void *observer,
                                 CFStringRef name, const void *object,
                                 CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            if (!gRecording && !gPrepared) {
                CACRecLog(@"[wxrec] STOP 忽略：本进程未在录音");
                return;
            }
            CACRecLog(@"[wxrec] STOP 微信视频");
            BOOL wasWX = gWXCallActive;
            BOOL outgoing = gWXCallOutgoing;
            NSTimeInterval st = gWXCallStart;
            NSString *savedWho = gWXCallWho;
            NSString *savedKind = gWXCallKind;
            gWXCallActive = NO;
            gWXCallOutgoing = NO;
            gWXCallWho = nil;
            gWXCallKind = nil;
            gWXCallStart = 0;

            CACRecStop(YES);
            CACRecUpdateButton();

            if (wasWX) {
                // ★ v0.9.253：微信来电/去电都不进 CallKit，系统不会写 CallHistoryDB，
                //   所以**两个方向都补**（0.9.251 只补去电，导致来电只能录音、看不到记录）。
                //   daemon 收 stop 要先收尾混流，2 秒后再发写入指令，避免互相覆盖。
                NSTimeInterval dur = st > 0 ? ([[NSDate date] timeIntervalSince1970] - st) : 0;
                NSString *kind = savedKind.length ? savedKind : @"微信语音";
                NSString *nm = savedWho;
                @try {
                    NSString *f = [NSString stringWithContentsOfFile:@"/var/mobile/Media/cac-wxname.txt"
                                                            encoding:NSUTF8StringEncoding error:NULL];
                    f = [f stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    if (f.length && f.length <= 32) nm = f;
                } @catch (NSException *e) {}
                if (!nm.length) nm = @"微信通话";
                BOOL origin = outgoing;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    CACRecSendCmd(@"wxrecord", nm, nil,
                                  @{ @"start": @(st),
                                     @"duration": @(dur),
                                     @"direction": kind,
                                     @"provider": @"com.tencent.xin",
                                     @"originated": @(origin) });
                    CACRecLog(@"[wxrec] 补写通话记录 who=%@ dur=%.1fs kind=%@ originated=%d",
                              nm, dur, kind, (int)origin);
                });
            }
        } @catch (NSException *e) {
            CACRecLog(@"[wxrec] stop EXCEPTION %@", e.reason ?: @"?");
        }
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

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        &CACFaceBeatCB,
                                        (__bridge CFStringRef)kCACFaceBeatNote,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        // ★ v0.9.223：微信视频自动录音信号
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        &CACWXRecStartCallback,
                                        (__bridge CFStringRef)kCACWXRecStart,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        &CACWXRecStopCallback,
                                        (__bridge CFStringRef)kCACWXRecStop,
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
