#import "SGNativeTabBar.h"
#import <objc/runtime.h>

static Class SGHostTabBarClass;
static IMP SGHostTabBarLayout;
static SGNativeTabBarLayoutHandler SGLayoutHandler;

BOOL SGNativeTabBarIsHost(UIView *view) {
    if (!view) return NO;
    NSString *name=NSStringFromClass(view.class);
    return [name isEqualToString:@"ESTabBarController_swift.ESTabBar"] ||
           [name isEqualToString:@"_TtC24ESTabBarController_swift8ESTabBar"] ||
           (SGHostTabBarClass && [view isKindOfClass:SGHostTabBarClass]);
}

Class SGNativeTabBarHostClass(void) {
    if (SGHostTabBarClass) return SGHostTabBarClass;
    Class cls=NSClassFromString(@"ESTabBarController_swift.ESTabBar");
    if (!cls) cls=objc_getClass("_TtC24ESTabBarController_swift8ESTabBar");
    if (cls && [cls isSubclassOfClass:UITabBar.class]) SGHostTabBarClass=cls;
    return SGHostTabBarClass;
}

UIView *SGNativeTabBarObjectField(UIView *tabBar, const char *name, Class expectedClass, NSString *targetVersion) {
    Class cls=SGNativeTabBarHostClass();
    if (!cls || ![tabBar isKindOfClass:cls]) return nil;
    NSString *version=NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
    if (targetVersion.length && ![version isEqualToString:targetVersion]) return nil;
    Ivar ivar=class_getInstanceVariable(cls,name);
    if (!ivar) return nil;
    ptrdiff_t offset=ivar_getOffset(ivar);
    if (offset<0 || (size_t)offset+sizeof(id)>class_getInstanceSize(tabBar.class)) return nil;
    id object=object_getIvar(tabBar,ivar);
    if (![object isKindOfClass:expectedClass] || ![object isDescendantOfView:tabBar]) return nil;
    return object;
}


NSDictionary<NSString *, UIView *> *SGNativeTabBarConfirmedViews(UIView *tabBar, NSString *targetVersion) {
    UIView *background=SGNativeTabBarObjectField(tabBar,"backgroundView",UIView.class,targetVersion);
    UIView *content=SGNativeTabBarObjectField(tabBar,"contentView",UIView.class,targetVersion);
    if (!background || !content || background==content) return nil;

    NSMutableDictionary<NSString *,UIView *> *views=[NSMutableDictionary dictionaryWithObjectsAndKeys:
        background, @"backgroundView",
        content, @"contentView",
        nil];

    UIView *backgroundImage=SGNativeTabBarObjectField(tabBar,"backgroundImageView",UIImageView.class,targetVersion);
    UIView *backgroundEffect=SGNativeTabBarObjectField(tabBar,"backgroundEffectView",UIVisualEffectView.class,targetVersion);
    UIView *shadowImage=SGNativeTabBarObjectField(tabBar,"shadowImageView",UIImageView.class,targetVersion);
    if (backgroundImage) views[@"backgroundImageView"]=backgroundImage;
    if (backgroundEffect) views[@"backgroundEffectView"]=backgroundEffect;
    if (shadowImage) views[@"shadowImageView"]=shadowImage;
    return [views copy];
}




@interface SGNativeTabBarSnapshot ()
@property(nonatomic,copy,readwrite) NSArray<UIControl *> *controls;
@property(nonatomic,copy,readwrite) NSArray<UITabBarItem *> *items;
@property(nonatomic,readwrite) NSUInteger selectedIndex;
@end
@implementation SGNativeTabBarSnapshot
@end

NSUInteger SGNativeTabBarSelectedIndex(UITabBar *tabBar) {
    if (!SGNativeTabBarIsHost(tabBar) || !tabBar.selectedItem) return NSNotFound;
    NSUInteger index=[tabBar.items indexOfObjectIdenticalTo:tabBar.selectedItem];
    return index < tabBar.items.count ? index : NSNotFound;
}

SGNativeTabBarSnapshot *SGNativeTabBarSnapshotForBar(UITabBar *tabBar) {
    if (!SGNativeTabBarIsHost(tabBar) || tabBar.items.count != 5) return nil;
    NSArray<UIControl *> *controls=SGNativeTabBarItemControls(tabBar);
    if (controls.count != 5) return nil;
    NSUInteger selected=SGNativeTabBarSelectedIndex(tabBar);
    if (selected >= 5) return nil;
    SGNativeTabBarSnapshot *snapshot=[SGNativeTabBarSnapshot new];
    snapshot.controls=controls;
    snapshot.items=[tabBar.items copy];
    snapshot.selectedIndex=selected;
    return snapshot;
}


