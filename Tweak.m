#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <MediaPlayer/MediaPlayer.h>
#import "SGTheme.h"

#define SG_VERSION @"1.0.22"
static BOOL sgOption(NSString *key, BOOL fallback) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:key];
    return [value isKindOfClass:NSNumber.class] ? [value boolValue] : fallback;
}
static char sgStatusKey;
static NSString *sgLastStatus = @"等待底栏加载";
static BOOL sgStatus(UIView *bar, NSString *reason) {
    if (![objc_getAssociatedObject(bar,&sgStatusKey) isEqual:reason])
        objc_setAssociatedObject(bar,&sgStatusKey,reason,OBJC_ASSOCIATION_COPY_NONATOMIC);
    sgLastStatus = reason;
    return NO;
}
static void sgUpdateMini(UITabBar *bar);
static void sgWatchMini(UITabBar *bar);
static void sgRemoveMini(UIView *bar);
static void sgRefresh(UIView *v);

static char sgUserHiddenBar;
static char sgOriginal, sgGlass, sgPendingLayout, sgTabMaterial;
static IMP originalLayout, estLayout;
static Class estClass;
static char sgBackdropColors, sgBackdropHidden, sgApplying, sgProxyKey, sgProxyHidden, sgProxyActive, sgProxyRetry;
static NSHashTable<UITabBar *> *sgProxies;
static CGFloat sgParam(NSString *key, CGFloat fallback, CGFloat lo, CGFloat hi) { NSNumber *n = [[NSUserDefaults standardUserDefaults] objectForKey:key]; return n ? MIN(hi, MAX(lo, n.doubleValue)) : fallback; }
static BOOL sgEnabled(void) {
    NSNumber *enabled = [[NSUserDefaults standardUserDefaults] objectForKey:@"SodaGlass.enabled"];
    return !enabled || enabled.boolValue;
}
static BOOL sgTabEnabled(void) { return SGThemeEnabled(@"tab"); }
static BOOL sgIsESTabBar(UIView *view) {
    NSString *name = NSStringFromClass(view.class);
    return [name isEqualToString:@"ESTabBarController_swift.ESTabBar"] ||
           [name isEqualToString:@"_TtC24ESTabBarController_swift8ESTabBar"] ||
           (estClass && [view isKindOfClass:estClass]);
}
// Keep weak view references: no ownership of host view trees.
static NSMapTable *sgViewMap(UIView *bar, const void *key) {
    NSMapTable *map = objc_getAssociatedObject(bar, key);
    if (!map) {
        map = [NSMapTable weakToStrongObjectsMapTable];
        objc_setAssociatedObject(bar, key, map, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return map;
}
static void sgClearColor(UIView *bar, UIView *view) {
    UIColor *color = view.backgroundColor;
    if (!color || CGColorGetAlpha(color.CGColor) < 0.01) return;
    [sgViewMap(bar, &sgBackdropColors) setObject:color forKey:view];
    view.backgroundColor = UIColor.clearColor;
}
static void sgRestoreBackdrops(UIView *bar) {
    NSMapTable *colors = objc_getAssociatedObject(bar, &sgBackdropColors);
    for (UIView *view in colors.keyEnumerator) {
        if ([view.backgroundColor isEqual:UIColor.clearColor])
            view.backgroundColor = [colors objectForKey:view];
    }
    NSMapTable *hidden = objc_getAssociatedObject(bar, &sgBackdropHidden);
    for (UIView *view in hidden.keyEnumerator) {
        if (view.hidden) view.hidden = [[hidden objectForKey:view] boolValue];
    }
    objc_setAssociatedObject(bar, &sgBackdropColors, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bar, &sgBackdropHidden, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL sgMatchesBarGeometry(UIView *view, UIView *bar) {
    CGRect r = [view convertRect:view.bounds toView:bar];
    CGRect b = bar.bounds;
    if (r.size.width < b.size.width*0.9 || r.size.height < b.size.height*0.5 ||
        r.size.height > b.size.height*1.25 ||
        CGRectGetWidth(CGRectIntersection(r,b)) < b.size.width*0.85 ||
        CGRectGetHeight(CGRectIntersection(r,b)) < b.size.height*0.45) return NO;
    return YES;
}
static BOOL sgIsBackdrop(UIView *view, UIView *bar, UIView *glass) {
    if (view == glass || [view isKindOfClass:UIControl.class] || !sgMatchesBarGeometry(view, bar)) return NO;
    NSString *name = NSStringFromClass(view.class).lowercaseString;
    if ([name containsString:@"item"] || [name containsString:@"button"] ||
        [name containsString:@"content"] || [name containsString:@"container"] ||
        [name containsString:@"indicator"] || [name containsString:@"selection"]) return NO;
    return [name containsString:@"background"] || [name containsString:@"backdrop"] ||
        [view isKindOfClass:UIVisualEffectView.class] ||
        ([view isKindOfClass:UIImageView.class] && !view.userInteractionEnabled && view.subviews.count == 0);
}
static void sgSuppressBackdrops(UIView *bar, UIView *host, UIView *glass) {
    sgClearColor(bar, host);
    for (UIView *view in [host.subviews copy]) {
        if (view == bar || [bar isDescendantOfView:view] || view.hidden) continue;
        if (sgIsBackdrop(view, bar, glass)) {
            [sgViewMap(bar, &sgBackdropHidden) setObject:@NO forKey:view];
            view.hidden = YES;
        } else if (view.class == UIView.class && view.subviews.count == 0 &&
                   sgMatchesBarGeometry(view, bar)) {
            sgClearColor(bar, view);
        }
    }
}
// These four object fields and contentView are verified in SchubertAppStore 22.0.0.
static UIView *sgESTabField(UIView *bar, const char *name, Class expected) {
    if (!estClass || ![bar isKindOfClass:estClass]) return nil;
    if (![NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] isEqual:@"22.0.0"]) return nil;
    Ivar ivar = class_getInstanceVariable(estClass, name);
    if (!ivar) return nil;
    ptrdiff_t offset = ivar_getOffset(ivar);
    if (offset < 0 || (size_t)offset + sizeof(id) > class_getInstanceSize(bar.class)) return nil;
    id obj = object_getIvar(bar, ivar);
    if (![obj isKindOfClass:expected] || ![obj isDescendantOfView:bar]) return nil;
    return obj;
}
static UIView *sgDirectRoot(UIView *view, UIView *bar) {
    if (!view || ![view isDescendantOfView:bar]) return nil;
    while (view.superview && view.superview != bar) view = view.superview;
    return view.superview == bar ? view : nil;
}
static void sgHideESTabBackdrop(UIView *bar, UIView *view, UIView *content) {
    if (!view || view == content || [content isDescendantOfView:view] ||
        [view isKindOfClass:UIControl.class] || view.hidden) return;
    [sgViewMap(bar, &sgBackdropHidden) setObject:@NO forKey:view];
    view.hidden = YES;
}
static BOOL sgApplyExactESTabBackdrop(UIView *bar, UIVisualEffectView *glass) {
    UIView *bg = sgESTabField(bar, "backgroundView", UIView.class);
    UIView *content = sgESTabField(bar, "contentView", UIView.class);
    UIView *contentRoot = sgDirectRoot(content, bar);
    UIView *bgRoot = sgDirectRoot(bg, bar);
    if (!bg || !content || !contentRoot || !bgRoot || bg == content) return NO;
    sgClearColor(bar, bar);
    // Never hide a view that owns tab controls. Use named decorative fields only.
    sgClearColor(bar, bg);
    sgClearColor(bar, content);
    sgHideESTabBackdrop(bar, bg, content);
    sgHideESTabBackdrop(bar, sgESTabField(bar,"backgroundImageView", UIImageView.class), content);
    sgHideESTabBackdrop(bar, sgESTabField(bar,"backgroundEffectView", UIVisualEffectView.class), content);
    sgHideESTabBackdrop(bar, sgESTabField(bar,"shadowImageView", UIImageView.class), content);
    // UIKit's separate full-width background can also cover the material.
    for (UIView *child in [bar.subviews copy]) {
        NSString *name = NSStringFromClass(child.class);
        if (child != glass && ([child isKindOfClass:UIVisualEffectView.class] || [name isEqualToString:@"_UIBarBackground"] || [name isEqualToString:@"_UITabBarBackgroundView"]) &&
            sgMatchesBarGeometry(child,bar))
            sgHideESTabBackdrop(bar,child,content);
    }
    // The glass stays directly behind the original content (above decorative siblings).
    NSArray *children = bar.subviews;
    NSUInteger gi = [children indexOfObjectIdenticalTo:glass];
    NSUInteger ci = [children indexOfObjectIdenticalTo:contentRoot];
    UIView *anchor = contentRoot;
    for (UIView *child in children) {
        if ([child isKindOfClass:UIControl.class] ||
            [NSStringFromClass(child.class) containsString:@"ESTabBarItemContainer"]) {
            NSUInteger index = [children indexOfObjectIdenticalTo:child];
            if (index < ci) { ci = index; anchor = child; }
        }
    }
    if (ci != NSNotFound && (gi == NSNotFound || gi + 1 != ci))
        [bar insertSubview:glass belowSubview:anchor];
    return YES;
}
// A separate UIKit bar; it owns presentation only. The host owns every navigation action.
@interface SGNativeProxyBar : UITabBar <UITabBarDelegate>
@property(nonatomic,weak) UITabBar *hostBar;
@property(nonatomic,copy) NSArray<UIControl *> *hostControls;
@property(nonatomic,copy) NSArray<UITabBarItem *> *hostItems;
@end
static NSString *sgHideTabKey(NSUInteger i) { return [NSString stringWithFormat:@"SodaGlass.hide.tab.%lu",(unsigned long)i]; }
static NSArray<NSNumber *> *sgVisibleTabIndices(void) {
    NSMutableArray *indices=[NSMutableArray array];
    for (NSUInteger i=0;i<5;i++) if (!sgOption(sgHideTabKey(i),NO)) [indices addObject:@(i)];
    if (indices.count<1) [indices addObject:@4];
    return indices;
}
static UITabBarItem *sgProxyItemForHost(SGNativeProxyBar *proxy,NSUInteger index) {
    for (UITabBarItem *item in proxy.items) if ((NSUInteger)item.tag==index) return item;
    return nil;
}
static NSUInteger sgHostSelection(UITabBar *bar) {
    if (!bar.selectedItem) return NSNotFound;
    return [bar.items indexOfObjectIdenticalTo:bar.selectedItem];
}
static UIControlEvents sgHostEvent(UIControl *control) {
    UIControlEvents events = control.allControlEvents;
    if (events & UIControlEventTouchUpInside) return UIControlEventTouchUpInside;
    if (events & UIControlEventPrimaryActionTriggered) return UIControlEventPrimaryActionTriggered;
    return 0;
}
// Session-only counters; no text, touch coordinates or account data are exported.
static NSUInteger sgTapSamples,sgTapHits,sgDelegateCalls,sgForwarded,sgSwitchAttempts,sgSwitchConfirmed,sgSwitchUnconfirmed;
static IMP sgOriginalWindowEvent;
static char sgTouchSampleKey;
static void sgWindowEvent(UIWindow *window,SEL cmd,UIEvent *event) {
    if (event.type==UIEventTypeTouches && event.allTouches.count==1) {
        UITouch *touch=event.allTouches.anyObject;
        if (touch.phase==UITouchPhaseBegan) {
            objc_setAssociatedObject(touch,&sgTouchSampleKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            for (SGNativeProxyBar *proxy in sgProxies.allObjects) {
                UITabBar *host=proxy.hostBar;
                if (proxy.window!=window || proxy.hidden || proxy.alpha<0.05 || ![objc_getAssociatedObject(host,&sgProxyActive) boolValue]) continue;
                UIView *platter=nil;
                for (UIView *child in proxy.subviews) if ([NSStringFromClass(child.class) isEqual:@"UIKit._UITabBarItemPlatterView"]) { platter=child; break; }
                if (!platter) continue;
                CGPoint p=[touch locationInView:window];
                if (!CGRectContainsPoint([platter convertRect:platter.bounds toView:window],p)) continue;
                BOOL hit=touch.view && (touch.view==proxy || [touch.view isDescendantOfView:proxy]);
                objc_setAssociatedObject(touch,&sgTouchSampleKey,@[@(touch.timestamp),[NSValue valueWithCGPoint:p],@(hit)],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                break;
            }
        } else if (touch.phase==UITouchPhaseEnded || touch.phase==UITouchPhaseCancelled) {
            NSArray *sample=objc_getAssociatedObject(touch,&sgTouchSampleKey);
            if (sample && touch.phase==UITouchPhaseEnded) {
                CGPoint a=[sample[1] CGPointValue],b=[touch locationInView:window];
                if (touch.timestamp-[sample[0] doubleValue]<=0.6 && hypot(a.x-b.x,a.y-b.y)<=12) {
                    sgTapSamples++; if ([sample[2] boolValue]) sgTapHits++;
                }
            }
            objc_setAssociatedObject(touch,&sgTouchSampleKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    ((void(*)(id,SEL,UIEvent *))sgOriginalWindowEvent)(window,cmd,event);
}
static NSString *sgInteractionReport(void) {
    return [NSString stringWithFormat:@"===== INTERACTION (本次运行/离线) =====\n底栏短触样本=%lu 路由命中=%lu 命中率=%@\nUIKit选择回调=%lu 原事件转发=%lu\n切换请求=%lu 选中确认=%lu 未确认=%lu 待确认=%lu\n说明：路由命中非业务成功；选中确认非页面渲染验证。重复点击不计切换。\n",
        (unsigned long)sgTapSamples,(unsigned long)sgTapHits,sgTapSamples?[NSString stringWithFormat:@"%.2f%%",100.0*sgTapHits/sgTapSamples]:@"无样本",
        (unsigned long)sgDelegateCalls,(unsigned long)sgForwarded,(unsigned long)sgSwitchAttempts,(unsigned long)sgSwitchConfirmed,(unsigned long)sgSwitchUnconfirmed,(unsigned long)(sgSwitchAttempts-sgSwitchConfirmed-sgSwitchUnconfirmed)];
}
@implementation SGNativeProxyBar
- (UIEdgeInsets)safeAreaInsets {
    UIEdgeInsets insets = [super safeAreaInsets];
    insets.bottom = MAX(insets.bottom, self.hostBar.safeAreaInsets.bottom);
    return insets;
}
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
    sgDelegateCalls++;
    if (![self.items containsObject:item]) return;
    NSUInteger index = (NSUInteger)item.tag;
    UITabBar *host = self.hostBar;
    if (!host || ![objc_getAssociatedObject(host,&sgProxyActive) boolValue] || index >= self.hostControls.count || index >= self.hostItems.count || index >= host.items.count ||
        host.items[index] != self.hostItems[index]) return;
    UIControl *control = self.hostControls[index];
    UIControlEvents event = sgHostEvent(control);
    if (event && control.enabled && [control isDescendantOfView:host]) {
        BOOL switching=sgHostSelection(host)!=index;
        sgForwarded++;
        if (switching) sgSwitchAttempts++;
        [control sendActionsForControlEvents:event];
        if (switching) {
            __weak UITabBar *weakHost=host;
            if (sgHostSelection(host)==index) sgSwitchConfirmed++;
            else dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
                if (weakHost && sgHostSelection(weakHost)==index) sgSwitchConfirmed++; else sgSwitchUnconfirmed++;
            });
        }
    }
    // The app may reject selection or use the center slot to play/pause.
    NSUInteger selected = sgHostSelection(host);
    self.selectedItem = sgProxyItemForHost(self,selected);
    [host setNeedsLayout];
}
@end
static void sgFindESTabControls(UIView *root, NSMutableArray<UIControl *> *result, NSUInteger depth) {
    if (depth > 5 || result.count > 5 || [root isKindOfClass:SGNativeProxyBar.class]) return;
    NSString *name = NSStringFromClass(root.class);
    if ([root isKindOfClass:UIControl.class] &&
        ([name isEqualToString:@"ESTabBarController_swift.ESTabBarItemContainer"] ||
         [name isEqualToString:@"_TtC24ESTabBarController_swift21ESTabBarItemContainer"])) {
        [result addObject:(UIControl *)root];
        return;
    }
    for (UIView *child in root.subviews) sgFindESTabControls(child,result,depth+1);
}
static char sgItemGlassKey;
static void sgDecorateESTabControls(UIView *bar, BOOL enabled) {
    NSMutableArray<UIControl *> *controls=[NSMutableArray array];
    sgFindESTabControls(bar,controls,0);
    if (controls.count!=5) return;
    for (UIControl *control in controls) {
        UIVisualEffectView *itemGlass=objc_getAssociatedObject(control,&sgItemGlassKey);
        if (!enabled) {
            [itemGlass removeFromSuperview];
            objc_setAssociatedObject(control,&sgItemGlassKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            continue;
        }
        if (!itemGlass) {
            UIVisualEffect *effect=SGThemeEffect();
            if (!effect) continue;
            itemGlass=[[UIVisualEffectView alloc] initWithEffect:effect];
            itemGlass.userInteractionEnabled=NO;
            itemGlass.accessibilityElementsHidden=YES;
            itemGlass.layer.cornerCurve=kCACornerCurveContinuous;
            itemGlass.layer.masksToBounds=YES;
            objc_setAssociatedObject(control,&sgItemGlassKey,itemGlass,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [control insertSubview:itemGlass atIndex:0];
        } else itemGlass.effect=SGThemeEffect();
        CGRect b=CGRectInset(control.bounds,3,5);
        if (b.size.width<20 || b.size.height<20) b=control.bounds;
        itemGlass.frame=b;
        itemGlass.layer.cornerRadius=MIN(CGRectGetHeight(b)*0.5,22);
        itemGlass.alpha=control.selected?1.0:0.72;
    }
}

static void sgRestoreProxy(UIView *bar) {
    sgRemoveMini(bar);
    objc_setAssociatedObject(bar,&sgProxyActive,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMapTable *saved = objc_getAssociatedObject(bar,&sgProxyHidden);
    for (UIView *view in saved.keyEnumerator) {
        if (view.hidden) view.hidden = [[saved objectForKey:view] boolValue];
    }
    objc_setAssociatedObject(bar,&sgProxyHidden,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [objc_getAssociatedObject(bar,&sgProxyKey) removeFromSuperview];
    objc_setAssociatedObject(bar,&sgProxyKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIView *glass = objc_getAssociatedObject(bar,&sgGlass);
    if (glass.hidden) glass.hidden = NO;
}
static void sgProxyHide(UIView *bar, UIView *view) {
    if (!view.hidden) {
        [sgViewMap(bar,&sgProxyHidden) setObject:@NO forKey:view];
        view.hidden = YES;
    }
}
static BOOL sgSameObjects(NSArray *a, NSArray *b) {
    if (a.count != b.count) return NO;
    for (NSUInteger i=0;i<a.count;i++) if (a[i] != b[i]) return NO;
    return YES;
}
// A proxy is NOT active merely because its five model objects exist.
static BOOL sgVisibleIn(UIView *v, UIView *root) {
    for (UIView *p=v;p;p=p.superview) {
        if (p.hidden || p.alpha<0.1 || p.layer.hidden || p.layer.opacity<0.1) return NO;
        if (p==root) return YES;
    }
    return NO;
}
static void sgVisibleLabels(UIView *root, SGNativeProxyBar *proxy, NSMutableSet<NSString *> *labels, NSUInteger depth) {
    if (depth>9 || !sgVisibleIn(root,proxy)) return;
    if ([root isKindOfClass:UILabel.class]) {
        UILabel *label=(UILabel *)root;
        CGRect r=[label convertRect:label.bounds toView:proxy];
        CGRect visible=CGRectIntersection(r,proxy.bounds);
        if (label.text.length && label.textColor && CGColorGetAlpha(label.textColor.CGColor)>0.1 &&
            !CGRectIsNull(visible) && CGRectGetWidth(visible)>4 && CGRectGetHeight(visible)>4)
            [labels addObject:label.text];
    }
    for (UIView *child in root.subviews) sgVisibleLabels(child,proxy,labels,depth+1);
}
static NSString *sgProxyProblem(SGNativeProxyBar *proxy) {
    UITabBar *host=proxy.hostBar;
    if (!host || !host.window || proxy.window!=host.window || proxy.superview!=host.superview)
        return @"代理未进入宿主窗口";
    if (!sgVisibleIn(host,host.window) || !sgVisibleIn(proxy,host.window) || proxy.bounds.size.width<200 || proxy.bounds.size.height<40)
        return @"代理不可见或尺寸异常";
    CGRect frame=[proxy convertRect:proxy.bounds toView:host.window];
    CGRect visible=CGRectIntersection(frame,host.window.bounds);
    if (CGRectIsNull(visible) || CGRectGetWidth(visible)<frame.size.width*0.9 || CGRectGetHeight(visible)<frame.size.height*0.8)
        return @"代理超出屏幕";
    NSMutableSet *labels=[NSMutableSet set];
    sgVisibleLabels(proxy,proxy,labels,0);
    NSUInteger count=0;
    for (UITabBarItem *item in proxy.items) if (item.title.length && [labels containsObject:item.title]) count++;
    NSUInteger expected=proxy.items.count;
    if (expected<2 || expected>5 || count!=expected) return [NSString stringWithFormat:@"系统标签尚未绘制 %lu/%lu",(unsigned long)count,(unsigned long)expected];
    // The parent must actually route touches into the new bar. Never synthesize a touch.
    CGFloat row=MAX(28,proxy.bounds.size.height-proxy.safeAreaInsets.bottom);
    NSUInteger hits=0;
    CGRect platter=CGRectMake(0,0,proxy.bounds.size.width,row);
    for (UIView *child in proxy.subviews) if ([NSStringFromClass(child.class) isEqual:@"UIKit._UITabBarItemPlatterView"]) { platter=[child convertRect:child.bounds toView:proxy]; break; }
    for (NSUInteger i=0;i<expected;i++) {
        CGPoint point=CGPointMake(CGRectGetMinX(platter)+CGRectGetWidth(platter)*(i+0.5)/expected,CGRectGetMidY(platter));
        UIView *hit=[proxy.superview hitTest:[proxy convertPoint:point toView:proxy.superview] withEvent:nil];
        if (hit && hit!=proxy && [hit isDescendantOfView:proxy]) hits++;
    }
    if (hits!=expected) return [NSString stringWithFormat:@"系统标签触摸路由 %lu/%lu",(unsigned long)hits,(unsigned long)expected];
    return nil;
}
static BOOL sgProxyFail(UITabBar *bar, NSString *reason) {
    objc_setAssociatedObject(bar,&sgProxyRetry,@(CACurrentMediaTime()+4.0),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return sgStatus(bar,[NSString stringWithFormat:@"已保留原底栏：%@",reason]);
}
// Match the system platter, not its expanding selection lens.
static BOOL sgAlignProxyGlass(UITabBar *bar, SGNativeProxyBar *proxy) {
    UIVisualEffectView *glass=objc_getAssociatedObject(bar,&sgGlass);
    if (!glass || glass.superview!=bar) return NO;
    for (UIView *child in proxy.subviews) {
        if (![NSStringFromClass(child.class) isEqualToString:@"UIKit._UITabBarItemPlatterView"]) continue;
        if (!sgVisibleIn(child,proxy)) continue;
        CGRect r=[child convertRect:child.bounds toView:bar];
        if (CGRectGetWidth(r)<MIN(bar.bounds.size.width*0.65,proxy.items.count*44.0) || CGRectGetWidth(r)>bar.bounds.size.width ||
            CGRectGetHeight(r)<40 || CGRectGetHeight(r)>80 || !CGRectContainsRect(CGRectInset(bar.bounds,-1,-1),r)) continue;
        if (!CGRectEqualToRect(glass.frame,r)) glass.frame=r;
        glass.layer.cornerRadius=CGRectGetHeight(r)*0.5;
        return YES;
    }
    return NO;
}
static BOOL sgApplyNativeProxy(UITabBar *bar) {
    if (!sgOption(@"SodaGlass.experimentalProxy",NO) && sgVisibleTabIndices().count==5) return sgStatus(bar,@"原生底栏代理未需要");
    if ([objc_getAssociatedObject(bar,&sgProxyRetry) doubleValue]>CACurrentMediaTime()) return NO;
    UIView *parent=bar.superview;
    if (!parent || !sgVisibleIn(bar,bar.window)) return sgStatus(bar,@"宿主底栏当前不可见");
    if (@available(iOS 26.0,*)) {} else return sgStatus(bar,@"系统低于 iOS 26");
    if (![NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] isEqual:@"22.0.0"])
        return sgStatus(bar,@"未验证的宿主版本");
    if (bar.items.count != 5) return sgStatus(bar,[NSString stringWithFormat:@"宿主标签数 %lu/5",(unsigned long)bar.items.count]);
    if (sgHostSelection(bar) >= 5) return sgStatus(bar,@"宿主没有可确认的选中标签");
    if (bar.effectiveUserInterfaceLayoutDirection != UIUserInterfaceLayoutDirectionLeftToRight)
        return sgStatus(bar,@"暂不支持从右向左排列");
    // Only the verified five actual ESTabBar controls; no guessed selectors or synthetic touch events.
    NSMutableArray<UIControl *> *controls = [NSMutableArray array];
    sgFindESTabControls(bar,controls,0);
    if (controls.count != 5) return sgStatus(bar,[NSString stringWithFormat:@"识别到 %lu/5 个宿主按钮",(unsigned long)controls.count]);
    [controls sortUsingComparator:^NSComparisonResult(UIControl *a, UIControl *b) {
        CGFloat ax=CGRectGetMidX([a convertRect:a.bounds toView:bar]);
        CGFloat bx=CGRectGetMidX([b convertRect:b.bounds toView:bar]);
        return ax < bx ? NSOrderedAscending : ax > bx ? NSOrderedDescending : NSOrderedSame;
    }];
    NSMapTable *alreadyHidden = objc_getAssociatedObject(bar,&sgProxyHidden);
    CGFloat lastX = -CGFLOAT_MAX;
    for (UIControl *c in controls) {
        CGRect r = [c convertRect:c.bounds toView:bar];
        if (!sgHostEvent(c)) return sgStatus(bar,[NSString stringWithFormat:@"宿主按钮未注册可转发事件：%lu",(unsigned long)[controls indexOfObjectIdenticalTo:c]]);
        if (c.bounds.size.width < 20 || c.bounds.size.height < 20 ||
            CGRectGetMidX(r) <= lastX || (c.hidden && ![alreadyHidden objectForKey:c]))
            return sgStatus(bar,@"宿主按钮尚未布局或已有隐藏项");
        lastX=CGRectGetMidX(r);
    }
    SGNativeProxyBar *proxy = objc_getAssociatedObject(bar,&sgProxyKey);
    BOOL needsValidation = ![objc_getAssociatedObject(bar,&sgProxyActive) boolValue];
    if (!proxy) {
        needsValidation=YES;
        proxy = [[SGNativeProxyBar alloc] initWithFrame:[bar convertRect:bar.bounds toView:parent]];
        proxy.hostBar = bar;
        proxy.delegate = proxy;
        proxy.tintColor = UIColor.labelColor;
        proxy.unselectedItemTintColor = UIColor.secondaryLabelColor;
        proxy.backgroundColor = UIColor.clearColor;
        UITabBarAppearance *transparent = [proxy.standardAppearance copy];
        [transparent configureWithTransparentBackground];
        proxy.standardAppearance = transparent;
        proxy.scrollEdgeAppearance = transparent;
        proxy.overrideUserInterfaceStyle=bar.traitCollection.userInterfaceStyle;
        if (!sgProxies) sgProxies=[NSHashTable weakObjectsHashTable];
        [sgProxies addObject:proxy];
        objc_setAssociatedObject(bar,&sgProxyKey,proxy,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [parent insertSubview:proxy aboveSubview:bar];
    }
    NSArray *visibleIndices=sgVisibleTabIndices();
    NSMutableArray *currentIndices=[NSMutableArray array];
    for (UITabBarItem *item in proxy.items) [currentIndices addObject:@(item.tag)];
    if (!sgSameObjects(proxy.hostControls,controls) || !sgSameObjects(proxy.hostItems,bar.items) || ![currentIndices isEqual:visibleIndices]) {
        needsValidation=YES;
        // Restore the old controls before binding replacements.
        NSMapTable *saved = objc_getAssociatedObject(bar,&sgProxyHidden);
        for (UIView *view in saved.keyEnumerator) if (view.hidden) view.hidden = [[saved objectForKey:view] boolValue];
        objc_setAssociatedObject(bar,&sgProxyHidden,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(bar,&sgProxyActive,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        proxy.hostControls = controls;
        proxy.hostItems = bar.items;
        NSMutableArray *items = [NSMutableArray array];
        NSArray *fallback = @[@"square.grid.2x2", @"waveform", @"music.note", @"gift", @"person.crop.circle"];
        NSArray *labels = @[@"发现", @"听抖音", @"音乐", @"福利", @"我的"];
        for (NSNumber *index in visibleIndices) {
            NSUInteger i=index.unsignedIntegerValue;
            UITabBarItem *source = bar.items[i];
            UIImage *image = source.image ?: [UIImage systemImageNamed:fallback[i]];
            UITabBarItem *item = [[UITabBarItem alloc] initWithTitle:source.title.length ? source.title : labels[i]
                                                            image:image selectedImage:source.selectedImage ?: image];
            item.tag = i;
            [items addObject:item];
        }
        [proxy setItems:items animated:NO];
    }
    for (UITabBarItem *item in proxy.items) {
        NSUInteger i=(NSUInteger)item.tag;
        UITabBarItem *source = bar.items[i];
        if (source.title.length && ![item.title isEqual:source.title]) item.title=source.title;
        if (source.image && ![item.image isEqual:source.image]) item.image=source.image;
        if (source.selectedImage && ![item.selectedImage isEqual:source.selectedImage]) item.selectedImage=source.selectedImage;
        if (!((item.badgeValue==source.badgeValue)||[item.badgeValue isEqual:source.badgeValue])) item.badgeValue=source.badgeValue;
        if (item.enabled!=source.enabled) item.enabled=source.enabled;
    }
    NSUInteger selected=sgHostSelection(bar);
    UITabBarItem *selectedProxy=sgProxyItemForHost(proxy,selected);
    if (proxy.selectedItem!=selectedProxy) proxy.selectedItem=selectedProxy;
    // UIKit determines material, selection lens and internal margins; no faux capsule overlays.
    if (proxy.superview!=parent) { needsValidation=YES; [parent insertSubview:proxy aboveSubview:bar]; }
    CGRect frame=[bar convertRect:bar.bounds toView:parent];
    if (!CGRectEqualToRect(proxy.frame,frame)) { needsValidation=YES; proxy.frame=frame; }
    if ([parent.subviews indexOfObjectIdenticalTo:proxy]<[parent.subviews indexOfObjectIdenticalTo:bar])
        [parent insertSubview:proxy aboveSubview:bar];
    if (needsValidation) {
        [proxy setNeedsLayout]; [proxy layoutIfNeeded];
        NSString *problem=sgProxyProblem(proxy);
        if (problem) return sgProxyFail(bar,problem);
    }
    objc_setAssociatedObject(bar,&sgProxyActive,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIControl *control in controls) sgProxyHide(bar,control);
    for (UIView *child in [bar.subviews copy]) {
        NSString *name=NSStringFromClass(child.class);
        if ([name isEqualToString:@"UITabBarButton"] || [name isEqualToString:@"_UITabBarButton"])
            sgProxyHide(bar,child);
    }
    UIView *glass=objc_getAssociatedObject(bar,&sgGlass);
    // Keep the shared material behind the proxy; UIKit supplies only its native selection UI.
    BOOL floatingGlass=sgOption(@"SodaGlass.experimentalProxy",NO);
    if (glass) glass.hidden=!floatingGlass;
    BOOL aligned=floatingGlass ? sgAlignProxyGlass(bar,proxy) : YES;
    sgStatus(bar,aligned?[NSString stringWithFormat:@"%@：%lu 个标签通过检查，原始索引=%@",floatingGlass?@"悬浮液态玻璃 + UIKit 重排":@"透明底栏 + UIKit 重排",(unsigned long)visibleIndices.count,visibleIndices]:@"原生 UIKit 交互 + 共享玻璃：等待尺寸对齐");
    sgWatchMini(bar);
    if (!sgOption(@"SodaGlass.mini",NO)) sgRemoveMini(bar);
    return YES;
}
// Opt-in accessory: public Now Playing metadata only, no playback or network hooks.
static char sgMiniKey, sgMiniStatusKey;
static NSHashTable<UITabBar *> *sgMiniBars;
@interface SGTrackAccessory : UIControl
@property(nonatomic,weak) UITabBar *hostBar;
@property(nonatomic,strong) UIVisualEffectView *material;
@property(nonatomic,strong) UILabel *titleLabel;
@property(nonatomic,strong) UILabel *artistLabel;
@property(nonatomic,strong) UIImageView *cover;
@property(nonatomic,strong) UIImageView *arrow;
@property(nonatomic,strong) MPMediaItemArtwork *artwork;
@property(nonatomic,copy) NSString *trackKey;
- (void)applyInfo:(NSDictionary *)info;
@end
@implementation SGTrackAccessory
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        Class cls=NSClassFromString(@"UIGlassEffect");
        SEL selector=NSSelectorFromString(@"effectWithStyle:");
        UIVisualEffect *effect=[cls respondsToSelector:selector] ? ((id(*)(id,SEL,NSInteger))objc_msgSend)(cls,selector,0) : nil;
        _material=[[UIVisualEffectView alloc] initWithEffect:effect ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
        _material.userInteractionEnabled=NO;
        _material.clipsToBounds=YES;
        _material.layer.cornerRadius=20;
        [self addSubview:_material];
        _cover=[UIImageView new]; _cover.contentMode=UIViewContentModeScaleAspectFill;
        _cover.clipsToBounds=YES; _cover.layer.cornerRadius=9;
        _titleLabel=[UILabel new]; _titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        _artistLabel=[UILabel new]; _artistLabel.font=[UIFont systemFontOfSize:12];
        _titleLabel.textColor=UIColor.labelColor; _artistLabel.textColor=UIColor.secondaryLabelColor;
        _arrow=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.up"]];
        _arrow.tintColor=UIColor.secondaryLabelColor; _arrow.contentMode=UIViewContentModeScaleAspectFit;
        for (UIView *view in @[_cover,_titleLabel,_artistLabel,_arrow]) { view.userInteractionEnabled=NO; [_material.contentView addSubview:view]; }
        self.isAccessibilityElement=YES; self.accessibilityTraits=UIAccessibilityTraitButton;
        self.accessibilityHint=@"打开音乐页面";
        [self addTarget:self action:@selector(openMusic) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.material.frame=self.bounds;
    CGFloat h=self.bounds.size.height, w=self.bounds.size.width;
    self.cover.frame=CGRectMake(9,7,h-14,h-14);
    CGFloat x=h+4;
    self.titleLabel.frame=CGRectMake(x,6,MAX(0,w-x-38),22);
    self.artistLabel.frame=CGRectMake(x,27,MAX(0,w-x-38),18);
    self.arrow.frame=CGRectMake(w-31,(h-16)/2,16,16);
}
- (void)applyInfo:(NSDictionary *)info {
    NSString *title=[info[MPMediaItemPropertyTitle] isKindOfClass:NSString.class] ? info[MPMediaItemPropertyTitle] : @"";
    NSString *artist=[info[MPMediaItemPropertyArtist] isKindOfClass:NSString.class] ? info[MPMediaItemPropertyArtist] : @"";
    self.titleLabel.text=title; self.artistLabel.text=artist;
    self.accessibilityLabel=[NSString stringWithFormat:@"%@ %@",title,artist];
    MPMediaItemArtwork *art=[info[MPMediaItemPropertyArtwork] isKindOfClass:MPMediaItemArtwork.class] ? info[MPMediaItemPropertyArtwork] : nil;
    NSString *key=[NSString stringWithFormat:@"%@|%@",title,artist];
    if (art!=self.artwork || ![key isEqual:self.trackKey]) {
        self.artwork=art; self.trackKey=key;
        self.cover.image=[art imageWithSize:CGSizeMake(88,88)] ?: [UIImage systemImageNamed:@"music.note"];
    }
}
- (void)openMusic {
    UITabBar *bar=self.hostBar;
    SGNativeProxyBar *proxy=bar ? objc_getAssociatedObject(bar,&sgProxyKey) : nil;
    if (proxy.hostControls.count!=5 || proxy.hostItems.count!=5 || bar.items.count!=5 || sgHostSelection(bar)>=5 || sgHostSelection(bar)==2) return;
    UIControl *center=proxy.hostControls[2];
    if (proxy.hostItems[2]!=bar.items[2] || !center.enabled || ![center isDescendantOfView:bar]) return;
    UIControlEvents event=sgHostEvent(center);
    if (event) [center sendActionsForControlEvents:event];
    [bar setNeedsLayout];
}
@end
static void sgRemoveMini(UIView *bar) {
    [objc_getAssociatedObject(bar,&sgMiniKey) removeFromSuperview];
    objc_setAssociatedObject(bar,&sgMiniKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL sgBarVisible(UIView *bar) {
    UIWindow *w=bar.window;
    if (!w || !w.isKeyWindow || w.windowScene.activationState!=UISceneActivationStateForegroundActive) return NO;
    if (w.rootViewController.presentedViewController) return NO;
    for (UIResponder *r=bar.nextResponder;r;r=r.nextResponder)
        if ([r isKindOfClass:UIViewController.class] && ((UIViewController *)r).presentedViewController) return NO;
    for (UIView *v=bar; v; v=v.superview) if (v.hidden || v.alpha<0.95) return NO;
    CGRect r=[bar convertRect:bar.bounds toView:w];
    return CGRectGetMaxY(r) >= CGRectGetMaxY(w.bounds)-12 && CGRectGetMaxY(r)<=CGRectGetMaxY(w.bounds)+12
       && CGRectGetWidth(r)>=CGRectGetWidth(w.bounds)*0.85;
}
static void sgWatchMini(UITabBar *bar) {
    if (!sgMiniBars) sgMiniBars=[NSHashTable weakObjectsHashTable];
    if (![sgMiniBars containsObject:bar]) {
        [sgMiniBars addObject:bar];
        sgUpdateMini(bar);
    }
}
static void sgUpdateMini(UITabBar *bar) {
    objc_setAssociatedObject(bar,&sgMiniStatusKey,@"稳定性版本暂停",OBJC_ASSOCIATION_COPY_NONATOMIC);
    sgRemoveMini(bar);
}
static void sgRestore(UITabBar *bar) {
    sgRestoreProxy(bar);
    NSArray *saved = objc_getAssociatedObject(bar, &sgOriginal);
    if (!saved) return;
    bar.standardAppearance = saved[0];
    if (@available(iOS 15.0, *)) bar.scrollEdgeAppearance = saved[1] == NSNull.null ? nil : saved[1];
    [objc_getAssociatedObject(bar, &sgGlass) removeFromSuperview];
    objc_setAssociatedObject(bar, &sgGlass, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bar, &sgOriginal, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void sgUpdateTabMaterial(UIVisualEffectView *glass) {
    NSNumber *mode=@([([NSUserDefaults.standardUserDefaults objectForKey:@"SodaGlass.material"] ?: @2) integerValue]);
    if (![objc_getAssociatedObject(glass,&sgTabMaterial) isEqual:mode]) {
        glass.effect=SGThemeEffect();
        objc_setAssociatedObject(glass,&sgTabMaterial,mode,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void sgGeometry(UIView *bar, UIVisualEffectView *glass) {
        sgUpdateTabMaterial(glass);
        CGFloat h = MAX(32, bar.bounds.size.height - bar.safeAreaInsets.bottom);
        CGFloat inset = sgParam(@"SodaGlass.inset", 12, 0, 30);
        CGFloat lift = sgParam(@"SodaGlass.lift", 4, 0, 12);
        CGRect frame = CGRectMake(inset, 2, MAX(1, bar.bounds.size.width - inset*2), MAX(1,h-lift));
        CGFloat radius = sgParam(@"SodaGlass.radius", 24, 10, 36), alpha = sgParam(@"SodaGlass.alpha", 1, 0.4, 1);
        SGNativeProxyBar *proxy=objc_getAssociatedObject(bar,&sgProxyKey);
        BOOL aligned=[bar isKindOfClass:UITabBar.class] && [objc_getAssociatedObject(bar,&sgProxyActive) boolValue] && proxy && sgAlignProxyGlass((UITabBar *)bar,proxy);
        if (!aligned) {
            if (!CGRectEqualToRect(glass.frame,frame)) glass.frame=frame;
            if (fabs(glass.layer.cornerRadius-radius)>0.01) glass.layer.cornerRadius=radius;
        }
        glass.layer.cornerCurve=kCACornerCurveContinuous;
        if (fabs(glass.alpha-alpha)>0.01) glass.alpha=alpha;
}
static IMP lunaLayout;
static char lunaTarget;
static void sgCustom(UIView *bar) {
    UIVisualEffectView *glass = objc_getAssociatedObject(bar, &sgGlass);
    if (!sgTabEnabled() || !bar.window) {
        sgRestoreBackdrops(bar);
        [glass removeFromSuperview];
        objc_setAssociatedObject(bar, &sgGlass, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!glass) {
        UIVisualEffect *effect = SGThemeEffect();
        if (!effect) return;
        glass = [[UIVisualEffectView alloc] initWithEffect:effect];
        glass.userInteractionEnabled = NO;
        glass.accessibilityElementsHidden = YES;
        glass.clipsToBounds = YES;
        objc_setAssociatedObject(bar,&sgGlass,glass,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [bar insertSubview:glass atIndex:0];
    }
    sgGeometry(bar,glass);
}
static void sgLunaLayout(UIViewController *controller, SEL cmd) {
    ((void (*)(id,SEL))lunaLayout)(controller,cmd);
    SEL getter = NSSelectorFromString(@"tabbarView");
    if (![controller respondsToSelector:getter]) return;
    UIView *bar = ((id (*)(id,SEL))objc_msgSend)(controller,getter);
    if (![bar isKindOfClass:UIView.class] || [bar isKindOfClass:UITabBar.class]) return;
    if (bar.bounds.size.height < 30 || bar.bounds.size.height > 150 || !bar.window) return;
    CGRect rect = [bar convertRect:bar.bounds toView:bar.window];
    if (CGRectGetMaxY(rect) < CGRectGetMaxY(bar.window.bounds)-100 || rect.size.width < bar.window.bounds.size.width*0.65) return;
    objc_setAssociatedObject(bar,&lunaTarget,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if ([objc_getAssociatedObject(bar,&sgPendingLayout) boolValue]) return;
    objc_setAssociatedObject(bar,&sgPendingLayout,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakBar=bar;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *target=weakBar;
        if (!target) return;
        @try { if (target.window) { sgCustom(target); UIVisualEffectView *pane=objc_getAssociatedObject(target,&sgGlass); if (pane) { sgClearColor(target,target); sgStatus(target,@"Luna 底栏已装配玻璃"); } } }
        @finally { objc_setAssociatedObject(target,&sgPendingLayout,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    });
}
static void sgApplyUIKit(UITabBar *bar, BOOL custom) {
    if (!sgTabEnabled() || !bar.window || (!custom && bar.items.count < 2)) { sgRestore(bar); return; }
    if (@available(iOS 26.0, *)) {
        UIVisualEffectView *glass = objc_getAssociatedObject(bar, &sgGlass);
        if (!glass) {
            UIVisualEffect *effect = SGThemeEffect();
            if (!effect) return;
            objc_setAssociatedObject(bar, &sgOriginal, @[ [bar.standardAppearance copy], bar.scrollEdgeAppearance ? [bar.scrollEdgeAppearance copy] : NSNull.null ], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            UITabBarAppearance *appearance = [bar.standardAppearance copy];
            [appearance configureWithTransparentBackground];
            bar.standardAppearance = appearance;
            bar.scrollEdgeAppearance = appearance;
            glass = [[UIVisualEffectView alloc] initWithEffect:effect];
            glass.userInteractionEnabled = NO;
            glass.accessibilityElementsHidden = YES;
            glass.layer.cornerRadius = 24;
            glass.layer.masksToBounds = YES;
            objc_setAssociatedObject(bar, &sgGlass, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [bar insertSubview:glass atIndex:0];
        }
        sgGeometry(bar, glass);
        if (!custom && bar.subviews.firstObject != glass) [bar sendSubviewToBack:glass];
    }
}
static char sgHostLens;
static void sgUpdateHostLens(UIView *bar, UIVisualEffectView *glass) {
    UIView *lens=objc_getAssociatedObject(glass,&sgHostLens);
    if (![bar isKindOfClass:UITabBar.class]) { [lens removeFromSuperview]; return; }
    NSMutableArray<UIControl *> *controls=[NSMutableArray array];
    sgFindESTabControls(bar,controls,0);
    NSUInteger index=sgHostSelection((UITabBar *)bar);
    if (controls.count!=5 || index>=5) { [lens removeFromSuperview]; return; }
    [controls sortUsingComparator:^NSComparisonResult(UIControl *a, UIControl *b) {
        CGFloat x=CGRectGetMidX([a convertRect:a.bounds toView:bar]), y=CGRectGetMidX([b convertRect:b.bounds toView:bar]);
        return x<y ? NSOrderedAscending : x>y ? NSOrderedDescending : NSOrderedSame;
    }];
    CGRect r=[controls[index] convertRect:controls[index].bounds toView:glass.contentView];
    r=CGRectIntersection(CGRectInset(r,3,3),CGRectInset(glass.contentView.bounds,3,3));
    if (CGRectIsEmpty(r) || CGRectIsNull(r)) { [lens removeFromSuperview]; return; }
    if (!lens) {
        lens=[UIView new]; lens.userInteractionEnabled=NO; lens.accessibilityElementsHidden=YES;
        lens.backgroundColor=[UIColor.whiteColor colorWithAlphaComponent:0.13];
        lens.layer.cornerCurve=kCACornerCurveContinuous;
        objc_setAssociatedObject(glass,&sgHostLens,lens,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL fresh=lens.superview!=glass.contentView;
    if (fresh) [glass.contentView addSubview:lens];
    if (fresh || !CGRectEqualToRect(lens.frame,r)) {
        void (^change)(void)=^{ lens.frame=r; lens.layer.cornerRadius=CGRectGetHeight(r)*0.5; };
        if (fresh || UIAccessibilityIsReduceMotionEnabled()) change();
        else [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction animations:change completion:nil];
    }
}
BOOL SGThemeTabProbe(UIView *v, BOOL *applied, BOOL *material, BOOL *glass, BOOL *blur) {
    if (!sgIsESTabBar(v) && ![objc_getAssociatedObject(v,&lunaTarget) boolValue]) return NO;
    UIVisualEffectView *g=objc_getAssociatedObject(v,&sgGlass);
    UIView *proxy=objc_getAssociatedObject(v,&sgProxyKey);
    BOOL proxyActive=[objc_getAssociatedObject(v,&sgProxyActive) boolValue] && proxy.superview && sgVisibleIn(proxy,v.window);
    *applied=(g.superview==v && !g.hidden && g.alpha>0.05) || proxyActive;
    *material=(*applied && g.effect && sgVisibleIn(g,v.window));
    *blur=*material && [g.effect isKindOfClass:UIBlurEffect.class];
    Class glassClass=NSClassFromString(@"UIGlassEffect");
    *glass=*material && glassClass && [g.effect isKindOfClass:glassClass];
    return YES;
}
static void sgApplyESTabBar(UIView *bar) {
    if ([objc_getAssociatedObject(bar, &sgApplying) boolValue]) return;
    objc_setAssociatedObject(bar, &sgApplying, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
        NSNumber *savedHidden=objc_getAssociatedObject(bar,&sgUserHiddenBar);
        if (sgOption(@"SodaGlass.hide.bottom",NO)) {
            if (!savedHidden && !bar.hidden) {
                objc_setAssociatedObject(bar,&sgUserHiddenBar,@NO,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            sgRestoreProxy(bar); sgRestoreBackdrops(bar);
            if ([bar isKindOfClass:UITabBar.class]) sgRestore((UITabBar *)bar);
            if (!bar.hidden) bar.hidden=YES;
            sgStatus(bar,@"底栏已隐藏；双指长按可恢复");
            return;
        }
        if (savedHidden) {
            if (bar.hidden) bar.hidden=savedHidden.boolValue;
            objc_setAssociatedObject(bar,&sgUserHiddenBar,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        BOOL eligible = sgTabEnabled() && bar.window && bar.bounds.size.width > 0 &&
            bar.bounds.size.height >= 30 && bar.bounds.size.height <= 150;
        BOOL native = [bar isKindOfClass:UITabBar.class];
        if (!eligible) {
            sgStatus(bar,sgTabEnabled() ? @"当前底栏未显示" : @"底栏模块已关闭");
            sgRestoreBackdrops(bar);
            if (native) sgRestore((UITabBar *)bar);
            else {
                [objc_getAssociatedObject(bar, &sgGlass) removeFromSuperview];
                objc_setAssociatedObject(bar, &sgGlass, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            return;
        }
        BOOL transparentTab = sgOption(@"SodaGlass.tabTransparent",YES);
        BOOL floatingGlass = sgOption(@"SodaGlass.experimentalProxy",NO);
        if (native) sgApplyUIKit((UITabBar *)bar, YES);
        else sgCustom(bar);
        UIVisualEffectView *glass = objc_getAssociatedObject(bar, &sgGlass);
        if (!glass && floatingGlass) { sgRestoreProxy(bar); sgStatus(bar,@"系统玻璃不可用"); return; }
        BOOL exact = NO;
        if (glass && (transparentTab || floatingGlass)) {
            exact = sgApplyExactESTabBackdrop(bar, glass);
            if (!exact) sgSuppressBackdrops(bar, bar, glass);
        } else if (transparentTab) {
            sgSuppressBackdrops(bar, bar, nil);
        } else {
            sgRestoreBackdrops(bar);
        }
        if (glass) glass.hidden = !floatingGlass;
        // Only the group observed in the device report, never the full-screen wrapper.
        UIView *group = bar.superview;
        for (NSUInteger i=0; group && i<3; i++,group=group.superview) {
            if (![NSStringFromClass(group.class) isEqualToString:@"_UIBottomTabBarGroupView"]) continue;
            if (fabs(group.bounds.size.width-bar.bounds.size.width) <= 4 &&
                fabs(group.bounds.size.height-bar.bounds.size.height) <= 4)
                sgSuppressBackdrops(bar, group, glass);
            break;
        }
        if (glass) glass.hidden = !floatingGlass;
        if (glass && floatingGlass && !exact && bar.subviews.firstObject != glass) [bar sendSubviewToBack:glass];
        // With all five tabs visible, keep the verified ESTabBarItemContainer controls themselves.
        // A proxy is needed only when hiding/reflowing tabs.
        BOOL needsProxy = sgVisibleTabIndices().count < 5;
        // Final visual rule from the full Soda UI reference set:
        // one floating glass capsule + the five original ESTabBarItemContainer controls + selected-item lens.
        sgDecorateESTabControls(bar, NO);
        if (glass && floatingGlass && !needsProxy) {
            glass.hidden = NO;
            sgGeometry(bar,glass);
        }
        if (!native || !needsProxy || !sgApplyNativeProxy((UITabBar *)bar)) {
            if (objc_getAssociatedObject(bar,&sgProxyKey)) sgRestoreProxy(bar);
            if (glass && floatingGlass) sgUpdateHostLens(bar, glass);
            sgStatus(bar, floatingGlass && !needsProxy ? @"悬浮整块液态玻璃 + 原始按钮 + 选中 Lens" : (exact ? @"原底栏液态玻璃：保留全部交互" : @"原底栏液态玻璃：兼容材质路径"));
        } else {
            [objc_getAssociatedObject(glass,&sgHostLens) removeFromSuperview];
        }
    } @finally {
        objc_setAssociatedObject(bar, &sgApplying, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
// Coalesce host layout events; never modify the view tree while UIKit is laying it out.
static void sgScheduleESTab(UIView *bar) {
    if (!bar || [objc_getAssociatedObject(bar,&sgPendingLayout) boolValue] ||
        [objc_getAssociatedObject(bar,&sgApplying) boolValue]) return;
    objc_setAssociatedObject(bar,&sgPendingLayout,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakBar=bar;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *target=weakBar;
        if (!target) return;
        @try { sgApplyESTabBar(target); }
        @finally { objc_setAssociatedObject(target,&sgPendingLayout,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    });
}
static void sgLayout(UITabBar *bar, SEL cmd) {
    ((void (*)(id,SEL))originalLayout)(bar, cmd);
    if ([bar isKindOfClass:SGNativeProxyBar.class]) return;
    if (sgIsESTabBar(bar)) {
        if (!estLayout) sgScheduleESTab(bar);
        return;
    }
    // Unrelated UIKit bars are not part of the verified five-tab host.
}
static void sgESTabLayout(UIView *bar, SEL cmd) {
    ((void (*)(id,SEL))estLayout)(bar, cmd);
    sgScheduleESTab(bar);
}
static void sgInstallESTab(void) {
    if (estClass) return;
    Class cls = NSClassFromString(@"ESTabBarController_swift.ESTabBar");
    if (!cls) cls = objc_getClass("_TtC24ESTabBarController_swift8ESTabBar");
    if (!cls || ![cls isSubclassOfClass:UITabBar.class]) return;
    Method m = class_getInstanceMethod(cls, @selector(layoutSubviews));
    if (!m) return;
    IMP imp = method_getImplementation(m);
    estClass = cls;
    if (imp == (IMP)sgLayout) return; // inherited UIKit hook already handles it
    estLayout = imp;
    class_replaceMethod(cls, @selector(layoutSubviews), (IMP)sgESTabLayout, method_getTypeEncoding(m));
}
static char sgGesture;
static void sgRefresh(UIView *v) {
    if (objc_getAssociatedObject(v,&lunaTarget)) { sgCustom(v); if (objc_getAssociatedObject(v,&sgGlass)) sgClearColor(v,v); }
    if (sgIsESTabBar(v)) { objc_setAssociatedObject(v,&sgProxyRetry,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC); sgScheduleESTab(v); }
    for (UIView *child in [v.subviews copy]) sgRefresh(child);
}
static UIViewController *sgPresenter(UIWindow *w) {
    UIViewController *vc=w.rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) vc=vc.presentedViewController;
    return vc;
}

/* Deep Inspector v3: read-only runtime UI graph. */
static NSString *sgDeepRole(UIView *v) {
    NSString *n=NSStringFromClass(v.class), *l=n.lowercaseString;
    if ([v isKindOfClass:UIControl.class] || [l containsString:@"button"]) return @"control";
    if ([l containsString:@"search"]) return @"search";
    if ([l containsString:@"card"] || [l containsString:@"cell"]) return @"content-card";
    if ([l containsString:@"navigation"] || [l containsString:@"navi"] || [l containsString:@"pagebar"]) return @"navigation";
    if ([l containsString:@"hosting"] || [l containsString:@"swiftui"]) return @"swiftui-host";
    if ([v isKindOfClass:UIVisualEffectView.class] || [l containsString:@"background"] || [l containsString:@"gradient"]) return @"presentation";
    return @"container";
}
static NSString *sgDeepHint(UIView *v) {
    NSString *role=sgDeepRole(v);
    if ([role isEqual:@"control"]) return @"优先保留原控件事件，仅改外观/可见性；移除时同步检查布局容器";
    if ([role isEqual:@"search"]) return @"优先改稳定搜索容器背景/材质，避免直接改 SwiftUI 临时子层";
    if ([role isEqual:@"content-card"]) return @"优先改可复用卡片容器；检查 prepareForReuse/重新布局覆盖";
    if ([role isEqual:@"swiftui-host"]) return @"SwiftUI 宿主可能重建子树；优先 Hook 宿主/稳定 UIKit 边界";
    if ([role isEqual:@"presentation"]) return @"适合透明化/玻璃材质；不要接管业务点击";
    return @"先检查父级布局与兄弟遮挡，再选择稳定宿主";
}
static NSString *sgEventName(UIControlEvents e) {
    NSMutableArray *a=[NSMutableArray array];
    if(e&UIControlEventTouchDown)[a addObject:@"touchDown"];
    if(e&UIControlEventTouchUpInside)[a addObject:@"touchUpInside"];
    if(e&UIControlEventValueChanged)[a addObject:@"valueChanged"];
    if(e&UIControlEventPrimaryActionTriggered)[a addObject:@"primaryAction"];
    if(e&UIControlEventEditingChanged)[a addObject:@"editingChanged"];
    return a.count?[a componentsJoinedByString:@"+"]:[NSString stringWithFormat:@"0x%lx",(unsigned long)e];
}
static void sgAppendControlActions(NSMutableString *report, UIControl *ctl) {
    UIControlEvents flags[] = {UIControlEventTouchDown,UIControlEventTouchUpInside,UIControlEventValueChanged,UIControlEventPrimaryActionTriggered,UIControlEventEditingChanged};
    NSMutableSet *seen=[NSMutableSet set];
    for(NSUInteger i=0;i<sizeof(flags)/sizeof(flags[0]);i++) {
        UIControlEvents ev=flags[i]; if(!(ctl.allControlEvents&ev)) continue;
        for(id target in ctl.allTargets) {
            NSArray *actions=[ctl actionsForTarget:target forControlEvent:ev];
            for(NSString *action in actions) {
                NSString *row=[NSString stringWithFormat:@"%@ -> %@.%@",sgEventName(ev),NSStringFromClass([target class]),action];
                if(![seen containsObject:row]) { [seen addObject:row]; [report appendFormat:@"\n      action=%@",row]; }
            }
        }
    }
}
static void sgAppendDeepNode(NSMutableString *report, UIView *v, UIWindow *w, NSUInteger level) {
    if (!v) return;
    CGRect r=[v convertRect:v.bounds toView:w]; CALayer *l=v.layer;
    [report appendFormat:@"[%lu] %@ role=%@ frame=%@ parent=%@ sub=%lu hidden=%d alpha=%.2f clip=%d",
     (unsigned long)level,NSStringFromClass(v.class),sgDeepRole(v),NSStringFromCGRect(r),
     v.superview?NSStringFromClass(v.superview.class):@"-",(unsigned long)v.subviews.count,v.hidden,v.alpha,v.clipsToBounds];
    [report appendFormat:@"\n    layer=%@ opacity=%.2f z=%.1f corner=%.1f masks=%d sublayers=%lu bgAlpha=%.2f",
     NSStringFromClass(l.class),l.opacity,l.zPosition,l.cornerRadius,l.masksToBounds,(unsigned long)l.sublayers.count,CGColorGetAlpha(l.backgroundColor?:UIColor.clearColor.CGColor)];
    [report appendFormat:@"\n    layout translates=%d constraints=%lu hugging=(%.0f,%.0f) compression=(%.0f,%.0f)",
     v.translatesAutoresizingMaskIntoConstraints,(unsigned long)v.constraints.count,
     [v contentHuggingPriorityForAxis:UILayoutConstraintAxisHorizontal],[v contentHuggingPriorityForAxis:UILayoutConstraintAxisVertical],
     [v contentCompressionResistancePriorityForAxis:UILayoutConstraintAxisHorizontal],[v contentCompressionResistancePriorityForAxis:UILayoutConstraintAxisVertical]];
    if ([v isKindOfClass:UIStackView.class]) [report appendFormat:@" arranged=%lu",(unsigned long)((UIStackView *)v).arrangedSubviews.count];
    if ([v isKindOfClass:UIControl.class]) {
        UIControl *ctl=(UIControl *)v;
        [report appendFormat:@"\n    control events=0x%lx enabled=%d selected=%d targets=%lu",(unsigned long)ctl.allControlEvents,ctl.enabled,ctl.selected,(unsigned long)ctl.allTargets.count];
        sgAppendControlActions(report,ctl);
    }
    if (v.gestureRecognizers.count) {
        [report appendString:@"\n    gestures="];
        for (UIGestureRecognizer *gr in v.gestureRecognizers)
            [report appendFormat:@"%@{state=%ld enabled=%d delegate=%@} ",NSStringFromClass(gr.class),(long)gr.state,gr.enabled,gr.delegate?NSStringFromClass([gr.delegate class]):@"-"];
    }
    [report appendFormat:@"\n    建议=%@\n",sgDeepHint(v)];
}
static void sgCollectPointCandidates(UIView *view, UIWindow *window, CGPoint point,
                                     NSUInteger depth, NSUInteger *budget,
                                     NSMutableArray<UIView *> *rows) {
    if (depth > 30 || *budget == 0 || rows.count >= 16 || view.hidden || view.alpha < 0.02) return;
    --(*budget);
    CGRect frame=[view convertRect:view.bounds toView:window];
    BOOL contains=CGRectContainsPoint(frame,point);
    if (!contains && view.clipsToBounds) return;
    for (UIView *child in view.subviews.reverseObjectEnumerator) {
        if (!*budget || rows.count>=16) break;
        sgCollectPointCandidates(child,window,point,depth+1,budget,rows);
    }
    if (!contains || rows.count>=16 || frame.size.width<8 || frame.size.height<8) return;
    [rows addObject:view];
}
static void sgAppendPointCandidates(NSMutableString *report, UIWindow *source, CGPoint p) {
    if (!source) return;
    [report appendString:@"\n===== DEEP INSPECTOR v4 =====\n"];
    UIView *hit=[source hitTest:p withEvent:nil];
    [report appendFormat:@"point=%@ hit=%@\n",NSStringFromCGPoint(p),hit?NSStringFromClass(hit.class):@"nil"];
    [report appendString:@"\n-- responder/view ancestry --\n"];
    UIView *v=hit;
    for (NSUInteger i=0;v && i<20;i++,v=v.superview) sgAppendDeepNode(report,v,source,i);
    [report appendString:@"\n-- controller chain --\n"];
    UIResponder *r=hit; NSUInteger ci=0, steps=0;
    NSMutableSet *visited=[NSMutableSet set];
    while (r && ci<16 && steps++<40) {
        NSValue *identity=[NSValue valueWithNonretainedObject:r];
        if([visited containsObject:identity]) { [report appendString:@"[responder cycle stopped]\n"]; break; }
        [visited addObject:identity];
        if ([r isKindOfClass:UIViewController.class]) {
            UIViewController *vc=(UIViewController *)r;
            [report appendFormat:@"[%lu] %@ presented=%@ parent=%@\n",(unsigned long)ci++,NSStringFromClass(vc.class),
             vc.presentedViewController?NSStringFromClass(vc.presentedViewController.class):@"-",
             vc.parentViewController?NSStringFromClass(vc.parentViewController.class):@"-"];
        }
        r=r.nextResponder;
    }
    [report appendString:@"\n-- overlapping candidates --\n"];
    NSMutableArray<UIWindow *> *windows=[NSMutableArray arrayWithObject:source];
    for (UIWindow *w in source.windowScene.windows.reverseObjectEnumerator)
        if (w!=source && !w.hidden && w.alpha>=0.02 && windows.count<3) [windows addObject:w];
    for (UIWindow *w in windows) {
        CGPoint q=[source convertPoint:p toWindow:w];
        if (!CGRectContainsPoint(w.bounds,q)) continue;
        NSMutableArray<UIView *> *rows=[NSMutableArray array]; NSUInteger budget=900;
        sgCollectPointCandidates(w,w,q,0,&budget,rows);
        [report appendFormat:@"window=%@ level=%.1f candidates=%lu remaining=%lu\n",NSStringFromClass(w.class),w.windowLevel,(unsigned long)rows.count,(unsigned long)budget];
        NSUInteger n=0;
        for (UIView *node in rows) {
            if (n++>=12) break;
            sgAppendDeepNode(report,node,w,n);
        }
    }
}
static void sgCopyUnifiedDiagnosis(UIWindow *w);

@interface SGSettingsController : UITableViewController
@property(nonatomic,weak) UIWindow *hostWindow;
@end
@implementation SGSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"SodaGlass";
    self.tableView.backgroundColor=UIColor.clearColor;
    self.view.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset=UIEdgeInsetsMake(0,58,0,16);
    self.tableView.separatorColor=[UIColor.separatorColor colorWithAlphaComponent:.28];
    if (@available(iOS 15.0,*)) self.tableView.sectionHeaderTopPadding=18;
    if (@available(iOS 13.0,*)) {
        UINavigationBarAppearance *nav=[UINavigationBarAppearance new];
        [nav configureWithTransparentBackground];
        UIVisualEffect *navEffect=SGThemeEffect();
        nav.backgroundEffect=[navEffect isKindOfClass:UIBlurEffect.class] ? (UIBlurEffect *)navEffect : [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
        nav.backgroundColor=UIColor.clearColor;
        self.navigationController.navigationBar.standardAppearance=nav;
        self.navigationController.navigationBar.scrollEdgeAppearance=nav;
        self.navigationController.navigationBar.compactAppearance=nav;
    }
    [self setupStudioHeader];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
}
- (void)setupStudioHeader {
    CGFloat width=MAX(self.view.bounds.size.width, UIScreen.mainScreen.bounds.size.width);
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,width,184)];
    header.backgroundColor=UIColor.clearColor;

    UIVisualEffect *effect=SGThemeEffect();
    if(!effect) effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
    UIVisualEffectView *hero=[[UIVisualEffectView alloc] initWithEffect:effect];
    hero.frame=CGRectMake(18,14,MAX(0,width-36),150);
    hero.layer.cornerRadius=30;
    hero.layer.cornerCurve=kCACornerCurveContinuous;
    hero.layer.masksToBounds=YES;
    hero.userInteractionEnabled=YES;

    UIView *sheen=[[UIView alloc] initWithFrame:hero.bounds];
    sheen.userInteractionEnabled=NO;
    sheen.backgroundColor=[UIColor.whiteColor colorWithAlphaComponent:.035];
    sheen.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [hero.contentView addSubview:sheen];

    UILabel *title=[[UILabel alloc] initWithFrame:CGRectMake(24,22,hero.bounds.size.width-48,38)];
    title.text=@"SodaGlass Studio";
    title.textColor=UIColor.labelColor;
    title.font=[UIFont systemFontOfSize:28 weight:UIFontWeightBold];
    [hero.contentView addSubview:title];

    UILabel *sub=[[UILabel alloc] initWithFrame:CGRectMake(24,62,hero.bounds.size.width-48,44)];
    sub.text=@"Liquid Glass · 汽水音乐 22.0.0\n外观、组件与规则控制中心";
    sub.numberOfLines=2;
    sub.textColor=UIColor.secondaryLabelColor;
    sub.font=[UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    [hero.contentView addSubview:sub];

    UILabel *badge=[[UILabel alloc] initWithFrame:CGRectMake(24,112,112,24)];
    badge.text=@"  1.0.17  LIVE";
    badge.textColor=UIColor.labelColor;
    badge.font=[UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightSemibold];
    badge.backgroundColor=[UIColor.tertiarySystemFillColor colorWithAlphaComponent:.55];
    badge.layer.cornerRadius=12;
    badge.layer.cornerCurve=kCACornerCurveContinuous;
    badge.clipsToBounds=YES;
    [hero.contentView addSubview:badge];

    [header addSubview:hero];
    self.tableView.tableHeaderView=header;
}
- (void)close { [self dismissViewControllerAnimated:YES completion:^{ if(self.hostWindow) sgRefresh(self.hostWindow); SGThemeRefresh(); }]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 7; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section==0?4:section==1?SGThemeKeys().count:section==2?3:section==3?5:section==4?3:section==5?3:2; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return @[@"Studio",@"外观与页面组件",@"玻璃材质",@"底栏",@"隐藏与精简",@"规则与诊断",@"维护"][section]; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if(section==0) return @"动态氛围、原生玻璃、极简静态三种 Studio 外观可即时切换。";
    if(section==1) return @"按已识别的原生组件应用效果；未命中的模块不会强行修改页面。";
    if(section==3) return @"保留汽水原始 ESTabBar 事件链；隐藏后剩余标签自动居中，至少保留一个入口。";
    if(section==4) return @"只改变界面可见性，不删除数据。隐藏整个底栏后仍可双指长按打开 SodaGlass。";
    if(section==5) return @"组件索引将二进制静态分析与真机目标对应；诊断仅采集界面结构。";
    return nil;
}
- (UITableViewCell *)baseCell:(NSString *)title detail:(NSString *)detail symbol:(NSString *)symbol {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text=title; cell.detailTextLabel.text=detail; cell.detailTextLabel.numberOfLines=2;
    if(@available(iOS 13.0,*)){ cell.imageView.image=[UIImage systemImageNamed:symbol]; cell.imageView.tintColor=UIColor.systemBlueColor; }
    cell.backgroundColor=UIColor.clearColor;
    UIVisualEffect *effect=SGThemeEffect();
    if(!effect) effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
    UIVisualEffectView *glass=[[UIVisualEffectView alloc] initWithEffect:effect];
    glass.userInteractionEnabled=NO;
    glass.backgroundColor=UIColor.clearColor;
    cell.backgroundView=glass;
    UIView *selected=[UIView new];
    selected.backgroundColor=[UIColor.tertiarySystemFillColor colorWithAlphaComponent:.30];
    cell.selectedBackgroundView=selected;
    return cell;
}
- (void)changed:(UISwitch *)sender {
    NSString *key=nil;
    if(sender.tag<3) key=@[@"SodaGlass.enabled",@"SodaGlass.tabTransparent",@"SodaGlass.experimentalProxy"][sender.tag];
    else if(sender.tag>=100 && sender.tag<100+SGThemeKeys().count) key=[@"SodaGlass.module." stringByAppendingString:SGThemeKeys()[sender.tag-100]];
    else if(sender.tag>=300 && sender.tag<=302) key=@[@"SodaGlass.hide.bottom",@"SodaGlass.hide.coin",@"SodaGlass.hide.duration"][sender.tag-300];
    else if(sender.tag>=400 && sender.tag<405){ NSUInteger i=sender.tag-400; if(sender.on && sgVisibleTabIndices().count<=1){ sender.on=NO; return; } key=sgHideTabKey(i); }
    if(!key) return; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:key];
    if(self.hostWindow) sgRefresh(self.hostWindow); SGThemeRefresh(); [self.tableView reloadData];
}
- (void)parameter:(UIControl *)sender {
    if([sender isKindOfClass:UISegmentedControl.class]){
        NSString *key=sender.tag==210?@"SodaGlass.studioStyle":@"SodaGlass.material";
        [NSUserDefaults.standardUserDefaults setInteger:((UISegmentedControl *)sender).selectedSegmentIndex forKey:key];
        if(sender.tag==210) [self setupStudioHeader];
    } else if([sender isKindOfClass:UISlider.class]) [NSUserDefaults.standardUserDefaults setFloat:((UISlider *)sender).value forKey:sender.tag==201?@"SodaGlass.globalRadius":@"SodaGlass.globalAlpha"];
    if(self.hostWindow) sgRefresh(self.hostWindow); SGThemeRefresh();
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=nil;
    if(path.section==0 && path.row==0){
        cell=[self baseCell:@"Studio 界面风格" detail:@"动态氛围 / 原生玻璃 / 极简静态" symbol:@"wand.and.stars"];
        UISegmentedControl *seg=[[UISegmentedControl alloc] initWithItems:@[@"动态",@"玻璃",@"静态"]]; seg.tag=210; seg.selectedSegmentIndex=MAX(0,MIN(2,[NSUserDefaults.standardUserDefaults integerForKey:@"SodaGlass.studioStyle"])); [seg addTarget:self action:@selector(parameter:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=seg;
    } else if(path.section==0){
        NSUInteger i=path.row-1; NSArray *titles=@[@"启用 SodaGlass",@"底栏透明化",@"悬浮液态玻璃"]; NSArray *details=@[@"插件总开关",@"保留原始布局并清理底色",@"悬浮材质容器，保留原始点击链"]; NSArray *symbols=@[@"sparkles",@"rectangle.bottomthird.inset.filled",@"drop.fill"];
        cell=[self baseCell:titles[i] detail:details[i] symbol:symbols[i]]; UISwitch *sw=[UISwitch new]; sw.tag=i; NSString *key=@[@"SodaGlass.enabled",@"SodaGlass.tabTransparent",@"SodaGlass.experimentalProxy"][i]; sw.on=sgOption(key,i!=2); [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=sw;
    } else if(path.section==1){
        cell=[self baseCell:SGThemeTitles()[path.row] detail:@"跟随当前页面自动识别并应用" symbol:@"square.3.layers.3d"]; UISwitch *sw=[UISwitch new]; sw.tag=100+path.row; sw.on=sgOption([@"SodaGlass.module." stringByAppendingString:SGThemeKeys()[path.row]],YES); [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=sw;
    } else if(path.section==2){
        if(path.row==0){ cell=[self baseCell:@"材质风格" detail:@"标准 / 通透 / 磨砂" symbol:@"circle.lefthalf.filled"]; UISegmentedControl *seg=[[UISegmentedControl alloc] initWithItems:@[@"标准",@"通透",@"磨砂"]]; seg.selectedSegmentIndex=MAX(0,MIN(2,[([NSUserDefaults.standardUserDefaults objectForKey:@"SodaGlass.material"]?:@2) integerValue])); [seg addTarget:self action:@selector(parameter:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=seg; }
        else { cell=[self baseCell:path.row==1?@"全局圆角":@"全局不透明度" detail:path.row==1?@"控制材质容器圆角":@"控制材质透明程度" symbol:path.row==1?@"square.roundedbottom":@"circle.dotted"]; UISlider *slider=[[UISlider alloc] initWithFrame:CGRectMake(0,0,140,36)]; slider.tag=200+path.row; slider.minimumValue=path.row==1?8:.4; slider.maximumValue=path.row==1?48:1; slider.value=sgParam(path.row==1?@"SodaGlass.globalRadius":@"SodaGlass.globalAlpha",path.row==1?24:1,slider.minimumValue,slider.maximumValue); slider.continuous=NO; [slider addTarget:self action:@selector(parameter:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=slider; }
    } else if(path.section==3){
        NSArray *titles=@[@"隐藏发现",@"隐藏听抖音",@"隐藏音乐",@"隐藏福利",@"隐藏我的"]; cell=[self baseCell:titles[path.row] detail:@"隐藏后其余标签自动重排" symbol:@"rectangle.bottomthird.inset.filled"]; UISwitch *sw=[UISwitch new]; sw.tag=400+path.row; sw.on=sgOption(sgHideTabKey(path.row),NO); sw.enabled=sw.on||sgVisibleTabIndices().count>1; [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=sw;
    } else if(path.section==4){
        NSArray *titles=@[@"隐藏整个底栏",@"隐藏金币挂件",@"隐藏听歌时长卡片"]; NSArray *symbols=@[@"rectangle.slash",@"dollarsign.circle",@"clock"]; cell=[self baseCell:titles[path.row] detail:@"可随时恢复" symbol:symbols[path.row]]; UISwitch *sw=[UISwitch new]; sw.tag=300+path.row; sw.on=sgOption(@[@"SodaGlass.hide.bottom",@"SodaGlass.hide.coin",@"SodaGlass.hide.duration"][path.row],NO); [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=sw;
    } else if(path.section==5){
        NSArray *titles=@[@"组件索引",@"深度点选诊断",@"一键完整诊断并复制"]; NSArray *details=@[@"二进制类、Swift 类型、selector 与真机目标映射",@"关闭设置后点选目标控件",@"导出页面、布局、事件与最近点选结果"]; NSArray *symbols=@[@"shippingbox",@"scope",@"doc.on.doc"]; cell=[self baseCell:titles[path.row] detail:details[path.row] symbol:symbols[path.row]]; cell.selectionStyle=UITableViewCellSelectionStyleDefault; if(path.row==0) cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell=[self baseCell:path.row==0?@"恢复默认设置":@"关于 SodaGlass" detail:path.row==0?@"清除插件偏好并恢复初始状态":@"SodaGlass 1.0.16 · 汽水音乐 22.0.0" symbol:path.row==0?@"arrow.counterclockwise":@"info.circle"]; if(path.row==0){ cell.selectionStyle=UITableViewCellSelectionStyleDefault; cell.textLabel.textColor=UIColor.systemRedColor; }
    }
    if(!cell) cell=[self baseCell:@"" detail:nil symbol:@"circle"]; if(!cell.selectionStyle) cell.selectionStyle=UITableViewCellSelectionStyleNone; return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if(path.section==5 && path.row==1){ UIWindow *w=self.hostWindow; id dbg=[NSClassFromString(@"SGDebug") new]; [dbg setValue:w forKey:@"window"]; [self dismissViewControllerAnimated:YES completion:^{ if([dbg respondsToSelector:@selector(installPicker)]) [dbg performSelector:@selector(installPicker)]; }]; }
    else if(path.section==5 && path.row==2){ UIWindow *w=self.hostWindow; [self dismissViewControllerAnimated:YES completion:^{ sgCopyUnifiedDiagnosis(w); }]; }
    else if(path.section==5 && path.row==0){ UIAlertController *a=[UIAlertController alertControllerWithTitle:@"组件索引" message:@"二进制静态组件索引将与 Deep Inspector 真机结果合并，作为后续指令驱动修改的主要定位依据。" preferredStyle:UIAlertControllerStyleAlert]; [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]]; [self presentViewController:a animated:YES completion:nil]; }
    else if(path.section==6 && path.row==0){ for(NSString *key in @[@"enabled",@"native",@"experimentalProxy",@"tabTransparent",@"mini",@"inset",@"lift",@"radius",@"alpha",@"studioStyle",@"hide.bottom",@"hide.coin",@"hide.duration",@"hide.tab.0",@"hide.tab.1",@"hide.tab.2",@"hide.tab.3",@"hide.tab.4"]) [NSUserDefaults.standardUserDefaults removeObjectForKey:[@"SodaGlass." stringByAppendingString:key]]; SGThemeReset(); if(self.hostWindow) sgRefresh(self.hostWindow); SGThemeRefresh(); [self setupStudioHeader]; [tableView reloadData]; }
}
@end
/* SchubertAppStore 22.0.0 static component index.
   Names below are verified directly in the decrypted main Mach-O; runtime scans only validate instances. */
static NSArray<NSString *> *sgBinaryComponentClasses(void) {
    static NSArray<NSString *> *classes; static dispatch_once_t once;
    dispatch_once(&once,^{
        classes=@[
            @"ESTabBarController_swift.ESTabBar",
            @"ESTabBarController_swift.ESTabBarItemContainer",
            @"STDiscovery.DiscoveryCollectionView",
            @"STDiscovery.DiscoveryFrameView",
            @"BNUser.MeNaviBar",
            @"BNUser.BNSettingFrameView",
            @"BNUser.SettingFrameView",
            @"BNUser.SettingArrowCell",
            @"BNUser.SettingSwitchCell",
            @"BNPlay.RecommendPageView",
            @"BNPlay.ShortLyricCell",
            @"BNPlay.BNFeaturedCommentCell",
            @"BNPlay.BNPlaySongtabTitleView",
            @"BNPlay.SongTabTitleView",
            @"BNPlay.ListenVideoNestedCollectionView"
        ];
    });
    return classes;
}
static BOOL sgBinaryIndexedClass(UIView *v) {
    NSString *name=NSStringFromClass(v.class);
    if ([sgBinaryComponentClasses() containsObject:name]) return YES;
    // Swift runtime may expose the mangled runtime name on some builds.
    static NSSet<NSString *> *mangled; static dispatch_once_t once;
    dispatch_once(&once,^{
        mangled=[NSSet setWithArray:@[
            @"_TtC24ESTabBarController_swift8ESTabBar",
            @"_TtC24ESTabBarController_swift21ESTabBarItemContainer",
            @"_TtC11STDiscovery23DiscoveryCollectionView",
            @"_TtC11STDiscovery18DiscoveryFrameView",
            @"_TtC6BNUser9MeNaviBar",
            @"_TtC6BNUser18BNSettingFrameView",
            @"_TtC6BNUser16SettingFrameView",
            @"_TtC6BNUser16SettingArrowCell",
            @"_TtC6BNUser17SettingSwitchCell",
            @"_TtC6BNPlay14ShortLyricCell",
            @"_TtC6BNPlay21BNFeaturedCommentCell",
            @"_TtC6BNPlay22BNPlaySongtabTitleView",
            @"_TtC6BNPlay16SongTabTitleView",
            @"_TtC6BNPlay31ListenVideoNestedCollectionView"
        ]];
    });
    return [mangled containsObject:name];
}
static NSString *sgBinaryComponentRole(UIView *v) {
    NSString *n=NSStringFromClass(v.class);
    if ([n containsString:@"ESTabBar"]) return @"bottom-tab";
    if ([n containsString:@"Discovery"]) return @"discovery";
    if ([n containsString:@"MeNaviBar"]) return @"mine-navigation";
    if ([n containsString:@"Setting"]) return @"settings";
    if ([n containsString:@"Recommend"] || [n containsString:@"Lyric"] || [n containsString:@"Comment"] || [n containsString:@"SongTab"]) return @"recommend-play";
    if ([n containsString:@"ListenVideo"]) return @"listen-video";
    return @"binary-indexed";
}

/* Read-only snapshots: only UIKit class names, geometry and presentation state. */
static NSString *sgDiagAppliedState(UIView *v) {
    UIView *glass=objc_getAssociatedObject(v,&sgGlass);
    if (!glass) return @"none";
    NSString *effect=([glass isKindOfClass:UIVisualEffectView.class] && ((UIVisualEffectView *)glass).effect) ? NSStringFromClass(((UIVisualEffectView *)glass).effect.class) : @"view";
    return [NSString stringWithFormat:@"glass:%@",effect];
}
static NSString *sgDiagControlState(UIView *v) {
    if (![v isKindOfClass:UIControl.class]) return @"";
    UIControl *c=(UIControl *)v;
    NSMutableArray *actions=[NSMutableArray array];
    for (id target in c.allTargets) {
        NSArray *names=[c actionsForTarget:target forControlEvent:UIControlEventAllEvents];
        for (NSString *name in names) if (![actions containsObject:name]) [actions addObject:name];
    }
    return [NSString stringWithFormat:@" control=1 enabled=%d selected=%d events=0x%lx actions=%@",c.enabled,c.selected,(unsigned long)c.allControlEvents,actions.count?[actions componentsJoinedByString:@","]:@"-"];
}
static NSString *sgDiagPath(UIView *v, UIWindow *w) {
    NSMutableArray *parts=[NSMutableArray array];
    for (UIView *p=v;p && p!=w && parts.count<8;p=p.superview) [parts insertObject:NSStringFromClass(p.class) atIndex:0];
    return [parts componentsJoinedByString:@" > "];
}
/* Read-only snapshots: component identity, geometry, hierarchy and interaction metadata only. */
static NSString *sgDiagNode(UIView *v, UIWindow *w) {
    UIColor *bg=v.backgroundColor;
    CGFloat a=bg ? CGColorGetAlpha(bg.CGColor) : 0;
    CGRect r=[v convertRect:v.bounds toView:w];
    return [NSString stringWithFormat:@"%@ %@ h=%d a=%.2f bg=%.2f opaque=%d clip=%d z=%.1f layerH=%d layerA=%.2f children=%lu%@ applied=%@",
        NSStringFromClass(v.class),NSStringFromCGRect(r),v.hidden,v.alpha,a,v.opaque,v.clipsToBounds,v.layer.zPosition,v.layer.hidden,v.layer.opacity,(unsigned long)v.subviews.count,sgDiagControlState(v),sgDiagAppliedState(v)];
}
static void sgDiagScan(UIView *v, UIWindow *w, NSMutableArray<UIView *> *pages, NSMutableArray<UIView *> *hosts, NSUInteger depth, NSUInteger *budget) {
    if (!*budget || depth>40 || !sgVisibleIn(v,w) || CGRectIsEmpty(CGRectIntersection([v convertRect:v.bounds toView:w],w.bounds))) return;
    --*budget;
    if (sgIsESTabBar(v)) { if (hosts.count<4) [hosts addObject:v]; return; }
    if ([v isKindOfClass:UITabBar.class] || [v isKindOfClass:UIVisualEffectView.class]) return;
    NSString *n=NSStringFromClass(v.class), *lower=n.lowercaseString;
    CGRect r=[v convertRect:v.bounds toView:w];
    BOOL root=[n isEqualToString:@"DanceUIParchment.PagingView"] || [n isEqualToString:@"BNUser.STUserFrameView"] || [n isEqualToString:@"BNPlay.ListenVideoNestedCollectionView"];
    BOOL top=r.size.width>=28 && r.size.height>=22 && r.size.height<=110 && CGRectGetMinY(r)>=40 && CGRectGetMaxY(r)<=280;
    BOOL named=[lower containsString:@"search"] || [lower containsString:@"pagebar"] || [lower containsString:@"navigation"] || [lower containsString:@"segment"] || [lower containsString:@"menu"] || [lower containsString:@"card"] || [lower containsString:@"player"] || [lower containsString:@"setting"] || [lower containsString:@"cell"] || [lower containsString:@"button"] || [lower containsString:@"control"] || [lower containsString:@"switch"];
    BOOL indexed=sgBinaryIndexedClass(v);
    BOOL appClass=[n hasPrefix:@"BN"] || [n containsString:@"DanceUI"] || [n hasPrefix:@"STDiscovery"] || [n hasPrefix:@"STComment"];
    BOOL interactive=[v isKindOfClass:UIControl.class] || v.gestureRecognizers.count>0 || [lower containsString:@"hittest"];
    if (indexed || root) [pages insertObject:v atIndex:0];
    else if (appClass && (top || named || interactive) && r.size.height>=20 && pages.count<180) [pages addObject:v];
    for (UIView *child in v.subviews) sgDiagScan(child,w,pages,hosts,depth+1,budget);
}
static NSString *sgDiagSnapshot(UIWindow *w) {
    if (!w) return @"无窗口";
    NSMutableArray *nodes=[NSMutableArray array], *hosts=[NSMutableArray array]; NSUInteger budget=6000;
    sgDiagScan(w,w,nodes,hosts,0,&budget);
    NSMutableString *s=[NSMutableString stringWithFormat:@"window=%@ candidates=%lu scanRemaining=%lu\n",NSStringFromCGRect(w.bounds),(unsigned long)nodes.count,(unsigned long)budget];
    for (UIView *bar in hosts) {
        UIView *glass=objc_getAssociatedObject(bar,&sgGlass);
        [s appendFormat:@"TAB selected=%lu frame=%@ glass=%@ effect=%@ path=%@\n",(unsigned long)([bar isKindOfClass:UITabBar.class]?sgHostSelection((UITabBar *)bar):NSNotFound),NSStringFromCGRect([bar convertRect:bar.bounds toView:w]),glass?NSStringFromCGRect([glass convertRect:glass.bounds toView:w]):@"nil",[glass isKindOfClass:UIVisualEffectView.class]?NSStringFromClass(((UIVisualEffectView *)glass).effect.class):@"nil",sgDiagPath(bar,w)];
    }
    NSMutableSet *seen=[NSMutableSet new]; NSUInteger shown=0;
    for (NSUInteger pass=0;pass<3;pass++) for (UIView *v in nodes) {
        NSString *n=NSStringFromClass(v.class);
        BOOL root=[n isEqualToString:@"DanceUIParchment.PagingView"] || [n isEqualToString:@"BNUser.STUserFrameView"] || [n isEqualToString:@"BNPlay.ListenVideoNestedCollectionView"];
        BOOL indexed=sgBinaryIndexedClass(v);
        BOOL wanted=(pass==0?indexed:(pass==1?root:(!indexed&&!root)));
        if (!wanted || shown>=48) continue;
        CGRect r=[v convertRect:v.bounds toView:w];
        NSString *key=[NSString stringWithFormat:@"%@|%.0f|%.0f|%.0f|%.0f",n,r.origin.x,r.origin.y,r.size.width,r.size.height];
        if ([seen containsObject:key]) continue;
        [seen addObject:key]; shown++;
        NSString *parent=NSStringFromClass(v.superview.class);
        [s appendFormat:@"%@ %@ parent=%@ path=%@%@\n",indexed?@"BINARY":(root?@"PAGE":@"HOST"),sgDiagNode(v,w),parent,sgDiagPath(v,w),indexed?[NSString stringWithFormat:@" role=%@",sgBinaryComponentRole(v)]:@""];
        if (root) {
            NSUInteger count=0;
            for (UIView *child in v.subviews) {
                if (count>=8 || !sgVisibleIn(child,w)) continue;
                count++; [s appendFormat:@" child %@ path=%@\n",sgDiagNode(child,w),sgDiagPath(child,w)];
            }
        }
    }
    if (nodes.count>shown) [s appendFormat:@"INDEX summary shown=%lu total=%lu truncated=%lu\n",(unsigned long)shown,(unsigned long)nodes.count,(unsigned long)(nodes.count-shown)];
    return s;
}
@interface SGDebug : NSObject
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic,strong) UITapGestureRecognizer *picker;
@property(nonatomic,strong) NSMutableArray<NSString *> *reports;
@property(nonatomic,strong) NSMutableArray<NSString *> *snapshots;
@property(nonatomic,strong) NSMutableDictionary<NSString *,NSString *> *tabSnapshots;
@property(nonatomic,copy) NSString *lastSnapshot;
@property(nonatomic,weak) UIWindow *recordWindow;
@property(nonatomic,assign) BOOL recording;
@end
@implementation SGDebug
- (instancetype)init { if ((self=[super init])) { _reports=[NSMutableArray new]; _snapshots=[NSMutableArray new]; _tabSnapshots=[NSMutableDictionary new]; } return self; }
- (void)capture:(UIWindow *)w {
    if (!w || w.hidden || !w.rootViewController || w.rootViewController.presentedViewController) return;
    SGThemeRefresh();
    NSString *snapshot=[NSString stringWithFormat:@"%@\n%@",SGThemeReport(),sgDiagSnapshot(w)];
    if ([snapshot isEqualToString:self.lastSnapshot] || [self.snapshots containsObject:snapshot]) return;
    self.lastSnapshot=snapshot;
    NSRange marker=[snapshot rangeOfString:@"TAB selected="];
    NSString *key=@"other";
    if (marker.location!=NSNotFound) {
        NSUInteger offset=NSMaxRange(marker);
        NSScanner *scanner=[NSScanner scannerWithString:[snapshot substringFromIndex:offset]];
        NSInteger selected=-1;
        if ([scanner scanInteger:&selected] && selected>=0 && selected<5) key=[NSString stringWithFormat:@"%ld",(long)selected];
    }
    NSString *old=self.tabSnapshots[key];
    if (old) [self.snapshots removeObject:old];
    self.tabSnapshots[key]=snapshot;
    [self.snapshots addObject:snapshot];
}
- (void)copyReport:(NSString *)report { UIPasteboard.generalPasteboard.string=report; }
- (void)copyUnified:(UIWindow *)w {
    [self capture:w];
    NSMutableString *report=[NSMutableString stringWithFormat:@"SodaGlass %@ | %@ | iOS %@ | snapshots=%lu\n底栏 requested=%d status=%@\n%@\n",SG_VERSION,NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"],UIDevice.currentDevice.systemVersion,(unsigned long)self.snapshots.count,sgTabEnabled(),sgLastStatus,SGThemeReport()];
    [report appendString:sgInteractionReport()];
    if(self.reports.count) {
        [report appendString:@"\n===== RECENT DEEP PICKS =====\n"];
        NSUInteger start=self.reports.count>3?self.reports.count-3:0;
        for(NSUInteger i=start;i<self.reports.count;i++) {
            NSString *pick=self.reports[i];
            if(pick.length>6500) pick=[pick substringToIndex:6500];
            [report appendFormat:@"\n--- PICK %lu ---\n%@\n",(unsigned long)(i-start+1),pick];
        }
    }
    NSUInteger page=0;
    for (NSString *snapshot in self.snapshots.reverseObjectEnumerator) {
        [report appendFormat:@"\n===== PAGE %lu =====\n",(unsigned long)++page];
        // Bound each page independently so every recorded page survives.
        if (snapshot.length>4200) {
            NSRange cut=[snapshot rangeOfString:@"\n" options:NSBackwardsSearch range:NSMakeRange(0,4200)];
            [report appendString:[snapshot substringToIndex:cut.location==NSNotFound?4200:cut.location]];
            [report appendString:@"\n[本页候选已精简]\n"];
        } else [report appendString:snapshot];
    }
    [self copyReport:report];
}
- (void)pick:(UITapGestureRecognizer *)g {
    UIWindow *w=self.window;
    CGPoint p=[g locationInView:w];
    UIView *v=[w hitTest:p withEvent:nil];
    [w removeGestureRecognizer:g]; self.picker=nil;
    NSMutableString *s=[NSMutableString stringWithFormat:@"SodaGlass %@ | %@ | %@\n", SG_VERSION, NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"], UIDevice.currentDevice.systemVersion];
    for (NSUInteger i=0;v && i<16;i++,v=v.superview) [s appendFormat:@"%@ %@ children=%lu\n",NSStringFromClass(v.class),NSStringFromCGRect([v convertRect:v.bounds toView:w]),(unsigned long)v.subviews.count];
    // Report the verified field resolution, never content or account information.
    UIView *bar = [w hitTest:p withEvent:nil];
    while (bar && !sgIsESTabBar(bar)) {
        if ([bar isKindOfClass:SGNativeProxyBar.class]) { bar=((SGNativeProxyBar *)bar).hostBar; break; }
        bar = bar.superview;
    }
    if (bar) {
        [s appendFormat:@"\nESTabBar exact fields: background=%@ content=%@ glass=%@\n",
          sgESTabField(bar,"backgroundView",UIView.class) ? @"yes" : @"no",
          sgESTabField(bar,"contentView",UIView.class) ? @"yes" : @"no",
          objc_getAssociatedObject(bar,&sgGlass) ? @"yes" : @"no"];
        [s appendFormat:@"\nNative system tab bar: %@\n", objc_getAssociatedObject(bar,&sgStatusKey) ?: @"尚未识别"];
        [s appendFormat:@"Mini player: %@\n",objc_getAssociatedObject(bar,&sgMiniStatusKey) ?: @"未启用"];
        NSMutableArray<UIControl *> *items=[NSMutableArray array]; sgFindESTabControls(bar,items,0);
        for (UIControl *item in items) [s appendFormat:@"control=%@ events=0x%lx selected=%d enabled=%d\n",NSStringFromClass(item.class),(unsigned long)item.allControlEvents,item.selected,item.enabled];
    }
    sgAppendPointCandidates(s, w, p);
    if(self.reports.count>=20) [self.reports removeObjectAtIndex:0];
    [self.reports addObject:s];
    [self copyReport:s];
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"点选报告已复制" message:s preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [sgPresenter(w) presentViewController:a animated:YES completion:nil];
}
- (void)menu:(UILongPressGestureRecognizer *)g {
    if(g.state!=UIGestureRecognizerStateBegan) return;
    UIWindow *w=(UIWindow *)g.view; self.window=w;
    UIViewController *vc=sgPresenter(w); if(!vc || [vc isKindOfClass:UIAlertController.class]) return;
    [self capture:w];
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"SodaGlass" message:@"外观设置与兼容性诊断" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"插件设置中心" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.35*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            UIViewController *presenter=sgPresenter(w);
            if (!presenter || [presenter isKindOfClass:UIAlertController.class]) return;
            SGSettingsController *settings=[[SGSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
            settings.hostWindow=w;
            UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:settings];
            [presenter presentViewController:nav animated:YES completion:nil];
        });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:sgEnabled()?@"关闭玻璃":@"开启玻璃" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){ [[NSUserDefaults standardUserDefaults] setBool:!sgEnabled() forKey:@"SodaGlass.enabled"]; sgRefresh(w); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"调整玻璃参数" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){
        UIAlertController *b=[UIAlertController alertControllerWithTitle:@"玻璃参数" message:@"边距 / 底部留白 / 圆角 / 不透明度" preferredStyle:UIAlertControllerStyleAlert];
        NSArray *keys=@[@"SodaGlass.inset",@"SodaGlass.lift",@"SodaGlass.radius",@"SodaGlass.alpha"];
        NSArray *defaults=@[@12,@4,@24,@1];
        for(NSUInteger i=0;i<keys.count;i++) [b addTextFieldWithConfigurationHandler:^(UITextField *f){f.keyboardType=UIKeyboardTypeDecimalPad; NSNumber *value=[[NSUserDefaults standardUserDefaults] objectForKey:keys[i]] ?: defaults[i]; f.text=value.stringValue;}];
        [b addAction:[UIAlertAction actionWithTitle:@"应用" style:UIAlertActionStyleDefault handler:^(UIAlertAction *y){for(NSUInteger i=0;i<keys.count;i++) [[NSUserDefaults standardUserDefaults] setDouble:b.textFields[i].text.doubleValue forKey:keys[i]]; sgRefresh(w); }]];
        [b addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.4*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[sgPresenter(w) presentViewController:b animated:YES completion:nil];});
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"深度点选诊断" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.45*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            if(self.picker) [w removeGestureRecognizer:self.picker];
            UITapGestureRecognizer *pick=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pick:)];
            pick.cancelsTouchesInView=YES; self.picker=pick; [w addGestureRecognizer:pick];
        });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"一键诊断并复制" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){ [self copyUnified:w]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"恢复默认" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){SGThemeReset(); for(NSString *key in @[@"enabled",@"native",@"experimentalProxy",@"mini",@"inset",@"lift",@"radius",@"alpha",@"hide.bottom",@"hide.coin",@"hide.duration",@"hide.tab.0",@"hide.tab.1",@"hide.tab.2",@"hide.tab.3",@"hide.tab.4"]) [[NSUserDefaults standardUserDefaults] removeObjectForKey:[@"SodaGlass." stringByAppendingString:key]]; sgRefresh(w);}]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}
@end
static SGDebug *debugger;
static void sgCopyUnifiedDiagnosis(UIWindow *w) { [debugger copyUnified:w]; }
static void sgAttach(UIWindow *w) {
    if (!w || objc_getAssociatedObject(w,&sgGesture)) return;
    UILongPressGestureRecognizer *g=[[UILongPressGestureRecognizer alloc] initWithTarget:debugger action:@selector(menu:)];
    g.numberOfTouchesRequired=2; g.minimumPressDuration=0.8; g.cancelsTouchesInView=NO;
    [w addGestureRecognizer:g]; objc_setAssociatedObject(w,&sgGesture,g,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
__attribute__((constructor)) static void sgInit(void) {
    if (![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.soda.music"]) return;
    Method windowEvent=class_getInstanceMethod(UIWindow.class,@selector(sendEvent:));
    if (windowEvent) { sgOriginalWindowEvent=method_getImplementation(windowEvent); class_replaceMethod(UIWindow.class,@selector(sendEvent:),(IMP)sgWindowEvent,method_getTypeEncoding(windowEvent)); }
    Method m = class_getInstanceMethod(UITabBar.class, @selector(layoutSubviews));
    if (m) {
        originalLayout=method_getImplementation(m);
        class_replaceMethod(UITabBar.class,@selector(layoutSubviews),(IMP)sgLayout,method_getTypeEncoding(m));
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        sgInstallESTab();
        Class container=NSClassFromString(@"LunaTabBarContainerController");
        SEL layout=@selector(viewDidLayoutSubviews);
        Method method=container ? class_getInstanceMethod(container,layout) : NULL;
        if (method) {
            lunaLayout=method_getImplementation(method);
            class_replaceMethod(container,layout,(IMP)sgLunaLayout,method_getTypeEncoding(method));
        }
        debugger=[SGDebug new];
        SGThemeInstall(); SGThemeRefresh();
        [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:YES block:^(NSTimer *timer){
            for (SGNativeProxyBar *proxy in sgProxies.allObjects) {
                UITabBar *bar=proxy.hostBar;
                if (!bar) { [proxy removeFromSuperview]; continue; }
                if (!sgVisibleIn(bar,bar.window) || !bar.window || bar.window!=proxy.window || bar.superview!=proxy.superview) {
                    sgRestoreProxy(bar); continue;
                }
                if ([objc_getAssociatedObject(bar,&sgProxyActive) boolValue] && sgBarVisible(bar)) {
                    NSString *problem=sgProxyProblem(proxy);
                    if (problem) { sgProxyFail(bar,problem); sgRestoreProxy(bar); sgScheduleESTab(bar); }
                    else sgAlignProxyGlass(bar,proxy);
                }
            }
            static CFTimeInterval lastThemeScan=0;
            if (CACurrentMediaTime()-lastThemeScan>=3.0) {
                lastThemeScan=CACurrentMediaTime();
                UIWindow *active=nil;
                for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                    if (scene.activationState!=UISceneActivationStateForegroundActive || ![scene isKindOfClass:UIWindowScene.class]) continue;
                    for (UIWindow *w in ((UIWindowScene *)scene).windows) if (w.isKeyWindow && !w.hidden) { active=w; break; }
                    if (active) break;
                }
                if (active && sgEnabled()) [debugger capture:active]; else SGThemeRefresh();
            }
            // No periodic media metadata accesses in the stability build.
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){ if([n.object isKindOfClass:UIWindow.class]) { sgInstallESTab(); sgAttach(n.object); } }];
        for(UIScene *scene in UIApplication.sharedApplication.connectedScenes) if([scene isKindOfClass:UIWindowScene.class]) for(UIWindow *w in ((UIWindowScene *)scene).windows) sgAttach(w);
    });
}

