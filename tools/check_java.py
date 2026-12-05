"""Java kaynak dosyalarinda kaba sozdizimi kontrolu (javac olmadan).

Gercek derleme CI'da yapiliyor; bu arac yerelde parantez/suslu parantez
dengesizligini ve kapanmamis bloklari erken yakalar.
"""
import sys


def strip_comments_and_strings(src):
    out = []
    i = 0
    n = len(src)
    in_line = in_block = in_str = in_char = False
    while i < n:
        c = src[i]
        nxt = src[i + 1] if i + 1 < n else ''
        if in_line:
            if c == '\n':
                in_line = False
                out.append(c)
            i += 1
            continue
        if in_block:
            if c == '*' and nxt == '/':
                in_block = False
                i += 2
                continue
            if c == '\n':
                out.append(c)
            i += 1
            continue
        if in_str or in_char:
            if c == '\\':
                i += 2
                continue
            if in_str and c == '"':
                in_str = False
            elif in_char and c == "'":
                in_char = False
            i += 1
            continue
        if c == '/' and nxt == '/':
            in_line = True
            i += 2
            continue
        if c == '/' and nxt == '*':
            in_block = True
            i += 2
            continue
        if c == '"':
            in_str = True
            i += 1
            continue
        if c == "'":
            in_char = True
            i += 1
            continue
        out.append(c)
        i += 1
    return ''.join(out)


def check(path):
    src = strip_comments_and_strings(open(path, encoding='utf-8', errors='replace').read())
    stack = []
    line = 1
    problems = []
    for ch in src:
        if ch == '\n':
            line += 1
        elif ch in '{(':
            stack.append((ch, line))
        elif ch in '})':
            if not stack:
                problems.append((line, f"fazla '{ch}'"))
                break
            op, ln = stack.pop()
            expected = '}' if op == '{' else ')'
            if ch != expected:
                problems.append((line, f"'{ch}' bekleniyordu '{expected}' (acilis satir {ln})"))
                break
    if stack and not problems:
        for op, ln in stack[-3:]:
            problems.append((ln, f"kapatilmamis '{op}'"))
    return problems


def main():
    files = sys.argv[1:] or ['tools/android/MioWebView.java']
    total = 0
    for f in files:
        for line, msg in check(f):
            print(f'{f}:{line}: {msg}')
            total += 1
    print(f'{total} sorun ({len(files)} dosya)')
    return 1 if total else 0


if __name__ == '__main__':
    sys.exit(main())
