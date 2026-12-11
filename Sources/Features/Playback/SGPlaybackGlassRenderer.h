#import <UIKit/UIKit.h>
#import "SGPlaybackState.h"

typedef NS_ENUM(NSUInteger, SGPlaybackGlassBackend) {
    SGPlaybackGlassBackendMaterial = 0,
    SGPlaybackGlassBackendNative
};

FOUNDATION_EXPORT UIView *SGPlaybackGlassCreate(SGPlaybackHostRole role);
FOUNDATION_EXPORT void SGPlaybackGlassUpdate(UIView *glass, UIView *host, SGPlaybackHostRole role);
FOUNDATION_EXPORT void SGPlaybackGlassUpdateAnimated(UIView *glass, UIView *host, SGPlaybackHostRole role, BOOL animated);
FOUNDATION_EXPORT SGPlaybackGlassBackend SGPlaybackGlassBackendForView(UIView *glass);
FOUNDATION_EXPORT void SGPlaybackGlassRestoreHost(UIView *host);
FOUNDATION_EXPORT NSString *SGPlaybackGlassRendererReport(void);
