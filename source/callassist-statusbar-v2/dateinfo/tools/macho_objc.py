#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
从 Mach-O (arm64 slice) 还原 Objective-C 元数据。
- 自行解析 segment/section 表，vmaddr -> file offset
- 解析 relative method list（名字经 __objc_selrefs 间接引用，需解 chained fixup）
- 输出 headers/*.h 与 headers/metadata.json（含每个方法的 IMP 地址，供反编译对齐）
"""
import io, os, re, struct, subprocess, sys, json

# ---------------- Mach-O ----------------
def read_slice(path, arch="arm64"):
    data = open(path, "rb").read()
    magic = struct.unpack(">I", data[:4])[0]
    if magic in (0xcafebabe, 0xcafebabf):
        nfat = struct.unpack(">I", data[4:8])[0]
        for i in range(nfat):
            off = 8 + i * 20
            cputype, cpusub, offset, size, align = struct.unpack(">iiIII", data[off:off+20])
            if cputype == 0x0100000c and arch == "arm64":
                return data[offset:offset+size], offset
        raise SystemExit("no arm64 slice")
    return data, 0

def parse_segments(s):
    magic, cputype, cpusub, filetype, ncmds, sizeofcmds, flags, _ = struct.unpack("<IiiIIIII", s[:32])
    assert magic == 0xfeedfacf, hex(magic)
    off, segs = 32, []
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack("<II", s[off:off+8])
        if cmd == 0x19:
            name = s[off+8:off+24].rstrip(b"\0").decode()
            vmaddr, vmsize, fileoff, filesize = struct.unpack("<QQQQ", s[off+24:off+56])
            nsects = struct.unpack("<I", s[off+64:off+68])[0]
            sects, so = [], off + 72
            for _s in range(nsects):
                sect = s[so:so+16].rstrip(b"\0").decode()
                addr, size = struct.unpack("<QQ", s[so+32:so+48])
                foff = struct.unpack("<I", s[so+48:so+52])[0]
                sects.append(dict(sect=sect, addr=addr, size=size, offset=foff))
                so += 80
            segs.append(dict(name=name, vmaddr=vmaddr, vmsize=vmsize, fileoff=fileoff,
                             filesize=filesize, sects=sects))
        off += cmdsize
    return segs

class Image:
    def __init__(self, slice_data, segs):
        self.s = slice_data
        self.segs = segs
        self.base = 0
        for sg in segs:
            if sg["name"] == "__TEXT":
                self.base = sg["vmaddr"]
        self.sections = [x for sg in segs for x in sg["sects"]]

    def section(self, name):
        for x in self.sections:
            if x["sect"] == name:
                return x
        return None

    def foff(self, addr):
        for sg in self.segs:
            if sg["vmaddr"] <= addr < sg["vmaddr"] + sg["vmsize"]:
                return sg["fileoff"] + (addr - sg["vmaddr"])
        return -1

    def cstr(self, addr):
        fo = self.foff(addr)
        if fo < 0 or fo >= len(self.s):
            return ""
        end = self.s.find(b"\0", fo)
        if end < 0 or end - fo > 400:
            return ""
        try:
            return self.s[fo:end].decode("utf-8")
        except UnicodeDecodeError:
            return ""

    def u64(self, addr):
        fo = self.foff(addr)
        if fo < 0:
            return 0
        return struct.unpack("<Q", self.s[fo:fo+8])[0]

    def u32(self, addr):
        fo = self.foff(addr)
        if fo < 0:
            return 0
        return struct.unpack("<I", self.s[fo:fo+4])[0]

    def s32(self, addr):
        fo = self.foff(addr)
        if fo < 0:
            return 0
        return struct.unpack("<i", self.s[fo:fo+4])[0]

    def in_section(self, addr, name):
        x = self.section(name)
        return bool(x) and x["addr"] <= addr < x["addr"] + x["size"]

def decode_ptr(img, addr):
    """解 chained fixup，返回真实指针（镜像内为 vmaddr）"""
    v = img.u64(addr)
    if v == 0:
        return 0
    if v >> 63:                       # authenticated rebase，target 32 位
        cand = v & 0xFFFFFFFF
    else:
        cand = v & 0x7FFFFFFFFFF
    if cand == 0:
        return 0
    if img.foff(cand) >= 0:
        return cand
    if img.foff(v) >= 0:              # 未加链的普通指针
        return v
    return cand

def parse_ivars(img, addr):
    """直接读 ivar_list_t，避免 otool 在部分类上解错"""
    out = []
    if addr <= 0:
        return out
    entsize = img.u32(addr)
    count = img.u32(addr + 4)
    relative = bool(entsize & 0x80000000)
    entsize &= 0x7FFFFFFF
    if count > 500 or entsize < 12:
        return out
    for i in range(count):
        base = addr + 8 + i * entsize
        if relative:
            noff = img.s32(base)
            toff = img.s32(base + 4)
            name = img.cstr(base + noff) if noff else ''
            typ = img.cstr(base + toff) if toff else ''
        else:
            nptr = decode_ptr(img, base + 8)
            tptr = decode_ptr(img, base + 16)
            name = img.cstr(nptr) if nptr else ''
            typ = img.cstr(tptr) if tptr else ''
        if not name:
            continue
        out.append(dict(name=name, type=decode_type(typ)))
    return out

RE_SEL = re.compile(r"^\.?[A-Za-z_][A-Za-z0-9_:]*$")   # .cxx_destruct 这类点开头

def looks_like_sel(s):
    return bool(s) and len(s) < 200 and RE_SEL.match(s) is not None

def resolve_sel(img, addr):
    """方法名可能是直接 C 串，也可能是指向 selref 的 chained fixup 指针。"""
    if img.in_section(addr, "__objc_methname"):
        return img.cstr(addr)
    v = img.u64(addr)
    for cand in (v & 0x7FFFFFFFFFF, v & 0xFFFFFFFF, v & 0xFFFFFFFFFFFF):
        s = img.cstr(cand)
        if looks_like_sel(s):
            return s
    s = img.cstr(addr)
    return s if looks_like_sel(s) else "unknownSel_%x" % addr

# ---------------- 类型编码 ----------------
SIMPLE = {
    'c': 'char', 'C': 'unsigned char', 's': 'short', 'S': 'unsigned short',
    'i': 'int', 'I': 'unsigned int', 'l': 'long', 'L': 'unsigned long',
    'q': 'long long', 'Q': 'unsigned long long', 'f': 'float', 'd': 'double',
    'B': 'BOOL', 'v': 'void', '*': 'char *', '#': 'Class', ':': 'SEL',
    '?': 'void *', '%': 'NXAtom', 'D': 'long double',
}

ANON_STRUCTS = {}   # 归一化 encoding -> typedef 名
ANON_ENC_FULL = {}  # 归一化 encoding -> 首个完整 encoding

def _anon_struct_name(t):
    key = re.sub(r'"[^"]*"', '', t)   # 去掉字段名，保证同一结构体只生成一个 typedef
    if key in ANON_STRUCTS:
        return ANON_STRUCTS[key]
    name = 'DIAnonStruct%d' % len(ANON_STRUCTS)
    ANON_STRUCTS[key] = name
    ANON_ENC_FULL[key] = t
    return name

def decode_type(t):
    """把单个 ivar/property 的类型编码转成声明"""
    if not t:
        return 'id'
    t = t.strip()
    if t.startswith('@"') and t.endswith('"'):
        return t[2:-1] + ' *'
    if t == '@?':
        return 'id /*block*/'
    if t == '@':
        return 'id'
    if t.startswith('^{'):
        return 'void *'
    if t.startswith('{'):
        mm = re.match(r'\{([A-Za-z0-9_]+)[=}]', t)
        if mm:
            return 'struct ' + mm.group(1)
        return _anon_struct_name(t)   # 匿名结构体 -> 生成 typedef
    if t.startswith('^'):
        return decode_type(t[1:]) + ' *'
    if t.startswith('['):
        return 'void *'
    return SIMPLE.get(t, t)

