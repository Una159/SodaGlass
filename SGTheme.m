#import "SGTheme.h"
#import "Sources/Adapters/Soda22/SGSoda22Adapter.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

static NSArray<NSString *> *keys;
static NSArray<NSString *> *titles;
static NSMapTable<UIView *,id> *states;
static NSMutableDictionary *counts;
static NSString *lastReport=@"尚未进行全局扫描";
static BOOL running,queued,installed;
static IMP originalAppear;
static NSMapTable<Class,NSValue *> *instantLayoutIMPs;
static NSMapTable<Class,NSValue *> *instantMoveIMPs;
NSArray<NSString *> *SGThemeKeys(void) {
    if (!keys) keys=@[@"tab",@"navigation",@"search",@"playback",@"cards",@"menus",@"lists",@"settings",@"buttons"];
    return keys;
}
NSArray<NSString *> *SGThemeTitles(void) {
    if (!titles) titles=@[@"底部导航",@"顶部导航",@"搜索控件",@"播放控件",@"歌曲卡片",@"弹窗菜单",@"列表面板",@"设置界面",@"界面按钮"];
    return titles;
}
static BOOL pref(NSString *key,BOOL fallback) {
    id value=[NSUserDefaults.standardUserDefaults objectForKey:key];
    return [value isKindOfClass:NSNumber.class]?[value boolValue]:fallback;
}
BOOL SGThemeEnabled(NSString *key) {
    return pref(@"SodaGlass.enabled",YES) && pref(@"SodaGlass.modulesEnabled",YES) && pref([@"SodaGlass.module." stringByAppendingString:key],YES);
}
static BOOL componentPref(NSString *key) {
    return pref([@"SodaGlass.component." stringByAppendingString:key],YES);
}
static NSString *miniControlRole(UIControl *control) {
    if (!control) return @"other";
    NSMutableString *joined=[NSMutableString string];
    for (id target in control.allTargets) {
        NSArray<NSString *> *actions=[control actionsForTarget:target forControlEvent:UIControlEventAllEvents];
        for (NSString *action in actions) [joined appendFormat:@" %@ ",action.lowercaseString];
    }
    NSString *s=joined.lowercaseString;
    if ([s containsString:@"play"] || [s containsString:@"pause"] || [s containsString:@"toggleplay"]) return @"playPause";
    if ([s containsString:@"next"] || [s containsString:@"skipforward"] || [s containsString:@"forward"]) return @"next";
    if ([s containsString:@"open"] || [s containsString:@"present"] || [s containsString:@"expand"] ||
        [s containsString:@"detail"] || [s containsString:@"player"]) return @"expand";
    return @"other";
}
static NSInteger style(void) {
    id value=[NSUserDefaults.standardUserDefaults objectForKey:@"SodaGlass.material"];
    // Default to the native glass-backed standard material. Style 2 remains an explicit blur fallback.
    NSInteger selected=[value isKindOfClass:NSNumber.class] ? [value integerValue] : 0;
    return MAX(0,MIN(2,selected));
}
static CGFloat number(NSString *key,CGFloat fallback,CGFloat lo,CGFloat hi) {
    id value=[NSUserDefaults.standardUserDefaults objectForKey:key];
    CGFloat result=[value isKindOfClass:NSNumber.class] ? [value doubleValue] : fallback;
    if (!isfinite(result)) result=fallback;
    return MAX(lo,MIN(hi,result));
}
UIVisualEffect *SGThemeEffect(void) {
    Class cls=NSClassFromString(@"UIGlassEffect"); SEL make=NSSelectorFromString(@"effectWithStyle:");
    NSInteger selected=style();
    if (selected!=2 && [cls respondsToSelector:make]) {
        UIVisualEffect *eff=((id(*)(id,SEL,NSInteger))objc_msgSend)(cls,make,selected);
        if (eff) return eff;
    }
    // Fail closed to UIKit's supported material when UIGlassEffect is unavailable or the user selects fallback.
    return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
}
@interface SGThemeState : NSObject
@property(nonatomic,strong) UIVisualEffectView *pane;
@property(nonatomic,strong) UIColor *oldBackground;
@property(nonatomic,strong) UIView *oldCollectionBackground;
@property(nonatomic,assign) BOOL collectionPane;
@property(nonatomic,copy) NSString *module;
@property(nonatomic,assign) NSInteger material;
@property(nonatomic,strong) NSArray *navOriginal;
@property(nonatomic,strong) NSArray *navApplied;
@property(nonatomic,strong) NSMapTable<UIView *,UIColor *> *discoveryColors;
@end
@implementation SGThemeState
@end
static BOOL nameHas(NSString *name,NSArray *words) {
    for (NSString *word in words) if ([name containsString:word]) return YES;
    return NO;
}
static BOOL isSodaSettings(UIView *v) {
    for (UIResponder *r=v;r;r=r.nextResponder) {
        if ([NSStringFromClass(r.class) hasPrefix:@"SGSettingsController"]) return YES;
    }
    return NO;
}
static BOOL soda22(void) {
    return [NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] isEqual:@"22.0.0"];
}
static BOOL discoveryHeader(UIView *v, UIWindow *w) {
    if (!soda22() || ![v isKindOfClass:UICollectionView.class] ||
        ![NSStringFromClass(v.superview.class) isEqualToString:@"DanceUIParchment.PagingView"]) return NO;
    CGRect r=[v convertRect:v.bounds toView:w];
    if (r.size.height<38 || r.size.height>52 || r.size.width<w.bounds.size.width*0.9 || CGRectGetMinY(r)<75 || CGRectGetMaxY(r)>200) return NO;
    UICollectionView *c=(UICollectionView *)v;
    for (UICollectionViewCell *cell in c.visibleCells)
        if ([NSStringFromClass(cell.class) isEqualToString:@"DanceUIParchment.PageItemCell"]) return YES;
    return NO;
}
static BOOL standaloneSearch(UIView *v,UIWindow *w) {
    if (!soda22() || !w || ![NSStringFromClass(v.class) isEqual:@"DanceUI._InheritedView"] || ![NSStringFromClass(v.superview.class) containsString:@"V6Search10SearchView"]) return NO;
    CGRect r=[v convertRect:v.bounds toView:w];
    if (r.size.width<w.bounds.size.width*0.70 || r.size.width>w.bounds.size.width || r.size.height<30 || r.size.height>48 || CGRectGetMinY(r)<45 || CGRectGetMinY(r)>110) return NO;
    for (UIView *child in v.subviews) if ([NSStringFromClass(child.class) isEqual:@"DanceUI._UIShapeHitTestingView"]) return YES;
    return NO;
}
static BOOL sgClassIs(NSString *n, NSString *exact) { return [n isEqualToString:exact.lowercaseString]; }
static NSString *moduleFor(UIView *v,UIWindow *w) {
    BOOL discovery=discoveryHeader(v,w);
    if ([v isKindOfClass:UIWindow.class] || [v isKindOfClass:UIImageView.class] ||
        [v isKindOfClass:UILabel.class] || ([v isKindOfClass:UIScrollView.class] && !discovery) ||
        [v isKindOfClass:UIVisualEffectView.class] || [v isKindOfClass:UISwitch.class]) return nil;
    NSString *className=NSStringFromClass(v.class);
    NSString *n=className.lowercaseString;
    BOOL v22=soda22();
    if ([n hasPrefix:@"sg"] || ([n containsString:@"tabbar"] && !discovery) || [n containsString:@"itemcontainer"]) return nil;
    for (UIView *p=v.superview;p && p!=w;p=p.superview) {
        if ([p isKindOfClass:UIVisualEffectView.class] || [p isKindOfClass:UITabBar.class] ||
            [NSStringFromClass(p.class).lowercaseString containsString:@"tabbar"]) return nil;
        if ([states objectForKey:p]) return nil;
    }
    if (isSodaSettings(v)) return nil;
    CGRect r=[v convertRect:v.bounds toView:w];
    if (r.size.width<30 || r.size.height<24 || r.size.height>MIN(420,w.bounds.size.height*0.55)) return nil;

    // Soda 22.0.0: explicit runtime/binary-confirmed surfaces only.
    if (v22) {
        // Discovery's SwiftUI SearchBar is the actual floating search surface.
        if (componentPref(@"search") && SGSodaSurfaceForClassName(className)==SGSodaSurfaceSearch && r.size.height>=30 && r.size.height<=52) return @"search";
        // Real compact actions confirmed in the device graph.
        if (componentPref(@"collect") && SGSodaSurfaceForClassName(className)==SGSodaSurfaceButton && sgClassIs(n,@"BNSceneContract.BNCollectButton") && r.size.width>=30 && r.size.width<=100 && r.size.height>=24 && r.size.height<=48) return @"buttons";
        if (componentPref(@"libraryPlay") && [n containsString:@"bnuser21librarycellplaybutton"] && r.size.width>=28 && r.size.width<=48 && r.size.height>=28 && r.size.height<=48) return @"buttons";
        // PageItemCell is eligible only as a top paging chip. Never glass video/content cells.
        if (componentPref(@"pageTabs") && sgClassIs(n,@"DanceUIParchment.PageItemCell") && r.size.height>=36 && r.size.height<=50 &&
            r.size.width>=36 && r.size.width<=180 && CGRectGetMinY(r)>=90 && CGRectGetMaxY(r)<=170) return @"buttons";
        // 22.0.0 confirmed compact interactive surfaces from the device graph.
        // These rules are deliberately geometry + ancestry constrained: content cards remain untouched.
        if (componentPref(@"commentSort") && [n containsString:@"commentsorttypeselectview"] && r.size.width>=55 && r.size.width<=110 && r.size.height>=28 && r.size.height<=44) return @"buttons";
        if (sgClassIs(n,@"DanceUI._UIGraphicsView") && r.size.width>=30 && r.size.width<=96 && r.size.height>=28 && r.size.height<=48) {
            NSString *pn=NSStringFromClass(v.superview.class).lowercaseString;
            if ([pn containsString:@"hosting"] || [pn containsString:@"platformgroupcontainer"] || [pn containsString:@"inheritedview"]) return @"buttons";
        }
        // Me page: only compact descendants of the navigation host may receive individual glass.
        for (UIView *p=v.superview;p && p!=w;p=p.superview) {
            NSString *pn=NSStringFromClass(p.class).lowercaseString;
            if (componentPref(@"profileActions") && sgClassIs(pn,@"BNUser.MeNaviBar") && r.size.width<=64 && r.size.height<=48) return @"buttons";
        }
        // Settings 22.0.0: confirmed row/switch hosts may receive their own glass.
        if (componentPref(@"settingsSwitch") && sgClassIs(n,@"BNUser.SettingSwitchView") && r.size.width>=38 && r.size.width<=52 &&
            r.size.height>=22 && r.size.height<=32) return @"settings";
        if (componentPref(@"settingsRows") &&
            (sgClassIs(n,@"BNUser.SettingArrowCell") || sgClassIs(n,@"BNUser.SettingSwitchCell") ||
             sgClassIs(n,@"_TtC6BNUser16SettingArrowCell") || sgClassIs(n,@"_TtC6BNUser17SettingSwitchCell")) &&
            r.size.width>=260 && r.size.height>=38 && r.size.height<=88) return @"settings";
        if (sgClassIs(n,@"BNUser.SettingSectionHeaderView")) return nil;

        SGSodaSurface surface=SGSodaSurfaceForClassName(className);

        // Binary/runtime-confirmed Me navigation host. Keep the geometry narrow enough
        // to avoid turning arbitrary full-screen containers into glass.
        if (componentPref(@"navigation") && surface==SGSodaSurfaceNavigation &&
            r.size.width>=w.bounds.size.width*0.55 && r.size.height>=36 && r.size.height<=120)
            return @"navigation";

        // The 22.0.0 device graph confirms BNPlayInterface.BNPlayIndicatorView as the
        // persistent compact player surface (84x60 in the captured iPhone layout).
        if (componentPref(@"miniPlayer") && [className isEqualToString:@"BNPlayInterface.BNPlayIndicatorView"] &&
            r.size.width>=60 && r.size.width<=180 && r.size.height>=44 && r.size.height<=90)
            return @"playback";

        // Semantically confirmed playback sub-surfaces. Keep cells/containers opt-in
        // because these can occupy large content areas.
        if (componentPref(@"lyrics") &&
            ([className isEqualToString:@"BNPlay.ShortLyricCell"] || [className isEqualToString:@"_TtC6BNPlay14ShortLyricCell"]) &&
            r.size.height>=24 && r.size.height<=180) return @"playback";
        if (componentPref(@"comments") &&
            ([className isEqualToString:@"BNPlay.BNFeaturedCommentCell"] || [className isEqualToString:@"_TtC6BNPlay21BNFeaturedCommentCell"]) &&
            r.size.height>=36 && r.size.height<=220) return @"playback";
        if (componentPref(@"playTitle") &&
            ([className isEqualToString:@"BNPlay.BNPlaySongtabTitleView"] || [className isEqualToString:@"BNPlay.SongTabTitleView"] ||
             [className isEqualToString:@"_TtC6BNPlay22BNPlaySongtabTitleView"] || [className isEqualToString:@"_TtC6BNPlay16SongTabTitleView"]) &&
            r.size.height>=24 && r.size.height<=100) return @"playback";
        if (componentPref(@"listenVideo") &&
            ([className isEqualToString:@"BNPlay.ListenVideoNestedCollectionView"] || [className isEqualToString:@"_TtC6BNPlay31ListenVideoNestedCollectionView"]) &&
            r.size.width>=w.bounds.size.width*0.75 && r.size.height>=120) return @"playback";

        // Give compact controls inside the confirmed mini-player their own material.
        for (UIView *p=v.superview;p && p!=w;p=p.superview) {
            if ([NSStringFromClass(p.class) isEqualToString:@"BNPlayInterface.BNPlayIndicatorView"]) {
                if ([v isKindOfClass:UIControl.class] && r.size.width>=24 && r.size.width<=72 &&
                    r.size.height>=24 && r.size.height<=72) {
                    NSString *role=miniControlRole((UIControl *)v);
                    if ([role isEqualToString:@"playPause"] && componentPref(@"miniPlayPause")) return @"buttons";
                    if ([role isEqualToString:@"next"] && componentPref(@"miniNext")) return @"buttons";
                    if ([role isEqualToString:@"expand"] && componentPref(@"miniExpand")) return @"buttons";
                    if ([role isEqualToString:@"other"] && componentPref(@"miniControls")) return @"buttons";
                }
                if ([className isEqualToString:@"_TtCC15BNPlayInterface19BNPlayIndicatorView21CircularSongCoverView"] &&
                    r.size.width>=36 && r.size.width<=64 && r.size.height>=36 && r.size.height<=64 &&
                    componentPref(@"miniCover"))
                    return @"buttons";
            }
        }

        // Other confirmed content/layout hosts remain native until their exact visual role
        // is verified, preventing global glass from covering scroll/content surfaces.
        if (surface==SGSodaSurfacePageBar || surface==SGSodaSurfaceProfile ||
            surface==SGSodaSurfacePlayback || surface==SGSodaSurfaceDiscovery ||
            surface==SGSodaSurfaceSettings)
            return nil;
        // 22.0.0 must not fall through to broad name heuristics: they caused lists=8/buttons=7.
        return nil;
    }

    // Compatibility fallback for non-22 builds only.
    if (discovery) return nil;
    if (standaloneSearch(v,w)) return @"search";
    if ([v isKindOfClass:UINavigationBar.class] || nameHas(n,@[@"navigationbar",@"navbar",@"topbar"])) return @"navigation";
    if ([v isKindOfClass:UISearchBar.class] || nameHas(n,@[@"searchbar",@"searchbox",@"searchfield",@"searchinput"])) return @"search";
    if ([v isKindOfClass:UISlider.class] || nameHas(n,@[@"playpause",@"playbutton",@"pausebutton",@"playbackcontrol",@"progressslider",@"playercontrol"])) return @"playback";
    if (nameHas(n,@[@"songcard",@"musiccard",@"trackcard",@"albumcard",@"playlistcard",@"miniplayer",@"nowplayingcard"])) return @"cards";
    if (nameHas(n,@[@"actionmenu",@"contextmenu",@"actionsheet",@"popover",@"alertcontent",@"dialogcontent",@"popupcontent",@"menupanel"])) return @"menus";
    if (nameHas(n,@[@"commentcell",@"songcell",@"trackcell",@"musiccell",@"playlistcell",@"commentpanel",@"songlistpanel"])) return @"lists";
    if (nameHas(n,@[@"settingcell",@"settingscell",@"settingitem",@"settingsitem",@"settingspanel"])) return @"settings";
    return nil;
}
static BOOL visible(UIView *v,UIWindow *w) {
    if (v!=w && v.window!=w) return NO;
    for (UIView *p=v;p;p=p.superview) if (p.hidden || p.alpha<0.05 || p.layer.hidden || p.layer.opacity<0.05) return NO;
    CGRect r=[v convertRect:v.bounds toView:w];
    r=CGRectIntersection(r,w.bounds);
    for (UIView *p=v.superview;p && p!=w;p=p.superview) if (p.clipsToBounds) r=CGRectIntersection(r,[p convertRect:p.bounds toView:w]);
    return !CGRectIsEmpty(r);
}
static NSArray *navValues(UINavigationBar *b) {
    return @[b.standardAppearance,b.scrollEdgeAppearance?:NSNull.null,b.compactAppearance?:NSNull.null,b.compactScrollEdgeAppearance?:NSNull.null];
}
static void navSet(UINavigationBar *b,NSArray *a) {
    b.standardAppearance=a[0];
    b.scrollEdgeAppearance=a[1]==NSNull.null?nil:a[1];
    b.compactAppearance=a[2]==NSNull.null?nil:a[2];
    b.compactScrollEdgeAppearance=a[3]==NSNull.null?nil:a[3];
}
static void restore(UIView *v,SGThemeState *s) {
    if (s.navOriginal && [v isKindOfClass:UINavigationBar.class]) {
        // Restore only if the host has not replaced our appearance.
        UINavigationBar *b=(UINavigationBar *)v;
        NSArray *current=navValues(b);
        NSMutableArray *merged=[current mutableCopy];
        for (NSUInteger i=0;i<4;i++) if ([current[i] isEqual:s.navApplied[i]]) merged[i]=s.navOriginal[i];
        navSet(b,merged);
    }
    for (UIView *child in s.discoveryColors.keyEnumerator.allObjects) {
        // Dynamic collection hierarchies may detach or recycle background views.
        // Restore only descendants that still belong to the original host.
        if ([child isDescendantOfView:v] &&
            [child.backgroundColor isEqual:UIColor.clearColor])
            child.backgroundColor=[s.discoveryColors objectForKey:child];
    }
    if (s.pane) {
        if (s.collectionPane && [v isKindOfClass:UICollectionView.class] && ((UICollectionView *)v).backgroundView==s.pane) ((UICollectionView *)v).backgroundView=s.oldCollectionBackground;
        [s.pane removeFromSuperview];
        if ([v.backgroundColor isEqual:UIColor.clearColor]) v.backgroundColor=s.oldBackground;
    }
    [states removeObjectForKey:v];
}
static void bump(NSString *module,NSString *field) {
    NSMutableDictionary *d=counts[module]; if (!d) { d=[NSMutableDictionary dictionary]; counts[module]=d; }
    d[field]=@([d[field] unsignedIntegerValue]+1);
}
static BOOL discoverySurface(UIView *v,NSString *module) {
    NSString *n=NSStringFromClass(v.class);
    return soda22() && (([module isEqual:@"search"] && ([n containsString:@"STDiscovery9SearchBar"] || standaloneSearch(v,v.window))) ||
        ([module isEqual:@"cards"] && [n containsString:@"STDiscovery"] && [n containsString:@"UIHostingCellContentView"]));
}
static void discoveryBackgrounds(UIView *host,UIView *node,SGThemeState *s,NSUInteger depth,NSUInteger *remaining) {
    if (!*remaining || depth>5 || node==s.pane || node.hidden || node.alpha<0.05) return;
    --*remaining;
    if (node!=host && [NSStringFromClass(node.class) isEqual:@"DanceUI._UIShapeHitTestingView"] &&
        node.subviews.count==0 && !node.layer.contents && !node.layer.mask && node.layer.sublayers.count==0) {
        CGRect r=[node convertRect:node.bounds toView:host];
        CGRect b=host.bounds;
        CGRect intersection=CGRectIntersection(r,b);
        CGFloat area=b.size.width*b.size.height;
        if (area>0 && !CGRectIsNull(intersection) && intersection.size.width*intersection.size.height>=area*0.90 &&
            r.size.width<=b.size.width*1.1 && r.size.height<=b.size.height*1.1 &&
            node.backgroundColor && CGColorGetAlpha(node.backgroundColor.CGColor)>=0.04) {
            if (!s.discoveryColors) s.discoveryColors=[NSMapTable weakToStrongObjectsMapTable];
            [s.discoveryColors setObject:node.backgroundColor forKey:node];
            node.backgroundColor=UIColor.clearColor;
        }
    }
    for (UIView *child in node.subviews) discoveryBackgrounds(host,child,s,depth+1,remaining);
}
static BOOL nestedCover(UIView *host,UIView *node,UIView *pane,NSUInteger depth,NSUInteger *remaining) {
    if (!*remaining || depth>6 || node==pane || node.hidden || node.alpha<0.9 || node.layer.hidden || node.layer.opacity<0.9) return NO;
    --*remaining;
    CGRect r=[node convertRect:node.bounds toView:host];
    for (UIView *p=node.superview;p && p!=host;p=p.superview)
        if (p.clipsToBounds) r=CGRectIntersection(r,[p convertRect:p.bounds toView:host]);
    r=CGRectIntersection(r,pane.frame);
    CGFloat area=pane.bounds.size.width*pane.bounds.size.height;
    if (area>0 && !CGRectIsNull(r) && r.size.width*r.size.height>area*0.85 &&
        node.backgroundColor && CGColorGetAlpha(node.backgroundColor.CGColor)>0.9) return YES;
    for (UIView *child in node.subviews) if (nestedCover(host,child,pane,depth+1,remaining)) return YES;
    return NO;
}
static BOOL blocked(UIView *v,UIView *pane) {
    // Geometric suspect only, not a pixel-level optical test.
    if (!pane || pane.superview!=v) return NO;
    NSArray *children=v.subviews; NSUInteger start=[children indexOfObjectIdenticalTo:pane];
    if (start==NSNotFound) return YES;
    for (NSUInteger i=start+1;i<children.count;i++) {
        UIView *c=children[i]; if (c.hidden || c.alpha<0.9 || [c isKindOfClass:UIControl.class]) continue;
        CGRect r=CGRectIntersection(c.frame,pane.frame);
        CGFloat area=pane.bounds.size.width*pane.bounds.size.height;
        if (area>0 && CGRectGetWidth(r)*CGRectGetHeight(r)>area*0.85 &&
            c.backgroundColor && CGColorGetAlpha(c.backgroundColor.CGColor)>0.9) return YES;
    }
    return NO;
}
static void apply(UIView *v,NSString *module,NSUInteger *mutationBudget) {
    SGThemeState *s=[states objectForKey:v];
    if (!s && !*mutationBudget) { bump(module,@"deferred"); return; }
    if (!s) {
        --*mutationBudget;
        s=[SGThemeState new]; s.module=module; s.material=-1;
        [states setObject:s forKey:v];
    }
    NSInteger mode=style();
    if ([v isKindOfClass:UINavigationBar.class]) {
        UINavigationBar *bar=(UINavigationBar *)v;
        NSArray *current=navValues(bar);
        if (!s.navOriginal || s.material!=mode) {
            NSMutableArray *original=[current mutableCopy];
            if (s.navApplied) for (NSUInteger i=0;i<4;i++) if ([current[i] isEqual:s.navApplied[i]]) original[i]=s.navOriginal[i];
            s.navOriginal=original;
            NSMutableArray *a=[NSMutableArray array];
            for (id obj in original) {
                if (obj==NSNull.null) { [a addObject:obj]; continue; }
                UINavigationBarAppearance *p=[obj copy];
                p.backgroundColor=UIColor.clearColor; p.backgroundImage=nil; p.backgroundEffect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
                [a addObject:p];
            }
            navSet(bar,a);
            s.navApplied=navValues(bar); s.material=mode;
        }
        if ([navValues(bar) isEqual:s.navApplied]) { bump(module,@"applied"); if (bar.standardAppearance.backgroundEffect) { bump(module,@"material"); bump(module,@"blur"); } } else bump(module,@"covered");
        return;
    }
    if (!s.pane) {
        s.oldBackground=v.backgroundColor;
        s.pane=[[UIVisualEffectView alloc] initWithEffect:SGThemeEffect()];
        s.pane.userInteractionEnabled=NO; s.pane.accessibilityElementsHidden=YES;
        s.pane.clipsToBounds=YES; s.pane.layer.cornerCurve=kCACornerCurveContinuous;
        s.pane.layer.borderWidth=0.5; s.pane.layer.borderColor=[UIColor.whiteColor colorWithAlphaComponent:0.18].CGColor;
        if (discoveryHeader(v,v.window)) {
            UICollectionView *collection=(UICollectionView *)v;
            s.collectionPane=YES; s.oldCollectionBackground=collection.backgroundView;
            collection.backgroundView=s.pane;
        } else [v insertSubview:s.pane atIndex:0];
        s.material=mode;
    }
    if (s.collectionPane) {
        UICollectionView *collection=(UICollectionView *)v;
        if (collection.backgroundView!=s.pane) { s.oldCollectionBackground=collection.backgroundView; collection.backgroundView=s.pane; }
    } else if (s.pane.superview!=v) [v insertSubview:s.pane atIndex:0];
    if (s.material!=mode) { s.pane.effect=SGThemeEffect(); s.material=mode; }
    if (v.backgroundColor && ![v.backgroundColor isEqual:UIColor.clearColor]) {
        s.oldBackground=v.backgroundColor; v.backgroundColor=UIColor.clearColor;
    }
    CGFloat horizontal=MIN(12,MAX(2,v.bounds.size.width*0.035));
    CGFloat vertical=MIN(5,MAX(1,v.bounds.size.height*0.06));
    CGRect r=CGRectInset(v.bounds,horizontal,vertical);
    if (discoverySurface(v,module)) r=v.bounds;
    if (!s.collectionPane && !CGRectEqualToRect(r,s.pane.frame)) s.pane.frame=r;
    CGFloat radius=MIN(r.size.height*0.5,number(@"SodaGlass.globalRadius",24,8,48));
    CGFloat alpha=number(@"SodaGlass.globalAlpha",1,0.4,1);
    if (fabs(s.pane.layer.cornerRadius-radius)>0.01) s.pane.layer.cornerRadius=radius;
    if (fabs(s.pane.alpha-alpha)>0.01) s.pane.alpha=alpha;
    bump(module,@"applied");
    if (s.pane.effect && (s.collectionPane ? ((UICollectionView *)v).backgroundView==s.pane : s.pane.superview==v) && !s.pane.hidden && s.pane.alpha>0.01) { bump(module,@"material"); bump(module,[s.pane.effect isKindOfClass:UIBlurEffect.class]?@"blur":@"glass"); }
    BOOL covered=blocked(v,s.pane);
    if (discoverySurface(v,module)) {
        NSUInteger remaining=80;
        discoveryBackgrounds(v,v,s,0,&remaining);
        for (UIView *child in s.discoveryColors.keyEnumerator.allObjects)
            if ([child.backgroundColor isEqual:UIColor.clearColor]) bump(module,@"backgroundCleared");
        remaining=100;
        covered=NO;
        for (UIView *child in v.subviews) if (nestedCover(v,child,s.pane,0,&remaining)) { covered=YES; break; }
    }
    if (covered) bump(module,@"covered");
}
static NSMapTable<UIView *,NSString *> *hiddenWidgets;
static NSString *hideKey(UIView *v) {
    if (!soda22()) return nil;
    NSString *n=NSStringFromClass(v.class);
    if ([n isEqualToString:@"STTreasure.CoinWidgetClaimableView"]) return @"SodaGlass.hide.coin";
    if ([n containsString:@"HeaderListenDurationView"] && [NSStringFromClass(v.superview.class) isEqualToString:@"BNUser.STUserFrameView"]) return @"SodaGlass.hide.duration";
    return nil;
}
static void walk(UIView *v,UIWindow *w,NSUInteger *budget,NSUInteger *mutations,NSUInteger depth) {
    if (!*budget || depth>35 || !visible(v,w)) return;
    --*budget;
    NSString *hide=hideKey(v);
    if (hide && pref(@"SodaGlass.enabled",YES) && pref(hide,NO)) {
        [hiddenWidgets setObject:hide forKey:v];
        v.hidden=YES;
        return;
    }
    BOOL tabApplied=NO,tabMaterial=NO,tabGlass=NO,tabBlur=NO;
    if (SGThemeTabProbe(v,&tabApplied,&tabMaterial,&tabGlass,&tabBlur)) { bump(@"tab",@"matched"); if(tabApplied) bump(@"tab",@"applied"); if(tabMaterial) bump(@"tab",@"material"); if(tabGlass) bump(@"tab",@"glass"); if(tabBlur) bump(@"tab",@"blur"); return; }
    NSString *module=moduleFor(v,w);
    SGThemeState *s=[states objectForKey:v];
    if (s && (![s.module isEqual:module] || !SGThemeEnabled(s.module))) { restore(v,s); s=nil; }
    if (module) {
        bump(module,@"matched");
        if (SGThemeEnabled(module)) apply(v,module,mutations);
    }
    // Do not layer additional effects inside a decorated container.
    if (module && [states objectForKey:v]) return;
    for (UIView *c in [v.subviews copy]) walk(c,w,budget,mutations,depth+1);
}

