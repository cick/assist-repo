//
//  main.m  —  CACRecDaemon
//
//  通话录音守护进程（root，launchd 常驻）
//
//  架构（与官方 callassist 3.5.5 的 CallAudioService 同源技术）：
//    ATAudioTapDescription  ->  描述要抓哪一路音频
//        kATAudioTapDescriptionPIDSpeaker    (-2) 系统输出 = 通话对端
//        kATAudioTapDescriptionPIDMicrophone (-3) 本机麦克风 = 自己
//    ATAudioTap             ->  由描述创建的实际 tap 对象
//    AudioQueueNewInput     ->  建输入队列
//    AudioQueueSetProperty(queue, 'qtob', tap, 8)  ->  让队列吃 tap 的数据
//    AudioFileWritePackets  ->  落盘（PCM Float32 CAF，便于最后混音）
//
//  停止时把两路 PCM 合成一条 m4a：L=对端 / R=自己，然后删除临时 CAF。
//
//  指令通道（与插件侧约定）：
//    Darwin 通知 com.dev.callassiststatusbar.reccmd.start / .stop
//    负载文件 /var/mobile/Library/CallAssist/rec_cmd.plist
//      { action: start|stop, phone: "...", uuid: "...", path: "..." }
//

#import <Foundation/Foundation.h>
#import "CACContacts.h"
#import "CACRecordName.h"
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#include <math.h>
#include <sqlite3.h>
#include <unistd.h>
#include <pwd.h>
#include <sys/stat.h>

#pragma mark - 私有 AudioToolbox

#define kATPIOMic     0xFFFFFFFD   // -3
#define kATPIOspeaker 0xFFFFFFFE   // -2
#define kATPIOSystem  0xFFFFFFFF   // -1
#define kAQPropTapOutputBypass 'qtob'

@interface ATAudioTapDescription : NSObject
- (instancetype)initTapInternalWithFormat:(AVAudioFormat *)fmt PIDs:(id)pids;
- (instancetype)initProcessTapInternalWithFormat:(AVAudioFormat *)fmt PID:(int)pid;
@end

@interface ATAudioTap : NSObject
- (instancetype)initWithTapDescription:(ATAudioTapDescription *)desc;
@end

#pragma mark - 路径与常量

static NSString *const kBaseDir   = @"/var/mobile/Library/CallAssist";
// ★ v0.9.175：落盘到 /var/jb/usr/share/callassist/Recordings。
//   电话 App 读不到 /var/mobile/Library/...（沙盒），详情页播放条必须能直接读文件。
static NSString *const kRecordDir = @"/var/jb/usr/share/callassist/Recordings";
static NSString *const kCmdFile   = @"/var/mobile/Library/CallAssist/rec_cmd.plist";
static NSString *const kStateFile = @"/var/mobile/Library/CallAssist/rec_state.plist";
static NSString *const kLogFile   = @"/var/mobile/Library/CallAssist/recdaemon.log";
// ★ v0.9.293：卡槽 UUID → 主号/副号 映射（root 写，跨通话学习 + 客服号校准）
static NSString *const kSimMapPath = @"/var/jb/usr/share/callassist/simmap.plist";

static NSString *const kNotifyStart = @"com.dev.callassiststatusbar.reccmd.start";
static NSString *const kNotifyStop  = @"com.dev.callassiststatusbar.reccmd.stop";
static NSString *const kNotifyDone  = @"com.dev.callassiststatusbar.recdone";

// 文件操作通道（删除录音）。UI 进程在沙盒里读得到、写不了 —— rename/unlink 一律被拒，
// 所以真正的删除交给 root 的 daemon 干。
static NSString *const kNotifyFileCmd = @"com.dev.callassiststatusbar.filecmd";

// ★ v0.9.207：预录（preroll）+ 接通标记。
//   以前是「接通后 0.8s 才发 start」，再加建队列 0.5s，开头必然丢 1s+。
//   现在拨号/响铃阶段就把 AudioQueue 跑起来，接通瞬间只打一个帧号标记，
//   收尾混音时把标记之前的帧裁掉 —— 接通那一刻起一个样本都不丢。
static BOOL    gPreroll    = NO;    // 已起队列但还没接通
static BOOL    gConnected  = NO;    // 已接通（决定 state 里的 recording 真值）
static SInt64  gMarkSpk    = -1;    // 接通时对端已录帧数（<0 表示从未接通）
static SInt64  gMarkMic    = -1;
static NSTimeInterval gConnectAt = 0;
static NSTimeInterval gStartAt   = 0;    // 本会话 prepare 的时刻（watchdog 判挂起用）

static const double kSampleRate = 48000.0;   // ★ 必须是 48k：44.1k 在 iOS 16 上 tap 队列建不起来（start 返回 0 但永不回调）
static const int    kNumBuffers = 3;

#pragma mark - 日志

static void RLog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    static NSDateFormatter *df = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ df = [[NSDateFormatter alloc] init]; df.dateFormat = @"HH:mm:ss"; });
    NSString *line = [NSString stringWithFormat:@"%@ %@\n", [df stringFromDate:[NSDate date]], s];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:kLogFile];
    if (fh) { [fh seekToEndOfFile]; [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [fh closeFile]; }
    else { [line writeToFile:kLogFile atomically:YES encoding:NSUTF8StringEncoding error:NULL]; }
}

#pragma mark - 总开关（0.9.369）
// ★ 录音 daemon 是独立 root 进程，之前只认 reccmd.start，从不读首页「启用插件」。
//   结果：关掉总开关后 dylib 不发 start 了，但正在录的 daemon 不会停；
//   且万一旧指令残留在 rec_cmd.plist，daemon 仍会照录。
//   这里在每次真正开录前读一次镜像 plist 的 Enabled，关就不录。
static NSString *const kMasterMirror = @"/var/jb/usr/share/callassist/prefs.plist";
static BOOL CACMasterEnabled(void) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kMasterMirror];
    id v = [d isKindOfClass:[NSDictionary class]] ? d[@"Enabled"] : nil;
    if (v == nil) return YES;   // 镜像还没生成/老版本：不误伤，照旧
    if ([v respondsToSelector:@selector(boolValue)]) return [v boolValue];
    return YES;
}

#pragma mark - 单路录音器

@interface CACChannelRecorder : NSObject {
@public
    AudioQueueRef        _queue;
    AudioFileID          _file;
    AudioQueueBufferRef  _bufs[kNumBuffers];
    AudioStreamBasicDescription _fmt;
    SInt64               _packet;
    BOOL                 _running;
    NSString            *_path;
    long long            _bytes;
    int                  _writeErrLogged;
    long                 _cbCount;
    id                   _tap;      // 必须强引用！AudioQueue 只存裸指针，不 retain
    id                   _desc;     // ATAudioTapDescription
}
- (instancetype)initWithChannels:(UInt32)channels tapPID:(int)pid path:(NSString *)path tag:(NSString *)tag;
- (BOOL)start;
- (void)stop;
- (BOOL)isRunning;
- (long long)bytes;
- (void)dispose;
@end

static void CACRecIOProc(void *inUserData, AudioQueueRef aq, AudioQueueBufferRef buf,
                         const AudioTimeStamp *ts, UInt32 nPackets,
                         const AudioStreamPacketDescription *pd) {
    CACChannelRecorder *self = (__bridge CACChannelRecorder *)inUserData;
    self->_cbCount++;
    if (nPackets == 0 && self->_fmt.mBytesPerPacket != 0) {
        nPackets = buf->mAudioDataByteSize / self->_fmt.mBytesPerPacket;
    }
    if (self->_file) {
        UInt32 n = nPackets;
        OSStatus st = AudioFileWritePackets(self->_file, false, buf->mAudioDataByteSize,
                                            pd, self->_packet, &n, buf->mAudioData);
        if (st == noErr) {
            self->_packet += n;
            self->_bytes += buf->mAudioDataByteSize;
        } else if (self->_writeErrLogged < 3) {
            self->_writeErrLogged++;
            RLog(@"[rec] write err=%d size=%u", (int)st, (unsigned)buf->mAudioDataByteSize);
        }
    }
    if (self->_running) AudioQueueEnqueueBuffer(aq, buf, 0, NULL);
}

@implementation CACChannelRecorder

- (instancetype)initWithChannels:(UInt32)channels tapPID:(int)pid path:(NSString *)path tag:(NSString *)tag {
    if ((self = [super init])) {
        _path = [path copy];
        _packet = 0; _bytes = 0; _running = NO; _writeErrLogged = 0;

        AVAudioFormat *af = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32
                                                             sampleRate:kSampleRate
                                                               channels:(AVAudioChannelCount)channels
                                                            interleaved:YES];
        if (!af) { RLog(@"[%@] AVAudioFormat nil", tag); return nil; }
        _fmt = *[af streamDescription];

        Class descCls = NSClassFromString(@"ATAudioTapDescription");
        Class tapCls  = NSClassFromString(@"ATAudioTap");
        if (!descCls || !tapCls) { RLog(@"[%@] ATAudioTap* 不存在", tag); return nil; }

        ATAudioTapDescription *desc = nil;
        if ([descCls instancesRespondToSelector:@selector(initTapInternalWithFormat:PIDs:)]) {
            desc = [[descCls alloc] initTapInternalWithFormat:af PIDs:@[ @(pid) ]];
        } else {
            desc = [[descCls alloc] initProcessTapInternalWithFormat:af PID:pid];
        }
        if (!desc) { RLog(@"[%@] tap description 创建失败", tag); return nil; }

        ATAudioTap *tap = [[tapCls alloc] initWithTapDescription:desc];
        if (!tap) { RLog(@"[%@] ATAudioTap 创建失败", tag); return nil; }
        _tap = tap;      // 关键：保住对象，否则局部变量出作用域即释放 → tap 失效、数据恒 0
        _desc = desc;

        OSStatus st = AudioQueueNewInput(&_fmt, CACRecIOProc, (__bridge void *)self,
                                         NULL, NULL, 0x800, &_queue);
        if (st != noErr || !_queue) { RLog(@"[%@] AudioQueueNewInput rc=%d", tag, (int)st); return nil; }

        st = AudioQueueSetProperty(_queue, kAQPropTapOutputBypass, (__bridge void *)tap, 8);
        if (st != noErr) {
            RLog(@"[%@] setProperty(qtob) rc=%d  ← tap 被拒", tag, (int)st);
            AudioQueueDispose(_queue, true); _queue = NULL;
            return nil;
        }

        [[NSFileManager defaultManager] removeItemAtPath:_path error:NULL];
        CFURLRef url = CFURLCreateWithFileSystemPath(NULL, (__bridge CFStringRef)_path,
                                                     kCFURLPOSIXPathStyle, false);
        st = AudioFileCreateWithURL(url, kAudioFileCAFType, &_fmt, kAudioFileFlags_EraseFile, &_file);
        CFRelease(url);
        if (st != noErr) {
            RLog(@"[%@] create caf rc=%d", tag, (int)st);
            AudioQueueDispose(_queue, true); _queue = NULL;
            return nil;
        }

        // ★ v0.9.237：缓冲从 0.5s 降到 0.2s。队列启动后第一批数据更早写盘，
        //   「接通瞬间」那段语音被丢的概率显著下降（呼出预录走 mark 裁剪，
        //   呼入冷启动 / 接听时重建 都受这个延迟影响）。
        UInt32 bufSize = (UInt32)(kSampleRate * _fmt.mBytesPerFrame * 0.2);
        if (bufSize < 0x4000) bufSize = 0x4000;
        for (int i = 0; i < kNumBuffers; i++) {
            AudioQueueAllocateBuffer(_queue, bufSize, &_bufs[i]);
            AudioQueueEnqueueBuffer(_queue, _bufs[i], 0, NULL);
        }
        RLog(@"[%@] 就绪 ch=%u pid=%d bufSize=%u -> %@", tag, (unsigned)channels, pid,
             (unsigned)bufSize, [_path lastPathComponent]);
    }
    return self;
}

