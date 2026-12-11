#import "SGChromeEnvironment.h"

static CGSize SGLastSize;
static UIEdgeInsets SGLastInsets;
static UIUserInterfaceStyle SGLastStyle;
static NSUInteger SGEnvironmentPasses, SGSizeChanges, SGInsetChanges, SGStyleChanges;

void SGChromeEnvironmentObserve(UIWindow *window) {
    if (!window) return; SGEnvironmentPasses++;
    CGSize size=window.bounds.size; UIEdgeInsets insets=window.safeAreaInsets;
    UIUserInterfaceStyle style=window.traitCollection.userInterfaceStyle;
    if (SGLastSize.width>0 && !CGSizeEqualToSize(size,SGLastSize)) SGSizeChanges++;
    if (SGEnvironmentPasses>1 && !UIEdgeInsetsEqualToEdgeInsets(insets,SGLastInsets)) SGInsetChanges++;
    if (SGLastStyle!=UIUserInterfaceStyleUnspecified && style!=SGLastStyle) SGStyleChanges++;
    SGLastSize=size; SGLastInsets=insets; SGLastStyle=style;
}

NSString *SGChromeEnvironmentReport(void) {
    return [NSString stringWithFormat:@"chromeEnvironment size=%.0fx%.0f safe={%.0f,%.0f,%.0f,%.0f} passes=%lu sizeChanges=%lu insetChanges=%lu styleChanges=%lu",
        SGLastSize.width,SGLastSize.height,SGLastInsets.top,SGLastInsets.left,SGLastInsets.bottom,SGLastInsets.right,
        (unsigned long)SGEnvironmentPasses,(unsigned long)SGSizeChanges,(unsigned long)SGInsetChanges,(unsigned long)SGStyleChanges];
}
