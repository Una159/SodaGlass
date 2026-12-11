#import <UIKit/UIKit.h>
#import "../../Native/Playback/SGNativePlayback.h"

@interface SGPlaybackStateSnapshot : NSObject
@property(nonatomic,weak) UIView *compactHost;
@property(nonatomic,weak) UIView *fullHost;
@property(nonatomic,assign) BOOL compactVisible;
@property(nonatomic,assign) BOOL fullVisible;
@property(nonatomic,assign) NSTimeInterval timestamp;
@end

FOUNDATION_EXPORT SGPlaybackStateSnapshot *SGPlaybackStateCurrent(void);
FOUNDATION_EXPORT void SGPlaybackStateRefresh(void);
FOUNDATION_EXPORT NSString *SGPlaybackStateReport(void);
