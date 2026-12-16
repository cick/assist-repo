//
//  DICityTable.h
//  内置城市坐标表 —— 从 DateInfo.dylib 的静态表（0x51348，923 条）原样导出
//
//  每条 5 个字段：{全名, 简称, 别名串（| 分隔，含拼音）, 纬度, 经度}
//  表按「省 → 市 → 区县」顺序排列，供设置页搜索选城 / 手动输入城市名时查坐标。
//

#import <Foundation/Foundation.h>

typedef struct {
    const char *fullName;
    const char *shortName;
    const char *aliases;
    float latitude;
    float longitude;
} DICityEntry;

extern const DICityEntry DICityTable[];
extern const size_t DICityTableCount;

/// 按城市名查坐标。
/// 返回值：0 = 命中（坐标已写入），1 = 未找到，2 = 命中多个（ambiguous 返回候选，调用方应让用户重选）
int DILookupCity(NSString *input, double *latitude, double *longitude, NSString **ambiguous);

/// 在整张表里模糊搜索（供设置页搜索列表用），返回 DICityEntry 的 NSValue 包装数组
NSArray<NSValue *> *DISearchCities(NSString *keyword, NSUInteger limit);
