#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <MediaPlayer/MediaPlayer.h>
#import "SGTheme.h"
#import "Sources/Core/SGCore.h"
#import "Sources/Diagnostics/SGDiagnostics.h"
#import "Sources/Settings/SGSettingsController.h"
#import "Sources/App/SGAppEntry.h"
#import "Sources/Native/TabBar/SGNativeTabBar.h"
#import "Sources/Native/Playback/SGNativePlayback.h"
#import "Sources/Diagnostics/Playback/SGPlaybackDiscovery.h"
#import "Sources/Diagnostics/Playback/SGPlaybackScene.h"
#import "Sources/Diagnostics/Playback/SGPlaybackConfidence.h"
#import "Sources/Diagnostics/Playback/SGPlaybackPromotion.h"
#import "Sources/Diagnostics/Playback/SGPlaybackAdapterSuggestion.h"
#import "Sources/Diagnostics/Playback/SGPlaybackHealth.h"
#import "Sources/Adapters/Soda22/SGSoda22AdapterHealth.h"
#import "Sources/Features/Playback/SGPlaybackState.h"
#import "Sources/Features/Playback/SGPlaybackPresentation.h"
#import "Sources/Features/Playback/SGPlaybackGlassRenderer.h"
#import "Sources/Features/Playback/SGPlaybackContentAdapter.h"
#import "Sources/Features/Playback/SGPlaybackTransition.h"
#import "Sources/Features/TabBar/SGTabBarFeature.h"
#import "Sources/Features/Chrome/SGChromeCoordinator.h"
#import "Sources/Features/Chrome/SGChromePolicy.h"
#import "Sources/Features/Chrome/SGChromeEnvironment.h"
#import "Sources/Features/Chrome/SGChromeLayout.h"

#define SG_VERSION SGPluginVersion
static BOOL sgOption(NSString *key, BOOL fallback) { return SGPrefBool(key,fallback); }
static char sgStatusKey;
static NSString *sgLastStatus = @"等待底栏加载";
static BOOL sgIsESTabBar(UIView *view);
static BOOL sgVisibleIn(UIView *v, UIView *root);
static BOOL sgStatus(UIView *bar, NSString *reason) {
    if (![objc_getAssociatedObject(bar,&sgStatusKey) isEqual:reason])
        objc_setAssociatedObject(bar,&sgStatusKey,reason,OBJC_ASSOCIATION_COPY_NONATOMIC);
    sgLastStatus = reason;
    return NO;
}
// Report the status of the visible host in the window being diagnosed. A hidden
// ESTabBar can still receive layout callbacks during transitions and must not
// overwrite the status shown for a different, currently visible host.
static NSString *sgVisibleTabStatusInView(UIView *view, UIWindow *window) {
    if (!view || !window) return nil;
    if (sgIsESTabBar(view) && sgVisibleIn(view,window)) {
        NSString *status=objc_getAssociatedObject(view,&sgStatusKey);
        return status.length ? status : @"宿主底栏可见，等待状态更新";
    }
    for (UIView *child in view.subviews) {
        NSString *status=sgVisibleTabStatusInView(child,window);
        if (status) return status;
    }
    return nil;
}
static void sgUpdateMini(UITabBar *bar);
static void sgWatchMini(UITabBar *bar);
static void sgRemoveMini(UIView *bar);
static void sgRefresh(UIView *v);
static void sgScheduleESTab(UIView *bar);

static char sgUserHiddenBar;
static char sgOriginal, sgGlass, sgPendingLayout, sgTabMaterial;
static IMP originalLayout;
static char sgBackdropColors, sgBackdropHidden, sgApplying, sgProxyRetryToken;
static NSHashTable<UITabBar *> *sgProxies;
static CGFloat sgParam(NSString *key, CGFloat fallback, CGFloat lo, CGFloat hi) { return SGPrefFloat(key,fallback,lo,hi); }
static BOOL sgEnabled(void) { return SGPrefBool(@"SodaGlass.enabled",YES); }
static SGSoda22AdapterHealthState sgAdapterState(void) { return SGSoda22AdapterHealthStateCurrent(); }
static NSString *sgHostVersion(void) {
    id value=NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
    return [value isKindOfClass:NSString.class] ? value : @"";
}
static BOOL sgSupportedHostVersion(void) { return [sgHostVersion() isEqualToString:@"22.0.0"]; }
static BOOL sgProtectionMode(void) {
    if (!sgSupportedHostVersion()) return YES;
    SGSoda22AdapterHealthState state=sgAdapterState();
    return state==SGSoda22AdapterHealthStateDegraded || state==SGSoda22AdapterHealthStateUnsupported;
}
static NSString *sgProtectionReason(void) {
    if (!sgSupportedHostVersion())
        return [NSString stringWithFormat:@"宿主版本 %@ 未经 Soda22 Adapter 验证",sgHostVersion().length?sgHostVersion():@"未知"];
    SGSoda22AdapterHealthState state=sgAdapterState();
    return state==SGSoda22AdapterHealthStateUnsupported ? @"Adapter 不支持当前宿主结构" :
           state==SGSoda22AdapterHealthStateDegraded ? @"Adapter 健康检查降级" : @"";
}
static SGSoda22AdapterHealthState sgLastObservedAdapterState=NSUIntegerMax;
static SGSoda22AdapterHealthState sgPendingAdapterState=NSUIntegerMax;
static NSUInteger sgPendingAdapterStatePasses=0;
static NSUInteger sgProtectionEnterCount=0;
static NSUInteger sgProtectionExitCount=0;
static NSString *sgLastProtectionTransition=@"尚未发生保护状态切换";
static const NSUInteger SGAdapterRecoveryConfirmationPasses=2;
static const NSUInteger SGAdapterWaitingConfirmationPasses=3;

