#import "SGNativePlayback.h"
#import "../../Adapters/Soda22/SGSoda22Adapter.h"
#import <objc/runtime.h>\n#import <objc/message.h>

static NSHashTable<UIView *> *SGPlaybackHosts;
static SGNativePlaybackHostHandler SGPlaybackHandler;
static NSMutableDictionary<NSString *,NSNumber *> *SGPlaybackHits;

static BOOL SGPlaybackExactClass(Class cls) {
    if (!cls) return NO;
    return SGSodaSurfaceForClassName(NSStringFromClass(cls)) == SGSodaSurfacePlayback;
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
    struct objc_super superInfo={ self, class_getSuperclass(object_getClass(self)) };
    ((void(*)(struct objc_super *,SEL))objc_msgSendSuper)(&superInfo,_cmd);
    SGPlaybackObserve((UIView *)self);
}

static void SGPlaybackLayoutSubviews(id self, SEL _cmd) {
    struct objc_super superInfo={ self, class_getSuperclass(object_getClass(self)) };
    ((void(*)(struct objc_super *,SEL))objc_msgSendSuper)(&superInfo,_cmd);
    SGPlaybackObserve((UIView *)self);
}

void SGNativePlaybackInstall(SGNativePlaybackHostHandler handler) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGPlaybackHandler=[handler copy];
        SGPlaybackHosts=[NSHashTable weakObjectsHashTable];
        SGPlaybackHits=[NSMutableDictionary dictionary];
        unsigned int count=0;
        Class *classes=objc_copyClassList(&count);
        for (unsigned int i=0;i<count;i++) {
            Class cls=classes[i];
            if (!SGPlaybackExactClass(cls) || ![cls isSubclassOfClass:UIView.class]) continue;
            class_addMethod(cls,@selector(sg_playbackDidMoveToWindow),(IMP)SGPlaybackDidMoveToWindow,"v@:");
            class_addMethod(cls,@selector(sg_playbackLayoutSubviews),(IMP)SGPlaybackLayoutSubviews,"v@:");
            Method move=class_getInstanceMethod(cls,@selector(didMoveToWindow));
            Method layout=class_getInstanceMethod(cls,@selector(layoutSubviews));
            Method sgMove=class_getInstanceMethod(cls,@selector(sg_playbackDidMoveToWindow));
            Method sgLayout=class_getInstanceMethod(cls,@selector(sg_playbackLayoutSubviews));
            if (move && sgMove) method_exchangeImplementations(move,sgMove);
            if (layout && sgLayout) method_exchangeImplementations(layout,sgLayout);
        }
        free(classes);
    });
}

NSArray<UIView *> *SGNativePlaybackLiveHosts(void) {
    @synchronized (SGPlaybackHosts) { return SGPlaybackHosts.allObjects ?: @[]; }
}

NSString *SGNativePlaybackCapabilityReport(void) {
    NSMutableArray *parts=[NSMutableArray array];
    @synchronized (SGPlaybackHosts) {
        for (NSString *name in [SGPlaybackHits.allKeys sortedArrayUsingSelector:@selector(compare:)])
            [parts addObject:[NSString stringWithFormat:@"%@=%@",name,SGPlaybackHits[name]]];
    }
    return [NSString stringWithFormat:@"playback exactHosts=%lu observed={%@}",
            (unsigned long)SGNativePlaybackLiveHosts().count,[parts componentsJoinedByString:@", "]];
}