- (BOOL)start {
    if (_running) return YES;
    _running = YES;                 // 必须先置位：IOProc 里靠它决定是否把 buffer 塞回队列
    OSStatus st = AudioQueueStart(_queue, NULL);
    if (st != noErr) {
        _running = NO;
        RLog(@"[rec] AudioQueueStart rc=%d (%@)", (int)st, [_path lastPathComponent]);
        return NO;
    }
    UInt32 running = 0, sz = sizeof(running);
    OSStatus gs = AudioQueueGetProperty(_queue, kAudioQueueProperty_IsRunning, &running, &sz);
    RLog(@"[rec] start rc=%d isRunning=%u (gs=%d) %@", (int)st, (unsigned)running, (int)gs, _path.lastPathComponent);
    return YES;
}

- (void)stop {
    if (!_running) return;
    _running = NO;
    AudioQueueStop(_queue, false);   // false = 排空后再停，别丢最后一段
}

- (BOOL)isRunning { return _running; }
- (long long)bytes { return _bytes; }

- (void)dispose {
    if (_queue) { AudioQueueDispose(_queue, true); _queue = NULL; }
    if (_file) { AudioFileClose(_file); _file = 0; }
}

@end

#pragma mark - 混音（两路 PCM CAF -> 一条 m4a）

static BOOL CACMixToM4A(NSString *spkPath, NSString *micPath, NSString *outPath,
                        long long skipFrames) {
    ExtAudioFileRef spk = NULL, mic = NULL, out = NULL;
    BOOL ok = NO;

    AudioStreamBasicDescription f32s = {0};
    f32s.mSampleRate = kSampleRate;
    f32s.mFormatID = kAudioFormatLinearPCM;
    f32s.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked;
    f32s.mBytesPerPacket = 4 * 2;
    f32s.mFramesPerPacket = 1;
    f32s.mBytesPerFrame = 4 * 2;
    f32s.mChannelsPerFrame = 2;
    f32s.mBitsPerChannel = 32;

    AudioStreamBasicDescription f32m = f32s;
    f32m.mBytesPerPacket = 4;
    f32m.mBytesPerFrame = 4;
    f32m.mChannelsPerFrame = 1;

    if (spkPath) {
        CFURLRef u = CFURLCreateWithFileSystemPath(NULL, (__bridge CFStringRef)spkPath,
                                                   kCFURLPOSIXPathStyle, false);
        OSStatus st = ExtAudioFileOpenURL(u, &spk);
        CFRelease(u);
        if (st != noErr) { RLog(@"[mix] open spk rc=%d", (int)st); spk = NULL; }
        else ExtAudioFileSetProperty(spk, kExtAudioFileProperty_ClientDataFormat, sizeof(f32s), &f32s);
    }
    if (micPath) {
        CFURLRef u = CFURLCreateWithFileSystemPath(NULL, (__bridge CFStringRef)micPath,
                                                   kCFURLPOSIXPathStyle, false);
        OSStatus st = ExtAudioFileOpenURL(u, &mic);
        CFRelease(u);
        if (st != noErr) { RLog(@"[mix] open mic rc=%d", (int)st); mic = NULL; }
        else ExtAudioFileSetProperty(mic, kExtAudioFileProperty_ClientDataFormat, sizeof(f32m), &f32m);
    }
    if (!spk && !mic) { RLog(@"[mix] 两路都没有，放弃"); return NO; }

    AudioStreamBasicDescription aac = {0};
    aac.mFormatID = kAudioFormatMPEG4AAC;
    aac.mSampleRate = kSampleRate;
    aac.mChannelsPerFrame = 2;
    UInt32 sz = sizeof(aac);
    AudioFormatGetProperty(kAudioFormatProperty_FormatInfo, 0, NULL, &sz, &aac);
    aac.mChannelsPerFrame = 2;

    [[NSFileManager defaultManager] removeItemAtPath:outPath error:NULL];
    CFURLRef ou = CFURLCreateWithFileSystemPath(NULL, (__bridge CFStringRef)outPath,
                                                kCFURLPOSIXPathStyle, false);
    OSStatus st = ExtAudioFileCreateWithURL(ou, kAudioFileM4AType, &aac, NULL,
                                            kAudioFileFlags_EraseFile, &out);
    CFRelease(ou);
    if (st != noErr) {
        RLog(@"[mix] create m4a rc=%d", (int)st);
        if (spk) ExtAudioFileDispose(spk);
        if (mic) ExtAudioFileDispose(mic);
        return NO;
    }
    ExtAudioFileSetProperty(out, kExtAudioFileProperty_ClientDataFormat, sizeof(f32s), &f32s);

    const UInt32 kFrames = 4096;
    float *spkBuf = (float *)calloc(kFrames * 2, sizeof(float));
    float *micBuf = (float *)calloc(kFrames, sizeof(float));
    float *mixBuf = (float *)calloc(kFrames * 2, sizeof(float));
    UInt32 spkEOF = 0, micEOF = 0;
    long long total = 0;
    long long skipped = 0;

    while (1) {
        UInt32 spkWant = 0, micWant = 0;

        if (spk && !spkEOF) {
            spkWant = kFrames;
            AudioBufferList abl;
            abl.mNumberBuffers = 1;
            abl.mBuffers[0].mNumberChannels = 2;
            abl.mBuffers[0].mDataByteSize = kFrames * 2 * 4;
            abl.mBuffers[0].mData = spkBuf;
            if (ExtAudioFileRead(spk, &spkWant, &abl) != noErr || spkWant == 0) spkEOF = 1;
        }
        if (mic && !micEOF) {
            micWant = kFrames;
            AudioBufferList abl;
            abl.mNumberBuffers = 1;
            abl.mBuffers[0].mNumberChannels = 1;
            abl.mBuffers[0].mDataByteSize = kFrames * 4;
            abl.mBuffers[0].mData = micBuf;
            if (ExtAudioFileRead(mic, &micWant, &abl) != noErr || micWant == 0) micEOF = 1;
        }

        UInt32 n = MAX(spkWant, micWant);
        if (n == 0) break;

        // ★ 裁掉接通前那段（拨号音 / 等待音）
        if (skipFrames > 0 && skipped < skipFrames) {
            UInt32 drop = (UInt32)MIN((long long)n, skipFrames - skipped);
            skipped += drop;
            if (spk) {
                if (drop < spkWant) {
                    memmove(spkBuf, spkBuf + (size_t)drop * 2, (size_t)(spkWant - drop) * 2 * sizeof(float));
                    spkWant -= drop;
                } else spkWant = 0;
            }
            if (mic) {
                if (drop < micWant) {
                    memmove(micBuf, micBuf + drop, (size_t)(micWant - drop) * sizeof(float));
                    micWant -= drop;
                } else micWant = 0;
            }
            n -= drop;
            if (n == 0) continue;
        }

        for (UInt32 i = 0; i < n; i++) {
            float spkS = 0, micS = 0;
            if (spk && i < spkWant) {
                spkS = spkBuf[i * 2];
                float rr = spkBuf[i * 2 + 1];
                if (fabsf(rr) > fabsf(spkS)) spkS = rr;   // 对端：取能量大的声道，避免单声道落空
            }
            if (mic && i < micWant) micS = micBuf[i];

            // 实测：麦克风那路比系统输出低约 11dB（rms -33 vs -22），直接并列会「只有对方」。
            // 抬 2.8 倍后两路同档，且 L 偏对端 / R 偏自己、各掺一部分对方：
            // 立体声下能分辨主次，单声道下混（听筒、外放）双方都不会丢。
            float mg = micS * 2.8f;
            float l = 0.90f * spkS + 0.40f * mg;
            float r = 0.50f * spkS + 0.72f * mg;
            mixBuf[i * 2]     = tanhf(l * 0.90f) * 1.02f;   // tanh 软限幅，避免叠加削波
            mixBuf[i * 2 + 1] = tanhf(r * 0.90f) * 1.02f;
        }

        AudioBufferList outAbl;
        outAbl.mNumberBuffers = 1;
        outAbl.mBuffers[0].mNumberChannels = 2;
        outAbl.mBuffers[0].mDataByteSize = n * 2 * 4;
        outAbl.mBuffers[0].mData = mixBuf;
        if (ExtAudioFileWrite(out, n, &outAbl) != noErr) { RLog(@"[mix] write fail at %lld", total); break; }
        total += n;
    }

    free(spkBuf); free(micBuf); free(mixBuf);
    if (spk) ExtAudioFileDispose(spk);
    if (mic) ExtAudioFileDispose(mic);
    ExtAudioFileDispose(out);

    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:outPath error:NULL];
    unsigned long long fsz = [attr[NSFileSize] unsignedLongLongValue];
    RLog(@"[mix] 完成 frames=%lld 文件=%llu 字节 -> %@", total, fsz, [outPath lastPathComponent]);
    ok = (fsz > 2048);
    return ok;
}

#pragma mark - 会话

static CACChannelRecorder *gSpk = nil;
static CACChannelRecorder *gMic = nil;
static NSString *gBasePath = nil;     // 不带扩展名
static NSString *gPhone = nil;
static NSString *gUUID = nil;
static BOOL gActive = NO;

// ★ v0.9.200：InCallService 的沙盒读不到 /var/mobile/Library/CallAssist，
//   实测 stateA=0 stateB=0 media=0 —— 所以通话界面的红点永远不知道该变红。
//   daemon 有 AppDataContainers 权限，直接把同一份状态写进它自己容器的 tmp，
//   InCallService 读自己的 NSTemporaryDirectory() 就能拿到。
static NSString *gInCallContainer = nil;

static NSString *CACInCallStatePath(BOOL rescan) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (rescan) gInCallContainer = nil;
    if (!gInCallContainer) {
        NSString *base = @"/var/mobile/Containers/Data/Application";
        NSArray<NSString *> *us = [fm contentsOfDirectoryAtPath:base error:NULL];
        for (NSString *u in us) {
            NSString *d = [base stringByAppendingPathComponent:u];
            NSString *meta = [d stringByAppendingPathComponent:@".com.apple.mobile_container_manager.metadata.plist"];
            NSDictionary *m = [NSDictionary dictionaryWithContentsOfFile:meta];
            // 真机值是 com.apple.InCallService（大小写混排），必须忽略大小写比对
            NSString *mid = m[@"MCMMetadataIdentifier"];
            if ([mid isKindOfClass:[NSString class]] &&
                [mid.lowercaseString isEqualToString:@"com.apple.incallservice"]) {
                gInCallContainer = d;
                break;
            }
        }
    }
    if (!gInCallContainer) return nil;
    return [gInCallContainer stringByAppendingPathComponent:@"tmp/cac_rec_state.plist"];
}

static void CACWriteState(void) {
    NSDictionary *d = @{
        @"recording": @(gActive && gConnected),
        @"phone": gPhone ?: @"",
        @"uuid": gUUID ?: @"",
        @"startedAt": @(gConnected && gConnectAt > 0 ? gConnectAt
                            : [[NSDate date] timeIntervalSince1970]),
        @"pid": @(getpid()),
        @"preroll": @(gPreroll),
    };
    [d writeToFile:kStateFile atomically:YES];

    for (int attempt = 0; attempt < 2; attempt++) {
        NSString *p = CACInCallStatePath(attempt > 0);
        if (!p) return;
        if ([d writeToFile:p atomically:YES]) {
            struct passwd *pw = getpwnam("mobile");
            if (pw) chown(p.fileSystemRepresentation, pw->pw_uid, pw->pw_gid);
            return;
        }
    }
    RLog(@"[state] 写 InCallService 容器失败");
}

// 独立 daemon 没有别人替它激活 audio session；不激活的话 AudioQueueStart 会"假成功"
// （rc=0 但 kAudioQueueProperty_IsRunning 恒 0、IOProc 永不被调用）。
static void CACEnsureAudioSession(void) {
    Class sessCls = NSClassFromString(@"AVAudioSession");
    if (!sessCls) { RLog(@"[sess] AVAudioSession 类不存在"); return; }
    @try {
        AVAudioSession *s = [sessCls sharedInstance];
        if (!s) { RLog(@"[sess] sharedInstance=nil"); return; }
        NSError *err = nil;
        BOOL a = [s setCategory:AVAudioSessionCategoryPlayAndRecord
                           mode:AVAudioSessionModeDefault
                        options:AVAudioSessionCategoryOptionMixWithOthers
                          error:&err];
        RLog(@"[sess] setCategory=%d err=%@", (int)a, err ? err.localizedDescription : @"nil");
        err = nil;
        BOOL b = [s setActive:YES error:&err];
        RLog(@"[sess] setActive=%d err=%@", (int)b, err ? err.localizedDescription : @"nil");
    } @catch (NSException *e) {
        RLog(@"[sess] session 异常: %@", e.reason);
    }
}

