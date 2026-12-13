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
    SGState.compactHost=nil; SGState.fullHost=nil;
    for (UIView *host in SGNativePlaybackLiveHosts()) {
        SGPlaybackHostRole role=SGNativePlaybackRoleForHost(host);
        if (role==SGPlaybackHostRoleCompact && SGVisible(host)) SGState.compactHost=host;
        else if (role==SGPlaybackHostRoleFull && SGVisible(host)) SGState.fullHost=host;
    }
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