static BOOL runtimeSuspended=NO;
BOOL SGThemeRuntimeSuspended(void) { return runtimeSuspended; }

static BOOL instantEnabled(void) { return !runtimeSuspended && pref(@"SodaGlass.instantGlass",YES); }

static void applyImmediate(UIView *view) {
    if (!instantEnabled() || !view || !view.window || ![NSThread isMainThread]) return;
    UIWindow *window=view.window;
    if (window.hidden || window.windowScene.activationState!=UISceneActivationStateForegroundActive || !visible(view,window)) return;
    if (!states) states=[NSMapTable weakToStrongObjectsMapTable];
    NSString *module=moduleFor(view,window);
    SGThemeState *state=[states objectForKey:view];
    if (state && (![state.module isEqual:module] || !SGThemeEnabled(state.module))) {
        restore(view,state);
        state=nil;
    }
    if (!module || !SGThemeEnabled(module)) return;
    NSUInteger mutationBudget=1;
    apply(view,module,&mutationBudget);
}

static IMP instantOriginalIMP(id object, NSMapTable<Class,NSValue *> *table) {
    for (Class cls=object_getClass(object); cls; cls=class_getSuperclass(cls)) {
        NSValue *value=[table objectForKey:cls];
        if (value) return value.pointerValue;
    }
    return NULL;
}

