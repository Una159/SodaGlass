#import "SGAppEntry.h"
#import "../Settings/SGSettingsController.h"
#import "../Adapters/Soda22/SGSoda22Adapter.h"
#import <objc/runtime.h>

static IMP SGOriginalSettingsDidAppear;
static char SGSettingsEmbeddedEntryKey;

@interface SGEmbeddedSettingsRow : UIControl
@property(nonatomic,strong) UILabel *titleLabel;
@property(nonatomic,strong) UIImageView *chevron;
@end

@implementation SGEmbeddedSettingsRow
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
        self.layer.cornerRadius=14;
        self.layer.cornerCurve=kCACornerCurveContinuous;

        _titleLabel=[UILabel new];
        _titleLabel.text=@"SodaGlass";
        _titleLabel.font=[UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
        _titleLabel.textColor=UIColor.labelColor;

        _chevron=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
        _chevron.tintColor=UIColor.tertiaryLabelColor;
        _chevron.contentMode=UIViewContentModeScaleAspectFit;

        for (UIView *view in @[_titleLabel,_chevron]) {
            view.userInteractionEnabled=NO;
            view.translatesAutoresizingMaskIntoConstraints=NO;
            [self addSubview:view];
        }
        [NSLayoutConstraint activateConstraints:@[
            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [_titleLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_chevron.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            [_chevron.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_chevron.widthAnchor constraintEqualToConstant:9],
            [_chevron.heightAnchor constraintEqualToConstant:15]
        ]];
        self.accessibilityLabel=@"SodaGlass";
        self.accessibilityHint=@"打开 SodaGlass 设置";
        self.accessibilityTraits=UIAccessibilityTraitButton;
    }
    return self;
}
@end

@interface SGAppSettingsEntry : NSObject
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

- (void)openFromControl:(UIControl *)control {
    if (!control.window || !control.enabled) return;
    UIResponder *responder=control;
    while (responder && ![responder isKindOfClass:UIViewController.class])
        responder=responder.nextResponder;
    if ([responder isKindOfClass:UIViewController.class])
        [self presentSettingsFromController:(UIViewController *)responder];
}

- (UIScrollView *)settingsScrollViewInView:(UIView *)view {
    if ([view isKindOfClass:UIScrollView.class] && view.bounds.size.width>300 && view.bounds.size.height>400)
        return (UIScrollView *)view;
    for (UIView *child in view.subviews) {
        UIScrollView *scroll=[self settingsScrollViewInView:child];
        if (scroll) return scroll;
    }
    return nil;
}

- (UIView *)firstSettingsGroupInScrollView:(UIScrollView *)scroll {
    UIView *best=nil;
    CGFloat bestY=CGFLOAT_MAX;
    for (UIView *view in scroll.subviews) {
        if (view.hidden || view.alpha<0.1 || view==objc_getAssociatedObject(scroll,&SGSettingsEmbeddedEntryKey)) continue;
        CGRect frame=[view convertRect:view.bounds toView:scroll];
        NSString *name=NSStringFromClass(view.class);
        BOOL hostGroup=SGSodaSurfaceForClassName(name)==SGSodaSurfaceSettings &&
            ([name containsString:@"SettingFrameView"] || [name containsString:@"BNSettingFrameView"]);
        if (!hostGroup && (frame.size.width<scroll.bounds.size.width*0.75 || frame.size.height<80)) continue;
        if (CGRectGetMinY(frame)<80 || CGRectGetMinY(frame)>420) continue;
        if (CGRectGetMinY(frame)<bestY) { best=view; bestY=CGRectGetMinY(frame); }
    }
    return best;
}

- (void)installEntryForController:(UIViewController *)controller {
    if (!controller || !controller.isViewLoaded || !controller.view.window) return;

    // Remove the legacy top-right entry if an older build left it on this controller.
    NSMutableArray<UIBarButtonItem *> *right=[controller.navigationItem.rightBarButtonItems mutableCopy];
    if (right.count) {
        NSIndexSet *legacy=[right indexesOfObjectsPassingTest:^BOOL(UIBarButtonItem *item, NSUInteger idx, BOOL *stop) {
            return [item.title isEqualToString:@"SodaGlass"];
        }];
        if (legacy.count) {
            [right removeObjectsAtIndexes:legacy];
            controller.navigationItem.rightBarButtonItems=right;
        }
    }

    UIScrollView *scroll=[self settingsScrollViewInView:controller.view];
    if (!scroll) return;
    SGEmbeddedSettingsRow *row=objc_getAssociatedObject(controller,&SGSettingsEmbeddedEntryKey);
    if (!row) {
        row=[SGEmbeddedSettingsRow new];
        [row addTarget:self action:@selector(openFromControl:) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(controller,&SGSettingsEmbeddedEntryKey,row,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *firstGroup=[self firstSettingsGroupInScrollView:scroll];
    if (!firstGroup) return;

    // Match the host group's visual language instead of creating a standalone
    // glass surface. The entry intentionally stays opaque like Soda's settings.
    CGRect group=[firstGroup convertRect:firstGroup.bounds toView:scroll];
    row.backgroundColor=firstGroup.backgroundColor ?: UIColor.secondarySystemGroupedBackgroundColor;
    row.layer.cornerRadius=firstGroup.layer.cornerRadius>0 ? firstGroup.layer.cornerRadius : 14;
    row.layer.cornerCurve=firstGroup.layer.cornerCurve;
    row.titleLabel.textColor=UIColor.labelColor;
    row.chevron.tintColor=UIColor.tertiaryLabelColor;

    // Reserve real content space before the first group. Moving the first group
    // (and following sibling groups) keeps the embedded row from overlaying host
    // controls when the settings page is scrolled or relaid out.
    CGFloat height=56.0, gap=10.0;
    CGFloat desiredY=CGRectGetMinY(group);
    BOOL newlyInserted=(row.superview!=scroll);
    if (newlyInserted) {
        NSArray<UIView *> *siblings=[scroll.subviews copy];
        for (UIView *view in siblings) {
            if (view==row) continue;
            CGRect frame=view.frame;
            if (CGRectGetMinY(frame)+0.5>=desiredY) {
                frame.origin.y+=height+gap;
                view.frame=frame;
            }
        }
        CGSize content=scroll.contentSize;
        content.height+=height+gap;
        scroll.contentSize=content;
        [scroll addSubview:row];
    }
    CGFloat side=MAX(16.0,group.origin.x);
    row.frame=CGRectMake(side,desiredY,MAX(0,scroll.bounds.size.width-side*2),height);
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
    SGOriginalSettingsDidAppear=method_getImplementation(method);
    if (!class_addMethod(host,selector,replacement,method_getTypeEncoding(method))) {
        method=class_getInstanceMethod(host,selector);
        SGOriginalSettingsDidAppear=method_setImplementation(method,replacement);
    }
}
