#import "SGSoda22AdapterHealth.h"
#import "SGSoda22Adapter.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

NSString *SGSoda22AdapterHealthReport(void) {
    NSMutableArray *mapped=[NSMutableArray array], *missing=[NSMutableArray array], *invalid=[NSMutableArray array];
    unsigned int count=0; Class *classes=objc_copyClassList(&count);
    NSUInteger compact=0, full=0, lyrics=0, comments=0;
    for (unsigned int i=0;i<count;i++) {
        Class cls=classes[i]; NSString *name=NSStringFromClass(cls);
        SGSodaPlaybackRole role=SGSodaPlaybackRoleForClassName(name);
        if (role==SGSodaPlaybackRoleUnknown) continue;
        BOOL view=[cls isSubclassOfClass:UIView.class];
        [mapped addObject:[NSString stringWithFormat:@"%@=%lu%@",name,(unsigned long)role,view?@"":@"(!UIView)"]];
        if (!view) [invalid addObject:name];
        if (role==SGSodaPlaybackRoleCompact) compact++;
        else if (role==SGSodaPlaybackRoleFull) full++;
        else if (role==SGSodaPlaybackRoleLyrics) lyrics++;
        else if (role==SGSodaPlaybackRoleComments) comments++;
    }
    free(classes);
    NSArray *known=@[@"BNPlay.ShortLyricCell",@"_TtC6BNPlay14ShortLyricCell",@"BNPlay.BNFeaturedCommentCell",@"_TtC6BNPlay21BNFeaturedCommentCell"];
    for (NSString *name in known) if (SGSodaPlaybackRoleForClassName(name)!=SGSodaPlaybackRoleUnknown && !NSClassFromString(name)) [missing addObject:name];
    BOOL conflict=compact>1 || full>1;
    return [NSString stringWithFormat:@"===== SODA22 ADAPTER HEALTH =====\nroles compact=%lu full=%lu lyrics=%lu comments=%lu conflict=%@\nruntimeMapped={%@}\nknownMissing={%@}\ninvalid={%@}\ncontainerActivation=%@\n",
        (unsigned long)compact,(unsigned long)full,(unsigned long)lyrics,(unsigned long)comments,conflict?@"yes":@"no",
        mapped.count?[mapped componentsJoinedByString:@", "]:@"none",
        missing.count?[missing componentsJoinedByString:@", "]:@"none",
        invalid.count?[invalid componentsJoinedByString:@", "]:@"none",
        (compact||full)?@"armed":@"waiting-for-confirmed-host"];
}
