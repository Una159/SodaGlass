#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^SGSettingsRefreshHandler)(UIWindow *window);
typedef NSArray<NSNumber *> * _Nonnull (^SGSettingsVisibleTabsProvider)(void);
typedef NSString * _Nonnull (^SGSettingsHideTabKeyProvider)(NSUInteger index);

FOUNDATION_EXPORT void SGSettingsConfigureRuntime(SGSettingsRefreshHandler refreshHandler,
                                                  SGSettingsVisibleTabsProvider visibleTabsProvider,
                                                  SGSettingsHideTabKeyProvider hideTabKeyProvider);
FOUNDATION_EXPORT UIViewController *SGSettingsViewController(UIWindow *hostWindow);

NS_ASSUME_NONNULL_END