#pragma mark - 通话记录兜底（号码 / 方向）

/// 系统通话记录库（root 可读）。字段：ZADDRESS / ZORIGINATED / ZNAME / ZDATE。
/// ZDATE 是 Core Data 时间（2001-01-01 起秒），与 NSDate.timeIntervalSinceReferenceDate 同基准。
static NSString *const kCallHistoryDB = @"/var/mobile/Library/CallHistoryDB/CallHistory.storedata";

/// ★ 锁屏时该系统库受数据保护（NSFileProtectionComplete），
///   fileExistsAtPath / open 一律失败 —— 这是「录音名一直是未知号码」的真正原因。
///   用 isReadableFileAtPath 判可读，读不到就排队等解锁。
static BOOL CACDBReadable(void) {
    const char *p = kCallHistoryDB.fileSystemRepresentation;
    if (access(p, R_OK) == 0) return YES;
    static int lastErr = 0;
    if (errno != lastErr) {                 // 同一个 errno 只记一次，免得刷日志
        lastErr = errno;
        RLog(@"[fix] 库不可读 errno=%d(%s)", errno, strerror(errno));
    }
    return NO;
}

/// ★ v0.9.251：微信「去电」根本不进 CallKit，系统也就不会写通话记录 ——
///   「最近通话」里永远看不到它。录音结束后 SpringBoard 发 wxrecord 指令，
///   这里往 CallHistoryDB 补一条真实记录（字段与微信来电的记录同构），
///   这样列表、详情、录音条走的都是原生那条路径，不需要任何假数据。
static BOOL CACInsertWXCallRecord(NSDictionary *info) {
    if (!CACDBReadable()) {
        RLog(@"[wxrec] 补记录跳过：库不可读（锁屏数据保护）");
        return NO;
    }
    NSString *who = info[@"phone"];
    if (![who isKindOfClass:[NSString class]] || !who.length) who = @"微信通话";
    double start = [info[@"start"] doubleValue];
    if (!(start > 0)) start = [[NSDate date] timeIntervalSince1970];
    double dur = [info[@"duration"] doubleValue];
    if (!(dur > 0)) dur = 0;
    NSString *provider = info[@"provider"];
    if (![provider isKindOfClass:[NSString class]] || !provider.length)
        provider = @"532LCLCWL8.com.tencent.xin";
    BOOL originated = [info[@"originated"] boolValue];
    NSString *uuid = [[NSUUID UUID] UUIDString];

    sqlite3 *db = NULL;
    if (sqlite3_open_v2(kCallHistoryDB.fileSystemRepresentation, &db,
                        SQLITE_OPEN_READWRITE, NULL) != SQLITE_OK) {
        RLog(@"[wxrec] 打开库（读写）失败 rc=%d", db ? sqlite3_errcode(db) : -1);
        if (db) sqlite3_close(db);
        return NO;
    }
    sqlite3_busy_timeout(db, 1500);

    sqlite3_int64 maxPk = 0;
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(db, "SELECT Z_MAX FROM Z_PRIMARYKEY WHERE Z_ENT=2", -1, &st, NULL) == SQLITE_OK) {
        if (sqlite3_step(st) == SQLITE_ROW) maxPk = sqlite3_column_int64(st, 0);
        sqlite3_finalize(st);
        st = NULL;
    }
    sqlite3_int64 pk = maxPk + 1;

    const char *ins =
        "INSERT INTO ZCALLRECORD (Z_PK,Z_ENT,Z_OPT,ZANSWERED,ZCALL_CATEGORY,ZCALLTYPE,"
        "ZDISCONNECTED_CAUSE,ZFILTERED_OUT_REASON,ZHANDLE_TYPE,ZJUNKCONFIDENCE,"
        "ZNUMBER_AVAILABILITY,ZORIGINATED,ZREAD,ZVERIFICATIONSTATUS,ZDATE,ZDURATION,"
        "ZADDRESS,ZISO_COUNTRY_CODE,ZLOCATION,ZNAME,ZSERVICE_PROVIDER,ZUNIQUE_ID,ZIMAGEURL) "
        "VALUES (?1,2,1,1,1,0,6,0,1,0,0,?2,1,0,?3,?4,?5,'','',?6,?7,?8,'')";

    BOOL ok = NO;
    if (sqlite3_prepare_v2(db, ins, -1, &st, NULL) == SQLITE_OK) {
        double zdate = start - 978307200.0;      // Core Data 纪元（2001-01-01）
        sqlite3_bind_int64(st, 1, pk);
        sqlite3_bind_int(st, 2, originated ? 1 : 0);
        sqlite3_bind_double(st, 3, zdate);
        sqlite3_bind_double(st, 4, dur);
        sqlite3_bind_text(st, 5, who.UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(st, 6, who.UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(st, 7, provider.UTF8String, -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(st, 8, uuid.UTF8String, -1, SQLITE_TRANSIENT);
        ok = (sqlite3_step(st) == SQLITE_DONE);
        if (!ok) RLog(@"[wxrec] INSERT 失败 rc=%d %s", sqlite3_errcode(db), sqlite3_errmsg(db));
        sqlite3_finalize(st);
        st = NULL;
    } else {
        RLog(@"[wxrec] INSERT prepare 失败 %s", sqlite3_errmsg(db));
    }

    if (ok) {
        char upd[256];
        snprintf(upd, sizeof(upd), "UPDATE Z_PRIMARYKEY SET Z_MAX=%lld WHERE Z_ENT=2", (long long)pk);
        if (sqlite3_exec(db, upd, NULL, NULL, NULL) != SQLITE_OK)
            RLog(@"[wxrec] Z_PRIMARYKEY 更新失败 %s", sqlite3_errmsg(db));
        sqlite3_close(db);
        // ★ daemon 是 root，新建的 -wal/-shm 会变成 root:wheel，
        //   mobile 的 CallHistory 进程之后就写不动了 —— 必须交还 mobile:mobile。
        for (NSString *suffix in @[@"", @"-wal", @"-shm"]) {
            NSString *p = [kCallHistoryDB stringByAppendingString:suffix];
            if ([[NSFileManager defaultManager] fileExistsAtPath:p])
                chown(p.fileSystemRepresentation, 501, 501);
        }
        RLog(@"[wxrec] 已补通话记录 pk=%lld who=%@ dur=%.1f orig=%d",
             (long long)pk, who, dur, (int)originated);
        return YES;
    }
    sqlite3_close(db);
    return NO;
}

#pragma mark - 卡槽 → 主号/副号 映射（v0.9.293）

/// UUID → 标签（主号/副号）的持久化映射。
/// iOS 不暴露「这通电话用哪张卡」，但 CallHistory 的 ZLOCALPARTICIPANTUUID
/// 稳定区分两张卡。用两条可靠线索标定：
///   ① 客服号校准：10086→移动→主号、10010→联通→副号、10000→电信→副号；
///   ② 学习顺序：未校准的 UUID 按首次出现顺序 → 主号、副号。
/// 结果写 simmap.plist，跨通话/跨重启稳定。
static NSMutableDictionary *gSimMap = nil;

static NSMutableDictionary *CACSimMapLoad(void) {
    if (gSimMap) return gSimMap;
    NSMutableDictionary *m = [NSMutableDictionary dictionaryWithContentsOfFile:kSimMapPath];
    if (![m isKindOfClass:[NSMutableDictionary class]])
        m = [m isKindOfClass:[NSDictionary class]] ? [m mutableCopy] : [NSMutableDictionary dictionary];
    gSimMap = m;
    return gSimMap;
}

static void CACSimMapSave(void) {
    @try {
        if ([gSimMap writeToFile:kSimMapPath atomically:YES]) chmod(kSimMapPath.fileSystemRepresentation, 0644);
    } @catch (NSException *e) {}
}

/// 对方号码是不是运营商客服号 → 可标定本机卡
static NSString *CACSimCarrierOfNumber(NSString *num) {
    if (![num isKindOfClass:[NSString class]]) return nil;
    NSString *d = [[num componentsSeparatedByCharactersInSet:
        [[NSCharacterSet decimalDigitCharacterSet] invertedSet]] componentsJoinedByString:@""];
    if ([d isEqualToString:@"10086"] || [d isEqualToString:@"10085"]) return @"主号";   // 中国移动
    if ([d isEqualToString:@"10010"] || [d isEqualToString:@"10016"]) return @"副号";   // 中国联通
    if ([d isEqualToString:@"10000"]) return @"副号";                                    // 中国电信
    return nil;
}

/// 给 UUID 定标签。addr 是本通对方号码（用于客服号校准）。
static NSString *CACSimLabelForUUID(NSString *uuid, NSString *addr) {
    if (![uuid isKindOfClass:[NSString class]] || !uuid.length) return nil;
    NSMutableDictionary *m = CACSimMapLoad();
    NSString *known = m[uuid];
    // 客服号校准优先级最高：即使之前学错了也纠正过来
    NSString *carrier = CACSimCarrierOfNumber(addr);
    if (carrier) {
        if (![known isEqualToString:carrier]) {
            m[uuid] = carrier;
            CACSimMapSave();
            RLog(@"[sim] 客服号校准 %@ -> %@ (%@)", uuid, carrier, addr);
        }
        return carrier;
    }
    if ([known isKindOfClass:[NSString class]] && known.length) return known;
    // 学习顺序：已有「主号」就标「副号」，否则标「主号」
    NSString *label = [m.allValues containsObject:@"主号"] ? @"副号" : @"主号";
    m[uuid] = label;
    CACSimMapSave();
    RLog(@"[sim] 学习 %@ -> %@", uuid, label);
    return label;
}

/// 微信/第三方通话标签（无系统卡 UUID）
static NSString *CACSimLabelForProvider(NSString *provider) {
    if (![provider isKindOfClass:[NSString class]]) return nil;
    // ★ v0.9.297：微信 provider 不止 com.tencent.xin 一种写法（真机见过
    //   com.tencent.xinWeChat）。以前 containsString:@"wechat" 区分大小写，
    //   WeChat 这种写法判不出来 → 微信录音卡段被写成「电话」。
    if (CACRNProviderIsWX(provider)) return @"微信音频";
    return nil;
}

static NSDictionary *CACLookupCallRecord(NSDate *when) {
    if (![[NSFileManager defaultManager] fileExistsAtPath:kCallHistoryDB]) {
        RLog(@"[fix] 通话记录库不可读（锁屏数据保护）：%@", kCallHistoryDB);
        return nil;
    }

    // ★ v0.9.293：加查 ZLOCALPARTICIPANTUUID（BLOB → hex 字符串），用于主副号判定。
    // ★ v0.9.297：加查 ZSERVICE_PROVIDER —— 微信通话只能靠它认出来
    //   （文件名里的卡段已经被写错的那些历史文件也要靠它纠正）。
    const char *sql = "SELECT ZADDRESS, ZORIGINATED, ZNAME, "
                      "HEX(ZLOCALPARTICIPANTUUID), ZSERVICE_PROVIDER FROM ZCALLRECORD "
                      "WHERE ABS(ZDATE - ?1) < 90 AND ZADDRESS IS NOT NULL AND ZADDRESS <> '' "
                      "ORDER BY ABS(ZDATE - ?1) ASC LIMIT 1;";
    const char *sqlLegacy = "SELECT ZADDRESS, ZORIGINATED, ZNAME, "
                            "HEX(ZLOCALPARTICIPANTUUID), '' FROM ZCALLRECORD "
                            "WHERE ABS(ZDATE - ?1) < 90 AND ZADDRESS IS NOT NULL AND ZADDRESS <> '' "
                            "ORDER BY ABS(ZDATE - ?1) ASC LIMIT 1;";
    double t = [when timeIntervalSinceReferenceDate];

    // callhistoryd 正在写 WAL 时会短暂 SQLITE_BUSY，重试几次（总共约 600ms）
    for (int attempt = 0; attempt < 4; attempt++) {
        sqlite3 *db = NULL;
        if (sqlite3_open_v2(kCallHistoryDB.fileSystemRepresentation, &db, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) {
            RLog(@"[fix] 打开通话记录库失败 rc=%d attempt=%d", db ? sqlite3_errcode(db) : -1, attempt);
            if (db) sqlite3_close(db);
            usleep(150000);
            continue;
        }
        sqlite3_busy_timeout(db, 500);

        NSDictionary *out = nil;
        sqlite3_stmt *st = NULL;
        int rc = sqlite3_prepare_v2(db, sql, -1, &st, NULL);
        if (rc != SQLITE_OK) {
            // 老库没有 ZSERVICE_PROVIDER 列：退回基础查询，补名不能因此整体失效
            sqlite3_finalize(st);
            st = NULL;
            rc = sqlite3_prepare_v2(db, sqlLegacy, -1, &st, NULL);
        }
        if (rc == SQLITE_OK) {
            sqlite3_bind_double(st, 1, t);
            if (sqlite3_step(st) == SQLITE_ROW) {
                const unsigned char *addr = sqlite3_column_text(st, 0);
                const unsigned char *name = sqlite3_column_text(st, 2);
                int originated = sqlite3_column_int(st, 1);
                NSString *a = addr ? [NSString stringWithUTF8String:(const char *)addr] : @"";
                NSString *n = name ? [NSString stringWithUTF8String:(const char *)name] : @"";
                const unsigned char *lu = sqlite3_column_text(st, 3);
                NSString *lphex = lu ? [NSString stringWithUTF8String:(const char *)lu] : @"";
                const unsigned char *pvv = sqlite3_column_text(st, 4);
                NSString *pv = pvv ? [NSString stringWithUTF8String:(const char *)pvv] : @"";
                // 数据库里存的 UUID 是去横线的 32 位大写 hex（如 99EEA51E7FF4486390D0694CEE18CF1B），
                // 转成标准格式以便和探针看到的值一致（仅用于日志/映射键，映射键本身保持一致即可）。
                out = @{ @"address": a ?: @"",
                         @"name": n ?: @"",
                         @"direction": originated ? @"呼出" : @"呼入",
                         @"uuid": lphex ?: @"",
                         @"provider": pv ?: @"" };
            }
            sqlite3_finalize(st);
        } else {
            RLog(@"[fix] prepare 失败 rc=%d msg=%s", rc, sqlite3_errmsg(db));
        }
        sqlite3_close(db);
        if (out) return out;
        usleep(150000);
    }
    return nil;
}

/// ★ v0.9.296：微信通话没有号码，但 CallHistory 里微信 VoIP 的 ZADDRESS 通常是
///   业务 ID（含字母，如 zhaojuan772886768）。按时间窗捞一条含字母的地址当微信号，
///   只用于文件名里的「电话」段，失败不影响录音。纯数字的一律不用（那是真实号码）。
static NSString *CACLookupWXHandle(NSDate *when) {
    if (![[NSFileManager defaultManager] fileExistsAtPath:kCallHistoryDB]) return nil;
    const char *sql = "SELECT ZADDRESS FROM ZCALLRECORD "
                      "WHERE ABS(ZDATE - ?1) < 60 AND ZADDRESS IS NOT NULL "
                      "AND ZADDRESS GLOB '*[A-Za-z]*' "
                      "ORDER BY ABS(ZDATE - ?1) ASC LIMIT 1;";
    double t = [when timeIntervalSinceReferenceDate];
    sqlite3 *db = NULL;
    if (sqlite3_open_v2(kCallHistoryDB.fileSystemRepresentation, &db, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) {
        if (db) sqlite3_close(db);
        return nil;
    }
    sqlite3_busy_timeout(db, 300);
    NSString *out = nil;
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(db, sql, -1, &st, NULL) == SQLITE_OK) {
        sqlite3_bind_double(st, 1, t);
        if (sqlite3_step(st) == SQLITE_ROW) {
            const unsigned char *a = sqlite3_column_text(st, 0);
            if (a) out = [NSString stringWithUTF8String:(const char *)a];
        }
        sqlite3_finalize(st);
    }
    sqlite3_close(db);
    return out.length ? out : nil;
}

/// ★ v0.9.297：读 daemon 自己镜像的微信状态（Library/CallAssist/wxstate.plist），
///   取这通微信通话抓到的昵称。落盘那一刻昵称经常还没抓到（微信进程刚起），
///   改名时能补回来 —— 微信录音的「联系人」段就靠它。
static NSString *CACWXMirrorNameNear(NSTimeInterval when) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:
                       @"/var/mobile/Library/CallAssist/wxstate.plist"];
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    NSString *nm = d[@"name"];
    if (![nm isKindOfClass:[NSString class]] || !nm.length || nm.length > 40) return nil;
    if (CACRNIsGenericWXName(nm)) return nil;
    double ts = [d[@"ts"] doubleValue];
    if (when > 0 && ts > 0 && fabs(ts - when) > 300.0) return nil;
    return nm;
}

#pragma mark - 通讯录导出（号码 → 名字）

// 为什么由 daemon 导出而不是各进程自己查 CNContactStore：
//   · 电话 App / InCallService / SpringBoard / 设置 App 是四个不同进程，
//     通讯录授权（TCC）按 App 分别授予，InCallService 里通常拿不到；
//   · 号码格式经常不一致（通讯录存 +86 138…，来电是 138…）。
// root 直接读库生成一张表，谁要名字查表即可，不依赖 TCC。
static NSString *const kAddressBookDB  = @"/var/mobile/Library/AddressBook/AddressBook.sqlitedb";
static NSString *const kContactsMapOut = @"/var/jb/usr/share/callassist/contacts.plist";

static time_t gABMTime = 0;

/// 只留数字，并去掉 0086 / 86 国际前缀（总长超过 11 位时才去）
static NSString *CACDigitsOnly(NSString *raw) {
    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) return @"";
    NSMutableString *d = [NSMutableString stringWithCapacity:raw.length];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar c = [raw characterAtIndex:i];
        if (c >= '0' && c <= '9') [d appendFormat:@"%C", c];
        else if (c >= 0xFF10 && c <= 0xFF19) [d appendFormat:@"%C", (unichar)(c - 0xFF10 + '0')];
    }
    NSString *s = d;
    if (s.length > 11 && [s hasPrefix:@"0086"])    s = [s substringFromIndex:4];
    else if (s.length > 11 && [s hasPrefix:@"86"]) s = [s substringFromIndex:2];
    return s;
}

