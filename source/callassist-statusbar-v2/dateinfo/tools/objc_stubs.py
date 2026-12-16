#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
解析 __objc_stubs：每条桩是 adrp/add/br，指向一个 selref。
输出 "stub地址 selector" 映射，并可直接把反编译 C 里的 FUN_xxx 替换成 objc_msgSend$selector。
"""
import io, re, struct, subprocess, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from macho_objc import read_slice, parse_segments, Image

def decode_adrp(w, pc):
    if (w & 0x9F000000) != 0x90000000:
        return None
    rd = w & 0x1F
    immlo = (w >> 29) & 0x3
    immhi = (w >> 5) & 0x7FFFF
    imm = (immhi << 2) | immlo
    if imm & (1 << 20):
        imm -= (1 << 21)
    return rd, (pc & ~0xFFF) + (imm << 12)

def decode_add(w):
    # add Xd, Xn, #imm12  (64-bit, sh=0)
    if (w & 0xFFC00000) == 0x91000000:
        rd = w & 0x1F
        rn = (w >> 5) & 0x1F
        imm = (w >> 10) & 0xFFF
        return rd, rn, imm
    # ldr Xd, [Xn, #imm12*8]  —— 新版 clang 的桩用 ldr 取 selref
    if (w & 0xFFC00000) == 0xF9400000:
        rd = w & 0x1F
        rn = (w >> 5) & 0x1F
        imm = ((w >> 10) & 0xFFF) * 8
        return rd, rn, imm
    return None

def build_map(dylib):
    sd, _ = read_slice(dylib)
    img = Image(sd, parse_segments(sd))
    sect = img.section('__objc_stubs')
    if not sect:
        raise SystemExit('no __objc_stubs')
    out = {}
    base = sect['addr']
    size = sect['size']
    STRIDE = 32          # 每条桩：adrp/ldr/adrp/ldr/br + 填充
    n = size // STRIDE
    for i in range(n):
        a = base + i * STRIDE
        fo = img.foff(a)
        if fo < 0:
            continue
        w0, w1, w2 = struct.unpack('<III', sd[fo:fo+12])
        d = decode_adrp(w0, a)
        if not d:
            continue
        _, page = d
        add = decode_add(w1)
        if not add:
            continue
        _, rn, imm = add
        selref = page + imm
        ptr = img.u64(selref)
        cand = ptr & 0x7FFFFFFFFFF
        if not img.foff(cand):
            cand = ptr & 0xFFFFFFFF
        sel = img.cstr(cand)
        if sel and re.match(r'^[A-Za-z_.][A-Za-z0-9_:]*$', sel):
            out[a] = sel
    return out

def main():
    dylib = sys.argv[1]
    m = build_map(dylib)
    print('stubs=%d' % len(m), file=sys.stderr)
    if len(sys.argv) > 2:
        out = sys.argv[2]
        with io.open(out, 'w', encoding='utf-8') as f:
            for a, s in sorted(m.items()):
                f.write('%x %s\n' % (a, s))
    if len(sys.argv) > 3:
        # 直接替换反编译文本
        src = io.open(sys.argv[3], encoding='utf-8', errors='replace').read()
        for a, s in m.items():
            src = re.sub(r'\bFUN_%08x\b' % a, 'objcMsg_' + s.replace(':', '_'), src)
        io.open(sys.argv[4], 'w', encoding='utf-8').write(src)

if __name__ == '__main__':
    main()
