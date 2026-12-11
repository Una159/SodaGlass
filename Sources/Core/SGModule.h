#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@protocol SGModule <NSObject>
@property(nonatomic,readonly) NSString *identifier;
- (void)install;
@optional
- (void)refresh;
- (void)restore;
@end

NS_ASSUME_NONNULL_END
