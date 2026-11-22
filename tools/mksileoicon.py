#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
生成【Sileo / 包管理器列表】用的大图标（复用 mkicon.py 的画法）。

Sileo 列表里的自定义图标来自 control 的 `Icon:` 字段，且**必须是可访问的 URL**
（本地文件路径 / deb 内的图片 Sileo 读不到，会显示默认扳手图标）。
所以这里产出的 icon.png 需要托管到一个 http(s) 地址上，再写进 control。

产出：sileo-web/icon.png（256px，Sileo 列表与详情页头像）+ icon-120.png（120px，备用）

用法：
    /Users/mac/.workbuddy/binaries/python/envs/default/bin/python tools/mksileoicon.py
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import mkicon  # noqa: E402  复用同一套绘图代码，保证与设置里的小图标完全一致


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    proj = os.path.dirname(here)
    out = os.path.join(proj, "sileo-web")
    os.makedirs(out, exist_ok=True)

    jobs = [(256, "icon.png"), (120, "icon-120.png")]
    for px, name in jobs:
        img = mkicon.draw_icon(px)
        p = os.path.join(out, name)
        img.save(p, "PNG", optimize=True)
        print("%4dpx  %s  (%d 字节)" % (px, p, os.path.getsize(p)))

    # 放大预览，方便肉眼确认
    prev = os.path.join(proj, "preview", "Sileo图标_256.png")
    os.makedirs(os.path.dirname(prev), exist_ok=True)
    mkicon.draw_icon(256).save(prev)
    print("预览图 %s" % prev)


if __name__ == "__main__":
    sys.exit(main())
