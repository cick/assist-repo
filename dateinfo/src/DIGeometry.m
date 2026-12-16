//
//  DIGeometry.m
//  屏幕方向 / 坐标系换算
//
//  这四个函数的每个分支都对着 0x7ea0 / 0x80f0 / 0x8120 / 0x82cc 的汇编逐条核过，
//  不是猜的。
//

#import "DIGeometry.h"

NSInteger DIOrientationOfView(UIView *view)
{
    if (!view) {
        return 1;
    }
    UIScreen *screen = view.window.screen ?: [UIScreen mainScreen];
    id<UICoordinateSpace> space = screen.fixedCoordinateSpace;
    if (!space) {
        return 1;
    }
    // 把「本地 (0,0)」和「本地 (100,0)」转到屏幕固定坐标系，
    // 看这条 100pt 的边落在固定坐标系的哪个轴上，就知道界面转了 90° 的哪一边。
    CGPoint p0 = [view convertPoint:CGPointZero toCoordinateSpace:space];
    CGPoint p1 = [view convertPoint:CGPointMake(100.0, 0.0) toCoordinateSpace:space];
    CGFloat dx = p1.x - p0.x;
    CGFloat dy = 0.0 - p0.y;
    if (isinf(dx) || isinf(dy)) {
        return 1;
    }
    if (fabs(dy) <= fabs(dx)) {
        return (dx >= 0.0) ? 1 : 2;
    }
    return (dy < 0.0) ? 3 : 4;
}

CGFloat DIRotationAngleForOrientation(NSInteger orientation)
{
    switch (orientation) {
        case 2: return M_PI;
        case 3: return M_PI_2;
        case 4: return -M_PI_2;
        default: return 0.0;
    }
}

CGRect DIRectFromOrientedToFixed(CGRect r, CGFloat screenW, CGFloat screenH,
                                 NSInteger orientation)
{
    switch (orientation) {
        case 2:   // 倒置：x、y 都翻
            return CGRectMake(screenW - CGRectGetMaxX(r),
                              screenH - CGRectGetMaxY(r),
                              r.size.width, r.size.height);
        case 3:   // 左横屏：宽高互换
            return CGRectMake(screenW - CGRectGetMaxY(r),
                              r.origin.x,
                              r.size.height, r.size.width);
        case 4:   // 右横屏：宽高互换
            return CGRectMake(r.origin.y,
                              screenH - CGRectGetMaxX(r),
                              r.size.height, r.size.width);
        default:
            return r;
    }
}

CGRect DIRectFromFixedToOriented(CGRect r, CGFloat screenW, CGFloat screenH,
                                 NSInteger orientation)
{
    switch (orientation) {
        case 2:
            return CGRectMake(screenW - CGRectGetMaxX(r),
                              screenH - CGRectGetMaxY(r),
                              r.size.width, r.size.height);
        case 3:
            return CGRectMake(screenW - CGRectGetMaxX(r),
                              r.origin.y,
                              r.size.width, r.size.height);
        case 4:
            return CGRectMake(r.origin.x,
                              screenH - CGRectGetMaxY(r),
                              r.size.width, r.size.height);
        default:
            return r;
    }
}

CGPoint DIPointFromFixedToOriented(CGPoint p, CGFloat screenW, CGFloat screenH,
                                   NSInteger orientation)
{
    switch (orientation) {
        case 2: return CGPointMake(screenW - p.x, screenH - p.y);
        case 3: return CGPointMake(p.y, screenW - p.x);
        case 4: return CGPointMake(screenH - p.y, p.x);
        default: return p;
    }
}
