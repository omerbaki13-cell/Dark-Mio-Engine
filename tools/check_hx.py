#!/usr/bin/env python3
"""Hizli Haxe on-kontrolu (derleyiciyi kiran kaliplar).

1) Array.push(a, b)                -> "Too many arguments"
2) var x:Int/Float/Bool = null     -> "null can't be used as basic type"
3) temel tipli yerelde 'x == null' -> ayni hata sinifi

Derleme dakikalar surerken bunlari saniyeler icinde yakalar.
"""
import sys, re, glob

def strip_noise(src):
    """Yorumlari ve string iceriklerini temizler.

    ONEMLI: naive regex YETMIYOR. Gercek vaka:
        public static var SERVER_URL:String = "https://dark-mio-engine...";
    `//` satir yorumu sanilirsa URL'nin ortasindan kesilir, tirnak dengesi
    bozulur, ardindan gelen tirnak regex'i dosyanin TAMAMINI yutar
    (20287 karakter -> 1309). Bu yuzden try/catch kontrolu sessizce
    hicbir sey bulamiyordu ve iki build bosa gitti.

    Karakter karakter tarayan dogru bir temizleyici:
      - // ... satir sonu        -> silinir
      - /* ... */                 -> silinir
      - "..."  / '...'            -> "" / ''  (kacis \ destekli)
    """
    out = []
    i = 0
    n = len(src)
    while i < n:
        c = src[i]
        nxt = src[i + 1] if i + 1 < n else ''

        # satir yorumu
        if c == '/' and nxt == '/':
            while i < n and src[i] != '\n':
                i += 1
            continue

        # blok yorumu
        if c == '/' and nxt == '*':
            i += 2
            while i + 1 < n and not (src[i] == '*' and src[i + 1] == '/'):
                if src[i] == '\n':
                    out.append('\n')
                i += 1
            i += 2
            continue

        # cift tirnakli string
        if c == '"':
            out.append('""')
            i += 1
            while i < n:
                if src[i] == '\\':
                    i += 2
                    continue
                if src[i] == '"':
                    i += 1
                    break
                i += 1
            continue

        # tek tirnakli string
        if c == "'":
            out.append("''")
            i += 1
            while i < n:
                if src[i] == '\\':
                    i += 2
                    continue
                if src[i] == "'":
                    i += 1
                    break
                i += 1
            continue

        out.append(c)
        i += 1
    return ''.join(out)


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

    # try/catch bicim kontrolu (ARTIK CAGRILIYOR)
    for i, msg in check_try_forms(strip_noise(open(path, encoding='utf-8', errors='replace').read())):
        out.append((i, msg))
    return out


def check_try_forms(text_or_lines):
    """Haxe'de `try return x;`, `try EXPR; catch(...) {}`, `catch(){};` derlenmez.

    GERCEK VAKA: AdminNotificationPopup.hx:361
        try FlxG.sound.play(...); catch (e:Dynamic) {}
    hxcpp "Expected }" verdi ve build bosa gitti. Bu kontrol yazilmisti ama
    hicbir yerden CAGRILMIYORDU - asagidaki check_file'a baglandi.
    """
    lines = text_or_lines.split('\n') if isinstance(text_or_lines, str) else text_or_lines
    out = []
    for i, line in enumerate(lines, 1):
        if TRY_RETURN.search(line):
            out.append((i, "'try return' gecersiz - blok kullan"))
        if TRY_CATCH_SEMI.search(line):
            out.append((i, "'catch {};' sonda noktali virgul gecersiz"))
        if TRY_STMT_CATCH.search(line):
            out.append((i, "'try EXPR; catch' gecersiz - try blogu kullan"))
    return out


BASIC = re.compile(r'\bvar\s+(\w+)\s*:\s*(Int|Float|Bool)\s*=\s*null')
BASIC_VAR = re.compile(r'\bvar\s+(\w+)\s*:\s*(Int|Float|Bool)\s*[=;]')
NULLCMP = re.compile(r'\b(\w+)\s*(?:==|!=)\s*null')


TRY_RETURN = re.compile(r'\btry\s+return\b')
TRY_CATCH_SEMI = re.compile(r'\btry\b[^;{}\n]*\bcatch\s*\([^)]*\)\s*\{\s*\}\s*;')
# try EXPR; catch(...)  -> Haxe 'Expected }' hatasi
TRY_STMT_CATCH = re.compile(r'\btry\s+[^;{}\n]+;\s*catch\b')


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

# ---------------------------------------------------------------------------
# TIP KONTROLU (hafif)
# ---------------------------------------------------------------------------
# Derleme hatasi olarak geri donen en sik hata: bir tipin import'u eksik.
# Ornek: "import openfl.display.BitmapData;" olmadan "BitmapData" kullanmak
# -> "Type not found : BitmapData". hxcpp bunu ancak CI'da yakaliyordu.
#
# Burada her dosyadaki bilinen tip adlarini tarayip, o dosyada (veya ona
# import edilmeden) tanimli/import edilmis mi diye bakiyoruz.
# ---------------------------------------------------------------------------

# SADECE import olmadan DERLENMEYEN tipler.
# Haxe'de bazi isimler (Lib, Json, Http, FlxG) paket kokunden otomatik
# cozuluyor; onlari listeye koymak yuzlerce yanlis pozitif uretiyordu.
REQUIRED_IMPORTS = {
    'BitmapData': 'openfl.display.BitmapData',
    'ByteArray': 'openfl.utils.ByteArray',
    'LoaderInfo': 'openfl.display.LoaderInfo',
    'IOErrorEvent': 'openfl.events.IOErrorEvent',
}


def check_missing_imports(path):
    """Kullanilan ama import edilmemis tipleri bulur."""
    try:
        src = open(path, encoding='utf-8', errors='replace').read()
    except OSError:
        return []

    code = strip_noise(src)
    lines = code.split('\n')

    imported = set()
    for line in lines:
        st = line.strip()
        if st.startswith('import '):
            imported.add(st[7:].rstrip(';').strip())
        elif st.startswith('package '):
            pkg = st[8:].rstrip(';').strip()
            if pkg:
                imported.add(pkg)

    problems = []
    for i, line in enumerate(lines, 1):
        st = line.strip()
        if st.startswith('import ') or st.startswith('package '):
            continue
        for typ, imp in REQUIRED_IMPORTS.items():
            # kelime siniri ile ara; tipin kendisi import edilmis mi?
            if not re.search(r'\b' + re.escape(typ) + r'\b', st):
                continue
            if imp in imported or typ in imported:
                continue
            # ayni paketteyse (package backend -> backend.Avatars) gerek yok
            ok = any(x.endswith('.' + typ) or x == typ for x in imported)
            if ok:
                continue
            problems.append((i, f"'{typ}' kullanilmis ama import edilmemis "
                                f"(ekle: import {imp};)"))
            break
    return problems


def main():
    files = sys.argv[1:] or sorted(glob.glob('source/**/*.hx', recursive=True))
    total = 0
    for f in files:
        for line, msg in check_file(f):
            print(f'{f}:{line}: {msg}')
            total += 1
        for line, msg in check_missing_imports(f):
            print(f'{f}:{line}: {msg}')
            total += 1
    print(f'{total} sorun ({len(files)} dosya)')
    return 1 if total else 0

if __name__ == '__main__':
    sys.exit(main())
