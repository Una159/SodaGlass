#import "SGPlaybackState.h"

static SGPlaybackStateSnapshot *SGState;

@implementation SGPlaybackStateSnapshot
@end

static BOOL SGVisible(UIView *v) {
    UIWindow *window=v.window;
    if (!window || CGRectIsEmpty(v.bounds) || CGRectGetWidth(v.bounds)<=1 || CGRectGetHeight(v.bounds)<=1) return NO;
    for (UIView *ancestor=v; ancestor; ancestor=ancestor.superview)
        if (ancestor.hidden || ancestor.alpha<=0.05) return NO;
    CGRect frame=[v convertRect:v.bounds toView:window];
    return CGRectIntersectsRect(frame,window.bounds);
}

void SGPlaybackStateRefresh(void) {
    if (!SGState) SGState=[SGPlaybackStateSnapshot new];
    // A weak host set has no stable iteration order. Preserve the current visible
    // instance across refreshes rather than switching glass between duplicate hosts.
    UIView *previousCompact=SGState.compactHost;
    UIView *previousFull=SGState.fullHost;
    UIView *nextCompact=nil, *nextFull=nil;
    for (UIView *host in SGNativePlaybackLiveHosts()) {
        if (!SGVisible(host)) continue;
        SGPlaybackHostRole role=SGNativePlaybackRoleForHost(host);
        if (role==SGPlaybackHostRoleCompact && (!nextCompact || host==previousCompact))
            nextCompact=host;
        else if (role==SGPlaybackHostRoleFull && (!nextFull || host==previousFull))
            nextFull=host;
    }
    SGState.compactHost=nextCompact;
    SGState.fullHost=nextFull;
    SGState.compactVisible=SGVisible(SGState.compactHost);
    SGState.fullVisible=SGVisible(SGState.fullHost);
    SGState.timestamp=NSDate.date.timeIntervalSince1970;
}

SGPlaybackStateSnapshot *SGPlaybackStateCurrent(void) {
    if (!SGState) SGPlaybackStateRefresh();
    return SGState;
}

NSString *SGPlaybackStateReport(void) {
    SGPlaybackStateRefresh();
    return [NSString stringWithFormat:@"playbackState compact=%@ full=%@ compactClass=%@ fullClass=%@",
        SGState.compactVisible?@"visible":@"none",SGState.fullVisible?@"visible":@"none",
        SGState.compactHost?NSStringFromClass(SGState.compactHost.class):@"-",
        SGState.fullHost?NSStringFromClass(SGState.fullHost.class):@"-"];
}
