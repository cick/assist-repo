#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
linticon.py —— 图标定义表（CACIconHub.h）与设置面板（CACStatusBarIcon.plist）的一致性检查。

★ 为什么必须要有它
  「这个图标默认开还是关」这件事同时写在两个地方：
    · src/CACIconHub.h             —— 代码判定用的 defaultOn
    · prefs/Resources/CACStatusBarIcon.plist —— 面板上那个开关的 default
  两边一旦不一致，就会出现最让人困惑的一类 bug：
    **面板上显示「关」，代码却按「开」处理（或反过来）** ——
  用户看到的现象就是「开关状态和图标对不上」，而编译期毫无提示。
  v0.9.20 之前 `cacSystemIconAllowed:` 里写死的是 `def:YES`，面板里却有
  `default=false`（音量 / 区分专注），就是这类漂移。

用法：
    python3 tools/linticon.py                 # 自动定位工程根
    python3 tools/linticon.py <工程根目录>

退出码：0 = 一致；1 = 有不一致（打包脚本会据此中止）。
"""

import os
import re
import sys
import plistlib

HUB_REL = "src/CACIconHub.h"
PLIST_REL = "prefs/Resources/CACStatusBarIcon.plist"


def find_root(argv):
    if len(argv) > 1:
        return os.path.abspath(argv[1])
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.dirname(here)


def split_fields(row):
    """把 `"a", "b", NULL, 0x123456, "c", "d", "e,f", YES` 切成字段列表（尊重引号）。"""
    out, buf, in_str, esc = [], "", False, False
    for ch in row:
        if in_str:
            if esc:
                buf += ch
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            else:
                buf += ch
        else:
            if ch == '"':
                in_str = True
            elif ch == ",":
                out.append(buf.strip())
                buf = ""
            else:
                buf += ch
    if buf.strip():
        out.append(buf.strip())
    return out


def parse_hub(path):
    """抽出定义表里的每一行 → dict(ident, hideKey, showKey, asset, mode, defaultOn, symbol)

    列顺序（v0.9.21 起共 10 列，symbol 追加在**最后**；v0.9.22 再追加第 11 列 small，
    只能往末尾加、中间插列会让所有老列号串位）：
        ident, hideKey, showKey, asset, color, entryKey, mode, kws, defaultOn, symbol, small
    （本校验只用到 defaultOn(8) / symbol(9)；small(10) 是代码内部概念，无面板默认值可比对）
    """
    src = open(path, encoding="utf-8").read()
    m = re.search(r"kDefs\[\]\s*=\s*\{(.*?)\n\s*\};", src, re.S)
    if not m:
        raise SystemExit("linticon: 在 %s 里找不到定义表 kDefs[]" % path)

    rows = []
    for raw in m.group(1).splitlines():
        line = raw.strip()
        if not line.startswith("{"):
            continue
        body = line.rstrip(",").rstrip()
        if body.startswith("{"):
            body = body[1:]
        if body.endswith("}"):
            body = body[:-1]
        if not body.strip() or body.strip().upper().startswith("NULL"):
            continue                      # 哨兵行
        f = split_fields(body)
        if len(f) < 10:
            raise SystemExit(
                "linticon: 定义表这行字段不足 10 个（最后两列是 defaultOn, symbol）: %s" % line)
        rows.append(dict(
            ident=f[0], hideKey=f[1], showKey=f[2], asset=f[3], mode=f[6],
            defaultOn=(f[8].upper() == "YES"), symbol=f[9],
        ))
    return rows


def main(argv):
    root = find_root(argv)
    hub_path = os.path.join(root, HUB_REL)
    plist_path = os.path.join(root, PLIST_REL)

    for p in (hub_path, plist_path):
        if not os.path.isfile(p):
            raise SystemExit("linticon: 找不到 %s" % p)

    rows = parse_hub(hub_path)
    d = plistlib.load(open(plist_path, "rb"))
    items = d.get("items") or d.get("PreferenceSpecifiers") or []
    by_key = {}
    for it in items:
        k = it.get("key") or it.get("Key")
        if k:
            by_key[k] = it

    problems, checked = [], 0

    for r in rows:
        ident = r["ident"]
        # ① 程序化图标（无素材）必须 mode 为 battery / temp，反之亦然
        is_proc = r["mode"] in ("battery", "temp")
        if is_proc and r["asset"] != "NULL":
            problems.append("%s：程序化图标（mode=%s）不该有素材文件" % (ident, r["mode"]))
        if (not is_proc) and r["asset"] == "NULL":
            problems.append("%s：非程序化图标却 asset=NULL —— 永远画不出图" % ident)

        # ①-b ★ v0.9.21：SF Symbol 兜底列
        #   走素材的图标**必须**有兜底 —— 主题目录在设备上可能整个不存在
        #   （rootless 路径写错就是这样），没有兜底时「开关打开 = 静默空白」，
        #   用户只会认为功能坏了（本轮反馈的正是这个）。
        if is_proc and r["symbol"] != "NULL":
            problems.append("%s：程序化图标（代码画的）不该配 SF Symbol 兜底" % ident)
        if (not is_proc) and r["symbol"] == "NULL":
            problems.append("%s：没有 SF Symbol 兜底 —— 素材一旦加载不到就成了「开关失灵」" % ident)

        # ② showKey 必须能在面板里找到，且默认值两边一致
        show = r["showKey"]
        if show == "NULL":
            problems.append("%s：showKey 为 NULL（只藏不画的条目不该进图标条定义表）" % ident)
            continue
        it = by_key.get(show)
        if it is None:
            problems.append("%s：面板里找不到开关 %s" % (ident, show))
            continue
        panel_default = bool(it.get("default", it.get("DefaultValue", False)))
        checked += 1
        if panel_default != r["defaultOn"]:
            problems.append(
                "%s：默认值不一致 —— 定义表 defaultOn=%s，面板 %s default=%s"
                % (ident, "YES" if r["defaultOn"] else "NO", show, panel_default))

        # ③ hideKey 必须在面板里存在，且默认必须是关（默认藏图标是最招骂的行为）
        hide = r["hideKey"]
        if hide != "NULL":
            hit = by_key.get(hide)
            if hit is None:
                problems.append("%s：面板里找不到「隐藏」开关 %s" % (ident, hide))
            elif bool(hit.get("default", hit.get("DefaultValue", False))):
                problems.append("%s：「隐藏」开关 %s 默认值应为 false（默认藏图标会让人以为功能坏了）"
                                % (ident, hide))

    print("linticon: 共 %d 条定义、核对 %d 个 showKey" % (len(rows), checked))
    if problems:
        print("linticon: ✗ 发现 %d 处不一致：" % len(problems))
        for p in problems:
            print("   - %s" % p)
        return 1
    print("linticon: ✓ 定义表与面板默认值完全一致")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
