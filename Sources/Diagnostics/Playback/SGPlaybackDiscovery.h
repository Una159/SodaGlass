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
@property(nonatomic,assign) NSUInteger visibleSamples;
@property(nonatomic,assign) NSUInteger windowSamples;
@property(nonatomic,copy) NSString *parentClassName;
@property(nonatomic,copy) NSString *childClassSummary;
@property(nonatomic,copy) NSString *hierarchyPath;
@property(nonatomic,assign) CGRect lastWindowFrame;
@property(nonatomic,assign) NSUInteger compactVotes;
@property(nonatomic,assign) NSUInteger fullVotes;
@property(nonatomic,assign) NSUInteger observationPasses;
@property(nonatomic,assign) NSUInteger presentPasses;
@property(nonatomic,assign) NSUInteger visibilityTransitions;
@property(nonatomic,assign) BOOL lastPassVisible;
@property(nonatomic,assign) NSUInteger lastSeenPass;
@end

FOUNDATION_EXPORT void SGPlaybackDiscoveryObserveTree(UIView *root);
FOUNDATION_EXPORT NSArray<SGPlaybackCandidate *> *SGPlaybackDiscoveryCandidates(void);
FOUNDATION_EXPORT NSString *SGPlaybackDiscoveryReport(void);
