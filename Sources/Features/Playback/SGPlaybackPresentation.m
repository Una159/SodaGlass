#import "SGPlaybackPresentation.h"
#import "../../../SGTheme.h"
#import "SGPlaybackGlassRenderer.h"
#import "SGPlaybackTransition.h"
#import "SGPlaybackContentAdapter.h"
#import <objc/runtime.h>

static char SGPlaybackGlassKey;
static NSUInteger SGPresentationApplied;
static NSUInteger SGPresentationSkipped;

static UIView *SGGlassForHost(UIView *host, SGPlaybackHostRole role) {
    UIView *glass=objc_getAssociatedObject(host,&SGPlaybackGlassKey);
    if (!glass) {
        glass=SGPlaybackGlassCreate(role);
        objc_setAssociatedObject(host,&SGPlaybackGlassKey,glass,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return glass;
}

static void SGRemoveGlass(UIView *host) {
    if (!host) return;
    UIView *glass=objc_getAssociatedObject(host,&SGPlaybackGlassKey);
    // Unadapted hosts have no plugin-owned presentation to restore.
    // Avoid repeatedly walking native subviews for inactive lyric/comment hosts.
    if (!glass) return;
    SGPlaybackContentRestore(host);
    SGPlaybackGlassRestoreHost(host);
    [glass removeFromSuperview];
    objc_setAssociatedObject(host,&SGPlaybackGlassKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SGApplyGlass(UIView *host, SGPlaybackHostRole role) {
    if (!host || (role!=SGPlaybackHostRoleCompact && role!=SGPlaybackHostRoleFull)) { SGPresentationSkipped++; return; }
    UIView *glass=SGGlassForHost(host,role);
    // The confirmed mini-player BlurView is nested inside two UIKit wrappers.
    // Keep our glass in the same background container, never above the song
    // information or playback controls at the host level.
    UIView *nativeBlur=nil;
    if (role==SGPlaybackHostRoleCompact) {
        for (UIView *outer in host.subviews) {
            for (UIView *middle in outer.subviews) {
                for (UIView *child in middle.subviews) {
                    if ([NSStringFromClass(child.class) isEqualToString:@"_TtCC15BNPlayInterface19BNPlayIndicatorView8BlurView"]) {
                        nativeBlur=child;
                        break;
                    }
                }
                if (nativeBlur) break;
            }
            if (nativeBlur) break;
        }
    }
    UIView *container=nativeBlur.superview ?: host;
    BOOL attached=(glass.superview==container);
    if (nativeBlur) {
        NSUInteger blurIndex=[container.subviews indexOfObjectIdenticalTo:nativeBlur];
        NSUInteger glassIndex=attached?[container.subviews indexOfObjectIdenticalTo:glass]:NSNotFound;
        if (!attached || glassIndex<=blurIndex) [container insertSubview:glass aboveSubview:nativeBlur];
    } else if (!attached) {
        [container insertSubview:glass atIndex:0];
    }
    if (!attached) SGPresentationApplied++;
    SGPlaybackTransitionPhase phase=SGPlaybackTransitionCurrentPhase();
    BOOL morphing=(phase==SGPlaybackTransitionPhaseExpanding || phase==SGPlaybackTransitionPhaseCollapsing);
    SGPlaybackGlassUpdateAnimated(glass,host,role,morphing);
    SGPlaybackContentAdapt(host,role);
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

static BOOL SGGlassActuallyVisible(UIView *glass, UIView *host) {
    if (!glass || !host || !glass.superview || !host.window) return NO;
    if (CGRectGetWidth(glass.bounds)<=1 || CGRectGetHeight(glass.bounds)<=1) return NO;
    for (UIView *node=glass; node; node=node.superview)
        if (node.hidden || node.alpha<=0.05) return NO;
    CGRect frame=[glass convertRect:glass.bounds toView:host.window];
    return CGRectIntersectsRect(frame,host.window.bounds);
}

NSString *SGPlaybackPresentationReport(void) {
    SGPlaybackStateSnapshot *state=SGPlaybackStateCurrent();
    UIView *compactGlass=state.compactHost?objc_getAssociatedObject(state.compactHost,&SGPlaybackGlassKey):nil;
    UIView *fullGlass=state.fullHost?objc_getAssociatedObject(state.fullHost,&SGPlaybackGlassKey):nil;
    BOOL compactApplied=state.compactVisible && compactGlass && [compactGlass isDescendantOfView:state.compactHost];
    BOOL fullApplied=state.fullVisible && fullGlass && [fullGlass isDescendantOfView:state.fullHost];
    BOOL compactVisibleGlass=compactApplied && SGGlassActuallyVisible(compactGlass,state.compactHost);
    BOOL fullVisibleGlass=fullApplied && SGGlassActuallyVisible(fullGlass,state.fullHost);
    BOOL compactEffectActive=compactVisibleGlass && [compactGlass isKindOfClass:UIVisualEffectView.class] &&
        ((UIVisualEffectView *)compactGlass).effect!=nil;
    BOOL fullEffectActive=fullVisibleGlass && [fullGlass isKindOfClass:UIVisualEffectView.class] &&
        ((UIVisualEffectView *)fullGlass).effect!=nil;
    NSString *compactBackend=compactEffectActive?(SGPlaybackGlassBackendForView(compactGlass)==SGPlaybackGlassBackendNative?@"native":@"material"):@"none";
    NSString *fullBackend=fullEffectActive?(SGPlaybackGlassBackendForView(fullGlass)==SGPlaybackGlassBackendNative?@"native":@"material"):@"none";
    return [NSString stringWithFormat:@"playbackPresentation compact=%@ full=%@ compactGlass=%@ fullGlass=%@ compactGlassVisible=%@ fullGlassVisible=%@ compactEffect=%@ fullEffect=%@ compactBackend=%@ fullBackend=%@ applied=%lu skipped=%lu note=backend-not-visual-acceptance",
        state.compactVisible?@"ready":@"waiting",state.fullVisible?@"ready":@"waiting",
        compactApplied?@"attached":@"not-attached",fullApplied?@"attached":@"not-attached",
        compactVisibleGlass?@"yes":@"no",fullVisibleGlass?@"yes":@"no",
        compactEffectActive?@"active":@"inactive",fullEffectActive?@"active":@"inactive",
        compactBackend,fullBackend,
        (unsigned long)SGPresentationApplied,(unsigned long)SGPresentationSkipped];
}
