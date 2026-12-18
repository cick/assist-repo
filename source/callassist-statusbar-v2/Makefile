ARCHS = arm64 arm64e
TARGET = iphone:latest:14.0
THEOS_PACKAGE_SCHEME = rootless

# ★ v0.9.101：默认出「发布包」。
#   不设 FINALPACKAGE 时 Theos 会把 THEOS_SCHEMA 加上 DEBUG（common.mk:97），
#   结果 OPTFLAG=-O0 且不 strip → dylib 3.15MB，deb 745KB。
#   设 1 之后变成 -Os + strip：dylib 1.56MB，deb 559KB，功能一行没改
#   （已核验 __objc_methname 764 条 / __objc_classlist 146 条两版完全一致）。
#   需要调试时：make package FINALPACKAGE=0  或  make DEBUG=1
FINALPACKAGE ?= 1

# ★ v0.9.113：版本号「单一真理」—— 从 control 里读，编译期注入 dylib。
#   之前每版要手改 control / prefs Info.plist / pack.sh 三处，漏改就会出现
#   「手机显示 0.9.107、实际装的是 0.9.112」这种对不上的情况。
#   现在 dylib 里的版本号永远等于 deb 的版本号。
CAC_VERSION := $(shell awk '/^Version:/{print $$2; exit}' $(CURDIR)/control)

# ★ v0.9.172：设置包也吃同一个版本号。
#   之前 CACPrefs.bundle/Info.plist 的 CFBundleShortVersionString 从 0.9.148 起就
#   没人改过，于是「装的是 0.9.172、设置页仍显示 0.9.148」。
#   这里两手：① 编译期 -DCAC_VERSION（设置页文案用它）
#            ② before-all 把 Info.plist 里的版本同步成 control 的版本（Settings 插件列表用它）
before-all::
	@python3 -S -c "import re,io,sys; p='$(CURDIR)/prefs/Resources/Info.plist'; v='$(CAC_VERSION)'; s=open(p).read(); n=re.sub(r'(<key>CFBundleShortVersionString</key>\s*<string>)[^<]*(</string>)', lambda m: m.group(1)+v+m.group(2), s, count=1); open(p,'w').write(n); print('[version] prefs Info.plist ->', v)"

# ★ v0.9.173：打包前自检。
#   0.9.170 那次 layout/ 里的三样东西被清掉却没人发现，结果发出去了三个残包：
#     · PreferenceLoader 入口 plist 没了 → 设置里「Tweaks」列表看不到本插件
#     · phone.dat（4.48MB 归属地库）没了 → 来电归属地全空
#   缺任何一个直接中止打包，别再打残包。
before-package::
	@for f in "Library/PreferenceLoader/Preferences/com.dev.callassiststatusbar.plist" \
	          "usr/share/callassist/phone.dat" \
	          "usr/local/bin/CACRecDaemon" \
	          "Library/LaunchDaemons/com.dev.callassiststatusbar.recdaemon.plist"; do \
	    if [ ! -f "$(CURDIR)/layout/$$f" ]; then \
	        echo "❌ 打包中止：layout/$$f 缺失（少了它功能会静默失效）"; exit 1; \
	    fi; \
	done; echo "[check] layout 必需文件齐全"

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CallAssistStatusBar

CallAssistStatusBar_FILES = src/Tweak.x \
                            src/CALunar.m \
                            src/CAStatusBarParser.m \
                            src/CACTimeDSL.m \
                            src/CACTimeCanvas.m \
                            src/CACTimeHook.m \
                            src/CACPrefs.m \
                            src/CACNetSpeed.m \
                            src/CACStatusSpeed.m \
                            src/CACBattery.m \
                            src/CACIconFilter.m \
                            src/CACStatusItemGeometry.m \
                            src/CACVibration.m \
                            src/CACT9Probe.m \
                            src/CACT9.m \
                            src/CACIconThemeView.m \
                            src/CACFloatSpeed.m \
                            src/CACOverlayView.m \
                            src/CACWeather.m \
                            src/CACCallRecord.m \
                            src/CACRecPlayback.m \
                            src/CACRecordingsTab.m \
                            src/CACSuspendBar.m \
                            src/CACDialerBG.m \
                            src/CACContacts.m \
                            src/CACCallerName.m \
                            src/CACAudioRoute.m \
                            src/CACHandsFree.m \
                            src/CACWeChatRec.m \
                            src/CACVideoRing.m \
                            src/CACIslandCall.m \
                            src/CACEdgeLight.m \
                            src/CACRecentsMerge.xm \
                            src/CACController.m \
                            src/CACFloatTime.m \
                            src/CACCPUFreq.m \
                            src/CACBubbleExtra.m \
                            src/CACHolidayAlarm.m

CallAssistStatusBar_FRAMEWORKS = UIKit CoreGraphics Foundation IOKit CoreLocation Contacts CoreTelephony AVFoundation AudioToolbox WebKit
CallAssistStatusBar_LIBRARIES = sqlite3
CallAssistStatusBar_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-nullability-completeness -Wno-undeclared-selector -DCAC_VERSION='"$(CAC_VERSION)"'

BUNDLE_NAME = CACPrefs
CACPrefs_FILES = prefs/CACControllers.m prefs/CACCells.m prefs/CACFormatEditor.m prefs/CACAppSchemes.m prefs/CACOrderEditor.m prefs/CACHoliday.m src/CACEdgeLight.m
CACPrefs_INSTALL_PATH = /Library/PreferenceBundles
CACPrefs_RESOURCE_DIRS = prefs/Resources
CACPrefs_FRAMEWORKS = UIKit AVFoundation PhotosUI
CACPrefs_CFLAGS = -fobjc-arc -Wno-undeclared-selector -Wno-nullability-completeness -I$(CURDIR)/src -DCAC_VERSION='"$(CAC_VERSION)"'
CACPrefs_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/bundle.mk
