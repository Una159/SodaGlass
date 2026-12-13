#import "SGPlaybackDiscovery.h"
#import "../../Adapters/Soda22/SGSoda22Adapter.h"

@implementation SGPlaybackCandidate
@end

static NSMutableDictionary<NSString *,SGPlaybackCandidate *> *SGCandidates;
static dispatch_once_t SGDiscoveryOnce;
static NSUInteger SGObservationPass;

static void SGEnsureDiscovery(void) {
    dispatch_once(&SGDiscoveryOnce, ^{ SGCandidates=[NSMutableDictionary dictionary]; });
}

static BOOL SGListenVideoSpecificName(NSString *name) {
    NSString *s=name.lowercaseString;
    return [s containsString:@"listenvideo"];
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
    // Mode selectors, recommendation pages and song tabs are surrounding UI,
    // not generic compact/full playback hosts. Preserve diagnostic observations.
    if ([s containsString:@"modeselect"] || [s containsString:@"recommendpage"] ||
        [s containsString:@"songtab"] || [s containsString:@"listenvideo"])
        return SGPlaybackHostRoleUnknown;
    // Geometry is evidence only, never enough to activate a hook.
    CGFloat h=CGRectGetHeight(view.bounds), w=CGRectGetWidth(view.bounds);
    if (view.window && w>200 && h>=40 && h<=130) return SGPlaybackHostRoleCompact;
    // A UIWindow-level full-screen overlay/container is infrastructure, not a Full player host.
    // Keep it observable, but do not let geometry alone promote it as Full evidence.
    if (view.superview && [view.superview isKindOfClass:UIWindow.class]) return SGPlaybackHostRoleUnknown;
    if (view.window && w>250 && h>=300) return SGPlaybackHostRoleFull;
    return SGPlaybackHostRoleUnknown;
}

static SGPlaybackCandidateConfidence SGConfidence(UIView *view, SGPlaybackHostRole role) {
    NSString *name=NSStringFromClass(view.class);
    if (SGSodaSurfaceForClassName(name)==SGSodaSurfacePlayback) return SGPlaybackCandidateConfidenceHigh;
    if (role!=SGPlaybackHostRoleUnknown && SGInterestingPlaybackName(name)) return SGPlaybackCandidateConfidenceMedium;
    return SGPlaybackCandidateConfidenceLow;
}

static BOOL SGViewVisible(UIView *view) {
    return view.window && !view.hidden && view.alpha>0.05 && CGRectGetWidth(view.bounds)>1 && CGRectGetHeight(view.bounds)>1;
}

static NSString *SGHierarchyPath(UIView *view) {
    NSMutableArray *parts=[NSMutableArray array];
    UIView *node=view;
    for (NSUInteger i=0; node && i<6; i++,node=node.superview)
        [parts insertObject:NSStringFromClass(node.class) atIndex:0];
    return [parts componentsJoinedByString:@" > "];
}

static NSString *SGChildSummary(UIView *view) {
    NSMutableOrderedSet *names=[NSMutableOrderedSet orderedSet];
    for (UIView *child in view.subviews) {
        NSString *name=NSStringFromClass(child.class);
        if (name.length) [names addObject:name];
        if (names.count>=5) break;
    }
    return [names.array componentsJoinedByString:@","];
}

static void SGRecordView(UIView *view) {
    NSString *name=NSStringFromClass(view.class);
    SGPlaybackHostRole role=SGSuggestRole(view);
    BOOL listenVideoSpecific=SGListenVideoSpecificName(name);
    // Listen Video owns full-size playback surfaces, but they are not the generic Full player.
    // Keep them observable as playback components while excluding them from generic Full promotion.
    if (listenVideoSpecific && role==SGPlaybackHostRoleFull) role=SGPlaybackHostRoleUnknown;
    if (!SGInterestingPlaybackName(name) && SGSodaSurfaceForClassName(name)!=SGSodaSurfacePlayback) return;
    SGPlaybackCandidateConfidence confidence=SGConfidence(view,role);
    @synchronized (SGCandidates) {
        SGPlaybackCandidate *c=SGCandidates[name];
        CGFloat h=CGRectGetHeight(view.bounds);
        if (!c) {
            c=[SGPlaybackCandidate new]; c.className=name; c.suggestedRole=role;
            c.confidence=confidence; c.minHeight=h; c.maxHeight=h; c.observationPasses=SGObservationPass;
            SGCandidates[name]=c;
        }
        c.samples++;
        if (role==SGPlaybackHostRoleCompact) c.compactVotes++;
        else if (role==SGPlaybackHostRoleFull) c.fullVotes++;
        BOOL visible=SGViewVisible(view);
        if (c.lastSeenPass!=SGObservationPass) {
            c.presentPasses++;
            if (c.lastSeenPass && c.lastPassVisible!=visible) c.visibilityTransitions++;
            c.lastPassVisible=visible;
            c.lastSeenPass=SGObservationPass;
        }
        if (view.window) c.windowSamples++;
        if (visible) c.visibleSamples++;
        c.minHeight=MIN(c.minHeight,h); c.maxHeight=MAX(c.maxHeight,h);
        c.interactive |= view.userInteractionEnabled;
        c.parentClassName=view.superview?NSStringFromClass(view.superview.class):@"-";
        c.childClassSummary=SGChildSummary(view);
        c.hierarchyPath=SGHierarchyPath(view);
        c.lastWindowFrame=view.window?[view convertRect:view.bounds toView:view.window]:CGRectZero;
        if (confidence>c.confidence) c.confidence=confidence;
        if (c.suggestedRole!=SGPlaybackHostRoleLyrics && c.suggestedRole!=SGPlaybackHostRoleComments) {
            if (c.compactVotes>c.fullVotes) c.suggestedRole=SGPlaybackHostRoleCompact;
            else if (c.fullVotes>c.compactVotes) c.suggestedRole=SGPlaybackHostRoleFull;
            else if (role==SGPlaybackHostRoleLyrics || role==SGPlaybackHostRoleComments) c.suggestedRole=role;
            else c.suggestedRole=SGPlaybackHostRoleUnknown;
        }
    }
}

