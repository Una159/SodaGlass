#import "SGCore.h"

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
    NSNumber *value=[NSUserDefaults.standardUserDefaults objectForKey:key];
    CGFloat result=value ? value.doubleValue : fallback;
    return MIN(hi,MAX(lo,result));
}
