#!/usr/bin/env bash
# ============================================================================
# Mio Engine - tum kütüphanelerin TEK kaynak listesi (Windows/macOS/iOS CI)
#
# Bu script, eski setup/windows.bat + setup/unix.sh + .github/haxe-libs.sh
# icindeki listelerin birlesmis, pin'lenmis halidir. Yeni hizli
# workflow'lar (windows-build.yml, macos-build.yml, ios-build.yml) bunu
# kullanir; cache anahtari da bu dosyanin hash'inden uretilir. Listeyi
# degistirirsen cache otomatik yenilenir (bkz docs/CI_BUILD.md).
#
# Idempotenttir: cache miss / kismi restore durumunda calistirilir,
# git'li kutuphaneler once silinip yeniden cekilir, surumlu olanlar
# --always ile zorla yeniden kurulur. Boylece eski cache'e takili
# kalma (bayat kutuphane) riski olmaz.
#
# Yerelde de calistirabilirsin:
#   sh .github/haxe-libs.sh          (HAXELIB_PATH=~/haxelib varsayilan)
#   HAXELIB_PATH=/tmp/haxelib sh .github/haxe-libs.sh
# ============================================================================
set -euo pipefail

HAXELIB_PATH="${HAXELIB_PATH:-$HOME/haxelib}"
if [ -z "$HAXELIB_PATH" ] || [ "$HAXELIB_PATH" = "/" ]; then
  echo "HAXELIB_PATH guvenli degil: '$HAXELIB_PATH'" >&2
  exit 1
fi

mkdir -p "$HAXELIB_PATH"
haxelib setup "$HAXELIB_PATH"

# Git'ten kurulan kutuphane: once sil (kismi restore'da bayat kalmasin).
# $3 = opsiyonel commit/branch/tag (setup/*.bat ile ayni pin'ler).
git_lib() {
  local name="$1" url="$2" ref="${3:-}"
  echo "==> haxelib git $name ${ref:+@$ref}"
  rm -rf "$HAXELIB_PATH/$name"
  if [ -n "$ref" ]; then
    haxelib git "$name" "$url" "$ref" --quiet
  else
    haxelib git "$name" "$url" --quiet
  fi
}

# Surumlu kurulum (varsa zorla yeniden kur).
install_lib() {
  echo "==> haxelib install $1 $2"
  haxelib install "$1" "$2" --always --quiet
}

# Bagimliliklari atlayarak kurulum (setup script'lerindeki gibi;
# bagimliliklar zaten listede tek tek pin'li oldugu icin registry'den
# surpriz surum cekilmesini onler).
install_lib_skip() {
  echo "==> haxelib install $1 $2 (--skip-dependencies)"
  haxelib install "$1" "$2" --skip-dependencies --quiet
}

# --- Cekirdek: hxcpp + lime (fork'lar, setup script'leriyle ayni) ----------
git_lib hxcpp https://github.com/kittycathy233/hxcpp
git_lib lime  https://github.com/kittycathy233/lime
install_lib openfl 9.4.1

# --- Flixel ekosistemi -------------------------------------------------------
git_lib flixel https://github.com/kittycathy233/flixel
install_lib flixel-ui 2.6.5
install_lib flixel-addons 3.3.2
install_lib flixel-tools 1.5.1
install_lib tjson 1.4.0

# --- Motor bagimliliklari (Project.xml'dekiler) ------------------------------
install_lib hscript-iris 1.1.3
git_lib flxanimate https://github.com/Dot-Stuff/flxanimate 768740a56b26aa0c072720e0d1236b94afe68e3e
git_lib linc_luajit https://github.com/kittycathy233/linc_luajit
install_lib_skip hxdiscord_rpc 1.3.0
install_lib_skip hxvlc 2.0.1

# --- Sadece officialBuild'de kullanilanlar (BASE_GAME_FILES) ----------------
# NOT: funkin.vis icin --skip-dependencies KULLANMIYORUZ; h2d vb.
# bagimliliklarini haxelib ceksin (yoksa official derleme kirilir).
git_lib funkin.vis https://github.com/FunkinCrew/funkVis 22b1ce089dd924f15cdc4632397ef3504d464e90
git_lib grig.audio https://gitlab.com/haxe-grig/grig.audio.git cbf91e2180fd2e374924fe74844086aab7891666

echo "Kutuphaneler hazir: $HAXELIB_PATH"
