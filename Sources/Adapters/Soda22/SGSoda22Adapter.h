#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, SGSodaSurface) {
    SGSodaSurfaceUnknown = 0,
    SGSodaSurfaceTabBar,
    SGSodaSurfaceDiscovery,
    SGSodaSurfaceNavigation,
    SGSodaSurfaceSearch,
    SGSodaSurfacePlayback,
    SGSodaSurfaceSettings,
    SGSodaSurfaceButton,
    SGSodaSurfacePageBar,
    SGSodaSurfaceProfile
};

FOUNDATION_EXPORT SGSodaSurface SGSodaSurfaceForClassName(NSString *name);
FOUNDATION_EXPORT NSString *SGSodaSurfaceName(SGSodaSurface surface);
FOUNDATION_EXPORT BOOL SGSodaIsConfirmedHostClass(NSString *name);
FOUNDATION_EXPORT BOOL SGSodaIsPriorityDiagnosticClass(NSString *name);
