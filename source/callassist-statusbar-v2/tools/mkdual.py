#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
mkdual.py —— 给设置面板 bundle 的每个 plist 补一份镜像格式。

背景：Preferences 框架里 PSListController 读 bundle plist 有两种可能格式：
  A) items + cell / label / key / defaults   ← 原版电话助手用的（本工程主格式）
  B) PreferenceSpecifiers + Type / Title / Key ← Settings.bundle 用的

两者到底走哪条，随 iOS/越狱环境而异。为了不再出现「点进去只有一个开关」，
这里对每个 plist 做【双写】：保留原有 items，同时生成等价的 PreferenceSpecifiers。
无论框架读哪个键，都能拿到完整内容。

用法： mkdual.py <bundle_dir>
"""

import os
import plistlib
import sys

# detail 类名 -> 子页 plist 名（PSChildPaneSpecifier 的 File 需要）
DETAIL_TO_FILE = {
    "CACStatusBarTimers":  "CACStatusBarTimers",
    "CACStatusBarBattery": "CACStatusBarBattery",
    "CACStatusBarIcon":    "CACStatusBarIcon",
    "CACStatusBarCommon":  "CACStatusBarCommon",
}


def mirror_group(it):
    out = {"Type": "PSGroupSpecifier"}
    if it.get("label"):
        out["Title"] = it["label"]
    if it.get("footerText"):
        out["FooterText"] = it["footerText"]
    # ★ v0.9.66：把折叠分组的标记透传到镜像，方便读 PreferenceSpecifiers 的环境也能折叠
    if it.get("collapsible"):
        out["collapsible"] = True
    if it.get("collapsed"):
        out["collapsed"] = True
    return out


def mirror_switch(it):
    out = {
        "Type": "PSToggleSwitchSpecifier",
        "Title": it.get("label", ""),
        "Key": it.get("key", ""),
        "DefaultValue": bool(it.get("default", 0)),
    }
    return out


def mirror_text(it):
    out = {
        "Type": "PSTextFieldSpecifier",
        "Title": it.get("label", ""),
        "Key": it.get("key", ""),
        "DefaultValue": str(it.get("default", "")),
        "KeyboardType": "Default",
    }
    ph = it.get("placeholder")
    if ph:
        out["Placeholder"] = ph
    return out


def mirror_segment(it):
    values = it.get("validValues") or []
    titles = it.get("validTitles") or []
    out = {
        "Type": "PSMultiValueSpecifier",
        "Title": it.get("label", ""),
        "Key": it.get("key", ""),
        "Values": [str(v) for v in values],
        "Titles": [str(t) for t in titles],
        "DefaultValue": str(it.get("default", values[0] if values else "")),
        # ★ v0.9.77：**两套键名都要写**。
        #   v0.9.75 只透传了 cellClass，却没写 validTitles/validValues ——
        #   框架一旦走 PreferenceSpecifiers 这条路径，就会用我们自己的 cell 类，
        #   而我们的 cell 只认 validTitles → 一个子视图都建不出来 → **整行白屏**。
        #   （用户反馈：「天气模板库是白屏啥也没有」；同批的「格式一~十六」也会中招。）
        #   现在镜像里 Titles / validTitles 并存，走哪条路都能正常渲染。
        "validTitles": [str(t) for t in titles],
        "validValues": list(values),
    }
    # ★ v0.9.75：自定义 cell 类与附带的展示数据也要透传 ——
    #   否则框架一旦走 PreferenceSpecifiers 这条路径，模板库就会退化成普通多选列表，
    #   用户看到的就是「怎么还是原来那几个」。
    if it.get("cellClass"):
        out["cellClass"] = it["cellClass"]
    if it.get("validSubtitles"):
        out["validSubtitles"] = [str(t) for t in it["validSubtitles"]]
    if it.get("gridPerRow"):
        out["gridPerRow"] = int(it["gridPerRow"])
    return out


def mirror_link(it):
    detail = it.get("detail", "")
    fname = DETAIL_TO_FILE.get(detail, detail)
    return {
        "Type": "PSChildPaneSpecifier",
        "Title": it.get("label", ""),
        "File": fname,
    }


def mirror_slider(it):
    out = {
        "Type": "PSSliderSpecifier",
        "Key": it.get("key", ""),
        "DefaultValue": float(it.get("default", 0)),
        "MinimumValue": float(it.get("min", 0)),
        "MaximumValue": float(it.get("max", 1)),
    }
    # ★ v0.9.57：补 Title。老实现漏了标题 —— 一旦框架走的是 PreferenceSpecifiers
    #   这条路径，用户看到的就是一个**没有名字的滑块**，根本不知道在调什么。
    if it.get("label"):
        out["Title"] = it["label"]
    return out


def mirror_button(it):
    """PSButtonCell：镜像成带 Action 的按钮（items 走不通时的降级）"""
    out = {
        "Type": "PSButtonCell",
        "Title": it.get("label", ""),
    }
    if it.get("action"):
        out["Action"] = it["action"]
    return out


MIRRORS = {
    "PSGroupCell": mirror_group,
    "PSSwitchCell": mirror_switch,
    "PSEditTextCell": mirror_text,
    "PSTextFieldCell": mirror_text,
    "PSSegmentCell": mirror_segment,
    "PSSliderCell": mirror_slider,
    "PSLinkCell": mirror_link,
    "PSButtonCell": mirror_button,
}


def mirror_editor(it):
    """多行格式串编辑框：镜像成普通文本输入即可（items 走不通时的降级）"""
    out = mirror_text(it)
    out["Title"] = it.get("label") or "格式串"
    out["DefaultValue"] = str(it.get("default", ""))
    return out


def convert(path):
    with open(path, "rb") as f:
        d = plistlib.load(f)

    if not isinstance(d, dict) or "items" not in d:
        return "skip（没有 items）"

    specs = []
    unknown = set()

    # ★ v0.9.77：镜像条目**同时保留 items 那套键名**（key / default / label /
    #   validTitles…）。原因：自定义 cell 是我们自己写的，读的是 items 键名；
    #   框架走 PreferenceSpecifiers 这条路时，只给 Title/Key/DefaultValue 的话
    #   「类实例化成功、数据一个都读不到」—— 表现就是整行纯白（天气模板库那次）。
    #   两套键并存没有任何副作用：PSSpecifier 只是一个属性字典，多出来的键没人读。
    LEGACY = ("key", "default", "label", "subtitle", "defaults", "PostNotification",
              "validTitles", "validValues", "validSubtitles", "gridPerRow",
              "cellClass", "placeholder", "height",
              # ★ v0.9.144：CACIconCell 自定义字段必须透传到镜像，否则两个主开关
              #   （启用插件 / 拨号键盘增强）在走 PreferenceSpecifiers 的环境里
              #   退化成无图标的普通开关，cacSwitch/cacTint/cacIcon 全丢。
              "cacIcon", "cacSwitch", "cacTint",
              # ★ v0.9.100：多选段（CACSegmentCell 多选模式）的开关位必须透传到镜像，
              #   否则走 PreferenceSpecifiers 这条路时多选会退化成单选。
              "multi",
              # ★ v0.9.96：滑块的上下限 / 步长也要透传 —— 我们自己的 CACSliderCell 读的是
              #   小写 min/max/stepValue，镜像里只有 MinimumValue 的话滑块会退化成 0…1。
              "min", "max", "stepValue", "showInt", "showValue")

    def emit(it, spec):
        if isinstance(spec, dict):
            for k in LEGACY:
                if k in it and k not in spec:
                    spec[k] = it[k]
        specs.append(spec)

    for it in d["items"]:
        cell = it.get("cell")
        if cell is None and it.get("cellClass") == "CACEditorCell":
            emit(it, mirror_editor(it))
            continue
        fn = MIRRORS.get(cell)
        if fn is None:
            unknown.add(str(cell))
            continue
        emit(it, fn(it))

    d["PreferenceSpecifiers"] = specs
    if d.get("title"):
        d["Title"] = d["title"]

    with open(path, "wb") as f:
        plistlib.dump(d, f)

    extra = ("  未映射cell=%s" % sorted(unknown)) if unknown else ""
    return "items=%d -> PreferenceSpecifiers=%d%s" % (len(d["items"]), len(specs), extra)


def main():
    if len(sys.argv) != 2:
        print("用法: mkdual.py <bundle_dir>")
        return 1
    bundle = sys.argv[1]
    for name in sorted(os.listdir(bundle)):
        if not name.endswith(".plist"):
            continue
        p = os.path.join(bundle, name)
        try:
            print("  %-30s %s" % (name, convert(p)))
        except Exception as e:
            print("  %-30s ERROR: %s" % (name, e))
            return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
