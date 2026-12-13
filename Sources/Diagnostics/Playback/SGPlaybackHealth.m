#import "SGPlaybackHealth.h"
#import "../../Native/Playback/SGNativePlayback.h"
#import "../../Features/Playback/SGPlaybackState.h"
#import "../../Features/Chrome/SGChromeCoordinator.h"
#import "../../Adapters/Soda22/SGSoda22Adapter.h"

static NSUInteger SGHealthPasses, SGHealthy, SGWarnings, SGHostDrops;
static NSUInteger SGPreviousPlaybackHosts;
static NSUInteger SGLastCompactHosts, SGLastFullHosts, SGPassesWithPlaybackHosts;
static NSString *SGLastWarning=@"none";

static BOOL SGHealthVisibleInWindow(UIView *view, UIWindow *window) {
    if (!view || !window || view.window!=window) return NO;
    if (CGRectIsEmpty(view.bounds) || CGRectGetWidth(view.bounds)<=1 || CGRectGetHeight(view.bounds)<=1) return NO;
    for (UIView *ancestor=view; ancestor; ancestor=ancestor.superview)
        if (ancestor.hidden || ancestor.alpha<=0.05) return NO;
    CGRect frame=[view convertRect:view.bounds toView:window];
    return CGRectIntersectsRect(frame,window.bounds);
}


void SGPlaybackHealthObserve(UIWindow *window) {
    if (!window) return; SGHealthPasses++;
    NSArray<UIView *> *hosts=SGNativePlaybackLiveHosts();
    NSUInteger compact=0, full=0;
    for (UIView *host in hosts) {
        if (!SGHealthVisibleInWindow(host,window)) continue;
        SGPlaybackHostRole role=SGNativePlaybackRoleForHost(host);
        if (role==SGPlaybackHostRoleCompact) compact++;
        else if (role==SGPlaybackHostRoleFull) full++;
    }
    // Ignore lyrics/comments/unknown views: their list reuse is not a player-host drop.
    NSUInteger playbackHosts=compact+full;
    SGLastCompactHosts=compact;
    SGLastFullHosts=full;
    if (playbackHosts>0) SGPassesWithPlaybackHosts++;
    if (SGPreviousPlaybackHosts>0 && playbackHosts==0) SGHostDrops++;
    SGPreviousPlaybackHosts=playbackHosts;
    SGChromeGeometry g=SGChromeCoordinatorGeometry();
    NSMutableArray *issues=[NSMutableArray array];
    if (compact>1) [issues addObject:@"multiple-visible-compact-hosts"];
    if (full>1) [issues addObject:@"multiple-visible-full-hosts"];
    if (compact && full && g.mode==SGChromeCoordinationModeIdle) [issues addObject:@"state-chrome-desync"];
    if (g.overlap && g.mode==SGChromeCoordinationModeCompactPlayer) [issues addObject:@"compact-tab-overlap"];
    if (issues.count) { SGWarnings++; SGLastWarning=[issues componentsJoinedByString:@","]; }
    else { SGHealthy++; SGLastWarning=@"none"; }
}

NSString *SGPlaybackHealthReport(void) {
    return [NSString stringWithFormat:@"playbackHealth passes=%lu healthy=%lu warnings=%lu hostDrops=%lu last=%@ hostVisibility=%@ compactVisible=%lu fullVisible=%lu passesWithHosts=%lu/%lu note=health-is-not-adaptation",
        (unsigned long)SGHealthPasses,(unsigned long)SGHealthy,(unsigned long)SGWarnings,(unsigned long)SGHostDrops,SGLastWarning,
        (SGLastCompactHosts+SGLastFullHosts)>0?@"observed":@"not-observed",
        (unsigned long)SGLastCompactHosts,(unsigned long)SGLastFullHosts,
        (unsigned long)SGPassesWithPlaybackHosts,(unsigned long)SGHealthPasses];
}
