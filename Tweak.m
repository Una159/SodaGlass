#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <MediaPlayer/MediaPlayer.h>

#define SG_VERSION @"0.4.2"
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
static void sgUpdateCenter(UITabBar *bar);

static char sgOriginal, sgGlass;
static IMP originalLayout, estLayout;
static Class estClass;
static char sgBackdropColors, sgBackdropHidden, sgApplying, sgProxyKey, sgProxyHidden, sgProxyActive, sgProxyRetry;
static NSHashTable<UITabBar *> *sgProxies;
static CGFloat sgParam(NSString *key, CGFloat fallback, CGFloat lo, CGFloat hi) { NSNumber *n = [[NSUserDefaults standardUserDefaults] objectForKey:key]; return n ? MIN(hi, MAX(lo, n.doubleValue)) : fallback; }
static BOOL sgEnabled(void) {
    NSNumber *enabled = [[NSUserDefaults standardUserDefaults] objectForKey:@"SodaGlass.enabled"];
    return !enabled || enabled.boolValue;
}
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
        if (([name isEqualToString:@"_UIBarBackground"] || [name isEqualToString:@"_UITabBarBackgroundView"]) &&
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
@property(nonatomic,strong) MPMediaItemArtwork *centerArtwork;
@property(nonatomic,copy) NSString *centerTrackKey;
@property(nonatomic,strong) UIImage *centerCover;
@property(nonatomic,strong) UIImage *centerSymbol;
@property(nonatomic,copy) NSString *centerSymbolName;
@end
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
@implementation SGNativeProxyBar
- (UIEdgeInsets)safeAreaInsets {
    UIEdgeInsets insets = [super safeAreaInsets];
    insets.bottom = MAX(insets.bottom, self.hostBar.safeAreaInsets.bottom);
    return insets;
}
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
    NSUInteger index = [self.items indexOfObjectIdenticalTo:item];
    UITabBar *host = self.hostBar;
    if (!host || ![objc_getAssociatedObject(host,&sgProxyActive) boolValue] || index >= self.hostControls.count || index >= self.hostItems.count || index >= host.items.count ||
        host.items[index] != self.hostItems[index]) return;
    UIControl *control = self.hostControls[index];
    UIControlEvents event = sgHostEvent(control);
    if (event && control.enabled && [control isDescendantOfView:host])
        [control sendActionsForControlEvents:event];
    // The app may reject selection or use the center slot to play/pause.
    NSUInteger selected = sgHostSelection(host);
    if (selected < self.items.count) self.selectedItem = self.items[selected];
    [host setNeedsLayout];
    sgUpdateCenter(host);
    sgUpdateMini(host);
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
    glass.hidden = NO;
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
    if (count!=5) return [NSString stringWithFormat:@"系统标签尚未绘制 %lu/5",(unsigned long)count];
    // The parent must actually route touches into the new bar. Never synthesize a touch.
    CGFloat row=MAX(28,proxy.bounds.size.height-proxy.safeAreaInsets.bottom);
    NSUInteger hits=0;
    for (NSUInteger i=0;i<5;i++) {
        CGPoint point=CGPointMake(proxy.bounds.size.width*(i+0.5)/5,row*0.5);
        UIView *hit=[proxy.superview hitTest:[proxy convertPoint:point toView:proxy.superview] withEvent:nil];
        if (hit && hit!=proxy && [hit isDescendantOfView:proxy]) hits++;
    }
    if (hits!=5) return [NSString stringWithFormat:@"系统标签触摸路由 %lu/5",(unsigned long)hits];
    return nil;
}
static BOOL sgProxyFail(UITabBar *bar, NSString *reason) {
    objc_setAssociatedObject(bar,&sgProxyRetry,@(CACurrentMediaTime()+4.0),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return sgStatus(bar,[NSString stringWithFormat:@"已保留原底栏：%@",reason]);
}
static BOOL sgApplyNativeProxy(UITabBar *bar) {
    if (!sgOption(@"SodaGlass.native",YES)) return sgStatus(bar,@"原生底栏已关闭");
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
    if (!proxy) {
        proxy = [[SGNativeProxyBar alloc] initWithFrame:[bar convertRect:bar.bounds toView:parent]];
        proxy.hostBar = bar;
        proxy.delegate = proxy;
        proxy.tintColor = UIColor.labelColor;
        proxy.unselectedItemTintColor = UIColor.secondaryLabelColor;
        proxy.backgroundColor = UIColor.clearColor;
        proxy.overrideUserInterfaceStyle=bar.traitCollection.userInterfaceStyle;
        if (!sgProxies) sgProxies=[NSHashTable weakObjectsHashTable];
        [sgProxies addObject:proxy];
        objc_setAssociatedObject(bar,&sgProxyKey,proxy,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [parent insertSubview:proxy aboveSubview:bar];
    }
    if (!sgSameObjects(proxy.hostControls,controls) || !sgSameObjects(proxy.hostItems,bar.items)) {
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
        for (NSUInteger i=0;i<5;i++) {
            UITabBarItem *source = bar.items[i];
            UIImage *image = source.image ?: [UIImage systemImageNamed:fallback[i]];
            UITabBarItem *item = [[UITabBarItem alloc] initWithTitle:source.title.length ? source.title : labels[i]
                                                            image:image selectedImage:source.selectedImage ?: image];
            item.tag = i;
            [items addObject:item];
        }
        [proxy setItems:items animated:NO];
    }
    for (NSUInteger i=0;i<5;i++) {
        UITabBarItem *source = bar.items[i], *item = proxy.items[i];
        if (source.title.length && ![item.title isEqual:source.title]) item.title=source.title;
        if (i!=2) {
            if (source.image && ![item.image isEqual:source.image]) item.image=source.image;
            if (source.selectedImage && ![item.selectedImage isEqual:source.selectedImage]) item.selectedImage=source.selectedImage;
        }
        if (!((item.badgeValue==source.badgeValue)||[item.badgeValue isEqual:source.badgeValue])) item.badgeValue=source.badgeValue;
        item.enabled=source.enabled;
    }
    NSUInteger selected=sgHostSelection(bar);
    if (selected < proxy.items.count && proxy.selectedItem != proxy.items[selected])
        proxy.selectedItem=proxy.items[selected];
    sgUpdateCenter(bar);
    // UIKit determines material, selection lens and internal margins; no faux capsule overlays.
    if (proxy.superview!=parent) [parent insertSubview:proxy aboveSubview:bar];
    CGRect frame=[bar convertRect:bar.bounds toView:parent];
    if (!CGRectEqualToRect(proxy.frame,frame)) proxy.frame=frame;
    if ([parent.subviews indexOfObjectIdenticalTo:proxy]<[parent.subviews indexOfObjectIdenticalTo:bar])
        [parent insertSubview:proxy aboveSubview:bar];
    [proxy setNeedsLayout]; [proxy layoutIfNeeded];
    NSString *problem=sgProxyProblem(proxy);
    if (problem) return sgProxyFail(bar,problem);
    objc_setAssociatedObject(bar,&sgProxyActive,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIControl *control in controls) sgProxyHide(bar,control);
    for (UIView *child in [bar.subviews copy]) {
        NSString *name=NSStringFromClass(child.class);
        if ([name isEqualToString:@"UITabBarButton"] || [name isEqualToString:@"_UITabBarButton"])
            sgProxyHide(bar,child);
    }
    UIView *glass=objc_getAssociatedObject(bar,&sgGlass);
    glass.hidden=YES;
    sgStatus(bar,@"原生 UIKit 底栏：5/5 标签及触摸路由通过检查");
    sgWatchMini(bar);
    if (!sgOption(@"SodaGlass.mini",NO)) sgRemoveMini(bar);
    return YES;
}
// Never use arbitrary Now Playing metadata as a song. Host can publish movie/ad
// metadata to the same system API. Unknown media type is intentionally rejected.
static BOOL sgConfirmedAudio(NSDictionary *info) {
    NSNumber *type=info[MPNowPlayingInfoPropertyMediaType];
    if (![type isKindOfClass:NSNumber.class] || type.integerValue!=MPNowPlayingInfoMediaTypeAudio) return NO;
    NSNumber *itemType=info[MPMediaItemPropertyMediaType];
    if ([itemType isKindOfClass:NSNumber.class] && !(itemType.unsignedIntegerValue & MPMediaTypeMusic)) return NO;
    NSNumber *live=info[MPNowPlayingInfoPropertyIsLiveStream];
    if ([live isKindOfClass:NSNumber.class] && live.boolValue) return NO;
    id title=info[MPMediaItemPropertyTitle], artist=info[MPMediaItemPropertyArtist];
    if (![title isKindOfClass:NSString.class] || ![title length] ||
        ![artist isKindOfClass:NSString.class] || ![artist length]) return NO;
    NSNumber *duration=info[MPMediaItemPropertyPlaybackDuration];
    if (![duration isKindOfClass:NSNumber.class] || !isfinite(duration.doubleValue) || duration.doubleValue<=0) return NO;
    return YES;
}
static UIImage *sgCenterCover(MPMediaItemArtwork *artwork) {
    UIImage *original=[artwork imageWithSize:CGSizeMake(60,60)];
    if (!original || original.size.width<=0 || original.size.height<=0) return nil;
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(26,26)];
    UIImage *image=[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0,0,26,26) cornerRadius:5] addClip];
        CGFloat scale=MAX(26/original.size.width,26/original.size.height);
        CGSize size=CGSizeMake(original.size.width*scale,original.size.height*scale);
        [original drawInRect:CGRectMake((26-size.width)/2,(26-size.height)/2,size.width,size.height)];
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}
static void sgUpdateCenter(UITabBar *bar) {
    SGNativeProxyBar *proxy=objc_getAssociatedObject(bar,&sgProxyKey);
    if (!proxy || proxy.items.count!=5 || bar.items.count!=5) return;
    UITabBarItem *item=proxy.items[2], *source=bar.items[2];
    NSDictionary *info=MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
    BOOL audio=sgConfirmedAudio(info);
    BOOL musicSelected=sgHostSelection(bar)==2;
    UIImage *fallback=source.image ?: [UIImage systemImageNamed:@"music.note"];
    UIImage *normal=fallback;
    if (audio && !musicSelected) {
        MPMediaItemArtwork *art=[info[MPMediaItemPropertyArtwork] isKindOfClass:MPMediaItemArtwork.class] ? info[MPMediaItemPropertyArtwork] : nil;
        NSString *key=[NSString stringWithFormat:@"%@|%@",info[MPMediaItemPropertyTitle],info[MPMediaItemPropertyArtist]];
        if (art!=proxy.centerArtwork || ![key isEqual:proxy.centerTrackKey]) {
            proxy.centerArtwork=art; proxy.centerTrackKey=key;
            proxy.centerCover=art ? sgCenterCover(art) : nil;
        }
        normal=proxy.centerCover ?: fallback;
    } else {
        proxy.centerArtwork=nil; proxy.centerTrackKey=nil; proxy.centerCover=nil;
    }
    UIImage *active=source.selectedImage ?: fallback;
    NSNumber *rate=info[MPNowPlayingInfoPropertyPlaybackRate];
    if (musicSelected && [rate isKindOfClass:NSNumber.class] && isfinite(rate.doubleValue)) {
        // This is the host's visible playback indicator only; existing target-action
        // still owns the center tap. Do not issue an independent media command.
        NSString *name=rate.doubleValue>0.001 ? @"pause.fill" : @"play.fill";
        if (![name isEqual:proxy.centerSymbolName]) {
            proxy.centerSymbolName=name;
            proxy.centerSymbol=[UIImage systemImageNamed:name];
        }
        active=proxy.centerSymbol ?: active;
    }
    if (![item.image isEqual:normal]) item.image=normal;
    if (![item.selectedImage isEqual:active]) item.selectedImage=active;
}
// Opt-in accessory: public Now Playing metadata only, no playback or network hooks.
static char sgMiniKey, sgMiniStatusKey;
static NSString *sgLastMiniStatus=@"等待页面";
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
    if (![objc_getAssociatedObject(bar,&sgProxyActive) boolValue] || proxy.hostControls.count!=5 || proxy.hostItems.count!=5 || bar.items.count!=5 || sgHostSelection(bar)>=5 || sgHostSelection(bar)==2) return;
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
    NSString *reason=nil;
    NSDictionary *info=nil;
    UIView *parent=nil;
    CGRect frame=CGRectZero;
    if (!sgEnabled() || !sgOption(@"SodaGlass.mini",NO)) reason=@"已关闭";
    else if (![objc_getAssociatedObject(bar,&sgProxyActive) boolValue] || !sgBarVisible(bar) || (sgHostSelection(bar)!=0 && sgHostSelection(bar)!=4)) reason=@"仅发现及我的页面显示";
    else {
        info=MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
        if (!sgConfirmedAudio(info)) reason=@"媒体不是已确认的音频歌曲或信息不完整";
        else {
            // Choose a containing ancestor, never a new UIWindow. Keep the card inside its hit-test bounds.
            for (UIView *v=bar.superview; v && v!=bar.window; v=v.superview) {
                CGRect r=[bar convertRect:bar.bounds toView:v];
                CGRect candidate=CGRectMake(CGRectGetMinX(r)+18,CGRectGetMinY(r)-61,CGRectGetWidth(r)-36,53);
                if (candidate.size.width>=220 && CGRectContainsRect(v.bounds,candidate)) { parent=v; frame=candidate; break; }
            }
            if (!parent) reason=@"没有安全的布局空间";
        }
    }
    sgLastMiniStatus=reason ?: @"悬浮歌曲卡片已显示";
    objc_setAssociatedObject(bar,&sgMiniStatusKey,sgLastMiniStatus,OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (reason) { sgRemoveMini(bar); return; }
    SGTrackAccessory *card=objc_getAssociatedObject(bar,&sgMiniKey);
    if (!card) { card=[[SGTrackAccessory alloc] initWithFrame:frame]; card.hostBar=bar; objc_setAssociatedObject(bar,&sgMiniKey,card,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (card.superview!=parent) [parent addSubview:card];
    if (!CGRectEqualToRect(frame,card.frame)) card.frame=frame;
    [card applyInfo:info];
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
static void sgGeometry(UIView *bar, UIVisualEffectView *glass) {
        CGFloat h = MAX(32, bar.bounds.size.height - bar.safeAreaInsets.bottom);
        CGFloat inset = sgParam(@"SodaGlass.inset", 12, 0, 30);
        CGFloat lift = sgParam(@"SodaGlass.lift", 4, 0, 12);
        glass.frame = CGRectMake(inset, 2, MAX(1, bar.bounds.size.width - inset*2), MAX(1,h-lift));
        glass.layer.cornerRadius = sgParam(@"SodaGlass.radius", 24, 10, 36);
        glass.alpha = sgParam(@"SodaGlass.alpha", 1, 0.4, 1);
}
static IMP lunaLayout;
static char lunaTarget;
static void sgCustom(UIView *bar) {
    UIVisualEffectView *glass = objc_getAssociatedObject(bar, &sgGlass);
    if (!sgEnabled() || !bar.window) {
        [glass removeFromSuperview];
        objc_setAssociatedObject(bar, &sgGlass, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!glass) {
        Class cls = NSClassFromString(@"UIGlassEffect");
        SEL make = NSSelectorFromString(@"effectWithStyle:");
        if (![cls respondsToSelector:make]) return;
        UIVisualEffect *effect = ((id (*)(id,SEL,NSInteger))objc_msgSend)(cls,make,0);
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
    sgCustom(bar);
}
static void sgApplyUIKit(UITabBar *bar, BOOL custom) {
    if (!sgEnabled() || !bar.window || (!custom && bar.items.count < 2)) { sgRestore(bar); return; }
    if (@available(iOS 26.0, *)) {
        Class glassClass = NSClassFromString(@"UIGlassEffect");
        SEL selector = NSSelectorFromString(@"effectWithStyle:");
        if (![glassClass respondsToSelector:selector]) return;
        UIVisualEffectView *glass = objc_getAssociatedObject(bar, &sgGlass);
        if (!glass) {
            UIVisualEffect *effect = ((id (*)(id, SEL, NSInteger))objc_msgSend)(glassClass, selector, 0);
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
static void sgApplyESTabBar(UIView *bar) {
    if ([objc_getAssociatedObject(bar, &sgApplying) boolValue]) return;
    objc_setAssociatedObject(bar, &sgApplying, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
        BOOL eligible = sgEnabled() && bar.window && bar.bounds.size.width > 0 &&
            bar.bounds.size.height >= 30 && bar.bounds.size.height <= 150;
        BOOL native = [bar isKindOfClass:UITabBar.class];
        if (!eligible) {
            sgStatus(bar,sgEnabled() ? @"当前底栏未显示" : @"SodaGlass 已关闭");
            sgRestoreBackdrops(bar);
            if (native) sgRestore((UITabBar *)bar);
            else {
                [objc_getAssociatedObject(bar, &sgGlass) removeFromSuperview];
                objc_setAssociatedObject(bar, &sgGlass, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            return;
        }
        if (native) sgApplyUIKit((UITabBar *)bar, YES);
        else sgCustom(bar);
        UIVisualEffectView *glass = objc_getAssociatedObject(bar, &sgGlass);
        if (!glass) { sgRestoreProxy(bar); sgStatus(bar,@"系统玻璃不可用"); return; }
        BOOL exact = sgApplyExactESTabBackdrop(bar, glass);
        if (!exact) sgSuppressBackdrops(bar, bar, glass);
        // Only the group observed in the device report, never the full-screen wrapper.
        UIView *group = bar.superview;
        for (NSUInteger i=0; group && i<3; i++,group=group.superview) {
            if (![NSStringFromClass(group.class) isEqualToString:@"_UIBottomTabBarGroupView"]) continue;
            if (fabs(group.bounds.size.width-bar.bounds.size.width) <= 4 &&
                fabs(group.bounds.size.height-bar.bounds.size.height) <= 4)
                sgSuppressBackdrops(bar, group, glass);
            break;
        }
        if (!exact && bar.subviews.firstObject != glass) [bar sendSubviewToBack:glass];
        if (!native || !sgApplyNativeProxy((UITabBar *)bar)) sgRestoreProxy(bar);
    } @finally {
        objc_setAssociatedObject(bar, &sgApplying, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void sgLayout(UITabBar *bar, SEL cmd) {
    ((void (*)(id,SEL))originalLayout)(bar, cmd);
    if ([bar isKindOfClass:SGNativeProxyBar.class]) return;
    if (sgIsESTabBar(bar)) {
        if (!estLayout) sgApplyESTabBar(bar);
        return;
    }
    sgApplyUIKit(bar, NO);
}
static void sgESTabLayout(UIView *bar, SEL cmd) {
    ((void (*)(id,SEL))estLayout)(bar, cmd);
    sgApplyESTabBar(bar);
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
    if (objc_getAssociatedObject(v,&lunaTarget)) sgCustom(v);
    if (sgIsESTabBar(v)) { objc_setAssociatedObject(v,&sgProxyRetry,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC); [v setNeedsLayout]; [v layoutIfNeeded]; sgApplyESTabBar(v); }
    else if ([v isKindOfClass:UITabBar.class] && ![v isKindOfClass:SGNativeProxyBar.class]) { [v setNeedsLayout]; [v layoutIfNeeded]; }
    for (UIView *child in [v.subviews copy]) sgRefresh(child);
}
static UIViewController *sgPresenter(UIWindow *w) {
    UIViewController *vc=w.rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) vc=vc.presentedViewController;
    return vc;
}

/* Opt-in picker diagnostics: geometry and class names only. */
static void sgCollectPointCandidates(UIView *view, UIWindow *window, CGPoint point,
                                     NSUInteger depth, NSUInteger *budget,
                                     NSMutableArray<NSString *> *rows) {
    if (depth > 24 || *budget == 0 || rows.count >= 8 || view.hidden || view.alpha < 0.02) return;
    --(*budget);
    CGRect frame = [view convertRect:view.bounds toView:window];
    BOOL contains = CGRectContainsPoint(frame, point);
    if (!contains && view.clipsToBounds) return;
    for (UIView *child in view.subviews.reverseObjectEnumerator) {
        if (*budget == 0 || rows.count >= 8) break;
        sgCollectPointCandidates(child, window, point, depth + 1, budget, rows);
    }
    CGSize screen = window.bounds.size;
    BOOL fullScreen = frame.size.width >= 0.95 * screen.width &&
                      frame.size.height >= 0.95 * screen.height;
    if (!contains || fullScreen || rows.count >= 8 ||
        frame.size.width < 10 || frame.size.height < 10) return;
    [rows addObject:[NSString stringWithFormat:@"%@ %@ parent=%@",
                     NSStringFromClass(view.class), NSStringFromCGRect(frame),
                     view.superview ? NSStringFromClass(view.superview.class) : @"-"]];
}

static void sgAppendPointCandidates(NSMutableString *report, UIWindow *source, CGPoint p) {
    if (!source) return;
    [report appendString:@"\n视图探针 v2（仅类名和坐标）\n"];
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIWindow *w in source.windowScene.windows.reverseObjectEnumerator) {
        if (w != source && !w.hidden && w.alpha >= 0.02) [windows addObject:w];
        if (windows.count == 2) break;
    }
    [windows addObject:source];
    [windows sortUsingComparator:^NSComparisonResult(UIWindow *a, UIWindow *b) {
        if (a.windowLevel > b.windowLevel) return NSOrderedAscending;
        if (a.windowLevel < b.windowLevel) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    for (UIWindow *w in windows) {
        CGPoint hit = [source convertPoint:p toWindow:w];
        if (!CGRectContainsPoint(w.bounds, hit)) continue;
        NSMutableArray<NSString *> *rows = [NSMutableArray array];
        NSUInteger budget = 320;
        sgCollectPointCandidates(w, w, hit, 0, &budget, rows);
        [report appendFormat:@"%@ point=%@ · %@\n",
         w == source ? @"点选窗口" : @"同场景可见窗口", NSStringFromCGPoint(hit),
         rows.count ? [rows componentsJoinedByString:@"\n"] : @"没有候选"];
    }
}

@interface SGSettingsController : UITableViewController
@property(nonatomic,weak) UIWindow *hostWindow;
@end
@implementation SGSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"SodaGlass";
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:^{ if(self.hostWindow) sgRefresh(self.hostWindow); }]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section==0 ? 3 : section==1 ? 2 : 2; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return @[@"外观",@"运行状态",@"维护"][section]; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section==0) return @"原生底栏无法安全接管时自动回退。悬浮歌曲卡片是实验性功能，仅在发现及我的页面取得明确音频元数据时显示。";
    if (section==1) return @"当前版本仅适配汽水音乐 22.0.0，不修改账户、音频或付费逻辑。";
    return @"恢复仅删除 SodaGlass 自身的偏好设置。";
}
- (void)changed:(UISwitch *)sender {
    NSArray *keys=@[@"SodaGlass.enabled",@"SodaGlass.native",@"SodaGlass.mini"];
    if (sender.tag<0 || sender.tag>=3) return;
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:keys[sender.tag]];
    if (self.hostWindow) sgRefresh(self.hostWindow);
    [self.tableView reloadData];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    if (path.section==0) {
        NSArray *titles=@[@"启用 SodaGlass",@"原生悬浮底栏",@"悬浮歌曲卡片"];
        NSArray *subtitles=@[@"全局外观开关",@"系统 UIKit 负责选中效果",@"实验 · 点击进入音乐页"];
        NSArray *keys=@[@"SodaGlass.enabled",@"SodaGlass.native",@"SodaGlass.mini"];
        cell.textLabel.text=titles[path.row]; cell.detailTextLabel.text=subtitles[path.row];
        UISwitch *toggle=[UISwitch new]; toggle.tag=path.row;
        toggle.on=sgOption(keys[path.row],path.row!=2);
        toggle.enabled=path.row==0 || sgEnabled();
        [toggle addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=toggle;
    } else if (path.section==1) {
        cell.textLabel.text=path.row==0 ? @"底栏诊断" : @"宿主与版本";
        cell.detailTextLabel.text=path.row==0 ? sgLastStatus : [NSString stringWithFormat:@"%@ / %@",SG_VERSION,NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"]];
        cell.detailTextLabel.numberOfLines=0;
    } else {
        cell.textLabel.text=path.row==0 ? @"复制兼容性报告" : @"恢复默认设置";
        cell.selectionStyle=UITableViewCellSelectionStyleDefault;
        if (path.row==1) cell.textLabel.textColor=UIColor.systemRedColor;
    }
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (path.section!=2) return;
    if (path.row==0) {
        UIPasteboard.generalPasteboard.string=[NSString stringWithFormat:@"SodaGlass %@ | %@ | iOS %@\n%@\n音乐元数据：%@\n歌曲卡片：%@",SG_VERSION,NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"],UIDevice.currentDevice.systemVersion,sgLastStatus,
            sgConfirmedAudio(MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo) ? @"音频类型明确" : @"未知或非音频",sgLastMiniStatus];
        UIAlertController *notice=[UIAlertController alertControllerWithTitle:@"已复制" message:@"报告仅包含版本及兼容性状态。" preferredStyle:UIAlertControllerStyleAlert];
        [notice addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:notice animated:YES completion:nil];
    } else {
        for (NSString *key in @[@"enabled",@"native",@"mini",@"inset",@"lift",@"radius",@"alpha"])
            [NSUserDefaults.standardUserDefaults removeObjectForKey:[@"SodaGlass." stringByAppendingString:key]];
        if (self.hostWindow) sgRefresh(self.hostWindow);
        [tableView reloadData];
    }
}
@end

@interface SGDebug : NSObject
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic,strong) UITapGestureRecognizer *picker;
@property(nonatomic,strong) NSMutableArray<NSString *> *reports;
@end
@implementation SGDebug
- (instancetype)init { if ((self=[super init])) _reports=[NSMutableArray new]; return self; }
- (void)copyReport:(NSString *)report { UIPasteboard.generalPasteboard.string=report; }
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
    [a addAction:[UIAlertAction actionWithTitle:@"点选组件" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){ if(self.picker) [w removeGestureRecognizer:self.picker]; self.picker=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pick:)]; self.picker.cancelsTouchesInView=YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45*NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if(self.picker) [w addGestureRecognizer:self.picker]; }); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"调整玻璃参数" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){
        UIAlertController *b=[UIAlertController alertControllerWithTitle:@"玻璃参数" message:@"边距 / 底部留白 / 圆角 / 不透明度" preferredStyle:UIAlertControllerStyleAlert];
        NSArray *keys=@[@"SodaGlass.inset",@"SodaGlass.lift",@"SodaGlass.radius",@"SodaGlass.alpha"];
        NSArray *defaults=@[@12,@4,@24,@1];
        for(NSUInteger i=0;i<keys.count;i++) [b addTextFieldWithConfigurationHandler:^(UITextField *f){f.keyboardType=UIKeyboardTypeDecimalPad; NSNumber *value=[[NSUserDefaults standardUserDefaults] objectForKey:keys[i]] ?: defaults[i]; f.text=value.stringValue;}];
        [b addAction:[UIAlertAction actionWithTitle:@"应用" style:UIAlertActionStyleDefault handler:^(UIAlertAction *y){for(NSUInteger i=0;i<keys.count;i++) [[NSUserDefaults standardUserDefaults] setDouble:b.textFields[i].text.doubleValue forKey:keys[i]]; sgRefresh(w); }]];
        [b addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.4*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[sgPresenter(w) presentViewController:b animated:YES completion:nil];});
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"复制全部报告" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self copyReport:[self.reports componentsJoinedByString:@"\n---\n"]];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"恢复默认" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){for(NSString *key in @[@"enabled",@"native",@"mini",@"inset",@"lift",@"radius",@"alpha"]) [[NSUserDefaults standardUserDefaults] removeObjectForKey:[@"SodaGlass." stringByAppendingString:key]]; sgRefresh(w);}]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}
@end
static SGDebug *debugger;
static IMP sgOriginalNowPlayingSetter;
static void sgNowPlayingSetter(MPNowPlayingInfoCenter *center, SEL cmd, NSDictionary *info) {
    ((void(*)(id,SEL,id))sgOriginalNowPlayingSetter)(center,cmd,info);
    dispatch_async(dispatch_get_main_queue(), ^{
        for (SGNativeProxyBar *proxy in sgProxies.allObjects) {
            UITabBar *bar=proxy.hostBar;
            if (!bar || ![objc_getAssociatedObject(bar,&sgProxyActive) boolValue]) continue;
            if (sgBarVisible(bar)) sgUpdateCenter(bar);
            sgUpdateMini(bar);
        }
    });
}
static void sgAttach(UIWindow *w) {
    if (!w || objc_getAssociatedObject(w,&sgGesture)) return;
    UILongPressGestureRecognizer *g=[[UILongPressGestureRecognizer alloc] initWithTarget:debugger action:@selector(menu:)];
    g.numberOfTouchesRequired=2; g.minimumPressDuration=0.8; g.cancelsTouchesInView=NO;
    [w addGestureRecognizer:g]; objc_setAssociatedObject(w,&sgGesture,g,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
__attribute__((constructor)) static void sgInit(void) {
    if (![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.soda.music"]) return;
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
        Method setter=class_getInstanceMethod(MPNowPlayingInfoCenter.class,@selector(setNowPlayingInfo:));
        if (setter) {
            sgOriginalNowPlayingSetter=method_getImplementation(setter);
            class_replaceMethod(MPNowPlayingInfoCenter.class,@selector(setNowPlayingInfo:),(IMP)sgNowPlayingSetter,method_getTypeEncoding(setter));
        }
        [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:YES block:^(NSTimer *timer){
            for (SGNativeProxyBar *proxy in sgProxies.allObjects) {
                UITabBar *bar=proxy.hostBar;
                if (!bar) { [proxy removeFromSuperview]; continue; }
                if (!sgVisibleIn(bar,bar.window) || !bar.window || bar.window!=proxy.window || bar.superview!=proxy.superview) {
                    sgRestoreProxy(bar); continue;
                }
                if ([objc_getAssociatedObject(bar,&sgProxyActive) boolValue] && sgBarVisible(bar)) {
                    NSString *problem=sgProxyProblem(proxy);
                    if (problem) { sgProxyFail(bar,problem); sgRestoreProxy(bar); }
                    else sgUpdateCenter(bar);
                }
            }
            for (UITabBar *bar in sgMiniBars.allObjects) sgUpdateMini(bar);
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){ if([n.object isKindOfClass:UIWindow.class]) { sgInstallESTab(); sgAttach(n.object); } }];
        for(UIScene *scene in UIApplication.sharedApplication.connectedScenes) if([scene isKindOfClass:UIWindowScene.class]) for(UIWindow *w in ((UIWindowScene *)scene).windows) sgAttach(w);
    });
}


