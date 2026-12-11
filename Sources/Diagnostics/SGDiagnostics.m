#import "SGDiagnostics.h"

static SGDiagnosticsSnapshotProvider gSnapshotProvider;
static SGDiagnosticsCopyProvider gCopyProvider;

void SGDiagnosticsConfigure(SGDiagnosticsSnapshotProvider snapshotProvider, SGDiagnosticsCopyProvider copyProvider) {
    gSnapshotProvider = [snapshotProvider copy];
    gCopyProvider = [copyProvider copy];
}

NSString *SGDiagnosticsSnapshot(UIWindow *window) {
    if (!window) return @"无窗口";
    return gSnapshotProvider ? gSnapshotProvider(window) : @"诊断模块尚未就绪";
}

void SGDiagnosticsCopy(UIWindow *window) {
    if (!window || !gCopyProvider) return;
    gCopyProvider(window);
}

UIViewController *SGDiagnosticsViewController(UIWindow *window) {
    UIViewController *controller=[UIViewController new];
    controller.title=@"组件诊断日志";
    controller.view.backgroundColor=UIColor.systemBackgroundColor;
    UITextView *text=[UITextView new];
    text.editable=NO; text.selectable=YES; text.alwaysBounceVertical=YES;
    text.font=[UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    text.text=SGDiagnosticsSnapshot(window);
    text.translatesAutoresizingMaskIntoConstraints=NO;
    [controller.view addSubview:text];
    [NSLayoutConstraint activateConstraints:@[
        [text.leadingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.leadingAnchor constant:12],
        [text.trailingAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.trailingAnchor constant:-12],
        [text.topAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.topAnchor constant:8],
        [text.bottomAnchor constraintEqualToAnchor:controller.view.safeAreaLayoutGuide.bottomAnchor constant:-8]
    ]];
    return controller;
}
