#import "SGPlaybackScene.h"
#import "SGPlaybackDiscovery.h"

static NSMutableDictionary<NSString *,NSMutableDictionary<NSString *,NSNumber *> *> *SGSceneClasses;
static NSMutableDictionary<NSString *,NSNumber *> *SGSceneVisits;
static NSSet<NSString *> *SGPreviousVisibleClasses;
static NSString *SGPreviousScene;
static NSMutableDictionary<NSString *,NSNumber *> *SGFullEntryEvidence;
static NSMutableDictionary<NSString *,NSNumber *> *SGFullExitEvidence;
static NSMutableDictionary<NSString *,NSNumber *> *SGRecommendRootEvidence;
static NSMutableDictionary<NSString *,NSNumber *> *SGFullRootEvidence;
static NSUInteger SGFullControllerTreePasses;
static NSUInteger SGFullControllerTreeHits;
static NSUInteger SGFullControllerVisibleHits;
static BOOL SGFullControllerSeenThisPass;
static BOOL SGFullControllerVisibleThisPass;
static BOOL SGFullControllerWasPresent;
static BOOL SGFullControllerWasVisible;
static NSUInteger SGFullControllerEnterEdges;
static NSUInteger SGFullControllerExitEdges;
static NSUInteger SGFullControllerShowEdges;
static NSUInteger SGFullControllerHideEdges;

static UIViewController *SGTopController(UIViewController *vc) {
    while (vc) {
        if (vc.presentedViewController) { vc=vc.presentedViewController; continue; }
        if ([vc isKindOfClass:UINavigationController.class]) { vc=((UINavigationController *)vc).visibleViewController; continue; }
        if ([vc isKindOfClass:UITabBarController.class]) { vc=((UITabBarController *)vc).selectedViewController; continue; }
        break;
    }
    return vc;
}

static BOOL SGRootShellClass(NSString *name) {
    return [name hasPrefix:@"UI"] || [name hasPrefix:@"_UI"] ||
           [name containsString:@"BNPlayIndicator"] || [name containsString:@"SongInfoView"] ||
           [name containsString:@"CircularSongCoverView"] || [name containsString:@"BlurView"];
}

static BOOL SGFullPlayerEvidenceClass(NSString *name) {
    return [name containsString:@"BNPlayImmerseFrame"] ||
           [name containsString:@"BNPlayScrollView"] ||
           [name containsString:@"CyclePageView"] ||
           [name containsString:@"BNPlayBackgroundView"] ||
           [name containsString:@"BNPlayTitleView"];
}

static void SGCollectFullRootEvidence(UIViewController *top) {
    if (!top || ![NSStringFromClass(top.class) isEqualToString:@"BNPlay.BNPlayContainerController"]) return;
    SGFullControllerSeenThisPass=YES;
    if (top.viewIfLoaded.window) SGFullControllerVisibleThisPass=YES;
    if (!SGFullRootEvidence) SGFullRootEvidence=[NSMutableDictionary dictionary];
    UIView *root=top.view;
    if (!root) return;
    NSMutableArray<NSDictionary *> *queue=[NSMutableArray arrayWithObject:@{@"view":root,@"depth":@0}];
    while (queue.count) {
        NSDictionary *item=queue.firstObject; [queue removeObjectAtIndex:0];
        UIView *view=(UIView *)item[@"view"]; NSUInteger depth=[item[@"depth"] unsignedIntegerValue];
        if (depth>5) continue;
        NSString *name=NSStringFromClass(view.class);
        BOOL visible=view.window && !view.hidden && view.alpha>0.05 && CGRectGetWidth(view.bounds)>1 && CGRectGetHeight(view.bounds)>1;
        if (visible && SGFullPlayerEvidenceClass(name)) {
            CGRect frame=[view convertRect:view.bounds toView:view.window];
            NSString *key=[NSString stringWithFormat:@"d%lu %@ frame=%@ parent=%@ children=%lu",
                (unsigned long)depth,name,NSStringFromCGRect(frame),
                view.superview?NSStringFromClass(view.superview.class):@"-",(unsigned long)view.subviews.count];
            SGFullRootEvidence[key]=@([SGFullRootEvidence[key] unsignedIntegerValue]+1);
        }
        if (depth<5) for (UIView *child in view.subviews)
            [queue addObject:@{@"view":child,@"depth":@(depth+1)}];
    }
}