static NSUInteger sgRequiredConfirmationPasses(SGSoda22AdapterHealthState from, SGSoda22AdapterHealthState to) {
    if (to==SGSoda22AdapterHealthStateDegraded || to==SGSoda22AdapterHealthStateUnsupported) return 1;
    if (from==SGSoda22AdapterHealthStateHealthy && to==SGSoda22AdapterHealthStateWaiting)
        return SGAdapterWaitingConfirmationPasses;
    return SGAdapterRecoveryConfirmationPasses;
}

static NSString *sgAdapterTransitionSnapshot(void) {
    NSString *pending=sgPendingAdapterState==NSUIntegerMax ? @"none" : SGSoda22AdapterHealthStateName(sgPendingAdapterState);
    return [NSString stringWithFormat:@"state=%@ pending=%@/%lu enter=%lu exit=%lu last=%@",
            SGSoda22AdapterHealthStateName(sgLastObservedAdapterState==NSUIntegerMax?sgAdapterState():sgLastObservedAdapterState),
            pending,(unsigned long)sgPendingAdapterStatePasses,
            (unsigned long)sgProtectionEnterCount,
            (unsigned long)sgProtectionExitCount,
            sgLastProtectionTransition ?: @"none"];
}

static BOOL sgCommitAdapterTransition(SGSoda22AdapterHealthState current) {
    BOOL wasProtected=sgLastObservedAdapterState==SGSoda22AdapterHealthStateDegraded ||
                      sgLastObservedAdapterState==SGSoda22AdapterHealthStateUnsupported;
    BOOL nowProtected=current==SGSoda22AdapterHealthStateDegraded ||
                      current==SGSoda22AdapterHealthStateUnsupported;
    if (!wasProtected && nowProtected) sgProtectionEnterCount++;
    if (wasProtected && !nowProtected) sgProtectionExitCount++;
    sgLastProtectionTransition=[NSString stringWithFormat:@"%@ → %@%@",
        SGSoda22AdapterHealthStateName(sgLastObservedAdapterState),
        SGSoda22AdapterHealthStateName(current),
        nowProtected ? [NSString stringWithFormat:@" · %@",sgProtectionReason()] : @" · 自动恢复"];
    sgLastObservedAdapterState=current;
    sgPendingAdapterState=NSUIntegerMax;
    sgPendingAdapterStatePasses=0;
    return wasProtected && !nowProtected;
}

