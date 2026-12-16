//
//  DIOverlayRootView.m
//  由 DateInfo.dylib 反编译重建
//

#import "DIOverlayRootView.h"
#import "DIOverlayWindow.h"
#import "DIBubbleView.h"

@implementation DIOverlayRootView

@synthesize overlay = _overlay;

#pragma mark - pointInside:withEvent:
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event
{
    DIOverlayWindow *ov = self.overlay;
    if (!ov) {
        return NO;
    }
    // 不开「气泡外穿透」时，整块覆盖层都要吃触摸
    if (!ov.passThroughOutsideBubble) {
        return YES;
    }
    DIBubbleView *bubble = (DIBubbleView *)ov.bubbleView;
    if (!bubble || bubble.hidden || bubble.alpha <= 0.01) {
        return NO;
    }
    CGPoint p = [self convertPoint:point toView:bubble];
    return [bubble pointInside:p withEvent:event];
}

#pragma mark - touchesEnded:withEvent:
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
    DIOverlayWindow *ov = self.overlay;
    if (!ov || ov.passThroughOutsideBubble) {
        return;
    }
    UITouch *touch = [touches anyObject];
    if (touch) {
        DIBubbleView *bubble = (DIBubbleView *)ov.bubbleView;
        // 点在气泡内部就交给气泡自己处理
        if (bubble && [touch.view isDescendantOfView:bubble]) {
            return;
        }
    }
    void (^onTapOutside)(void) = ov.onTapOutside;
    if (onTapOutside) {
        onTapOutside();
    }
}

#pragma mark - layoutSubviews
- (void)layoutSubviews
{
    [super layoutSubviews];
    void (^onLayout)(void) = self.overlay.onLayout;
    if (onLayout) {
        onLayout();
    }
}

@end
