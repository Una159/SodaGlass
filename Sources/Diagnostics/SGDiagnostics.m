#import "SGDiagnostics.h"


static NSSet<NSString *> *SGBinaryComponentNames(void) {
    static NSSet<NSString *> *names; static dispatch_once_t once;
    dispatch_once(&once, ^{
        names=[NSSet setWithArray:@[
            @"ESTabBarController_swift.ESTabBar", @"ESTabBarController_swift.ESTabBarItemContainer",
            @"STDiscovery.DiscoveryCollectionView", @"STDiscovery.DiscoveryFrameView",
            @"BNUser.MeNaviBar", @"BNUser.BNSettingFrameView", @"BNUser.SettingFrameView",
            @"BNUser.SettingArrowCell", @"BNUser.SettingSwitchCell", @"BNPlay.RecommendPageView",
            @"BNPlay.ShortLyricCell", @"BNPlay.BNFeaturedCommentCell", @"BNPlay.BNPlaySongtabTitleView",
            @"BNPlay.SongTabTitleView", @"BNPlay.ListenVideoNestedCollectionView",
            @"_TtC24ESTabBarController_swift8ESTabBar", @"_TtC24ESTabBarController_swift21ESTabBarItemContainer",
            @"_TtC11STDiscovery23DiscoveryCollectionView", @"_TtC11STDiscovery18DiscoveryFrameView",
            @"_TtC6BNUser9MeNaviBar", @"_TtC6BNUser18BNSettingFrameView", @"_TtC6BNUser16SettingFrameView",
            @"_TtC6BNUser16SettingArrowCell", @"_TtC6BNUser17SettingSwitchCell", @"_TtC6BNPlay14ShortLyricCell",
            @"_TtC6BNPlay21BNFeaturedCommentCell", @"_TtC6BNPlay22BNPlaySongtabTitleView",
            @"_TtC6BNPlay16SongTabTitleView", @"_TtC6BNPlay31ListenVideoNestedCollectionView"
        ]];
    });
    return names;
}

BOOL SGDiagnosticsIsBinaryIndexedView(UIView *view) {
    return view && [SGBinaryComponentNames() containsObject:NSStringFromClass(view.class)];
}

NSString *SGDiagnosticsBinaryRole(UIView *view) {
    NSString *name=NSStringFromClass(view.class);
    if ([name containsString:@"ESTabBar"]) return @"bottom-tab";
    if ([name containsString:@"Discovery"]) return @"discovery";
    if ([name containsString:@"MeNaviBar"]) return @"mine-navigation";
    if ([name containsString:@"Setting"]) return @"settings";
    if ([name containsString:@"Recommend"] || [name containsString:@"Lyric"] || [name containsString:@"Comment"] || [name containsString:@"SongTab"]) return @"recommend-play";
    if ([name containsString:@"ListenVideo"]) return @"listen-video";
    return @"binary-indexed";
}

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
