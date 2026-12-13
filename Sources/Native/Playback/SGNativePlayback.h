#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, SGPlaybackHostRole) {
    SGPlaybackHostRoleUnknown = 0,
    SGPlaybackHostRoleCompact,
    SGPlaybackHostRoleFull,
    SGPlaybackHostRoleLyrics,
    SGPlaybackHostRoleComments
};

typedef void (^SGNativePlaybackHostHandler)(UIView *host);

FOUNDATION_EXPORT void SGNativePlaybackInstall(SGNativePlaybackHostHandler handler);
FOUNDATION_EXPORT void SGNativePlaybackRefreshConfirmedHooks(UIWindow *window);
FOUNDATION_EXPORT NSArray<UIView *> *SGNativePlaybackLiveHosts(void);
FOUNDATION_EXPORT SGPlaybackHostRole SGNativePlaybackRoleForHost(UIView *host);
FOUNDATION_EXPORT NSString *SGNativePlaybackRoleName(SGPlaybackHostRole role);
FOUNDATION_EXPORT NSString *SGNativePlaybackCapabilityReport(void);
