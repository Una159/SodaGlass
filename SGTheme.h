#import <UIKit/UIKit.h>
BOOL SGThemeEnabled(NSString *key);
UIVisualEffect *SGThemeEffect(void);
NSArray<NSString *> *SGThemeKeys(void);
NSArray<NSString *> *SGThemeTitles(void);
NSString *SGThemeReport(void);
void SGThemeRefresh(void);
void SGThemeSetRuntimeSuspended(BOOL suspended);
BOOL SGThemeRuntimeSuspended(void);
void SGThemeInstall(void);
void SGThemeReset(void);

BOOL SGThemeTabProbe(UIView *v, BOOL *applied, BOOL *material, BOOL *glass, BOOL *blur);
