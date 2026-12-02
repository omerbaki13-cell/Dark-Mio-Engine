# Derleme Kısayollaeı
#alias ad='echo "Android Derlemesi Başlıyor" && gh workflow run android-arm64.yml'
#alias ll='echo "Linux Derlemesi Başlıyor" && haxelib run lime build linux'
#alias lw='echo "Windows Derlemesi Başlıyor" && haxelib run lime build windows -mingw -D mingw -D no_shared_libs'
#alias li='echo "iOS bulut derlemesi başlatılıyor" && gh workflow run ios-build.yml --repo omerbaki13-cell/Dark-Mio-Engine --ref "$(git branch --show-current)"'
#alias ad='echo "Tüm Derlemeler Başlıyor" && drl && li && lw && ll'

# Git && Github İşlemleri
alias wa='m && gh run watch'
alias gual='git pull origin main'
alias gunc='read -p "Commit mesajı: " msg && git add . && git commit -m "$msg" && git push origin $(git branch --show-current)'

# Mio-Engine Ayarlama Kısayolları
alias sm='source ~/Vs-Code/Dark-Mio-Engine/.bashrc'
alias nd='nano ~/Vs-Code/Dark-Mio-Engine/.bashrc'
alias m='cd ~/Vs-Code/Dark-Mio-Engine/'

gda='echo jdjd'

# Android Workflow (arm64)
mio-build() {
  local REPO="omerbaki13-cell/Dark-Mio-Engine"
  local BRANCH="arena/83e1d315-dark-mio-engine"
  local OUT_DIR="/sdcard/Mio-Engine"

  echo "🚀 Workflow başlatılıyor..."
  gh workflow run android-arm64.yml -R "$REPO" --ref "$BRANCH" || return 1

  echo "⏳ Çalışma ID'si bekleniyor..."
  sleep 5
  local RUN_ID
  RUN_ID=$(gh run list -R "$REPO" --workflow=android-arm64.yml --branch "$BRANCH" --limit 1 --json databaseId -q '.[0].databaseId')

  if [ -z "$RUN_ID" ]; then
    echo "❌ Workflow ID alınamadı!"
    return 1
  fi

  echo "👀 Build izleniyor (Run ID: $RUN_ID)..."
  gh run watch "$RUN_ID" -R "$REPO" --exit-status || return 1

  echo "📥 APK indiriliyor -> $OUT_DIR"
  mkdir -p "$OUT_DIR"
  gh release download arm64-latest -R "$REPO" -D "$OUT_DIR" --clobber || return 1

  echo "🗑️ GitHub'daki arm64-latest release siliniyor..."
  gh release delete arm64-latest -R "$REPO" --cleanup-tag -y && \
  echo "✅ Tamamlandı! APK: $OUT_DIR"
}
