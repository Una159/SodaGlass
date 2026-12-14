#import "SGPlaybackGlassRenderer.h"
#import "../../../SGTheme.h"
#import <objc/runtime.h>
#import <objc/message.h>

static char SGGlassBackendKey;
static char SGGlassHostStateKey;
static NSUInteger SGNativeCreated, SGMaterialCreated, SGUpdates, SGAnimatedUpdates, SGAccessibilityFallbacks, SGHostRestores;

@interface SGPlaybackGlassHostState : NSObject
@property(nonatomic,strong) id shadowColor;
@property(nonatomic,assign) float shadowOpacity;
@property(nonatomic,assign) CGFloat shadowRadius;
@property(nonatomic,assign) CGSize shadowOffset;
@property(nonatomic,assign) CGFloat cornerRadius;
@property(nonatomic,copy) NSString *cornerCurve;
@end
@implementation SGPlaybackGlassHostState @end

static UIVisualEffect *SGNativeGlassEffect(void) {
    Class cls=NSClassFromString(@"UIGlassEffect");
    if (!cls) return nil;
    SEL make=NSSelectorFromString(@"effectWithStyle:");
    if (![cls respondsToSelector:make]) return nil;
    @try {
        id effect=((id(*)(id,SEL,NSInteger))objc_msgSend)(cls,make,0);
        return [effect isKindOfClass:UIVisualEffect.class]?effect:nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

UIView *SGPlaybackGlassCreate(SGPlaybackHostRole role) {
    UIVisualEffect *effect=SGNativeGlassEffect();
    SGPlaybackGlassBackend backend=effect?SGPlaybackGlassBackendNative:SGPlaybackGlassBackendMaterial;
    if (!effect) effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    UIVisualEffectView *glass=[[UIVisualEffectView alloc] initWithEffect:effect];
    glass.userInteractionEnabled=NO; glass.accessibilityElementsHidden=YES;
    glass.layer.cornerCurve=kCACornerCurveContinuous;
    objc_setAssociatedObject(glass,&SGGlassBackendKey,@(backend),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (backend==SGPlaybackGlassBackendNative) SGNativeCreated++; else SGMaterialCreated++;
    return glass;
}

SGPlaybackGlassBackend SGPlaybackGlassBackendForView(UIView *glass) {
    return [objc_getAssociatedObject(glass,&SGGlassBackendKey) unsignedIntegerValue];
}

static void SGCaptureHostState(UIView *host) {
    if (objc_getAssociatedObject(host,&SGGlassHostStateKey)) return;
    SGPlaybackGlassHostState *s=[SGPlaybackGlassHostState new];
    s.shadowColor=host.layer.shadowColor?(__bridge id)host.layer.shadowColor:nil;
    s.shadowOpacity=host.layer.shadowOpacity; s.shadowRadius=host.layer.shadowRadius;
    s.shadowOffset=host.layer.shadowOffset; s.cornerRadius=host.layer.cornerRadius;
    if (@available(iOS 13.0, *)) s.cornerCurve=host.layer.cornerCurve;
    objc_setAssociatedObject(host,&SGGlassHostStateKey,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void SGPlaybackGlassRestoreHost(UIView *host) {
    SGPlaybackGlassHostState *s=objc_getAssociatedObject(host,&SGGlassHostStateKey);
    if (!s) return;
    host.layer.shadowColor=s.shadowColor?(__bridge CGColorRef)s.shadowColor:NULL;
    host.layer.shadowOpacity=s.shadowOpacity; host.layer.shadowRadius=s.shadowRadius;
    host.layer.shadowOffset=s.shadowOffset; host.layer.cornerRadius=s.cornerRadius;
    if (@available(iOS 13.0, *)) host.layer.cornerCurve=s.cornerCurve ?: kCACornerCurveCircular;
    objc_setAssociatedObject(host,&SGGlassHostStateKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGHostRestores++;
}

static void SGApplyVisualParameters(UIView *glass, UIView *host, SGPlaybackHostRole role) {
    SGCaptureHostState(host);
    CGFloat h=CGRectGetHeight(host.bounds);
    CGFloat radius=role==SGPlaybackHostRoleCompact?MIN(24.0,h*0.5):MIN(32.0,h*0.12);
    glass.layer.cornerRadius=MAX(12.0,radius);
    glass.clipsToBounds=YES;
    BOOL dark=host.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark;
    BOOL reduceTransparency=UIAccessibilityIsReduceTransparencyEnabled();
    glass.layer.borderWidth=reduceTransparency?0.75:0.5;
    glass.layer.borderColor=[UIColor.whiteColor colorWithAlphaComponent:reduceTransparency?(dark?0.24:0.42):(dark?0.16:0.30)].CGColor;
    if (reduceTransparency) {
        SGAccessibilityFallbacks++;
        glass.backgroundColor=[UIColor.systemBackgroundColor colorWithAlphaComponent:0.88];
    } else glass.backgroundColor=UIColor.clearColor;
    host.layer.cornerCurve=kCACornerCurveContinuous;
    host.layer.shadowColor=UIColor.blackColor.CGColor;
    host.layer.shadowOpacity=reduceTransparency?0:(role==SGPlaybackHostRoleCompact?(dark?0.28:0.14):(dark?0.18:0.10));
    host.layer.shadowRadius=role==SGPlaybackHostRoleCompact?14.0:20.0;
    host.layer.shadowOffset=CGSizeMake(0,role==SGPlaybackHostRoleCompact?6.0:10.0);
}

void SGPlaybackGlassUpdateAnimated(UIView *glass, UIView *host, SGPlaybackHostRole role, BOOL animated) {
    if (!glass || !host) return;
    SGUpdates++;
    // Nested mini-player backgrounds use a different coordinate system from the host.
    // Convert the host rectangle into the glass container before updating geometry.
    glass.frame=glass.superview ? [host convertRect:host.bounds toView:glass.superview] : host.bounds;
    glass.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    BOOL allowAnimation=animated && !UIAccessibilityIsReduceMotionEnabled() && host.window;
    if (!allowAnimation) { SGApplyVisualParameters(glass,host,role); return; }
    SGAnimatedUpdates++;
    [UIView animateWithDuration:0.32 delay:0 options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction animations:^{
        SGApplyVisualParameters(glass,host,role);
    } completion:nil];
}

void SGPlaybackGlassUpdate(UIView *glass, UIView *host, SGPlaybackHostRole role) {
    SGPlaybackGlassUpdateAnimated(glass,host,role,NO);
}

NSString *SGPlaybackGlassRendererReport(void) {
    return [NSString stringWithFormat:@"playbackGlass nativeCreated=%lu materialCreated=%lu updates=%lu animated=%lu accessibilityFallbacks=%lu hostRestores=%lu nativeAPI=%@ reduceMotion=%@ reduceTransparency=%@",
        (unsigned long)SGNativeCreated,(unsigned long)SGMaterialCreated,(unsigned long)SGUpdates,
        (unsigned long)SGAnimatedUpdates,(unsigned long)SGAccessibilityFallbacks,(unsigned long)SGHostRestores,
        NSClassFromString(@"UIGlassEffect")?@"available":@"fallback",
        UIAccessibilityIsReduceMotionEnabled()?@"yes":@"no",
        UIAccessibilityIsReduceTransparencyEnabled()?@"yes":@"no"];
}
