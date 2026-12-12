#import "SGSoda22Adapter.h"

static NSArray<NSString *> *SGExact(NSString *key) {
    static NSDictionary<NSString *,NSArray<NSString *> *> *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map=@{
            @"tab": @[@"ESTabBarController_swift.ESTabBar", @"ESTabBarController_swift.ESTabBarItemContainer",
                      @"_TtC24ESTabBarController_swift8ESTabBar", @"_TtC24ESTabBarController_swift21ESTabBarItemContainer"],
            @"discovery": @[@"STDiscovery.DiscoveryCollectionView", @"STDiscovery.DiscoveryFrameView",
                            @"_TtC11STDiscovery23DiscoveryCollectionView", @"_TtC11STDiscovery18DiscoveryFrameView"],
            @"navigation": @[@"BNUser.MeNaviBar", @"_TtC6BNUser9MeNaviBar"],
            @"pagebar": @[@"BNCommonAdapter.STPageBar", @"DanceUIParchment.PagingView", @"DanceUIParchment.PageItemCell"],
            @"profile": @[@"BNUser.LibraryCell", @"BNUser.STUserFrameView"],
            @"button": @[@"BNSceneContract.BNCollectButton", @"BNUser.SettingSwitchView",
                         @"_TtCC15BNPlayInterface19BNPlayIndicatorView21CircularSongCoverView"],
            @"search": @[@"STDiscovery9SearchBar"],
            @"playback": @[@"BNPlayInterface.BNPlayIndicatorView",
                           @"_TtCC15BNPlayInterface19BNPlayIndicatorView8BlurView",
                           @"_TtCC15BNPlayInterface19BNPlayIndicatorView12SongInfoView",
                           @"BNPlay.RecommendPageView", @"BNPlay.ShortLyricCell", @"BNPlay.BNFeaturedCommentCell",
                           @"BNPlay.BNPlaySongtabTitleView", @"BNPlay.SongTabTitleView", @"BNPlay.ListenVideoNestedCollectionView",
                           @"_TtC6BNPlay14ShortLyricCell", @"_TtC6BNPlay21BNFeaturedCommentCell",
                           @"_TtC6BNPlay22BNPlaySongtabTitleView", @"_TtC6BNPlay16SongTabTitleView",
                           @"_TtC6BNPlay31ListenVideoNestedCollectionView"],
            @"settings": @[@"BNUser.BNSettingFrameView", @"BNUser.SettingFrameView", @"BNUser.SettingArrowCell",
                           @"BNUser.SettingSwitchCell", @"_TtC6BNUser18BNSettingFrameView",
                           @"_TtC6BNUser16SettingFrameView", @"_TtC6BNUser16SettingArrowCell",
                           @"_TtC6BNUser17SettingSwitchCell"]
        };
    });
    return map[key] ?: @[];
}
static BOOL SGIn(NSString *name, NSString *key) { return name.length && [SGExact(key) containsObject:name]; }

SGSodaSurface SGSodaSurfaceForClassName(NSString *name) {
    if (SGIn(name,@"tab")) return SGSodaSurfaceTabBar;
    if (SGIn(name,@"discovery")) return SGSodaSurfaceDiscovery;
    if (SGIn(name,@"navigation")) return SGSodaSurfaceNavigation;
    if (SGIn(name,@"playback")) return SGSodaSurfacePlayback;
    if (SGIn(name,@"pagebar")) return SGSodaSurfacePageBar;
    if (SGIn(name,@"profile")) return SGSodaSurfaceProfile;
    if (SGIn(name,@"button")) return SGSodaSurfaceButton;
    if (SGIn(name,@"settings")) return SGSodaSurfaceSettings;
    if (SGIn(name,@"search")) return SGSodaSurfaceSearch;
    NSString *lower=name.lowercaseString;
    if ([lower containsString:@"searchbar"]) return SGSodaSurfaceSearch;
    if ([lower containsString:@"collectbutton"] || [lower containsString:@"librarycellplaybutton"]) return SGSodaSurfaceButton;
    return SGSodaSurfaceUnknown;
}

NSString *SGSodaSurfaceName(SGSodaSurface surface) {
    switch (surface) {
        case SGSodaSurfaceTabBar: return @"tab";
        case SGSodaSurfaceDiscovery: return @"discovery";
        case SGSodaSurfaceNavigation: return @"navigation";
        case SGSodaSurfaceSearch: return @"search";
        case SGSodaSurfacePlayback: return @"playback";
        case SGSodaSurfaceSettings: return @"settings";
        case SGSodaSurfaceButton: return @"button";
        case SGSodaSurfacePageBar: return @"pagebar";
        case SGSodaSurfaceProfile: return @"profile";
        default: return @"unknown";
    }
}

BOOL SGSodaIsConfirmedHostClass(NSString *name) {
    return SGSodaSurfaceForClassName(name)!=SGSodaSurfaceUnknown;
}

BOOL SGSodaIsPriorityDiagnosticClass(NSString *name) {
    if (SGSodaIsConfirmedHostClass(name)) return YES;
    NSString *lower=name.lowercaseString;
    return [lower containsString:@"search"] || [lower containsString:@"navigation"] ||
        [lower containsString:@"navi"] || [lower containsString:@"play"] ||
        [lower containsString:@"player"] || [lower containsString:@"lyric"] ||
        [lower containsString:@"comment"] || [lower containsString:@"songtab"] ||
        [lower containsString:@"menu"] || [lower containsString:@"card"] ||
        [lower containsString:@"setting"] || [lower containsString:@"button"];
}

SGSodaPlaybackRole SGSodaPlaybackRoleForClassName(NSString *name) {
    // Runtime evidence on Soda 22.0.0 / iOS 27.3 confirms BNPlayIndicatorView
    // is the compact mini-player host: visible 184x60 and present across playback/settings scenes.
    // Its full-screen BNPlayIndicatorContainerView parent is intentionally NOT promoted.
    if ([name isEqualToString:@"BNPlayInterface.BNPlayIndicatorView"])
        return SGSodaPlaybackRoleCompact;
    if ([name isEqualToString:@"BNPlay.ShortLyricCell"] || [name isEqualToString:@"_TtC6BNPlay14ShortLyricCell"])
        return SGSodaPlaybackRoleLyrics;
    if ([name isEqualToString:@"BNPlay.BNFeaturedCommentCell"] || [name isEqualToString:@"_TtC6BNPlay21BNFeaturedCommentCell"])
        return SGSodaPlaybackRoleComments;
    return SGSodaPlaybackRoleUnknown;
}

BOOL SGSodaIsConfirmedPlaybackContainerClass(NSString *name) {
    SGSodaPlaybackRole role=SGSodaPlaybackRoleForClassName(name);
    return role==SGSodaPlaybackRoleCompact || role==SGSodaPlaybackRoleFull;
}
