#import "SGPlaybackAdapterSuggestion.h"
#import "SGPlaybackPromotion.h"
#import "SGPlaybackConfidence.h"
#import "../../Adapters/Soda22/SGSoda22Adapter.h"

NSString *SGPlaybackAdapterSuggestionReport(void) {
    NSMutableArray *rows=[NSMutableArray array];
    for (SGPlaybackPromotionResult *r in SGPlaybackPromotionResults()) {
        if (!r.passed) continue;
        SGSodaPlaybackRole existing=SGSodaPlaybackRoleForClassName(r.className);
        NSString *role=[r.roleName isEqualToString:@"compact"]?@"SGSodaPlaybackRoleCompact":@"SGSodaPlaybackRoleFull";
        NSString *state=existing==SGSodaPlaybackRoleUnknown?@"READY":@"ALREADY_MAPPED";
        [rows addObject:[NSString stringWithFormat:@"%@ %@ => if ([name isEqualToString:@\"%@\"]) return %@;",
            state,r.className,r.className,role]];
    }
    return [NSString stringWithFormat:@"===== ADAPTER SUGGESTIONS =====\n%@\n规则：只生成建议文本，不修改 SGSoda22Adapter；必须结合真机页面切换或二进制语义确认后人工提交。\n",
        rows.count?[rows componentsJoinedByString:@"\n"]:@"暂无满足 Promotion Gate 的回填建议"];
}
