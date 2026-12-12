#import "SGPlaybackScene.h"
#import "SGPlaybackDiscovery.h"

static NSMutableDictionary<NSString *,NSMutableDictionary<NSString *,NSNumber *> *> *SGSceneClasses;
static NSMutableDictionary<NSString *,NSNumber *> *SGSceneVisits;
static NSSet<NSString *> *SGPreviousVisibleClasses;
static NSString *SGPreviousScene;
static NSMutableDictionary<NSString *,NSNumber *> *SGFullEntryEvidence;
static NSMutableDictionary<NSString *,NSNumber *> *SGFullExitEvidence;

static UIViewController *SGTopController(UIViewController *vc) {
    while (vc) {
        if (vc.presentedViewController) { vc=vc.presentedViewController; continue; }
        if ([vc isKindOfClass:UINavigationController.class]) { vc=((UINavigationController *)vc).visibleViewController; continue; }
        if ([vc isKindOfClass:UITabBarController.class]) { vc=((UITabBarController *)vc).selectedViewController; continue; }
        break;
    }
    return vc;
}

static NSString *SGSceneKey(UIWindow *window) {
    UIViewController *top=SGTopController(window.rootViewController);
    return top ? NSStringFromClass(top.class) : @"<no-controller>";
}

void SGPlaybackSceneCapture(UIWindow *window) {
    if (!window) return;
    if (!SGSceneClasses) { SGSceneClasses=[NSMutableDictionary dictionary]; SGSceneVisits=[NSMutableDictionary dictionary]; }
    NSString *scene=SGSceneKey(window);
    // Settings surfaces contain the persistent mini player but are not playback scenes.
    // Excluding them keeps Full-player scene concentration meaningful.
    NSString *lower=scene.lowercaseString;
    if ([lower containsString:@"sgsettings"] || [lower containsString:@"settingviewcontroller"]) return;
    SGSceneVisits[scene]=@([SGSceneVisits[scene] unsignedIntegerValue]+1);

    NSMutableSet<NSString *> *visibleNow=[NSMutableSet set];
    for (SGPlaybackCandidate *candidate in SGPlaybackDiscoveryCandidates())
        if (candidate.lastSeenPass==candidate.observationPasses && candidate.lastPassVisible)
            [visibleNow addObject:candidate.className];

    if (!SGFullEntryEvidence) { SGFullEntryEvidence=[NSMutableDictionary dictionary]; SGFullExitEvidence=[NSMutableDictionary dictionary]; }
    if (SGPreviousVisibleClasses && SGPreviousScene && ![SGPreviousScene isEqualToString:scene]) {
        NSMutableSet *entered=[visibleNow mutableCopy]; [entered minusSet:SGPreviousVisibleClasses];
        NSMutableSet *exited=[SGPreviousVisibleClasses mutableCopy]; [exited minusSet:visibleNow];
        for (NSString *name in entered)
            SGFullEntryEvidence[name]=@([SGFullEntryEvidence[name] unsignedIntegerValue]+1);
        for (NSString *name in exited)
            SGFullExitEvidence[name]=@([SGFullExitEvidence[name] unsignedIntegerValue]+1);
    }
    SGPreviousVisibleClasses=[visibleNow copy]; SGPreviousScene=[scene copy];

    NSMutableDictionary *counts=SGSceneClasses[scene];
    if (!counts) { counts=[NSMutableDictionary dictionary]; SGSceneClasses[scene]=counts; }
    for (SGPlaybackCandidate *c in SGPlaybackDiscoveryCandidates()) {
        if (c.lastSeenPass!=c.observationPasses || !c.lastPassVisible) continue;
        counts[c.className]=@([counts[c.className] unsignedIntegerValue]+1);
    }
}

NSString *SGPlaybackSceneReport(void) {
    if (!SGSceneClasses.count) return @"===== PLAYBACK SCENES =====\n暂无场景快照\n";
    NSMutableArray *rows=[NSMutableArray array];
    NSArray *scenes=[SGSceneClasses.allKeys sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *scene in scenes) {
        NSDictionary *classes=SGSceneClasses[scene];
        NSArray *sorted=[classes keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
            return [b compare:a];
        }];
        NSMutableArray *top=[NSMutableArray array];
        for (NSString *name in sorted) {
            [top addObject:[NSString stringWithFormat:@"%@=%@",name,classes[name]]];
            if (top.count>=8) break;
        }
        [rows addObject:[NSString stringWithFormat:@"%@ visits=%@ visiblePlayback={%@}",
            scene,SGSceneVisits[scene],[top componentsJoinedByString:@", "]]];
    }
    // A class concentrated in one controller scene is stronger full-player evidence;
    // a class shared across several tab/root scenes is stronger compact-player evidence.
    NSMutableDictionary<NSString *,NSNumber *> *spread=[NSMutableDictionary dictionary];
    for (NSString *scene in scenes)
        for (NSString *name in SGSceneClasses[scene])
            spread[name]=@([spread[name] unsignedIntegerValue]+1);
    NSMutableArray *shared=[NSMutableArray array], *exclusive=[NSMutableArray array];
    for (NSString *name in spread) {
        NSUInteger n=[spread[name] unsignedIntegerValue];
        if (n>=2) [shared addObject:[NSString stringWithFormat:@"%@:%lu scenes",name,(unsigned long)n]];
        else [exclusive addObject:name];
    }
    NSMutableArray *transitionEvidence=[NSMutableArray array];
    NSMutableSet *transitionNames=[NSMutableSet setWithArray:SGFullEntryEvidence.allKeys];
    [transitionNames addObjectsFromArray:SGFullExitEvidence.allKeys];
    for (NSString *name in transitionNames) {
        NSUInteger entered=[SGFullEntryEvidence[name] unsignedIntegerValue];
        NSUInteger exited=[SGFullExitEvidence[name] unsignedIntegerValue];
        if (entered || exited)
            [transitionEvidence addObject:[NSString stringWithFormat:@"%@ +%lu/-%lu",name,(unsigned long)entered,(unsigned long)exited]];
    }
    [transitionEvidence sortUsingSelector:@selector(compare:)];
    return [NSString stringWithFormat:@"===== PLAYBACK SCENES =====\n%@\n跨场景(Mini证据)=%@\n单场景(Full证据)=%@\n页面切换差分=%@\n",
        [rows componentsJoinedByString:@"\n"],
        shared.count?[shared componentsJoinedByString:@", "]:@"暂无",
        exclusive.count?[exclusive componentsJoinedByString:@", "]:@"暂无",
        transitionEvidence.count?[transitionEvidence componentsJoinedByString:@", "]:@"暂无"];
}

NSUInteger SGPlaybackSceneSpreadForClassName(NSString *className) {
    if (!className.length) return 0;
    NSUInteger spread=0;
    for (NSString *scene in SGSceneClasses) if (SGSceneClasses[scene][className]) spread++;
    return spread;
}

NSUInteger SGPlaybackSceneCount(void) { return SGSceneClasses.count; }
