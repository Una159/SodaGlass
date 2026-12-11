#import "SGPlaybackPromotion.h"
#import "SGPlaybackConfidence.h"
#import "SGPlaybackScene.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@implementation SGPlaybackPromotionResult
@end

static SGPlaybackCandidate *SGCandidateNamed(NSString *name) {
    for (SGPlaybackCandidate *c in SGPlaybackDiscoveryCandidates())
        if ([c.className isEqualToString:name]) return c;
    return nil;
}

static SGPlaybackPromotionResult *SGValidate(SGPlaybackConfidence *score) {
    SGPlaybackPromotionResult *r=[SGPlaybackPromotionResult new]; r.className=score.className;
    BOOL mini=score.miniPercent>score.fullPercent;
    r.roleName=mini?@"compact":@"full";
    SGPlaybackCandidate *c=SGCandidateNamed(score.className);
    Class cls=NSClassFromString(score.className);
    BOOL exists=cls!=Nil;
    BOOL viewClass=exists && [cls isSubclassOfClass:UIView.class];
    BOOL enough=score.adapterReady && c.confidence>=SGPlaybackCandidateConfidenceMedium && c.presentPasses>=4 && c.visibleSamples>=2;
    BOOL geometry=mini?(c.compactVotes>c.fullVotes):(c.fullVotes>c.compactVotes);
    NSUInteger spread=SGPlaybackSceneSpreadForClassName(score.className);
    NSUInteger sceneCount=SGPlaybackSceneCount();
    BOOL scene=mini?(sceneCount>=2 && spread>=2):(sceneCount>=2 && spread>=1 && spread<sceneCount);
    BOOL hierarchy=c.parentClassName.length && c.hierarchyPath.length;
    BOOL stable=c.presentPasses>=4 && c.windowSamples>=2 && c.visibilityTransitions<=MAX((NSUInteger)4,c.presentPasses);
    r.passed=exists && viewClass && enough && geometry && scene && hierarchy && stable;
    r.summary=[NSString stringWithFormat:@"class=%@ UIView=%@ confidence=%@ geometry=%@ scene=%lu/%lu hierarchy=%@ stable=%@",
        exists?@"yes":@"no",viewClass?@"yes":@"no",enough?@"yes":@"no",geometry?@"yes":@"no",
        (unsigned long)spread,(unsigned long)sceneCount,hierarchy?@"yes":@"no",stable?@"yes":@"no"];
    return r;
}

NSArray<SGPlaybackPromotionResult *> *SGPlaybackPromotionResults(void) {
    NSMutableArray *rows=[NSMutableArray array];
    for (SGPlaybackConfidence *score in SGPlaybackConfidenceRankings()) {
        if (!score.adapterReady) continue;
        [rows addObject:SGValidate(score)];
        if (rows.count>=8) break;
    }
    return rows;
}

NSString *SGPlaybackPromotionReport(void) {
    NSMutableArray *rows=[NSMutableArray array];
    for (SGPlaybackPromotionResult *r in SGPlaybackPromotionResults())
        [rows addObject:[NSString stringWithFormat:@"%@ -> %@ validation=%@ {%@}",
            r.className,r.roleName,r.passed?@"建议回填 Adapter":@"未通过",r.summary]];
    return [NSString stringWithFormat:@"===== PLAYBACK PROMOTION =====\n%@\n规则：Promotion 只给出建议；Adapter 映射仍必须显式提交，运行时不会自行提升候选。\n",
        rows.count?[rows componentsJoinedByString:@"\n"]:@"暂无通过 Confidence Gate 的候选"];
}
