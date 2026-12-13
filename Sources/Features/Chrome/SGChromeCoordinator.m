#import "SGChromeCoordinator.h"
#import "../Playback/SGPlaybackState.h"
#import "../../Native/TabBar/SGNativeTabBar.h"

static SGChromeGeometry SGGeometry;
static NSUInteger SGPasses, SGOverlapPasses, SGStablePasses;
static __weak UIView *SGLastTab;
static __weak UIView *SGLastPlayer;

static BOOL SGVisible(UIView *v, UIWindow *w) {
    if (!v || !w || v.window!=w || CGRectIsEmpty(v.bounds)) return NO;
    for (UIView *ancestor=v; ancestor; ancestor=ancestor.superview)
        if (ancestor.hidden || ancestor.alpha<=0.05) return NO;
    CGRect r=[v convertRect:v.bounds toView:w];
    return !CGRectIsNull(r) && !CGRectIsEmpty(CGRectIntersection(r,w.bounds));
}

static UITabBar *SGFindTab(UIView *root, UIWindow *w, NSUInteger depth) {
    if (!root || depth>18) return nil;
    if ([root isKindOfClass:UITabBar.class] && SGVisible(root,w) &&
        SGNativeTabBarItemControls((UITabBar *)root).count==5) return (UITabBar *)root;
    for (UIView *v in root.subviews) {
        UITabBar *bar=SGFindTab(v,w,depth+1); if (bar) return bar;
    }
    return nil;
}

static CGFloat SGGap(UIWindow *w, UIView *player, UIView *tab, BOOL *overlap) {
    if (!player || !tab) { if (overlap) *overlap=NO; return 0; }
    CGRect p=[player convertRect:player.bounds toView:w], t=[tab convertRect:tab.bounds toView:w];
    CGFloat gap=CGRectGetMinY(t)-CGRectGetMaxY(p);
    if (overlap) *overlap=gap<0;
    return gap;
}

void SGChromeCoordinatorRefresh(UIWindow *window) {
    if (!window || window.hidden) return;
    SGPasses++;
    SGPlaybackStateRefresh();
    SGPlaybackStateSnapshot *s=SGPlaybackStateCurrent();
    UITabBar *tab=SGFindTab(window,window,0);
    BOOL fullHere=s.fullVisible && SGVisible(s.fullHost,window);
    BOOL compactHere=s.compactVisible && SGVisible(s.compactHost,window);
    UIView *player=fullHere?s.fullHost:(compactHere?s.compactHost:nil);
    SGChromeCoordinationMode mode=SGChromeCoordinationModeIdle;
    if (fullHere) mode=SGChromeCoordinationModeFullPlayer;
    else if (compactHere) mode=SGChromeCoordinationModeCompactPlayer;
    else if (tab) mode=SGChromeCoordinationModeTabOnly;
    BOOL overlap=NO; CGFloat gap=SGGap(window,player,tab,&overlap);
    CGRect tr=tab?[tab convertRect:tab.bounds toView:window]:CGRectZero;
    CGRect pr=player?[player convertRect:player.bounds toView:window]:CGRectZero;
    SGGeometry=(SGChromeGeometry){mode,window.safeAreaInsets.bottom,
        tab?CGRectGetMinY(tr):0,player?CGRectGetMaxY(pr):0,gap,overlap};
    if (overlap) SGOverlapPasses++; else SGStablePasses++;
    SGLastTab=tab; SGLastPlayer=player;

    // Coordination is deliberately observational until exact compact host promotion.
    // Never translate host-owned tab/player views based on geometry guesses.
}

void SGChromeCoordinatorReset(void) {
    SGGeometry=(SGChromeGeometry){0}; SGLastTab=nil; SGLastPlayer=nil;
}

SGChromeGeometry SGChromeCoordinatorGeometry(void) { return SGGeometry; }

NSString *SGChromeCoordinatorReport(void) {
    NSString *mode=@[@"idle",@"tab-only",@"compact",@"full"][MIN((NSUInteger)3,SGGeometry.mode)];
    return [NSString stringWithFormat:@"chrome mode=%@ safeBottom=%.1f tabTop=%.1f playerBottom=%.1f gap=%.1f overlap=%@ passes=%lu stable=%lu overlapPasses=%lu",
        mode,SGGeometry.safeBottom,SGGeometry.tabTop,SGGeometry.playerBottom,SGGeometry.gap,
        SGGeometry.overlap?@"yes":@"no",(unsigned long)SGPasses,(unsigned long)SGStablePasses,(unsigned long)SGOverlapPasses];
}
