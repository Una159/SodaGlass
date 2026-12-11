#import "SGPlaybackDiscovery.h"
#import "../../Adapters/Soda22/SGSoda22Adapter.h"

@implementation SGPlaybackCandidate
@end

static NSMutableDictionary<NSString *,SGPlaybackCandidate *> *SGCandidates;
static dispatch_once_t SGDiscoveryOnce;

static void SGEnsureDiscovery(void) {
    dispatch_once(&SGDiscoveryOnce, ^{ SGCandidates=[NSMutableDictionary dictionary]; });
}

static BOOL SGInterestingPlaybackName(NSString *name) {
    NSString *s=name.lowercaseString;
    if (!s.length) return NO;
    return [s containsString:@"play"] || [s containsString:@"player"] ||
           [s containsString:@"mini"] || [s containsString:@"song"] ||
           [s containsString:@"track"] || [s containsString:@"now"] ||
           [s containsString:@"music"] || [s containsString:@"lyric"];
}

static SGPlaybackHostRole SGSuggestRole(UIView *view) {
    NSString *s=NSStringFromClass(view.class).lowercaseString;
    if ([s containsString:@"lyric"]) return SGPlaybackHostRoleLyrics;
    if ([s containsString:@"comment"]) return SGPlaybackHostRoleComments;
    // Geometry is evidence only, never enough to activate a hook.
    CGFloat h=CGRectGetHeight(view.bounds), w=CGRectGetWidth(view.bounds);
    if (view.window && w>200 && h>=40 && h<=130) return SGPlaybackHostRoleCompact;
    if (view.window && w>250 && h>=300) return SGPlaybackHostRoleFull;
    return SGPlaybackHostRoleUnknown;
}

static SGPlaybackCandidateConfidence SGConfidence(UIView *view, SGPlaybackHostRole role) {
    NSString *name=NSStringFromClass(view.class);
    if (SGSodaSurfaceForClassName(name)==SGSodaSurfacePlayback) return SGPlaybackCandidateConfidenceHigh;
    if (role!=SGPlaybackHostRoleUnknown && SGInterestingPlaybackName(name)) return SGPlaybackCandidateConfidenceMedium;
    return SGPlaybackCandidateConfidenceLow;
}

static void SGRecordView(UIView *view) {
    NSString *name=NSStringFromClass(view.class);
    SGPlaybackHostRole role=SGSuggestRole(view);
    if (!SGInterestingPlaybackName(name) && SGSodaSurfaceForClassName(name)!=SGSodaSurfacePlayback) return;
    SGPlaybackCandidateConfidence confidence=SGConfidence(view,role);
    @synchronized (SGCandidates) {
        SGPlaybackCandidate *c=SGCandidates[name];
        CGFloat h=CGRectGetHeight(view.bounds);
        if (!c) {
            c=[SGPlaybackCandidate new]; c.className=name; c.suggestedRole=role;
            c.confidence=confidence; c.minHeight=h; c.maxHeight=h;
            SGCandidates[name]=c;
        }
        c.samples++;
        c.minHeight=MIN(c.minHeight,h); c.maxHeight=MAX(c.maxHeight,h);
        c.interactive |= view.userInteractionEnabled;
        if (confidence>c.confidence) c.confidence=confidence;
        if (c.suggestedRole==SGPlaybackHostRoleUnknown && role!=SGPlaybackHostRoleUnknown) c.suggestedRole=role;
    }
}

static void SGWalk(UIView *view, NSUInteger depth) {
    if (!view || depth>14) return;
    SGRecordView(view);
    for (UIView *child in view.subviews) SGWalk(child,depth+1);
}

void SGPlaybackDiscoveryObserveTree(UIView *root) {
    if (!root) return; SGEnsureDiscovery(); SGWalk(root,0);
}

NSArray<SGPlaybackCandidate *> *SGPlaybackDiscoveryCandidates(void) {
    SGEnsureDiscovery();
    @synchronized (SGCandidates) {
        return [SGCandidates.allValues sortedArrayUsingComparator:^NSComparisonResult(SGPlaybackCandidate *a, SGPlaybackCandidate *b) {
            if (a.confidence!=b.confidence) return a.confidence>b.confidence?NSOrderedAscending:NSOrderedDescending;
            if (a.samples!=b.samples) return a.samples>b.samples?NSOrderedAscending:NSOrderedDescending;
            return [a.className compare:b.className];
        }];
    }
}

NSString *SGPlaybackDiscoveryReport(void) {
    NSMutableArray *rows=[NSMutableArray array];
    NSMutableArray *promotable=[NSMutableArray array];
    for (SGPlaybackCandidate *c in SGPlaybackDiscoveryCandidates()) {
        [rows addObject:[NSString stringWithFormat:@"%@ role=%@ confidence=%lu samples=%lu h=%.0f..%.0f interactive=%@",
            c.className,SGNativePlaybackRoleName(c.suggestedRole),(unsigned long)c.confidence,
            (unsigned long)c.samples,c.minHeight,c.maxHeight,c.interactive?@"yes":@"no"]];
        if ((c.suggestedRole==SGPlaybackHostRoleCompact || c.suggestedRole==SGPlaybackHostRoleFull) &&
            c.confidence>=SGPlaybackCandidateConfidenceMedium && c.samples>=2)
            [promotable addObject:[NSString stringWithFormat:@"%@ -> %@",c.className,SGNativePlaybackRoleName(c.suggestedRole)]];
        if (rows.count>=24) break;
    }
    return [NSString stringWithFormat:@"===== PLAYBACK DISCOVERY =====\n%@\n回填候选=%@\n说明：回填候选仍需真机页面切换或二进制语义确认；Discovery 永不自动升级为 Hook。\n",
        rows.count?[rows componentsJoinedByString:@"\n"]:@"暂无候选",
        promotable.count?[promotable componentsJoinedByString:@", "]:@"暂无"];
}
