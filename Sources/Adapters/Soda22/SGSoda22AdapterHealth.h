#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, SGSoda22AdapterHealthState) {
    SGSoda22AdapterHealthStateWaiting = 0,
    SGSoda22AdapterHealthStateHealthy,
    SGSoda22AdapterHealthStateDegraded,
    SGSoda22AdapterHealthStateUnsupported
};

FOUNDATION_EXPORT NSDictionary<NSString *,id> *SGSoda22AdapterHealthSnapshot(void);
FOUNDATION_EXPORT SGSoda22AdapterHealthState SGSoda22AdapterHealthStateCurrent(void);
FOUNDATION_EXPORT NSString *SGSoda22AdapterHealthStateName(SGSoda22AdapterHealthState state);
FOUNDATION_EXPORT NSString *SGSoda22AdapterHealthReport(void);
