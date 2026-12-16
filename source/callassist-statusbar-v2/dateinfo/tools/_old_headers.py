#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
从 Mach-O (arm64 slice) 解析 Objective-C 运行时元数据，生成类声明。
不依赖 class-dump：自己解析 segment/section + otool -ov 的结构输出。
"""
import io, os, re, struct, subprocess, sys

def read_fat_slice(path, arch="arm64"):
    data = open(path, "rb").read()
    magic = struct.unpack(">I", data[:4])[0]
    if magic in (0xcafebabe, 0xcafebabf):
        nfat = struct.unpack(">I", data[4:8])[0]
        for i in range(nfat):
            off = 8 + i * 20
            cputype, cpusub, offset, size, align = struct.unpack(">iiIII", data[off:off+20])
            if cputype == 0x0100000c and arch == "arm64":
                return data[offset:offset+size]
        raise SystemExit("no arm64 slice")
    return data

def parse_segments(slice_data):
    magic, cputype, cpusub, filetype, ncmds, sizeofcmds, flags, _ = struct.unpack("<IiiIIIII", slice_data[:32])
    assert magic == 0xfeedfacf, hex(magic)
    off = 32
    segs = []
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack("<II", slice_data[off:off+8])
        if cmd == 0x19:  # LC_SEGMENT_64
            segname = slice_data[off+8:off+24].rstrip(b"\0").decode()
            vmaddr, vmsize, fileoff, filesize = struct.unpack("<QQQQ", slice_data[off+24:off+56])
            nsects = struct.unpack("<I", slice_data[off+64:off+68])[0]
            sects = []
            so = off + 72
            for _s in range(nsects):
                sectname = slice_data[so:so+16].rstrip(b"\0").decode()
                sg = slice_data[so+16:so+32].rstrip(b"\0").decode()
                addr, size = struct.unpack("<QQ", slice_data[so+32:so+48])
                offset, align, reloff, nreloc, sflags = struct.unpack("<IIIII", slice_data[so+48:so+68])
                sects.append(dict(sect=sectname, seg=sg, addr=addr, size=size, offset=offset))
                so += 80
            segs.append(dict(name=segname, vmaddr=vmaddr, vmsize=vmsize, fileoff=fileoff,
                             filesize=filesize, sects=sects))
        off += cmdsize
    return segs

def mk_reader(slice_data, segs):
    def cstr(vmaddr):
        for s in segs:
            if s["vmaddr"] <= vmaddr < s["vmaddr"] + s["vmsize"]:
                fo = s["fileoff"] + (vmaddr - s["vmaddr"])
                end = slice_data.find(b"\0", fo)
                if end < 0:
                    return ""
                return slice_data[fo:end].decode("utf-8", "replace")
        return ""
    return cstr

# ---------------- 类型编码 -> ObjC 声明 ----------------
SIMPLE = {
    'c': 'char', 'C': 'unsigned char', 's': 'short', 'S': 'unsigned short',
    'i': 'int', 'I': 'unsigned int', 'l': 'long', 'L': 'unsigned long',
    'q': 'long long', 'Q': 'unsigned long long', 'f': 'float', 'd': 'double',
    'B': 'BOOL', 'v': 'void', '*': 'char *', '#': 'Class', ':': 'SEL',
    '?': 'void *', '%': 'NXAtom', 'D': 'long double',
}

def skip_qualifiers(t, i):
    while i < len(t) and t[i] in 'rnNoORVA':
        i += 1
    return i

def parse_type(t, i):
    """返回 (decl, next_index)"""
    i = skip_qualifiers(t, i)
    if i >= len(t):
        return ('id', i)
    c = t[i]
    if c in SIMPLE:
        return (SIMPLE[c], i + 1)
    if c == '@':
        i += 1
        if i < len(t) and t[i] == '"':
            j = t.index('"', i + 1)
            name = t[i+1:j]
            i = j + 1
            if i < len(t) and t[i] == '<':   # 协议限定
                j2 = t.index('>', i)
                protos = t[i+1:j2].replace('><', ', ')
                i = j2 + 1
                return ('id<%s>' % protos, i)
            return (name + ' *', i)
        if i < len(t) and t[i] == '?':
            return ('id /*block*/', i + 1)
        if i < len(t) and t[i] == '<':
            j2 = t.index('>', i)
            protos = t[i+1:j2].replace('><', ', ')
            return ('id<%s>' % protos, j2 + 1)
        return ('id', i)
    if c == '^':
        inner, i = parse_type(t, i + 1)
        return (inner + ' *', i)
    if c == '{':
        j = i + 1
        name = ''
        while j < len(t) and t[j] not in '=}':
            name += t[j]; j += 1
        depth = 1
        k = j
        while k < len(t) and depth:
            if t[k] == '{': depth += 1
            elif t[k] == '}': depth -= 1
            k += 1
        if name:
            return ('struct ' + name, k)
        return ('struct /*anon*/', k)
    if c == '[':
        j = t.index(']', i)
        n = t[i+1:j]
        inner, k = parse_type(t, j + 1)
        return ('%s[%s]' % (inner, n), k)
    if c == '(':
        j = t.index(')', i)
        return ('union /*anon*/', j + 1)
    if c == 'b':
        j = i + 1
        while j < len(t) and t[j].isdigit():
            j += 1
        return ('unsigned int /*bitfield*/', j)
    return ('id', i + 1)

def split_types(t):
    """把 'v32@0:8@16@24' 拆成 [(type, offset)]"""
    out = []
    i = 0
    while i < len(t):
        decl, ni = parse_type(t, i)
        num = ''
        j = ni
        while j < len(t) and (t[j].isdigit() or t[j] == '-'):
            num += t[j]; j += 1
        out.append((decl, int(num) if num not in ('', '-') else -1))
        i = j
    return out

def method_decl(sel, types):
    parts = split_types(types)
    if not parts:
        return '- (void)%s;' % sel
    ret = parts[0][0]
    args = parts[2:] if len(parts) >= 2 else []   # 跳过 self/_cmd
    selparts = sel.split(':')
    if ':' not in sel:
        return '- (%s)%s;' % (ret, sel)
    pieces = []
    for idx, sp in enumerate(selparts[:-1]):
        argname = 'arg%d' % (idx + 1)
        at = args[idx][0] if idx < len(args) else 'id'
        pieces.append('%s:(%s)%s' % (sp, at, argname))
    return '- (%s)%s;' % (ret, ' '.join(pieces))

# ---------------- 解析 otool -ov 文本 ----------------
RE_CLASS = re.compile(r'^[0-9a-f]{16} 0x[0-9a-f]+ _OBJC_CLASS_\$_(\S+)\s*$')
RE_METHOD_NAME = re.compile(r'^\s+name\s+0x[0-9a-f]+ \((0x[0-9a-f]+)\)')
RE_TYPES = re.compile(r'^\s+types\s+0x[0-9a-f]+ \(0x[0-9a-f]+\) (\S+)')
RE_IVAR_NAME = re.compile(r'^\s+name\s+0x[0-9a-f]+ (\S+)')
RE_IVAR_TYPE = re.compile(r'^\s+type\s+0x[0-9a-f]+ (\S+)')
RE_PROP_NAME = re.compile(r'^\s+name\s+0x[0-9a-f]+ (\S+)')
RE_PROP_ATTR = re.compile(r'^\s+attributes\s+0x[0-9a-f]+ (\S+)')

def parse_otool(text, cstr):
    classes = []
    cur = None
    state = None          # methods | ivars | props | none
    in_meta = False
    pend_method = None
    for line in text.splitlines():
        m = RE_CLASS.match(line)
        if m:
            cur = dict(name=m.group(1), superclass='NSObject', ivars=[], props=[],
                       imethods=[], cmethods=[], protocols=[])
            classes.append(cur)
            state = None; in_meta = False; pend_method = None
            continue
        if cur is None:
            continue
        s = line.strip()
        if s == 'Meta Class':
            in_meta = True; state = None; continue
        if s.startswith('superclass'):
            mm = re.search(r'_OBJC_(?:META)?CLASS_\$_(\S+)', s)
            if mm and not in_meta:
                cur['superclass'] = mm.group(1)
            continue
        if s.startswith('baseMethods'):
            state = 'methods'; continue
        if s.startswith('baseProtocols'):
            state = None; continue
        if s.startswith('ivars'):
            state = 'ivars'; continue
        if s.startswith('baseProperties'):
            state = 'props'; continue
        if s.startswith('weakIvarLayout') or s.startswith('layout map'):
            state = None; continue

        if state == 'methods':
            if s.startswith('name'):
                mm = RE_METHOD_NAME.match(line)
                pend_method = dict(sel=cstr(int(mm.group(1), 16)) if mm else '?', types='')
            elif s.startswith('types') and pend_method is not None:
                mm = RE_TYPES.match(line)
                pend_method['types'] = mm.group(1) if mm else ''
            elif s.startswith('imp') and pend_method is not None:
                (cur['cmethods'] if in_meta else cur['imethods']).append(pend_method)
                pend_method = None
        elif state == 'ivars':
            if s.startswith('name'):
                mm = RE_IVAR_NAME.match(line)
                cur['_pend_ivar'] = dict(name=mm.group(1) if mm else '?', type='id')
            elif s.startswith('type') and cur.get('_pend_ivar') is not None:
                mm = RE_IVAR_TYPE.match(line)
                if mm:
                    cur['_pend_ivar']['type'] = mm.group(1)
                cur['ivars'].append(cur['_pend_ivar'])
                cur['_pend_ivar'] = None
        elif state == 'props':
            if s.startswith('name'):
                mm = RE_PROP_NAME.match(line)
                cur['_pend_prop'] = dict(name=mm.group(1) if mm else '?', attr='')
            elif s.startswith('attributes') and cur.get('_pend_prop') is not None:
                mm = RE_PROP_ATTR.match(line)
                if mm:
                    cur['_pend_prop']['attr'] = mm.group(1)
                cur['props'].append(cur['_pend_prop'])
                cur['_pend_prop'] = None
    return classes

def prop_decl(p):
    attr = p['attr']
    type_ = 'id'
    mm = re.search(r'T(@?"[^"]*"|[^,]+)', attr)
    if mm:
        t = mm.group(1)
        if t.startswith('@"'):
            type_ = t[2:-1] + ' *'
        elif t == '@?':
            type_ = 'id /*block*/'
        elif t.startswith('@'):
            type_ = 'id'
        else:
            type_ = SIMPLE.get(t, t)
    attrs = []
    if 'R' in attr.split(',')[0]: attrs.append('readonly')
    if 'C' in attr: attrs.append('copy')
    if '&' in attr: attrs.append('strong')
    if 'W' in attr: attrs.append('weak')
    if 'N' in attr: attrs.append('nonatomic')
    if 'G' in attr:
        mm = re.search(r'G([A-Za-z0-9_]+)', attr)
        if mm: attrs.append('getter=' + mm.group(1))
    return '@property (%s) %s %s;' % (', '.join(attrs), type_, p['name'])

def main():
    dylib = sys.argv[1]
    outdir = sys.argv[2]
    slice_data = read_fat_slice(dylib)
    segs = parse_segments(slice_data)
    cstr = mk_reader(slice_data, segs)
    text = subprocess.run(['otool', '-arch', 'arm64', '-ov', dylib],
                          capture_output=True, text=True).stdout
    # 只解析 __objc_classlist 段，后面 classrefs/selrefs 里是外部引用，不是本库的类
    cut = text.find('__objc_classrefs')
    if cut > 0:
        text = text[:cut]
    classes = parse_otool(text, cstr)
    os.makedirs(outdir, exist_ok=True)
    total = 0
    for c in classes:
        lines = []
        lines.append('// 由二进制 ObjC 元数据还原：%s' % c['name'])
        lines.append('#import <UIKit/UIKit.h>')
        lines.append('#import <Foundation/Foundation.h>')
        lines.append('')
        lines.append('@interface %s : %s' % (c['name'], c['superclass']))
        if c['ivars']:
            lines.append('{')
            for iv in c['ivars']:
                lines.append('    %s %s;' % (iv['type'], iv['name']))
            lines.append('}')
        for p in c['props']:
            lines.append(prop_decl(p))
        if c['props'] and (c['imethods'] or c['cmethods']):
            lines.append('')
        for m in c['imethods']:
            lines.append(method_decl(m['sel'], m['types']))
        if c['cmethods']:
            lines.append('')
            for m in c['cmethods']:
                lines.append('+' + method_decl(m['sel'], m['types'])[1:])
        lines.append('@end')
        total += len(c['imethods']) + len(c['cmethods'])
        with io.open(os.path.join(outdir, c['name'] + '.h'), 'w', encoding='utf-8') as f:
            f.write('\n'.join(lines) + '\n')
    print('classes=%d methods=%d -> %s' % (len(classes), total, outdir))
    for c in classes:
        print('  %-26s : %-22s im=%-3d cm=%-3d iv=%-2d pr=%d' %
              (c['name'], c['superclass'], len(c['imethods']), len(c['cmethods']),
               len(c['ivars']), len(c['props'])))

if __name__ == '__main__':
    main()
