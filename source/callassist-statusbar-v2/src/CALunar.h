//
//  CALunar.h
//  CallAssistStatusBar (学习/研究用克隆)
//
//  农历 / 节气 / 节日倒计时 计算。
//  - 农历月日：使用 NSCalendarIdentifierChinese
//  - 节气(E1)：通用寿星公式（21 世纪 C 值表）
//  - 节日倒计时(NLJR 农历 / GLJR 公历)：从今天起算到下一次出现天数
//

#import <Foundation/Foundation.h>

@interface CALunar : NSObject

+ (NSInteger)lunarMonth:(NSDate *)date;     // 1..12（正月=1）
+ (NSInteger)lunarDay:(NSDate *)date;       // 1..30
+ (BOOL)lunarLeap:(NSDate *)date;           // 是否闰月
+ (NSString *)lunarMonthName:(NSInteger)month leap:(BOOL)leap;
+ (NSString *)lunarDayName:(NSInteger)day;
+ (NSString *)lunarMonthDayString:(NSDate *)date; // 例：腊月廿三
+ (NSString *)zodiac:(NSDate *)date;        // 生肖
+ (NSString *)solarTerm:(NSDate *)date;     // 今天若是节气返回名称，否则 @""

// 节日倒计时：返回距离下一次出现的天数（含今天=0）
+ (NSInteger)daysToNextLunarFestival:(NSString *)name fromDate:(NSDate *)date;
+ (NSInteger)daysToNextGregorianFestival:(NSString *)name fromDate:(NSDate *)date;

// ★ v0.9.12 法定节假日：返回最近 count 个 @[名称, 天数字符串]（按时间先后排序，
//   含今天=0）。法定假日表 = 元旦 / 春节 / 清明 / 劳动节 / 端午 / 中秋节 / 国庆节。
//   清明按节气寿星公式浮动；春节/端午/中秋节走农历（跳过闰月）。
+ (NSArray<NSArray<NSString *> *> *)nextLegalHolidays:(NSInteger)count fromDate:(NSDate *)date;

// ★ v0.9.50 日历事件：法定节假日 / 补班 / 节气 / 农历节日（带休/班标记）。
//   返回最近 count 个事件串，形如 @[ @"8日休寒露5天", ... ]（count 上限 3，对应 JE1~JE3）。
+ (NSArray<NSString *> *)nearestCalendarEvents:(NSInteger)count fromDate:(NSDate *)date;

@end
