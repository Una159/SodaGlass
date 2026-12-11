#import "SGChromeLayout.h"
#import "SGChromeCoordinator.h"
#import "../Playback/SGPlaybackState.h"
#import "../../Adapters/Soda22/SGSoda22Adapter.h"
#import <objc/runtime.h>

static char SGChromeOriginalTransformKey;
static __weak UIView *SGAppliedHost;
static NSUInteger SGApplyPasses, SGApplied, SGRestored, SGRejected;
static CGFloat SGCurrentLift;

static BOOL SGCanOwnGeometry(UIView *host, UIWindow *window, CGFloat lift) {
    if (!host || host.window!=window || !SGSodaIsConfirmedPlaybackContainerClass(NSStringFromClass(host.class))) return NO;
    if (lift<=0.5 || lift>48.0) return NO;
    if (!host.superview || CGRectGetWidth(host.bounds)<120 || CGRectGetHeight(host.bounds)<32 || CGRectGetHeight(host.bounds)>160) return NO;
    return YES;
}

void SGChromeLayoutRestore(void) {
    UIView *host=SGAppliedHost;
    if (!host) { SGCurrentLift=0; return; }
    NSValue *saved=objc_getAssociatedObject(host,&SGChromeOriginalTransformKey);
    if (saved) host.transform=saved.CGAffineTransformValue;
    objc_setAssociatedObject(host,&SGChromeOriginalTransformKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGAppliedHost=nil; SGCurrentLift=0; SGRestored++;
}

void SGChromeLayoutApply(UIWindow *window, CGFloat recommendedLift) {
    SGApplyPasses++;
    SGPlaybackStateSnapshot *state=SGPlaybackStateCurrent();
    UIView *host=state.compactVisible?state.compactHost:nil;
    if (!SGCanOwnGeometry(host,window,recommendedLift)) {
        if (SGAppliedHost && SGAppliedHost!=host) SGChromeLayoutRestore();
        SGRejected++; return;
    }
    if (SGAppliedHost && SGAppliedHost!=host) SGChromeLayoutRestore();
    if (!objc_getAssociatedObject(host,&SGChromeOriginalTransformKey))
        objc_setAssociatedObject(host,&SGChromeOriginalTransformKey,[NSValue valueWithCGAffineTransform:host.transform],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGAffineTransform base=[objc_getAssociatedObject(host,&SGChromeOriginalTransformKey) CGAffineTransformValue];
    CGAffineTransform target=CGAffineTransformTranslate(base,0,-recommendedLift);
    BOOL animate=!UIAccessibilityIsReduceMotionEnabled() && host.window;
    void (^changes)(void)=^{ host.transform=target; };
    if (animate) [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction animations:changes completion:nil];
    else changes();
    SGAppliedHost=host; SGCurrentLift=recommendedLift; SGApplied++;
}

NSString *SGChromeLayoutReport(void) {
    return [NSString stringWithFormat:@"chromeLayout applied=%lu restored=%lu rejected=%lu passes=%lu currentLift=%.1f host=%@ safety=exact-adapter-only",
        (unsigned long)SGApplied,(unsigned long)SGRestored,(unsigned long)SGRejected,(unsigned long)SGApplyPasses,SGCurrentLift,
        SGAppliedHost?NSStringFromClass(SGAppliedHost.class):@"-"];
}
