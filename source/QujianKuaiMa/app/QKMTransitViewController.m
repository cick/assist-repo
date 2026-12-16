//
//  QKMTransitViewController.m — 取件快码 Assit / Author: AssitDev
//
//  在途快递列表：数据来自 QKMTransit（本机 transit.plist 缓存）。
//  下拉刷新才会联网查询，平时只读缓存，不打扰也不耗流量。
//

#import "QKMTransitViewController.h"
#import "QKMConfig.h"
#import "QKMStore.h"
#import "QKMTransit.h"
#import "QKMVisual.h"

static UIColor *QKMTInk(void)  { return [UIColor colorWithRed:0.071 green:0.125 blue:0.122 alpha:1.0]; }
static UIColor *QKMTGray(void) { return [UIColor colorWithRed:0.478 green:0.529 blue:0.522 alpha:1.0]; }
static UIColor *QKMTLine(void) { return [UIColor colorWithRed:0.89 green:0.92 blue:0.91 alpha:1.0]; }

@interface QKMTransitRow : UITableViewCell
- (void)configureWithTransit:(NSDictionary *)t;
@end

@implementation QKMTransitRow {
    UIView *_bg;
    UIView *_strip;
    UIView *_chip;
    UILabel *_chipText;
    UIImageView *_chipIcon;
    UILabel *_com;
    UILabel *_state;
    UILabel *_updated;
    UILabel *_num;
    UILabel *_latest;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _bg = [[UIView alloc] init];
        _bg.backgroundColor = [UIColor whiteColor];
        _bg.layer.cornerRadius = 18;
        _bg.layer.borderWidth = 1.0 / [UIScreen mainScreen].scale;
        _bg.layer.borderColor = QKMTLine().CGColor;
        _bg.clipsToBounds = YES;
        [self.contentView addSubview:_bg];

        _strip = [[UIView alloc] init];
        [_bg addSubview:_strip];

        _chip = [[UIView alloc] init];
        _chip.layer.cornerRadius = 12;
        [_bg addSubview:_chip];

        _chipText = [[UILabel alloc] init];
        _chipText.textAlignment = NSTextAlignmentCenter;
        _chipText.textColor = [UIColor whiteColor];
        _chipText.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        [_chip addSubview:_chipText];

        _chipIcon = [[UIImageView alloc] init];
        _chipIcon.contentMode = UIViewContentModeScaleAspectFit;
        _chipIcon.tintColor = [UIColor whiteColor];
        _chipIcon.hidden = YES;
        [_chip addSubview:_chipIcon];

        _com = [[UILabel alloc] init];
        _com.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
        _com.textColor = QKMTInk();
        _com.lineBreakMode = NSLineBreakByTruncatingTail;
        [_bg addSubview:_com];

        _state = [[UILabel alloc] init];
        _state.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold];
        _state.textAlignment = NSTextAlignmentCenter;
        _state.layer.cornerRadius = 8;
        _state.clipsToBounds = YES;
        [_bg addSubview:_state];

        _updated = [[UILabel alloc] init];
        _updated.font = [UIFont systemFontOfSize:10.5];
        _updated.textColor = QKMTGray();
        _updated.textAlignment = NSTextAlignmentRight;
        [_bg addSubview:_updated];

        _num = [[UILabel alloc] init];
        _num.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
        _num.textColor = QKMTGray();
        _num.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [_bg addSubview:_num];

        _latest = [[UILabel alloc] init];
        _latest.font = [UIFont systemFontOfSize:11.5];
        _latest.textColor = QKMTInk();
        _latest.lineBreakMode = NSLineBreakByTruncatingTail;
        [_bg addSubview:_latest];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = CGRectGetWidth(self.contentView.bounds);
    CGFloat w = W - 28, h = 84;
    _bg.frame = CGRectMake(14, 5, w, h);
    _strip.frame = CGRectMake(0, 0, 4, h);
    _chip.frame = CGRectMake(14, 14, 34, 34);
    _chipText.frame = CGRectMake(0, 0, 34, 34);
    _chipIcon.frame = CGRectMake(8, 8, 18, 18);
    _com.frame = CGRectMake(58, 11, w - 58 - 16 - 68, 20);
    _state.frame = CGRectMake(w - 16 - 62, 12, 62, 18);
    _num.frame = CGRectMake(58, 33, w - 58 - 16 - 80, 16);
    _updated.frame = CGRectMake(w - 16 - 78, 33, 78, 15);
    _latest.frame = CGRectMake(58, 56, w - 58 - 16, 16);
}