/// 姓名拼接：中文按「姓+名」，西文按「名 姓」
static NSString *CACJoinName(NSString *first, NSString *last) {
    NSString *f = [first stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    NSString *l = [last  stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (!f.length) return l;
    if (!l.length) return f;

    BOOL cjk = NO;
    for (NSUInteger i = 0; i < f.length && !cjk; i++) {
        unichar c = [f characterAtIndex:i];
        if (c >= 0x3400 && c <= 0x9FFF) cjk = YES;
    }
    for (NSUInteger i = 0; i < l.length && !cjk; i++) {
        unichar c = [l characterAtIndex:i];
        if (c >= 0x3400 && c <= 0x9FFF) cjk = YES;
    }
    return cjk ? [NSString stringWithFormat:@"%@%@", l, f] : [NSString stringWithFormat:@"%@ %@", f, l];
}

/// 直接从 AddressBook.sqlitedb 建表。锁屏时库受数据保护读不到，静默返回。
static void CACExportContacts(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm isReadableFileAtPath:kAddressBookDB]) return;

    sqlite3 *db = NULL;
    if (sqlite3_open_v2(kAddressBookDB.fileSystemRepresentation, &db,
                        SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) {
        RLog(@"[contacts] 打开通讯录库失败");
        if (db) sqlite3_close(db);
        return;
    }
    sqlite3_busy_timeout(db, 800);

    // 老系统 / 部分版本没有 Nickname 列，先带它试，失败再退回基础列
    const char *sqls[] = {
        "SELECT p.Nickname, p.First, p.Last, p.Organization, mv.value, p.Note "
        "FROM ABPerson p JOIN ABMultiValue mv ON mv.record_id = p.ROWID "
        "WHERE mv.property = 3 AND mv.value IS NOT NULL AND mv.value <> '';",
        "SELECT '', p.First, p.Last, p.Organization, mv.value, p.Note "
        "FROM ABPerson p JOIN ABMultiValue mv ON mv.record_id = p.ROWID "
        "WHERE mv.property = 3 AND mv.value IS NOT NULL AND mv.value <> '';",
    };

    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (int k = 0; k < 2 && map.count == 0; k++) {
        sqlite3_stmt *st = NULL;
        if (sqlite3_prepare_v2(db, sqls[k], -1, &st, NULL) != SQLITE_OK) {
            RLog(@"[contacts] prepare#%d 失败 msg=%s", k, sqlite3_errmsg(db));
            continue;
        }
        while (sqlite3_step(st) == SQLITE_ROW) {
            const unsigned char *c0 = sqlite3_column_text(st, 0);
            const unsigned char *c1 = sqlite3_column_text(st, 1);
            const unsigned char *c2 = sqlite3_column_text(st, 2);
            const unsigned char *c3 = sqlite3_column_text(st, 3);
            const unsigned char *c4 = sqlite3_column_text(st, 4);
            const unsigned char *c5 = sqlite3_column_text(st, 5);

            NSString *nick  = c0 ? [NSString stringWithUTF8String:(const char *)c0] : @"";
            NSString *first = c1 ? [NSString stringWithUTF8String:(const char *)c1] : @"";
            NSString *last  = c2 ? [NSString stringWithUTF8String:(const char *)c2] : @"";
            NSString *org   = c3 ? [NSString stringWithUTF8String:(const char *)c3] : @"";
            NSString *num   = c4 ? [NSString stringWithUTF8String:(const char *)c4] : @"";
            NSString *note  = c5 ? [NSString stringWithUTF8String:(const char *)c5] : @"";

            // 优先昵称（微信备注这类多半落在 Nickname / Organization），
            // 其次姓名，最后组织名 —— 与系统来电显示的习惯一致。
            NSString *name = [nick stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            // ★ v0.9.207：昵称为空时用「备注」（微信备注 / 用户自起别名多写在这），
            //   太长的备注（整段文字）不像人名，跳过。
            NSString *n2 = [note stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (!name.length && n2.length > 0 && n2.length <= 24 &&
                [n2 rangeOfString:@"\n"].location == NSNotFound) name = n2;
            if (!name.length) name = CACJoinName(first, last);
            if (!name.length) name = [org stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (!name.length) continue;

            NSString *norm = CACDigitsOnly(num);
            if (norm.length < 3) continue;

            if (!map[norm]) map[norm] = name;
            // 后 8 位也建索引：区号 / +86 差异都能命中
            if (norm.length > 8) {
                NSString *tail = [norm substringFromIndex:norm.length - 8];
                if (!map[tail]) map[tail] = name;
            }
        }
        sqlite3_finalize(st);
    }
    sqlite3_close(db);

    if (map.count == 0) {
        RLog(@"[contacts] 导出为空（库受保护或没有号码）");
        return;
    }
    if ([map writeToFile:kContactsMapOut atomically:YES]) {
        chmod(kContactsMapOut.fileSystemRepresentation, 0644);
        RLog(@"[contacts] 已导出 %lu 个号码键 -> %@", (unsigned long)map.count, kContactsMapOut);
    } else {
        RLog(@"[contacts] 写 %@ 失败", kContactsMapOut);
    }
}

/// 库文件变了才重导（60 秒一问，stat 一次，几乎零开销）
static void CACPumpContactsIfNeeded(void) {
    struct stat st;
    if (stat(kAddressBookDB.fileSystemRepresentation, &st) != 0) return;
    if (st.st_mtime == gABMTime &&
        [[NSFileManager defaultManager] fileExistsAtPath:kContactsMapOut]) return;
    gABMTime = st.st_mtime;
    CACExportContacts();
}

static NSString *CACSafeTitle(NSString *s) {
    NSString *t = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length > 40) t = [t substringToIndex:40];
    return [[t componentsSeparatedByCharactersInSet:
             [NSCharacterSet characterSetWithCharactersInString:@"/\\:?%*|\"<>"]]
            componentsJoinedByString:@"_"];
}

#pragma mark - 补名（通话记录库按时间反查）

// ── 待补名队列 ────────────────────────────────────────────────
// 挂断瞬间设备多半处于锁屏，通话记录库受数据保护读不到；也可能 callhistoryd
// 还没把这条写进库。两种都不是「没有记录」，稍后重试即可，不能就地放弃。
static NSMutableArray<NSDictionary *> *gPendingNames = nil;

enum {
    CACRenameBad      = 0,   // 文件名解析不出来，别等了
    CACRenameWaitDB   = 1,   // 库暂时不可读（锁屏），等解锁
    CACRenameDone     = 2,   // 已处理完（改名成功 / 本来就对 / 目标已存在）
    CACRenameNoRecord = 3,   // 库可读但暂时没有对应记录（可能还没落库）
};

static void CACPendingAdd(NSString *path) {
    if (!path.length) return;
    if (!gPendingNames) gPendingNames = [NSMutableArray array];
    if (gPendingNames.count >= 50) return;   // 安全阀，别无限堆积
    for (NSDictionary *it in gPendingNames)
        if ([it[@"path"] isEqualToString:path]) return;
    [gPendingNames addObject:@{ @"path": path,
                               @"first": @([[NSDate date] timeIntervalSince1970]) }];
    RLog(@"[fix] 待补名入队 %@（队列 %lu 项）", [path lastPathComponent],
         (unsigned long)gPendingNames.count);
}

/// 把「3 段 / 旧格式」的文件名补成 4 段【卡】-【方向】-【联系人】-【电话】_时间戳。
/// 幂等，可反复调用：已经是 4 段的直接返回 Done。
static int CACRenameOneAtPath(NSString *path) {
    NSString *n = [path lastPathComponent];
    if (!n.length) return CACRenameBad;
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) return CACRenameDone;

    NSString *base = [n stringByDeletingPathExtension];
    NSDictionary *p = CACRNParse(base);

    NSString *stamp = p[@"stamp"];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyyMMdd-HHmmss";
    NSDate *when = stamp.length ? [df dateFromString:stamp] : nil;
    if (!when) return CACRenameBad;

    NSString *card    = p[@"card"] ?: @"电话";
    NSString *dir     = p[@"dir"] ?: @"";
    NSString *contact = p[@"contact"] ?: @"";
    NSString *phone   = p[@"phone"] ?: @"";
    BOOL contactUnknown = (!contact.length || [contact isEqualToString:@"未知号码"] ||
                           [contact isEqualToString:@"未知"]);
    // ★ v0.9.298：联系人段退化成号码（落盘那一刻还没拿到号码 → safePhone=未知号码），
    //   这种文件虽然是 4 段也不能「收工」，得回通讯录补名字。
    BOOL contactIsPhone = CACRNLooksLikePhone(contact);

    // 已是 4 段且名字有效 → 收工；但「电话」「微信音频」开头的还要查一次库：
    // 历史微信录音被写成「电话-…」的，只有靠库里的 provider 才能纠回来。
    if ([p[@"isFull"] boolValue] && !contactUnknown && !contactIsPhone &&
        ![card isEqualToString:@"电话"] && ![card isEqualToString:@"微信音频"]) return CACRenameDone;

    if (!CACDBReadable() && contactUnknown) return CACRenameWaitDB;   // 锁屏：等解锁

    NSDictionary *rec = CACLookupCallRecord(when);
    NSString *addr = rec[@"address"];
    if (![addr isKindOfClass:[NSString class]]) addr = @"";
    NSString *nm = rec[@"name"];
    if (![nm isKindOfClass:[NSString class]]) nm = @"";

    // ★ v0.9.297：微信有三个来源可以认出来 —— 文件名卡段、库里的 provider、
    //   地址里带字母的业务 ID（如 zhaojuan772886768）。以前只看文件名，
    //   于是「电话-…」开头的微信录音永远改不回「微信音频」。
    BOOL addrHasLetters = NO;
    for (NSUInteger i = 0; i < addr.length; i++) {
        unichar c = [addr characterAtIndex:i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) { addrHasLetters = YES; break; }
    }
    BOOL isWXFile = [card isEqualToString:@"微信音频"] || CACRNProviderIsWX(rec[@"provider"]) ||
                    (addrHasLetters && phone.length && [phone isEqualToString:addr]);

    if (isWXFile) {
        card = @"微信音频";
        if (rec[@"direction"]) dir = CACRNDirection(rec[@"direction"]);
        // 联系人：文件名里的昵称优先（落盘时写的就是微信昵称）；
        // 泛称/占位名依次退到库里的 ZNAME、镜像里抓到的昵称。
        NSString *nick = contact;
        if (CACRNIsGenericWXName(nick)) {
            if (nm.length && !CACRNIsGenericWXName(nm)) {
                nick = nm;
            } else {
                NSDateFormatter *wdf = [[NSDateFormatter alloc] init];
                wdf.dateFormat = @"yyyyMMdd-HHmmss";
                NSDate *wd = [wdf dateFromString:stamp];
                NSString *mn = wd ? CACWXMirrorNameNear([wd timeIntervalSince1970]) : nil;
                if (mn.length) nick = mn;
            }
        }
        // 「电话」段其实是名字（纯中文）时挪到联系人段，电话段重新取微信号
        if (CACRNIsGenericWXName(nick) && CACRNLooksLikeName(phone)) {
            nick = phone;
            phone = @"";
        }
        // 还是拿不到真名：保持原样，别把「微信联系人」换成更差的占位
        if (CACRNIsGenericWXName(nick)) nick = contact.length ? contact : @"微信通话";
        contact = nick;
        // 电话段：微信号（带字母的业务 ID）优先；否则保留原值；再不行写「微信」
        if (addr.length && addrHasLetters) phone = addr;
        else if (!phone.length || CACRNIsGenericWXName(phone)) {
            NSString *h = CACLookupWXHandle(when);
            if (h.length) phone = h;
            else if (!phone.length || [phone isEqualToString:@"未知号码"]) phone = @"微信";
        }
    } else if (rec) {
        // ★ v0.9.297：第三个字段必须是「联系人」—— 通讯录里有名字写名字，
        //   不在通讯录就写号码（用户规则），不再直接信库里的 ZNAME。
        NSString *cn = addr.length ? CACContactNameForNumber(addr) : nil;
        if (cn.length) contact = cn;
        else if (addr.length) contact = addr;
        if (addr.length) phone = addr;
        card = CACSimLabelForUUID(rec[@"uuid"], addr) ?: card;
        dir  = CACRNDirection(rec[@"direction"]);
    } else if (contactUnknown) {
        // 库暂时没有这条（可能还没落库）：先把名字统一成 4 段，下次启动
        // 「未知号码」还会再查一次，落库后自动补上。
        RLog(@"[fix] %@ 时间=%@ 库中没有对应记录，先统一成 4 段", n, stamp);
        if (![p[@"isFull"] boolValue]) {
            contact = @"未知号码";
        } else {
            return CACRenameNoRecord;                      // 已是 4 段，等库补名
        }
    }

    // ★ v0.9.298：最后一道兜底 —— 不管走的是哪条分支，只要联系人段还是纯号码，
    //   就按它自己去通讯录查一次；查不到保持号码（用户规则：没有才显示号码）。
    if (!isWXFile && CACRNLooksLikePhone(contact)) {
        NSString *cn2 = CACRNContactNameForNumber(contact);
        if (cn2.length) contact = cn2;
    }

    NSString *newBase = CACRNBaseNameFull(card, dir, contact, phone, when);
    NSString *dst = [[path stringByDeletingLastPathComponent]
                     stringByAppendingPathComponent:[newBase stringByAppendingPathExtension:@"m4a"]];
    if ([dst isEqualToString:path]) return CACRenameDone;
    if ([[NSFileManager defaultManager] fileExistsAtPath:dst]) return CACRenameDone;
    if ([[NSFileManager defaultManager] moveItemAtPath:path toPath:dst error:NULL]) {
        RLog(@"[fix] %@ -> %@", n, [dst lastPathComponent]);
        // 改名成功通知 UI 重扫，否则列表里还挂着旧名字
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)kNotifyDone, NULL, NULL, true);
        return CACRenameDone;
    }
    return CACRenameNoRecord;   // 改名失败（权限/占用），下一轮再试
}

