#import "SGCore.h"
#import <math.h>

NSString * const SGPluginVersion = @"1.0.25";
NSString * const SGPreferencePrefix = @"SodaGlass.";

NSString *SGPrefKey(NSString *suffix) {
    return [SGPreferencePrefix stringByAppendingString:suffix ?: @""];
}

BOOL SGPrefBool(NSString *key, BOOL fallback) {
    id value=[NSUserDefaults.standardUserDefaults objectForKey:key];
    return [value isKindOfClass:NSNumber.class] ? [value boolValue] : fallback;
}

CGFloat SGPrefFloat(NSString *key, CGFloat fallback, CGFloat lo, CGFloat hi) {
    id value=[NSUserDefaults.standardUserDefaults objectForKey:key];
    CGFloat result=[value isKindOfClass:NSNumber.class] ? [value doubleValue] : fallback;
    if (!isfinite(result)) result=fallback;
    return MIN(hi,MAX(lo,result));
}
