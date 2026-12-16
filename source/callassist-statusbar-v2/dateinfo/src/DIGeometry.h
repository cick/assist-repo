//
//  DIGeometry.h
//  屏幕方向 / 坐标系换算
//
//  原二进制里这四个是文件内 static 的 C 函数（_DIOrientationOfView 等），
//  DIOverlayWindow 和 DIClockTapTarget 都在用，这里抽成公共模块。
//

#import <UIKit/UIKit.h>

/// 视图当前所处的界面方向（1 竖屏 / 2 倒置 / 3 左横 / 4 右横）
NSInteger DIOrientationOfView(UIView *view);

/// 旋转角：2 -> π，3 -> π/2，4 -> -π/2，其余 0
CGFloat DIRotationAngleForOrientation(NSInteger orientation);

/// 「已旋转坐标」的 rect -> 屏幕固定坐标系（90° 时宽高互换）
CGRect DIRectFromOrientedToFixed(CGRect rect, CGFloat screenW, CGFloat screenH,
                                 NSInteger orientation);

/// 屏幕固定坐标系的 rect -> 「已旋转坐标」
CGRect DIRectFromFixedToOriented(CGRect rect, CGFloat screenW, CGFloat screenH,
                                 NSInteger orientation);

/// 屏幕固定坐标系的点 -> 「已旋转坐标」
CGPoint DIPointFromFixedToOriented(CGPoint point, CGFloat screenW, CGFloat screenH,
                                   NSInteger orientation);
