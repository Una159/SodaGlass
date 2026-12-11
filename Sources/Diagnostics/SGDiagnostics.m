#import "SGDiagnostics.h"
#import "../Adapters/Soda22/SGSoda22Adapter.h"


static NSSet<NSString *> *SGBinaryComponentNames(void) {
    static NSSet<NSString *> *names; static dispatch_once_t once;
    dispatch_once(&once, ^{
        names=[NSSet setWithArray:@[
            @"ESTabBarController_swift.ESTabBar", @"ESTabBarController_swift.ESTabBarItemContainer",
            @"STDiscovery.DiscoveryCollectionView", @"STDiscovery.DiscoveryFrameView",
            @"BNUser.MeNaviBar", @"BNUser.BNSettingFrameView", @"BNUser.SettingFrameView",
            @"BNUser.SettingArrowCell", @"BNUser.SettingSwitchCell", @"BNPlay.RecommendPageView",
            @"BNPlay.ShortLyricCell", @"BNPlay.BNFeaturedCommentCell", @"BNPlay.BNPlaySongtabTitleView",
            @"BNPlay.SongTabTitleView", @"BNPlay.ListenVideoNestedCollectionView",
            @"_TtC24ESTabBarController_swift8ESTabBar", @"_TtC24ESTabBarController_swift21ESTabBarItemContainer",
            @"_TtC11STDiscovery23DiscoveryCollectionView", @"_TtC11STDiscovery18DiscoveryFrameView",
            @"_TtC6BNUser9MeNaviBar", @"_TtC6BNUser18BNSettingFrameView", @"_TtC6BNUser16SettingFrameView",
            @"_TtC6BNUser16SettingArrowCell", @"_TtC6BNUser17SettingSwitchCell", @"_TtC6BNPlay14ShortLyricCell",
            @"_TtC6BNPlay21BNFeaturedCommentCell", @"_TtC6BNPlay22BNPlaySongtabTitleView",
            @"_TtC6BNPlay16SongTabTitleView", @"_TtC6BNPlay31ListenVideoNestedCollectionView"
        ]];
    });
    return names;
}

BOOL SGDiagnosticsIsBinaryIndexedView(UIView *view) {
    if (!view) return NO;
    NSString *name=NSStringFromClass(view.class);
    return SGSodaIsConfirmedHostClass(name) || [SGBinaryComponentNames() containsObject:name];
}

NSString *SGDiagnosticsBinaryRole(UIView *view) {
    NSString *name=NSStringFromClass(view.class);
    if ([name containsString:@"ESTabBar"]) return @"bottom-tab";
    if ([name containsString:@"Discovery"]) return @"discovery";
    if ([name containsString:@"MeNaviBar"]) return @"mine-navigation";
    if ([name containsString:@"Setting"]) return @"settings";
    if ([name containsString:@"Recommend"] || [name containsString:@"Lyric"] || [name containsString:@"Comment"] || [name containsString:@"SongTab"]) return @"recommend-play";
    if ([name containsString:@"ListenVideo"]) return @"listen-video";
    return @"binary-indexed";
}

static SGDiagnosticsVisibilityProvider gVisibilityProvider;
static SGDiagnosticsTabProvider gTabProvider;
static SGDiagnosticsSelectionProvider gSelectionProvider;
static SGDiagnosticsGlassProvider gGlassProvider;

void SGDiagnosticsConfigureRuntime(SGDiagnosticsVisibilityProvider visibilityProvider, SGDiagnosticsTabProvider tabProvider, SGDiagnosticsSelectionProvider selectionProvider, SGDiagnosticsGlassProvider glassProvider) {
    gVisibilityProvider=[visibilityProvider copy]; gTabProvider=[tabProvider copy];
    gSelectionProvider=[selectionProvider copy]; gGlassProvider=[glassProvider copy];
}

