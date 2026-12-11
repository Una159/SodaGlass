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
FOUNDATION_EXPORT NSArray<UITabBarItem *> * _Nullable SGTabBarFeatureItems(SGNativeTabBarSnapshot *snapshot,
                                                                           UITabBar *hostBar);
FOUNDATION_EXPORT NSArray<UIControl *> * _Nullable SGTabBarFeatureControls(SGNativeTabBarSnapshot *snapshot,
                                                                          UITabBar *hostBar);
FOUNDATION_EXPORT NSUInteger SGTabBarFeatureSelectedIndex(SGNativeTabBarSnapshot *snapshot,
                                                          UITabBar *hostBar);

FOUNDATION_EXPORT void SGTabBarFeatureDecorateItemControls(UITabBar *hostBar,
                                                           BOOL enabled,
                                                           UIVisualEffect * _Nullable effect);

FOUNDATION_EXPORT void SGTabBarFeatureUpdateSelectionLens(UITabBar * _Nullable hostBar,
                                                          UIVisualEffectView *glass,
                                                          BOOL enabled);

FOUNDATION_EXPORT void SGTabBarFeatureUpdateFloatingGlass(UIView *hostView,
                                                          UIVisualEffectView *glass,
                                                          UIVisualEffect * _Nullable effect,
                                                          CGFloat inset,
                                                          CGFloat lift,
                                                          CGFloat radius,
                                                          CGFloat alpha,
                                                          BOOL geometryOwnedExternally);

FOUNDATION_EXPORT UIVisualEffectView * _Nullable SGTabBarFeatureEnsureFloatingGlass(UIView *hostView,
                                                                                    UIVisualEffectView * _Nullable existingGlass,
                                                                                    UIVisualEffect * _Nullable effect);
FOUNDATION_EXPORT void SGTabBarFeatureRemoveFloatingGlass(UIVisualEffectView * _Nullable glass);

FOUNDATION_EXPORT BOOL SGTabBarFeaturePlaceGlassBelowAnchor(UIView *hostView,
                                                            UIVisualEffectView *glass,
                                                            UIView *anchor);

FOUNDATION_EXPORT void SGTabBarFeatureSuppressConfirmedBackdrops(UIView *hostView,
                                                                 UIView *contentView,
                                                                 UIVisualEffectView *glass,
                                                                 NSArray<UIView *> *backdrops);
FOUNDATION_EXPORT void SGTabBarFeatureRestoreConfirmedBackdrops(UIView *hostView);

FOUNDATION_EXPORT BOOL SGTabBarFeatureApplyExactBackdrop(UITabBar *hostBar,
                                                         UIVisualEffectView *glass,
                                                         NSString *targetVersion);

FOUNDATION_EXPORT BOOL SGTabBarFeatureAlignGlassToProxyPlatter(UITabBar *hostBar,
                                                               UITabBar *proxyBar,
                                                               UIVisualEffectView *glass);

FOUNDATION_EXPORT void SGTabBarFeatureConfigureProxyBar(UITabBar *proxyBar,
                                                        UITabBar *hostBar);
FOUNDATION_EXPORT BOOL SGTabBarFeatureLayoutProxyBar(UITabBar *proxyBar,
                                                     UITabBar *hostBar);

FOUNDATION_EXPORT NSArray<UITabBarItem *> * _Nullable SGTabBarFeatureBuildProxyItems(
    SGNativeTabBarSnapshot *snapshot, UITabBar *hostBar, NSArray<NSNumber *> *visibleIndices);
FOUNDATION_EXPORT void SGTabBarFeatureSyncProxyItems(
    UITabBar *proxyBar, SGNativeTabBarSnapshot *snapshot, UITabBar *hostBar);

FOUNDATION_EXPORT UITabBarItem * _Nullable SGTabBarFeatureProxyItemForHostIndex(
    UITabBar *proxyBar, NSUInteger hostIndex);
FOUNDATION_EXPORT void SGTabBarFeatureSyncProxySelection(
    UITabBar *proxyBar, NSUInteger hostIndex);

FOUNDATION_EXPORT BOOL SGTabBarFeatureViewWasHiddenByProxy(UIView *hostView, UIView *view);
FOUNDATION_EXPORT void SGTabBarFeatureHideViewForProxy(UIView *hostView, UIView *view);
FOUNDATION_EXPORT void SGTabBarFeatureRestoreProxyHiddenViews(UIView *hostView);

FOUNDATION_EXPORT void SGTabBarFeatureMountProxyBar(UITabBar *proxyBar, UITabBar *hostBar);
FOUNDATION_EXPORT void SGTabBarFeatureUnmountProxyBar(UITabBar *proxyBar,
                                                       UITabBar *hostBar,
                                                       UIVisualEffectView * _Nullable glass);
FOUNDATION_EXPORT void SGTabBarFeatureSetSharedGlassVisible(UIVisualEffectView * _Nullable glass,
                                                            BOOL visible);

FOUNDATION_EXPORT BOOL SGTabBarFeatureProxyMatchesVisibleIndices(
    UITabBar *proxyBar, NSArray<NSNumber *> *visibleIndices);

FOUNDATION_EXPORT NSString * _Nullable SGTabBarFeatureProxyPresentationProblem(
    UITabBar *proxyBar, UITabBar *hostBar);

FOUNDATION_EXPORT BOOL SGTabBarFeatureProxyIsActive(UITabBar *hostBar);
FOUNDATION_EXPORT void SGTabBarFeatureSetProxyActive(UITabBar *hostBar, BOOL active);
FOUNDATION_EXPORT BOOL SGTabBarFeatureProxyRetryPending(UITabBar *hostBar);
FOUNDATION_EXPORT void SGTabBarFeatureScheduleProxyRetry(UITabBar *hostBar, NSTimeInterval delay);
FOUNDATION_EXPORT void SGTabBarFeatureClearProxyRetry(UITabBar *hostBar);

FOUNDATION_EXPORT NSString *SGTabBarFeatureRecordProxyFailure(UITabBar *hostBar,
                                                              NSString *reason,
                                                              NSTimeInterval retryDelay);

FOUNDATION_EXPORT UITabBar * _Nullable SGTabBarFeatureProxyBar(UITabBar *hostBar);
FOUNDATION_EXPORT void SGTabBarFeatureSetProxyBar(UITabBar *hostBar,
                                                  UITabBar * _Nullable proxyBar);

NS_ASSUME_NONNULL_END
