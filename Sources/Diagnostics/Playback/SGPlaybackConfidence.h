#import <Foundation/Foundation.h>
#import "SGPlaybackDiscovery.h"

@interface SGPlaybackConfidence : NSObject
@property(nonatomic,copy) NSString *className;
@property(nonatomic,assign) NSUInteger miniPercent;
@property(nonatomic,assign) NSUInteger fullPercent;
@property(nonatomic,assign) BOOL adapterReady;
@property(nonatomic,copy) NSString *reason;
@end

FOUNDATION_EXPORT NSArray<SGPlaybackConfidence *> *SGPlaybackConfidenceRankings(void);
FOUNDATION_EXPORT NSString *SGPlaybackConfidenceReport(void);
