#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
生成设置面板入口图标（29pt 标准尺寸，@2x=58 / @3x=87）。

原版电话助手的做法是：入口 plist 里写
    <key>icon</key><string>CallAssistIcon@3x.png</string>
并把 CallAssistIcon@2x.png / @3x.png **放在 PreferenceBundle 里**。
本脚本照抄这个约定，产出同名规格的 AssitTimeBarIcon@2x/@3x.png。

画法：8 倍超采样 + LANCZOS 缩小（小尺寸图放大看也干净）。
图案：蓝色→靛紫渐变圆角方块 + 白色时钟（表盘 + 时针分针）+ 右上角一点青色高光。

用法：
    /Users/mac/.workbuddy/binaries/python/envs/default/bin/python tools/mkicon.py
"""

import os
import sys

from PIL import Image, ImageDraw

SS = 8                       # 超采样倍数
PT = 29                      # 图标点数（iOS 设置列表标准）
OUT_NAMES = {(2, 58), (3, 87)}

# 渐变端点（上 → 下）
TOP = (10, 132, 255)         # #0A84FF  iOS 蓝
MID = (94, 92, 230)          # #5E5CE6  iOS 靛
BOT = (124, 58, 237)         # #7C3AED  紫


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def gradient(size):
    img = Image.new("RGB", (1, size))
    px = img.load()
    for y in range(size):
        t = y / max(1, size - 1)
        px[0, y] = lerp(TOP, MID, t / 0.55) if t < 0.55 else lerp(MID, BOT, (t - 0.55) / 0.45)
    return img.resize((size, size), Image.BILINEAR)


def squircle_mask(size):
    m = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(m)
    r = int(size * 0.235)                       # iOS 图标圆角比例
    d.rounded_rectangle([0, 0, size - 1, size - 1], radius=r, fill=255)
    return m


def draw_icon(size):
    S = size * SS

    # ① 底：渐变，再过一层**柔和**的顶部高光（线性淡出，没有硬边）
    base = gradient(S).convert("RGBA")
    hl = Image.new("L", (1, S))
    hp = hl.load()
    for y in range(S):
        t = y / (S * 0.46)
        hp[0, y] = 0 if t >= 1.0 else int(round(72 * (1.0 - t) ** 1.5))
    white = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    white.putalpha(hl.resize((S, S), Image.BILINEAR))
    base = Image.alpha_composite(base, white)

    # ② 圆角裁剪（alpha 完全交给 squircle 遮罩）
    base.putalpha(squircle_mask(S))
    d = ImageDraw.Draw(base)

    # ③ 时钟表盘：白色圆环
    cx, cy = S * 0.500, S * 0.520
    R = S * 0.295
    ring = S * 0.070
    d.ellipse([cx - R, cy - R, cx + R, cy + R],
              outline=(255, 255, 255, 255), width=int(round(ring)))

    # ④ 指针：经典 10:10 —— 时针偏左上（短而细）、分针偏右上（长），圆头
    piv = (cx, cy)
    import math

    def hand(deg, length, w):
        a = math.radians(deg)
        dx, dy = math.sin(a), -math.cos(a)
        tip = (cx + dx * R * length, cy + dy * R * length)
        d.line([piv, tip], fill=(255, 255, 255, 255), width=int(round(w)))
        r = w * 0.5
        d.ellipse([tip[0] - r, tip[1] - r, tip[0] + r, tip[1] + r],
                  fill=(255, 255, 255, 255))

    hand(0.0,   0.70, S * 0.058)     # 分针 → 12 点方向（长）
    hand(90.0,  0.40, S * 0.045)     # 时针 → 3 点方向（短，与分针垂直，29pt 下最好认）

    r = S * 0.036
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 255, 255, 255))

    # ⑤ 右上角一点青色高光（呼应状态栏时间的青色）
    hr = S * 0.050
    d.ellipse([S * 0.800 - hr, S * 0.175 - hr, S * 0.800 + hr, S * 0.175 + hr],
              fill=(0, 229, 255, 240))

    return base.resize((size, size), Image.LANCZOS)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    proj = os.path.dirname(here)
    outs = [
        os.path.join(proj, "prefs", "Resources"),                       # → CACPrefs.bundle
        os.path.join(proj, "layout", "Library", "PreferenceLoader", "Preferences"),
    ]
    for o in outs:
        os.makedirs(o, exist_ok=True)

    for scale, px in sorted(OUT_NAMES):
        img = draw_icon(px)
        for o in outs:
            p = os.path.join(o, "AssitTimeBarIcon@%dx.png" % scale)
            img.save(p, "PNG", optimize=True)
            print("%-6s %3dpx  %s (%d 字节)" % ("@%dx" % scale, px, p, os.path.getsize(p)))

    # 顺手看一眼放大图（4x 最近邻），方便肉眼确认
    preview = os.path.join(proj, "preview", "入口图标_3x放大.png")
    os.makedirs(os.path.dirname(preview), exist_ok=True)
    draw_icon(87).resize((87 * 4, 87 * 4), Image.NEAREST).save(preview)
    print("预览图 %s" % preview)


if __name__ == "__main__":
    sys.exit(main())