static void instantLayout(id self, SEL cmd) {
    IMP original=instantOriginalIMP(self,instantLayoutIMPs);
    if (original) ((void(*)(id,SEL))original)(self,cmd);
    applyImmediate((UIView *)self);
}

static void instantMove(id self, SEL cmd) {
    IMP original=instantOriginalIMP(self,instantMoveIMPs);
    if (original) ((void(*)(id,SEL))original)(self,cmd);
    applyImmediate((UIView *)self);
}

static void hookInstantClass(Class cls) {
    if (!cls || ![cls isSubclassOfClass:UIView.class]) return;
    Method layout=class_getInstanceMethod(cls,@selector(layoutSubviews));
    if (layout) {
        IMP old=method_getImplementation(layout);
        const char *types=method_getTypeEncoding(layout);
        class_addMethod(cls,@selector(layoutSubviews),old,types);
        Method own=class_getInstanceMethod(cls,@selector(layoutSubviews));
        IMP ownIMP=method_getImplementation(own);
        if (ownIMP!=(IMP)instantLayout) {
            [instantLayoutIMPs setObject:[NSValue valueWithPointer:ownIMP] forKey:cls];
            class_replaceMethod(cls,@selector(layoutSubviews),(IMP)instantLayout,types);
        }
    }
    Method move=class_getInstanceMethod(cls,@selector(didMoveToWindow));
    if (move) {
        IMP old=method_getImplementation(move);
        const char *types=method_getTypeEncoding(move);
        class_addMethod(cls,@selector(didMoveToWindow),old,types);
        Method own=class_getInstanceMethod(cls,@selector(didMoveToWindow));
        IMP ownIMP=method_getImplementation(own);
        if (ownIMP!=(IMP)instantMove) {
            [instantMoveIMPs setObject:[NSValue valueWithPointer:ownIMP] forKey:cls];
            class_replaceMethod(cls,@selector(didMoveToWindow),(IMP)instantMove,types);
        }
    }
}

