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
    // The tab controls can stay identical while the selected item changes.
    // Read live selection instead of returning the snapshot's earlier index.
    return SGNativeTabBarSelectedIndex(hostBar);
}

static char SGTabBarItemGlassKey;

void SGTabBarFeatureDecorateItemControls(UITabBar *hostBar, BOOL enabled, UIVisualEffect *effect) {
    NSArray<UIControl *> *controls=SGNativeTabBarItemControls(hostBar);
    // Even if the host has rebuilt its bar into an unsupported structure,
    // disabling the feature must still remove decorations from surviving controls.
    if (enabled && controls.count != 5) return;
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

static char SGTabBarSelectionLensKey;

void SGTabBarFeatureUpdateSelectionLens(UITabBar *hostBar, UIVisualEffectView *glass, BOOL enabled) {
    if (!glass) return;
    UIView *lens=objc_getAssociatedObject(glass,&SGTabBarSelectionLensKey);
    if (!enabled) {
        [lens removeFromSuperview];
        objc_setAssociatedObject(glass,&SGTabBarSelectionLensKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }

    SGNativeTabBarSnapshot *snapshot=SGNativeTabBarSnapshotForBar(hostBar);
    // Validate the snapshot once per presentation pass. Both helper calls
    // previously rescanned the same hierarchy before reading its fields.
    BOOL current=SGTabBarFeatureSnapshotIsCurrent(snapshot,hostBar);
    NSArray<UIControl *> *controls=current ? snapshot.controls : nil;
    NSUInteger index=current ? SGNativeTabBarSelectedIndex(hostBar) : NSNotFound;
    if (controls.count != 5 || index >= controls.count) {
        [lens removeFromSuperview];
        return;
    }

    UIControl *selectedControl=controls[index];
    CGRect frame=[selectedControl convertRect:selectedControl.bounds toView:glass.contentView];
    frame=CGRectIntersection(CGRectInset(frame,3.0,3.0),CGRectInset(glass.contentView.bounds,3.0,3.0));
    if (CGRectIsEmpty(frame) || CGRectIsNull(frame)) {
        [lens removeFromSuperview];
        return;
    }

    if (!lens) {
        lens=[UIView new];
        lens.userInteractionEnabled=NO;
        lens.accessibilityElementsHidden=YES;
        lens.backgroundColor=[UIColor.whiteColor colorWithAlphaComponent:0.13];
        lens.layer.cornerCurve=kCACornerCurveContinuous;
        objc_setAssociatedObject(glass,&SGTabBarSelectionLensKey,lens,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL fresh=lens.superview != glass.contentView;
    if (fresh) [glass.contentView addSubview:lens];
    if (fresh || !CGRectEqualToRect(lens.frame,frame)) {
        void (^change)(void)=^{
            lens.frame=frame;
            lens.layer.cornerRadius=CGRectGetHeight(frame)*0.5;
        };
        if (fresh || UIAccessibilityIsReduceMotionEnabled()) change();
        else [UIView animateWithDuration:0.28
                                   delay:0
                  usingSpringWithDamping:0.85
                   initialSpringVelocity:0
                                 options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction
                              animations:change
                              completion:nil];
    }
}

void SGTabBarFeatureUpdateFloatingGlass(UIView *hostView,
                                        UIVisualEffectView *glass,
                                        UIVisualEffect *effect,
                                        CGFloat inset,
                                        CGFloat lift,
                                        CGFloat radius,
                                        CGFloat alpha,
                                        BOOL geometryOwnedExternally) {
    if (!hostView || !glass) return;
    if (effect && glass.effect != effect) glass.effect=effect;
    if (!geometryOwnedExternally) {
        CGFloat height=MAX(32.0,hostView.bounds.size.height-hostView.safeAreaInsets.bottom);
        CGRect frame=CGRectMake(inset,2.0,MAX(1.0,hostView.bounds.size.width-inset*2.0),MAX(1.0,height-lift));
        if (!CGRectEqualToRect(glass.frame,frame)) glass.frame=frame;
        if (fabs(glass.layer.cornerRadius-radius)>0.01) glass.layer.cornerRadius=radius;
    }
    glass.layer.cornerCurve=kCACornerCurveContinuous;
    if (fabs(glass.alpha-alpha)>0.01) glass.alpha=alpha;
}

UIVisualEffectView *SGTabBarFeatureEnsureFloatingGlass(UIView *hostView,
                                                       UIVisualEffectView *existingGlass,
                                                       UIVisualEffect *effect) {
    if (!hostView) return nil;
    UIVisualEffectView *glass=existingGlass;
    if (!glass) {
        if (!effect) return nil;
        glass=[[UIVisualEffectView alloc] initWithEffect:effect];
        glass.userInteractionEnabled=NO;
        glass.accessibilityElementsHidden=YES;
        glass.layer.masksToBounds=YES;
    } else if (effect && !glass.effect) {
        glass.effect=effect;
    }
    if (glass.superview != hostView) [hostView insertSubview:glass atIndex:0];
    return glass;
}

void SGTabBarFeatureRemoveFloatingGlass(UIVisualEffectView *glass) {
    if (!glass) return;
    SGTabBarFeatureUpdateSelectionLens(nil,glass,NO);
    [glass removeFromSuperview];
}

BOOL SGTabBarFeaturePlaceGlassBelowAnchor(UIView *hostView,
                                         UIVisualEffectView *glass,
                                         UIView *anchor) {
    if (!hostView || !glass || !anchor || anchor.superview != hostView) return NO;
    NSArray<UIView *> *children=hostView.subviews;
    NSUInteger glassIndex=[children indexOfObjectIdenticalTo:glass];
    NSUInteger anchorIndex=[children indexOfObjectIdenticalTo:anchor];
    if (anchorIndex == NSNotFound) return NO;
    if (glassIndex == NSNotFound || glassIndex + 1 != anchorIndex) {
        [hostView insertSubview:glass belowSubview:anchor];
    }
    return YES;
}

static char SGTabBarConfirmedBackdropHiddenKey;
static char SGTabBarConfirmedBackdropColorsKey;

// A saved background may be detached or reparented when the host rebuilds its UI.
// Never mutate a view after it leaves the host hierarchy.
static BOOL SGTabBarFeatureOwnsBackdropView(UIView *hostView, UIView *view) {
    return hostView && view && (view == hostView || [view isDescendantOfView:hostView]);
}

void SGTabBarFeatureSuppressConfirmedBackdrops(UIView *hostView,
                                               UIView *contentView,
                                               UIVisualEffectView *glass,
                                               NSArray<UIView *> *backdrops) {
    if (!hostView || !contentView) return;
    NSMapTable<UIView *,NSNumber *> *saved=objc_getAssociatedObject(hostView,&SGTabBarConfirmedBackdropHiddenKey);
    if (!saved) {
        saved=[NSMapTable weakToStrongObjectsMapTable];
        objc_setAssociatedObject(hostView,&SGTabBarConfirmedBackdropHiddenKey,saved,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *view in backdrops) {
        if (!SGTabBarFeatureOwnsBackdropView(hostView,view) ||
            view == glass || view == contentView ||
            [contentView isDescendantOfView:view] ||
            [view isKindOfClass:UIControl.class] || view.hidden) continue;
        [saved setObject:@(view.hidden) forKey:view];
        view.hidden=YES;
    }
}

void SGTabBarFeatureRestoreConfirmedBackdrops(UIView *hostView) {
    NSMapTable<UIView *,NSNumber *> *saved=objc_getAssociatedObject(hostView,&SGTabBarConfirmedBackdropHiddenKey);
    for (UIView *view in saved.keyEnumerator) {
        NSNumber *hidden=[saved objectForKey:view];
        if (hidden && SGTabBarFeatureOwnsBackdropView(hostView,view) && view.hidden)
            view.hidden=hidden.boolValue;
    }
    objc_setAssociatedObject(hostView,&SGTabBarConfirmedBackdropHiddenKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSMapTable<UIView *,UIColor *> *colors=objc_getAssociatedObject(hostView,&SGTabBarConfirmedBackdropColorsKey);
    for (UIView *view in colors.keyEnumerator) {
        UIColor *color=[colors objectForKey:view];
        if (color && SGTabBarFeatureOwnsBackdropView(hostView,view) &&
            [view.backgroundColor isEqual:UIColor.clearColor]) view.backgroundColor=color;
    }
    objc_setAssociatedObject(hostView,&SGTabBarConfirmedBackdropColorsKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SGTabBarFeatureClearConfirmedColor(UITabBar *hostBar, UIView *view) {
    if (!hostBar || !view) return;
    UIColor *color=view.backgroundColor;
    if (!color || CGColorGetAlpha(color.CGColor) < 0.01) return;
    NSMapTable<UIView *,UIColor *> *saved=objc_getAssociatedObject(hostBar,&SGTabBarConfirmedBackdropColorsKey);
    if (!saved) {
        saved=[NSMapTable weakToStrongObjectsMapTable];
        objc_setAssociatedObject(hostBar,&SGTabBarConfirmedBackdropColorsKey,saved,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (![saved objectForKey:view]) [saved setObject:color forKey:view];
    view.backgroundColor=UIColor.clearColor;
}

BOOL SGTabBarFeatureApplyExactBackdrop(UITabBar *hostBar,
                                       UIVisualEffectView *glass,
                                       NSString *targetVersion) {
    if (!hostBar || !glass) return NO;
    NSDictionary<NSString *,UIView *> *confirmed=SGNativeTabBarConfirmedViews(hostBar,targetVersion);
    UIView *background=confirmed[@"backgroundView"];
    UIView *content=confirmed[@"contentView"];
    if (!background || !content) return NO;
    if (!SGNativeTabBarDirectChild(hostBar,content) ||
        !SGNativeTabBarDirectChild(hostBar,background)) return NO;
    UIView *anchor=SGNativeTabBarContentAnchor(hostBar,content);
    if (!anchor || anchor.superview != hostBar ||
        glass == anchor || anchor == background) return NO;

    // Validate the insertion point before changing host colors or hiding backgrounds.
    // A rejected hierarchy must leave the original presentation untouched.
    if (!SGTabBarFeaturePlaceGlassBelowAnchor(hostBar,glass,anchor)) return NO;
    SGTabBarFeatureClearConfirmedColor(hostBar,hostBar);
    SGTabBarFeatureClearConfirmedColor(hostBar,background);
    SGTabBarFeatureClearConfirmedColor(hostBar,content);

    NSMutableArray<UIView *> *backdrops=[NSMutableArray array];
    for (UIView *view in SGNativeTabBarDecorativeBackdrops(hostBar,targetVersion)) {
        if (view == glass) continue;
        CGRect rect=[view convertRect:view.bounds toView:hostBar];
        CGRect bounds=hostBar.bounds;
        if (rect.size.width < bounds.size.width*0.9 || rect.size.height < bounds.size.height*0.5 ||
            rect.size.height > bounds.size.height*1.25 ||
            CGRectGetWidth(CGRectIntersection(rect,bounds)) < bounds.size.width*0.85 ||
            CGRectGetHeight(CGRectIntersection(rect,bounds)) < bounds.size.height*0.45) continue;
        [backdrops addObject:view];
    }
    SGTabBarFeatureSuppressConfirmedBackdrops(hostBar,content,glass,backdrops);
    return YES;
}

BOOL SGTabBarFeatureAlignGlassToProxyPlatter(UITabBar *hostBar,
                                             UITabBar *proxyBar,
                                             UIVisualEffectView *glass) {
    if (!hostBar || !proxyBar || !glass || glass.superview != hostBar) return NO;
    for (UIView *child in proxyBar.subviews) {
        if (![NSStringFromClass(child.class) isEqualToString:@"UIKit._UITabBarItemPlatterView"]) continue;
        if (child.hidden || child.alpha <= 0.01 || !child.window) continue;
        CGRect frame=[child convertRect:child.bounds toView:hostBar];
        CGFloat minimumWidth=MIN(hostBar.bounds.size.width*0.65,proxyBar.items.count*44.0);
        if (CGRectGetWidth(frame)<minimumWidth || CGRectGetWidth(frame)>hostBar.bounds.size.width ||
            CGRectGetHeight(frame)<40.0 || CGRectGetHeight(frame)>80.0 ||
            !CGRectContainsRect(CGRectInset(hostBar.bounds,-1.0,-1.0),frame)) continue;
        if (!CGRectEqualToRect(glass.frame,frame)) glass.frame=frame;
        glass.layer.cornerRadius=CGRectGetHeight(frame)*0.5;
        glass.layer.cornerCurve=kCACornerCurveContinuous;
        return YES;
    }
    return NO;
}

void SGTabBarFeatureConfigureProxyBar(UITabBar *proxyBar, UITabBar *hostBar) {
    if (!proxyBar || !hostBar) return;
    proxyBar.tintColor=UIColor.labelColor;
    proxyBar.unselectedItemTintColor=UIColor.secondaryLabelColor;
    proxyBar.backgroundColor=UIColor.clearColor;
    UITabBarAppearance *appearance=[proxyBar.standardAppearance copy];
    [appearance configureWithTransparentBackground];
    proxyBar.standardAppearance=appearance;
    if (@available(iOS 15.0,*)) proxyBar.scrollEdgeAppearance=appearance;
    proxyBar.overrideUserInterfaceStyle=hostBar.traitCollection.userInterfaceStyle;
}

BOOL SGTabBarFeatureLayoutProxyBar(UITabBar *proxyBar, UITabBar *hostBar) {
    UIView *parent=hostBar.superview;
    if (!proxyBar || !hostBar || !parent) return NO;
    BOOL changed=NO;
    if (proxyBar.superview != parent) {
        [parent insertSubview:proxyBar aboveSubview:hostBar];
        changed=YES;
    }
    CGRect frame=[hostBar convertRect:hostBar.bounds toView:parent];
    if (!CGRectEqualToRect(proxyBar.frame,frame)) {
        proxyBar.frame=frame;
        changed=YES;
    }
    NSUInteger proxyIndex=[parent.subviews indexOfObjectIdenticalTo:proxyBar];
    NSUInteger hostIndex=[parent.subviews indexOfObjectIdenticalTo:hostBar];
    if (proxyIndex != NSNotFound && hostIndex != NSNotFound && proxyIndex < hostIndex) {
        [parent insertSubview:proxyBar aboveSubview:hostBar];
        changed=YES;
    }
    return changed;
}

NSArray<UITabBarItem *> *SGTabBarFeatureBuildProxyItems(SGNativeTabBarSnapshot *snapshot,
                                                        UITabBar *hostBar,
                                                        NSArray<NSNumber *> *visibleIndices) {
    if (!SGTabBarFeatureSnapshotIsCurrent(snapshot,hostBar) || !visibleIndices) return nil;
    NSArray<NSString *> *fallback=@[@"square.grid.2x2",@"waveform",@"music.note",@"gift",@"person.crop.circle"];
    NSArray<NSString *> *labels=@[@"发现",@"听抖音",@"音乐",@"福利",@"我的"];
    NSMutableArray<UITabBarItem *> *items=[NSMutableArray arrayWithCapacity:visibleIndices.count];
    for (NSNumber *number in visibleIndices) {
        NSUInteger index=number.unsignedIntegerValue;
        if (index >= fallback.count) return nil;
        // The snapshot was validated before this loop; avoid a full
        // host-hierarchy scan for each of the five item reads.
        UITabBarItem *source=snapshot.items[index];
        UIImage *image=source.image ?: [UIImage systemImageNamed:fallback[index]];
        UITabBarItem *item=[[UITabBarItem alloc] initWithTitle:source.title.length ? source.title : labels[index]
                                                       image:image
                                               selectedImage:source.selectedImage ?: image];
        item.tag=index;
        item.badgeValue=source.badgeValue;
        item.enabled=source.enabled;
        [items addObject:item];
    }
    return items;
}

void SGTabBarFeatureSyncProxyItems(UITabBar *proxyBar,
                                   SGNativeTabBarSnapshot *snapshot,
                                   UITabBar *hostBar) {
    if (!proxyBar || !SGTabBarFeatureSnapshotIsCurrent(snapshot,hostBar)) return;
    for (UITabBarItem *item in proxyBar.items) {
        NSUInteger index=(NSUInteger)item.tag;
        if (index >= snapshot.items.count) continue;
        UITabBarItem *source=snapshot.items[index];
        if (source.title.length && ![item.title isEqual:source.title]) item.title=source.title;
        if (source.image && ![item.image isEqual:source.image]) item.image=source.image;
        if (source.selectedImage && ![item.selectedImage isEqual:source.selectedImage]) item.selectedImage=source.selectedImage;
        if (!((item.badgeValue==source.badgeValue)||[item.badgeValue isEqual:source.badgeValue])) item.badgeValue=source.badgeValue;
        if (item.enabled != source.enabled) item.enabled=source.enabled;
    }
}

UITabBarItem *SGTabBarFeatureProxyItemForHostIndex(UITabBar *proxyBar, NSUInteger hostIndex) {
    if (!proxyBar) return nil;
    for (UITabBarItem *item in proxyBar.items) {
        if ((NSUInteger)item.tag == hostIndex) return item;
    }
    return nil;
}

void SGTabBarFeatureSyncProxySelection(UITabBar *proxyBar, NSUInteger hostIndex) {
    if (!proxyBar) return;
    UITabBarItem *item=SGTabBarFeatureProxyItemForHostIndex(proxyBar,hostIndex);
    if (proxyBar.selectedItem != item) proxyBar.selectedItem=item;
}

static char SGTabBarProxyHiddenViewsKey;

static NSMapTable<UIView *,NSNumber *> *SGTabBarFeatureProxyHiddenMap(UIView *hostView, BOOL create) {
    if (!hostView) return nil;
    NSMapTable<UIView *,NSNumber *> *map=objc_getAssociatedObject(hostView,&SGTabBarProxyHiddenViewsKey);
    if (!map && create) {
        map=[NSMapTable weakToStrongObjectsMapTable];
        objc_setAssociatedObject(hostView,&SGTabBarProxyHiddenViewsKey,map,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return map;
}

BOOL SGTabBarFeatureViewWasHiddenByProxy(UIView *hostView, UIView *view) {
    return view && [SGTabBarFeatureProxyHiddenMap(hostView,NO) objectForKey:view] != nil;
}

void SGTabBarFeatureHideViewForProxy(UIView *hostView, UIView *view) {
    // A host snapshot can become stale between validation and presentation.
    // Never hide controls that UIKit has already moved to another hierarchy.
    if (!hostView || !view || ![view isDescendantOfView:hostView] || view.hidden) return;
    NSMapTable<UIView *,NSNumber *> *map=SGTabBarFeatureProxyHiddenMap(hostView,YES);
    if (![map objectForKey:view]) [map setObject:@(view.hidden) forKey:view];
    view.hidden=YES;
}

void SGTabBarFeatureRestoreProxyHiddenViews(UIView *hostView) {
    NSMapTable<UIView *,NSNumber *> *map=SGTabBarFeatureProxyHiddenMap(hostView,NO);
    for (UIView *view in map.keyEnumerator) {
        NSNumber *hidden=[map objectForKey:view];
        // Rebuilt host controls may already belong to another view hierarchy.
        // Restore only views still owned by this host, then discard stale records.
        if (hidden && [view isDescendantOfView:hostView] && view.hidden)
            view.hidden=hidden.boolValue;
    }
    objc_setAssociatedObject(hostView,&SGTabBarProxyHiddenViewsKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void SGTabBarFeatureMountProxyBar(UITabBar *proxyBar, UITabBar *hostBar) {
    if (!proxyBar || !hostBar || !hostBar.superview) return;
    SGTabBarFeatureConfigureProxyBar(proxyBar,hostBar);
    SGTabBarFeatureLayoutProxyBar(proxyBar,hostBar);
}

void SGTabBarFeatureUnmountProxyBar(UITabBar *proxyBar,
                                    UITabBar *hostBar,
                                    UIVisualEffectView *glass) {
    if (hostBar) SGTabBarFeatureRestoreProxyHiddenViews(hostBar);
    [proxyBar removeFromSuperview];
    SGTabBarFeatureSetSharedGlassVisible(glass,YES);
}

void SGTabBarFeatureSetSharedGlassVisible(UIVisualEffectView *glass, BOOL visible) {
    if (glass) glass.hidden=!visible;
}

BOOL SGTabBarFeatureProxyMatchesVisibleIndices(UITabBar *proxyBar,
                                               NSArray<NSNumber *> *visibleIndices) {
    if (!proxyBar || !visibleIndices || proxyBar.items.count != visibleIndices.count) return NO;
    for (NSUInteger index=0; index<visibleIndices.count; index++) {
        UITabBarItem *item=proxyBar.items[index];
        if ((NSUInteger)item.tag != visibleIndices[index].unsignedIntegerValue) return NO;
    }
    return YES;
}

static BOOL SGTabBarFeatureVisibleIn(UIView *view, UIView *root) {
    for (UIView *current=view; current; current=current.superview) {
        if (current.hidden || current.alpha<0.1 || current.layer.hidden || current.layer.opacity<0.1) return NO;
        if (current==root) return YES;
    }
    return NO;
}

static void SGTabBarFeatureCollectVisibleLabels(UIView *root,
                                                UITabBar *proxyBar,
                                                NSMutableSet<NSString *> *labels,
                                                NSUInteger depth) {
    if (depth>9 || !SGTabBarFeatureVisibleIn(root,proxyBar)) return;
    if ([root isKindOfClass:UILabel.class]) {
        UILabel *label=(UILabel *)root;
        CGRect rect=[label convertRect:label.bounds toView:proxyBar];
        CGRect visible=CGRectIntersection(rect,proxyBar.bounds);
        if (label.text.length && label.textColor && CGColorGetAlpha(label.textColor.CGColor)>0.1 &&
            !CGRectIsNull(visible) && CGRectGetWidth(visible)>4 && CGRectGetHeight(visible)>4)
            [labels addObject:label.text];
    }
    for (UIView *child in root.subviews)
        SGTabBarFeatureCollectVisibleLabels(child,proxyBar,labels,depth+1);
}

NSString *SGTabBarFeatureProxyPresentationProblem(UITabBar *proxyBar, UITabBar *hostBar) {
    if (!proxyBar || !hostBar || !hostBar.window || proxyBar.window!=hostBar.window ||
        proxyBar.superview!=hostBar.superview) return @"代理未进入宿主窗口";
    if (!SGTabBarFeatureVisibleIn(hostBar,hostBar.window) ||
        !SGTabBarFeatureVisibleIn(proxyBar,hostBar.window) ||
        proxyBar.bounds.size.width<200 || proxyBar.bounds.size.height<40)
        return @"代理不可见或尺寸异常";

    CGRect frame=[proxyBar convertRect:proxyBar.bounds toView:hostBar.window];
    CGRect visible=CGRectIntersection(frame,hostBar.window.bounds);
    if (CGRectIsNull(visible) || CGRectGetWidth(visible)<frame.size.width*0.9 ||
        CGRectGetHeight(visible)<frame.size.height*0.8) return @"代理超出屏幕";

    NSMutableSet<NSString *> *labels=[NSMutableSet set];
    SGTabBarFeatureCollectVisibleLabels(proxyBar,proxyBar,labels,0);
    NSUInteger drawn=0;
    for (UITabBarItem *item in proxyBar.items)
        if (item.title.length && [labels containsObject:item.title]) drawn++;
    NSUInteger expected=proxyBar.items.count;
    if (expected<2 || expected>5 || drawn!=expected)
        return [NSString stringWithFormat:@"系统标签尚未绘制 %lu/%lu",
                (unsigned long)drawn,(unsigned long)expected];

    CGFloat row=MAX(28,proxyBar.bounds.size.height-proxyBar.safeAreaInsets.bottom);
    NSUInteger hits=0;
    CGRect platter=CGRectMake(0,0,proxyBar.bounds.size.width,row);
    for (UIView *child in proxyBar.subviews) {
        if ([NSStringFromClass(child.class) isEqual:@"UIKit._UITabBarItemPlatterView"]) {
            platter=[child convertRect:child.bounds toView:proxyBar];
            break;
        }
    }
    for (NSUInteger index=0; index<expected; index++) {
        CGPoint point=CGPointMake(CGRectGetMinX(platter)+CGRectGetWidth(platter)*(index+0.5)/expected,
                                  CGRectGetMidY(platter));
        UIView *hit=[proxyBar.superview hitTest:[proxyBar convertPoint:point toView:proxyBar.superview]
                                     withEvent:nil];
        if (hit && hit!=proxyBar && [hit isDescendantOfView:proxyBar]) hits++;
    }
    if (hits!=expected)
        return [NSString stringWithFormat:@"系统标签触摸路由 %lu/%lu",
                (unsigned long)hits,(unsigned long)expected];
    return nil;
}

static char SGTabBarProxyActiveKey;
static char SGTabBarProxyRetryKey;

BOOL SGTabBarFeatureProxyIsActive(UITabBar *hostBar) {
    return hostBar && [objc_getAssociatedObject(hostBar,&SGTabBarProxyActiveKey) boolValue];
}

void SGTabBarFeatureSetProxyActive(UITabBar *hostBar, BOOL active) {
    if (!hostBar) return;
    objc_setAssociatedObject(hostBar,&SGTabBarProxyActiveKey,active ? @YES : nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

BOOL SGTabBarFeatureProxyRetryPending(UITabBar *hostBar) {
    if (!hostBar) return NO;
    return [objc_getAssociatedObject(hostBar,&SGTabBarProxyRetryKey) doubleValue] > CACurrentMediaTime();
}

void SGTabBarFeatureScheduleProxyRetry(UITabBar *hostBar, NSTimeInterval delay) {
    if (!hostBar) return;
    NSTimeInterval safeDelay=MAX(0.0,delay);
    objc_setAssociatedObject(hostBar,&SGTabBarProxyRetryKey,
                             @(CACurrentMediaTime()+safeDelay),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void SGTabBarFeatureClearProxyRetry(UITabBar *hostBar) {
    if (!hostBar) return;
    objc_setAssociatedObject(hostBar,&SGTabBarProxyRetryKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

NSString *SGTabBarFeatureRecordProxyFailure(UITabBar *hostBar,
                                            NSString *reason,
                                            NSTimeInterval retryDelay) {
    SGTabBarFeatureSetProxyActive(hostBar,NO);
    SGTabBarFeatureScheduleProxyRetry(hostBar,retryDelay);
    NSString *detail=reason.length ? reason : @"未知验证错误";
    return [NSString stringWithFormat:@"已保留原底栏：%@",detail];
}

static char SGTabBarProxyBarKey;

UITabBar *SGTabBarFeatureProxyBar(UITabBar *hostBar) {
    if (!hostBar) return nil;
    id proxy=objc_getAssociatedObject(hostBar,&SGTabBarProxyBarKey);
    return [proxy isKindOfClass:UITabBar.class] ? proxy : nil;
}

void SGTabBarFeatureSetProxyBar(UITabBar *hostBar, UITabBar *proxyBar) {
    if (!hostBar) return;
    objc_setAssociatedObject(hostBar,&SGTabBarProxyBarKey,proxyBar,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
