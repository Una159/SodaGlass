#import "SGPlaybackConfidence.h"
#import "SGPlaybackScene.h"
#import <math.h>

@implementation SGPlaybackConfidence
@end

static NSUInteger SGClampPercent(CGFloat v) { return (NSUInteger)MAX(0,MIN(100,lround(v))); }

static BOOL SGExcludedGenericPlayerCandidate(NSString *name) {
    NSString *s=name.lowercaseString;
    if (!s.length) return YES;
    // These are feature/page containers observed around playback UI, not generic
    // compact/full player hosts. Keep them in Discovery diagnostics, but never
    // let geometry/scene scoring promote them into adapter suggestions.
    return [s containsString:@"modeselect"] ||
           [s containsString:@"recommendpage"] ||
           [s containsString:@"songtab"] ||
           [s containsString:@"listenvideo"];
}

static SGPlaybackConfidence *SGScore(SGPlaybackCandidate *c) {
    SGPlaybackConfidence *r=[SGPlaybackConfidence new]; r.className=c.className;
    CGFloat passes=MAX((CGFloat)c.observationPasses,1.0);
    CGFloat coverage=MIN(1.0,(CGFloat)c.presentPasses/passes);
    CGFloat visibility=c.presentPasses?MIN(1.0,(CGFloat)MIN(c.visibleSamples,c.presentPasses)/(CGFloat)c.presentPasses):0;
    CGFloat voteTotal=MAX((CGFloat)(c.compactVotes+c.fullVotes),1.0);
    CGFloat compactGeometry=(CGFloat)c.compactVotes/voteTotal;
    CGFloat fullGeometry=(CGFloat)c.fullVotes/voteTotal;
    NSUInteger sceneCount=SGPlaybackSceneCount();
    NSUInteger spread=SGPlaybackSceneSpreadForClassName(c.className);
    CGFloat sceneBreadth=sceneCount?MIN(1.0,(CGFloat)spread/(CGFloat)sceneCount):0;
    CGFloat sceneExclusive=spread?1.0-sceneBreadth:0;
    CGFloat evidence=MIN(1.0,(CGFloat)c.presentPasses/6.0);

    // Mini: compact geometry + persistence + cross-scene presence.
    CGFloat mini=(compactGeometry*0.38 + coverage*0.20 + sceneBreadth*0.24 + visibility*0.10 + (c.interactive?0.08:0))*100.0*evidence;
    // Full: full geometry + scene concentration + visibility, with lower persistence weight.
    CGFloat full=(fullGeometry*0.42 + sceneExclusive*0.28 + visibility*0.15 + (1.0-coverage)*0.07 + (c.interactive?0.08:0))*100.0*evidence;
    r.miniPercent=SGClampPercent(mini); r.fullPercent=SGClampPercent(full);
    NSUInteger best=MAX(r.miniPercent,r.fullPercent);
    NSUInteger gap=(r.miniPercent>r.fullPercent)?r.miniPercent-r.fullPercent:r.fullPercent-r.miniPercent;
    r.adapterReady=(best>=80 && gap>=20 && c.confidence>=SGPlaybackCandidateConfidenceMedium && c.presentPasses>=4 && c.visibleSamples>=2 && spread>0);
    r.reason=[NSString stringWithFormat:@"samples=%lu presentPasses=%lu coverage=%.2f scenes=%lu/%lu geometry=%lu/%lu",
        (unsigned long)c.samples,(unsigned long)c.presentPasses,coverage,(unsigned long)spread,(unsigned long)sceneCount,
        (unsigned long)c.compactVotes,(unsigned long)c.fullVotes];
    return r;
}

NSArray<SGPlaybackConfidence *> *SGPlaybackConfidenceRankings(void) {
    NSMutableArray *rows=[NSMutableArray array];
    for (SGPlaybackCandidate *c in SGPlaybackDiscoveryCandidates()) {
        if (c.suggestedRole==SGPlaybackHostRoleLyrics || c.suggestedRole==SGPlaybackHostRoleComments) continue;
        if (SGExcludedGenericPlayerCandidate(c.className)) continue;
        [rows addObject:SGScore(c)];
    }
    [rows sortUsingComparator:^NSComparisonResult(SGPlaybackConfidence *a, SGPlaybackConfidence *b) {
        NSUInteger as=MAX(a.miniPercent,a.fullPercent), bs=MAX(b.miniPercent,b.fullPercent);
        if (as!=bs) return as>bs?NSOrderedAscending:NSOrderedDescending;
        return [a.className compare:b.className];
    }];
    return rows;
}

NSString *SGPlaybackConfidenceReport(void) {
    NSMutableArray *rows=[NSMutableArray array];
    for (SGPlaybackConfidence *r in SGPlaybackConfidenceRankings()) {
        [rows addObject:[NSString stringWithFormat:@"%@ Mini=%lu%% Full=%lu%% gate=%@ {%@}",
            r.className,(unsigned long)r.miniPercent,(unsigned long)r.fullPercent,
            r.adapterReady?@"可回填":@"继续观察",r.reason]];
        if (rows.count>=12) break;
    }
    return [NSString stringWithFormat:@"===== PLAYBACK CONFIDENCE =====\n%@\n规则：>=80%%、角色差>=20%%且样本/场景充足才提示可回填；该结果不会自动 Hook。\n",
        rows.count?[rows componentsJoinedByString:@"\n"]:@"暂无足够候选"];
}
