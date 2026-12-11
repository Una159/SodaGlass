#import "SGNativePlayback.h"
#import "../../Adapters/Soda22/SGSoda22Adapter.h"
#import <objc/runtime.h>

static NSHashTable<UIView *> *SGPlaybackHosts;
static SGNativePlaybackHostHandler SGPlaybackHandler;
static NSMutableDictionary<NSString *,NSNumber *> *SGPlaybackHits;
static NSMutableDictionary<NSString *,NSValue *> *SGOriginalMove;
static NSMutableDictionary<NSString *,NSValue *> *SGOriginalLayout;

static BOOL SGPlaybackExactClass(Class cls) {
    return cls && SGSodaSurfaceForClassName(NSStringFromClass(cls)) == SGSodaSurfacePlayback;
}

static SGPlaybackHostRole SGRoleForClassName(NSString *name) {
    NSString *lower=name.lowercaseString;
    if ([lower containsString:@"lyric"]) return SGPlaybackHostRoleLyrics;
    if ([lower containsString:@"comment"]) return SGPlaybackHostRoleComments;
    // Current Soda 22 symbols do not yet prove the compact/full player container names.
    // Keep them Unknown until runtime diagnostics or binary symbols confirm them.
    return SGPlaybackHostRoleUnknown;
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

static void SGPlaybackDidMoveToWindow(id self, SEL _cmd) {
    NSString *name=NSStringFromClass([self class]);
    IMP imp=[SGOriginalMove[name] pointerValue];
    if (imp) ((void(*)(id,SEL))imp)(self,_cmd);
    SGPlaybackObserve((UIView *)self);
}

static void SGPlaybackLayoutSubviews(id self, SEL _cmd) {
    NSString *name=NSStringFromClass([self class]);
    IMP imp=[SGOriginalLayout[name] pointerValue];
    if (imp) ((void(*)(id,SEL))imp)(self,_cmd);
    SGPlaybackObserve((UIView *)self);
}

static void SGHookPlaybackClass(Class cls) {
    NSString *name=NSStringFromClass(cls);
    Method move=class_getInstanceMethod(cls,@selector(didMoveToWindow));
    Method layout=class_getInstanceMethod(cls,@selector(layoutSubviews));
    if (move) {
        IMP old=method_getImplementation(move);
        const char *types=method_getTypeEncoding(move);
        class_addMethod(cls,@selector(didMoveToWindow),old,types);
        Method own=class_getInstanceMethod(cls,@selector(didMoveToWindow));
        SGOriginalMove[name]=[NSValue valueWithPointer:method_getImplementation(own)];
        class_replaceMethod(cls,@selector(didMoveToWindow),(IMP)SGPlaybackDidMoveToWindow,types);
    }
    if (layout) {
        IMP old=method_getImplementation(layout);
        const char *types=method_getTypeEncoding(layout);
        class_addMethod(cls,@selector(layoutSubviews),old,types);
        Method own=class_getInstanceMethod(cls,@selector(layoutSubviews));
        SGOriginalLayout[name]=[NSValue valueWithPointer:method_getImplementation(own)];
        class_replaceMethod(cls,@selector(layoutSubviews),(IMP)SGPlaybackLayoutSubviews,types);
    }
}

void SGNativePlaybackInstall(SGNativePlaybackHostHandler handler) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGPlaybackHandler=[handler copy];
        SGPlaybackHosts=[NSHashTable weakObjectsHashTable];
        SGPlaybackHits=[NSMutableDictionary dictionary];
        SGOriginalMove=[NSMutableDictionary dictionary];
        SGOriginalLayout=[NSMutableDictionary dictionary];
        unsigned int count=0;
        Class *classes=objc_copyClassList(&count);
        for (unsigned int i=0;i<count;i++) {
            Class cls=classes[i];
            if (SGPlaybackExactClass(cls) && [cls isSubclassOfClass:UIView.class]) SGHookPlaybackClass(cls);
        }
        free(classes);
    });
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
