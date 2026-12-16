//
//  QKMOverlay.m — 取件快码 Assit / Author: AssitDev
//
//  3.1.1 启动修复（装 3.1.0 后 SpringBoard 一直转菊花的根因）：
//   1) 旧代码在 `_window = w` 之前就 `w.hidden = NO`，这一步会同步发出
//      UIWindowDidBecomeVisibleNotification；Tweak.m 的监听器收到后又调 mount，
//      此时 _window 仍为 nil → 再建窗口 → 再发通知 → 无限递归，SpringBoard 卡死。
//      现在先赋值 _window，再加 _mounting 重入锁，并移除该通知监听。
//   2) constructor 里的同步 I/O 全部挪到延迟 bootstrap。
//   3) 自检从 3 秒降到 10 秒，且只在窗口丢失时重建，不再每轮刷 windowLevel/frame。
//   4) 支持 AFC 可写的 safe.txt 紧急降级，配合启动崩溃看门狗。
//

#import "QKMOverlay.h"
#import "QKMConfig.h"

#pragma mark - 触摸穿透窗口

@interface QKMPassthroughWindow : UIWindow
@end

@implementation QKMPassthroughWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    // 点在空白处：把事件交还给下面的 SpringBoard / App 窗口
    return (hit == self) ? nil : hit;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    // 3.1.1：不再对整屏恒返回 YES。只有落在已挂载子视图（悬浮球 / 面板）上时
    // 才让事件进入本窗口，避免转菊花 / 锁屏期间干扰系统窗口的事件分发。
    for (UIView *v in self.subviews) {
        if (v.hidden || v.alpha <= 0.01) continue;
        if (CGRectContainsPoint(v.frame, point)) return YES;
    }
    return NO;
}

@end

#pragma mark - 前台场景

static UIWindowScene *QKMActiveScene(void) {
    if (@available(iOS 13.0, *)) {
        UIApplication *app = [UIApplication sharedApplication];
        if (!app) return nil;
        UIWindowScene *fallback = nil;
        NSSet *scenes = app.connectedScenes;
        for (UIScene *s in scenes) {
            if (![s isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)s;
            if (!fallback) fallback = ws;
            if (ws.activationState == UISceneActivationStateForegroundActive) return ws;
        }
        return fallback;
    }
    return nil;
}

@implementation QKMOverlay {
    QKMPassthroughWindow *_window;
    NSMutableArray<UIView *> *_attached;
    dispatch_source_t _timer;
    NSUInteger _mountCount;
    BOOL _mounting;
}

+ (instancetype)shared {
    static QKMOverlay *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        _attached = [NSMutableArray array];
    }
    return self;
}

- (UIWindow *)window { return _window; }

- (void)mount {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self mount]; });
        return;
    }
    if (_mounting) return;                 // 重入锁：杜绝通知回调造成的递归
    if ([QKMConfig safeMode]) return;     // 紧急降级标记存在时不挂任何窗口
    _mounting = YES;
    @try {
        UIWindowScene *scene = QKMActiveScene();
        BOOL needNew = (!_window) || (scene && _window.windowScene != scene);
        // 场景在启动期可能反复变化：已有窗口时最多重建 12 次，之后一律复用
        if (_window && _mountCount >= 12) needNew = NO;

        CGRect bounds = scene ? scene.coordinateSpace.bounds : [UIScreen mainScreen].bounds;

        if (needNew) {
            QKMPassthroughWindow *old = _window;
            QKMPassthroughWindow *w;
            if (@available(iOS 13.0, *)) {
                if (scene) w = [[QKMPassthroughWindow alloc] initWithWindowScene:scene];
                else w = [[QKMPassthroughWindow alloc] initWithFrame:bounds];
            } else {
                w = [[QKMPassthroughWindow alloc] initWithFrame:bounds];
            }
            w.frame = bounds;
            // 高于普通 App 窗口即可，不再压在 Alert/锁屏层之上
            w.windowLevel = UIWindowLevelStatusBar + 60.0;
            w.backgroundColor = [UIColor clearColor];
            w.opaque = NO;
            w.userInteractionEnabled = YES;
            w.clipsToBounds = YES;

            // ★ 关键：先让 _window 指向新窗口，再做任何会触发通知/回调的操作
            _window = w;
            _mountCount++;

            for (UIView *v in _attached) {
                if (v.superview == old) [v removeFromSuperview];
                if (!v.superview) [w addSubview:v];
            }
            [old setHidden:YES];
            w.hidden = NO;                // 不 makeKeyAndVisible，避免抢键盘/焦点
            [QKMConfig writeStatus:[NSString stringWithFormat:
                @"悬浮窗口已创建 #%lu · scene=%@ · level=%.0f · 子视图=%lu",
                (unsigned long)_mountCount, scene ? @"有" : @"无", w.windowLevel,
                (unsigned long)_attached.count]];
        } else {
            if (!CGRectEqualToRect(_window.frame, bounds)) _window.frame = bounds;
            if (_window.hidden) _window.hidden = NO;
            for (UIView *v in _attached) {
                if (v.superview != _window) [_window addSubview:v];
            }
        }
    } @catch (NSException *e) {
        [QKMConfig writeStatus:[NSString stringWithFormat:@"★ 悬浮窗口创建异常: %@", e.reason]];
    } @finally {
        _mounting = NO;
    }
}

/// 轻量自检：只有窗口真的丢了才重建，不再每轮无条件 mount。
- (void)refresh {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; });
        return;
    }
    if ([QKMConfig safeMode]) return;
    if (!_window || _window.hidden) [self mount];
}

- (void)startMonitoring {
    if (_timer) return;
    _timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                    dispatch_get_main_queue());
    dispatch_source_set_timer(_timer,
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)),
        10 * NSEC_PER_SEC, 2 * NSEC_PER_SEC);
    __weak QKMOverlay *weakSelf = self;
    dispatch_source_set_event_handler(_timer, ^{ [weakSelf refresh]; });
    dispatch_resume(_timer);
    [QKMConfig writeStatus:@"悬浮窗口自检已启动（每 10 秒，仅在窗口丢失时重建）"];
}

- (void)attachNow:(UIView *)view {
    if (![self->_attached containsObject:view]) [self->_attached addObject:view];
    [self mount];
    if (self->_window && view.superview != self->_window) [self->_window addSubview:view];
}

- (void)attach:(UIView *)view {
    if (!view) return;
    if ([NSThread isMainThread]) [self attachNow:view];
    else dispatch_async(dispatch_get_main_queue(), ^{ [self attachNow:view]; });
}

- (void)detach:(UIView *)view {
    if (!view) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self->_attached removeObjectIdenticalTo:view];
        [view removeFromSuperview];
    });
}

- (void)bringToFront:(UIView *)view {
    if (!view || !_window) return;
    [_window bringSubviewToFront:view];
}

@end