BOOL SGNativeTabBarSnapshotMatches(SGNativeTabBarSnapshot *snapshot, UITabBar *tabBar) {
    if (!snapshot || !SGNativeTabBarIsHost(tabBar) || snapshot.controls.count != 5 ||
        snapshot.items.count != 5 || tabBar.items.count != 5) return NO;

    // Detect item replacement before scanning the host view hierarchy.
    // UIKit can rebuild item models without replacing the tab bar itself.
    for (NSUInteger index=0; index<5; index++) {
        if (snapshot.items[index] != tabBar.items[index]) return NO;
    }

    // A view may remain attached while the host replaces or reorders its
    // active containers. Only then perform the more expensive identity scan.
    NSArray<UIControl *> *currentControls=SGNativeTabBarItemControls(tabBar);
    if (currentControls.count != snapshot.controls.count) return NO;
    for (NSUInteger index=0; index<5; index++) {
        UIControl *control=snapshot.controls[index];
        if (currentControls[index] != control ||
            ![control isDescendantOfView:tabBar]) return NO;
    }
    return YES;
}

UIControl *SGNativeTabBarControlAtIndex(SGNativeTabBarSnapshot *snapshot, UITabBar *tabBar, NSUInteger index) {
    if (index >= 5 || !SGNativeTabBarSnapshotMatches(snapshot,tabBar)) return nil;
    return snapshot.controls[index];
}


UIControlEvents SGNativeTabBarForwardingEvent(UIControl *control) {
    if (!control) return 0;
    UIControlEvents events=control.allControlEvents;
    if (events & UIControlEventTouchUpInside) return UIControlEventTouchUpInside;
    if (events & UIControlEventPrimaryActionTriggered) return UIControlEventPrimaryActionTriggered;
    return 0;
}

BOOL SGNativeTabBarCanForwardControl(UITabBar *tabBar, UIControl *control) {
    return SGNativeTabBarIsHost(tabBar) && control && control.enabled &&
           [control isDescendantOfView:tabBar] && SGNativeTabBarForwardingEvent(control) != 0;
}

BOOL SGNativeTabBarSnapshotHasStableLayout(SGNativeTabBarSnapshot *snapshot, UITabBar *tabBar) {
    if (!SGNativeTabBarSnapshotMatches(snapshot,tabBar)) return NO;
    CGFloat lastX=-CGFLOAT_MAX;
    for (UIControl *control in snapshot.controls) {
        if (!SGNativeTabBarCanForwardControl(tabBar,control) ||
            control.bounds.size.width < 20.0 || control.bounds.size.height < 20.0) return NO;
        CGRect frame=[control convertRect:control.bounds toView:tabBar];
        CGFloat midX=CGRectGetMidX(frame);
        if (!isfinite(midX) || midX <= lastX) return NO;
        lastX=midX;
    }
    return YES;
}

UIView *SGNativeTabBarDirectChild(UIView *tabBar, UIView *descendant) {
    if (!SGNativeTabBarIsHost(tabBar) || !descendant || ![descendant isDescendantOfView:tabBar]) return nil;
    UIView *view=descendant;
    while (view.superview && view.superview != tabBar) view=view.superview;
    return view.superview == tabBar ? view : nil;
}

UIView *SGNativeTabBarContentAnchor(UIView *tabBar, UIView *contentView) {
    UIView *anchor=SGNativeTabBarDirectChild(tabBar,contentView);
    if (!anchor) return nil;
    NSArray<UIControl *> *controls=SGNativeTabBarItemControls(tabBar);
    NSUInteger anchorIndex=[tabBar.subviews indexOfObjectIdenticalTo:anchor];
    for (UIControl *control in controls) {
        UIView *root=SGNativeTabBarDirectChild(tabBar,control);
        NSUInteger index=[tabBar.subviews indexOfObjectIdenticalTo:root];
        if (index != NSNotFound && (anchorIndex == NSNotFound || index < anchorIndex)) {
            anchorIndex=index;
            anchor=root;
        }
    }
    return anchor;
}


