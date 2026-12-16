#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
cfrefs.py —— 列出某个函数里引用的 CFString 常量（按指令地址顺序）

Ghidra 反编译出来的伪代码里，字符串常量只剩 `&cf_XXX` 这种标签，
标签名是它自己 mangle 出来的，看不出原文。这里直接反汇编，
把 adrp + add / adrp + ldr 解析成真实地址，再回查 __cfstring 段拿原文。

用法:
    python3 tools/cfrefs.py <dylib> <函数地址十六进制> [结束地址十六进制]
    python3 tools/cfrefs.py <dylib> --list <函数地址> [<函数地址> ...]
"""
import sys
import struct
import subprocess
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from macho_objc import read_slice, parse_segments, Image, decode_ptr


def load_strings(dylib):
    """返回 {cfstring 地址: 原文}"""
    sd, _ = read_slice(dylib)
    img = Image(sd, parse_segments(sd))
    sec = img.section('__cfstring')
    us = img.section('__ustring')
    table = {}
    if not sec:
        return table
    for i in range(sec['size'] // 32):
        a = sec['addr'] + i * 32
        cptr = decode_ptr(img, a + 16)
        ln = img.u64(a + 24)
        if not cptr or ln > 2000:
            continue
        f = img.foff(cptr)
        if f < 0:
            continue
        if us and us['addr'] <= cptr < us['addr'] + us['size']:
            table[a] = sd[f:f + ln * 2].decode('utf-16-le', 'replace')
        else:
            table[a] = sd[f:f + ln].decode('utf-8', 'replace')
    return table


def build_refmap(dylib):
    """扫描整个 __text，返回 {指令地址: cfstring 地址}"""
    sd, _ = read_slice(dylib)
    img = Image(sd, parse_segments(sd))
    cf = img.section('__cfstring')
    text = img.section('__text')
    if not cf or not text:
        return {}
    lo, hi = cf['addr'], cf['addr'] + cf['size']
    base = text['addr']
    fo = img.foff(base)
    n = text['size'] // 4
    words = struct.unpack('<%dI' % n, sd[fo:fo + n * 4])

    def adrp_target(w, pc):
        if (w & 0x9F000000) != 0x90000000:   # 低 5 位是 Rd，不能参与比较
            return None
        immlo = (w >> 29) & 0x3
        immhi = (w >> 5) & 0x7FFFF
        imm = (immhi << 2) | immlo
        if imm & (1 << 20):
            imm -= (1 << 21)
        rd = w & 0x1F
        return rd, (pc & ~0xFFF) + (imm << 12)

    refs = {}
    pending = None   # (rd, page, 指令地址)
    for i in range(n):
        a = base + i * 4
        w = words[i]
        r = adrp_target(w, a)
        if r:
            pending = (r[0], r[1], a)
            continue
        if not pending:
            continue
        rd, page, at = pending
        target = None
        # add xD, xN, #imm12  (64 位)
        if (w & 0xFF800000) == 0x91000000:
            rn = (w >> 5) & 0x1F
            if rn == rd:
                target = page + ((w >> 10) & 0xFFF)
        # ldr xD, [xN, #imm12*8]
        elif (w & 0xFFC00000) == 0xF9400000:
            rn = (w >> 5) & 0x1F
            if rn == rd:
                target = page + ((w >> 10) & 0xFFF) * 8
        if target is not None and lo <= target < hi:
            refs[at] = target
            pending = None
            continue
        # 一条 adrp 后若不是 add/ldr 同寄存器，就丢掉
        pending = None
    return refs


def main():
    dylib = sys.argv[1]
    strings = load_strings(dylib)
    refs = build_refmap(dylib)

    if sys.argv[2] == '--list':
        for s in sys.argv[3:]:
            a = int(s, 16)
            hits = sorted((at, t) for at, t in refs.items() if a <= at < a + 0x2000)
            print('=== 0x%x ===' % a)
            for at, t in hits:
                print('  +0x%-5x 0x%x  %r' % (at - a, t, strings.get(t, '?')))
        return

    start = int(sys.argv[2], 16)
    end = int(sys.argv[3], 16) if len(sys.argv) > 3 else start + 0x2000
    for at, t in sorted((at, t) for at, t in refs.items() if start <= at < end):
        print('+0x%-5x 0x%x  %r' % (at - start, t, strings.get(t, '?')))


if __name__ == '__main__':
    main()