- (void)configureWithTransit:(NSDictionary *)t {
    QKMBrand *brand = [QKMBrand brandForCompany:t[QKMTransitKeyCom] name:t[QKMTransitKeyComName]];
    // 3.5.6：App 液态开启时，卡片铺一层可读玻璃（深色字底下有实色兜着）；
    // cell 复用会带来旧玻璃，换回实底前先拆干净
    if ([QKMGlass onForTarget:1]) {
        _bg.backgroundColor = [UIColor clearColor];
        [QKMGlass applyToView:_bg corner:18 tint:nil readable:YES];
    } else {
        [QKMGlass stripGlass:_bg];
        _bg.backgroundColor = [UIColor whiteColor];
        _bg.layer.borderWidth = 1.0 / [UIScreen mainScreen].scale;
        _bg.layer.borderColor = QKMTLine().CGColor;
    }
    _strip.backgroundColor = brand.color;
    _chip.backgroundColor = brand.color;
    if (brand.generic || ![brand.shortName length]) {
        _chipText.hidden = YES;
        _chipIcon.hidden = NO;
        _chipIcon.image = QKMSourceSymbol(@"在途");
    } else {
        _chipIcon.hidden = YES;
        _chipText.hidden = NO;
        _chipText.text = brand.shortName;
    }

    _com.text = t[QKMTransitKeyComName] ?: @"快递";

    NSString *st = t[QKMTransitKeyStateText] ?: @"在途";
    NSString *code = t[QKMTransitKeyState] ?: @"";
    UIColor *tone = brand.color;
    if ([code isEqualToString:@"3"]) tone = [UIColor colorWithRed:0.20 green:0.62 blue:0.40 alpha:1.0];
    else if ([code isEqualToString:@"5"]) tone = [UIColor colorWithRed:0.94 green:0.55 blue:0.20 alpha:1.0];
    else if ([code isEqualToString:@"2"] || [code isEqualToString:@"4"])
        tone = [UIColor colorWithRed:0.84 green:0.27 blue:0.27 alpha:1.0];
    _state.text = st;
    _state.textColor = tone;
    _state.backgroundColor = [tone colorWithAlphaComponent:0.12];

    NSDate *up = t[QKMTransitKeyUpdated];
    if ([up isKindOfClass:[NSDate class]]) {
        NSTimeInterval d = -[up timeIntervalSinceNow];
        _updated.text = d < 60 ? @"刚刚更新"
            : (d < 3600 ? [NSString stringWithFormat:@"%ld 分钟前", (long)(d / 60)]
                        : [NSString stringWithFormat:@"%ld 小时前", (long)(d / 3600)]);
    } else {
        _updated.text = @"";
    }

    _num.text = t[QKMTransitKeyNum] ?: @"";

    NSString *latest = t[QKMTransitKeyLatest] ?: @"";
    NSString *lt = t[QKMTransitKeyLatestTime] ?: @"";
    if (!latest.length) latest = @"还没取到轨迹，下拉刷新试试";
    _latest.text = lt.length > 5
        ? [NSString stringWithFormat:@"%@ · %@", [lt substringFromIndex:5], latest]
        : latest;

    [self setNeedsLayout];
}

@end

#pragma mark -

@interface QKMTransitViewController () <UITableViewDataSource, UITableViewDelegate>
@end