static void SGWalk(UIView *view, NSUInteger depth) {
    if (!view || depth>14) return;
    SGRecordView(view);
    for (UIView *child in view.subviews) SGWalk(child,depth+1);
}

void SGPlaybackDiscoveryObserveTree(UIView *root) {
    if (!root) return; SGEnsureDiscovery();
    @synchronized (SGCandidates) {
        SGObservationPass++;
        for (SGPlaybackCandidate *c in SGCandidates.allValues) c.observationPasses=SGObservationPass;
    }
    SGWalk(root,0);
    @synchronized (SGCandidates) {
        for (SGPlaybackCandidate *candidate in SGCandidates.allValues) {
            candidate.observationPasses=SGObservationPass;
            if (candidate.lastSeenPass!=SGObservationPass) {
                if (candidate.lastPassVisible) candidate.visibilityTransitions++;
                candidate.lastPassVisible=NO;
            }
        }
    }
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
    NSMutableArray<NSDictionary *> *miniRank=[NSMutableArray array];
    NSMutableArray<NSDictionary *> *fullRank=[NSMutableArray array];
    for (SGPlaybackCandidate *c in SGPlaybackDiscoveryCandidates()) {
        [rows addObject:[NSString stringWithFormat:@"%@ role=%@ confidence=%lu samples=%lu visible=%lu window=%lu h=%.0f..%.0f frame=%@ interactive=%@ parent=%@ children={%@} path={%@}",
            c.className,SGNativePlaybackRoleName(c.suggestedRole),(unsigned long)c.confidence,
            (unsigned long)c.samples,(unsigned long)c.visibleSamples,(unsigned long)c.windowSamples,
            c.minHeight,c.maxHeight,NSStringFromCGRect(c.lastWindowFrame),c.interactive?@"yes":@"no",
            c.parentClassName?:@"-",c.childClassSummary?:@"-",c.hierarchyPath?:@"-"]];
        CGFloat coverage=c.observationPasses?((CGFloat)c.presentPasses/(CGFloat)c.observationPasses):0;
        [rows addObject:[NSString stringWithFormat:@"  lifecycle passes=%lu/%lu coverage=%.2f transitions=%lu votes compact=%lu full=%lu",
            (unsigned long)c.presentPasses,(unsigned long)c.observationPasses,coverage,
            (unsigned long)c.visibilityTransitions,(unsigned long)c.compactVotes,(unsigned long)c.fullVotes]];
        NSInteger miniScore=(NSInteger)c.compactVotes*3+(NSInteger)c.visibleSamples+(c.interactive?2:0);
        NSInteger fullScore=(NSInteger)c.fullVotes*3+(NSInteger)c.visibleSamples+(c.interactive?1:0);
        if (c.compactVotes>0) [miniRank addObject:@{@"name":c.className,@"score":@(miniScore)}];
        if (c.fullVotes>0) [fullRank addObject:@{@"name":c.className,@"score":@(fullScore)}];
        if ((c.suggestedRole==SGPlaybackHostRoleCompact || c.suggestedRole==SGPlaybackHostRoleFull) &&
            c.confidence>=SGPlaybackCandidateConfidenceMedium && c.samples>=2 && c.visibleSamples>=1)
            [promotable addObject:[NSString stringWithFormat:@"%@ -> %@",c.className,SGNativePlaybackRoleName(c.suggestedRole)]];
        if (rows.count>=24) break;
    }
    NSComparator ranker=^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [b[@"score"] compare:a[@"score"]]; };
    [miniRank sortUsingComparator:ranker]; [fullRank sortUsingComparator:ranker];
    NSMutableArray *miniText=[NSMutableArray array], *fullText=[NSMutableArray array];
    for (NSDictionary *x in miniRank) [miniText addObject:[NSString stringWithFormat:@"%@:%@",x[@"name"],x[@"score"]]];
    for (NSDictionary *x in fullRank) [fullText addObject:[NSString stringWithFormat:@"%@:%@",x[@"name"],x[@"score"]]];
    return [NSString stringWithFormat:@"===== PLAYBACK DISCOVERY =====\n%@\nMini评分=%@\nFull评分=%@\n回填候选=%@\n说明：评分只用于跨页面差分取证；仍需真机页面切换或二进制语义确认，Discovery 永不自动升级为 Hook。\n",
        rows.count?[rows componentsJoinedByString:@"\n"]:@"暂无候选",
        miniText.count?[miniText componentsJoinedByString:@", "]:@"暂无",
        fullText.count?[fullText componentsJoinedByString:@", "]:@"暂无",
        promotable.count?[promotable componentsJoinedByString:@", "]:@"暂无"];
}
