#import "SGAppEntry.h"
#import "../Settings/SGSettingsController.h"
#import <objc/runtime.h>

@class SGAppSettingsEntry;
static IMP SGOriginalSettingsDidAppear;
static SGAppSettingsEntry *SGSettingsEntry;

static char SGEntryControllerKey;
static char SGEntryFallbackButtonKey;

@interface SGAppSettingsEntry : NSObject
- (void)installNavigationEntryForController:(UIViewController *)controller;
- (void)openFromNavigationItem:(UIBarButtonItem *)item;
- (void)openFromFallbackButton:(UIButton *)button;
@end

@implementation SGAppSettingsEntry

- (void)presentSettingsFromController:(UIViewController *)controller {
    if (!controller || !controller.isViewLoaded || !controller.view.window ||
        controller.isBeingDismissed || controller.isBeingPresented ||
        controller.presentedViewController || controller.transitionCoordinator) return;

    UIViewController *settings=SGSettingsViewController(controller.view.window);
    if (controller.navigationController) {
        [controller.navigationController pushViewController:settings animated:YES];
    } else {
        UINavigationController *navigation=[[UINavigationController alloc] initWithRootViewController:settings];
        navigation.modalPresentationStyle=UIModalPresentationPageSheet;
        [controller presentViewController:navigation animated:YES completion:nil];
    }
}

- (void)openFromNavigationItem:(UIBarButtonItem *)item {
    UIViewController *controller=objc_getAssociatedObject(item,&SGEntryControllerKey);
    [self presentSettingsFromController:controller];
}

- (void)openFromFallbackButton:(UIButton *)button {
    UIViewController *controller=objc_getAssociatedObject(button,&SGEntryControllerKey);
    [self presentSettingsFromController:controller];
}

- (void)installNavigationEntryForController:(UIViewController *)controller {
    if (!controller || !controller.isViewLoaded || !controller.view.window) return;

    NSMutableArray<UIBarButtonItem *> *items=[controller.navigationItem.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
    UIBarButtonItem *entry=nil;
    for (UIBarButtonItem *item in items) {
        if ([item.title isEqualToString:@"SodaGlass"]) { entry=item; break; }
    }
    if (!entry) {
        entry=[[UIBarButtonItem alloc] initWithTitle:@"SodaGlass"
                                               style:UIBarButtonItemStylePlain
                                              target:self
                                              action:@selector(openFromNavigationItem:)];
        [items addObject:entry];
        controller.navigationItem.rightBarButtonItems=items;
    } else {
        entry.target=self;
        entry.action=@selector(openFromNavigationItem:);
    }
    objc_setAssociatedObject(entry,&SGEntryControllerKey,controller,OBJC_ASSOCIATION_ASSIGN);
    entry.accessibilityLabel=@"SodaGlass 设置";

    BOOL navigationVisible=(controller.navigationController &&
                            !controller.navigationController.navigationBarHidden &&
                            controller.navigationController.navigationBar.window);
    UIButton *fallback=objc_getAssociatedObject(controller,&SGEntryFallbackButtonKey);
    if (navigationVisible) {
        fallback.hidden=YES;
        return;
    }

    if (!fallback) {
        fallback=[UIButton buttonWithType:UIButtonTypeSystem];
        fallback.translatesAutoresizingMaskIntoConstraints=NO;
        fallback.layer.cornerRadius=17.0;
        fallback.layer.cornerCurve=kCACornerCurveContinuous;
        fallback.backgroundColor=[UIColor.secondarySystemBackgroundColor colorWithAlphaComponent:0.92];
        [fallback setTitle:@"SodaGlass" forState:UIControlStateNormal];
        fallback.titleLabel.font=[UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        [fallback addTarget:self action:@selector(openFromFallbackButton:) forControlEvents:UIControlEventTouchUpInside];
        fallback.accessibilityLabel=@"SodaGlass 设置";
        [controller.view addSubview:fallback];
        [NSLayoutConstraint activateConstraints:@[
            [fallback.topAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.topAnchor constant:8.0],
            [fallback.trailingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.trailingAnchor constant:-14.0],
            [fallback.widthAnchor constraintGreaterThanOrEqualToConstant:88.0],
            [fallback.heightAnchor constraintEqualToConstant:34.0]
        ]];
        objc_setAssociatedObject(controller,&SGEntryFallbackButtonKey,fallback,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    objc_setAssociatedObject(fallback,&SGEntryControllerKey,controller,OBJC_ASSOCIATION_ASSIGN);
    fallback.hidden=NO;
    [controller.view bringSubviewToFront:fallback];
}

@end

static void SGSettingsDidAppear(id self, SEL command, BOOL animated) {
    if (SGOriginalSettingsDidAppear)
        ((void (*)(id, SEL, BOOL))SGOriginalSettingsDidAppear)(self,command,animated);
    if ([self isKindOfClass:UIViewController.class])
        [SGSettingsEntry installNavigationEntryForController:(UIViewController *)self];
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
    SGOriginalSettingsDidAppear=method_getImplementation(method);
    if (!class_addMethod(host,selector,replacement,method_getTypeEncoding(method))) {
        method=class_getInstanceMethod(host,selector);
        SGOriginalSettingsDidAppear=method_setImplementation(method,replacement);
    }
}
