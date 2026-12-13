TARGET := iphone:clang:latest:15.0
ARCHS = arm64
THEOS_PACKAGE_SCHEME = rootless
include $(THEOS)/makefiles/common.mk
TWEAK_NAME = SodaGlass
SodaGlass_FILES = Tweak.m SGTheme.m Sources/Core/SGCore.m Sources/Adapters/Soda22/SGSoda22Adapter.m Sources/Adapters/Soda22/SGSoda22AdapterHealth.m Sources/Diagnostics/SGDiagnostics.m Sources/Settings/SGSettingsController.m Sources/App/SGAppEntry.m Sources/Native/TabBar/SGNativeTabBar.m Sources/Native/Playback/SGNativePlayback.m Sources/Diagnostics/Playback/SGPlaybackDiscovery.m Sources/Diagnostics/Playback/SGPlaybackScene.m Sources/Diagnostics/Playback/SGPlaybackConfidence.m Sources/Diagnostics/Playback/SGPlaybackPromotion.m Sources/Diagnostics/Playback/SGPlaybackAdapterSuggestion.m Sources/Diagnostics/Playback/SGPlaybackHealth.m Sources/Features/Playback/SGPlaybackState.m Sources/Features/Playback/SGPlaybackPresentation.m Sources/Features/Playback/SGPlaybackGlassRenderer.m Sources/Features/Playback/SGPlaybackContentAdapter.m Sources/Features/Playback/SGPlaybackTransition.m Sources/Features/Chrome/SGChromeCoordinator.m Sources/Features/Chrome/SGChromePolicy.m Sources/Features/Chrome/SGChromeEnvironment.m Sources/Features/Chrome/SGChromeLayout.m Sources/Features/TabBar/SGTabBarFeature.m
SG_BUILD_REV := $(shell git rev-parse --short=12 HEAD 2>/dev/null || echo unknown)
SG_BUILD_RUN := $(if $(GITHUB_RUN_NUMBER),$(GITHUB_RUN_NUMBER),local)
SodaGlass_CFLAGS = -fobjc-arc -DSG_BUILD_REV=\"$(SG_BUILD_REV)\" -DSG_BUILD_RUN=\"$(SG_BUILD_RUN)\"
SodaGlass_FRAMEWORKS = UIKit Foundation MediaPlayer QuartzCore
include $(THEOS_MAKE_PATH)/tweak.mk