static BOOL SGDiagVisible(UIView *view, UIWindow *window) { return gVisibilityProvider ? gVisibilityProvider(view,window) : (view && !view.hidden && view.alpha>=0.02); }
static NSString *SGDiagPath(UIView *view, UIWindow *window) { NSMutableArray *parts=[NSMutableArray array]; for(UIView *p=view;p&&p!=window&&parts.count<8;p=p.superview) [parts insertObject:NSStringFromClass(p.class) atIndex:0]; return [parts componentsJoinedByString:@" > "]; }
static NSString *SGDiagApplied(UIView *view) { UIView *glass=gGlassProvider?gGlassProvider(view):nil; if(!glass) return @"none"; NSString *effect=([glass isKindOfClass:UIVisualEffectView.class]&&((UIVisualEffectView *)glass).effect)?NSStringFromClass(((UIVisualEffectView *)glass).effect.class):@"view"; return [NSString stringWithFormat:@"glass:%@",effect]; }
static NSString *SGDiagControl(UIView *view) { if(![view isKindOfClass:UIControl.class]) return @""; UIControl *control=(UIControl *)view; NSMutableArray *actions=[NSMutableArray array]; for(id target in control.allTargets) for(NSString *name in [control actionsForTarget:target forControlEvent:UIControlEventAllEvents]) if(![actions containsObject:name]) [actions addObject:name]; return [NSString stringWithFormat:@" control=1 enabled=%d selected=%d events=0x%lx actions=%@",control.enabled,control.selected,(unsigned long)control.allControlEvents,actions.count?[actions componentsJoinedByString:@","]:@"-"]; }
static NSString *SGDiagNode(UIView *view, UIWindow *window) { UIColor *bg=view.backgroundColor; CGFloat alpha=bg?CGColorGetAlpha(bg.CGColor):0; CGRect r=[view convertRect:view.bounds toView:window]; return [NSString stringWithFormat:@"%@ %@ h=%d a=%.2f bg=%.2f opaque=%d clip=%d z=%.1f layerH=%d layerA=%.2f children=%lu%@ applied=%@",NSStringFromClass(view.class),NSStringFromCGRect(r),view.hidden,view.alpha,alpha,view.opaque,view.clipsToBounds,view.layer.zPosition,view.layer.hidden,view.layer.opacity,(unsigned long)view.subviews.count,SGDiagControl(view),SGDiagApplied(view)]; }
static BOOL SGDiagRoot(NSString *name) { return [name isEqualToString:@"DanceUIParchment.PagingView"]||[name isEqualToString:@"BNUser.STUserFrameView"]||[name isEqualToString:@"BNPlay.ListenVideoNestedCollectionView"]; }
static BOOL SGDiagPriorityName(NSString *name) {
    return SGSodaIsPriorityDiagnosticClass(name);
}
static void SGDiagScan(UIView *view, UIWindow *window, NSMutableArray *nodes, NSMutableArray *tabs, NSUInteger depth, NSUInteger *budget) {
    if(!*budget||depth>40||!SGDiagVisible(view,window)||CGRectIsEmpty(CGRectIntersection([view convertRect:view.bounds toView:window],window.bounds))) return; --*budget;
    if(gTabProvider&&gTabProvider(view)){ if(tabs.count<4)[tabs addObject:view]; return; }
    if([view isKindOfClass:UITabBar.class]||[view isKindOfClass:UIVisualEffectView.class]) return;
    NSString *name=NSStringFromClass(view.class), *lower=name.lowercaseString; CGRect r=[view convertRect:view.bounds toView:window]; BOOL root=SGDiagRoot(name); BOOL top=r.size.width>=28&&r.size.height>=22&&r.size.height<=110&&CGRectGetMinY(r)>=40&&CGRectGetMaxY(r)<=280; BOOL named=[lower containsString:@"search"]||[lower containsString:@"pagebar"]||[lower containsString:@"navigation"]||[lower containsString:@"segment"]||[lower containsString:@"menu"]||[lower containsString:@"card"]||[lower containsString:@"player"]||[lower containsString:@"setting"]||[lower containsString:@"cell"]||[lower containsString:@"button"]||[lower containsString:@"control"]||[lower containsString:@"switch"]; BOOL indexed=SGDiagnosticsIsBinaryIndexedView(view); BOOL appClass=[name hasPrefix:@"BN"]||[name containsString:@"DanceUI"]||[name hasPrefix:@"STDiscovery"]||[name hasPrefix:@"STComment"]; BOOL interactive=[view isKindOfClass:UIControl.class]||view.gestureRecognizers.count>0||[lower containsString:@"hittest"];
    BOOL semantic=SGSodaIsPriorityDiagnosticClass(name); BOOL fallback=!appClass&&interactive&&r.size.width>=24&&r.size.height>=20&&r.size.height<=180&&![name hasPrefix:@"UI"]&&![name hasPrefix:@"_UI"]&&![name hasPrefix:@"NS"]; if(indexed||root)[nodes insertObject:view atIndex:0]; else if(((appClass&&(top||named||interactive))||semantic||fallback)&&r.size.height>=20&&nodes.count<180)[nodes addObject:view]; for(UIView *child in view.subviews) SGDiagScan(child,window,nodes,tabs,depth+1,budget);
}
NSString *SGDiagnosticsRuntimeSnapshot(UIWindow *window) {
    if(!window) return @"无窗口"; NSMutableArray *nodes=[NSMutableArray array], *tabs=[NSMutableArray array]; NSUInteger budget=6000; SGDiagScan(window,window,nodes,tabs,0,&budget); NSMutableString *out=[NSMutableString stringWithFormat:@"window=%@ candidates=%lu scanRemaining=%lu\\n",NSStringFromCGRect(window.bounds),(unsigned long)nodes.count,(unsigned long)budget];
    for(UIView *bar in tabs){ UIView *glass=gGlassProvider?gGlassProvider(bar):nil; NSUInteger selected=gSelectionProvider?gSelectionProvider(bar):NSNotFound; [out appendFormat:@"TAB selected=%lu frame=%@ glass=%@ effect=%@ path=%@\\n",(unsigned long)selected,NSStringFromCGRect([bar convertRect:bar.bounds toView:window]),glass?NSStringFromCGRect([glass convertRect:glass.bounds toView:window]):@"nil",[glass isKindOfClass:UIVisualEffectView.class]?NSStringFromClass(((UIVisualEffectView *)glass).effect.class):@"nil",SGDiagPath(bar,window)]; }
    NSMutableSet *seen=[NSMutableSet set]; NSUInteger shown=0;
    // Preserve binary-confirmed and semantically useful host candidates first.
    // This keeps playback/search/navigation evidence ahead of generic cells when
    // the unified report later trims a page for clipboard size.
    for(NSUInteger pass=0;pass<4;pass++) for(UIView *view in nodes){
        NSString *name=NSStringFromClass(view.class);
        BOOL root=SGDiagRoot(name), indexed=SGDiagnosticsIsBinaryIndexedView(view);
        BOOL priority=!indexed&&!root&&SGDiagPriorityName(name);
        BOOL wanted=(pass==0?indexed:(pass==1?root:(pass==2?priority:(!indexed&&!root&&!priority))));
        if(!wanted||shown>=48)continue;
        CGRect r=[view convertRect:view.bounds toView:window];
        NSString *key=[NSString stringWithFormat:@"%@|%.0f|%.0f|%.0f|%.0f",name,r.origin.x,r.origin.y,r.size.width,r.size.height];
        if([seen containsObject:key])continue;
        [seen addObject:key]; shown++;
        SGSodaSurface surface=SGSodaSurfaceForClassName(name); NSString *confidence=indexed?@"confirmed":(priority?@"candidate":@"observed"); [out appendFormat:@"%@ %@ parent=%@ path=%@ surface=%@ confidence=%@%@\\n",indexed?@"BINARY":(root?@"PAGE":(priority?@"PRIORITY":@"HOST")),SGDiagNode(view,window),NSStringFromClass(view.superview.class),SGDiagPath(view,window),SGSodaSurfaceName(surface),confidence,indexed?[NSString stringWithFormat:@" role=%@",SGDiagnosticsBinaryRole(view)]:@""];
        if(root){ NSUInteger count=0; for(UIView *child in view.subviews){ if(count>=8||!SGDiagVisible(child,window))continue; count++; [out appendFormat:@" child %@ path=%@\\n",SGDiagNode(child,window),SGDiagPath(child,window)]; } }
    }
    if(nodes.count>shown)[out appendFormat:@"INDEX summary shown=%lu total=%lu truncated=%lu\\n",(unsigned long)shown,(unsigned long)nodes.count,(unsigned long)(nodes.count-shown)]; return out;
}

