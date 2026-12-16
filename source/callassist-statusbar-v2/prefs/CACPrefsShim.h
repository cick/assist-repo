//
//  CACPrefsShim.h
//  设置面板工程（CACPrefs.bundle）
//
//  本机 iPhoneOS SDK 不含 Preferences 私有框架头文件，因此手动声明用到的
//  PSListController / PSSpecifier / PSTableCell 接口，链接时用
//  -Wl,-undefined,dynamic_lookup 让符号在运行时由 Settings.app 已加载的
//  Preferences 框架解析。
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

#pragma mark - PSSpecifier

@interface PSSpecifier : NSObject
+ (instancetype)groupSpecifierWithName:(NSString *)name;
+ (instancetype)preferenceSpecifierNamed:(NSString *)name
                                  target:(id)target
                                     set:(SEL)set
                                     get:(SEL)get
                                  detail:(Class)detail
                                    cell:(NSInteger)cell
                                    edit:(Class)edit;
- (id)propertyForKey:(NSString *)key;
- (void)setProperty:(id)value forKey:(NSString *)key;
- (NSMutableDictionary *)properties;
@end

#pragma mark - PSTableCell

// 所有自定义 cell 的父类。Preferences 里的真实类，SDK 无头文件。
@interface PSTableCell : UITableViewCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style
              reuseIdentifier:(NSString *)reuseIdentifier
                    specifier:(PSSpecifier *)specifier;
@property (nonatomic, strong) PSSpecifier *specifier;
- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier;
@end

#pragma mark - PSListController

@interface PSListController : UIViewController
@property (nonatomic, strong) PSSpecifier *specifier;
@property (nonatomic, strong) NSArray *specifiers;
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
- (void)reloadSpecifiers;
- (void)reloadSpecifier:(PSSpecifier *)specifier;
- (void)reloadSpecifier:(PSSpecifier *)specifier animated:(BOOL)animated;
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier;
- (id)readPreferenceValue:(PSSpecifier *)specifier;
- (PSSpecifier *)specifierAtIndexPath:(NSIndexPath *)indexPath;
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath;
@end
