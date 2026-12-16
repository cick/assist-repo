//
//  CAStatusBarParser.h
//  CallAssistStatusBar (学习/研究用克隆)
//
//  解析电话助手「状态栏时间自定义」DSL：
//    - 全局参数：时间整体行距/上下/左右/宽/高/对齐方式
//    - 若干 {格式=...} 文本段，每段含字号/颜色/背景/圆角/边框等样式
//  以及把内容串里的 token (HH/mm/MM/dd/N1/N2/EEEE/E/a/E1/NLJR/GLJR/SC ...)
//  展开为当前日期对应的真实字符串。
//
//  本文件不含任何激活/授权逻辑，纯 UI 渲染研究用途。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// 圆角方向位掩码
typedef NS_OPTIONS(NSUInteger, CACornerDir) {
    CACornerNone = 0,
    CACornerTL   = 1 << 0,
    CACornerTR   = 1 << 1,
    CACornerBL   = 1 << 2,
    CACornerBR   = 1 << 3,
    CACornerAll  = CACornerTL | CACornerTR | CACornerBL | CACornerBR,
};

// 单段样式模型
@interface CASegment : NSObject
@property (nonatomic, copy)   NSString  *format;      // 原始内容串（含 token）
@property (nonatomic, assign) CGFloat    fontSize;
@property (nonatomic, strong) UIColor   *textColor;
@property (nonatomic, strong) UIColor   *textColor2;  // 备用，目前用于渐变文字占位
@property (nonatomic, assign) CGFloat    bold;         // 0..1+ -> 字重
@property (nonatomic, assign) CGFloat    offset;       // 段内垂直微调
@property (nonatomic, assign) CGFloat    kern;         // 字距
@property (nonatomic, assign) BOOL       newline;      // 换行=1
@property (nonatomic, strong) UIColor   *bgColor;
@property (nonatomic, strong) UIColor   *bgColor2;     // 背景渐变第二色
@property (nonatomic, assign) CGFloat    bgAlpha;      // 背景不透明度 0..1
@property (nonatomic, assign) CGFloat    bgLeft, bgRight, bgTop, bgBottom; // 背景外延
@property (nonatomic, assign) CGFloat    radius;       // 圆角半径
@property (nonatomic, assign) CACornerDir cornerDir;   // 圆角方向
@property (nonatomic, strong) UIColor   *borderColor;
@property (nonatomic, assign) CGFloat    borderSize;
@property (nonatomic, assign) CGFloat    borderAlpha;
@property (nonatomic, assign) BOOL       borderSystem;
@end

// 整体模型
@interface CAStatusBarModel : NSObject
@property (nonatomic, assign) CGFloat    lineSpacing;
@property (nonatomic, assign) CGFloat    posX;
@property (nonatomic, assign) CGFloat    posY;
@property (nonatomic, assign) CGFloat    width;
@property (nonatomic, assign) CGFloat    height;
@property (nonatomic, assign) NSInteger  align;       // 0左 1中 2右
@property (nonatomic, copy)   NSArray<CASegment *> *segments;
// festival 配置（NLJR=春节 / GLJR=情人节 这类）
@property (nonatomic, copy)   NSString  *lunarFestival;
@property (nonatomic, copy)   NSString  *gregorianFestival;

+ (instancetype)modelFromDSL:(NSString *)dsl;
@end

// token 展开器
@interface CAStatusBarParser : NSObject
// 把 format 串里的 token 展开为 date 对应的值；cfg 可带 NLJR/GLJR 节日名
+ (NSString *)expandFormat:(NSString *)fmt
                      date:(NSDate *)date
                    config:(nullable NSDictionary *)cfg;
@end

// 颜色解析工具：支持 #RRGGBB / RRGGBB，返回 nil 表示解析失败
UIColor *CAColorFromHex(NSString *hex);

NS_ASSUME_NONNULL_END
