//
//  CACOrderEditor.m
//  通用「菜单拖动排序」页（v0.9.295）
//
//  机制：一个自绘 UIViewController + UITableView（InsetGrouped 风格），
//  开启 editing 模式后每行左侧出现系统原生的拖动把手（三条横线），
//  长按拖动即可调整顺序。拖完立刻把新的 key 顺序数组写进偏好、导出镜像、
//  广播 com.dev.callassiststatusbar/prefs 通知 —— dylib 侧收到就重排，无需重启。
//
//  两套顺序存在两个独立键里，互不干扰：
//    suspendTabOrder -> 悬浮栏胶囊（CACSuspendBar.m 读取）
//    recTabOrder     -> 原生底部标签（CACRecordingsTab.m 读取）
//

#import "CACOrderEditor.h"
#import "CACCells.h"
#import <objc/runtime.h>

#pragma mark - 菜单项定义（顺序稳定，作为排序 id 的权威表）

typedef NS_ENUM(NSUInteger, CACOrderItem) {
    CACOrderItemRecents = 0,
    CACOrderItemContacts,
    CACOrderItemKeypad,
    CACOrderItemRecordings,
    CACOrderItemCount
};

static NSString *CACOrderKeyForItem(CACOrderItem it) {
    switch (it) {
        case CACOrderItemRecents:    return @"recents";
        case CACOrderItemContacts:   return @"contacts";
        case CACOrderItemKeypad:     return @"keypad";
        case CACOrderItemRecordings: return @"recordings";
        default:                     return @"";
    }
}

static NSString *CACOrderTitleForItem(CACOrderItem it) {
    switch (it) {
        case CACOrderItemRecents:    return @"最近通话";
        case CACOrderItemContacts:   return @"通讯录";
        case CACOrderItemKeypad:     return @"拨号键盘";
        case CACOrderItemRecordings: return @"录音文件";
        default:                     return @"";
    }
}

static NSString *CACOrderSymbolForItem(CACOrderItem it) {
    switch (it) {
        case CACOrderItemRecents:    return @"clock.arrow.circlepath";
        case CACOrderItemContacts:   return @"person.crop.circle";
        case CACOrderItemKeypad:     return @"circle.grid.3x3.fill";
        case CACOrderItemRecordings: return @"waveform";
        default:                     return @"circle";
    }
}

static CACOrderItem CACOrderItemForKey(NSString *key) {
    for (NSUInteger i = 0; i < CACOrderItemCount; i++) {
        if ([CACOrderKeyForItem((CACOrderItem)i) isEqualToString:key]) return (CACOrderItem)i;
    }
    return CACOrderItemCount;
}

static NSArray<NSString *> *CACOrderDefault(void) {
    NSMutableArray *a = [NSMutableArray array];
    for (NSUInteger i = 0; i < CACOrderItemCount; i++) [a addObject:CACOrderKeyForItem((CACOrderItem)i)];
    return a;
}

/// 把偏好里的顺序数组归一化：只保留认识且唯一的 id，缺失的追加到最后。
static NSArray<NSString *> *CACOrderNormalize(id raw) {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    if ([raw isKindOfClass:[NSArray class]]) {
        for (id x in raw) {
            if (![x isKindOfClass:[NSString class]]) continue;
            CACOrderItem it = CACOrderItemForKey(x);
            if (it == CACOrderItemCount) continue;
            if ([out containsObject:x]) continue;
            [out addObject:x];
        }
    }
    for (NSString *k in CACOrderDefault()) {
        if (![out containsObject:k]) [out addObject:k];
    }
    return out;
}

#pragma mark - 控制器

@interface CACOrderEditorController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSMutableArray<NSString *> *order;
@property (nonatomic, strong) UILabel *hintLabel;
@end

@implementation CACOrderEditorController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"菜单排序";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    // 读当前顺序（Preferences 进程可直接读原生偏好域）
    id raw = nil;
    @try {
        raw = (__bridge_transfer id)CFPreferencesCopyAppValue(
              (__bridge CFStringRef)(self.prefKey ?: @""),
              (__bridge CFStringRef)CACPrefsDomain);
    } @catch (NSException *e) {}
    self.order = [CACOrderNormalize(raw) mutableCopy];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.editing = YES;                 // 关键：进入编辑态，系统才会显示拖动把手
    self.tableView.allowsSelectionDuringEditing = NO;
    [self.view addSubview:self.tableView];

    self.hintLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.hintLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.hintLabel.numberOfLines = 0;
    self.hintLabel.font = [UIFont systemFontOfSize:13.0];
    self.hintLabel.textColor = [UIColor secondaryLabelColor];
    self.hintLabel.text = self.headText ?: @"长按右侧的拖动把手上下移动，调整菜单在底栏里的排列顺序。";
    [self.view addSubview:self.hintLabel];

    NSArray *cs = @[
        [self.tableView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12.0],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.hintLabel.topAnchor constant:-8.0],
        [self.hintLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20.0],
        [self.hintLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20.0],
        [self.hintLabel.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-16.0],
    ];
    [NSLayoutConstraint activateConstraints:cs];

    // present 进来时给个关闭按钮（push 进来用系统返回）
    if (self.navigationController.presentingViewController || self.presentingViewController) {
        self.navigationItem.rightBarButtonItem =
            [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                          target:self action:@selector(cacDone)];
    }
}

- (void)cacDone {
    if (self.navigationController.presentingViewController) [self.navigationController dismissViewControllerAnimated:YES completion:nil];
    else [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - 写偏好 + 镜像 + 通知

- (void)cacSaveOrder {
    if (!self.prefKey.length) return;
    @try {
        CFPreferencesSetAppValue((__bridge CFStringRef)self.prefKey,
                                 (__bridge CFPropertyListRef)self.order,
                                 (__bridge CFStringRef)CACPrefsDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)CACPrefsDomain);
        // 镜像导出：MobilePhone 沙盒读不到 CFPreferences，必须落到共享文件
        CACDumpPrefsMirror();
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             (__bridge CFStringRef)CACPrefsNotify,
                                             NULL, NULL, true);
    } @catch (NSException *e) {}
}

#pragma mark - 表格

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.order.count;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

/// 只要拖动，不要插入/删除按钮
- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewCellEditingStyleNone;
}
- (BOOL)tableView:(UITableView *)tableView shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)indexPath {
    return NO;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *rid = @"CACOrderRow";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:rid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid];
    }
    NSString *key = self.order[(NSUInteger)indexPath.row];
    CACOrderItem it = CACOrderItemForKey(key);
    cell.textLabel.text = [NSString stringWithFormat:@"%lu. %@", (unsigned long)(indexPath.row + 1),
                           CACOrderTitleForItem(it)];
    UIImage *img = [UIImage systemImageNamed:CACOrderSymbolForItem(it)];
    cell.imageView.image = img;
    cell.imageView.tintColor = [UIColor systemBlueColor];
    cell.showsReorderControl = YES;               // 显示右侧三条横线拖动把手
    return cell;
}

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    if (from.row == to.row) return;
    @try {
        NSString *moved = self.order[(NSUInteger)from.row];
        [self.order removeObjectAtIndex:(NSUInteger)from.row];
        [self.order insertObject:moved atIndex:(NSUInteger)to.row];
        [self cacSaveOrder];
        // 行号跟着顺序变，刷新一遍文字里的序号
        [tableView reloadData];
    } @catch (NSException *e) {}
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
}

@end
