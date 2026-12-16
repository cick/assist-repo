#!/bin/bash
# 时间格式 DSL 的真行为测试：用真实源码编译一个模拟器可执行文件并跑起来。
#   ./run.sh [输出目录]
# 产出：终端打印的 解析/展开/胶囊范围/胶囊矩形 + 每个用例一张 PNG。
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
OUT="${1:-/tmp/cac-dsl-test}"
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"

mkdir -p "$OUT"
BIN="$OUT/cac-dsl-test"

echo "== 编译（$(uname -m)）=="
xcrun -sdk iphonesimulator clang \
  -arch "$(uname -m)" \
  -isysroot "$SDK" \
  -mios-simulator-version-min=14.0 \
  -fobjc-arc \
  -Wno-everything \
  -I "$ROOT/src" \
  "$HERE/main.m" \
  "$ROOT/src/CACTimeDSL.m" \
  "$ROOT/src/CACTimeCanvas.m" \
  "$ROOT/src/CALunar.m" \
  "$HERE/CACBatteryStub.m" \
  "$ROOT/src/CACPrefs.m" \
  "$ROOT/src/CAStatusBarParser.m" \
  -framework UIKit -framework Foundation -framework CoreGraphics -framework CoreText \
  -o "$BIN" || { echo "!! 编译失败"; exit 1; }

# 找一个能用的模拟器跑起来
DEV="$(xcrun simctl list devices available 2>/dev/null | grep -m1 -oE '[0-9A-F-]{36}')"
if [ -z "$DEV" ]; then
  echo "!! 没有可用模拟器，直接在本机跑（UIKit 可能不可用）"
  exec "$BIN" "$OUT"
fi

STATE="$(xcrun simctl list devices | grep "$DEV" | grep -o '(Booted)\|(Shutdown)' | head -1)"
if [ "$STATE" != "(Booted)" ]; then
  echo "== 启动模拟器 $DEV =="
  xcrun simctl boot "$DEV" >/dev/null 2>&1
  sleep 6
fi

echo "== 运行 =="
xcrun simctl spawn "$DEV" "$BIN" "$OUT"
