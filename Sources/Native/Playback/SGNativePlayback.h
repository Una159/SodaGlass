#import <UIKit/UIKit.h>

typedef void (^SGNativePlaybackHostHandler)(UIView *host);

FOUNDATION_EXPORT void SGNativePlaybackInstall(SGNativePlaybackHostHandler handler);
FOUNDATION_EXPORT NSArray<UIView *> *SGNativePlaybackLiveHosts(void);
FOUNDATION_EXPORT NSString *SGNativePlaybackCapabilityReport(void);
