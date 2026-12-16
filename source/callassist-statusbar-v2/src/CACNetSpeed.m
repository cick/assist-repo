//
//  CACNetSpeed.m
//  CallAssistStatusBar v2
//

#import "CACNetSpeed.h"
#import <ifaddrs.h>
#import <net/if.h>
#import <net/if_var.h>
#import <net/if_dl.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <string.h>

@implementation CACNetSpeed {
    unsigned long long _lastIn;
    unsigned long long _lastOut;
    NSTimeInterval     _lastTime;
    BOOL               _hasSample;
}

+ (instancetype)shared {
    static CACNetSpeed *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [self new]; });
    return s;
}

// 累加所有物理接口收发字节；只算 en* / pdp_ip*，跳过 lo0 / awdl / utun 等
static BOOL CACollectBytes(unsigned long long *inBytes, unsigned long long *outBytes) {
    struct ifaddrs *head = NULL;
    if (getifaddrs(&head) != 0 || head == NULL) return NO;

    unsigned long long in = 0, out = 0;
    for (struct ifaddrs *p = head; p != NULL; p = p->ifa_next) {
        if (p->ifa_addr == NULL) continue;
        if (p->ifa_addr->sa_family != AF_LINK) continue;
        if (p->ifa_flags & IFF_LOOPBACK) continue;

        const char *name = p->ifa_name;
        if (name == NULL) continue;
        if (strncmp(name, "en", 2) != 0 && strncmp(name, "pdp_ip", 6) != 0) continue;

        struct if_data *d = (struct if_data *)p->ifa_data;
        if (d == NULL) continue;

        in  += (unsigned long long)d->ifi_ibytes;
        out += (unsigned long long)d->ifi_obytes;
    }
    freeifaddrs(head);

    *inBytes = in;
    *outBytes = out;
    return YES;
}

- (void)sample {
    @try {
        unsigned long long in = 0, out = 0;
        if (!CACollectBytes(&in, &out)) return;

        NSTimeInterval now = CACurrentMediaTime();
        if (!_hasSample) {
            _lastIn = in; _lastOut = out; _lastTime = now;
            _hasSample = YES;
            _downBytesPerSec = 0;
            _upBytesPerSec = 0;
            return;
        }

        double dt = now - _lastTime;
        if (dt < 0.2) return;

        double dIn  = (double)(in  - _lastIn);
        double dOut = (double)(out - _lastOut);
        if (dIn  < 0) dIn  = 0;      // 计数器回绕保护
        if (dOut < 0) dOut = 0;

        _downBytesPerSec = dIn  / dt;
        _upBytesPerSec   = dOut / dt;

        _lastIn = in; _lastOut = out; _lastTime = now;
    } @catch (NSException *e) {
        // 采样失败保持上一次的值
    }
}

@end
