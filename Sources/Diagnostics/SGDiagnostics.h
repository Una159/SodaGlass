#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSString * _Nonnull (^SGDiagnosticsSnapshotProvider)(UIWindow *window);
typedef void (^SGDiagnosticsCopyProvider)(UIWindow *window);

FOUNDATION_EXPORT BOOL SGDiagnosticsIsBinaryIndexedView(UIView *view);
FOUNDATION_EXPORT NSString *SGDiagnosticsBinaryRole(UIView *view);

FOUNDATION_EXPORT void SGDiagnosticsConfigure(SGDiagnosticsSnapshotProvider snapshotProvider, SGDiagnosticsCopyProvider copyProvider);
FOUNDATION_EXPORT NSString *SGDiagnosticsSnapshot(UIWindow * _Nullable window);
FOUNDATION_EXPORT void SGDiagnosticsCopy(UIWindow * _Nullable window);
FOUNDATION_EXPORT UIViewController *SGDiagnosticsViewController(UIWindow * _Nullable window);

NS_ASSUME_NONNULL_END