static void installInstantHooks(void) {
    instantLayoutIMPs=[NSMapTable strongToStrongObjectsMapTable];
    instantMoveIMPs=[NSMapTable strongToStrongObjectsMapTable];
    NSArray<NSString *> *names=@[
        @"DanceUIParchment.PageItemCell",
        @"BNPlayInterface.BNPlayIndicatorView",
        @"_TtCC15BNPlayInterface19BNPlayIndicatorView21CircularSongCoverView",
        @"BNPlay.ShortLyricCell", @"_TtC6BNPlay14ShortLyricCell",
        @"BNPlay.BNFeaturedCommentCell", @"_TtC6BNPlay21BNFeaturedCommentCell",
        @"BNPlay.BNPlaySongtabTitleView", @"_TtC6BNPlay22BNPlaySongtabTitleView",
        @"BNPlay.SongTabTitleView", @"_TtC6BNPlay16SongTabTitleView",
        @"BNUser.SettingArrowCell", @"_TtC6BNUser16SettingArrowCell",
        @"BNUser.SettingSwitchCell", @"_TtC6BNUser17SettingSwitchCell",
        @"BNUser.SettingSwitchView",
        @"BNSceneContract.BNCollectButton"
    ];
    for (NSString *name in names) hookInstantClass(NSClassFromString(name));
}

