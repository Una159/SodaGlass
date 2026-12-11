#import <Foundation/Foundation.h>
#import "SGPlaybackState.h"

typedef NS_ENUM(NSUInteger, SGPlaybackTransitionPhase) {
    SGPlaybackTransitionPhaseIdle = 0,
    SGPlaybackTransitionPhaseCompact,
    SGPlaybackTransitionPhaseExpanding,
    SGPlaybackTransitionPhaseFull,
    SGPlaybackTransitionPhaseCollapsing
};

FOUNDATION_EXPORT void SGPlaybackTransitionRefresh(void);
FOUNDATION_EXPORT SGPlaybackTransitionPhase SGPlaybackTransitionCurrentPhase(void);
FOUNDATION_EXPORT NSString *SGPlaybackTransitionReport(void);
