ARCHS = arm64 arm64e
TARGET = iphone:latest:14.0
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = CACPrefs
CACPrefs_FILES = CACControllers.m CACCells.m CACFormatEditor.m CACOrderEditor.m
CACPrefs_INSTALL_PATH = /Library/PreferenceBundles
CACPrefs_RESOURCE_DIR = Resources
CACPrefs_FRAMEWORKS = UIKit
CACPrefs_CFLAGS = -fobjc-arc -Wno-undeclared-selector -Wno-nullability-completeness
CACPrefs_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/bundle.mk