/// 把所有历史录音统一成 4 段命名。已经是 4 段的不动，天然幂等。
static void CACFixLegacyNames(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = @[ kRecordDir, @"/var/mobile/Library/CallAssist/Recordings" ];

    int fixed = 0, scanned = 0, old = 0, miss = 0, wait = 0;
    for (NSString *dir in dirs) {
        NSArray *names = [fm contentsOfDirectoryAtPath:dir error:NULL];
        RLog(@"[fix] 扫描 %@ 共 %lu 个", dir, (unsigned long)names.count);
        for (NSString *n in names) {
            scanned++;
            if (![[n pathExtension].lowercaseString isEqualToString:@"m4a"]) continue;
            NSString *full = [dir stringByAppendingPathComponent:n];

            NSDictionary *p = CACRNParse([n stringByDeletingPathExtension]);
            BOOL unknownName = [p[@"contact"] isEqualToString:@"未知号码"] ||
                               [p[@"contact"] isEqualToString:@"未知"] ||
                               ![p[@"contact"] length];
            NSString *cd = p[@"card"];
            BOOL recheck = [cd isEqualToString:@"电话"] || [cd isEqualToString:@"微信音频"];
            // ★ v0.9.299：联系人段是纯号码也要重查 —— 落盘那一刻拿不到号码时
            //   contact 会被写成「未知号码」，补名后变成号码；这种 4 段文件
            //   以前在这里就被当成「已完整」跳过，永远补不上通讯录姓名。
            BOOL nameIsPhone = CACRNLooksLikePhone(p[@"contact"]);
            if ([p[@"isFull"] boolValue] && !unknownName && !recheck && !nameIsPhone) continue;
            old++;

            int r = CACRenameOneAtPath(full);
            if (r == CACRenameDone && ![fm fileExistsAtPath:full]) fixed++;
            else if (r == CACRenameWaitDB) { wait++; CACPendingAdd(full); }
            else if (r != CACRenameDone) miss++;
        }
    }
    RLog(@"[fix] 完成 scanned=%d old=%d fixed=%d miss=%d wait=%d",
         scanned, old, fixed, miss, wait);
}

/// ★ v0.9.296：录音目录里不允许留 .caf。
/// 正常收尾会混音成 .m4a 并删掉 spk/mic 临时 CAF；但混音失败、进程被杀、旧版本
/// 异常退出都会留下 .caf，用户在 Filza 里就会看到「不是 m4a」的文件。
/// 策略（只碰 5 分钟前的文件，肯定不在录制中）：
///   · 同 base 的 m4a 已存在 → 直接删 caf；
///   · 否则尝试把 caf 混音成 m4a，成功删 caf；
///   · 混音也失败 → 仍然删掉（这种 caf 是废数据，留着只会在目录里碍眼）。
static void CACPurgeOrphanCAF(void) {
    if (gActive) return;                       // 正在录音，别动
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = @[ kRecordDir, @"/var/mobile/Library/CallAssist/Recordings" ];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];

    int handled = 0;
    for (NSString *dir in dirs) {
        NSArray *names = [fm contentsOfDirectoryAtPath:dir error:NULL];
        if (!names.count) continue;

        NSMutableDictionary<NSString *, NSMutableDictionary *> *groups = [NSMutableDictionary dictionary];
        for (NSString *n in names) {
            if (![[n pathExtension].lowercaseString isEqualToString:@"caf"]) continue;
            NSString *full = [dir stringByAppendingPathComponent:n];
            NSDictionary *attr = [fm attributesOfItemAtPath:full error:NULL];
            if (!attr) continue;
            if (now - [attr[NSFileModificationDate] timeIntervalSince1970] < 300) continue;

            NSString *stem = [n stringByDeletingPathExtension];     // X.spk / X.mic / X
            NSString *base = stem;
            NSString *role = @"caf";
            if ([stem hasSuffix:@".spk"])      { base = [stem substringToIndex:stem.length - 4]; role = @"spk"; }
            else if ([stem hasSuffix:@".mic"]) { base = [stem substringToIndex:stem.length - 4]; role = @"mic"; }

            NSMutableDictionary *g = groups[base];
            if (!g) { g = [NSMutableDictionary dictionary]; groups[base] = g; }
            g[role] = full;
        }

        for (NSString *base in groups) {
            NSDictionary *g = groups[base];
            NSString *m4a = [dir stringByAppendingPathComponent:[base stringByAppendingPathExtension:@"m4a"]];
            BOOL haveM4A = [fm fileExistsAtPath:m4a];
            if (haveM4A) {
                NSDictionary *a = [fm attributesOfItemAtPath:m4a error:NULL];
                if ([a[NSFileSize] unsignedLongLongValue] < 1024) {
                    [fm removeItemAtPath:m4a error:NULL];          // 空壳 m4a 一并清掉
                    haveM4A = NO;
                }
            }
            if (!haveM4A) {
                NSString *spk = g[@"spk"] ?: g[@"caf"];
                NSString *mic = g[@"mic"];
                if (spk || mic) {
                    haveM4A = CACMixToM4A(spk, mic, m4a, 0);
                    if (haveM4A) {
                        [fm setAttributes:@{NSFileOwnerAccountName: @"mobile",
                                            NSFileGroupOwnerAccountName: @"mobile"}
                               ofItemAtPath:m4a error:NULL];
                        CACRenameOneAtPath(m4a);      // 转出来的 m4a 也统一成 4 段名
                    }
                }
            }
            for (NSString *k in g) [fm removeItemAtPath:g[k] error:NULL];
            RLog(@"[caf] 清理 %@（转成 m4a=%d）", base, (int)haveM4A);
            if (++handled >= 4) return;              // 单次最多 4 组，别把启动拖住
        }
    }
}

