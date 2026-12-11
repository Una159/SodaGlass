#import "SGTabBarFeature.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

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

static char SGTabBarItemGlassKey;

void SGTabBarFeatureDecorateItemControls(UITabBar *hostBar, BOOL enabled, UIVisualEffect *effect) {
    NSArray<UIControl *> *controls=SGNativeTabBarItemControls(hostBar);
    if (controls.count != 5) return;
    for (UIControl *control in controls) {
        UIVisualEffectView *itemGlass=objc_getAssociatedObject(control,&SGTabBarItemGlassKey);
        if (!enabled) {
            [itemGlass removeFromSuperview];
            objc_setAssociatedObject(control,&SGTabBarItemGlassKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            continue;
        }
        if (!effect) continue;
        if (!itemGlass) {
            itemGlass=[[UIVisualEffectView alloc] initWithEffect:effect];
            itemGlass.userInteractionEnabled=NO;
            itemGlass.accessibilityElementsHidden=YES;
            itemGlass.layer.cornerCurve=kCACornerCurveContinuous;
            itemGlass.layer.masksToBounds=YES;
            objc_setAssociatedObject(control,&SGTabBarItemGlassKey,itemGlass,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [control insertSubview:itemGlass atIndex:0];
        } else {
            itemGlass.effect=effect;
        }
        CGRect bounds=CGRectInset(control.bounds,3.0,5.0);
        if (bounds.size.width < 20.0 || bounds.size.height < 20.0) bounds=control.bounds;
        itemGlass.frame=bounds;
        itemGlass.layer.cornerRadius=MIN(CGRectGetHeight(bounds)*0.5,22.0);
        itemGlass.alpha=control.selected ? 1.0 : 0.72;
    }
}
