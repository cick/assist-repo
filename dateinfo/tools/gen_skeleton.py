#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
用 headers/metadata.json 生成 src/*.m 骨架：
- 属性 -> @synthesize
- 非访问器方法 -> 保留真实签名 + TODO 桩
签名复用 macho_objc.method_decl，与头文件完全一致。
"""
import io, json, os, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__))))
from macho_objc import method_decl

meta = json.load(io.open('headers/metadata.json', encoding='utf-8'))

def is_accessor(sel, props):
    if sel == '.cxx_destruct':
        return True
    if sel.startswith('set') and sel.endswith(':') and len(sel) > 4:
        if sel[3].lower() + sel[4:-1] in props:
            return True
    return sel in props

def default_return(ret):
    ret = ret.strip()
    if ret == 'void':
        return None
    if ret == 'BOOL':
        return 'NO'
    if ret in ('int', 'long long', 'NSInteger', 'NSUInteger', 'unsigned int',
               'unsigned long long', 'short', 'char', 'unsigned char'):
        return '0'
    if ret in ('double', 'float', 'CGFloat'):
        return '0.0'
    if ret == 'CGRect':
        return 'CGRectZero'
    if ret == 'CGSize':
        return 'CGSizeZero'
    if ret == 'CGPoint':
        return 'CGPointZero'
    if ret == 'SEL':
        return 'NULL'
    if ret == 'Class':
        return 'Nil'
    if ret in ('char *', 'void *'):
        return 'NULL'
    return 'nil'

os.makedirs('src', exist_ok=True)
names = [c['name'] for c in meta]
with io.open('src/DateInfo.h', 'w', encoding='utf-8') as f:
    f.write('//\n//  DateInfo.h —— 汇总头（由二进制 ObjC 元数据还原）\n//\n\n')
    for n in names:
        f.write('#import "%s.h"\n' % n)

count = 0
for c in meta:
    props = {p['name'] for p in c['props']}
    ivars = {iv['name'] for iv in c['ivars']}
    L = ['//', '//  %s.m' % c['name'], '//  由 DateInfo.dylib 反编译重建', '//', '',
         '#import "%s.h"' % c['name'], '', '@implementation %s' % c['name'], '']
    usable = [p for p in props if '_' + p in ivars]
    if usable:
        L.append('@synthesize ' + ', '.join('%s = _%s' % (p, p) for p in usable) + ';')
        L.append('')
    for m, is_cls in [(x, False) for x in c['imethods']] + [(x, True) for x in c['cmethods']]:
        if is_accessor(m['sel'], props):
            continue
        sig = method_decl(m['sel'], m['types'], is_cls)
        ret = sig.split('(')[1].split(')')[0]
        L.append('#pragma mark - %s' % m['sel'])
        L.append(sig.rstrip(';'))
        L.append('{')
        L.append('    // TODO: 待从反编译结果翻译')
        d = default_return(ret)
        if d is not None:
            L.append('    return %s;' % d)
        L.append('}')
        L.append('')
        count += 1
    L.append('@end')
    io.open('src/%s.m' % c['name'], 'w', encoding='utf-8').write('\n'.join(L) + '\n')

print('生成 %d 个 .m，%d 个待翻译方法' % (len(meta), count))
