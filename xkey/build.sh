#!/usr/bin/env bash
# Build XKey (bộ gõ tiếng Việt cho macOS, không gạch chân) kèm bản vá trong xkey/patches:
#   - phím dấu tuỳ chỉnh đọc từ ~/.config/xkey/keymap.conf (file xkey/keymap.conf, stow sẵn)
#   - tắt tự cập nhật Sparkle để bản chính thức không ghi đè bản vá
#
#   xkey/build.sh            → source + test + build + install
#   xkey/build.sh source     → tải XKey về $XKEY_SRC (mặc định ~/src/xkey), checkout bản gốc, áp patch
#   xkey/build.sh test       → chạy test engine (chỉ cần Command Line Tools, không cần Xcode)
#   xkey/build.sh build      → build XKey.app (cần Xcode đầy đủ)
#   xkey/build.sh install    → chép XKey.app vào /Applications (bản cũ đổi tên thành *.bak.<thời gian>)
#
# Cập nhật lên XKey mới: đổi BASE bên dưới, chạy "source"; nếu patch không áp được thì sửa trong
# $XKEY_SRC (nhánh dotfyles-custom), rồi xuất lại: git -C $XKEY_SRC format-patch $BASE -o xkey/patches
# Chạy được với bash 3.2 mặc định của macOS.
set -euo pipefail
cd "$(dirname "$0")"
HERE=$PWD

REPO=https://github.com/xmannv/xkey.git
BASE=ee58205   # commit XKey gốc đã thử với bản vá (v1.2.33-20261225)
SRC=${XKEY_SRC:-$HOME/src/xkey}
HARNESS=${XKEY_HARNESS:-$HOME/src/xkey-harness}
BRANCH=dotfyles-custom
APP_DST=/Applications/XKey.app

c_bold=$'\e[1m'; c_ylw=$'\e[33m'; c_red=$'\e[31m'; c_cyn=$'\e[36m'; c_off=$'\e[0m'
say()  { printf '%s==>%s %s\n' "$c_cyn$c_bold" "$c_off" "$*"; }
warn() { printf '%s!!%s  %s\n' "$c_ylw$c_bold" "$c_off" "$*" >&2; }
die()  { printf '%sxx%s  %s\n' "$c_red$c_bold" "$c_off" "$*" >&2; exit 1; }

[[ $(uname -s) == Darwin ]] || die "XKey chỉ chạy trên macOS"

