#!/usr/bin/env bash
# 取件快码 Assit — 编译桌面 App（Author: AssitDev）
# ★ 必须编 arm64 + arm64e 双切片：本 App 签了 platform-application（平台二进制），
#   A12+ / arm64e 设备（如 iPhone14,3）的内核只会加载 arm64e 切片；只编 arm64 时
#   AMFI 会直接拒绝执行，表现就是「点桌面图标秒退」。与 tweak 注入失败同源。
set -e
cd "$(dirname "$0")"

THEOS_DIR="${THEOS:-$HOME/theos}"
SDK="$(ls -d "$THEOS_DIR"/sdks/iPhoneOS*.sdk 2>/dev/null | grep -v Simulator | tail -1)"
[ -n "$SDK" ] || { echo "找不到 iPhoneOS SDK"; exit 1; }

APP="layout/Applications/QujianKuaiMa.app"
mkdir -p "$APP"
cp app/Resources/Info.plist "$APP/Info.plist"
cp app/Resources/AppIcon60x60@2x.png "$APP/"
cp app/Resources/AppIcon60x60@3x.png "$APP/"
# 图标别名：不同 iOS 版本查找图标的命名规则不一致，两种都给
cp app/Resources/AppIcon60x60@2x.png "$APP/Icon@2x.png"
cp app/Resources/AppIcon60x60@3x.png "$APP/Icon@3x.png"

xcrun -sdk iphoneos clang \
  -arch arm64 -arch arm64e -miphoneos-version-min=15.0 -fobjc-arc -Wno-error \
  -isysroot "$SDK" -F"$SDK/System/Library/Frameworks" \
  -I. -Iapp \
  -framework Foundation -framework UIKit -framework CoreGraphics -framework QuartzCore \
  -framework AVFoundation -framework AudioToolbox \
  app/main.m app/QKMRootViewController.m app/QKMCodesViewController.m \
  app/QKMDiagnosticsViewController.m app/QKMScanViewController.m \
  app/QKMTransitViewController.m app/QKMSettingsViewController.m \
  QKMConfig.m QKMParser.m QKMStore.m QKMVisual.m QKMTransit.m \
  -o "$APP/QujianKuaiMa"

# 以 platform-application / no-sandbox 签名：桌面 App 才能和 SpringBoard
# 共用 /var/mobile/Library/Application Support/QujianKuaiMa/codes.plist。
# 之前用裸 ldid -S，App 被沙盒挡住写不进去，导致「手填后看不到任何提示」。
# 3.1.4：两步签名，缺一不可。
#  ① ldid 负责把 entitlements 写进 Mach-O，并用 -I 把签名 identifier 指成 CFBundleIdentifier。
#     ldid 默认拿文件名当 identifier（QujianKuaiMa），iOS 启动 App 时会校验它与 Info.plist 的
#     com.assitdev.qujiankuaima.app 是否一致，不一致直接 SIGKILL。
#  ② codesign 负责给整个 bundle 生成 _CodeSignature/CodeResources。LaunchServices 启动 System App
#     时会校验 bundle 签名完整性，只有裸 Mach-O 签名（没有 _CodeSignature）同样会被拒绝启动。
#     表现都是「图标在、点开秒退、CrashReporter 里没有任何记录」——进程根本没进 main()。
ldid -Sapp/entitlements.plist -Icom.assitdev.qujiankuaima.app "$APP/QujianKuaiMa"
codesign --force --sign - --entitlements app/entitlements.plist --timestamp=none "$APP" 2>&1 | tail -3
echo "== App 已编译并签名: $APP/QujianKuaiMa =="
ldid -e "$APP/QujianKuaiMa" 2>/dev/null | head -20

# 3.4.7：不再产出独立的 QKMProbe.dylib。
# 真机上那个文件没被菜鸟 / 丰巢加载（deeplink.log 一条都没有），
# 探针逻辑改由主 tweak 承载（Makefile 的 QujianKuaiMa_FILES 已加 QKMProbe.m，
# 主 tweak 的 filter plist 已加这两个 App）。这样只有一个 dylib、一条注入路径，
# 也避免两个 dylib 同时 method_exchangeImplementations 把钩子交换回去。
PROBE_DIR="layout/Library/MobileSubstrate/DynamicLibraries"
rm -f "$PROBE_DIR/QKMProbe.dylib" "$PROBE_DIR/QKMProbe.plist"
echo "== 深链探针已并入主 tweak（无独立 QKMProbe.dylib）=="
