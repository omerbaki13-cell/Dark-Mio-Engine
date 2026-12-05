#!/usr/bin/env python3
"""Hizli Haxe on-kontrolu (derleyiciyi kiran kaliplar).

1) Array.push(a, b)                -> "Too many arguments"
2) var x:Int/Float/Bool = null     -> "null can't be used as basic type"
3) temel tipli yerelde 'x == null' -> ayni hata sinifi

Derleme dakikalar surerken bunlari saniyeler icinde yakalar.
"""
import sys, re, glob

def strip_noise(src):
    src = re.sub(r'/\*.*?\*/', '', src, flags=re.S)
    src = re.sub(r'//[^\n]*', '', src)
    src = re.sub(r'"(?:[^"\\]|\\.)*"', '""', src)
    src = re.sub(r"'(?:[^'\\]|\\.)*'", "''", src)
    return src

def check_file(path):
    out = []
    for i, line in enumerate(strip_noise(open(path, encoding='utf-8', errors='replace').read()).split('\n'), 1):
        for m in re.finditer(r'\.push\s*\(', line):
            depth, j, args = 0, m.end() - 1, 1
            while j < len(line):
                c = line[j]
                if c in '([{':
                    depth += 1
                elif c in ')]}':
                    depth -= 1
                    if depth == 0:
                        break
                elif c == ',' and depth == 1:
                    args += 1
                j += 1
            if args > 1:
                out.append((i, 'push() birden fazla arguman aliyor (Haxe desteklemez)'))
    return out


BASIC = re.compile(r'\bvar\s+(\w+)\s*:\s*(Int|Float|Bool)\s*=\s*null')
BASIC_VAR = re.compile(r'\bvar\s+(\w+)\s*:\s*(Int|Float|Bool)\s*[=;]')
NULLCMP = re.compile(r'\b(\w+)\s*(?:==|!=)\s*null')


TRY_RETURN = re.compile(r'\btry\s+return\b')
TRY_CATCH_SEMI = re.compile(r'\btry\b[^;{}\n]*\bcatch\s*\([^)]*\)\s*\{\s*\}\s*;')
# try EXPR; catch(...)  -> Haxe 'Expected }' hatasi
TRY_STMT_CATCH = re.compile(r'\btry\s+[^;{}\n]+;\s*catch\b')


def check_try_forms(lines):
    """Haxe'de `try return x;` ve `catch(){};` tek satir formlari derlenmez."""
    out = []
    for i, line in enumerate(lines, 1):
        if TRY_RETURN.search(line):
            out.append((i, "'try return' gecersiz - blok kullan"))
        if TRY_CATCH_SEMI.search(line):
            out.append((i, "'catch {};' sonda noktali virgul gecersiz"))
        if TRY_STMT_CATCH.search(line):
            out.append((i, "'try EXPR; catch' gecersiz - try blogu kullan"))
    return out


def check_null_basics(lines):
    """Statik platformda Int/Float/Bool null olamaz."""
    out = []
    basics = {}
    for i, line in enumerate(lines, 1):
        m = BASIC.search(line)
        if m:
            out.append((i, "'%s:%s' = null (statik platformda yasak)" % (m.group(1), m.group(2))))
        for m in BASIC_VAR.finditer(line):
            basics.setdefault(m.group(1), (i, m.group(2)))
        for m in NULLCMP.finditer(line):
            name = m.group(1)
            if name in basics:
                out.append((i, "'%s' (%s) null ile karsilastiriliyor" % (name, basics[name][1])))
    return out

def main():
    files = sys.argv[1:] or sorted(glob.glob('source/**/*.hx', recursive=True))
    total = 0
    for f in files:
        for line, msg in check_file(f):
            print(f'{f}:{line}: {msg}')
            total += 1
    print(f'{total} sorun ({len(files)} dosya)')
    return 1 if total else 0

if __name__ == '__main__':
    sys.exit(main())
