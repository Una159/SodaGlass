#import "SGAppEntry.h"
#import "../Settings/SGSettingsController.h"
#import <objc/runtime.h>

static char SGAppGestureKey;

@interface SGAppSettingsEntry : NSObject
@end

@implementation SGAppSettingsEntry
- (UIViewController *)presenterForWindow:(UIWindow *)window {
    UIViewController *controller=window.rootViewController;
    while (controller.presentedViewController && !controller.presentedViewController.isBeingDismissed)
        controller=controller.presentedViewController;
    return controller;
}
- (void)openSettings:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state!=UIGestureRecognizerStateBegan) return;
    UIWindow *window=(UIWindow *)gesture.view;
    UIViewController *presenter=[self presenterForWindow:window];
    if (!presenter || [presenter isKindOfClass:UIAlertController.class]) return;
    UIViewController *settings=SGSettingsViewController(window);
    UINavigationController *navigation=[[UINavigationController alloc] initWithRootViewController:settings];
    [presenter presentViewController:navigation animated:YES completion:nil];
}
- (void)attachToWindow:(UIWindow *)window {
    if (!window || objc_getAssociatedObject(window,&SGAppGestureKey)) return;
    UILongPressGestureRecognizer *gesture=[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(openSettings:)];
    gesture.numberOfTouchesRequired=2;
    gesture.minimumPressDuration=0.8;
    gesture.cancelsTouchesInView=NO;
    [window addGestureRecognizer:gesture];
    objc_setAssociatedObject(window,&SGAppGestureKey,gesture,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

static SGAppSettingsEntry *SGSettingsEntry;

void SGAppInstallSettingsEntry(void) {
    if (SGSettingsEntry) return;
    SGSettingsEntry=[SGAppSettingsEntry new];
    [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        if ([note.object isKindOfClass:UIWindow.class]) [SGSettingsEntry attachToWindow:note.object];
    }];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) [SGSettingsEntry attachToWindow:window];
    }
}
