#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""control 静态校验 —— 复刻 dpkg 的段落 / 字段解析规则，提前拦截「装不上的 deb」。

起因（v0.9.18 事故）：
  control 里出现了两个 `Changelog:` 字段头（新日志插在前面，旧日志的标题行没降级成续行），
  dpkg 直接报 `duplicate value for user-defined field 'Changelog'` 拒绝解包，
  设备上的表现是「装不上 + 旧版被卸 → 插件菜单整条消失」。
  dpkg 对每个字段只允许出现一次，历史日志必须作为「行首带空格 / Tab 的续行」挂在前一个字段下。

校验项：
  1) 必填字段齐全（Package / Version / Architecture / Maintainer / Description）
  2) 字段名唯一（重复 = dpkg 硬错误）
  3) 每个非空行要么是字段头 `Name: value`，要么以空格 / Tab 开头
  4) 续行不能出现在首个字段头之前（没有父字段）
  5) 字段头不允许空值
  6) Package 名合法（小写字母 / 数字 / . / + / -）

用法：python3 tools/lintctl.py <control 路径>
退出码：0 = 通过；1 = 有错
"""
import re
import sys

REQUIRED = ["Package", "Version", "Architecture", "Maintainer", "Description"]
# dpkg 认的字段名字符集：可打印 ASCII 去掉空格与冒号
FIELD_RE = re.compile(r"^([!-9;-~]+):[ ]?(.*)$")
PKG_RE = re.compile(r"^[a-z0-9][a-z0-9.+-]*$")
STOP_FIELDS = {"Changelog", "Description"}  # 允许（且常用于）多行续行的字段


def lint(path):
    errors = []
    warnings = []

    with open(path, "rb") as f:
        raw = f.read()

    if b"\r" in raw:
        errors.append("文件含 CR（\\r），dpkg 要求 LF 行尾")
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as e:
        errors.append("不是合法 UTF-8：%s" % e)
        text = raw.decode("utf-8", "replace")

    if not text.endswith("\n"):
        errors.append("文件末尾缺少换行符（最后一行会被 dpkg 吞掉）")

    lines = text.split("\n")
    seen = {}          # 字段名 -> 首次出现行号
    order = []         # 字段名出现顺序
    values = {}        # 字段名 -> 首行值
    cur = None         # 当前字段名
    cur_line = 0
    n_para = 1

    for i, line in enumerate(lines, 1):
        if i == len(lines) and line == "":
            break  # 结尾换行产生的空元素
        if line.strip() == "":
            cur = None
            n_para += 1
            continue

        m = FIELD_RE.match(line)
        if m and not line.startswith((" ", "\t")) and (len(line) > 1 and line[0] not in " \t"):
            name, val = m.group(1), m.group(2)
            low = name.lower()
            if low in seen:
                errors.append(
                    "第 %d 行：字段 `%s` 重复（首次在第 %d 行）\n"
                    "        → dpkg: duplicate value for user-defined field '%s'，会拒绝安装。\n"
                    "        修法：把重复那一行改成「行首带一个空格」的续行（若要留空行分隔段落，"
                    "段落里也不能再写 `%s:`）。" % (i, name, seen[low], name, name)
                )
            else:
                seen[low] = i
                order.append(name)
                values[name] = val
                if val.strip() == "":
                    errors.append("第 %d 行：字段 `%s` 值为空" % (i, name))
            cur, cur_line = name, i
            continue

        if line[0] in " \t":
            if cur is None:
                errors.append(
                    "第 %d 行：续行出现在任何字段头之前（没有父字段）：%r" % (i, line[:40])
                )
            continue

        # 既不是字段头，也不是续行 —— dpkg 会直接报错
        errors.append(
            "第 %d 行：既不是 `字段: 值` 也不是以空格开头的续行：%r\n"
            "        → dpkg 会报 field name 解析错误。" % (i, line[:60])
        )

    for f in REQUIRED:
        if f.lower() not in seen:
            errors.append("缺少必填字段 `%s`" % f)

    pkg = values.get("Package", "")
    if pkg and not PKG_RE.match(pkg):
        errors.append("Package 名不合法（只允许小写字母 / 数字 / . + -）：%r" % pkg)

    if "changelog" not in seen:
        warnings.append("没有 Changelog 字段（包详情页无更新日志分栏）")

    return errors, warnings, len(order), n_para


def main():
    if len(sys.argv) < 2:
        print("用法: python3 tools/lintctl.py <control 路径>")
        return 2
    path = sys.argv[1]
    errors, warnings, nf, np_ = lint(path)

    print("=== control 校验：%s ===" % path)
    print("字段 %d 个 / 段落 %d 个" % (nf, np_))
    for w in warnings:
        print("[warn] %s" % w)
    if errors:
        print("")
        for e in errors:
            print("[ERROR] %s" % e)
        print("")
        print(">>> 校验失败：%d 个错误，dpkg 会拒绝安装，已终止打包。" % len(errors))
        return 1
    print("[ok] 字段唯一、续行合法、必填齐全 —— dpkg 可解析")
    return 0


if __name__ == "__main__":
    sys.exit(main())