cmd_source() {
  if [[ ! -d $SRC/.git ]]; then
    say "Tải XKey → $SRC"
    mkdir -p "$(dirname "$SRC")"
    git clone -q "$REPO" "$SRC"
  fi
  if [[ -n $(git -C "$SRC" status --porcelain) ]]; then
    die "$SRC có thay đổi chưa commit, xử lý trước (git -C $SRC status)"
  fi
  git -C "$SRC" cat-file -e "$BASE^{commit}" 2>/dev/null || git -C "$SRC" fetch -q origin
  say "Checkout $BASE (nhánh $BRANCH) và áp bản vá"
  git -C "$SRC" checkout -q -B "$BRANCH" "$BASE"
  git -C "$SRC" -c user.name=dotfyles -c user.email=dotfyles@localhost am -q --3way "$HERE"/patches/*.patch \
    || { git -C "$SRC" am --abort || true; die "Không áp được patch lên $BASE"; }
  git -C "$SRC" log --oneline "$BASE..HEAD"
}

# Harness SwiftPM: engine XKey + stub nhỏ thay phần UI, để chạy test bằng Command Line Tools.
ENGINE_FILES="
Shared/AXHelper.swift
Shared/InputSession/DictionaryRuntime.swift
XKey/EventHandling/KeyCodeToCharacter.swift
XKey/Core/Models/VNCharacter.swift
XKey/Core/Models/VNCharacterMap.swift
XKey/Core/Models/VowelSequenceValidator.swift
XKey/Core/Engine/InputProcessor.swift
XKey/Core/Engine/MacroManager.swift
XKey/Core/Engine/SmartSwitchManager.swift
XKey/Core/Engine/TypingBuffer.swift
XKey/Core/Engine/VietnameseData.swift
XKey/Core/Engine/VNDictionaryManager.swift
XKey/Core/Engine/VNEngine.swift
XKey/Core/Engine/VNEngineAdvanced.swift
XKey/Core/Engine/VNEngineEnglishDetection.swift
XKey/Core/Engine/VNEngineMacro.swift
XKey/Core/Engine/VNEngineSettings.swift
XKey/Core/Engine/VNEngineSmartSwitch.swift
XKey/Core/Engine/VNEngineSpellCheck.swift
XKey/Core/Engine/VNWordBuffer.swift
"

cmd_test() {
  [[ -d $SRC/.git ]] || cmd_source
  local h=$HARNESS f csv="$SRC/XKeyTests/Resources/telex_test_suite.csv" bin out fails=0
  say "Dựng harness test ở $h"
  rm -rf "$h/Sources"
  mkdir -p "$h/Sources/XKey/Stubs" "$h/Sources/xkeycheck"
  cp "$HERE/test/harness/Package.swift" "$h/"
  cp "$HERE/test/harness/main.swift" "$HERE/test/harness/Configure.swift" "$h/Sources/xkeycheck/"
  cp "$HERE"/test/harness/stubs/*.swift "$h/Sources/XKey/Stubs/"
  for f in $ENGINE_FILES; do ln -s "$SRC/$f" "$h/Sources/XKey/"; done
  (cd "$h" && swift build -q 2>&1 | grep -E 'error' >&2) && die "Build harness lỗi" || true
  bin="$h/.build/debug/xkeycheck"
  [[ -x $bin ]] || die "Không build được harness"

  say "Corpus Telex gốc của XKey, KHÔNG keymap (phải ≥ ngưỡng của CorpusRegressionTests)"
  out=$(XKEY_KEYMAP=/nonexistent "$bin" corpus "$csv")
  echo "$out"
  # ngưỡng lấy từ XKeyTests/CorpusRegressionTests.swift (floors)
  echo "$out" | awk -F'[ :/]+' '
    BEGIN { f["transform"]=400; f["keep_as_typed"]=355; f["restore_raw"]=3776; f["cancel_keep_composed"]=66 }
    { if ($2 in f && $3 < f[$2]) { print "  dưới ngưỡng: " $2; bad=1 } }
    END { exit bad }' || fails=1

  say "Từ tiếng Việt gõ bằng keymap của bạn ($HOME/.config/xkey/keymap.conf hoặc xkey/keymap.conf)"
  local km=$HOME/.config/xkey/keymap.conf
  [[ -f $km ]] || km=$HERE/keymap.conf
  local huyen nga
  huyen=$(awk -F'[ =]+' '$1=="huyen"{print $2}' "$km"); huyen=${huyen:-f}
  nga=$(awk -F'[ =]+' '$1=="nga"{print $2}' "$km"); nga=${nga:-x}
  python3 -I "$HERE/test/gen_cases.py" "$csv" "$huyen" "$nga" > "$h/cases-custom.tsv"
  python3 -I "$HERE/test/gen_cases.py" "$csv" f x > "$h/cases-default.tsv"
  local a b
  a=$(XKEY_KEYMAP=/nonexistent "$bin" cases "$h/cases-default.tsv" | tail -1 || true)
  b=$(XKEY_KEYMAP="$km" "$bin" cases "$h/cases-custom.tsv" 2>/dev/null | tail -1 || true)
  echo "  Telex chuẩn: $a"
  echo "  keymap     : $b"
  # keymap không được làm giảm số ca đạt so với Telex chuẩn (ca sai còn lại chỉ là kiểu đặt dấu hoá/hóa)
  [[ ${a%%/*} -le ${b%%/*} ]] || { warn "keymap đạt ít ca hơn Telex chuẩn"; fails=1; }

  say "Ca riêng cho keymap huyen=v, nga=q (xkey/test/custom.tsv)"
  if [[ $huyen == v && $nga == q ]]; then
    XKEY_KEYMAP="$km" "$bin" cases "$HERE/test/custom.tsv" 2>/dev/null || fails=1
  else
    warn "keymap không phải v/q, bỏ qua custom.tsv"
  fi
  [[ $fails == 0 ]] || die "Test lỗi"
  say "Test đạt"
}

cmd_build() {
  [[ -d $SRC/.git ]] || cmd_source
  xcodebuild -version >/dev/null 2>&1 \
    || die "Cần Xcode đầy đủ (App Store), rồi: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  say "Build XKey.app (Release, ký ad-hoc)"
  # Bỏ entitlements Release: chúng khai báo iCloud và cần profile Developer ID, bản ad-hoc không có.
  (cd "$SRC" && xcodebuild -quiet -project XKey.xcodeproj -scheme XKey -configuration Release \
      -derivedDataPath ./build ONLY_ACTIVE_ARCH=YES \
      CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
      CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO CODE_SIGN_ENTITLEMENTS= build)
  local app="$SRC/build/Build/Products/Release/XKey.app" pl
  [[ -d $app ]] || die "Không thấy $app"
  pl="$app/Contents/Info.plist"
  # Tắt Sparkle (bản vá 0002 đọc khoá này) để XKey chính thức không tự cập nhật đè bản vá
  /usr/libexec/PlistBuddy -c 'Delete :XKeyDisableUpdater' "$pl" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c 'Add :XKeyDisableUpdater bool true' "$pl"
  /usr/libexec/PlistBuddy -c 'Set :SUEnableAutomaticChecks false' "$pl" 2>/dev/null || true
  codesign --force --deep -s - "$app"
  say "Đã build: $app"
}

cmd_install() {
  local app="$SRC/build/Build/Products/Release/XKey.app" stamp
  [[ -d $app ]] || cmd_build
  pgrep -x XKey >/dev/null && die "XKey đang chạy: thoát XKey (menu bar → Quit) rồi chạy lại"
  if [[ -d $APP_DST ]]; then
    stamp=$(date +%Y%m%d-%H%M%S)
    say "Sao lưu $APP_DST → $APP_DST.bak.$stamp"
    mv "$APP_DST" "$APP_DST.bak.$stamp"
  fi
  cp -R "$app" "$APP_DST"
  say "Đã cài $APP_DST"
  cat <<EOF

${c_bold}Lần đầu (và sau mỗi lần build lại, vì app ký ad-hoc):${c_off}
  System Settings → Privacy & Security → Accessibility: thêm/bật XKey
  (macOS 27: "Device Control and Data Access"). Rồi mở XKey, chọn kiểu gõ Telex.
  Keymap: ~/.config/xkey/keymap.conf — sửa xong thoát XKey và mở lại.
EOF
  open "$APP_DST" || true
}

case ${1:-all} in
  source)  cmd_source ;;
  test)    cmd_test ;;
  build)   cmd_build ;;
  install) cmd_install ;;
  all)     cmd_source; cmd_test; cmd_build; cmd_install ;;
  *) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