def skip_qual(t, i):
    while i < len(t) and t[i] in 'rnNoORVA':
        i += 1
    return i

def parse_type(t, i):
    i = skip_qual(t, i)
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
            if i < len(t) and t[i] == '<':
                j2 = t.index('>', i)
                return ('id<%s>' % t[i+1:j2].replace('><', ', '), j2 + 1)
            return (name + ' *', i)
        if i < len(t) and t[i] == '?':
            return ('id /*block*/', i + 1)
        if i < len(t) and t[i] == '<':
            j2 = t.index('>', i)
            return ('id<%s>' % t[i+1:j2].replace('><', ', '), j2 + 1)
        return ('id', i)
    if c == '^':
        inner, i = parse_type(t, i + 1)
        return (inner + ' *', i)
    if c == '{':
        j = i + 1
        name = ''
        while j < len(t) and t[j] not in '=}':
            name += t[j]; j += 1
        depth, k = 1, j
        while k < len(t) and depth:
            if t[k] == '{': depth += 1
            elif t[k] == '}': depth -= 1
            k += 1
        KNOWN = {'CGRect', 'CGPoint', 'CGSize', 'CGVector', 'CGAffineTransform',
                 'UIEdgeInsets', 'NSRange', 'CATransform3D', 'CLLocationCoordinate2D',
                 'UIOffset', 'NSDirectionalEdgeInsets'}
        if name in KNOWN:
            return (name, k)
        if name:
            return ('struct ' + name, k)
        return (_anon_struct_name(t[i:k]), k)
    if c == '[':
        j = t.index(']', i)
        inner, k = parse_type(t, j + 1)
        return ('%s[%s]' % (inner, t[i+1:j]), k)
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
    out, i = [], 0
    while i < len(t):
        decl, ni = parse_type(t, i)
        num, j = '', ni
        while j < len(t) and (t[j].isdigit() or t[j] == '-'):
            num += t[j]; j += 1
        out.append((decl, int(num) if num not in ('', '-') else -1))
        i = j
    return out

