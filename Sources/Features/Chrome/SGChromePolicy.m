#import "SGChromePolicy.h"

static NSUInteger SGPolicyPasses, SGCompactReady, SGFullReady, SGDeferred;
static CGFloat SGLastRecommendedGap, SGLastLift;

void SGChromePolicyRefresh(UIWindow *window) {
    if (!window) return; SGPolicyPasses++;
    SGChromeCoordinatorRefresh(window);
    SGChromeGeometry g=SGChromeCoordinatorGeometry();
    CGFloat scale=UIAccessibilityIsBoldTextEnabled()?1.08:1.0;
    CGFloat minGap=(UIAccessibilityIsReduceMotionEnabled()?10.0:12.0)*scale;
    SGLastRecommendedGap=minGap;
    SGLastLift=0;
    switch (g.mode) {
        case SGChromeCoordinationModeCompactPlayer:
            if (g.tabTop>0 && g.playerBottom>0) {
                if (g.gap>=minGap) SGCompactReady++;
                else { SGDeferred++; SGLastLift=minGap-g.gap; }
            } else SGDeferred++;
            break;
        case SGChromeCoordinationModeFullPlayer: SGFullReady++; break;
        default: break;
    }
    // recommendedLift is diagnostic only. Host geometry remains owned by Soda.
}

void SGChromePolicyReset(void) {
    SGChromeCoordinatorReset(); SGLastRecommendedGap=0; SGLastLift=0;
}

CGFloat SGChromePolicyRecommendedLift(void) { return SGLastLift; }

NSString *SGChromePolicyReport(void) {
    return [NSString stringWithFormat:@"chromePolicy minGap=%.1f recommendedLift=%.1f passes=%lu compactReady=%lu fullReady=%lu deferred=%lu reduceMotion=%@ boldText=%@",
        SGLastRecommendedGap,SGLastLift,(unsigned long)SGPolicyPasses,(unsigned long)SGCompactReady,
        (unsigned long)SGFullReady,(unsigned long)SGDeferred,
        UIAccessibilityIsReduceMotionEnabled()?@"yes":@"no",UIAccessibilityIsBoldTextEnabled()?@"yes":@"no"];
}
