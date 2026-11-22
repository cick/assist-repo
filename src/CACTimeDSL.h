//
//  CACTimeDSL.h
//  CallAssistStatusBar v2
//
//  按原版「时间格式说明」正文 + 反汇编原版 dylib 得到的完整 DSL 引擎。
//
//  语法（与原版一致）：
//    {格式=..., 大小=..., 加粗=..., 文字颜色=..., 文字颜色二=...,
//     背景颜色=..., 背景颜色二=..., 背景左=..., 背景上=..., 背景右=..., 背景下=...,
//     圆角方向=..., 圆角弧度=..., 边框颜色=..., 边框粗细=...,
//     背景透明=..., 边框透明=..., 换行=..., 偏移=..., 字距=...}
//    {换行=1}                      —— 单独一行（增加显示行数）
//    多个 {..} 依次横向排布，遇换行才另起一行；空行自动合并。
//
//  ────────────────────────────────────────────────────────────────────
//  ★★★ v0.9.0 关键修正（用户截图对比 + 原版反汇编双重确认）
//  ────────────────────────────────────────────────────────────────────
//  【修正一】背景 = 「**这一段自己的字**外面套一层圆角底色」，不是「胶囊起点」
//
//    原版内置的 label 类（`CjeMyhOHOqeiaMSe`，是一份 ZSAttributedLabel / TTTAttributedLabel
//    分支）里，背景是这样画的（`- drawBackground:inRect:context:`，逐段 CTRun 计算）：
//        宽 = CTRun 排版宽度 + 背景左 + 背景右
//        高 = runAscent + runDescent + 背景上 + 背景下
//        x  = 行起点 + 该 run 的 x 偏移 - 背景左
//        y  = 行基线 - runDescent - 背景下
//    也就是 **背景只跟着这一段自己的文字走**。
//    所以 `{格式= 周,背景颜色=FF3D00,背景上=-3,背景下=16}` 画出来就是
//    「一个圆角红底正好包住『周』，并因为 背景下=16 而向下溢出 16pt」——
//    下一行同位置的字（这里是 `E1` 出来的「六」）会正好落进这块溢出的红底里，
//    看起来像「周六」被一个胶囊竖着包住。这就是原版截图的样子。
//    v0.8.0 把它做成「从这里开始包住后面所有内容」是**错的**。
//
//  【修正二】`背景透明` 是 **alpha（不透明度）**，1 = 完全不透明
//
//    原版代码里：`fmov d8, #1.00000000` 是它的**默认值**，然后
//    `[对象 doubleValue] -> d8`，最后用 `"%@_%.1f"` 生成颜色缓存键（如 `FF3D00_1.0`），
//    即 `[UIColor colorWithHex:alpha:d8]`。所以 `背景透明=1` 出来是**实心**，
//    绝不是「透明掉」。v0.8.0 写成 `1 - a`，于是用户设了 1 之后背景整个消失。
//    同理 `边框透明` 也是 alpha（默认 1）。
//
//  【修正三】`格式` 值的**两端**空白去掉，**中间**的空格保留。
//
//    原版官方参考格式是 `{格式=MM/dd N1N2,大小=9,...}` —— 中间那个空格有用；
//    而 `格式=  周` / `格式=HH:mm ` 这种两端的多余空格，实测并不留白
//    （原版预览里「周」紧贴底色左缘），所以按 `componentsSeparatedByString`
//    之后逐段去两端空白处理。
//
//  【修正四】`加粗` 直接当字重传给 `+[UIFont systemFontOfSize:weight:]`，
//    不再乘 0.42；没写 `加粗` 时原版用 0.5（`fmov d1, #0.5`）。
//
//  颜色键名兼容：原版中文文档写「文字颜色」，港澳台/英文包与网上流传格式写「颜色」，
//  两者都认；同理「颜色二 / 文字颜色二」、「背景颜色 / 背景色」。
//
//  token（写在 格式= 里）：
//    HH 24小时   h 12小时   mm 分钟   ss 秒
//    MM 月份     dd 日      yyyy 年
//    E 周几(周一)   E1 周几的几(一)   EEEE 星期几(星期一)
//    N 农历月日(腊月初一)   N1 农历月(腊月)   N2 农历日(初一)   N4 生肖
//    SC 时辰(戌时)  SC1 时辰首字(戌)
//    a 时间状语(凌晨/拂晓/黎明/黄昏/正午…)
//    NLJR 下一个农历节日倒计时 → 「春节:29」     GLJR 公历节日 → 「情人节:12」
//    DW 电池温度   DL 电池电流
//
//  本文件不含任何激活/授权逻辑。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 单个 {..} 元素
@interface CACTimeElement : NSObject
@property (nonatomic, copy)   NSString *format;       // 内容串（含 token，原样保留空格）
@property (nonatomic, assign) CGFloat   fontSize;     // 大小
@property (nonatomic, assign) CGFloat   weight;       // 加粗 -1..1
@property (nonatomic, assign) BOOL      hasWeight;    // 是否显式写了 加粗（没写时原版用 0.5）
@property (nonatomic, strong, nullable) UIColor *textColor;   // 文字颜色 / 颜色
@property (nonatomic, strong, nullable) UIColor *textColor2;  // 文字颜色二（自适应）
@property (nonatomic, strong, nullable) UIColor *bgColor;     // 背景颜色
@property (nonatomic, strong, nullable) UIColor *bgColor2;    // 背景颜色二
@property (nonatomic, strong, nullable) UIColor *borderColor; // 边框颜色
@property (nonatomic, strong, nullable) UIColor *borderColor2;// 边框颜色二
@property (nonatomic, assign) CGFloat   borderWidth;          // 边框粗细 / 边框大小
@property (nonatomic, assign) CGFloat   bgAlpha;              // 背景 alpha（背景透明，默认 1）
@property (nonatomic, assign) CGFloat   borderAlpha;          // 边框 alpha（边框透明，默认 1）
@property (nonatomic, assign) UIEdgeInsets bgPadding;         // 左/上/右/下（向外扩）
@property (nonatomic, assign) CGFloat   cornerRadius;         // 圆角弧度
@property (nonatomic, assign) UIRectCorner corners;           // 圆角方向
@property (nonatomic, assign) BOOL      hasCorners;           // 是否显式写了 圆角方向
@property (nonatomic, assign) CGFloat   kern;         // 字距
@property (nonatomic, assign) CGFloat   offset;       // 偏移（正=向上）
@property (nonatomic, assign) BOOL      breaks;       // 换行=1：本元素后换行
@property (nonatomic, assign) NSInteger lines;        // 纯 {换行=N} 元素
@property (nonatomic, copy, nullable) NSString *lunarFestival;      // NLJR=名称
@property (nonatomic, copy, nullable) NSString *gregorianFestival;  // GLJR=名称
@end

