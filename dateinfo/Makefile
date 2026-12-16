TARGET := iphone:clang:16.4:15.0
THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DateInfo

DateInfo_FILES = $(wildcard src/*.m)
DateInfo_CFLAGS = -fobjc-arc -Iheaders -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-function -Wno-nullability-completeness -Wno-objc-designated-initializers -Wno-mismatched-parameter-types -Wno-unused-property-ivar -Wno-objc-property-synthesis -Wno-incomplete-implementation -Wno-protocol
DateInfo_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore CoreLocation SystemConfiguration IOKit
DateInfo_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk
