//
//  QKMVisual.h — 取件快码 Assit / Author: AssitDev
//  App 与悬浮窗共用的「品牌识别 + 配色」：把一条记录认成是哪家快递 / 哪个驿站，
//  给出品牌色、单字标记和分类，用来画卡片封面与背景文字遮罩。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface QKMBrand : NSObject
@property (nonatomic, copy)   NSString *name;        // 韵达快递 / 菜鸟驿站 / 美团外卖
@property (nonatomic, copy)   NSString *shortName;   // 韵 / 菜 / 美
@property (nonatomic, strong) UIColor  *color;       // 品牌色
@property (nonatomic, copy)   NSString *category;    // 快递 / 驿站 / 快递柜 / 外卖 / 其它
/// 原文里同时认出了驿站时，记下驿站名（卡片标题优先显示它）
@property (nonatomic, copy)   NSString *stationName;
/// 没认出具体快递/驿站，只是「取件码」这种通用兜底（3.4.3：卡片左边改用来源图标）
@property (nonatomic, assign) BOOL generic;

/// 一条记录 → 主视觉品牌（优先认快递公司，其次驿站 / 柜机 / 外卖）
+ (instancetype)brandForRecord:(NSDictionary *)record;
+ (instancetype)brandForText:(NSString *)text;
/// 在途卡片用：只知道公司代码 / 公司名，也要拿到品牌色
+ (instancetype)brandForCompany:(NSString *)com name:(NSString *)comName;
+ (instancetype)genericBrand:(NSString *)category;
@end

/// 悬浮窗专用主题（浅色 / 深色 / 跟随系统）。只作用于悬浮窗与悬浮球，不影响桌面 App。
@interface QKMTheme : NSObject
+ (NSInteger)mode;                  // 0 浅色 / 1 深色 / 2 跟随系统
+ (void)setMode:(NSInteger)m;
+ (BOOL)isDark;

+ (UIColor *)page;                  // 面板底色
+ (UIColor *)card;                  // 卡片底
+ (UIColor *)cardSoft;              // 次级面（分组、胶囊槽）
+ (UIColor *)ink;                   // 主文字
+ (UIColor *)sub;                   // 次文字
+ (UIColor *)line;                  // 描边
+ (UIColor *)accent;                // 主题强调色
+ (UIColor *)accentSoft;            // 强调色淡底
+ (CGFloat)watermarkAlpha;          // 背景文字遮罩透明度

+ (UIColor *)lighter:(UIColor *)c amount:(CGFloat)a;
+ (UIColor *)darker:(UIColor *)c amount:(CGFloat)a;
@end

/// 3.4.3：来源 → 一个 SF Symbol。短信 = 气泡，通知 = 铃铛，扫码 = 取景框…
/// 认不出具体快递公司时，列表左侧就用这个图标，比一个「码」字好认。
FOUNDATION_EXPORT UIImage *QKMSourceSymbol(NSString *source);

/// 3.3.0 液态玻璃（Liquid Glass）近似实现：系统模糊材质 + 斜向高光 + 细描边。
/// 纯视觉层，不碰任何私有 API / 系统权限。
@interface QKMGlass : NSObject
/// target：0 = 悬浮窗，1 = 桌面 App；两边各有一个开关
+ (BOOL)onForTarget:(NSInteger)target;
+ (CGFloat)strength;
+ (CGFloat)blur;
+ (CGFloat)corner;
/// 给任意容器铺一层玻璃（会插在最底层，不挡交互）
+ (void)applyToView:(UIView *)v corner:(CGFloat)r;
/// 带品牌染色（渐变封面卡片用）。悬浮窗沿用这一档：玻璃通透不加底色
+ (void)applyToView:(UIView *)v corner:(CGFloat)r tint:(UIColor *)tint;
/// 3.5.6：可读玻璃（App 端专用）—— 在模糊之上垫一层实色底：
///  · 带染色（封面卡、白字）→ 垫深色底，白字反而更跳；
///  · 无染色（常规卡、深色字）→ 浅色主题垫白、深色主题垫淡白。
///  低「模糊量」下文字也不再糊在背景里。
+ (void)applyToView:(UIView *)v corner:(CGFloat)r tint:(UIColor *)tint readable:(BOOL)readable;
+ (void)stripGlass:(UIView *)v;
+ (UIColor *)neonAt:(NSInteger)idx;
@end

/// 3.3.0 拖动排序：给一组绝对定位的卡片装上长按拖动能力。
/// groups 与 keys 一一对应；只在同组内换位，跨组不会串。
@interface QKMReorder : NSObject
+ (instancetype)attachToHost:(UIScrollView *)host
                       items:(NSArray<UIView *> *)items
                        keys:(NSArray<NSString *> *)keys
                    onCommit:(void (^)(NSArray<NSString *> *keys))commit;
+ (instancetype)attachToHost:(UIScrollView *)host
                       items:(NSArray<UIView *> *)items
                        keys:(NSArray<NSString *> *)keys
                      groups:(NSArray<NSString *> *)groups
                    onCommit:(void (^)(NSArray<NSString *> *keys))commit;
@property (nonatomic, assign) BOOL enabled;
@end
