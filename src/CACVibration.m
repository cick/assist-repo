//
//  CACVibration.m
//  CallAssistStatusBar
//

#import "CACVibration.h"
#import "CACPrefs.h"
#import "CACShared.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>

#pragma mark - 日志

static void CACVibLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [vibr] %@\n", [NSDate date], msg];
        NSString *path = @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.weather.log";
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

#pragma mark - 振动输出

// kSystemSoundID_Vibrate = 4095（AudioToolbox 里的常量，为避免链接框架这里直接写值）
#define CAC_SYS_SOUND_VIBRATE 4095

typedef void (*CACVibFn)(uint32_t soundID, void *unused, CFDictionaryRef pattern);
typedef void (*CACSoundFn)(uint32_t soundID);

static void *gAudioToolbox = NULL;
static CACVibFn    gPlayVib   = NULL;
static CACSoundFn  gPlaySound = NULL;

static void CACVibLoadOnce(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 用 dlopen/dlsym 而不是链接框架：
        //   ① `AudioServicesPlaySystemSoundWithVibration` 是私有符号，写了原型也未必能链上；
        //   ② 少一个 Makefile 依赖 = 不会因为链接失败让整个 dylib 加载不进来。
        gAudioToolbox = dlopen("/System/Library/Frameworks/AudioToolbox.framework/AudioToolbox",
                               RTLD_LAZY);
        if (!gAudioToolbox) return;
        gPlayVib   = (CACVibFn)dlsym(gAudioToolbox, "AudioServicesPlaySystemSoundWithVibration");
        gPlaySound = (CACSoundFn)dlsym(gAudioToolbox, "AudioServicesPlaySystemSound");
    });
}

void CACVibrationPlayNow(void) {
    @try {
        CACVibLoadOnce();

        BOOL custom = [CACPrefs boolForKey:@"isCustomVibration" def:NO];

        if (custom && gPlayVib) {
            float intensity = [CACPrefs floatForKey:@"VibrationValue"       def:0.45];
            float duration  = [CACPrefs floatForKey:@"VibrationlengthValue" def:160];
            if (intensity < 0.05) intensity = 0.05;
            if (intensity > 1.0)  intensity = 1.0;
            if (duration  < 20)   duration  = 20;      // 太短系统会忽略
            if (duration  > 1000) duration  = 1000;

            // 原版用的就是这套键（Intensity / VibePattern / IsCustom）。
            // VibePattern 是「毫秒」数组，单元素 = 一次持续振动。
            NSDictionary *pat = @{
                @"Intensity"   : @(intensity),
                @"VibePattern" : @[ @(duration) ],
                @"IsCustom"    : @YES,
            };
            gPlayVib(CAC_SYS_SOUND_VIBRATE, NULL, (__bridge CFDictionaryRef)pat);
            return;
        }

        // 非自定义 / 私有符号拿不到 → 走系统默认那一记振动。
        if (gPlaySound) gPlaySound(CAC_SYS_SOUND_VIBRATE);
    } @catch (NSException *e) {}
}

#pragma mark - 通话观察

@interface CACVibDelegate : NSObject
@end

@implementation CACVibDelegate {
    NSMutableSet *_connected;
    NSMutableSet *_ended;
    NSMutableSet *_seen;
}

- (instancetype)init {
    if ((self = [super init])) {
        _connected = [NSMutableSet set];
        _ended     = [NSMutableSet set];
        _seen      = [NSMutableSet set];
    }
    return self;
}

/// CXCallObserverDelegate 的唯一回调。
/// 参数一律用 id + KVC：不 import CallKit 也就不会因为框架缺失而加载失败。
- (void)callObserver:(id)observer callChanged:(id)call {
    @try {
        if (!call) return;

        NSString *uuid = nil;
        @try { uuid = [[call valueForKey:@"UUID"] description]; } @catch (NSException *e) {}
        if (uuid.length == 0) return;

        BOOL ended     = NO, connected = NO, outgoing = NO;
        @try { ended     = [[call valueForKey:@"hasEnded"]     boolValue]; } @catch (NSException *e) {}
        @try { connected = [[call valueForKey:@"hasConnected"] boolValue]; } @catch (NSException *e) {}
        @try { outgoing  = [[call valueForKey:@"isOutgoing"]   boolValue]; } @catch (NSException *e) {}

        // 第一次见到这通电话：只登记状态，**不振动**。
        // 否则插件一加载（或 respring 时正在通话），用户会莫名其妙被振一下。
        if (![_seen containsObject:uuid]) {
            [_seen addObject:uuid];
            if (connected) [_connected addObject:uuid];
            if (ended)     [_ended addObject:uuid];
            return;
        }

        // ── 断开 ──
        if (ended) {
            if (![_ended containsObject:uuid]) {
                [_ended addObject:uuid];
                [_connected removeObject:uuid];
                if ([CACPrefs boolForKey:@"isVibration" def:NO]) {
                    NSString *key = outgoing ? @"isOldVibration" : @"inCallOldVibration";
                    if ([CACPrefs boolForKey:key def:NO]) {
                        CACVibLog(@"断开 %@", outgoing ? @"去电" : @"来电");
                        CACVibrationPlayNow();
                    }
                }
            }
            return;
        }

        // ── 接通 ──
        if (connected && ![_connected containsObject:uuid]) {
            [_connected addObject:uuid];
            if ([CACPrefs boolForKey:@"isVibration" def:NO]) {
                NSString *key = outgoing ? @"isCallVibration" : @"inCallVibration";
                if ([CACPrefs boolForKey:key def:NO]) {
                    CACVibLog(@"接通 %@", outgoing ? @"去电" : @"来电");
                    CACVibrationPlayNow();
                }
            }
        }
    } @catch (NSException *e) {}
}

@end

#pragma mark - 启动

static id gObserver = nil;
static CACVibDelegate *gDelegate = nil;

void CACVibrationStart(void) {
    static int started = 0;
    if (started) return;
    started = 1;

    @try {
        // 只在 SpringBoard 里跑：CXCallObserver 在桌面进程能看到全部通话，
        // 每个 App 里再各跑一份只会重复振动。
        if (!CACSharedProcessIsSpringBoard()) return;

        Class obsCls = NSClassFromString(@"CXCallObserver");
        if (!obsCls) { CACVibLog(@"没有 CXCallObserver"); return; }

        gDelegate = [CACVibDelegate new];
        gObserver = [[obsCls alloc] init];
        if (!gObserver) { CACVibLog(@"CXCallObserver 创建失败"); return; }

        // setDelegate:queue: —— 回调放到主队列，避免在任意线程里碰 UIView/振动。
        SEL sel = NSSelectorFromString(@"setDelegate:queue:");
        if ([gObserver respondsToSelector:sel]) {
            @try {
                NSMethodSignature *sig = [gObserver methodSignatureForSelector:sel];
                NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
                [inv setTarget:gObserver];
                [inv setSelector:sel];
                id d = gDelegate;
                id q = dispatch_get_main_queue();
                [inv setArgument:&d atIndex:2];
                [inv setArgument:&q atIndex:3];
                [inv invoke];
            } @catch (NSException *e) {
                CACVibLog(@"setDelegate 失败 %@", e.reason ?: @"?");
            }
        }

        CACVibLog(@"已启动");
    } @catch (NSException *e) {
        CACVibLog(@"启动异常 %@", e.reason ?: @"?");
    }
}
