//
//  DIHolidayPillView.m
//  由 DateInfo.dylib 反编译重建
//
//  气泡顶部那枚「节日/纪念日」条：最多 4 条，两行两列。
//  items 里每个元素需要有 name / detail 两个字段（DIHolidayCountdown）。
//
//  ★ 0.9.360 改版：原来是一段裸文字 + 一条竖分隔线，挤在一起很丑。
//    现在每条都是一个独立的圆角小胶囊（chip）：淡底、细描边、名字次要色、
//    天数用等宽粗体强调。左右两列各自成一个 chip，不再画中间竖线。
//

#import "DIHolidayPillView.h"
#import "DIHolidayCountdown.h"

static NSString *const kDISuffixDays = @"天后";

@interface DIHolidayPillView ()
{
    NSMutableArray<UIView *> *_chips;   // 4 个圆角小胶囊
}
@end

@implementation DIHolidayPillView

@synthesize items = _items;
@synthesize leftLabels = _leftLabels;
@synthesize rightLabels = _rightLabels;
@synthesize centerDivider = _centerDivider;
@synthesize loading = _loading;

#pragma mark - initWithFrame:

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;

        NSMutableArray *left = [NSMutableArray arrayWithCapacity:2];
        NSMutableArray *right = [NSMutableArray arrayWithCapacity:2];
        NSMutableArray *chips = [NSMutableArray arrayWithCapacity:4];

        for (NSInteger i = 0; i < 2; i++) {
            for (NSInteger col = 0; col < 2; col++) {
                UIView *chip = [[UIView alloc] initWithFrame:CGRectZero];
                chip.userInteractionEnabled = NO;
                chip.layer.cornerRadius = 7.0;
                chip.layer.cornerCurve = kCACornerCurveContinuous;
                chip.layer.borderWidth = 0.5;
                [self addSubview:chip];
                [chips addObject:chip];

                UILabel *label = [self di_makeLabel];
                [chip addSubview:label];

                if (col == 0) {
                    [left addObject:label];
                } else {
                    [right addObject:label];
                }
            }
        }
        _leftLabels = left;
        _rightLabels = right;
        _chips = chips;

        // 兼容旧接口：不再画竖线，保留一个隐藏视图占位
        _centerDivider = [[UIView alloc] initWithFrame:CGRectZero];
        _centerDivider.userInteractionEnabled = NO;
        _centerDivider.hidden = YES;
        [self addSubview:_centerDivider];

        [self applyStyleForDark:NO];
        self.hidden = YES;
    }
    return self;
}

#pragma mark - applyStyleForDark:

- (void)applyStyleForDark:(BOOL)dark
{
    self.backgroundColor = [UIColor clearColor];

    UIColor *fill = dark ? [UIColor colorWithWhite:1.0 alpha:0.10]
                         : [UIColor colorWithWhite:0.0 alpha:0.055];
    UIColor *stroke = dark ? [UIColor colorWithWhite:1.0 alpha:0.09]
                           : [UIColor colorWithWhite:0.0 alpha:0.06];
    for (UIView *chip in _chips) {
        chip.backgroundColor = fill;
        chip.layer.borderColor = stroke.CGColor;
    }
}

#pragma mark - traitCollection

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    BOOL dark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    [self applyStyleForDark:dark];
    NSUInteger count = self.items.count;
    for (NSUInteger i = 0; i < count && i < _chips.count; i++) {
        UILabel *label = (i % 2 == 0) ? _leftLabels[i / 2] : _rightLabels[i / 2];
        label.attributedText = [self di_attributedTextForIndex:i];
    }
    [self setNeedsLayout];
}

#pragma mark - di_makeLabel

- (UILabel *)di_makeLabel
{
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.textAlignment = NSTextAlignmentCenter;
    label.backgroundColor = [UIColor clearColor];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.78;
    return label;
}

#pragma mark - setCountdowns:loading:

