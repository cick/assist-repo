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
/// 数组偏好（菜单拖动排序用）。非数组返回 def。
+ (nullable NSArray *)arrayForKey:(NSString *)key def:(nullable NSArray *)def;
// HEX 颜色：#RRGGBB / AARRGGBB，解析失败返回 def
+ (nullable UIColor *)colorForKey:(NSString *)key def:(nullable UIColor *)def;

/// ★ 0.9.367：设置首页「启用插件」总开关（key=Enabled，域 com.dev.callassiststatusbar）。
/// 关闭时整个插件等价于「没装」——%ctor 不安装任何模块。走镜像优先 + CFPreferences 兜底，
/// 跨进程（MobilePhone / InCallService / 微信）都能读到。默认值与 Root.plist 一致（关闭）。
+ (BOOL)masterEnabled;

@end

NS_ASSUME_NONNULL_END
