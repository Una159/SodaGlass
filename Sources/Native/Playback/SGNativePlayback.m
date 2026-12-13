#import "SGNativePlayback.h"
#import "../../Adapters/Soda22/SGSoda22Adapter.h"
#import <objc/runtime.h>

static NSHashTable<UIView *> *SGPlaybackHosts;
static SGNativePlaybackHostHandler SGPlaybackHandler;
static NSMutableDictionary<NSString *,NSNumber *> *SGPlaybackHits;
static NSMutableDictionary<NSString *,NSValue *> *SGOriginalMove;
static NSMutableDictionary<NSString *,NSValue *> *SGOriginalLayout;
static NSMapTable<Class,NSValue *> *SGMoveByClass;
static NSMapTable<Class,NSValue *> *SGLayoutByClass;
static NSMutableSet<Class> *SGHookedPlaybackClasses;
static BOOL SGCompactRecoveryPending;

static BOOL SGPlaybackExactClass(Class cls) {
    return cls && SGSodaSurfaceForClassName(NSStringFromClass(cls)) == SGSodaSurfacePlayback;
}

static SGPlaybackHostRole SGRoleForClassName(NSString *name) {
    switch (SGSodaPlaybackRoleForClassName(name)) {
        case SGSodaPlaybackRoleCompact: return SGPlaybackHostRoleCompact;
        case SGSodaPlaybackRoleFull: return SGPlaybackHostRoleFull;
        case SGSodaPlaybackRoleLyrics: return SGPlaybackHostRoleLyrics;
        case SGSodaPlaybackRoleComments: return SGPlaybackHostRoleComments;
        default: return SGPlaybackHostRoleUnknown;
    }
}

SGPlaybackHostRole SGNativePlaybackRoleForHost(UIView *host) {
    return host ? SGRoleForClassName(NSStringFromClass(host.class)) : SGPlaybackHostRoleUnknown;
}

NSString *SGNativePlaybackRoleName(SGPlaybackHostRole role) {
    switch (role) {
        case SGPlaybackHostRoleCompact: return @"compact";
        case SGPlaybackHostRoleFull: return @"full";
        case SGPlaybackHostRoleLyrics: return @"lyrics";
        case SGPlaybackHostRoleComments: return @"comments";
        default: return @"unknown";
    }
}

static void SGPlaybackObserve(UIView *view) {
    if (!view || !SGPlaybackExactClass(view.class)) return;
    @synchronized (SGPlaybackHosts) {
        [SGPlaybackHosts addObject:view];
        NSString *name=NSStringFromClass(view.class);
        SGPlaybackHits[name]=@([SGPlaybackHits[name] unsignedIntegerValue]+1);
    }
    if (SGPlaybackHandler) SGPlaybackHandler(view);
}

static IMP SGOriginalForObject(id object, NSMapTable<Class,NSValue *> *table) {
    Class cls=object_getClass(object);
    while (cls) {
        NSValue *v=[table objectForKey:cls];
        if (v) return v.pointerValue;
        cls=class_getSuperclass(cls);
    }
    return NULL;
}

static void SGPlaybackDidMoveToWindow(id self, SEL _cmd) {
    IMP imp=SGOriginalForObject(self,SGMoveByClass);
    if (imp) ((void(*)(id,SEL))imp)(self,_cmd);
    SGPlaybackObserve((UIView *)self);
}

static void SGPlaybackLayoutSubviews(id self, SEL _cmd) {
    IMP imp=SGOriginalForObject(self,SGLayoutByClass);
    if (imp) ((void(*)(id,SEL))imp)(self,_cmd);
    SGPlaybackObserve((UIView *)self);
}

static BOOL SGHookPlaybackClass(Class cls) {
    if (!cls || [SGHookedPlaybackClasses containsObject:cls]) return NO;
    [SGHookedPlaybackClasses addObject:cls];
    NSString *name=NSStringFromClass(cls);
    if (SGSodaPlaybackRoleForClassName(name)==SGSodaPlaybackRoleCompact)
        SGCompactRecoveryPending=YES;
    Method move=class_getInstanceMethod(cls,@selector(didMoveToWindow));
    Method layout=class_getInstanceMethod(cls,@selector(layoutSubviews));
    if (move) {
        IMP old=method_getImplementation(move);
        const char *types=method_getTypeEncoding(move);
        class_addMethod(cls,@selector(didMoveToWindow),old,types);
        Method own=class_getInstanceMethod(cls,@selector(didMoveToWindow));
        SGOriginalMove[name]=[NSValue valueWithPointer:method_getImplementation(own)];
        [SGMoveByClass setObject:[NSValue valueWithPointer:method_getImplementation(own)] forKey:cls];
        class_replaceMethod(cls,@selector(didMoveToWindow),(IMP)SGPlaybackDidMoveToWindow,types);
    }
    if (layout) {
        IMP old=method_getImplementation(layout);
        const char *types=method_getTypeEncoding(layout);
        class_addMethod(cls,@selector(layoutSubviews),old,types);
        Method own=class_getInstanceMethod(cls,@selector(layoutSubviews));
        SGOriginalLayout[name]=[NSValue valueWithPointer:method_getImplementation(own)];
        [SGLayoutByClass setObject:[NSValue valueWithPointer:method_getImplementation(own)] forKey:cls];
        class_replaceMethod(cls,@selector(layoutSubviews),(IMP)SGPlaybackLayoutSubviews,types);
    }
    return YES;
}