/// 定时重试队列：解锁 / callhistoryd 落库之后自动把名字补上。
static void CACPumpPending(void) {
    if (!gPendingNames.count) return;
    NSMutableArray *keep = [NSMutableArray array];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    for (NSDictionary *it in gPendingNames) {
        NSString *p = it[@"path"];
        NSTimeInterval age = now - [it[@"first"] doubleValue];
        int r = CACRenameOneAtPath(p);
        if (r == CACRenameDone || r == CACRenameBad) continue;
        // 库不可读只可能是锁屏数据保护：**一直等**，用户一解锁就补上。
        // 队列有上限，不会无限堆积。
        if (r == CACRenameNoRecord && age > 300) {
            RLog(@"[fix] 放弃补名（库中无记录）%@", [p lastPathComponent]);
            continue;
        }
        [keep addObject:it];
    }
    if (keep.count != gPendingNames.count)
        RLog(@"[fix] 队列 %lu -> %lu", (unsigned long)gPendingNames.count, (unsigned long)keep.count);
    [gPendingNames setArray:keep];
}

static void CACDiscardPreroll(void);
static void CACStopRecording(void);

static void CACStartRecording(NSDictionary *info, BOOL preroll) {
    if (!CACMasterEnabled()) {
        RLog(@"[sess] 总开关已关闭，拒绝启动录音（preroll=%d）", (int)preroll);
        return;
    }
    if (gActive) {
        double age = (gStartAt > 0) ? ([[NSDate date] timeIntervalSince1970] - gStartAt) : 0;
        // ★ v0.9.216：以前这里无条件 return。但「未接来电」客户端根本不会发 stop，
        //   会话就一直挂着 → 之后每一通电话都被这条 return 静默吃掉，完全不录。
        //   现在超过 90s 还没接通的旧会话直接丢弃，本次照常开新会话。
        if (!gConnected && age > 90) {
            RLog(@"[sess] 旧会话已挂起 %.0fs（始终未接通），强制丢弃后重开", age);
            CACDiscardPreroll();
        } else {
            RLog(@"[sess] 已在录音，忽略 start（age=%.0fs connected=%d）", age, (int)gConnected);
            return;
        }
    }

    [[NSFileManager defaultManager] createDirectoryAtPath:kRecordDir
                              withIntermediateDirectories:YES attributes:nil error:NULL];

    gPhone = [info[@"phone"] description] ?: @"";
    gUUID = [info[@"uuid"] description];
    if (![gPhone isKindOfClass:[NSString class]]) gPhone = @"";
    if (![gUUID isKindOfClass:[NSString class]] || gUUID.length == 0) gUUID = [[NSUUID UUID] UUIDString];

    NSString *safePhone = [[gPhone componentsSeparatedByCharactersInSet:
        [[NSCharacterSet characterSetWithCharactersInString:@"0123456789+"] invertedSet]]
        componentsJoinedByString:@""];
    if (safePhone.length == 0) safePhone = @"未知号码";

    // 文件名：`呼出-杨磊_20261121-223454` / `呼入-10010_…` / `呼出-未知号码_…`
    NSString *dir = [info[@"direction"] description];
    if (![dir isKindOfClass:[NSString class]]) dir = @"";
    NSString *cname = [info[@"name"] description];
    if (![cname isKindOfClass:[NSString class]]) cname = @"";
    cname = [cname stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (cname.length > 40) cname = [cname substringToIndex:40];

    // ★ v0.9.260：微信通话（provider=com.tencent.xin）不走系统通话记录库，
    //   查一遍纯属白等 —— 接通瞬间每一毫秒都要省，直接跳过。
    NSString *provider = [info[@"provider"] description];
    if (![provider isKindOfClass:[NSString class]]) provider = @"";
    // ★ v0.9.297：微信 provider 不止一种写法；方向里带「微信」的也一定是微信通话
    BOOL isWXCall = CACRNProviderIsWX(provider) || [dir containsString:@"微信"];

    // 指令端在电话 App 进程里经常拿不到 TUCallCenter.currentCall（真机实测 phone 恒空），
    // 这里用通话记录库按时间兜底（ZDATE 与接通时刻通常只差 1s）。
    // ★ v0.9.293：电话通话总是查一次库（除兜底字段外还要 ZLOCALPARTICIPANTUUID 判主副号）；
    //   微信通话不走系统库，跳过。
    NSDictionary *startRec = nil;
    if (!isWXCall) {
        startRec = CACLookupCallRecord([NSDate date]);
        if (startRec) {
            if (safePhone.length == 0 && [startRec[@"address"] length]) safePhone = startRec[@"address"];
            if (dir.length == 0 && [startRec[@"direction"] length]) dir = startRec[@"direction"];
            if (cname.length == 0 && [startRec[@"name"] length]) cname = startRec[@"name"];
            RLog(@"[sess] 通话记录兜底 addr=%@ dir=%@ name=%@ uuid=%@",
                 startRec[@"address"], startRec[@"direction"], startRec[@"name"], startRec[@"uuid"]);
        }
    }
    if (safePhone.length == 0) safePhone = @"未知号码";

    // ★ v0.9.206：通讯录优先 —— 有名字就**只写名字**（「呼出-杨磊」），
    //   不在通讯录才写号码（「呼出-10086」）。用户明确要求不要再拼号码。
    if (!cname.length && safePhone.length) {
        NSString *n = CACContactNameForNumber(safePhone);
        if (n.length) {
            cname = n;
            RLog(@"[sess] 通讯录命中 %@ -> %@", safePhone, n);
        }
    }
    // ★ v0.9.296：新命名规则【卡】-【方向】-【联系人】-【电话】_时间戳
    NSString *card = nil;
    if (isWXCall) card = CACSimLabelForProvider(provider);
    if (!card.length) card = CACSimLabelForUUID(startRec[@"uuid"], startRec[@"address"] ?: safePhone);
    if (!card.length) card = isWXCall ? @"微信音频" : @"电话";

    // 联系人 = 通讯录名字（微信通话=微信昵称）；没有名字就用号码
    NSString *contact = cname.length ? cname : safePhone;
    if (isWXCall && CACRNIsGenericWXName(contact)) {
        // 微信刚起进程时拿到的常是「微信联系人」这类泛称，退回镜像里的昵称
        NSString *mn = CACWXMirrorNameNear([[NSDate date] timeIntervalSince1970]);
        if (mn.length) contact = mn;
    }
    if (!contact.length) contact = isWXCall ? @"微信通话" : @"未知号码";

    // 电话 = 真实号码；微信通话没有号码，优先写微信号（CallHistory 的业务 ID），
    // 拿不到就写「微信」。★ 不能拿 safePhone 当电话 —— 微信时它等于昵称。
    NSString *tel = safePhone;
    if (isWXCall) {
        NSString *wxh = CACLookupWXHandle([NSDate date]);
        tel = wxh.length ? wxh : @"微信";
    }

    NSString *baseName = CACRNBaseNameFull(card, dir, contact, tel, [NSDate date]);
    gBasePath = [kRecordDir stringByAppendingPathComponent:baseName];
    RLog(@"[sess] 命名 card=%@ dir=%@ contact=%@ tel=%@ -> %@",
         card, dir, contact, tel, baseName);

    RLog(@"[sess] start phone=%@ uuid=%@ base=%@", gPhone, gUUID, [gBasePath lastPathComponent]);

    CACEnsureAudioSession();

    // 对端（系统输出）：立体声
    gSpk = [[CACChannelRecorder alloc] initWithChannels:2 tapPID:kATPIOspeaker
                                                   path:[gBasePath stringByAppendingPathExtension:@"spk.caf"]
                                                    tag:@"spk"];
    // 自己（麦克风）：单声道
    gMic = [[CACChannelRecorder alloc] initWithChannels:1 tapPID:kATPIOMic
                                                   path:[gBasePath stringByAppendingPathExtension:@"mic.caf"]
                                                    tag:@"mic"];

    if (!gSpk && !gMic) { RLog(@"[sess] 两路都建不起来，放弃"); return; }

    BOOL a = gSpk ? [gSpk start] : NO;
    BOOL b = gMic ? [gMic start] : NO;
    RLog(@"[sess] started spk=%d mic=%d", (int)a, (int)b);
    if (!a && !b) { RLog(@"[sess] 两路都启动失败"); return; }

    gActive = YES;
    gPreroll = preroll;
    gConnected = !preroll;          // prepare 阶段：队列在跑，但 UI 仍显示「未录音」
    gMarkSpk = -1; gMarkMic = -1;
    gConnectAt = 0;
    gStartAt = [[NSDate date] timeIntervalSince1970];
    CACWriteState();
    [info writeToFile:@"/var/mobile/Library/CallAssist/rec_last_start.plist" atomically:YES];
}

/// ★ v0.9.215：来电接听时，preroll 阶段（响铃中）建的 AudioQueue 会被系统在
///   接听那一刻静默丢弃 —— `AudioQueueStart` 仍然返回 0，但 IOProc 永远不被调用，
///   整通录音 stop 时 spk=0 mic=0，最终产出一条几百字节的无声 m4a。
///   （呼出没问题：队列是在接通之后才建的。）
///   所以接通时若发现一帧都没有，就把两路队列拆掉重建 —— 此时音频链路已经
///   切到通话态，重建就能正常出数据。代价只是丢掉接听前那点时间，本来也不需要。
static void CACRebuildRecorders(void) {
    NSString *spkPath = [gBasePath stringByAppendingPathExtension:@"spk.caf"];
    NSString *micPath = [gBasePath stringByAppendingPathExtension:@"mic.caf"];
    [gSpk stop]; [gMic stop];
    [gSpk dispose]; [gMic dispose];
    gSpk = nil; gMic = nil;

    CACEnsureAudioSession();

    gSpk = [[CACChannelRecorder alloc] initWithChannels:2 tapPID:kATPIOspeaker path:spkPath tag:@"spk"];
    gMic = [[CACChannelRecorder alloc] initWithChannels:1 tapPID:kATPIOMic     path:micPath tag:@"mic"];
    BOOL a = gSpk ? [gSpk start] : NO;
    BOOL b = gMic ? [gMic start] : NO;
    RLog(@"[mark] 重建队列 spk=%d mic=%d", (int)a, (int)b);
}

/// 重建后 0.8s 复查：还是 0 帧就再建一次（最多两次），避免接听瞬间链路没就绪。
static int gRebuildRetry = 0;
static void CACRecheckAfterRebuild(void) {
    if (!gActive || !gConnected) return;
    long long sb = gSpk ? [gSpk bytes] : 0;
    long long mb = gMic ? [gMic bytes] : 0;
    RLog(@"[mark] 重建后复查 spk=%lld mic=%lld retry=%d", sb, mb, gRebuildRetry);
    if (sb > 0 || mb > 0) return;
    if (gRebuildRetry >= 2) { RLog(@"[mark] 连续重建仍无数据，放弃"); return; }
    gRebuildRetry++;
    CACRebuildRecorders();
    [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:NO block:^(NSTimer *t) {
        @autoreleasepool { CACRecheckAfterRebuild(); }
    }];
}

/// 接通瞬间打标记：记下两路「已经录了多少帧」，收尾时从这点开始写。
static void CACMarkConnected(void) {
    if (!gActive) { RLog(@"[mark] 未在准备，忽略"); return; }
    if (gConnected) return;
    long long sBytes = gSpk ? [gSpk bytes] : 0;
    long long mBytes = gMic ? [gMic bytes] : 0;

    if (sBytes == 0 && mBytes == 0) {
        // 来电接听：preroll 队列已被系统丢掉，必须重建，否则整通录音是空的
        RLog(@"[mark] 预录 0 帧（来电接听常见），接听瞬间重建队列");
        gRebuildRetry = 0;
        CACRebuildRecorders();
        gMarkSpk = -1; gMarkMic = -1;      // 重建后从第一帧开始，无需裁剪
        [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:NO block:^(NSTimer *t) {
            @autoreleasepool { CACRecheckAfterRebuild(); }
        }];
    } else {
        gMarkSpk = sBytes / 8;             // 2ch * float32
        gMarkMic = mBytes / 4;             // 1ch * float32
    }
    gConnected = YES;
    gPreroll = NO;
    gConnectAt = [[NSDate date] timeIntervalSince1970];
    RLog(@"[mark] 接通 spkFrame=%lld micFrame=%lld", gMarkSpk, gMarkMic);
    CACWriteState();
}

/// 未接通就挂断（对方没接 / 自己取消）：不产出空录音
static void CACDiscardPreroll(void) {
    NSString *spkPath = [gBasePath stringByAppendingPathExtension:@"spk.caf"];
    NSString *micPath = [gBasePath stringByAppendingPathExtension:@"mic.caf"];
    [gSpk stop]; [gMic stop];
    [NSThread sleepForTimeInterval:0.1];
    [gSpk dispose]; [gMic dispose];
    gSpk = nil; gMic = nil;
    [[NSFileManager defaultManager] removeItemAtPath:spkPath error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:micPath error:NULL];
    gActive = NO; gPreroll = NO; gConnected = NO;
    gMarkSpk = -1; gMarkMic = -1; gConnectAt = 0; gStartAt = 0;
    RLog(@"[sess] 未接通，丢弃预录");
    CACWriteState();
}

static void CACStopRecording(void) {
    if (!gActive) { RLog(@"[sess] 未在录音，忽略 stop"); return; }
    if (!gConnected) { CACDiscardPreroll(); return; }

    RLog(@"[sess] stop bytes spk=%lld mic=%lld",
         gSpk ? [gSpk bytes] : 0, gMic ? [gMic bytes] : 0);

    [gSpk stop]; [gMic stop];
    // 让回调把剩余 buffer 排空
    [NSThread sleepForTimeInterval:0.35];

    NSString *spkPath = [gBasePath stringByAppendingPathExtension:@"spk.caf"];
    NSString *micPath = [gBasePath stringByAppendingPathExtension:@"mic.caf"];
    NSString *outPath = [gBasePath stringByAppendingPathExtension:@"m4a"];

    // ★ v0.9.215：不能只看文件大小 —— 一帧都没录到的 CAF 光文件头就有 4KB，
    //   以前会被误判成「有数据」，于是产出一条 557 字节的无声 m4a 混进列表。
    //   这里改用队列实际写入的采样字节数。
    long long sBytes = gSpk ? [gSpk bytes] : 0;
    long long mBytes = gMic ? [gMic bytes] : 0;
    BOOL haveSpk = sBytes > 0;
    BOOL haveMic = mBytes > 0;

    [gSpk dispose]; [gMic dispose];
    gSpk = nil; gMic = nil;
    gActive = NO;

    // ★ v0.9.209：两路都是空的（没有真实通话 / 音频队列没跑起来）时，
    //   不要生成一个几十字节的空 m4a 混进录音列表，直接清掉临时文件。
    if (!haveSpk && !haveMic) {
        [[NSFileManager defaultManager] removeItemAtPath:spkPath error:NULL];
        [[NSFileManager defaultManager] removeItemAtPath:micPath error:NULL];
        [[NSFileManager defaultManager] removeItemAtPath:outPath error:NULL];
        gPreroll = NO; gConnected = NO; gMarkSpk = -1; gMarkMic = -1; gConnectAt = 0; gStartAt = 0;
        RLog(@"[sess] 两路都是空音频，丢弃不落盘");
        CACWriteState();
        return;
    }

    long long skip = (gMarkSpk > 0) ? gMarkSpk : 0;
    RLog(@"[sess] 裁剪接通前 %lld 帧（%.2fs）", skip, (double)skip / kSampleRate);
    BOOL ok = CACMixToM4A(haveSpk ? spkPath : nil, haveMic ? micPath : nil, outPath, skip);
    if (ok) {
        [[NSFileManager defaultManager] removeItemAtPath:spkPath error:NULL];
        [[NSFileManager defaultManager] removeItemAtPath:micPath error:NULL];
        NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:outPath error:NULL];
        // 录音目录归属 mobile，设置面板/电话进程才读得到
        [[NSFileManager defaultManager] setAttributes:@{NSFileOwnerAccountName: @"mobile",
                                                        NSFileGroupOwnerAccountName: @"mobile"}
                                         ofItemAtPath:outPath error:NULL];
        RLog(@"[sess] 完成 %@ size=%llu", [outPath lastPathComponent],
             [attr[NSFileSize] unsignedLongLongValue]);

        // 开始录音时若库读不到（锁屏数据保护 / callhistoryd 忙），这里再补一次；
        // 还是失败就入队，等解锁 / 落库后由定时器补（不能就地放弃）。
        if ([[outPath lastPathComponent] rangeOfString:@"未知号码"].location != NSNotFound) {
            CACFixLegacyNames();
            if ([[NSFileManager defaultManager] fileExistsAtPath:outPath]) {
                CACPendingAdd(outPath);
                CACPumpPending();
            }
        }
    } else {
        // ★ v0.9.296：混音失败时以前会把 spk.caf / mic.caf 留在目录里 —— 用户在
        //   Filza 就能看到「不是 m4a」的文件。这里退一步：用有数据的那一路单独转
        //   m4a；还是不行就把 caf 也删掉（这种 caf 本来就没有可用音频）。
        RLog(@"[sess] 双路混音失败，尝试单路转 m4a");
        BOOL ok2 = CACMixToM4A(haveSpk ? spkPath : nil, haveMic ? micPath : nil, outPath, skip);
        [[NSFileManager defaultManager] removeItemAtPath:spkPath error:NULL];
        [[NSFileManager defaultManager] removeItemAtPath:micPath error:NULL];
        if (ok2) {
            [[NSFileManager defaultManager] setAttributes:@{NSFileOwnerAccountName: @"mobile",
                                                            NSFileGroupOwnerAccountName: @"mobile"}
                                             ofItemAtPath:outPath error:NULL];
            RLog(@"[sess] 单路转 m4a 成功 %@", [outPath lastPathComponent]);
        } else {
            [[NSFileManager defaultManager] removeItemAtPath:outPath error:NULL];
            RLog(@"[sess] 单路也不行，删掉临时 CAF（目录只保留 m4a）");
        }
    }

    gPreroll = NO; gConnected = NO; gMarkSpk = -1; gMarkMic = -1; gConnectAt = 0; gStartAt = 0;
    CACWriteState();

    // 通知 UI 刷新
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kNotifyDone, NULL, NULL, true);
}

