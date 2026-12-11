#import "SGPlaybackPresentation.h"
#import "../../../SGTheme.h"
#import <objc/runtime.h>

static char SGPlaybackGlassKey;
static NSUInteger SGPresentationApplied;
static NSUInteger SGPresentationSkipped;

static UIVisualEffectView *SGGlassForHost(UIView *host) {
    UIVisualEffectView *glass=objc_getAssociatedObject(host,&SGPlaybackGlassKey);
    if (!glass) {
        UIBlurEffect *effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        glass=[[UIVisualEffectView alloc] initWithEffect:effect];
        glass.userInteractionEnabled=NO;
        glass.layer.cornerCurve=kCACornerCurveContinuous;
        objc_setAssociatedObject(host,&SGPlaybackGlassKey,glass,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return glass;
}

static void SGRemoveGlass(UIView *host) {
    UIVisualEffectView *glass=objc_getAssociatedObject(host,&SGPlaybackGlassKey);
    [glass removeFromSuperview];
    objc_setAssociatedObject(host,&SGPlaybackGlassKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SGApplyGlass(UIView *host, SGPlaybackHostRole role) {
    if (!host || (role!=SGPlaybackHostRoleCompact && role!=SGPlaybackHostRoleFull)) { SGPresentationSkipped++; return; }
    UIVisualEffectView *glass=SGGlassForHost(host);
    if (glass.superview!=host) {
        [host insertSubview:glass atIndex:0];
        SGPresentationApplied++;
    }
    glass.frame=host.bounds;
    glass.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    CGFloat radius=role==SGPlaybackHostRoleCompact?22.0:30.0;
    glass.layer.cornerRadius=MIN(radius,CGRectGetHeight(host.bounds)*0.5);
    glass.clipsToBounds=YES;
}

void SGPlaybackPresentationRefresh(void) {
    SGPlaybackStateRefresh();
    SGPlaybackStateSnapshot *state=SGPlaybackStateCurrent();
    for (UIView *host in SGNativePlaybackLiveHosts()) {
        SGPlaybackHostRole role=SGNativePlaybackRoleForHost(host);
        BOOL active=(host==state.compactHost || host==state.fullHost);
        if (active) SGApplyGlass(host,role); else SGRemoveGlass(host);
    }
}

void SGPlaybackPresentationReset(void) {
    for (UIView *host in SGNativePlaybackLiveHosts()) SGRemoveGlass(host);
}

NSString *SGPlaybackPresentationReport(void) {
    SGPlaybackStateSnapshot *state=SGPlaybackStateCurrent();
    return [NSString stringWithFormat:@"playbackPresentation compact=%@ full=%@ applied=%lu skipped=%lu",
        state.compactVisible?@"ready":@"waiting",state.fullVisible?@"ready":@"waiting",
        (unsigned long)SGPresentationApplied,(unsigned long)SGPresentationSkipped];
}