@interface CACTimeDSL : NSObject

/// 解析 DSL，返回元素数组（含 lines>0 的纯换行元素）
+ (NSArray<CACTimeElement *> *)elementsFromDSL:(nullable NSString *)dsl;

/// 渲染成多行富文本（背景/描边以原版属性名挂在字符串上，由 CACTimeCanvas 绘制）。
/// 返回 nil 表示没有任何内容。
///   lineSpacing  行距（timelineSpacing）
///   align        0居左 1居中 2居右（timeAlignment）
///   baseSize     元素没写 大小 时的兜底字号
///   defColor     元素没写颜色时的兜底颜色
///   english      YES 时把中文周几/状语换成英文
///   calendarEnglish  YES 时公历月份(MM→Jan..Dec)与节日名换成英文（日历英文语言）
+ (nullable NSAttributedString *)attributedFromDSL:(nullable NSString *)dsl
                                             date:(NSDate *)date
                                      lineSpacing:(CGFloat)lineSpacing
                                        alignment:(NSInteger)align
                                         baseSize:(CGFloat)baseSize
                                     defaultColor:(nullable UIColor *)defColor
                                          english:(BOOL)english
                                  calendarEnglish:(BOOL)calendarEnglish;

/// 格式一 ~ 格式八 / 无格式（idx 0..7 为格式一~八，8 返回空串）
+ (NSString *)presetDSLAtIndex:(NSInteger)idx;
/// 格式下拉里显示的名字
+ (NSArray<NSString *> *)presetTitles;

/// 原版「时间格式说明」正文（设置面板按钮用）
+ (NSString *)formatDescriptionText;

@end

NS_ASSUME_NONNULL_END
