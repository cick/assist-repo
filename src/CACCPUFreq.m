//
//  CACCPUFreq.m
//  CallAssistStatusBar
//
//  v0.9.322：把「快捷时间胶囊」CPU 行的固定最大频率改成按占用率估算的实时值。
//  详见 CACCPUFreq.h 的背景说明。
//

#import "CACCPUFreq.h"
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <math.h>

/// 原包 sampleCPUText 的原始实现
static IMP gOrigSampleCPUText = NULL;
static BOOL gCPUFreqInstalled = NO;

/// 把 "3240MHz/66.7%" 里的 3240 换成按占用率估算的当前频率。
/// 原包首轮采样没有前值会返回 "3240MHz/--%%"，此时保持原样（没有占用率可依据）。
static NSString *CACCustomSampleCPUText(id self, SEL _cmd) {
    NSString *raw = gOrigSampleCPUText
        ? ((NSString *(*)(id, SEL))gOrigSampleCPUText)(self, _cmd)
        : nil;

    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) return raw;

    NSRange mhzRange = [raw rangeOfString:@"MHz"];
    if (mhzRange.location == NSNotFound || mhzRange.location == 0) return raw;

    NSString *head = [raw substringToIndex:mhzRange.location];
    int maxMHz = head.intValue;
    if (maxMHz <= 0) return raw;

    NSRange slashRange = [raw rangeOfString:@"/"];
    if (slashRange.location == NSNotFound) return raw;

    // tail 形如 "66.7%" 或 "--%"
    NSString *tail = [raw substringFromIndex:slashRange.location + 1];
    if (tail.length == 0 || [tail hasPrefix:@"-"]) return raw;

    double pct = tail.doubleValue;
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;

    // 空闲约 20% 最大频率（本机约 648MHz），满载 100%（3240MHz）。
    // iOS 不会真把大核降到 0，给个下限更像真实调频。
    double ratio = 0.20 + 0.80 * (pct / 100.0);
    int est = (int)lround((double)maxMHz * ratio);

    // 量化到 60MHz 档位（典型 DVFS 步进），避免数字碎抖
    const int step = 60;
    est = (est / step) * step;

    int floorMHz = (int)lround((double)maxMHz * 0.20);
    if (est < floorMHz) est = floorMHz;
    if (est > maxMHz) est = maxMHz;

    return [NSString stringWithFormat:@"%dMHz/%@", est, tail];
}

static void CACCPUFreqTryInstall(void) {
    if (gCPUFreqInstalled) return;

    Class cls = NSClassFromString(@"DISystemMonitor");
    if (!cls) return;

    SEL sel = NSSelectorFromString(@"sampleCPUText");
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;

    // 纯 runtime 替换 IMP：等价于 hook 单个方法，但不依赖 substrate 头/库，
    // 也不会影响该类其它方法。原包内部都是 objc_msgSend 调用，替换后即生效。
    IMP orig = method_setImplementation(m, (IMP)CACCustomSampleCPUText);
    if (!orig) return;

    gOrigSampleCPUText = orig;
    gCPUFreqInstalled = YES;

    NSString *line = [NSString stringWithFormat:
        @"%d CPU MHz 估算 hook 已安装（DISystemMonitor.sampleCPUText）\n", getpid()];
    NSString *lp = @"/var/mobile/Library/Preferences/cac_cpufreq.log";
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:lp];
    if (fh) {
        [fh seekToEndOfFile];
        [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    } else {
        [line writeToFile:lp atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }
}

/// 轮询等待 DISystemMonitor 出现。DateInfo.dylib 与我们是同一个宿主（SpringBoard），
/// 谁先加载不固定，所以不能只在 %ctor 里试一次。
static void CACCPUFreqRetry(NSInteger attempt) {
    CACCPUFreqTryInstall();
    if (gCPUFreqInstalled || attempt >= 30) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        CACCPUFreqRetry(attempt + 1);
    });
}

void CACCPUFreqInstallWhenReady(void) {
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    if (![bid isEqualToString:@"com.apple.springboard"]) return;

    // 给 DateInfo.dylib 一点加载时间，再开始轮询
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        CACCPUFreqRetry(0);
    });
}
