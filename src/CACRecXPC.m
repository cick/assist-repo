//
//  CACRecXPC.m
//  CallAssistStatusBar v2
//
//  对接原版 root 音频服务 com.xybp888.callaudioservice。
//  协议来自对 CallAudioService + 原版 tweak 主库的逆向（见工作区 memory 2026-11-20）：
//    · Mach service : com.xybp888.callaudioservice
//    · 服务端协议   : ping / sendMessageWithName:arguments:
//    · 客户端协议   : pong / receiveMessageWithName:arguments:
//    · 消息名       : startRecording / stopRecording
//    · 参数 key     : UUID / name / contactName / contactNumber / recordingSource ...
//  底层就是标准 NSXPC；initWithMachServiceName:options: 在 iOS SDK 标 unavailable，
//  用 objc_msgSend 函数指针绕过（越狱环境运行时存在，xpcprobe 已真机验证可连）。
//
//  ★ 绝不阻塞通话主线程：消息 one-way 异步发出；连接懒建 + 全局复用 + 锁保护。
//

#import "CACRecXPC.h"
#import <objc/message.h>

static NSString *const kCACRecService = @"com.xybp888.callaudioservice";
static NSString *const kCACRecXPCLog =
    @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.record.log";

static void CACXPCLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [xpc] %@\n", [NSDate date], msg];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:kCACRecXPCLog];
        if (fh) {
            [fh seekToEndOfFile];
            [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [fh closeFile];
        } else {
            [line writeToFile:kCACRecXPCLog atomically:YES
                     encoding:NSUTF8StringEncoding error:NULL];
        }
    } @catch (NSException *e) {}
}

// 服务端暴露给客户端的协议（客户端 -> 服务端）
@protocol CACRecXpcServer
- (void)ping;
- (void)sendMessageWithName:(NSString *)name arguments:(NSDictionary *)arguments;
@end

// 客户端导出协议（服务端 -> 客户端回调），签名必须与服务端期望一致
@protocol CACRecXpcClient
- (void)pong;
- (void)receiveMessageWithName:(NSString *)name arguments:(NSDictionary *)arguments;
@end

@interface CACRecXpcDelegate : NSObject <CACRecXpcClient>
@end
@implementation CACRecXpcDelegate
- (void)pong { CACXPCLog(@"<-- pong"); }
- (void)receiveMessageWithName:(NSString *)name arguments:(NSDictionary *)arguments {
    CACXPCLog(@"<-- recv %@ %@", name, arguments);
}
@end

static NSXPCConnection *gConn      = nil;
static CACRecXpcDelegate *gDelg    = nil;
static NSObject *gConnLock         = nil;
static NSDate   *gLastConnect      = nil;

static void CACRecXPCEnsureInit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gConnLock = [NSObject new];
        gDelg = [CACRecXpcDelegate new];
    });
}

/// 懒建立全局连接（加锁）。失败返回 nil，下次会重试。
static id<CACRecXpcServer> CACRecXPCProxy(void) {
    CACRecXPCEnsureInit();
    @synchronized (gConnLock) {
        if (!gConn) {
            @try {
                typedef NSXPCConnection *(*InitFn)(id, SEL, id, NSUInteger);
                InitFn initFn = (InitFn)objc_msgSend;
                NSXPCConnection *c = initFn([NSXPCConnection alloc],
                                            @selector(initWithMachServiceName:options:),
                                            kCACRecService, (NSUInteger)0);
                if (!c) { CACXPCLog(@"create connection FAILED"); return nil; }
                c.exportedObject = gDelg;
                c.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(CACRecXpcClient)];
                c.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(CACRecXpcServer)];
                __weak typeof(NSXPCConnection *) weakC = c;
                c.invalidationHandler = ^{
                    @synchronized (gConnLock) {
                        if (gConn == weakC) gConn = nil;
                    }
                    CACXPCLog(@"connection invalidated");
                };
                c.interruptionHandler = ^{ CACXPCLog(@"connection interrupted"); };
                [c resume];
                gConn = c;
                gLastConnect = [NSDate date];
                CACXPCLog(@"connected to %@", kCACRecService);
            } @catch (NSException *e) {
                CACXPCLog(@"connect EXCEPTION: %@", e.reason ?: @"?");
                gConn = nil;
                return nil;
            }
        }
        // 用带 errorHandler 的 proxy，通信失败能落到日志，便于真机定位
        id<CACRecXpcServer> proxy = [gConn remoteObjectProxyWithErrorHandler:^(NSError *e) {
            CACXPCLog(@"proxy error: %@", e.localizedDescription ?: @"?");
        }];
        return proxy;
    }
}

static void CACRecXPCSend(NSString *name, NSDictionary *args) {
    @try {
        id<CACRecXpcServer> proxy = CACRecXPCProxy();
        if (!proxy) { CACXPCLog(@"send %@ skipped: no proxy", name); return; }
        [proxy sendMessageWithName:name arguments:args];
        CACXPCLog(@"--> %@ %@", name, args);
    } @catch (NSException *e) {
        CACXPCLog(@"send %@ EXCEPTION: %@", name, e.reason ?: @"?");
    }
}

void CACRecXPCStart(NSString *uuid, NSString *name, NSString *number) {
    @try {
        // 原版服务读 com.xybp888.CallAssistSetting 的 isCallRecord 开关；
        // 确保它存在且为 YES，否则服务端可能静默忽略 startRecording。
        @try {
            NSString *pp = @"/var/mobile/Library/Preferences/com.xybp888.CallAssistSetting.plist";
            NSMutableDictionary *pd = [NSMutableDictionary dictionaryWithContentsOfFile:pp] ?: [NSMutableDictionary dictionary];
            pd[@"isCallRecord"] = @YES;
            [pd writeToFile:pp atomically:YES];
        } @catch (NSException *e) {}

        NSMutableDictionary *args = [NSMutableDictionary dictionary];
        NSString *u = uuid.length ? uuid : [[NSUUID UUID] UUIDString];
        NSString *n = name.length ? name : @"未知号码";
        args[@"UUID"] = u;
        args[@"name"] = n;
        args[@"contactName"] = n;
        args[@"contactNumber"] = number.length ? number : @"";
        args[@"recordingSource"] = @"system";  // 原版合法值：system / SB（CallKit 会被服务端忽略）
        args[@"recording"] = @YES;
        args[@"recordingOwner"] = @"CallAssistStatusBar";
        args[@"noUUID"] = @"noUUID";
        CACRecXPCSend(@"startRecording", args);
        // 原版还有一条 Darwin 通知触发双路采集（mic+speaker 合成），一并发出兜底
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("callassist.recording.convertMicSpeaker"),
                                             NULL, NULL, YES);
        CACXPCLog(@"posted convertMicSpeaker");
    } @catch (NSException *e) {
        CACXPCLog(@"start EXCEPTION: %@", e.reason ?: @"?");
    }
}

void CACRecXPCStop(NSString *uuid) {
    @try {
        NSMutableDictionary *args = [NSMutableDictionary dictionary];
        if (uuid.length) args[@"UUID"] = uuid;
        CACRecXPCSend(@"stopRecording", args);
    } @catch (NSException *e) {
        CACXPCLog(@"stop EXCEPTION: %@", e.reason ?: @"?");
    }
}

void CACRecXPCInvalidate(void) {
    @try {
        @synchronized (gConnLock) {
            [gConn invalidate];
            gConn = nil;
        }
        CACXPCLog(@"invalidated (will reconnect on next message)");
    } @catch (NSException *e) {}
}
