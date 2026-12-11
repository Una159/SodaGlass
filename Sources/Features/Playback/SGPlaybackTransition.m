#import "SGPlaybackTransition.h"

static SGPlaybackTransitionPhase SGPhase=SGPlaybackTransitionPhaseIdle;
static SGPlaybackTransitionPhase SGStablePhase=SGPlaybackTransitionPhaseIdle;
static CFTimeInterval SGPhaseChangedAt=0;

static void SGSetPhase(SGPlaybackTransitionPhase phase) {
    if (SGPhase==phase) return;
    SGPhase=phase; SGPhaseChangedAt=CACurrentMediaTime();
}

void SGPlaybackTransitionRefresh(void) {
    SGPlaybackStateRefresh();
    SGPlaybackStateSnapshot *s=SGPlaybackStateCurrent();
    SGPlaybackTransitionPhase target=SGPlaybackTransitionPhaseIdle;
    if (s.fullVisible) target=SGPlaybackTransitionPhaseFull;
    else if (s.compactVisible) target=SGPlaybackTransitionPhaseCompact;

    if (target==SGStablePhase) { SGSetPhase(target); return; }
    if (SGStablePhase==SGPlaybackTransitionPhaseCompact && target==SGPlaybackTransitionPhaseFull)
        SGSetPhase(SGPlaybackTransitionPhaseExpanding);
    else if (SGStablePhase==SGPlaybackTransitionPhaseFull && target==SGPlaybackTransitionPhaseCompact)
        SGSetPhase(SGPlaybackTransitionPhaseCollapsing);
    else SGSetPhase(target);

    // State machine only records the transition now; it never fabricates host navigation.
    SGStablePhase=target;
}

SGPlaybackTransitionPhase SGPlaybackTransitionCurrentPhase(void) { return SGPhase; }

static NSString *SGPhaseName(SGPlaybackTransitionPhase p) {
    switch (p) {
        case SGPlaybackTransitionPhaseCompact:return @"compact";
        case SGPlaybackTransitionPhaseExpanding:return @"expanding";
        case SGPlaybackTransitionPhaseFull:return @"full";
        case SGPlaybackTransitionPhaseCollapsing:return @"collapsing";
        default:return @"idle";
    }
}

NSString *SGPlaybackTransitionReport(void) {
    return [NSString stringWithFormat:@"playbackTransition phase=%@ age=%.2fs",
        SGPhaseName(SGPhase),SGPhaseChangedAt?MAX(0,CACurrentMediaTime()-SGPhaseChangedAt):0];
}
