#import <UIKit/UIKit.h>
#import "../../Native/Playback/SGNativePlayback.h"

typedef NS_ENUM(NSUInteger, SGPlaybackCandidateConfidence) {
    SGPlaybackCandidateConfidenceLow = 1,
    SGPlaybackCandidateConfidenceMedium = 2,
    SGPlaybackCandidateConfidenceHigh = 3
};

@interface SGPlaybackCandidate : NSObject
@property(nonatomic,copy) NSString *className;
@property(nonatomic,assign) SGPlaybackHostRole suggestedRole;
@property(nonatomic,assign) SGPlaybackCandidateConfidence confidence;
@property(nonatomic,assign) NSUInteger samples;
@property(nonatomic,assign) CGFloat minHeight;
@property(nonatomic,assign) CGFloat maxHeight;
@property(nonatomic,assign) BOOL interactive;
@end

FOUNDATION_EXPORT void SGPlaybackDiscoveryObserveTree(UIView *root);
FOUNDATION_EXPORT NSArray<SGPlaybackCandidate *> *SGPlaybackDiscoveryCandidates(void);
FOUNDATION_EXPORT NSString *SGPlaybackDiscoveryReport(void);
