//
//  CACPrefs.m
//  CallAssistStatusBar v2
//

#import "CACPrefs.h"

static NSString *const kCACDomain = @"com.dev.callassiststatusbar";

/// ★ v0.9.141：镜像偏好文件。
///
/// 真机实锤（iOS 16.3.1 / Dopamine）：MobilePhone 进程里的 CFPreferences
/// 读不到本插件域，`boolForKey:` 永远回退到 def —— 于是设置里所有开关
/// （双卡标签彩色 / 选卡位置 / 优先显示号码 …）改了都"没生效"，
/// 只有总开关靠 notifyd state 那条特殊通道能实时响应。
///
/// 现在设置面板每次写值都会把**整个域**导出一份到这里；本文件由插件读取。
/// 路径选在 /var/jb/usr/share/callassist/ 是经过验证的：同一个目录下的
/// phone.dat（4.48MB）在 MobilePhone 里能被正常读出来（[area] 日志命中）。
static NSString *const kCACMirrorPath = @"/var/jb/usr/share/callassist/prefs.plist";

static NSDictionary *gCACMirror = nil;
static NSTimeInterval gCACMirrorMTime = -1.0;

static NSDictionary *CACMirrorDict(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDictionary *attr = [fm attributesOfItemAtPath:kCACMirrorPath error:NULL];
    NSTimeInterval m = attr ? [attr[NSFileModificationDate] timeIntervalSince1970] : -1.0;
    if (m < 0.0) { gCACMirror = nil; gCACMirrorMTime = -1.0; return nil; }
    if (gCACMirror && m == gCACMirrorMTime) return gCACMirror;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kCACMirrorPath];
    gCACMirror = [d isKindOfClass:[NSDictionary class]] ? d : nil;
    gCACMirrorMTime = m;
    return gCACMirror;
}

@implementation CACPrefs

+ (id)rawValueForKey:(NSString *)key {
    if (![key isKindOfClass:[NSString class]] || key.length == 0) return nil;
    // ① 镜像优先（沙盒里唯一可靠的一条路）
    id mv = CACMirrorDict()[key];
    if (mv != nil) return mv;
    // ② 回落 CFPreferences（SpringBoard 等能读的进程仍走原生链路）
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)kCACDomain);
    return (__bridge_transfer id)v;
}

+ (BOOL)hasKey:(NSString *)key {
    return [self rawValueForKey:key] != nil;
}

+ (BOOL)masterEnabled {
    // 与 Root.plist 的 default=false、以及现有 CACController/CACTimeHook 的 def:NO 完全对齐：
    // 设置页显示「关闭」时，所有模块一律不生效。只有显式打开首页开关才全套启用。
    return [self boolForKey:@"Enabled" def:NO];
}

+ (BOOL)boolForKey:(NSString *)key def:(BOOL)def {
    id v = [self rawValueForKey:key];
    if (v == nil) return def;
    if ([v respondsToSelector:@selector(boolValue)]) return [v boolValue];
    return def;
}

+ (NSInteger)intForKey:(NSString *)key def:(NSInteger)def {
    id v = [self rawValueForKey:key];
    if (v == nil) return def;
    if ([v respondsToSelector:@selector(integerValue)]) return [v integerValue];
    return def;
}

+ (CGFloat)floatForKey:(NSString *)key def:(CGFloat)def {
    id v = [self rawValueForKey:key];
    if (v == nil) return def;
    if ([v respondsToSelector:@selector(doubleValue)]) return (CGFloat)[v doubleValue];
    return def;
}

+ (NSString *)stringForKey:(NSString *)key def:(NSString *)def {
    id v = [self rawValueForKey:key];
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    return def;
}

+ (NSArray *)arrayForKey:(NSString *)key def:(NSArray *)def {
    id v = [self rawValueForKey:key];
    if ([v isKindOfClass:[NSArray class]]) return v;
    return def;
}

+ (UIColor *)colorForKey:(NSString *)key def:(UIColor *)def {
    NSString *s = [self stringForKey:key def:nil];

    if ([s isKindOfClass:[NSString class]]) {
        s = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
        if (s.length == 6 || s.length == 8) {
            unsigned int v = 0;
            if ([[NSScanner scannerWithString:s] scanHexInt:&v]) {
                CGFloat a = 1.0, r, g, b;
                if (s.length == 8) {          // AARRGGBB
                    a = ((v >> 24) & 0xFF) / 255.0;
                    r = ((v >> 16) & 0xFF) / 255.0;
                    g = ((v >>  8) & 0xFF) / 255.0;
                    b = ( v        & 0xFF) / 255.0;
                } else {                       // RRGGBB
                    r = ((v >> 16) & 0xFF) / 255.0;
                    g = ((v >>  8) & 0xFF) / 255.0;
                    b = ( v        & 0xFF) / 255.0;
                }
                return [UIColor colorWithRed:r green:g blue:b alpha:a];
            }
        }
    }
    return def;
}

@end
