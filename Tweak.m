#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

static char sgOriginal, sgGlass;
static IMP originalLayout;
static BOOL sgEnabled(void) {
    NSNumber *enabled = [[NSUserDefaults standardUserDefaults] objectForKey:@"SodaGlass.enabled"];
    return !enabled || enabled.boolValue;
}
static void sgRestore(UITabBar *bar) {
    NSArray *saved = objc_getAssociatedObject(bar, &sgOriginal);
    if (!saved) return;
    bar.standardAppearance = saved[0];
    if (@available(iOS 15.0, *)) bar.scrollEdgeAppearance = saved[1] == NSNull.null ? nil : saved[1];
    [objc_getAssociatedObject(bar, &sgGlass) removeFromSuperview];
    objc_setAssociatedObject(bar, &sgGlass, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bar, &sgOriginal, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void sgLayout(UITabBar *bar, SEL cmd) {
    ((void (*)(id,SEL))originalLayout)(bar, cmd);
    if (!sgEnabled() || !bar.window || bar.items.count < 2) { sgRestore(bar); return; }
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
        glass.frame = CGRectInset(bar.bounds, 12, 3);
        [bar sendSubviewToBack:glass];
    }
}
__attribute__((constructor)) static void sgInit(void) {
    if (![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.soda.music"]) return;
    Method m = class_getInstanceMethod(UITabBar.class, @selector(layoutSubviews));
    if (m) originalLayout = method_setImplementation(m, (IMP)sgLayout);
}