static SGDiagnosticsSnapshotProvider gSnapshotProvider;
static SGDiagnosticsCopyProvider gCopyProvider;

void SGDiagnosticsConfigure(SGDiagnosticsSnapshotProvider snapshotProvider, SGDiagnosticsCopyProvider copyProvider) {
    gSnapshotProvider = [snapshotProvider copy];
    gCopyProvider = [copyProvider copy];
}

NSString *SGDiagnosticsSnapshot(UIWindow *window) {
    if (!window) return @"无窗口";
    return gSnapshotProvider ? gSnapshotProvider(window) : @"诊断模块尚未就绪";
}

void SGDiagnosticsCopy(UIWindow *window) {
    if (!window || !gCopyProvider) return;
    gCopyProvider(window);
}

UIViewController *SGDiagnosticsViewController(UIWindow *window) {
    UIViewController *controller=[UIViewController new];
    controller.title=@"组件诊断日志";
    controller.view.backgroundColor=UIColor.systemBackgroundColor;
    UITextView *text=[UITextView new];
    text.editable=NO; text.selectable=YES; text.alwaysBounceVertical=YES;
    text.font=[UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    text.text=SGDiagnosticsSnapshot(window);
    text.translatesAutoresizingMaskIntoConstraints=NO;
    [controller.view addSubview:text];
    [NSLayoutConstraint activateConstraints:@[
        [text.leadingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.leadingAnchor constant:12],
        [text.trailingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.trailingAnchor constant:-12],
        [text.topAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.topAnchor constant:8],
        [text.bottomAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.bottomAnchor constant:-8]
    ]];
    return controller;
}