- (void)setCountdowns:(NSArray *)countdowns loading:(BOOL)loading
{
    self.items = countdowns.count ? [countdowns copy] : nil;
    self.loading = (self.items.count == 0) ? loading : NO;
    self.hidden = (self.items.count == 0) ? !self.loading : NO;

    NSUInteger count = self.loading ? 0 : self.items.count;

    for (NSUInteger i = 0; i < _chips.count; i++) {
        UIView *chip = _chips[i];
        UILabel *label = (i % 2 == 0) ? _leftLabels[i / 2] : _rightLabels[i / 2];
        chip.hidden = (i >= count);
        label.hidden = (i >= count);
        label.attributedText = (i < count) ? [self di_attributedTextForIndex:i] : nil;
    }

    if (self.loading) {
        UIView *chip = _chips.firstObject;
        UILabel *label = _leftLabels.firstObject;
        chip.hidden = NO;
        label.hidden = NO;
        label.attributedText = [[NSAttributedString alloc] initWithString:@"加载中…"
            attributes:@{
                NSFontAttributeName: [UIFont systemFontOfSize:9.5 weight:UIFontWeightRegular],
                NSForegroundColorAttributeName: [UIColor secondaryLabelColor],
            }];
    }
    [self setNeedsLayout];
}

#pragma mark - layoutSubviews

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds);

    if (self.loading) {
        UIView *chip = _chips.firstObject;
        chip.frame = CGRectMake(0.0, 1.0, w, 15.5);
        UILabel *label = _leftLabels.firstObject;
        label.frame = CGRectInset(chip.bounds, 7.0, 0.0);
        label.center = CGPointMake(CGRectGetMidX(chip.bounds), CGRectGetMidY(chip.bounds));
        return;
    }

    NSUInteger count = self.items.count;
    if (count == 0) {
        return;
    }

    CGFloat gap = 6.0;
    CGFloat halfW = floor((w - gap) * 0.5);
    for (NSUInteger i = 0; i < count && i < _chips.count; i++) {
        UIView *chip = _chips[i];
        UILabel *label = (i % 2 == 0) ? _leftLabels[i / 2] : _rightLabels[i / 2];
        NSUInteger row = i / 2;
        NSUInteger col = i % 2;
        CGFloat y = row * 17.0 + 1.0;
        CGFloat x = 0.0;
        CGFloat cw = w;

        if (count == 1) {
            x = 0.0;
            cw = w;
        } else {
            cw = halfW;
            x = (col == 0) ? 0.0 : (w - halfW);
        }
        chip.frame = CGRectMake(x, y, cw, 15.5);
        label.frame = CGRectMake(7.0, 0.0, MAX(0.0, cw - 14.0), 15.5);
    }
}

#pragma mark - di_attributedTextForIndex:

- (NSAttributedString *)di_attributedTextForIndex:(NSUInteger)index
{
    if (index >= self.items.count) {
        return nil;
    }
    DIHolidayCountdown *item = (DIHolidayCountdown *)self.items[index];

    UIFont *nameFont = [UIFont systemFontOfSize:9.5 weight:UIFontWeightMedium];
    UIFont *numFont = [UIFont monospacedDigitSystemFontOfSize:10.5 weight:UIFontWeightSemibold];
    UIFont *detailFont = [UIFont systemFontOfSize:9.5 weight:UIFontWeightRegular];
    UIColor *secondary = [UIColor secondaryLabelColor];
    UIColor *primary = [UIColor labelColor];

    NSMutableAttributedString *out = [[NSMutableAttributedString alloc] init];

    NSString *name = item.name;
    if (name.length) {
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:name
                                                                   attributes:@{
            NSFontAttributeName: nameFont,
            NSForegroundColorAttributeName: secondary,
        }]];
    }

    NSString *detail = item.detail;
    if (detail.length) {
        if ([detail hasSuffix:kDISuffixDays] && detail.length > kDISuffixDays.length) {
            // "3天后" -> 数字用等宽粗体，后缀用细体
            NSString *number = [detail substringToIndex:detail.length - kDISuffixDays.length];
            [out appendAttributedString:[[NSAttributedString alloc] initWithString:number
                                                                       attributes:@{
                NSFontAttributeName: numFont,
                NSForegroundColorAttributeName: primary,
            }]];
            [out appendAttributedString:[[NSAttributedString alloc] initWithString:kDISuffixDays
                                                                       attributes:@{
                NSFontAttributeName: detailFont,
                NSForegroundColorAttributeName: secondary,
            }]];
        } else {
            [out appendAttributedString:[[NSAttributedString alloc] initWithString:detail
                                                                       attributes:@{
                NSFontAttributeName: [UIFont systemFontOfSize:9.5 weight:UIFontWeightSemibold],
                NSForegroundColorAttributeName: primary,
            }]];
        }
    }
    return out;
}

@end
