//
//  QKMDiagnosticsViewController.m — 取件快码 Assit / Author: AssitDev
//  本机自检：注入状态、悬浮球重新挂载、插件写出的运行日志。
//  全程不需要在手机上执行任何命令。
//

#import "QKMDiagnosticsViewController.h"
#import "QKMConfig.h"
#import "QKMStore.h"
#import "QKMVisual.h"

static UIColor *QKMBack(void)  { return [UIColor colorWithRed:0.965 green:0.976 blue:0.973 alpha:1.0]; }
static UIColor *QKMGreen(void) { return [UIColor colorWithRed:0.16  green:0.60  blue:0.54  alpha:1.0]; }
static UIColor *QKMInk(void)   { return [UIColor colorWithRed:0.10  green:0.18  blue:0.18  alpha:1.0]; }
static UIColor *QKMGray(void)  { return [UIColor colorWithRed:0.55  green:0.60  blue:0.60  alpha:1.0]; }

@interface QKMDiagnosticsViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) UITextView *log;
@end

@implementation QKMDiagnosticsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"自检";
    self.view.backgroundColor = QKMBack();
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"刷新" style:UIBarButtonItemStylePlain target:self action:@selector(refreshAll)];

    self.table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    self.table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.backgroundColor = QKMBack();
    if (@available(iOS 11.0, *)) {
        self.table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    }
    [self.view addSubview:self.table];

    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 300)];
    UILabel *h = [[UILabel alloc] initWithFrame:CGRectMake(16, 8, self.view.bounds.size.width - 32, 20)];
    h.text = @"插件运行日志（本机文件）";
    h.font = [UIFont boldSystemFontOfSize:13];
    h.textColor = QKMInk();
    [footer addSubview:h];
    self.log = [[UITextView alloc] initWithFrame:CGRectMake(12, 32, self.view.bounds.size.width - 24, 250)];
    self.log.editable = NO;
    self.log.font = [UIFont fontWithName:@"Menlo" size:10] ?: [UIFont systemFontOfSize:10];
    self.log.textColor = QKMInk();
    self.log.backgroundColor = [UIColor whiteColor];
    self.log.layer.cornerRadius = 8;
    self.log.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [footer addSubview:self.log];
    self.table.tableFooterView = footer;

    // 3.5.6：设置里开关液态时，本页（更多 / 自检）立刻跟着重画，不用退出再进
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshAll)
        name:QKMPrefsLocalNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshAll];
}

- (void)refreshAll {
    // 3.5.6：液态开启时日志卡铺一层可读玻璃；关闭时恢复白底（先拆旧玻璃）
    if ([QKMGlass onForTarget:1]) {
        self.log.backgroundColor = [UIColor clearColor];
        [QKMGlass applyToView:self.log corner:8 tint:nil readable:YES];
    } else {
        [QKMGlass stripGlass:self.log];
        self.log.backgroundColor = [UIColor whiteColor];
    }
    self.log.text = [self statusText];
    [self.table reloadData];
}

- (NSString *)statusText {
    NSString *t = [QKMConfig readStatus];
    if (!t.length) {
        return @"（还没有插件运行日志）\n\n插件注入 SpringBoard 后会自动写日志到这里。\n若一直为空，说明当前 SpringBoard 里没有加载到本插件。";
    }
    return t;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? 3 : 3; }

- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return s == 0 ? @"运行状态" : @"悬浮球";
}
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 0) return @"取件码清单、手动添加、剪贴板识别不依赖插件注入，随时可用。";
    return @"「重新挂载」会通知 SpringBoard 立即重建置顶悬浮球窗口，不需要注销或重启。";
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"d"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"d"];
    c.accessoryView = nil;
    c.accessoryType = UITableViewCellAccessoryNone;
    c.textLabel.textColor = QKMInk();
    c.detailTextLabel.textColor = QKMGray();
    c.detailTextLabel.numberOfLines = 3;
    c.selectionStyle = UITableViewCellSelectionStyleNone;

    if (ip.section == 0 && ip.row == 0) {
        BOOL ok = [QKMConfig injectionDetected];
        c.textLabel.text = ok ? @"插件注入：正常" : @"插件注入：未检测到";
        c.detailTextLabel.text = ok ? @"悬浮球 / 通知抓码可用" : @"桌面 App 与取件码清单仍可正常使用";
        c.textLabel.textColor = ok ? QKMGreen() : [UIColor colorWithRed:0.85 green:0.42 blue:0.25 alpha:1.0];
    } else if (ip.section == 0 && ip.row == 1) {
        c.textLabel.text = @"自动抓码";
        c.detailTextLabel.text = [QKMConfig autoCapture]
            ? @"已开启：含取件码的短信 / 配送通知会收进「取件码」"
            : @"已关闭：可在「设置」里打开，或手动添加 / 剪贴板识别";
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = [QKMConfig autoCapture];
        [sw addTarget:self action:@selector(captureChanged:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
    } else if (ip.section == 0) {
        c.textLabel.text = @"本机记录";
        c.detailTextLabel.text = [NSString stringWithFormat:@"%lu 条 · %@",
            (unsigned long)[[QKMStore shared] records].count, [[QKMStore shared] filePath]];
    } else if (ip.row == 0) {
        c.textLabel.text = @"重新挂载悬浮球";
        c.textLabel.textColor = QKMGreen();
        c.detailTextLabel.text = @"立即重建桌面置顶窗口与待取角标";
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (ip.row == 1) {
        c.textLabel.text = @"清空运行日志";
        c.textLabel.textColor = QKMGreen();
        c.detailTextLabel.text = @"只清空日志，不影响取件码数据";
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        c.textLabel.text = @"版本";
        c.detailTextLabel.text = [NSString stringWithFormat:@"%@ · 本地测试版 · AssitDev", QKMVersionString];
    }
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 1 && ip.row == 0) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)QKMForceMountDarwinNotification, NULL, NULL, true);
        [QKMConfig writeStatus:@"桌面 App 请求重新挂载悬浮球"];
        [self toast:@"已请求重新挂载，稍等 1~2 秒看桌面"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{ [self refreshAll]; });
    } else if (ip.section == 1 && ip.row == 1) {
        [QKMConfig clearStatus];
        [self refreshAll];
    }
}

- (void)captureChanged:(UISwitch *)sw {
    [QKMConfig setAutoCapture:sw.on];
    [QKMConfig postPrefsChanged];
    [self.table reloadData];
}

- (void)toast:(NSString *)text {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(30, 80, CGRectGetWidth(self.view.bounds) - 60, 38)];
    l.text = text;
    l.font = [UIFont systemFontOfSize:13];
    l.textColor = [UIColor whiteColor];
    l.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.8];
    l.layer.cornerRadius = 10;
    l.clipsToBounds = YES;
    l.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:l];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{ [l removeFromSuperview]; });
}

@end