@implementation QKMTransitViewController {
    UITableView *_table;
    UILabel *_empty;
    UIRefreshControl *_refresh;
    UIButton *_refreshBtn;      // 3.4.5：页面顶部常驻「立即刷新轨迹」
    NSArray<NSDictionary *> *_rows;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"在途快递";
    self.view.backgroundColor = [UIColor colorWithRed:0.957 green:0.965 blue:0.961 alpha:1.0];
    // 3.4.5：右上角「加单号 + 刷新」两个按钮
    UIBarButtonItem *add = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                             target:self action:@selector(addWaybill)];
    UIBarButtonItem *reload = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                             target:self action:@selector(refreshAllTapped:)];
    self.navigationItem.rightBarButtonItems = @[add, reload];

    // 顶部常驻的「立即刷新轨迹」按钮（与悬浮窗在途页一致）
    _refreshBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _refreshBtn.backgroundColor = [UIColor colorWithRed:0.12 green:0.55 blue:0.45 alpha:1.0];
    _refreshBtn.layer.cornerRadius = 12;
    [_refreshBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _refreshBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [_refreshBtn addTarget:self action:@selector(refreshAllTapped:)
          forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_refreshBtn];

    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _table.backgroundColor = [UIColor clearColor];
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.dataSource = self;
    _table.delegate = self;
    _table.rowHeight = 94;
    _table.tableFooterView = [UIView new];
    if (@available(iOS 11.0, *)) {
        _table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _table.contentInset = UIEdgeInsetsMake(8, 0, 24, 0);
    }
    [self.view addSubview:_table];

    _refresh = [[UIRefreshControl alloc] init];
    [_refresh addTarget:self action:@selector(pullRefresh) forControlEvents:UIControlEventValueChanged];
    [_table addSubview:_refresh];

    _empty = [[UILabel alloc] init];
    _empty.frame = CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 80);
    _empty.text = @"还没有在途运单\n抓到带运单号的短信 / 通知后会自动出现，也可以点「立即刷新轨迹」从 App 里找单号，或点右上角 + 手动添加";
    _empty.numberOfLines = 0;
    _empty.textAlignment = NSTextAlignmentCenter;
    _empty.font = [UIFont systemFontOfSize:13];
    _empty.textColor = QKMTGray();
    _empty.hidden = YES;
    [self.view addSubview:_empty];

    // 3.5.4：进来先清掉历史上被接口「硬凑公司」写进来的假快递
    // （典型就是一条用户根本没寄过的 SUTENG速腾快递）
    [QKMTransit pruneUnrecognized];
    // 3.5.6：设置里开关液态 / 换透明度时，本页立刻按新状态重画，不用退出再进
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData)
        name:QKMPrefsLocalNotification object:nil];
    [self reloadData];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat W = CGRectGetWidth(self.view.bounds), H = CGRectGetHeight(self.view.bounds);
    // 3.4.6：UINavigationController 默认 extendedLayout=All，view 顶部会被状态栏 +
    // 导航栏压住。原来把按钮钉在 y=8，正好整块被盖掉 —— 这就是「立即刷新轨迹
    // 看不到按钮 / 在途页顶部被遮挡」的根因。改成从安全区下沿开始排。
    CGFloat safe = 0;
    if (@available(iOS 11.0, *)) safe = self.view.safeAreaInsets.top;
    CGFloat top = safe + 56;                // 按钮 40 + 上下各 8
    _refreshBtn.frame = CGRectMake(14, safe + 8, W - 28, 40);
    _table.frame = CGRectMake(0, top, W, MAX(H - top, 100));
    _empty.frame = CGRectMake(0, top + (H - top) / 2 - 40, W, 80);
    [self.view bringSubviewToFront:_refreshBtn];
    [self.view bringSubviewToFront:_empty];
}

- (void)reloadData {
    _rows = [QKMTransit items];
    [_table reloadData];
    _empty.hidden = _rows.count > 0;
    [self updateRefreshTitle];
}

- (void)updateRefreshTitle {
    if (!_refreshBtn.enabled) return;
    [_refreshBtn setTitle:[NSString stringWithFormat:@"立即刷新轨迹 · 已跟踪 %lu 单",
                           (unsigned long)_rows.count]
                 forState:UIControlStateNormal];
}

