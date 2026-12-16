//
//  CACEdgeLight.h
//  上岛来电 —— 来电流光 / 边缘灯效（0.9.373）
//
//  共享给两处编译目标：
//    · dylib   （SpringBoard / InCallService 里渲染真实来电卡）
//    · 设置包  （来电流光配置页的实时预览）
//
//  支持 5 种动画：
//    1 跑马（彗星）  一条带光晕的亮带沿卡片轮廓跑圈
//    2 呼吸          整圈描边随光晕一明一暗
//    3 扩散          多圈光环向外扩散并淡出
//    4 双向流光      两条流光反向绕行
//    5 彩虹          七彩锥形渐变沿轮廓旋转
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CACEdgeMode) {
    CACEdgeModeOff     = 0,
    CACEdgeModeComet   = 1,   // 跑马 / 彗星
    CACEdgeModeBreath  = 2,   // 呼吸
    CACEdgeModeSpread  = 3,   // 扩散
    CACEdgeModeDouble  = 4,   // 双向流光
    CACEdgeModeRainbow = 5,   // 彩虹
};

/// 模式中文名 / 英文名（设置页与预览共用；english=NO 返回中文）
FOUNDATION_EXPORT NSString *CACEdgeModeTitle(NSInteger mode, BOOL english);
/// 解析 #RRGGBB / RRGGBB（也支持 #AARRGGBB）；失败返回 fallback
FOUNDATION_EXPORT UIColor *CACEdgeColorFromHex(NSString *_Nullable hex, UIColor *_Nullable fallback);
/// UIColor → #RRGGBB
FOUNDATION_EXPORT NSString *CACEdgeHexFromColor(UIColor *color);
/// 默认颜色 #33C6FF
FOUNDATION_EXPORT NSString *const CACEdgeDefaultColorHex;

/// 沿圆角矩形轮廓绘制的灯效视图（userInteractionEnabled=NO，直接盖在卡片上方）
@interface CACEdgeLightView : UIView

@property (nonatomic, assign) NSInteger mode;        // CACEdgeMode
@property (nonatomic, strong) UIColor *color;        // 主色（彩虹模式忽略）
@property (nonatomic, assign) CGFloat speed;         // 0.3 ~ 3.0，1.0 标准
@property (nonatomic, assign) CGFloat lineWidth;     // 1.5 ~ 8.0
@property (nonatomic, assign) CGFloat intensity;     // 0.2 ~ 1.0（光晕强度）
@property (nonatomic, assign) CGFloat cornerRadius;  // 卡片圆角，默认 28

- (void)configureMode:(NSInteger)mode
                 color:(UIColor *)color
                 speed:(CGFloat)speed
             lineWidth:(CGFloat)lineWidth
             intensity:(CGFloat)intensity
          cornerRadius:(CGFloat)cornerRadius;

/// 停止并清空所有动画图层
- (void)stopLight;

@end

NS_ASSUME_NONNULL_END