def method_decl(sel, types, is_class=False):
    parts = split_types(types)
    ret = parts[0][0] if parts else 'void'
    args = parts[3:] if len(parts) >= 3 else []   # 跳过 self(_cmd) 前的 ret/self/_cmd
    sign = '+' if is_class else '-'
    if ':' not in sel:
        return '%s (%s)%s;' % (sign, ret, sel)
    selparts = sel.split(':')[:-1]
    pieces = []
    for idx, sp in enumerate(selparts):
        at = args[idx][0] if idx < len(args) else 'id'
        pieces.append('%s:(%s)arg%d' % (sp, at, idx + 1))
    return '%s (%s)%s;' % (sign, ret, ' '.join(pieces))

def prop_decl(p):
    attr = p['attr']
    mm = re.search(r'T(@?"[^"]*"|@\?|[^,]+)', attr)
    type_ = decode_type(mm.group(1)) if mm else 'id'
    attrs, parts = [], attr.split(',')
    if 'R' in parts[0]:
        attrs.append('readonly')
    if 'C' in parts:
        attrs.append('copy')
    if '&' in parts:
        attrs.append('strong')
    if 'W' in parts:
        attrs.append('weak')
    if 'N' in parts:
        attrs.append('nonatomic')
    mm2 = re.search(r'(?:^|,)G([A-Za-z0-9_]+)', attr)
    if mm2:
        attrs.append('getter=' + mm2.group(1))
    if not attrs:
        attrs.append('nonatomic')
    return '@property (%s) %s %s;' % (', '.join(attrs), type_, p['name'])

# ---------------- 解析 otool -ov ----------------
RE_CLASS = re.compile(r'^[0-9a-f]{16} 0x[0-9a-f]+ _OBJC_CLASS_\$_(\S+)\s*$')
RE_REL = re.compile(r'^\s+(name|types|imp)\s+0x[0-9a-f]+ \((0x[0-9a-f]+)\)')

def parse(text, img):
    classes, cur, state, in_meta, pend = [], None, None, False, None
    for line in text.splitlines():
        m = RE_CLASS.match(line)
        if m:
            cur = dict(name=m.group(1), superclass='NSObject', ivars=[], props=[],
                       imethods=[], cmethods=[])
            classes.append(cur)
            state, in_meta, pend = None, False, None
            continue
        if cur is None:
            continue
        s = line.strip()
        if s == 'Meta Class':
            in_meta, state = True, None
            continue
        if s.startswith('superclass'):
            mm = re.search(r'_OBJC_(?:META)?CLASS_\$_(\S+)', s)
            if mm and not in_meta:
                cur['superclass'] = mm.group(1)
            continue
        if s.startswith('baseMethods'):
            state = 'methods'; continue
        if s.startswith('baseProtocols'):
            state = None; continue
        if s.startswith('ivars') and not in_meta:   # 元类那段也有 ivars 0x0，别覆盖
            tok = s.split()
            try:
                cur['_ivaddr'] = int(tok[1], 16)
            except (IndexError, ValueError):
                cur['_ivaddr'] = 0
            state = 'ivars_skip'; continue
        if s.startswith('baseProperties'):
            state = 'props'; continue
        if s.startswith('weakIvarLayout') or s.startswith('layout map'):
            state = None; continue

        if state == 'methods':
            if s.startswith('name'):
                mm = RE_REL.match(line)
                pend = dict(sel=resolve_sel(img, int(mm.group(2), 16)) if mm else '?',
                            types='', imp=0)
            elif s.startswith('types') and pend is not None:
                mm = RE_REL.match(line)
                pend['types'] = img.cstr(int(mm.group(2), 16)) if mm else ''
            elif s.startswith('imp') and pend is not None:
                mm = RE_REL.match(line)
                pend['imp'] = int(mm.group(2), 16) if mm else 0
                (cur['cmethods'] if in_meta else cur['imethods']).append(pend)
                pend = None
        elif state == 'ivars_skip':
            pass
        elif state == 'props':
            if s.startswith('name'):
                cur['_pr'] = dict(name=s.split()[-1], attr='')
            elif s.startswith('attributes') and cur.get('_pr') is not None:
                cur['_pr']['attr'] = s.split()[-1]
                cur['props'].append(cur['_pr'])
                cur['_pr'] = None
    for c in classes:
        c['ivars'] = parse_ivars(img, c.get('_ivaddr', 0))
    return classes

