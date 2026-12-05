"""Ana menu yerlesim kontrolu (gozle degil, hesapla).

Ekran goruntusunde gorulen sorunlar:
  - MW butonu (y=228) klasik menu ogelerinin uzerine biniyordu
  - "ANA EKRAN TASARIMI" 4 satira bolunup 58px kutuya sigmiyordu

Bu arac 1280x720 icin buton kutularini ve metin genisliklerini hesaplar.
VCR tek aralikli oldugu icin genislik tam: len * size * 1200/2048.
"""
ADV = 1200 / 2048
W, H = 1280, 720
BOX_W = 118          # buton ic genisligi

LABELS = ["HİKAYE MODU", "SERBEST OYUN", "MODLAR", "BAŞARIMLAR", "YAPIMCILAR", "AYARLAR"]


def text_w(s, size):
    return len(s) * size * ADV


def main():
    start_y, step_y = 140, 52
    menu_bottom = start_y + step_y * (len(LABELS) - 1) + 36

    style_y = H - 268
    style_bottom = style_y + 66
    mw_y = H - 186
    mw_bottom = mw_y + 82

    problems = []
    if style_y < menu_bottom:
        problems.append(f"tasarim butonu ({style_y}) menu ile cakisiyor (menu {menu_bottom})")
    if mw_y < style_bottom:
        problems.append(f"MW butonu ({mw_y}) tasarim butonuyla cakisiyor ({style_bottom})")
    if mw_bottom > H:
        problems.append(f"MW butonu ekrandan tasiyor ({mw_bottom} > {H})")

    for s, size in [("ANA EKRAN", 13), ("ORIJINAL", 13), ("MIO MENU", 13),
                    ("DEĞİŞTİR", 11), ("DEGISTIR", 11)]:
        w = text_w(s, size)
        if w > BOX_W:
            problems.append(f"'{s}' {size}pt tasiyor ({w:.0f} > {BOX_W})")

    for s in LABELS:
        size = 30 if s == LABELS[0] else 24
        w = text_w(s, size)
        # secili oge "| " on ekiyle geliyor
        if s == LABELS[0]:
            w = text_w("| " + s, size)
        if w > W / 3 - 46:
            problems.append(f"menu '{s}' sol panelden tasiyor ({w:.0f} px)")

    print(f"menu:     140 .. {menu_bottom}")
    print(f"tasarim:  {style_y} .. {style_bottom}")
    print(f"MW:       {mw_y} .. {mw_bottom}")
    if problems:
        for p in problems:
            print("SORUN:", p)
        return 1
    print("yerlesim temiz")
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