/// 3.4.5：右上角刷新按钮（UIBarButtonItem）与顶部按钮（UIButton）共用
- (void)refreshAllTapped:(id)sender {
    UIButton *btn = [sender isKindOfClass:[UIButton class]] ? sender : nil;
    UIBarButtonItem *item = [sender isKindOfClass:[UIBarButtonItem class]] ? sender : nil;
    if ((btn && !btn.enabled) || (item && !item.enabled)) return;
    if (btn) {
        btn.enabled = NO;
        [btn setTitle:@"正在刷新轨迹…" forState:UIControlStateNormal];
    }
    if (item) item.enabled = NO;

    __weak typeof(self) wself = self;
    [QKMTransit pullNow:^(__unused NSInteger added) {
        [QKMTransit refreshNow:^(NSInteger ok, NSInteger fail) {
            __strong typeof(wself) self = wself;
            if (!self) return;
            [self->_refresh endRefreshing];
            if (btn) btn.enabled = YES;
            if (item) item.enabled = YES;
            [self reloadData];
            if (btn) {
                [btn setTitle:ok > 0
                    ? [NSString stringWithFormat:@"已更新 %ld 单轨迹", (long)ok]
                    : (fail > 0 ? @"这次没查到，点一下再试" : @"还没有可查询的运单号")
                     forState:UIControlStateNormal];
                __weak typeof(self) w2 = self;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)),
                    dispatch_get_main_queue(), ^{ [w2 updateRefreshTitle]; });
            }
        }];
    }];
}

/// 只刷一条：左滑与弹窗共用
- (void)refreshOneWaybill:(NSString *)num {
    __weak typeof(self) wself = self;
    [QKMTransit refreshWaybill:num completion:^(__unused BOOL ok) {
        __strong typeof(wself) self = wself;
        if (self) [self reloadData];
    }];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // 首次进来（缓存为空或超过 30 分钟）自动拉一次
    __weak typeof(self) wself = self;
    [QKMTransit refreshIfNeeded:^(BOOL changed) {
        if (changed) [wself reloadData];
    }];
}

- (void)pullRefresh {
    __weak typeof(self) wself = self;
    // 先扫一遍 App（淘宝里关掉「自动拉取」就不会扫），再查轨迹
    [QKMTransit pullNow:^(__unused NSInteger added) {
        [QKMTransit refreshNow:^(NSInteger ok, NSInteger fail) {
            __strong typeof(wself) self = wself;
            if (!self) return;
            [self->_refresh endRefreshing];
            [self reloadData];
            if (ok == 0 && fail > 0) {
                UIAlertController *a = [UIAlertController alertControllerWithTitle:@"暂时查不到轨迹"
                    message:@"可能是运单号还没被快递公司收录，或者接口暂时限流。稍后再试，或点开卡片用浏览器看。"
                    preferredStyle:UIAlertControllerStyleAlert];
                [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:a animated:YES completion:nil];
            }
        }];
    }];
}

- (void)addWaybill {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"添加运单号"
        message:@"支持顺丰 / 圆通 / 中通 / 申通 / 韵达 / 极兔 / 京东 / 邮政 / EMS"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"例如 SF1234567890123";
        tf.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *num = a.textFields.firstObject.text ?: @"";
        if (num.length < 8) return;
        [QKMTransit addWaybill:num];
        [self reloadData];
        __weak typeof(self) wself = self;
        [QKMTransit refreshNow:^(NSInteger ok, __unused NSInteger fail) {
            [wself reloadData];
            if (ok == 0) {
                UIAlertController *e = [UIAlertController alertControllerWithTitle:@"没查到"
                    message:@"单号已保存，但暂时没有轨迹。确认单号是否正确，稍后下拉刷新再试。"
                    preferredStyle:UIAlertControllerStyleAlert];
                [e addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
                [wself presentViewController:e animated:YES completion:nil];
            }
        }];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark - 表格

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)_rows.count;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    QKMTransitRow *c = [t dequeueReusableCellWithIdentifier:@"qkmtransitrow"];
    if (!c) c = [[QKMTransitRow alloc] initWithStyle:UITableViewCellStyleDefault
                                     reuseIdentifier:@"qkmtransitrow"];
    if (ip.row < (NSInteger)_rows.count) [c configureWithTransit:_rows[ip.row]];
    return c;
}