def main():
    dylib, outdir = sys.argv[1], sys.argv[2]
    sd, _ = read_slice(dylib)
    img = Image(sd, parse_segments(sd))
    text = subprocess.run(['otool', '-arch', 'arm64', '-ov', dylib],
                          capture_output=True, text=True).stdout
    cut = text.find('__objc_classrefs')
    if cut > 0:
        text = text[:cut]
    classes = parse(text, img)
    os.makedirs(outdir, exist_ok=True)
    meta = []
    for c in classes:
        lines = ['//', '//  %s : %s' % (c['name'], c['superclass']),
                 '//  由 DateInfo.dylib 的 ObjC 元数据还原', '//', '',
                 '#import <UIKit/UIKit.h>', '#import <Foundation/Foundation.h>', '#import <QuartzCore/QuartzCore.h>', '#import <CoreLocation/CoreLocation.h>', '#import "DITypes.h"', '']
        fwd = [x['name'] for x in classes if x['name'] != c['name']]
        if fwd:
            lines.append('@class ' + ', '.join(fwd) + ';')
            lines.append('')
        lines.append('@interface %s : %s' % (c['name'], c['superclass']))
        if c['ivars']:
            lines.append('{')
            weak = {p['name'] for p in c['props'] if 'W' in p['attr'].split(',')}
            for iv in c['ivars']:
                q = '__weak ' if iv['name'].lstrip('_') in weak else ''
                lines.append('    %s%s %s;' % (q, iv['type'], iv['name']))
            lines.append('}')
        for p in c['props']:
            lines.append(prop_decl(p))
        if c['props'] and (c['imethods'] or c['cmethods']):
            lines.append('')
        pnames = {p['name'] for p in c['props']}
        def _skip(sel):
            if sel == '.cxx_destruct':
                return True
            if sel.startswith('set') and sel.endswith(':') and len(sel) > 4:
                if sel[3].lower() + sel[4:-1] in pnames:
                    return True
            return sel in pnames
        for m in c['imethods']:
            if _skip(m['sel']):
                continue
            lines.append(method_decl(m['sel'], m['types']))
        if c['cmethods']:
            lines.append('')
            for m in c['cmethods']:
                if _skip(m['sel']):
                    continue
                lines.append(method_decl(m['sel'], m['types'], True))
        lines.append('@end')
        io.open(os.path.join(outdir, c['name'] + '.h'), 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
        meta.append(dict(name=c['name'], superclass=c['superclass'],
                         ivars=c['ivars'], props=c['props'],
                         imethods=c['imethods'], cmethods=c['cmethods']))
    if ANON_STRUCTS:
        tl = ['//', '//  DITypes.h —— 二进制里的匿名结构体，按字段还原', '//', '',
              '#import <Foundation/Foundation.h>', '']
        for enc, name in ANON_STRUCTS.items():
            full = ANON_ENC_FULL.get(enc, enc)
            body = full[3:-1]
            fields, i = [], 0
            while i < len(body):
                if body[i] == '"':
                    j = body.index('"', i + 1)
                    fname = body[i+1:j]
                    decl, i2 = parse_type(body, j + 1)
                    fields.append('    %s %s;' % (decl, fname))
                    i = i2
                else:
                    i += 1
            tl.append('typedef struct {')
            tl.extend(fields if fields else ['    unsigned long long _unused;'])
            tl.append('} %s;' % name)
            tl.append('')
        io.open(os.path.join(outdir, 'DITypes.h'), 'w', encoding='utf-8').write('\n'.join(tl) + '\n')
    io.open(os.path.join(outdir, 'metadata.json'), 'w', encoding='utf-8').write(
        json.dumps(meta, ensure_ascii=False, indent=1))
    total = sum(len(c['imethods']) + len(c['cmethods']) for c in classes)
    print('classes=%d methods=%d' % (len(classes), total))
    for c in classes:
        print('  %-26s : %-22s im=%-3d cm=%-2d iv=%-2d pr=%d' %
              (c['name'], c['superclass'], len(c['imethods']), len(c['cmethods']),
               len(c['ivars']), len(c['props'])))

if __name__ == '__main__':
    main()
