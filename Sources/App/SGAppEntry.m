#import "SGAppEntry.h"
#import "../Settings/SGSettingsController.h"
#import <objc/runtime.h>

static IMP SGOriginalSettingsDidAppear;
static char SGSettingsButtonKey;
static char SGSettingsOverlayKey;

@interface SGAppSettingsEntry : NSObject
@end

@implementation SGAppSettingsEntry

- (void)presentSettingsFromController:(UIViewController *)controller {
    if (!controller || !controller.isViewLoaded || !controller.view.window ||
        controller.isBeingDismissed || controller.isBeingPresented ||
        controller.presentedViewController || controller.transitionCoordinator) return;

    UIWindow *window=controller.view.window;
    UIViewController *settings=SGSettingsViewController(window);
    UINavigationController *navigation=[[UINavigationController alloc] initWithRootViewController:settings];
    navigation.modalPresentationStyle=UIModalPresentationPageSheet;
    [controller presentViewController:navigation animated:YES completion:nil];
}

- (void)openFromControl:(UIControl *)control {
    if (!control.window || !control.enabled) return;
    UIResponder *responder=control;
    while (responder && ![responder isKindOfClass:UIViewController.class])
        responder=responder.nextResponder;
    if ([responder isKindOfClass:UIViewController.class])
        [self presentSettingsFromController:(UIViewController *)responder];
}

- (void)openFromBarButton:(UIBarButtonItem *)sender {
    UIViewController *controller=objc_getAssociatedObject(sender,&SGSettingsButtonKey);
    [self presentSettingsFromController:controller];
}

- (void)installEntryForController:(UIViewController *)controller {
    if (!controller || !controller.isViewLoaded || !controller.view.window) return;

    UINavigationController *navigation=controller.navigationController;
    if (navigation && !navigation.navigationBarHidden && !navigation.navigationBar.hidden) {
        UIView *overlay=objc_getAssociatedObject(controller,&SGSettingsOverlayKey);
        [overlay removeFromSuperview];
        objc_setAssociatedObject(controller,&SGSettingsOverlayKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        UIBarButtonItem *button=objc_getAssociatedObject(controller,&SGSettingsButtonKey);
        if (!button) {
            button=[[UIBarButtonItem alloc] initWithTitle:@"SodaGlass"
                                                   style:UIBarButtonItemStylePlain
                                                  target:self action:@selector(openFromBarButton:)];
            objc_setAssociatedObject(button,&SGSettingsButtonKey,controller,OBJC_ASSOCIATION_ASSIGN);
            objc_setAssociatedObject(controller,&SGSettingsButtonKey,button,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        NSMutableArray<UIBarButtonItem *> *items=[NSMutableArray arrayWithArray:controller.navigationItem.rightBarButtonItems ?: (controller.navigationItem.rightBarButtonItem ? @[controller.navigationItem.rightBarButtonItem] : @[])];
        if (![items containsObject:button]) {
            [items insertObject:button atIndex:0];
            controller.navigationItem.rightBarButtonItems=items;
        }
        return;
    }

    // If the host switches to its own SwiftUI header, remove our previous
    // navigation item first. Keep the host's other right-side actions intact.
    UIBarButtonItem *navigationEntry=objc_getAssociatedObject(controller,&SGSettingsButtonKey);
    if (navigationEntry) {
        NSArray<UIBarButtonItem *> *existing=controller.navigationItem.rightBarButtonItems;
        if ([existing containsObject:navigationEntry]) {
            NSMutableArray<UIBarButtonItem *> *remaining=[existing mutableCopy];
            [remaining removeObject:navigationEntry];
            controller.navigationItem.rightBarButtonItems=remaining;
        }
    }

    // SwiftUI-hosted settings can hide UINavigationBar. Keep entry scoped to this
    // exact verified settings controller rather than installing a global gesture.
    UIButton *button=objc_getAssociatedObject(controller,&SGSettingsOverlayKey);
    if (!button) {
        button=[UIButton buttonWithType:UIButtonTypeSystem];
        [button setTitle:@"SodaGlass" forState:UIControlStateNormal];
        button.titleLabel.font=[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        button.backgroundColor=[UIColor.secondarySystemGroupedBackgroundColor colorWithAlphaComponent:0.94];
        button.layer.cornerRadius=17;
        button.layer.cornerCurve=kCACornerCurveContinuous;
        UIButtonConfiguration *configuration=[UIButtonConfiguration plainButtonConfiguration];
        configuration.contentInsets=NSDirectionalEdgeInsetsMake(8,12,8,12);
        button.configuration=configuration;
        [button addTarget:self action:@selector(openFromControl:) forControlEvents:UIControlEventTouchUpInside];
        button.accessibilityLabel=@"打开 SodaGlass 设置";
        objc_setAssociatedObject(controller,&SGSettingsOverlayKey,button,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (button.superview!=controller.view) {
        button.translatesAutoresizingMaskIntoConstraints=NO;
        [controller.view addSubview:button];
        [NSLayoutConstraint activateConstraints:@[
            [button.topAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.topAnchor constant:8],
            [button.trailingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.trailingAnchor constant:-16]
        ]];
    }
    [controller.view bringSubviewToFront:button];
}

@end

static SGAppSettingsEntry *SGSettingsEntry;

static void SGSettingsDidAppear(id self, SEL command, BOOL animated) {
    if (SGOriginalSettingsDidAppear)
        ((void (*)(id, SEL, BOOL))SGOriginalSettingsDidAppear)(self,command,animated);
    if ([self isKindOfClass:UIViewController.class])
        [SGSettingsEntry installEntryForController:(UIViewController *)self];
}

void SGAppInstallSettingsEntry(void) {
    if (SGSettingsEntry) return;
    SGSettingsEntry=[SGAppSettingsEntry new];

    Class host=objc_getClass("_TtC6BNUser21SettingViewController");
    if (!host) host=NSClassFromString(@"BNUser.SettingViewController");
    if (!host || ![host isSubclassOfClass:UIViewController.class]) return;

    SEL selector=@selector(viewDidAppear:);
    Method method=class_getInstanceMethod(host,selector);
    if (!method) return;
    IMP replacement=(IMP)SGSettingsDidAppear;
    // Avoid replacing a superclass's implementation when Swift inherits this selector.
    SGOriginalSettingsDidAppear=method_getImplementation(method);
    if (!class_addMethod(host,selector,replacement,method_getTypeEncoding(method))) {
        method=class_getInstanceMethod(host,selector);
        SGOriginalSettingsDidAppear=method_setImplementation(method,replacement);
    }
}