void SGNativePlaybackInstall(SGNativePlaybackHostHandler handler) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGPlaybackHandler=[handler copy];
        SGPlaybackHosts=[NSHashTable weakObjectsHashTable];
        SGPlaybackHits=[NSMutableDictionary dictionary];
        SGOriginalMove=[NSMutableDictionary dictionary];
        SGOriginalLayout=[NSMutableDictionary dictionary];
        SGMoveByClass=[NSMapTable strongToStrongObjectsMapTable];
        SGLayoutByClass=[NSMapTable strongToStrongObjectsMapTable];
        SGHookedPlaybackClasses=[NSMutableSet set];
        unsigned int count=0;
        Class *classes=objc_copyClassList(&count);
        for (unsigned int i=0;i<count;i++) {
            Class cls=classes[i];
            if (SGPlaybackExactClass(cls) && [cls isSubclassOfClass:UIView.class]) SGHookPlaybackClass(cls);
        }
        free(classes);
    });
}

static void SGRecoverCompactViews(UIView *view, Class compactClass, NSUInteger depth, NSUInteger *remaining) {
    if (!view || !remaining || !*remaining || depth>24) return;
    (*remaining)--;
    if (object_getClass(view)==compactClass) SGPlaybackObserve(view);
    // Snapshot children because the host callback may insert a glass subview.
    for (UIView *child in [view.subviews copy]) {
        if (!*remaining) break;
        SGRecoverCompactViews(child,compactClass,depth+1,remaining);
    }
}

void SGNativePlaybackRefreshConfirmedHooks(UIWindow *window) {
    // Recover instances created before hook installation, including the initial
    // class-list install. Never scan unless a confirmed compact hook was installed.
    if (!SGHookedPlaybackClasses) return;
    Class compact=NSClassFromString(@"BNPlayInterface.BNPlayIndicatorView");
    if (!compact || ![compact isSubclassOfClass:UIView.class] ||
        SGSodaPlaybackRoleForClassName(NSStringFromClass(compact))!=SGSodaPlaybackRoleCompact) return;
    SGHookPlaybackClass(compact);
    if (!window || !SGCompactRecoveryPending) return;
    SGCompactRecoveryPending=NO;
    // The compact host may be in an auxiliary UIWindow. An oversized key
    // window must not exhaust the entire recovery budget before it is reached.
    UIWindowScene *scene=window.windowScene;
    NSArray<UIWindow *> *windows=scene ? scene.windows : @[window];
    windows=[windows sortedArrayUsingComparator:^NSComparisonResult(UIWindow *a, UIWindow *b) {
        if (a.windowLevel>b.windowLevel) return NSOrderedAscending;
        if (a.windowLevel<b.windowLevel) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    NSUInteger scannedWindows=0;
    for (UIWindow *candidate in windows) {
        if (candidate.hidden || candidate.alpha<=0.05) continue;
        if (++scannedWindows>4) break;
        NSUInteger remaining=4000;
        SGRecoverCompactViews(candidate,compact,0,&remaining);
    }
}

NSArray<UIView *> *SGNativePlaybackLiveHosts(void) {
    @synchronized (SGPlaybackHosts) { return SGPlaybackHosts.allObjects ?: @[]; }
}

NSString *SGNativePlaybackCapabilityReport(void) {
    NSMutableArray *parts=[NSMutableArray array];
    NSMutableDictionary<NSString *,NSNumber *> *roles=[NSMutableDictionary dictionary];
    @synchronized (SGPlaybackHosts) {
        for (NSString *name in [SGPlaybackHits.allKeys sortedArrayUsingSelector:@selector(compare:)])
            [parts addObject:[NSString stringWithFormat:@"%@=%@",name,SGPlaybackHits[name]]];
        for (UIView *host in SGPlaybackHosts) {
            NSString *role=SGNativePlaybackRoleName(SGNativePlaybackRoleForHost(host));
            roles[role]=@([roles[role] unsignedIntegerValue]+1);
        }
    }
    return [NSString stringWithFormat:@"playback exactHosts=%lu roles=%@ observed={%@}",
            (unsigned long)SGNativePlaybackLiveHosts().count,roles,[parts componentsJoinedByString:@", "]];
}