void SGThemeRefresh(void) {
    if (![NSThread isMainThread] || running) return;
    if (runtimeSuspended) {
        if (!states) states=[NSMapTable weakToStrongObjectsMapTable];
        for (UIView *v in states.keyEnumerator.allObjects) {
            SGThemeState *state=[states objectForKey:v];
            if (state) restore(v,state);
        }
        if (hiddenWidgets) {
            for (UIView *v in hiddenWidgets.keyEnumerator.allObjects) {
                if (v.hidden) v.hidden=NO;
                [hiddenWidgets removeObjectForKey:v];
            }
        }
        lastReport=@"global suspended=1 reason=runtime-protection\n";
        return;
    }
    running=YES;
    @try {
        if (!states) states=[NSMapTable weakToStrongObjectsMapTable];
        if (!hiddenWidgets) hiddenWidgets=[NSMapTable weakToStrongObjectsMapTable];
        for (UIView *v in hiddenWidgets.keyEnumerator.allObjects) {
            NSString *key=[hiddenWidgets objectForKey:v];
            // Disabling the tweak must release visibility changes it owns.
            if (!pref(@"SodaGlass.enabled",YES) || !pref(key,NO) ||
                ![hideKey(v) isEqual:key]) {
                if (v.hidden) v.hidden=NO;
                [hiddenWidgets removeObjectForKey:v];
            }
        }
        counts=[NSMutableDictionary dictionary];
        for (UIView *v in states.keyEnumerator.allObjects) {
            SGThemeState *s=[states objectForKey:v];
            if (!SGThemeEnabled(s.module) || !v.window) restore(v,s);
        }
        NSUInteger budget=5000, mutations=40, windows=0;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState!=UISceneActivationStateForegroundActive) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if (!w.isKeyWindow || w.hidden) continue;
                windows++; walk(w,w,&budget,&mutations,0);
            }
        }
        NSMutableString *report=[NSMutableString stringWithFormat:@"global requested=%d material=%ld windows=%lu scanRemaining=%lu\n",pref(@"SodaGlass.enabled",YES),(long)style(),(unsigned long)windows,(unsigned long)budget];
        for (NSString *key in SGThemeKeys()) {
            NSMutableDictionary *d=counts[key];
            [report appendFormat:@"%@ requested=%d matched=%lu applied=%lu material=%lu glass=%lu blur=%lu suspectCovered=%lu deferred=%lu\n",key,SGThemeEnabled(key),(unsigned long)[d[@"matched"] unsignedIntegerValue],(unsigned long)[d[@"applied"] unsignedIntegerValue],(unsigned long)[d[@"material"] unsignedIntegerValue],(unsigned long)[d[@"glass"] unsignedIntegerValue],(unsigned long)[d[@"blur"] unsignedIntegerValue],(unsigned long)[d[@"covered"] unsignedIntegerValue],(unsigned long)[d[@"deferred"] unsignedIntegerValue]];
        }
        [report appendFormat:@"discovery clearedSearch=%lu clearedCards=%lu\n",(unsigned long)[counts[@"search"][@"backgroundCleared"] unsignedIntegerValue],(unsigned long)[counts[@"cards"][@"backgroundCleared"] unsignedIntegerValue]];
        [report appendFormat:@"hide bottom=%d coin=%d duration=%d activeWidgets=%lu\n",pref(@"SodaGlass.hide.bottom",NO),pref(@"SodaGlass.hide.coin",NO),pref(@"SodaGlass.hide.duration",NO),(unsigned long)hiddenWidgets.count];
        lastReport=report;
    } @finally { running=NO; }
}
NSString *SGThemeReport(void) { return lastReport; }
void SGThemeSetRuntimeSuspended(BOOL suspended) {
    if (runtimeSuspended==suspended) return;
    runtimeSuspended=suspended;
    if ([NSThread isMainThread]) SGThemeRefresh();
    else dispatch_async(dispatch_get_main_queue(), ^{ SGThemeRefresh(); });
}
static void appeared(UIViewController *vc,SEL cmd,BOOL animated) {
    ((void(*)(id,SEL,BOOL))originalAppear)(vc,cmd,animated);
    if (queued) return; queued=YES;
    dispatch_async(dispatch_get_main_queue(),^{ queued=NO; SGThemeRefresh(); });
}
static void migrateMaterialDefaultIfNeeded(void) {
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    static NSString *const migrationKey=@"SodaGlass.migration.nativeGlassDefault.v1";
    if ([defaults boolForKey:migrationKey]) return;

    id existing=[defaults objectForKey:@"SodaGlass.material"];
    // Prior releases used 2 as the implicit/default material. Migrate that legacy value once.
    // After this marker is written, a user choosing fallback material 2 is always preserved.
    if ([existing isKindOfClass:NSNumber.class] && [existing integerValue]==2)
        [defaults setInteger:0 forKey:@"SodaGlass.material"];
    [defaults setBool:YES forKey:migrationKey];
}

void SGThemeInstall(void) {
    if (installed) return; installed=YES;
    migrateMaterialDefaultIfNeeded();
    installInstantHooks();
    Method m=class_getInstanceMethod(UIViewController.class,@selector(viewDidAppear:));
    if (m) { originalAppear=method_getImplementation(m); method_setImplementation(m,(IMP)appeared); }
}
void SGThemeReset(void) {
    for (NSString *key in SGThemeKeys()) [NSUserDefaults.standardUserDefaults removeObjectForKey:[@"SodaGlass.module." stringByAppendingString:key]];
    for (NSString *key in @[@"material",@"globalRadius",@"globalAlpha",@"instantGlass"]) [NSUserDefaults.standardUserDefaults removeObjectForKey:[@"SodaGlass." stringByAppendingString:key]];
    for (UIView *v in states.keyEnumerator.allObjects) restore(v,[states objectForKey:v]);
}
