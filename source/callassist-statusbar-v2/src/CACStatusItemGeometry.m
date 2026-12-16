//
//  CACStatusItemGeometry.m
//  CallAssistStatusBar
//

#import "CACStatusItemGeometry.h"
#import "CACPrefs.h"

#import <UIKit/UIKit.h>
#import <math.h>

#pragma mark - 诊断日志

/// 与其它模块同一条时间轴（`[ftime]` / `[weather]` / `[sspd]` 之外再加 `[geom]`）。
/// 只在 SpringBoard 里写得进去（App 沙箱没有 /var/mobile 的写权限），
/// 写失败一律吞掉 —— 诊断代码绝不能影响宿主。
static void CACGeomLog(NSString *fmt, ...) {
    @try {
        va_list ap; va_start(ap, fmt);
        NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);
        NSString *line = [NSString stringWithFormat:@"%@ [geom] %@\n", [NSDate date], msg];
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

#pragma mark - 偏好缓存

static NSHashTable *gTouched;          // 被我们挂过 transform 的视图（弱引用，防复用池泄漏）
static NSTimeInterval gLoadedAt = 0;

static BOOL      gLocOn, gLiveOn;
static CGFloat   gLocDX, gLocDY;
static CGFloat   gLiveDX, gLiveDY, gLiveScale;

/// 1 秒节流重读。
///
/// 为什么不每次直接读 CFPreferences：状态栏一次遍历会走几十个视图，
/// 每个都查一次跨进程偏好表纯属浪费；而「改设置 → 生效」多等 1 秒毫无体感。
static void CACGeomLoadIfNeeded(void) {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - gLoadedAt < 1.0) return;
    gLoadedAt = now;

    @try {
        gLocDX = [CACPrefs floatForKey:@"locationOffsetX" def:0];
        gLocDY = [CACPrefs floatForKey:@"locationOffsetY" def:0];
        if (gLocDX < -200) gLocDX = -200;
        if (gLocDX >  200) gLocDX =  200;
        if (gLocDY <  -60) gLocDY =  -60;
        if (gLocDY >   60) gLocDY =   60;
        gLocOn = (fabs(gLocDX) > 0.01 || fabs(gLocDY) > 0.01);

        gLiveDX    = [CACPrefs floatForKey:@"liveActivityOffsetX" def:0];
        gLiveDY    = [CACPrefs floatForKey:@"liveActivityOffsetY" def:0];
        gLiveScale = [CACPrefs floatForKey:@"liveActivityScale"   def:1.0];
        if (gLiveDX < -200) gLiveDX = -200;
        if (gLiveDX >  200) gLiveDX =  200;
        if (gLiveDY <  -60) gLiveDY =  -60;
        if (gLiveDY >   60) gLiveDY =   60;
        if (gLiveScale < 0.3) gLiveScale = 0.3;      // 再小就成像素点了
        if (gLiveScale > 3.0) gLiveScale = 3.0;      // 再大必压住隔壁图标
        gLiveOn = (fabs(gLiveDX) > 0.01 || fabs(gLiveDY) > 0.01 ||
                   fabs(gLiveScale - 1.0) > 0.001);
    } @catch (NSException *e) {}
}

BOOL CACStatusItemGeometryActive(void) {
    CACGeomLoadIfNeeded();
    return (gLocOn || gLiveOn);
}

#pragma mark - 应用

void CACApplyStatusItemGeometry(UIView *view) {
    if (!view) return;

    CACGeomLoadIfNeeded();

    // ★ 默认（偏移全 0）直接返回：这一步之后要 KVC + 小写化 + 字符串匹配，
    //   而宿主视图树有 145 个视图、每秒遍历一次 —— 没开功能时一次都不该做。
    if (!gLocOn && !gLiveOn) return;

    NSString *ident = nil;
    @try { ident = [view valueForKey:@"identifier"]; } @catch (NSException *e) {}
    if (![ident isKindOfClass:[NSString class]] || ident.length == 0) {
        ident = NSStringFromClass([view class]);
    }
    if (![ident isKindOfClass:[NSString class]] || ident.length == 0) return;

    NSString *hay = [ident lowercaseString];

    // 传感器点也带 "activity"（sensorActivityIndicator），必须排除，
    // 否则用户调「实时活动」的缩放会把那个小绿点一起缩放。
    BOOL isSensor = [hay containsString:@"sensor"];

    // ★ 必须限定在「状态栏里的视图」。
    //   真机 dump（iOS 16.3.1）里，宿主视图树是整个屏幕 —— 里面有
    //   `FCUIActivityListView`（锁屏的实时活动列表）、`CCUISensorAttributionCompactControl`
    //   这类名字里同样带 "activity" 的视图。只按 contains 匹配的话，
    //   用户一调缩放，锁屏的活动列表也会被一起缩放，直接毁界面。
    BOOL sbView = [hay containsString:@"statusbar"] || [hay hasPrefix:@"_uistatusbar"];
    BOOL isLoc  = !isSensor && [hay containsString:@"location"] && sbView;
    BOOL isLive = !isSensor &&
                  ((sbView && [hay containsString:@"activity"]) ||
                   [hay isEqualToString:@"backgroundactivity"] ||
                   [hay isEqualToString:@"liveactivity"]);

    // 诊断：第一次见到某个「命中规则」的 identifier 时记一行。
    //   这是回答「调了偏移没反应」最直接的一条证据：
    //   有这行 = 找到了目标视图（那问题在数值/方向）；一行都没有 = 名字对不上。
    if (isLoc || isLive) {
        static NSMutableSet *logged;
        if (!logged) logged = [NSMutableSet set];
        if (![logged containsObject:ident]) {
            [logged addObject:ident];
            NSString *cls = NSStringFromClass([view class]) ?: @"?";
            CACGeomLog(@"命中 %@ id=%@ class=%@ bounds=%.0fx%.0f",
                       isLoc ? @"定位" : @"活动", ident, cls,
                       view.bounds.size.width, view.bounds.size.height);
        }
    }

    CGFloat dx = 0, dy = 0, s = 1.0;
    if (isLoc && gLocOn) {
        dx = gLocDX; dy = gLocDY;
    } else if (isLive && gLiveOn) {
        dx = gLiveDX; dy = gLiveDY; s = gLiveScale;
    }

    BOOL need = (fabs(dx) > 0.01 || fabs(dy) > 0.01 || fabs(s - 1.0) > 0.001);

    if (!gTouched) gTouched = [NSHashTable weakObjectsHashTable];

    if (need) {
        // 顺序：先缩放、后平移（T * S）。
        // 平移量用屏幕坐标（不乘缩放），这样「上下位置填 4」就是「往下 4pt」，
        // 不会因为缩放到 2 倍变成实际移动 8pt。
        CGAffineTransform t = CGAffineTransformConcat(CGAffineTransformMakeTranslation(dx, dy),
                                                      CGAffineTransformMakeScale(s, s));
        if (!CGAffineTransformEqualToTransform(view.transform, t)) {
            view.transform = t;
        }
        [gTouched addObject:view];
    } else if ([gTouched containsObject:view]) {
        // 只还原**我们改过**的视图。系统自己设过 transform 的视图不碰。
        view.transform = CGAffineTransformIdentity;
        [gTouched removeObject:view];
    }
}

#pragma mark - 诊断

NSString *CACStatusItemGeometryDiag(void) {
    @try {
        return [NSString stringWithFormat:@"mode=tree loc=%.1f/%.1f live=%.1f/%.1f x%.2f",
                gLocDX, gLocDY, gLiveDX, gLiveDY, gLiveScale];
    } @catch (NSException *e) {
        return @"?";
    }
}
