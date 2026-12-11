#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, SGChromeCoordinationMode) {
    SGChromeCoordinationModeIdle = 0,
    SGChromeCoordinationModeTabOnly,
    SGChromeCoordinationModeCompactPlayer,
    SGChromeCoordinationModeFullPlayer
};

typedef struct {
    SGChromeCoordinationMode mode;
    CGFloat safeBottom;
    CGFloat tabTop;
    CGFloat playerBottom;
    CGFloat gap;
    BOOL overlap;
} SGChromeGeometry;

FOUNDATION_EXPORT void SGChromeCoordinatorRefresh(UIWindow *window);
FOUNDATION_EXPORT void SGChromeCoordinatorReset(void);
FOUNDATION_EXPORT SGChromeGeometry SGChromeCoordinatorGeometry(void);
FOUNDATION_EXPORT NSString *SGChromeCoordinatorReport(void);
