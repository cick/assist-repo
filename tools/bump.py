#!/usr/bin/env python3
"""统一升版本号。用法: python3 tools/bump.py 0.9.113

背景（事故）：
  以前每次发版要手工改 control / prefs/Resources/Info.plist / tools/pack.sh 三处，
  漏改 prefs 的 CFBundleShortVersionString 就会出现
  「手机上设置面板显示 0.9.107、实际 dpkg -l 是 0.9.112」这种对不上的情况。

现在：
  · dylib 里的版本号由 Makefile 从 control 读出来编译期注入（-DCAC_VERSION）
  · pack.sh 的 VERSION 也从 control 读
  · 所以只剩 prefs 的 Info.plist 需要同步，本脚本负责它
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    if len(sys.argv) != 2:
        print("用法: python3 tools/bump.py <版本号，如 0.9.113>")
        return 1
    ver = sys.argv[1].strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+", ver):
        print(f"✗ 版本号格式不对: {ver}（要 x.y.z）")
        return 1

    # 1) control
    ctl = ROOT / "control"
    s = ctl.read_text(encoding="utf-8")
    s2, n = re.subn(r"(?m)^Version:\s*\S+\s*$", f"Version: {ver}", s)
    assert n == 1, f"control 里 Version 行命中 {n} 次"
    ctl.write_text(s2, encoding="utf-8")
    print(f"control                -> {ver}")

    # 2) prefs Info.plist：ShortVersion 跟着走，BundleVersion 自增
    info = ROOT / "prefs/Resources/Info.plist"
    s = info.read_text(encoding="utf-8")

    s, n1 = re.subn(
        r"(<key>CFBundleShortVersionString</key>\s*<string>)[^<]*(</string>)",
        lambda m: m.group(1) + ver + m.group(2),
        s,
    )
    assert n1 == 1, f"Info.plist ShortVersion 命中 {n1} 次"

    build = "?"
    m = re.search(r"<key>CFBundleVersion</key>\s*<string>(\d+)</string>", s)
    if m:
        build = str(int(m.group(1)) + 1)
        s = s[: m.start(1)] + build + s[m.end(1):]

    info.write_text(s, encoding="utf-8")
    print(f"prefs/Info.plist       -> {ver} (build {build})")

    print("\n提示: dylib 与 pack.sh 的版本号都是从 control 自动读的，不需要再改。")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