#pragma mark - 看门狗（防「未接来电把会话挂死」）

/// ★ v0.9.216：客户端只在 gRecording 时发 stop，所以**未接来电**（响铃后对方挂断 /
///   自己拒接）从来不发 stop —— 会话就一直停在「已准备、未接通」。
///   以前这种残留会让下一通电话被 `已在录音，忽略 start` 静默吃掉，表现为
///   「突然什么都不录了」。这里每 3 秒巡一次：响铃超过 90 秒仍没接通，
///   就当作废弃会话清掉（本来也没有任何有效音频）。
static void CACWatchdog(void) {
    if (!gActive || gConnected) return;
    if (gStartAt <= 0) return;
    double age = [[NSDate date] timeIntervalSince1970] - gStartAt;
    if (age < 90) return;
    RLog(@"[watch] 会话挂起 %.0fs 仍未接通，自动丢弃", age);
    CACDiscardPreroll();
}

#pragma mark - 文件操作（删除）

/// 把录音移进同目录的 .Trash（误删可捞）；跨目录 / 移动失败就真删。
static void CACTrashFile(NSString *path) {
    if (![path isKindOfClass:[NSString class]] || !path.length) return;

    // 只允许动录音目录里的文件，避免这个通道被拿去做任意删除
    BOOL inside = [path hasPrefix:kRecordDir] ||
                  [path hasPrefix:@"/var/mobile/Library/CallAssist/Recordings"];
    if (!inside) { RLog(@"[file] 拒绝越界路径 %@", path); return; }

    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:path]) {
        RLog(@"[file] 已不存在 %@", [path lastPathComponent]);
        return;
    }

    NSString *trash = [[path stringByDeletingLastPathComponent]
                       stringByAppendingPathComponent:@".Trash"];
    [fm createDirectoryAtPath:trash withIntermediateDirectories:YES attributes:nil error:NULL];
    chown(trash.fileSystemRepresentation, 501, 501);   // 让 mobile 也能往里挪

    NSString *dst = [trash stringByAppendingPathComponent:[path lastPathComponent]];
    [fm removeItemAtPath:dst error:NULL];

    NSError *err = nil;
    if ([fm moveItemAtPath:path toPath:dst error:&err]) {
        RLog(@"[file] 删除(移到 .Trash) %@", [path lastPathComponent]);
        return;
    }
    RLog(@"[file] 移动失败 %@ err=%@，改为直接删除",
         [path lastPathComponent], err.localizedDescription);
    if ([fm removeItemAtPath:path error:&err])
        RLog(@"[file] 已直接删除 %@", [path lastPathComponent]);
    else
        RLog(@"[file] 彻底删不掉 %@ err=%@", [path lastPathComponent], err.localizedDescription);
}

/// UI 进程（电话 / 设置）都在沙盒里：共享目录写不了，写偏好又会被系统重定向到自己的
/// 容器。所以指令落在 **App 自己的 tmp** 里，daemon 凭
/// `com.apple.private.security.storage.AppDataContainers` 权限进容器把它捞出来。
/// ★ v0.9.207：指令改成**队列**。
///   以前每条删除都往同一个 cac_filecmd.plist 里写，writeToFile:atomically 是覆盖，
///   全选 10 条最后只活下来最后一条 —— 这就是「全选删不掉」的真因。
///   现在每条写一个独立文件到 `<tmp>/cac_filecmd.d/<时间戳>-<pid>-<序号>.plist`，
///   daemon 每次把队列里的全部消费掉。旧单文件路径仍然兼容。
static NSArray<NSString *> *CACFindFileCmds(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray<NSString *> *out = [NSMutableArray array];

    NSMutableArray<NSString *> *roots = [NSMutableArray array];
    [roots addObject:@"/private/var/tmp"];   // 设置 App 的 NSTemporaryDirectory 落在这
    NSArray<NSString *> *apps =
        [fm contentsOfDirectoryAtPath:@"/var/mobile/Containers/Data/Application" error:NULL] ?: @[];
    for (NSString *a in apps)
        [roots addObject:[NSString stringWithFormat:
                          @"/var/mobile/Containers/Data/Application/%@/tmp", a]];

    for (NSString *r in roots) {
        NSString *dir = [r stringByAppendingPathComponent:@"cac_filecmd.d"];
        NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:dir error:NULL];
        for (NSString *f in files) {
            if ([[f pathExtension].lowercaseString isEqualToString:@"plist"])
                [out addObject:[dir stringByAppendingPathComponent:f]];
        }
        NSString *single = [r stringByAppendingPathComponent:@"cac_filecmd.plist"];
        if ([fm fileExistsAtPath:single]) [out addObject:single];
    }
    [out sortUsingSelector:@selector(compare:)];
    return out;
}

