#import "SGTabBarFeature.h"

BOOL SGTabBarFeatureSnapshotIsCurrent(SGNativeTabBarSnapshot *snapshot, UITabBar *hostBar) {
    return SGNativeTabBarSnapshotMatches(snapshot, hostBar);
}

UITabBarItem *SGTabBarFeatureItemAtIndex(SGNativeTabBarSnapshot *snapshot,
                                         UITabBar *hostBar,
                                         NSUInteger index) {
    if (!SGTabBarFeatureSnapshotIsCurrent(snapshot, hostBar) || index >= snapshot.items.count) return nil;
    return snapshot.items[index];
}

NSArray<UITabBarItem *> *SGTabBarFeatureItems(SGNativeTabBarSnapshot *snapshot, UITabBar *hostBar) {
    if (!SGTabBarFeatureSnapshotIsCurrent(snapshot, hostBar)) return nil;
    return snapshot.items;
}

NSArray<UIControl *> *SGTabBarFeatureControls(SGNativeTabBarSnapshot *snapshot, UITabBar *hostBar) {
    if (!SGTabBarFeatureSnapshotIsCurrent(snapshot, hostBar)) return nil;
    return snapshot.controls;
}

NSUInteger SGTabBarFeatureSelectedIndex(SGNativeTabBarSnapshot *snapshot, UITabBar *hostBar) {
    if (!SGTabBarFeatureSnapshotIsCurrent(snapshot, hostBar)) return NSNotFound;
    return snapshot.selectedIndex;
}
