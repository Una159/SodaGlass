#import <Foundation/Foundation.h>

@interface SGPlaybackPromotionResult : NSObject
@property(nonatomic,copy) NSString *className;
@property(nonatomic,copy) NSString *roleName;
@property(nonatomic,assign) BOOL passed;
@property(nonatomic,copy) NSString *summary;
@end

FOUNDATION_EXPORT NSArray<SGPlaybackPromotionResult *> *SGPlaybackPromotionResults(void);
FOUNDATION_EXPORT NSString *SGPlaybackPromotionReport(void);
