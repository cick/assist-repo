//
//  CACPrefs.h
//  CallAssistStatusBar v2
//
//  统一从这里读偏好，域固定为 com.dev.callassiststatusbar。
//  与设置面板 bundle 的 CFBundleIdentifier 完全一致。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CACPrefs : NSObject

+ (BOOL)boolForKey:(NSString *)key def:(BOOL)def;
+ (NSInteger)intForKey:(NSString *)key def:(NSInteger)def;
/// 该键是否真的被写过（用于「新键没值时才迁移老键」—— 0 是合法值，不能靠 intForKey 判）
+ (BOOL)hasKey:(NSString *)key;
+ (CGFloat)floatForKey:(NSString *)key def:(CGFloat)def;
+ (NSString *)stringForKey:(NSString *)key def:(nullable NSString *)def;
// HEX 颜色：#RRGGBB / AARRGGBB，解析失败返回 def
+ (nullable UIColor *)colorForKey:(NSString *)key def:(nullable UIColor *)def;

@end

NS_ASSUME_NONNULL_END