static void SGCollectFullEvidenceInControllerTree(UIViewController *controller, NSMutableSet<NSValue *> *visited) {
    if (!controller) return;
    NSValue *token=[NSValue valueWithNonretainedObject:controller];
    if ([visited containsObject:token]) return;
    [visited addObject:token];

    if ([NSStringFromClass(controller.class) isEqualToString:@"BNPlay.BNPlayContainerController"])
        SGCollectFullRootEvidence(controller);

    if (controller.presentedViewController)
        SGCollectFullEvidenceInControllerTree(controller.presentedViewController,visited);
    if ([controller isKindOfClass:UINavigationController.class]) {
        for (UIViewController *child in ((UINavigationController *)controller).viewControllers)
            SGCollectFullEvidenceInControllerTree(child,visited);
    }
    if ([controller isKindOfClass:UITabBarController.class]) {
        for (UIViewController *child in ((UITabBarController *)controller).viewControllers)
            SGCollectFullEvidenceInControllerTree(child,visited);
    }
    for (UIViewController *child in controller.childViewControllers)
        SGCollectFullEvidenceInControllerTree(child,visited);
}

static void SGCollectRecommendRootEvidence(UIViewController *top) {
    if (!top || ![NSStringFromClass(top.class) isEqualToString:@"BNPlay.RecommendPageContainerViewController"]) return;
    if (!SGRecommendRootEvidence) SGRecommendRootEvidence=[NSMutableDictionary dictionary];
    UIView *root=top.view;
    if (!root) return;
    NSMutableArray<NSDictionary *> *queue=[NSMutableArray arrayWithObject:@{@"view":root,@"depth":@0}];
    while (queue.count) {
        NSDictionary *item=queue.firstObject; [queue removeObjectAtIndex:0];
        UIView *view=(UIView *)item[@"view"]; NSUInteger depth=[item[@"depth"] unsignedIntegerValue];
        if (depth>2) continue;
        NSString *name=NSStringFromClass(view.class);
        BOOL visible=view.window && !view.hidden && view.alpha>0.05 && CGRectGetWidth(view.bounds)>1 && CGRectGetHeight(view.bounds)>1;
        if (depth>0 && visible && !SGRootShellClass(name)) {
            CGRect frame=[view convertRect:view.bounds toView:view.window];
            NSString *key=[NSString stringWithFormat:@"d%lu %@ frame=%@ parent=%@ children=%lu",
                (unsigned long)depth,name,NSStringFromCGRect(frame),
                view.superview?NSStringFromClass(view.superview.class):@"-",(unsigned long)view.subviews.count];
            SGRecommendRootEvidence[key]=@([SGRecommendRootEvidence[key] unsignedIntegerValue]+1);
        }
        if (depth<2) for (UIView *child in view.subviews)
            [queue addObject:@{@"view":child,@"depth":@(depth+1)}];
    }
}