/// 把队列里的指令全部执行掉；没有就什么都不做。
static void CACPumpFileCmd(void) {
    NSArray<NSString *> *cmds = CACFindFileCmds();
    if (cmds.count == 0) return;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSUInteger handled = 0;
    for (NSString *f in cmds) {
        @autoreleasepool {
            NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:f];
            [[NSFileManager defaultManager] removeItemAtPath:f error:NULL];   // 消费掉，防重复
            if (![info isKindOfClass:[NSDictionary class]]) continue;

            NSString *action = info[@"action"];
            NSString *path   = info[@"path"];
            RLog(@"[file] 收到指令(%lu/%lu) action=%@ path=%@",
                 (unsigned long)(handled + 1), (unsigned long)cmds.count, action, path);

            // 陈旧指令丢弃（daemon 重启 / 手机卡顿后，很早写下的删除不该突然生效）
            id tsObj = info[@"ts"];
            if ([tsObj respondsToSelector:@selector(doubleValue)]) {
                double age = [[NSDate date] timeIntervalSince1970] - [tsObj doubleValue];
                if (age > 300.0) { RLog(@"[file] 丢弃陈旧指令 age=%.0fs", age); continue; }
            }
            if (![action isKindOfClass:[NSString class]] || !action.length) continue;
            if ([action isEqualToString:@"delete"]) { CACTrashFile(path); handled++; }
        }
    }
    (void)fm;
    RLog(@"[file] 本轮处理 %lu 条", (unsigned long)handled);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kNotifyDone, NULL, NULL, true);
}

static void CACFileCmdCallback(CFNotificationCenterRef center, void *observer, CFStringRef name,
                               const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{ CACPumpFileCmd(); });
}

#pragma mark - 微信通话状态桥（微信沙盒 → SpringBoard）

static NSString *const kNotifyWXState   = @"com.dev.callassiststatusbar.wxstate";
static NSString *const kNotifyWXReady   = @"com.dev.callassiststatusbar.wxstate.ready";
static NSString *const kWXStateMirror   = @"/var/mobile/Library/CallAssist/wxstate.plist";

/// 微信只能写自己容器的 tmp，这里按 mtime 找最新的那份。
static NSString *CACFindWXStateFile(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *base = @"/var/mobile/Containers/Data/Application";
    NSArray *dirs = [fm contentsOfDirectoryAtPath:base error:NULL];
    NSString *best = nil;
    NSTimeInterval bestT = 0;
    for (NSString *d in dirs) {
        NSString *p = [[base stringByAppendingPathComponent:d]
                       stringByAppendingPathComponent:@"tmp/cac-wxstate.plist"];
        NSDictionary *attr = [fm attributesOfItemAtPath:p error:NULL];
        if (!attr) continue;
        NSTimeInterval t = [attr[NSFileModificationDate] timeIntervalSince1970];
        if (t > bestT) { bestT = t; best = p; }
    }
    return best;
}

static NSString      *gWXStateFile = nil;
static NSTimeInterval  gWXStateMtime = 0;

/// 把最新的微信状态镜像到 Library/CallAssist 并叫醒 SpringBoard。
/// ★ 除了 Darwin 通知，主循环还会每秒 stat 一次（容器路径缓存后只有 1 次 stat）——
///   锁屏来电是「一次性机会」，通知丢了就等于整个功能失效，不能只靠通知。
static void CACPumpWXState(void) {
    @try {
        NSFileManager *fm = [NSFileManager defaultManager];
        if (!gWXStateFile || ![fm fileExistsAtPath:gWXStateFile])
            gWXStateFile = CACFindWXStateFile();
        if (!gWXStateFile) return;

        NSDictionary *attr = [fm attributesOfItemAtPath:gWXStateFile error:NULL];
        if (!attr) { gWXStateFile = nil; return; }
        NSTimeInterval m = [attr[NSFileModificationDate] timeIntervalSince1970];
        if (m <= gWXStateMtime + 0.01) return;
        gWXStateMtime = m;

        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:gWXStateFile];
        if (![d isKindOfClass:[NSDictionary class]]) return;
        if (![d writeToFile:kWXStateMirror atomically:YES]) {
            RLog(@"[wxstate] 镜像写入失败 %@", kWXStateMirror);
            return;
        }
        chmod(kWXStateMirror.fileSystemRepresentation, 0644);
        chown(kWXStateMirror.fileSystemRepresentation, 501, 501);
        RLog(@"[wxstate] 镜像 phase=%@ name=%@ kind=%@ incoming=%@",
             d[@"phase"], d[@"name"], d[@"kind"], d[@"incoming"]);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)kNotifyWXReady,
                                             NULL, NULL, true);
    } @catch (NSException *e) {
        RLog(@"[wxstate] 异常 %@", e.reason ?: @"?");
    }
}

static void CACWXStateBridgeCallback(CFNotificationCenterRef center, void *observer,
                                     CFStringRef name, const void *object,
                                     CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{ CACPumpWXState(); });
}

#pragma mark - 震动兜底（v0.9.258）

/// SpringBoard 进程里 AudioServices 的震动通道在真机上实测不生效
/// （videoring.log 明明打了「震动第 2/3 次」，用户完全没有感觉）。
/// 这里用 root 守护进程再震一份：SpringBoard 把开关写进 plist + 发通知，
/// 守护进程 1s 轮询兜底；超过 120s 的残留标记自动失效，不会一直震。
static NSTimer *gBuzzTimer = nil;

static void CACBuzzTick(void) {
    AudioServicesPlayAlertSound(kSystemSoundID_Vibrate);
    AudioServicesPlaySystemSound(1521);
}

static void CACSetBuzz(BOOL on) {
    if (on) {
        if (gBuzzTimer) return;
        CACBuzzTick();
        gBuzzTimer = [NSTimer scheduledTimerWithTimeInterval:1.6 repeats:YES block:^(NSTimer *t) {
            (void)t;
            CACBuzzTick();
        }];
        RLog(@"[buzz] 开始持续震动（daemon）");
    } else {
        if (!gBuzzTimer) return;
        [gBuzzTimer invalidate];
        gBuzzTimer = nil;
        RLog(@"[buzz] 停止震动（daemon）");
    }
}

static void CACPumpVibrate(void) {
    static BOOL last = NO;
    static BOOL inited = NO;
    NSString *p = @"/var/mobile/Library/Preferences/com.dev.callassiststatusbar.vibrate.plist";
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:p];
    BOOL on = [d[@"on"] boolValue];
    double ts = [d[@"ts"] doubleValue];
    if (on && ts > 0 && ([[NSDate date] timeIntervalSince1970] - ts) > 120) on = NO;
    if (inited && on == last) return;
    inited = YES;
    last = on;
    CACSetBuzz(on);
}

static void CACVibrateCallback(CFNotificationCenterRef center, void *observer,
                               CFStringRef name, const void *object,
                               CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{ CACPumpVibrate(); });
}

#pragma mark - 指令监听

static void CACNotifyCallback(CFNotificationCenterRef center, void *observer, CFStringRef name,
                              const void *object, CFDictionaryRef userInfo) {
    NSString *n = (__bridge NSString *)name;
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:kCmdFile] ?: @{};
    RLog(@"[cmd] 收到 %@ payload=%@", n, info);

    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *act = [info[@"action"] isKindOfClass:[NSString class]] ? info[@"action"] : nil;
        if (!act.length) {
            if ([n isEqualToString:kNotifyStart] || [n hasSuffix:@".start"]) act = @"start";
            else if ([n isEqualToString:kNotifyStop] || [n hasSuffix:@".stop"]) act = @"stop";
        }
        if ([act isEqualToString:@"prepare"]) {
            CACStartRecording(info, YES);
        } else if ([act isEqualToString:@"mark"]) {
            if (!gActive) CACStartRecording(info, NO);
            CACMarkConnected();
        } else if ([act isEqualToString:@"start"]) {
            if (!gActive) CACStartRecording(info, NO);
            CACMarkConnected();
        } else if ([act isEqualToString:@"stop"]) {
            CACStopRecording();
        } else if ([act isEqualToString:@"wxrecord"]) {
            // ★ v0.9.251：微信去电补记录（stop 收尾之后才发来，互不干扰）
            CACInsertWXCallRecord(info);
        }
    });
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc > 1 && strcmp(argv[1], "--fixnames") == 0) {
            CACFixLegacyNames();
            return 0;
        }
        RLog(@"=== CACRecDaemon 启动 pid=%d uid=%d ===", getpid(), getuid());
        // 诊断：能不能进别的 App 容器（决定指令通道怎么走）
        {
            NSError *e = nil;
            NSArray *a = [[NSFileManager defaultManager]
                          contentsOfDirectoryAtPath:@"/var/mobile/Containers/Data/Application" error:&e];
            RLog(@"[file] 容器可读 count=%lu err=%@", (unsigned long)a.count,
                 e.localizedDescription ?: @"无");
        }
        [[NSFileManager defaultManager] createDirectoryAtPath:kRecordDir
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
        CACWriteState();
        // ★ v0.9.298：通讯录表必须在补名之前导出 —— 以前 CACFixLegacyNames()
        //   先跑，此时 contacts.plist 还没生成（安装时还会被删掉重建），
        //   于是所有「按号码查姓名」都失败，4 段文件名永远停在号码上。
        CACPumpContactsIfNeeded();
        CACFixLegacyNames();
        // ★ v0.9.296：遗留 caf 的混音可能要几秒，放后台，别拖慢 daemon 起录
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
            @autoreleasepool { CACPurgeOrphanCAF(); }
        });
        // ★ v0.9.206：导出通讯录「号码 → 名字」表（root 读库，绕开各进程的 TCC 差异）
        //   v0.9.298：已提前到 CACFixLegacyNames() 之前，这里保留一次（幂等）。
        CACPumpContactsIfNeeded();

        // 补名重试：锁屏时通话记录库受数据保护读不到，解锁后自动把
        // 「未知号码_…」改成真实号码，用户不必去点任何东西。
        [NSTimer scheduledTimerWithTimeInterval:3.0 repeats:YES block:^(NSTimer *t) {
            @autoreleasepool { CACPumpPending(); CACPumpFileCmd(); CACWatchdog(); }
        }];
        // 微信来电状态：1s 一次，启动时也立刻查一次（respring 后补状态）
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
            @autoreleasepool { CACPumpWXState(); CACPumpVibrate(); }
        }];
        CACPumpWXState();
        CACPumpVibrate();
        // 通讯录改动后最迟 60 秒生效（stat 一次 mtime，几乎零开销）
        [NSTimer scheduledTimerWithTimeInterval:60.0 repeats:YES block:^(NSTimer *t) {
            @autoreleasepool {
                CACPumpContactsIfNeeded();
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
                    @autoreleasepool { CACPurgeOrphanCAF(); }
                });
            }
        }];

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL, CACNotifyCallback,
                                        (__bridge CFStringRef)kNotifyStart, NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL, CACNotifyCallback,
                                        (__bridge CFStringRef)kNotifyStop, NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL, CACFileCmdCallback,
                                        (__bridge CFStringRef)kNotifyFileCmd, NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL, CACWXStateBridgeCallback,
                                        (__bridge CFStringRef)kNotifyWXState, NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL, CACVibrateCallback,
                                        CFSTR("com.dev.callassiststatusbar.vibrate"), NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        CACPumpFileCmd();   // 启动时先清一次待办

        // 兜底：进程刚起时若已有 start 指令（错过通知），补执行一次
        NSDictionary *pending = [NSDictionary dictionaryWithContentsOfFile:kCmdFile];
        if ([pending[@"action"] isEqualToString:@"start"]) {
            RLog(@"[cmd] 启动时发现待执行 start");
            CACStartRecording(pending, NO);
            CACMarkConnected();
        }

        RLog(@"[boot] 进入 runloop，等待指令");
        CFRunLoopRun();
    }
    return 0;
}
