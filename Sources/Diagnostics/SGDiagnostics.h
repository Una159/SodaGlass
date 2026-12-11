#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSString * _Nonnull (^SGDiagnosticsSnapshotProvider)(UIWindow *window);
typedef void (^SGDiagnosticsCopyProvider)(UIWindow *window);
typedef BOOL (^SGDiagnosticsVisibilityProvider)(UIView *view, UIWindow *window);
typedef BOOL (^SGDiagnosticsTabProvider)(UIView *view);
typedef NSUInteger (^SGDiagnosticsSelectionProvider)(UIView *view);
typedef UIView * _Nullable (^SGDiagnosticsGlassProvider)(UIView *view);

FOUNDATION_EXPORT BOOL SGDiagnosticsIsBinaryIndexedView(UIView *view);
FOUNDATION_EXPORT NSString *SGDiagnosticsBinaryRole(UIView *view);

FOUNDATION_EXPORT void SGDiagnosticsConfigure(SGDiagnosticsSnapshotProvider snapshotProvider, SGDiagnosticsCopyProvider copyProvider);
FOUNDATION_EXPORT void SGDiagnosticsConfigureRuntime(SGDiagnosticsVisibilityProvider visibilityProvider, SGDiagnosticsTabProvider tabProvider, SGDiagnosticsSelectionProvider selectionProvider, SGDiagnosticsGlassProvider glassProvider);
FOUNDATION_EXPORT NSString *SGDiagnosticsRuntimeSnapshot(UIWindow * _Nullable window);
FOUNDATION_EXPORT NSString *SGDiagnosticsSnapshot(UIWindow * _Nullable window);
FOUNDATION_EXPORT void SGDiagnosticsCopy(UIWindow * _Nullable window);
FOUNDATION_EXPORT UIViewController *SGDiagnosticsViewController(UIWindow * _Nullable window);

NS_ASSUME_NONNULL_END
