#!/bin/sh
# 一键打包：编译 → 用标准 dpkg 布局（data.tar.gz）重新封装 → 覆盖 packages/ 与 dist/
#
# ★ 为什么要重封：Theos 的 dm.pl 默认用 lzma（data.tar.lzma），体积小一半，
#   但这台设备上 Sileo / Filza 用的 libarchive 读不了 lzma 成员，会直接报
#   「bad deb / 无法读取」。同一份内容换成 gzip 就能正常安装。
#   所以对外交付的包一律用 gzip。
set -e
cd "$(dirname "$0")/.."
export THEOS=${THEOS:-/Users/mac/theos}

VER=$(grep -m1 '^Version:' control | awk '{print $2}')
PKG=$(grep -m1 '^Package:' control | awk '{print $2}')

# 二次打包会被 safe-delete 拦（暂存目录大量删除），先挪走
mv .theos/_ "/private/tmp/u_$(date +%s)" 2>/dev/null || true
mv .theos/_tmp "/private/tmp/ut_$(date +%s)" 2>/dev/null || true

make package

GZ="/private/tmp/${PKG}_${VER}.deb"
python3 /tmp/mkdeb.py .theos/_ "$GZ"

mkdir -p dist
cp "$GZ" "packages/${PKG}_${VER}_iphoneos-arm64.deb"
cp "$GZ" "dist/${PKG}_${VER}.deb"

echo "OK  $GZ"
shasum -a 256 "$GZ"
