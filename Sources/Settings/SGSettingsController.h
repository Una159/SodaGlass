#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^SGSettingsRefreshHandler)(UIWindow *window);
typedef NSArray<NSNumber *> * _Nonnull (^SGSettingsVisibleTabsProvider)(void);
typedef NSString * _Nonnull (^SGSettingsHideTabKeyProvider)(NSUInteger index);
typedef NSDictionary<NSString *,id> * _Nonnull (^SGSettingsCompatibilityProvider)(void);

FOUNDATION_EXPORT void SGSettingsConfigureRuntime(SGSettingsRefreshHandler refreshHandler,
                                                  SGSettingsVisibleTabsProvider visibleTabsProvider,
                                                  SGSettingsHideTabKeyProvider hideTabKeyProvider,
                                                  SGSettingsCompatibilityProvider compatibilityProvider);
FOUNDATION_EXPORT UIViewController *SGSettingsViewController(UIWindow *hostWindow);

NS_ASSUME_NONNULL_END