NSArray<UIView *> *SGNativeTabBarDecorativeBackdrops(UIView *tabBar, NSString *targetVersion) {
    NSDictionary<NSString *,UIView *> *confirmed=SGNativeTabBarConfirmedViews(tabBar,targetVersion);
    UIView *content=confirmed[@"contentView"];
    if (!content) return @[];

    NSMutableOrderedSet<UIView *> *result=[NSMutableOrderedSet orderedSet];
    for (NSString *key in @[@"backgroundView",@"backgroundImageView",@"backgroundEffectView",@"shadowImageView"]) {
        UIView *view=confirmed[key];
        if (view && view != content && ![content isDescendantOfView:view] && ![view isKindOfClass:UIControl.class])
            [result addObject:view];
    }
    for (UIView *child in tabBar.subviews) {
        NSString *name=NSStringFromClass(child.class);
        if ([child isKindOfClass:UIVisualEffectView.class] ||
            [name isEqualToString:@"_UIBarBackground"] ||
            [name isEqualToString:@"_UITabBarBackgroundView"])
            [result addObject:child];
    }
    return result.array;
}

static BOOL SGIsHostItemContainer(UIView *view) {
    if (![view isKindOfClass:UIControl.class]) return NO;
    NSString *name=NSStringFromClass(view.class);
    return [name isEqualToString:@"ESTabBarController_swift.ESTabBarItemContainer"] ||
           [name isEqualToString:@"_TtC24ESTabBarController_swift21ESTabBarItemContainer"];
}

static void SGCollectHostItemControls(UIView *root, NSMutableArray<UIControl *> *result, NSUInteger depth) {
    // Traverse a bounded hierarchy without silently accepting extra controls.
    if (!root || depth>8 || result.count>=12) return;
    if (SGIsHostItemContainer(root)) {
        [result addObject:(UIControl *)root];
        return;
    }
    for (UIView *child in root.subviews) SGCollectHostItemControls(child,result,depth+1);
}

NSArray<UIControl *> *SGNativeTabBarItemControls(UIView *tabBar) {
    if (!SGNativeTabBarIsHost(tabBar)) return @[];
    NSMutableArray<UIControl *> *result=[NSMutableArray arrayWithCapacity:6];
    SGCollectHostItemControls(tabBar,result,0);
    // A full scan budget is ambiguous: additional actionable controls may
    // have been truncated. Never enable a proxy from incomplete evidence.
    if (result.count >= 12) return @[];
    if (result.count != 5) {
        // Extra host containers can be retained for transitions or used as
        // non-interactive decoration. Only discard those that cannot receive
        // a native tab action; never guess which of six live buttons to use.
        NSMutableArray<UIControl *> *actionable=[NSMutableArray arrayWithCapacity:5];
        for (UIControl *control in result) {
            if (SGNativeTabBarForwardingEvent(control) != 0)
                [actionable addObject:control];
        }
        if (actionable.count != 5) return @[];
        result=actionable;
    }
    [result sortUsingComparator:^NSComparisonResult(UIControl *a, UIControl *b) {
        CGFloat ax=CGRectGetMidX([a convertRect:a.bounds toView:tabBar]);
        CGFloat bx=CGRectGetMidX([b convertRect:b.bounds toView:tabBar]);
        return ax<bx ? NSOrderedAscending : ax>bx ? NSOrderedDescending : NSOrderedSame;
    }];
    return [result copy];
}

static void SGHostLayout(UIView *tabBar, SEL command) {
    if (SGHostTabBarLayout) ((void (*)(id,SEL))SGHostTabBarLayout)(tabBar,command);
    if (SGLayoutHandler) SGLayoutHandler(tabBar);
}

void SGNativeTabBarInstall(SGNativeTabBarLayoutHandler layoutHandler) {
    SGLayoutHandler=[layoutHandler copy];
    Class cls=SGNativeTabBarHostClass();
    if (!cls) return;
    Method method=class_getInstanceMethod(cls,@selector(layoutSubviews));
    if (!method) return;
    IMP implementation=method_getImplementation(method);
    if (implementation==(IMP)SGHostLayout) return;
    SGHostTabBarLayout=implementation;
    class_replaceMethod(cls,@selector(layoutSubviews),(IMP)SGHostLayout,method_getTypeEncoding(method));
}
