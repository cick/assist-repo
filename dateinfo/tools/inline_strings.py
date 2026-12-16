#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
inline_strings.py —— 把反编译伪代码里的 `&cf_XXX` 换成真实字符串

Ghidra 给 CFString 起的符号名是 mangle 过的，看不出原文。这个脚本按函数切分，
把每个函数体里的 `&cf_XXX` 按出现顺序，与反汇编里该函数引用的 CFString
（按指令地址顺序）一一对应，替换成 @"原文"。

顺序依据：Ghidra 输出语句的顺序与代码顺序一致（已用 populatePowerSourceInto:
逐个核对）。数量不匹配的函数会被标出来，便于人工复核。

用法:
    python3 tools/inline_strings.py <dylib> <输入.c> <输出.c>
"""
import sys
import re
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cfrefs import load_strings, build_refmap

FUNC_RE = re.compile(r'^/\* ==== FUNC 0x([0-9a-f]+) ', re.M)
CF_RE = re.compile(r'&cf_[A-Za-z0-9_]+')


def esc(s):
    return s.replace('\\', '\\\\').replace('"', '\\"')


def main():
    dylib, src, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    strings = load_strings(dylib)
    refs = build_refmap(dylib)

    text = open(src, encoding='utf-8').read()
    marks = [(m.start(), int(m.group(1), 16)) for m in FUNC_RE.finditer(text)]
    marks.append((len(text), None))

    out = []
    prev = 0
    bad = []
    for i in range(len(marks) - 1):
        start, addr = marks[i]
        end = marks[i + 1][0]
        out.append(text[prev:start])
        body = text[start:end]

        nxt = marks[i + 1][1]
        hi = nxt if nxt is not None else addr + 0x2000
        # 只取落在本函数范围内的引用
        vals = [strings.get(t, '') for at, t in sorted(refs.items())
                if addr <= at < hi]

        tokens = CF_RE.findall(body)
        if len(tokens) == len(vals):
            it = iter(vals)
            body = CF_RE.sub(lambda m: '@"%s"' % esc(next(it)), body)
        elif tokens:
            bad.append((addr, len(tokens), len(vals)))

        out.append(body)
        prev = end

    out.append(text[prev:])
    open(dst, 'w', encoding='utf-8').write(''.join(out))

    print('已写出 %s' % dst)
    if bad:
        print('以下函数字符串数量不匹配，需人工核对：')
        for a, n, m in bad:
            print('  0x%x  伪代码 %d 个 / 反汇编 %d 个' % (a, n, m))


if __name__ == '__main__':
    main()