static BOOL sgObserveProtectionTransition(void) {
    SGSoda22AdapterHealthState current=sgAdapterState();
    if (sgLastObservedAdapterState==NSUIntegerMax) {
        sgLastObservedAdapterState=current;
        return NO;
    }
    if (current==sgLastObservedAdapterState) {
        sgPendingAdapterState=NSUIntegerMax;
        sgPendingAdapterStatePasses=0;
        return NO;
    }

    BOOL severe=current==SGSoda22AdapterHealthStateDegraded ||
                current==SGSoda22AdapterHealthStateUnsupported;
    if (severe) return sgCommitAdapterTransition(current);

    NSUInteger required=sgRequiredConfirmationPasses(sgLastObservedAdapterState,current);
    if (sgPendingAdapterState!=current) {
        sgPendingAdapterState=current;
        sgPendingAdapterStatePasses=1;
        if (sgPendingAdapterStatePasses<required) return NO;
        return sgCommitAdapterTransition(current);
    }
    sgPendingAdapterStatePasses++;
    if (sgPendingAdapterStatePasses<required) return NO;
    return sgCommitAdapterTransition(current);
}
static BOOL sgTabEnabled(void) { return SGThemeEnabled(@"tab"); }
static BOOL sgIsESTabBar(UIView *view) { return SGNativeTabBarIsHost(view); }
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
    NSMapTable *saved=sgViewMap(bar,&sgBackdropColors);
    // Repeated passes must not overwrite the first host-owned color snapshot.
    if (![saved objectForKey:view]) [saved setObject:color forKey:view];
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
                if (!host || SGTabBarFeatureProxyBar(host)!=proxy) continue;
                if (proxy.window!=window || proxy.hidden || proxy.alpha<0.05 || !SGTabBarFeatureProxyIsActive(host)) continue;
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
    if (!host || !SGTabBarFeatureProxyIsActive(host)) return;
    SGNativeTabBarSnapshot *snapshot=SGNativeTabBarSnapshotForBar(host);
    NSArray<UITabBarItem *> *hostItems=SGTabBarFeatureItems(snapshot,host);
    UIControl *control=SGNativeTabBarControlAtIndex(snapshot,host,index);
    if (!control || !hostItems || index >= self.hostControls.count || self.hostControls[index] != control ||
        index >= self.hostItems.count || index >= hostItems.count || self.hostItems[index] != hostItems[index]) return;
    UIControlEvents event = SGNativeTabBarForwardingEvent(control);
    if (event && SGNativeTabBarCanForwardControl(host,control)) {
        BOOL switching=SGNativeTabBarSelectedIndex(host)!=index;
        sgForwarded++;
        if (switching) sgSwitchAttempts++;
        [control sendActionsForControlEvents:event];
        if (switching) {
            __weak UITabBar *weakHost=host;
            if (SGNativeTabBarSelectedIndex(host)==index) sgSwitchConfirmed++;
            else dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
                if (weakHost && SGNativeTabBarSelectedIndex(weakHost)==index) sgSwitchConfirmed++; else sgSwitchUnconfirmed++;
            });
        }
    }
    // The app may reject selection or use the center slot to play/pause.
    NSUInteger selected = SGNativeTabBarSelectedIndex(host);
    SGTabBarFeatureSyncProxySelection(self,selected);
    [host setNeedsLayout];
}
@end
static void sgRestoreProxy(UIView *bar) {
    sgRemoveMini(bar);
    SGTabBarFeatureSetProxyActive((UITabBar *)bar,NO);
    SGNativeProxyBar *proxy=(SGNativeProxyBar *)SGTabBarFeatureProxyBar((UITabBar *)bar);
    UIVisualEffectView *glass=objc_getAssociatedObject(bar,&sgGlass);
    SGTabBarFeatureUnmountProxyBar(proxy,(UITabBar *)bar,glass);
    SGTabBarFeatureSetProxyBar((UITabBar *)bar,nil);
}
// End an intentional proxy session; unlike sgRestoreProxy, this invalidates retry work.
static void sgCancelProxyRetry(UIView *bar) {
    if (!bar) return;
    if ([bar isKindOfClass:UITabBar.class])
        SGTabBarFeatureClearProxyRetry((UITabBar *)bar);
    objc_setAssociatedObject(bar,&sgProxyRetryToken,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void sgStopProxy(UIView *bar) {
    sgCancelProxyRetry(bar);
    sgRestoreProxy(bar);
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
static BOOL sgProxyFail(UITabBar *bar, NSString *reason) {
    NSString *status=SGTabBarFeatureRecordProxyFailure(bar,reason,4.0);
    // A failed presentation must never leave a touch-intercepting proxy mounted.
    // Retry remains scheduled on the host; teardown restores original controls.
    sgRestoreProxy(bar);
    // A new failure supersedes any earlier queued recovery callback.
    NSObject *token=[NSObject new];
    objc_setAssociatedObject(bar,&sgProxyRetryToken,token,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UITabBar *weakBar=bar;
    // A cooldown alone cannot recover if UIKit does not emit another layout.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(4.1 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UITabBar *host=weakBar;
        if (!host || objc_getAssociatedObject(host,&sgProxyRetryToken)!=token) return;
        objc_setAssociatedObject(host,&sgProxyRetryToken,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!host.window || !sgTabEnabled() ||
            SGTabBarFeatureProxyRetryPending(host)) return;
        sgScheduleESTab(host);
    });
    return sgStatus(bar,status);
}
static BOOL sgAlignProxyGlass(UITabBar *bar, SGNativeProxyBar *proxy) {
    UIVisualEffectView *glass=objc_getAssociatedObject(bar,&sgGlass);
    return SGTabBarFeatureAlignGlassToProxyPlatter(bar,proxy,glass);
}
static BOOL sgApplyNativeProxy(UITabBar *bar) {
    if (!sgOption(@"SodaGlass.experimentalProxy",NO) && sgVisibleTabIndices().count==5) {
        // Disabling the proxy also cancels a pending failure cooldown.
        // Re-enabling it later must start from a clean state.
        sgStopProxy(bar);
        return sgStatus(bar,@"原生底栏代理未需要");
    }
    UIView *parent=bar.superview;
    if (!parent || !sgVisibleIn(bar,bar.window)) {
        sgStopProxy(bar);
        return sgStatus(bar,@"宿主底栏当前不可见");
    }
    if (@available(iOS 26.0,*)) {} else {
        sgStopProxy(bar);
        return sgStatus(bar,@"系统低于 iOS 26");
    }
    if (![NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] isEqual:@"22.0.0"]) {
        sgStopProxy(bar);
        return sgStatus(bar,@"未验证的宿主版本");
    }
    // Host teardown and compatibility changes take precedence over retry cooldown.
    if (SGTabBarFeatureProxyRetryPending(bar)) {
        if (SGTabBarFeatureProxyBar(bar)) sgRestoreProxy(bar);
        return NO;
    }
    SGNativeTabBarSnapshot *snapshot=SGNativeTabBarSnapshotForBar(bar);
    if (!snapshot) return sgProxyFail(bar,@"宿主底栏结构未通过 5 项完整性校验");
    if (bar.effectiveUserInterfaceLayoutDirection != UIUserInterfaceLayoutDirectionLeftToRight)
        return sgProxyFail(bar,@"暂不支持从右向左排列");
    // Only the verified five actual ESTabBar controls; no guessed selectors or synthetic touch events.
    NSArray<UIControl *> *controls=SGTabBarFeatureControls(snapshot,bar);
    if (!controls) return sgProxyFail(bar,@"宿主控件快照已失效");
    if (!SGNativeTabBarSnapshotHasStableLayout(snapshot,bar))
        return sgProxyFail(bar,@"宿主按钮尚未完成稳定布局或事件校验");
    for (UIControl *control in controls)
        if (control.hidden && !SGTabBarFeatureViewWasHiddenByProxy(bar,control))
            return sgProxyFail(bar,@"宿主存在非 SodaGlass 隐藏项");
    SGNativeProxyBar *proxy = (SGNativeProxyBar *)SGTabBarFeatureProxyBar((UITabBar *)bar);
    BOOL needsValidation = !SGTabBarFeatureProxyIsActive(bar);
    if (!proxy) {
        needsValidation=YES;
        proxy = [[SGNativeProxyBar alloc] initWithFrame:[bar convertRect:bar.bounds toView:parent]];
        proxy.hostBar = bar;
        proxy.delegate = proxy;
        if (!sgProxies) sgProxies=[NSHashTable weakObjectsHashTable];
        [sgProxies addObject:proxy];
        SGTabBarFeatureSetProxyBar(bar,proxy);
        SGTabBarFeatureMountProxyBar(proxy,bar);
    }
    NSArray *visibleIndices=sgVisibleTabIndices();
    NSArray<UITabBarItem *> *hostItems=SGTabBarFeatureItems(snapshot,bar);
    if (!hostItems) return sgProxyFail(bar,@"宿主标签快照已失效");
    if (!sgSameObjects(proxy.hostControls,controls) || !sgSameObjects(proxy.hostItems,hostItems) ||
        !SGTabBarFeatureProxyMatchesVisibleIndices(proxy,visibleIndices)) {
        needsValidation=YES;
        // Restore the old controls before binding replacements.
        SGTabBarFeatureRestoreProxyHiddenViews(bar);
        SGTabBarFeatureSetProxyActive((UITabBar *)bar,NO);
        proxy.hostControls = controls;
        proxy.hostItems = hostItems;
        NSArray<UITabBarItem *> *items=SGTabBarFeatureBuildProxyItems(snapshot,bar,visibleIndices);
        if (!items) return sgProxyFail(bar,@"代理标签生成失败：宿主快照已变化");
        [proxy setItems:items animated:NO];
    }
    SGTabBarFeatureSyncProxyItems(proxy,snapshot,bar);
    NSUInteger selected=SGNativeTabBarSelectedIndex(bar);
    SGTabBarFeatureSyncProxySelection(proxy,selected);
    // UIKit determines material, selection lens and internal margins; no faux capsule overlays.
    if (SGTabBarFeatureLayoutProxyBar(proxy,bar)) needsValidation=YES;
    if (needsValidation) {
        [proxy setNeedsLayout]; [proxy layoutIfNeeded];
        NSString *problem=SGTabBarFeatureProxyPresentationProblem(proxy,bar);
        if (problem) return sgProxyFail(bar,problem);
    }
    SGTabBarFeatureSetProxyActive(bar,YES);
    objc_setAssociatedObject(bar,&sgProxyRetryToken,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIControl *control in controls) SGTabBarFeatureHideViewForProxy(bar,control);
    for (UIView *child in [bar.subviews copy]) {
        NSString *name=NSStringFromClass(child.class);
        if ([name isEqualToString:@"UITabBarButton"] || [name isEqualToString:@"_UITabBarButton"])
            SGTabBarFeatureHideViewForProxy(bar,child);
    }
    UIView *glass=objc_getAssociatedObject(bar,&sgGlass);
    // Keep the shared material behind the proxy; UIKit supplies only its native selection UI.
    BOOL floatingGlass=sgOption(@"SodaGlass.experimentalProxy",NO);
    SGTabBarFeatureSetSharedGlassVisible((UIVisualEffectView *)glass,floatingGlass);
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
    SGNativeProxyBar *proxy=bar ? (SGNativeProxyBar *)SGTabBarFeatureProxyBar((UITabBar *)bar) : nil;
    SGNativeTabBarSnapshot *snapshot=bar ? SGNativeTabBarSnapshotForBar(bar) : nil;
    NSArray<UIControl *> *controls=snapshot ? SGTabBarFeatureControls(snapshot,bar) : nil;
    if (!snapshot || SGTabBarFeatureSelectedIndex(snapshot,bar)==2 || !controls ||
        !sgSameObjects(proxy.hostControls,controls) ||
        !sgSameObjects(proxy.hostItems,SGTabBarFeatureItems(snapshot,bar))) return;
    UIControl *center=SGNativeTabBarControlAtIndex(snapshot,bar,2);
    if (!center || !SGNativeTabBarCanForwardControl(bar,center)) return;
    UIControlEvents event=SGNativeTabBarForwardingEvent(center);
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
static void sgRestoreUIKitMaterial(UITabBar *bar) {
    if (!bar) return;
    NSArray *saved = objc_getAssociatedObject(bar, &sgOriginal);
    if (saved.count >= 2) {
        bar.standardAppearance = saved[0];
        if (@available(iOS 15.0, *)) bar.scrollEdgeAppearance = saved[1] == NSNull.null ? nil : saved[1];
    }
    // Material cleanup must not tear down a valid proxy used only for tab reflow.
    SGTabBarFeatureRemoveFloatingGlass(objc_getAssociatedObject(bar,&sgGlass));
    objc_setAssociatedObject(bar,&sgGlass,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bar,&sgOriginal,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void sgRestore(UITabBar *bar) {
    if (!bar) return;
    // Clean up any per-item decoration before dismantling shared material.
    // This also runs when the global switch disables the feature early.
    SGTabBarFeatureDecorateItemControls(bar, NO, nil);
    sgRestoreProxy(bar);
    sgRestoreUIKitMaterial(bar);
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
    CGFloat inset=sgParam(@"SodaGlass.inset",12,0,30);
    CGFloat lift=sgParam(@"SodaGlass.lift",4,0,12);
    CGFloat radius=sgParam(@"SodaGlass.radius",24,10,36);
    CGFloat alpha=sgParam(@"SodaGlass.alpha",1,0.4,1);
    SGNativeProxyBar *proxy=(SGNativeProxyBar *)SGTabBarFeatureProxyBar((UITabBar *)bar);
    BOOL aligned=[bar isKindOfClass:UITabBar.class] &&
                 SGTabBarFeatureProxyIsActive((UITabBar *)bar) &&
                 proxy && sgAlignProxyGlass((UITabBar *)bar,proxy);
    SGTabBarFeatureUpdateFloatingGlass(bar,glass,nil,inset,lift,radius,alpha,aligned);
}
static IMP lunaLayout;
static char lunaTarget;
static void sgCustom(UIView *bar) {
    UIVisualEffectView *glass = objc_getAssociatedObject(bar, &sgGlass);
    if (!sgTabEnabled() || !bar.window) {
        SGTabBarFeatureRestoreConfirmedBackdrops(bar);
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
            // Do not alter host appearance unless the shared material can be mounted.
            glass=SGTabBarFeatureEnsureFloatingGlass(bar,nil,effect);
            if (!glass) return;
            objc_setAssociatedObject(bar, &sgOriginal, @[ [bar.standardAppearance copy], bar.scrollEdgeAppearance ? [bar.scrollEdgeAppearance copy] : NSNull.null ], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            UITabBarAppearance *appearance = [bar.standardAppearance copy];
            [appearance configureWithTransparentBackground];
            bar.standardAppearance = appearance;
            bar.scrollEdgeAppearance = appearance;
            glass.layer.cornerRadius=24;
            objc_setAssociatedObject(bar,&sgGlass,glass,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        sgGeometry(bar, glass);
        if (!custom && bar.subviews.firstObject != glass) [bar sendSubviewToBack:glass];
    }
}
BOOL SGThemeTabProbe(UIView *v, BOOL *applied, BOOL *material, BOOL *glass, BOOL *blur) {
    if (!sgIsESTabBar(v) && ![objc_getAssociatedObject(v,&lunaTarget) boolValue]) return NO;
    UIVisualEffectView *g=objc_getAssociatedObject(v,&sgGlass);
    UIView *proxy=SGTabBarFeatureProxyBar((UITabBar *)v);
    BOOL proxyActive=SGTabBarFeatureProxyIsActive((UITabBar *)v) && proxy.superview && sgVisibleIn(proxy,v.window);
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
        if (sgProtectionMode()) {
            sgStopProxy(bar);
            SGTabBarFeatureRestoreConfirmedBackdrops(bar);
            sgRestoreBackdrops(bar);
            if ([bar isKindOfClass:UITabBar.class]) sgRestore((UITabBar *)bar);
            else {
                sgRestoreProxy(bar);
                [objc_getAssociatedObject(bar,&sgGlass) removeFromSuperview];
                objc_setAssociatedObject(bar,&sgGlass,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            sgStatus(bar,[NSString stringWithFormat:@"保护模式：%@；保留宿主原生底栏",sgProtectionReason()]);
            return;
        }
        if (sgEnabled() && sgOption(@"SodaGlass.hide.bottom",NO)) {
            if (!savedHidden && !bar.hidden) {
                objc_setAssociatedObject(bar,&sgUserHiddenBar,@NO,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            sgStopProxy(bar);
            SGTabBarFeatureRestoreConfirmedBackdrops(bar);
            sgRestoreBackdrops(bar);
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
            sgCancelProxyRetry(bar);
            SGTabBarFeatureRestoreConfirmedBackdrops(bar);
            sgRestoreBackdrops(bar);
            if (native) sgRestore((UITabBar *)bar);
            else {
                sgRestoreProxy(bar);
                [objc_getAssociatedObject(bar, &sgGlass) removeFromSuperview];
                objc_setAssociatedObject(bar, &sgGlass, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            return;
        }
        BOOL transparentTab = sgOption(@"SodaGlass.tabTransparent",YES);
        BOOL floatingGlass = sgOption(@"SodaGlass.experimentalProxy",NO);
        if (native) {
            if (transparentTab || floatingGlass) sgApplyUIKit((UITabBar *)bar, YES);
            else sgRestoreUIKitMaterial((UITabBar *)bar);
        } else {
            sgCustom(bar);
        }
        UIVisualEffectView *glass = objc_getAssociatedObject(bar, &sgGlass);
        if (!glass && floatingGlass) {
            // Material creation may fail after an earlier successful layout.
            // Restore every presentation layer before retaining the host tab bar.
            SGTabBarFeatureRestoreConfirmedBackdrops(bar);
            sgRestoreBackdrops(bar);
            sgCancelProxyRetry(bar);
            if (native) sgRestore((UITabBar *)bar);
            else sgRestoreProxy(bar);
            sgStatus(bar,@"系统玻璃不可用：已恢复原底栏");
            return;
        }
        // Reconcile a previous generic fallback before selecting a new owner.
        // Otherwise exact adaptation can inherit a cleared color or hidden backdrop.
        sgRestoreBackdrops(bar);
        BOOL exact = NO;
        if (glass && (transparentTab || floatingGlass)) {
            // Exact backdrop ownership is defined only for the verified ESTabBar host.
            // Non-UITabBar compatibility hosts retain their existing generic fallback.
            if (native) exact = SGTabBarFeatureApplyExactBackdrop((UITabBar *)bar,glass,@"22.0.0");
            if (!exact) {
                // The verified hierarchy may change during navigation. Release the
                // former exact owner's state before applying the generic fallback.
                SGTabBarFeatureRestoreConfirmedBackdrops(bar);
                sgSuppressBackdrops(bar, bar, glass);
            }
        } else if (transparentTab) {
            sgSuppressBackdrops(bar, bar, nil);
        } else {
            SGTabBarFeatureRestoreConfirmedBackdrops(bar);
        sgRestoreBackdrops(bar);
        }
        // Suppress the verified group backdrop only while a material mode owns it.
        // With both modes disabled, preserve the host's restored background.
        if (transparentTab || floatingGlass) {
            UIView *group = bar.superview;
            for (NSUInteger i=0; group && i<3; i++,group=group.superview) {
                if (![NSStringFromClass(group.class) isEqualToString:@"_UIBottomTabBarGroupView"]) continue;
                if (fabs(group.bounds.size.width-bar.bounds.size.width) <= 4 &&
                    fabs(group.bounds.size.height-bar.bounds.size.height) <= 4)
                    sgSuppressBackdrops(bar, group, glass);
                break;
            }
        }
        SGTabBarFeatureSetSharedGlassVisible(glass,floatingGlass);
        if (glass && floatingGlass && !exact && bar.subviews.firstObject != glass) [bar sendSubviewToBack:glass];
        // With all five tabs visible, keep the verified ESTabBarItemContainer controls themselves.
        // A proxy is needed only when hiding/reflowing tabs.
        BOOL needsProxy = sgVisibleTabIndices().count < 5;
        if (native && !needsProxy) {
            // The normal five-tab path bypasses sgApplyNativeProxy entirely.
            // Cancel any old cooldown/recovery callback when proxy reflow is no longer needed.
            sgCancelProxyRetry(bar);
        }
        // Final visual rule from the full Soda UI reference set:
        // one floating glass capsule + the five original ESTabBarItemContainer controls + selected-item lens.
        SGTabBarFeatureDecorateItemControls((UITabBar *)bar, NO, nil);
        if (glass && floatingGlass && !needsProxy) {
            glass.hidden = NO;
            sgGeometry(bar,glass);
        }
        BOOL attemptedProxy = native && needsProxy;
        BOOL proxyReady = attemptedProxy && sgApplyNativeProxy((UITabBar *)bar);
        if (!proxyReady) {
            if (SGTabBarFeatureProxyBar((UITabBar *)bar)) sgRestoreProxy(bar);
            if (glass) SGTabBarFeatureUpdateSelectionLens((UITabBar *)bar, glass, floatingGlass && native);
            // Proxy teardown can unhide the shared glass; match the requested mode.
            if (glass && !floatingGlass) SGTabBarFeatureSetSharedGlassVisible(glass,NO);
            // Do not overwrite a proxy failure or cooldown diagnostic with a material success status.
            if (!attemptedProxy)
                sgStatus(bar, floatingGlass && !needsProxy ? @"悬浮整块液态玻璃 + 原始按钮 + 选中 Lens" : (exact ? @"原底栏液态玻璃：保留全部交互" : @"原底栏液态玻璃：兼容材质路径"));
        } else {
            SGTabBarFeatureUpdateSelectionLens((UITabBar *)bar, glass, NO);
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
        return;
    }
    // Unrelated UIKit bars are not part of the verified five-tab host.
}
static void sgRefresh(UIView *v) {
    if (!sgProtectionMode() && objc_getAssociatedObject(v,&lunaTarget)) { sgCustom(v); if (objc_getAssociatedObject(v,&sgGlass)) sgClearColor(v,v); }
    if (sgIsESTabBar(v)) {
        sgCancelProxyRetry(v);
        sgScheduleESTab(v);
    }
    for (UIView *child in [v.subviews copy]) sgRefresh(child);
}
@interface SGDebug : NSObject
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic,strong) NSMutableArray<NSString *> *snapshots;
@property(nonatomic,strong) NSMutableDictionary<NSString *,NSString *> *tabSnapshots;
@property(nonatomic,copy) NSString *lastSnapshot;
@property(nonatomic,weak) UIWindow *recordWindow;
@property(nonatomic,assign) BOOL recording;
@end
@implementation SGDebug
- (instancetype)init { if ((self=[super init])) { _snapshots=[NSMutableArray new]; _tabSnapshots=[NSMutableDictionary new]; } return self; }
- (void)capture:(UIWindow *)w {
    if (!w || w.hidden || !w.rootViewController || w.rootViewController.presentedViewController) return;
    SGThemeRefresh();
    NSString *snapshot=[NSString stringWithFormat:@"%@\n%@",SGThemeReport(),SGDiagnosticsRuntimeSnapshot(w)];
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
    NSString *visibleStatus=sgVisibleTabStatusInView(w,w);
    NSString *reportStatus=visibleStatus ?: (sgLastStatus.length ? [NSString stringWithFormat:@"%@（当前窗口无可见宿主）",sgLastStatus] : @"当前窗口无可见宿主");
    NSMutableString *report=[NSMutableString stringWithFormat:@"SodaGlass %@ | %@ | iOS %@ | snapshots=%lu\n底栏 requested=%d status=%@\n%@\n",SG_VERSION,NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"],UIDevice.currentDevice.systemVersion,(unsigned long)self.snapshots.count,sgTabEnabled(),reportStatus,SGThemeReport()];
#ifndef SG_BUILD_REV
#define SG_BUILD_REV "unknown"
#endif
#ifndef SG_BUILD_RUN
#define SG_BUILD_RUN "local"
#endif
    [report insertString:[NSString stringWithFormat:@"build=%s | commit=%s\n",SG_BUILD_RUN,SG_BUILD_REV] atIndex:0];
    [report appendString:sgInteractionReport()];
    [report appendFormat:@"%@\n",SGNativePlaybackCapabilityReport()];
    [report appendFormat:@"%@\n",SGPlaybackStateReport()];
    [report appendFormat:@"%@\n",SGPlaybackPresentationReport()];
    [report appendFormat:@"%@\n",SGPlaybackGlassRendererReport()];
    [report appendFormat:@"%@\n",SGPlaybackContentReport()];
    [report appendFormat:@"%@\n",SGPlaybackTransitionReport()];
    [report appendFormat:@"%@\n",SGChromeCoordinatorReport()];
    [report appendFormat:@"%@\n",SGChromePolicyReport()];
    [report appendFormat:@"%@\n",SGChromeEnvironmentReport()];
    [report appendFormat:@"%@\n",SGChromeLayoutReport()];
    [report appendString:SGPlaybackDiscoveryReport()];
    [report appendString:SGPlaybackSceneReport()];
    [report appendString:SGPlaybackConfidenceReport()];
    [report appendString:SGPlaybackPromotionReport()];
    [report appendString:SGPlaybackAdapterSuggestionReport()];
    [report appendString:SGSoda22AdapterHealthReport()];
    [report appendFormat:@"%@\n",SGPlaybackHealthReport()];
    NSUInteger page=0;
    for (NSString *snapshot in self.snapshots.reverseObjectEnumerator) {
        [report appendFormat:@"\n===== PAGE %lu =====\n",(unsigned long)++page];
        // Keep enough component evidence for 22.0.0 adaptation. Four pages at
        // this bound remain clipboard-friendly while preserving priority host paths.
        static const NSUInteger SGDiagnosticPageLimit=7200;
        if (snapshot.length>SGDiagnosticPageLimit) {
            NSRange cut=[snapshot rangeOfString:@"\n" options:NSBackwardsSearch range:NSMakeRange(0,SGDiagnosticPageLimit)];
            [report appendString:[snapshot substringToIndex:cut.location==NSNotFound?SGDiagnosticPageLimit:cut.location]];
            [report appendString:@"\n[本页候选已精简]\n"];
        } else [report appendString:snapshot];
    }
    [self copyReport:report];
}
@end
static SGDebug *debugger;
static const NSTimeInterval SGProxyMaintenanceInterval = 1.5;
static const NSTimeInterval SGForegroundRefreshInterval = 5.0;

static void sgMaintenanceTick(void) {
    BOOL recovered=sgObserveProtectionTransition();
    BOOL protectedMode=sgProtectionMode();
    SGThemeSetRuntimeSuspended(protectedMode);
    for (SGNativeProxyBar *proxy in sgProxies.allObjects) {
        UITabBar *bar=proxy.hostBar;
        if (!bar || SGTabBarFeatureProxyBar(bar)!=proxy) {
            // An orphan or replaced proxy must not outlive its host-owned instance.
            [proxy removeFromSuperview];
            continue;
        }
        if (!sgVisibleIn(bar,bar.window) || !bar.window || bar.window!=proxy.window || bar.superview!=proxy.superview) {
            sgRestoreProxy(bar); continue;
        }
        if (SGTabBarFeatureProxyIsActive(bar) && sgBarVisible(bar)) {
            NSString *problem=SGTabBarFeatureProxyPresentationProblem(proxy,bar);
            if (problem) { sgProxyFail(bar,problem); sgScheduleESTab(bar); }
            else sgAlignProxyGlass(bar,proxy);
        }
    }
    static CFTimeInterval lastThemeScan=0;
    if (CACurrentMediaTime()-lastThemeScan>=SGForegroundRefreshInterval) {
        lastThemeScan=CACurrentMediaTime();
        UIWindow *active=nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (scene.activationState!=UISceneActivationStateForegroundActive || ![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) if (w.isKeyWindow && !w.hidden) { active=w; break; }
            if (active) break;
        }
        if (active && recovered) {
            SGThemeRefresh();
            sgRefresh(active);
        }
        if (active && sgEnabled() && !protectedMode) {
            SGNativePlaybackRefreshConfirmedHooks(active);
            SGPlaybackDiscoveryObserveTree(active);
            SGPlaybackSceneCapture(active);
            SGPlaybackStateRefresh();
            SGPlaybackTransitionRefresh();
            SGPlaybackPresentationRefresh();
            SGChromeEnvironmentObserve(active);
            SGChromePolicyRefresh(active);
            SGChromeLayoutApply(active,SGChromePolicyRecommendedLift());
            SGPlaybackHealthObserve(active);
            [debugger capture:active];
        } else {
            SGThemeRefresh();
            if (active && protectedMode) sgRefresh(active);
        }
    }
    // No periodic media metadata accesses in the stability build.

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
        SGNativeTabBarInstall(^(UIView *tabBar){ sgScheduleESTab(tabBar); });
        SGNativePlaybackInstall(^(UIView *host){
            SGPlaybackDiscoveryObserveTree(host);
            SGPlaybackStateRefresh();
            SGPlaybackTransitionRefresh();
            SGPlaybackPresentationRefresh();
            UIWindow *window=host.window;
            if (window) { SGChromeEnvironmentObserve(window); SGChromePolicyRefresh(window); SGChromeLayoutApply(window,SGChromePolicyRecommendedLift()); SGPlaybackHealthObserve(window); }
        });
        Class container=NSClassFromString(@"LunaTabBarContainerController");
        SEL layout=@selector(viewDidLayoutSubviews);
        Method method=container ? class_getInstanceMethod(container,layout) : NULL;
        if (method) {
            lunaLayout=method_getImplementation(method);
            class_replaceMethod(container,layout,(IMP)sgLunaLayout,method_getTypeEncoding(method));
        }
        debugger=[SGDebug new];
    SGSettingsConfigureRuntime(^(UIWindow *window){ sgRefresh(window); }, ^NSArray<NSNumber *> *{ return sgVisibleTabIndices(); }, ^NSString *(NSUInteger index){ return sgHideTabKey(index); }, ^NSDictionary<NSString *,id> *{
            NSMutableDictionary *snapshot=[SGSoda22AdapterHealthSnapshot() mutableCopy];
            snapshot[@"protectionMode"]=@(sgProtectionMode());
            snapshot[@"hostVersion"]=sgHostVersion();
            snapshot[@"supportedHostVersion"]=@(sgSupportedHostVersion());
            snapshot[@"protectionReason"]=sgProtectionReason();
            snapshot[@"protectionEnterCount"]=@(sgProtectionEnterCount);
            snapshot[@"protectionExitCount"]=@(sgProtectionExitCount);
            snapshot[@"protectionTransition"]=sgLastProtectionTransition ?: @"";
            snapshot[@"transitionSummary"]=sgAdapterTransitionSnapshot();
            snapshot[@"pendingState"]=sgPendingAdapterState==NSUIntegerMax ? @"none" : SGSoda22AdapterHealthStateName(sgPendingAdapterState);
            snapshot[@"pendingPasses"]=@(sgPendingAdapterStatePasses);
            snapshot[@"normalConfirmationPasses"]=@(sgPendingAdapterState==NSUIntegerMax ? 0 :
                sgRequiredConfirmationPasses(sgLastObservedAdapterState,sgPendingAdapterState));
            return snapshot;
        });
        SGDiagnosticsConfigure(^NSString *(UIWindow *window) { return SGDiagnosticsRuntimeSnapshot(window); }, ^(UIWindow *window) { [debugger copyUnified:window]; });
        SGDiagnosticsConfigureRuntime(^BOOL(UIView *view, UIWindow *window) { return sgVisibleIn(view,window); }, ^BOOL(UIView *view) { return sgIsESTabBar(view); }, ^NSUInteger(UIView *view) { return [view isKindOfClass:UITabBar.class] ? SGNativeTabBarSelectedIndex((UITabBar *)view) : NSNotFound; }, ^UIView *(UIView *view) { return objc_getAssociatedObject(view,&sgGlass); });
        SGThemeInstall();
        SGThemeSetRuntimeSuspended(sgProtectionMode());
        SGThemeRefresh();
        [NSTimer scheduledTimerWithTimeInterval:SGProxyMaintenanceInterval repeats:YES block:^(__unused NSTimer *timer){
            sgMaintenanceTick();
        }];
        SGAppInstallSettingsEntry();
    });
}

