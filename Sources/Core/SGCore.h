#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSString * const SGPluginVersion;
FOUNDATION_EXPORT NSString * const SGPreferencePrefix;

BOOL SGPrefBool(NSString *key, BOOL fallback);
CGFloat SGPrefFloat(NSString *key, CGFloat fallback, CGFloat lo, CGFloat hi);
NSString *SGPrefKey(NSString *suffix);
