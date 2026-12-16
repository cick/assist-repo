//
//  CACTimeCanvas.h
//  CallAssistStatusBar v2
//
//  ★ v0.9.0 架构重写：严格按原版 `CjeMyhOHOqeiaMSe`（= 一份 ZSAttributedLabel /
//    TTTAttributedLabel 的私有分支）实现的绘制管线。
//
//  原版 label 的方法（已从二进制确认）：
//      - drawFramesetter:attributedString:textRange:inRect:context:
//      - drawBackground:inRect:context:
//      - drawStrike:inRect:context:
//      - drawTextInRect:
//  使用的属性名（原版二进制里的 __objc_methname，与 TTT 一模一样）：
//      TTTBackgroundFillColor / TTTBackgroundFillPadding / TTTBackgroundStrokeColor /
//      TTTBackgroundLineWidth / TTTBackgroundCornerRadius / TTTBackgroundUIRectCorner /
//      TTTStrikeOutAttribute
//      （额外多一个 TTTBackgroundUIRectCorner，是作者给圆角方向加的）
//
//  本类就不再自己「按字符范围猜矩形」，而是**照抄 TTT 的 CTRun 逐段几何**：
//      runBounds.size.width  = CTRunGetTypographicBounds(...) + fillPadding.left + fillPadding.right
//      runBounds.size.height = runAscent + runDescent + fillPadding.top + fillPadding.bottom
//      runBounds.origin.x    = lineOrigin.x + xOffset - fillPadding.left
//      runBounds.origin.y    = lineOrigin.y - runDescent - fillPadding.bottom
//  再用 `CGRectInset(UIEdgeInsetsInsetRect(runBounds, linkBackgroundEdgeInset), lineWidth, lineWidth)`
//  把线宽挤出来，最后描边/填充圆角路径。
//
//  也就是说：**背景挂在「段落的文字范围」上，只包住这一段自己的字**，
//  不会去包后面的内容 —— 这是与 v0.8.0「胶囊起点」模型最根本的区别。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 与原版二进制里完全一致的属性名（挂在 NSAttributedString 上）
extern NSString * const kCACBgFillColor;      // @"TTTBackgroundFillColor"     值: UIColor
extern NSString * const kCACBgFillPadding;    // @"TTTBackgroundFillPadding"   值: NSValue(UIEdgeInsets)
extern NSString * const kCACBgStrokeColor;    // @"TTTBackgroundStrokeColor"   值: UIColor
extern NSString * const kCACBgLineWidth;      // @"TTTBackgroundLineWidth"     值: NSNumber
extern NSString * const kCACBgCornerRadius;   // @"TTTBackgroundCornerRadius"  值: NSNumber
extern NSString * const kCACBgUIRectCorner;   // @"TTTBackgroundUIRectCorner"  值: NSNumber(UIRectCorner)
extern NSString * const kCACStrikeOut;        // @"TTTStrikeOutAttribute"      值: NSNumber(BOOL)

// ── ★ v0.9.8 盲文占位符标记（原版新版预设里的「色块/竖排」记号）──────────
//   原版（电话助手 3.x 系）预设十二/十三里的 ⢯⣮⢰⢱⣯⢟⢠ 不是要显示的文字：
//   渲染器把它们当【色块 / 竖排文字标记】处理（deb 里无字体文件、2.9.7 的
//   plist 也只有格式一~五，可证）。我们等价实现：
//     ⢯ U+28AF → 左圆角色块帽      ⢰ U+28B0 → 矩形色块（包住到下一个标记）
//     ⢱ U+28B1 → 右圆角色块帽      ⢟ U+289F → 小左帽           ⢠ U+28A0 → 小右帽
//     ⣮ U+28EE → 竖排「时间」       ⣯ U+28EF → 竖排「周」
//   标记以属性挂在盲文字符自己的 range 上，画布跳过其字形、按 payload 画图形。
extern NSString * const kCACGlyphMarker;      // 值: NSDictionary{role,color,size}

@interface CACTimeCanvas : UIView

/// 要显示的富文本（背景/描边信息以 TTT 属性挂在里面）
@property (nonatomic, copy, nullable) NSAttributedString *attributedText;

/// 调试：给自己的 bounds 画一圈红框
@property (nonatomic, assign) BOOL debugBorder;

/// 给定可用宽度，算出排完版需要的尺寸（等价 CTFramesetterSuggestFrameSizeWithConstraints）
+ (CGSize)sizeForAttributed:(NSAttributedString *)as width:(CGFloat)width;

@end

NS_ASSUME_NONNULL_END
