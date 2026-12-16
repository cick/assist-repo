#!/usr/bin/env bash
# 取件快码 Assit — 一键构建（Author: AssitDev）
#
#   bash build.sh            # 无根 rootless，产出 *_iphoneos-arm64.deb
#   bash build.sh roothide   # 隐根 roothide，产出 *_iphoneos-arm64e.deb
#
# 需要 Xcode + theos（默认 $THEOS，或 ~/theos）。
set -e
cd "$(dirname "$0")"

export THEOS="${THEOS:-$HOME/theos}"
SCHEME="${1:-rootless}"

# 本机 theos 没有内置 roothide scheme 模块，用项目自带的 mod/roothide 补上；
# 若你装的是官方 roothide/theos，则不需要 THEOS_MODULE_PATH，命令会自动兼容。
#
# 3.1.3：control 不再用「备份 → 覆盖 → trap 恢复」的写法。
# 那种写法一旦构建被 Ctrl-C 打断，control 就残留成 roothide 版本，
# 下一次无根构建会直接产出包名/架构都错的包（3.1.2 就踩过）。
# 现在固定两份源文件，每次构建开头无条件写成对应版本。
if [ "$SCHEME" = "roothide" ]; then
  cp control.roothide control
else
  cp control.rootless control
fi

make clean >/dev/null 2>&1 || true

# 桌面 App 放进 layout/，会随 deb 一起安装（不依赖 tweak 注入）
bash build_app.sh

if [ "$SCHEME" = "roothide" ]; then
  make package FINALPACKAGE=1 \
       THEOS_PACKAGE_SCHEME=roothide \
       THEOS_MODULE_PATH="$(pwd)/mod"
else
  make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
fi

echo
echo "== 产物 =="
ls -lh packages/*.deb | tail -5
echo
echo "把对应 .deb 放进源的 debs/ 目录后运行 python3 gen_repo.py 即可发布。"
# deb 已经打包完成，control 恢复成无根版作为仓库默认值，
# 避免构建 roothide 后仓库里的 control 一直显示成隐根包名。
cp control.rootless control
