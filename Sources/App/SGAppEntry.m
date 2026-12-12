#import "SGAppEntry.h"
#import "../Settings/SGSettingsController.h"
#import <objc/runtime.h>

@class SGAppSettingsEntry;
static IMP SGOriginalSettingsDidAppear;
static SGAppSettingsEntry *SGSettingsEntry;

static char SGEntryControllerKey;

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
    UIViewController *controller=objc_getAssociatedObject(item,&SGEntryControllerKey);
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
        entry=[[UIBarButtonItem alloc] initWithTitle:@"SodaGlass" style:UIBarButtonItemStylePlain target:self action:@selector(openFromNavigationItem:)];
        [items addObject:entry];
        controller.navigationItem.rightBarButtonItems=items;
    } else {
        entry.target=self;
        entry.action=@selector(openFromNavigationItem:);
    }
    objc_setAssociatedObject(entry,&SGEntryControllerKey,controller,OBJC_ASSOCIATION_ASSIGN);
    entry.accessibilityLabel=@"SodaGlass 设置";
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
