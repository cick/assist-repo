#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把反编译结果按类拆分，方便逐类阅读/翻译"""
import io, os, re, sys, collections

src = sys.argv[1]
outdir = sys.argv[2]
os.makedirs(outdir, exist_ok=True)

text = io.open(src, encoding='utf-8', errors='replace').read()
blocks = re.split(r'(?m)^/\* ==== FUNC 0x([0-9a-f]+) (\S+) ==== \*/$', text)
# blocks: [head, addr, name, body, addr, name, body, ...]
groups = collections.OrderedDict()
for i in range(1, len(blocks), 3):
    addr, name, body = blocks[i], blocks[i+1], blocks[i+2]
    m = re.match(r'^[-+]?_([A-Za-z0-9]+?)_', name)
    cls = m.group(1) if m else 'C_Functions'
    groups.setdefault(cls, []).append((addr, name, body))

for cls, items in groups.items():
    L = ['//', '//  %s —— 反编译伪代码（Ghidra）' % cls, '//  仅作翻译参考，不是可编译源码', '//', '']
    for addr, name, body in items:
        L.append('/* ---- 0x%s  %s ---- */' % (addr, name))
        L.append(body.strip())
        L.append('')
    io.open(os.path.join(outdir, cls + '.c'), 'w', encoding='utf-8').write('\n'.join(L))

print('classes:', ', '.join('%s(%d)' % (k, len(v)) for k, v in groups.items()))
