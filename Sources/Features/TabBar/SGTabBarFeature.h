#import <UIKit/UIKit.h>
#import "../../Native/TabBar/SGNativeTabBar.h"

NS_ASSUME_NONNULL_BEGIN

/// Presentation-only helpers for the verified native tab host.
/// Host discovery, item identity and event ownership remain in Native/TabBar.
FOUNDATION_EXPORT BOOL SGTabBarFeatureSnapshotIsCurrent(SGNativeTabBarSnapshot *snapshot,
                                                        UITabBar *hostBar);
FOUNDATION_EXPORT UITabBarItem * _Nullable SGTabBarFeatureItemAtIndex(SGNativeTabBarSnapshot *snapshot,
                                                                      UITabBar *hostBar,
                                                                      NSUInteger index);

NS_ASSUME_NONNULL_END