/// 3.4.5：左滑 → 删除 / 更新轨迹，对所有快递单号都生效
- (UISwipeActionsConfiguration *)tableView:(UITableView *)t
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row < 0 || ip.row >= (NSInteger)_rows.count) return nil;
    NSString *num = _rows[ip.row][QKMTransitKeyNum] ?: @"";
    if (!num.length) return nil;
    __weak typeof(self) wself = self;

    UIContextualAction *del = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除"
        handler:^(__unused UIContextualAction *a, __unused UIView *v, void (^ok)(BOOL)) {
            [QKMTransit removeWaybill:num];
            __strong typeof(wself) self = wself;
            if (self) [self reloadData];
            ok(YES);
        }];
    del.backgroundColor = [UIColor systemRedColor];

    UIContextualAction *ref = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleNormal title:@"更新轨迹"
        handler:^(__unused UIContextualAction *a, __unused UIView *v, void (^ok)(BOOL)) {
            ok(YES);
            __strong typeof(wself) self = wself;
            if (self) [self refreshOneWaybill:num];
        }];
    ref.backgroundColor = [UIColor colorWithRed:0.12 green:0.55 blue:0.45 alpha:1.0];

    UISwipeActionsConfiguration *cfg =
        [UISwipeActionsConfiguration configurationWithActions:@[del, ref]];
    cfg.performsFirstActionWithFullSwipe = NO;
    return cfg;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row >= (NSInteger)_rows.count) return;
    NSDictionary *it = _rows[ip.row];
    NSString *num = it[QKMTransitKeyNum] ?: @"";
    NSArray *traces = it[QKMTransitKeyTraces];
    NSMutableString *body = [NSMutableString string];
    if ([traces isKindOfClass:[NSArray class]]) {
        NSInteger n = 0;
        for (NSDictionary *tr in traces) {
            if (n >= 8) break;
            NSString *tm = tr[@"time"] ?: @"";
            NSString *ctx = tr[@"context"] ?: @"";
            [body appendFormat:@"%@  %@\n", tm.length > 5 ? [tm substringFromIndex:5] : tm, ctx];
            n++;
        }
    }
    if (!body.length) body = [NSMutableString stringWithString:@"暂无轨迹"];
    NSString *from = it[QKMTransitKeyFrom] ?: @"";
    if (from.length) [body appendFormat:@"\n来源：%@", from];

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:
        [NSString stringWithFormat:@"%@ · %@", it[QKMTransitKeyComName] ?: @"快递",
                                   it[QKMTransitKeyStateText] ?: @"在途"]
        message:[NSString stringWithFormat:@"%@\n\n%@", num, body]
        preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"刷新这一单轨迹" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
        __weak typeof(self) wself = self;
        [QKMTransit refreshWaybill:num completion:^(__unused BOOL ok) {
            __strong typeof(wself) self = wself;
            if (self) [self reloadData];
        }];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"重新识别快递公司" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
        __weak typeof(self) wself = self;
        [QKMTransit reverifyWaybill:num completion:^(NSString *name) {
            __strong typeof(wself) self = wself;
            if (!self) return;
            [self reloadData];
            UIAlertController *tip = [UIAlertController alertControllerWithTitle:
                name.length ? [NSString stringWithFormat:@"已识别为 %@", name] : @"这次没认出来"
                message:name.length ? @"单号与快递公司已更新" : @"接口没给出结果，稍后再试"
                preferredStyle:UIAlertControllerStyleAlert];
            [tip addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:tip animated:YES completion:nil];
        }];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"复制运单号" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [UIPasteboard generalPasteboard].string = num;
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"浏览器看完整轨迹" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"https://m.kuaidi100.com/result.jsp?nu=%@", num]];
        if (u) [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"移除这个单号" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        [QKMTransit removeWaybill:num];
        [self reloadData];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.sourceView = self.view;
    [self presentViewController:ac animated:YES completion:nil];
}

@end
