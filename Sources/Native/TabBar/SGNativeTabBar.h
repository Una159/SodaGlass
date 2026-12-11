#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^SGNativeTabBarLayoutHandler)(UIView *tabBar);

@interface SGNativeTabBarSnapshot : NSObject
@property(nonatomic,copy,readonly) NSArray<UIControl *> *controls;
@property(nonatomic,copy,readonly) NSArray<UITabBarItem *> *items;
@property(nonatomic,readonly) NSUInteger selectedIndex;
@end

FOUNDATION_EXPORT BOOL SGNativeTabBarIsHost(UIView *view);
FOUNDATION_EXPORT Class _Nullable SGNativeTabBarHostClass(void);
FOUNDATION_EXPORT UIView * _Nullable SGNativeTabBarObjectField(UIView *tabBar,
                                                               const char *name,
                                                               Class expectedClass,
                                                               NSString *targetVersion);
FOUNDATION_EXPORT NSArray<UIControl *> *SGNativeTabBarItemControls(UIView *tabBar);
FOUNDATION_EXPORT NSUInteger SGNativeTabBarSelectedIndex(UITabBar *tabBar);
FOUNDATION_EXPORT SGNativeTabBarSnapshot * _Nullable SGNativeTabBarSnapshotForBar(UITabBar *tabBar);
FOUNDATION_EXPORT BOOL SGNativeTabBarSnapshotMatches(SGNativeTabBarSnapshot *snapshot, UITabBar *tabBar);
FOUNDATION_EXPORT UIControl * _Nullable SGNativeTabBarControlAtIndex(SGNativeTabBarSnapshot *snapshot,
                                                                    UITabBar *tabBar,
                                                                    NSUInteger index);
FOUNDATION_EXPORT UIControlEvents SGNativeTabBarForwardingEvent(UIControl *control);
FOUNDATION_EXPORT BOOL SGNativeTabBarCanForwardControl(UITabBar *tabBar, UIControl *control);
FOUNDATION_EXPORT BOOL SGNativeTabBarSnapshotHasStableLayout(SGNativeTabBarSnapshot *snapshot,
                                                             UITabBar *tabBar);
FOUNDATION_EXPORT UIView * _Nullable SGNativeTabBarDirectChild(UIView *tabBar, UIView *descendant);
FOUNDATION_EXPORT UIView * _Nullable SGNativeTabBarContentAnchor(UIView *tabBar, UIView *contentView);
FOUNDATION_EXPORT NSArray<UIView *> *SGNativeTabBarDecorativeBackdrops(UIView *tabBar,
                                                                      NSString *targetVersion);
FOUNDATION_EXPORT NSDictionary<NSString *, UIView *> * _Nullable SGNativeTabBarConfirmedViews(UIView *tabBar,
                                                                                              NSString *targetVersion);
FOUNDATION_EXPORT void SGNativeTabBarInstall(SGNativeTabBarLayoutHandler layoutHandler);

NS_ASSUME_NONNULL_END
