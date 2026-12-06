"""Haxe dosyalarinda AYNI SINIFTA ayni fonksiyonun iki kez tanimlanmasini yakalar.

Gerçek vaka: git rebase sirasinda cakisma cozulurken setAvatar() ve
redrawAvatar() iki kez kalmis; hxcpp "Duplicate class field declaration"
hatasi verdi ve 18 dakikalik build bosa gitti.

NOT: Bir .hx dosyasinda birden fazla sinif olabilir (Prompt.hx gibi) ve
ayni isim farkli siniflarda mesrudur. #if dallarindaki kopyalar da mesru.
"""
import glob
import re
import sys

CLASS_RE = re.compile(r'^(?:private |public |final )*class\s+(\w+)')
IFACE_RE = re.compile(r'^(?:private |public )*interface\s+(\w+)')
# SADECE sinif uye seviyesi: tam olarak bir TAB girinti.
# Metot icindeki yerel fonksiyonlar (function check() {...}) bu yuzden sayilmaz.
FUNC_RE = re.compile(r'^\t(?:(?:public|private|static|override|inline|dynamic|extern)\s+)*function\s+(\w+)\s*\(')


def check(path):
    lines = open(path, encoding='utf-8', errors='replace').read().split('\n')
    problems = []
    seen = {}           # (sinif, fonksiyon) -> satir
    cur_class = ''      # sinif yoksa dosya koku
    if_depth = 0
    for i, line in enumerate(lines, 1):
        st = line.strip()
        if st.startswith('#if'):
            if_depth += 1
            continue
        if st.startswith('#end'):
            if_depth = max(0, if_depth - 1)
            continue
        stripped = line.lstrip('\t')
        if line == stripped:  # girintisiz: sinif/interface basligi olabilir
            mc = CLASS_RE.match(line)
            if mc:
                cur_class = mc.group(1)
                continue
            mi = IFACE_RE.match(line)
            if mi:
                cur_class = 'interface ' + mi.group(1)
                continue
        mf = FUNC_RE.match(line)
        if not mf:
            continue
        name = mf.group(1)
        # #if dalindaki tanim: kosullu, mesru kabul et
        if if_depth > 0:
            continue
        key = (cur_class, name)
        if key in seen:
            problems.append((i, f"'{name}' {cur_class or '(dosya)'} sinifinda iki kez tanimli (ilk: satir {seen[key]})"))
        else:
            seen[key] = i
    return problems


def main():
    if sys.argv[1:]:
        files = sys.argv[1:]
    else:
        files = [f for f in sorted(glob.glob('source/**/*.hx', recursive=True))
                 if '/unused/' not in f]
    total = 0
    for f in files:
        for line, msg in check(f):
            print(f'{f}:{line}: {msg}')
            total += 1
    print(f'{total} sorun ({len(files)} dosya)')
    return 1 if total else 0


if __name__ == '__main__':
    sys.exit(main())
