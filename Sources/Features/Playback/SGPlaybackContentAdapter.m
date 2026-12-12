#import "SGPlaybackContentAdapter.h"
#import <objc/runtime.h>

@interface SGPlaybackContentState : NSObject
@property(nonatomic,strong) NSMapTable<UIView *,NSValue *> *frames;
@property(nonatomic,strong) NSMapTable<UIView *,NSNumber *> *radii;
@property(nonatomic,strong) NSMapTable<UIView *,NSString *> *cornerCurves;
@property(nonatomic,strong) NSMapTable<UIView *,NSNumber *> *clips;
@end
@implementation SGPlaybackContentState @end

static char SGContentStateKey;
static NSUInteger SGContentHosts, SGContentViews, SGContentRestores;

static BOOL SGEligible(UIView *v) {
    return [v isKindOfClass:UIImageView.class] || [v isKindOfClass:UILabel.class] ||
           [v isKindOfClass:UIButton.class] || [v isKindOfClass:UISlider.class] ||
           [v isKindOfClass:UIProgressView.class];
}

static void SGCollect(UIView *node, NSMutableArray<UIView *> *out, NSUInteger depth) {
    if (!node || depth>5 || out.count>=32) return;
    for (UIView *v in node.subviews) {
        if (SGEligible(v) && !v.hidden && v.alpha>0.05) [out addObject:v];
        SGCollect(v,out,depth+1);
        if (out.count>=32) break;
    }
}

static SGPlaybackContentState *SGState(UIView *host) {
    SGPlaybackContentState *s=objc_getAssociatedObject(host,&SGContentStateKey);
    if (!s) {
        s=[SGPlaybackContentState new];
        s.frames=[NSMapTable weakToStrongObjectsMapTable];
        s.radii=[NSMapTable weakToStrongObjectsMapTable];
        s.cornerCurves=[NSMapTable weakToStrongObjectsMapTable];
        s.clips=[NSMapTable weakToStrongObjectsMapTable];
        objc_setAssociatedObject(host,&SGContentStateKey,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SGContentHosts++;
    }
    return s;
}

void SGPlaybackContentAdapt(UIView *host, SGPlaybackHostRole role) {
    if (!host || (role!=SGPlaybackHostRoleCompact && role!=SGPlaybackHostRoleFull)) return;
    NSMutableArray<UIView *> *views=[NSMutableArray array]; SGCollect(host,views,0);
    SGPlaybackContentState *s=SGState(host);
    CGFloat inset=role==SGPlaybackHostRoleCompact?8.0:12.0;
    for (UIView *v in views) {
        if (![s.frames objectForKey:v]) [s.frames setObject:[NSValue valueWithCGRect:v.frame] forKey:v];
        if (![s.radii objectForKey:v]) [s.radii setObject:@(v.layer.cornerRadius) forKey:v];
        if (![s.cornerCurves objectForKey:v]) {
            if (@available(iOS 13.0, *)) {
                [s.cornerCurves setObject:v.layer.cornerCurve ?: kCACornerCurveCircular forKey:v];
            }
        }
        if (![s.clips objectForKey:v]) [s.clips setObject:@(v.clipsToBounds) forKey:v];
        // Preserve Auto Layout ownership: never rewrite constrained frames. Only normalize safe visual details.
        if ([v isKindOfClass:UIImageView.class]) {
            CGFloat side=MIN(CGRectGetWidth(v.bounds),CGRectGetHeight(v.bounds));
            if (side>=28 && side<=100) {
                v.layer.cornerCurve=kCACornerCurveContinuous;
                v.layer.cornerRadius=MIN(role==SGPlaybackHostRoleCompact?10.0:14.0,side*0.22);
                v.clipsToBounds=YES;
            }
        }
        if ([v isKindOfClass:UIButton.class]) {
            v.layer.cornerCurve=kCACornerCurveContinuous;
            if (CGRectGetHeight(v.bounds)>=28 && CGRectGetHeight(v.bounds)<=64)
                v.layer.cornerRadius=CGRectGetHeight(v.bounds)*0.5;
        }
        // Tiny translation only for unconstrained direct children; avoids fighting host constraints.
        if (v.superview==host && v.translatesAutoresizingMaskIntoConstraints && CGRectGetWidth(host.bounds)>120) {
            CGRect f=[[s.frames objectForKey:v] CGRectValue];
            if (role==SGPlaybackHostRoleCompact && CGRectGetMinX(f)<inset) { f.origin.x=inset; v.frame=f; }
        }
        SGContentViews++;
    }
}

void SGPlaybackContentRestore(UIView *host) {
    SGPlaybackContentState *s=objc_getAssociatedObject(host,&SGContentStateKey);
    if (!s) return;
    for (UIView *v in s.frames.keyEnumerator.allObjects) {
        NSValue *f=[s.frames objectForKey:v]; NSNumber *r=[s.radii objectForKey:v];
        NSString *curve=[s.cornerCurves objectForKey:v]; NSNumber *clips=[s.clips objectForKey:v];
        if (v.superview && v.translatesAutoresizingMaskIntoConstraints && f) v.frame=f.CGRectValue;
        if (r) v.layer.cornerRadius=r.doubleValue;
        if (curve) {
            if (@available(iOS 13.0, *)) {
                v.layer.cornerCurve=curve;
            }
        }
        if (clips) v.clipsToBounds=clips.boolValue;
    }
    objc_setAssociatedObject(host,&SGContentStateKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGContentRestores++;
}

NSString *SGPlaybackContentReport(void) {
    return [NSString stringWithFormat:@"playbackContent hosts=%lu adaptedViews=%lu restores=%lu policy=native-controls-only",
        (unsigned long)SGContentHosts,(unsigned long)SGContentViews,(unsigned long)SGContentRestores];
}
