#!/usr/bin/env python3
"""Hizli Haxe on-kontrolu: Array.push(a, b) gibi derleyiciyi kiran kaliplar.

Haxe'de Array.push tek arguman alir; push('a', 'b') -> "Too many arguments".
Bu kontrol, derleme (dakikalar) yerine saniyeler icinde yakalar.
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
