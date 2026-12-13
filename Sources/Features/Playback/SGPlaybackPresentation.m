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
    if (glass.superview!=host) {
        [host insertSubview:glass atIndex:0];
        SGPresentationApplied++;
    }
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

NSString *SGPlaybackPresentationReport(void) {
    SGPlaybackStateSnapshot *state=SGPlaybackStateCurrent();
    UIView *compactGlass=state.compactHost?objc_getAssociatedObject(state.compactHost,&SGPlaybackGlassKey):nil;
    UIView *fullGlass=state.fullHost?objc_getAssociatedObject(state.fullHost,&SGPlaybackGlassKey):nil;
    BOOL compactApplied=state.compactVisible && compactGlass && compactGlass.superview==state.compactHost;
    BOOL fullApplied=state.fullVisible && fullGlass && fullGlass.superview==state.fullHost;
    BOOL compactVisibleGlass=compactApplied && !compactGlass.hidden && compactGlass.alpha>0.05 &&
        CGRectGetWidth(compactGlass.bounds)>1 && CGRectGetHeight(compactGlass.bounds)>1;
    BOOL fullVisibleGlass=fullApplied && !fullGlass.hidden && fullGlass.alpha>0.05 &&
        CGRectGetWidth(fullGlass.bounds)>1 && CGRectGetHeight(fullGlass.bounds)>1;
    return [NSString stringWithFormat:@"playbackPresentation compact=%@ full=%@ compactGlass=%@ fullGlass=%@ compactGlassVisible=%@ fullGlassVisible=%@ applied=%lu skipped=%lu note=attachment-and-visibility-not-visual-acceptance",
        state.compactVisible?@"ready":@"waiting",state.fullVisible?@"ready":@"waiting",
        compactApplied?@"attached":@"not-attached",fullApplied?@"attached":@"not-attached",
        compactVisibleGlass?@"yes":@"no",fullVisibleGlass?@"yes":@"no",
        (unsigned long)SGPresentationApplied,(unsigned long)SGPresentationSkipped];
}