void SGPlaybackSceneCapture(UIWindow *window) {
    if (!window) return;
    if (!SGSceneClasses) { SGSceneClasses=[NSMutableDictionary dictionary]; SGSceneVisits=[NSMutableDictionary dictionary]; }
    UIViewController *top=SGTopController(window.rootViewController);
    NSString *scene=top ? NSStringFromClass(top.class) : @"<no-controller>";
    SGCollectRecommendRootEvidence(top);
    NSMutableSet<NSValue *> *visitedControllers=[NSMutableSet set];
    SGFullControllerTreePasses++;
    SGFullControllerSeenThisPass=NO;
    SGFullControllerVisibleThisPass=NO;
    SGCollectFullEvidenceInControllerTree(window.rootViewController,visitedControllers);
    if (SGFullControllerSeenThisPass) SGFullControllerTreeHits++;
    if (SGFullControllerVisibleThisPass) SGFullControllerVisibleHits++;
    if (SGFullControllerSeenThisPass && !SGFullControllerWasPresent) SGFullControllerEnterEdges++;
    if (!SGFullControllerSeenThisPass && SGFullControllerWasPresent) SGFullControllerExitEdges++;
    if (SGFullControllerVisibleThisPass && !SGFullControllerWasVisible) SGFullControllerShowEdges++;
    if (!SGFullControllerVisibleThisPass && SGFullControllerWasVisible) SGFullControllerHideEdges++;
    SGFullControllerWasPresent=SGFullControllerSeenThisPass;
    SGFullControllerWasVisible=SGFullControllerVisibleThisPass;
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
    NSMutableArray *rootEvidence=[NSMutableArray array];
    NSArray *rootKeys=[SGRecommendRootEvidence keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }];
    for (NSString *key in rootKeys) {
        [rootEvidence addObject:[NSString stringWithFormat:@"%@ hits=%@",key,SGRecommendRootEvidence[key]]];
        if (rootEvidence.count>=16) break;
    }
    NSMutableArray *fullRootEvidence=[NSMutableArray array];
    NSArray *fullRootKeys=[SGFullRootEvidence keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }];
    for (NSString *key in fullRootKeys) {
        NSUInteger hits=[SGFullRootEvidence[key] unsignedIntegerValue];
        NSUInteger denominator=MAX((NSUInteger)1,SGFullControllerVisibleHits);
        NSUInteger coverage=MIN((NSUInteger)100,(hits*100)/denominator);
        [fullRootEvidence addObject:[NSString stringWithFormat:@"%@ hits=%lu coverage=%lu%%",
            key,(unsigned long)hits,(unsigned long)coverage]];
        if (fullRootEvidence.count>=16) break;
    }
    return [NSString stringWithFormat:@"===== PLAYBACK SCENES =====\n%@\n跨场景(Mini证据)=%@\n单场景(Full证据)=%@\n页面切换差分=%@\nRecommend根层取证=%@\nFull控制器树=passes:%lu presentPasses:%lu visiblePasses:%lu enter:%lu exit:%lu show:%lu hide:%lu current=%@/%@\nFull根层取证=%@\n",
        [rows componentsJoinedByString:@"\n"],
        shared.count?[shared componentsJoinedByString:@", "]:@"暂无",
        exclusive.count?[exclusive componentsJoinedByString:@", "]:@"暂无",
        transitionEvidence.count?[transitionEvidence componentsJoinedByString:@", "]:@"暂无",
        rootEvidence.count?[rootEvidence componentsJoinedByString:@" | "]:@"暂无",
        (unsigned long)SGFullControllerTreePasses,
        (unsigned long)SGFullControllerTreeHits,
        (unsigned long)SGFullControllerVisibleHits,
        (unsigned long)SGFullControllerEnterEdges,
        (unsigned long)SGFullControllerExitEdges,
        (unsigned long)SGFullControllerShowEdges,
        (unsigned long)SGFullControllerHideEdges,
        SGFullControllerSeenThisPass?@"present":@"absent",
        SGFullControllerVisibleThisPass?@"visible":@"hidden",
        fullRootEvidence.count?[fullRootEvidence componentsJoinedByString:@" | "]:@"暂无"];

}

NSUInteger SGPlaybackSceneSpreadForClassName(NSString *className) {
    if (!className.length) return 0;
    NSUInteger spread=0;
    for (NSString *scene in SGSceneClasses) if (SGSceneClasses[scene][className]) spread++;
    return spread;
}

NSUInteger SGPlaybackSceneCount(void) { return SGSceneClasses.count; }
