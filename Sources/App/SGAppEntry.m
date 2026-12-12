#import "SGAppEntry.h"
#import "../Settings/SGSettingsController.h"
#import <objc/runtime.h>

@interface SGAppSettingsEntry : NSObject
- (void)installNavigationEntryForController:(UIViewController *)controller;
- (void)openFromNavigationItem:(UIBarButtonItem *)item;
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
    UIResponder *responder=item.customView ?: (UIResponder *)item.target;
    while (responder && ![responder isKindOfClass:UIViewController.class])
        responder=responder.nextResponder;
    if ([responder isKindOfClass:UIViewController.class])
        [self presentSettingsFromController:(UIViewController *)responder];
}

- (void)installNavigationEntryForController:(UIViewController *)controller {
    if (!controller || !controller.isViewLoaded || !controller.view.window) return;

    NSMutableArray<UIBarButtonItem *> *items=[controller.navigationItem.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
    UIBarButtonItem *entry=nil;
    for (UIBarButtonItem *item in items) {
        if ([item.title isEqualToString:@"SodaGlass"]) { entry=item; break; }
    }
    if (!entry) {
        entry=[[UIBarButtonItem alloc] initWithTitle:@"SodaGlass" style:UIBarButtonItemStylePlain target:self action:@selector(openFromNavigationItem:)];
        [items addObject:entry];
        controller.navigationItem.rightBarButtonItems=items;
    } else {
        entry.target=self;
        entry.action=@selector(openFromNavigationItem:);
    }
    entry.accessibilityLabel=@"SodaGlass 设置";
}

@end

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
