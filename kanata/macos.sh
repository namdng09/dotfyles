#!/usr/bin/env bash
# Cài và quản lý kanata trên macOS: chạy nền bằng launchd dưới quyền root, đọc ~/.config/kanata/macos.kbd.
#   kanata/macos.sh install    → cài driver Karabiner (nếu thiếu), kích hoạt, kiểm tra config, tạo + nạp LaunchDaemon
#   kanata/macos.sh check      → chỉ kiểm tra cú pháp config
#   kanata/macos.sh restart | stop | start | status | log
#   kanata/macos.sh uninstall  → gỡ LaunchDaemon (giữ driver)
# DRY=1 kanata/macos.sh install → chỉ in lệnh. Đổi bản driver: KARABINER_DRIVER_VERSION=8.9.0
# Chạy được với bash 3.2 mặc định của macOS.
set -euo pipefail

# kanata 1.13 nói chuyện với driver theo giao thức v8 (không còn hỗ trợ v6.x).
DRIVER_VER=${KARABINER_DRIVER_VERSION:-8.9.0}
CFG=${KANATA_CFG:-$HOME/.config/kanata/macos.kbd}
LOG=/Library/Logs/kanata.log

MANAGER=/Applications/.Karabiner-VirtualHIDDevice-Manager.app
VHID_DAEMON='/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice/Applications/Karabiner-VirtualHIDDevice-Daemon.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Daemon'
VHID_LABEL=local.karabiner-vhiddaemon
KANATA_LABEL=local.kanata
PLIST_DIR=/Library/LaunchDaemons

c_bold=$'\e[1m'; c_dim=$'\e[2m'; c_ylw=$'\e[33m'; c_red=$'\e[31m'; c_cyn=$'\e[36m'; c_off=$'\e[0m'
say()  { printf '%s==>%s %s\n' "$c_cyn$c_bold" "$c_off" "$*"; }
warn() { printf '%s!!%s  %s\n' "$c_ylw$c_bold" "$c_off" "$*" >&2; }
die()  { printf '%sxx%s  %s\n' "$c_red$c_bold" "$c_off" "$*" >&2; exit 1; }
DRY=${DRY:-0}
run()  { if [[ $DRY == 1 ]]; then printf '%s  $ %s%s\n' "$c_dim" "$*" "$c_off"; else "$@"; fi; }

[[ $(uname -s) == Darwin ]] || die "Script này chỉ dành cho macOS"

# Đường dẫn ổn định qua các lần brew upgrade (opt/ trỏ tới bản đang dùng)
kanata_bin() {
  local b
  for b in /opt/homebrew/opt/kanata/bin/kanata /usr/local/opt/kanata/bin/kanata; do
    [[ -x $b ]] && { echo "$b"; return; }
  done
  command -v kanata || true
}

driver_version() {
  # PlistBuddy in lỗi ra stdout khi thiếu file, nên kiểm tra trước
  [[ -f $MANAGER/Contents/Info.plist ]] || return 0
  /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$MANAGER/Contents/Info.plist" 2>/dev/null || true
}

# launchctl print chỉ đọc, không cần sudo (sudo không có mật khẩu sẵn thì báo nhầm "chưa nạp")
loaded() { launchctl print "system/$1" >/dev/null 2>&1; }

# ───────────────────────── driver ─────────────────────────
install_driver() {
  local cur tmp pkg url
  cur=$(driver_version)
  if [[ -n $cur ]]; then
    case ${cur%%.*} in
      8) say "Driver Karabiner v${cur} đã có"; return 0 ;;
      [0-7]) say "Driver Karabiner v${cur} quá cũ cho kanata này, nâng lên v${DRIVER_VER}" ;;
      *) warn "Driver Karabiner v${cur} mới hơn bản đã thử (v8). Nếu kanata không gửi được phím: KARABINER_DRIVER_VERSION=${DRIVER_VER} $0 install"
         return 0 ;;
    esac
  fi
  [[ -d /Applications/Karabiner-Elements.app ]] && warn "Có Karabiner-Elements: nó cũng chiếm bàn phím, nên tắt/gỡ để khỏi xung đột với kanata"
  url="https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice/releases/download/v${DRIVER_VER}/Karabiner-DriverKit-VirtualHIDDevice-${DRIVER_VER}.pkg"
  say "Tải driver Karabiner v${DRIVER_VER}"
  if [[ $DRY == 1 ]]; then
    run curl -fL -o /tmp/karabiner-driver.pkg "$url"
    run sudo installer -pkg /tmp/karabiner-driver.pkg -target /
    return 0
  fi
  tmp=$(mktemp -d); pkg="$tmp/Karabiner-DriverKit-VirtualHIDDevice-${DRIVER_VER}.pkg"
  curl -fL --progress-bar -o "$pkg" "$url" || die "Không tải được $url"
  # pkg phải được ký bởi pqrs.org (Developer ID), không thì dừng
  pkgutil --check-signature "$pkg" | grep -q 'Developer ID Installer: Fumihiko Takayama (G43BCU2T37)' \
    || die "Chữ ký pkg không đúng, dừng cài: $pkg"
  sudo installer -pkg "$pkg" -target /
  rm -rf "$tmp"
}

activate_driver() {
  if systemextensionsctl list 2>/dev/null | grep -i 'org.pqrs.Karabiner-DriverKit-VirtualHIDDevice' | grep -q 'activated enabled'; then
    say "Driver extension đã được kích hoạt"
    return 0
  fi
  say "Kích hoạt driver extension"
  run "$MANAGER/Contents/MacOS/Karabiner-VirtualHIDDevice-Manager" activate || true
  warn "Nếu macOS hỏi: System Settings → General → Login Items & Extensions → Driver Extensions → bật Karabiner-DriverKit-VirtualHIDDevice"
}

# ───────────────────────── LaunchDaemon ─────────────────────────
# $1 = label, các tham số còn lại = lệnh. Ghi plist (root:wheel 644) rồi nạp lại.
write_daemon() {
  local label=$1 f="$PLIST_DIR/$1.plist" arg args=""; shift
  for arg in "$@"; do args="$args        <string>$arg</string>
"; done
  local body
  body=$(cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$label</string>
    <key>ProgramArguments</key>
    <array>
$args    </array>
    <key>RunAtLoad</key>
    <true/>
    <!-- chỉ tự chạy lại khi thoát lỗi: thoát khẩn cấp (lctl+spc+esc, mã 0) thì dừng hẳn -->
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key>
        <false/>
    </dict>
    <key>ThrottleInterval</key>
    <integer>5</integer>
    <key>StandardOutPath</key>
    <string>$LOG</string>
    <key>StandardErrorPath</key>
    <string>$LOG</string>
</dict>
</plist>
EOF
)
  say "LaunchDaemon $label → $f"
  if [[ $DRY == 1 ]]; then run sudo tee "$f"; else printf '%s\n' "$body" | sudo tee "$f" >/dev/null; fi
  run sudo chown root:wheel "$f"
  run sudo chmod 644 "$f"
  if [[ $DRY == 0 ]] && loaded "$label"; then run sudo launchctl bootout "system/$label" || true; fi
  run sudo launchctl bootstrap system "$f"
}

check_cfg() {
  local bin out
  bin=$(kanata_bin)
  [[ -n $bin ]] || die "Chưa có kanata: brew install kanata"
  # dry-run: stow chưa link thật nên file có thể chưa có
  if [[ $DRY == 1 ]]; then run "$bin" --check --cfg "$CFG"; return 0; fi
  [[ -f $CFG ]] || die "Không thấy config $CFG (chạy ./install.sh kanata để link)"
  if out=$("$bin" --check --cfg "$CFG" 2>&1); then
    say "Config hợp lệ: $CFG"
  else
    printf '%s\n' "$out" | sed 's/\x1b\[[0-9;]*m//g' | grep -v '\[INFO\]' >&2 || true
    die "Config LỖI: $CFG"
  fi
}

cmd_install() {
  local bin
  bin=$(kanata_bin)
  [[ -n $bin ]] || die "Chưa có kanata: brew install kanata"
  check_cfg
  install_driver
  activate_driver
  run sudo touch "$LOG"
  write_daemon "$VHID_LABEL" "$VHID_DAEMON"
  write_daemon "$KANATA_LABEL" "$bin" --cfg "$CFG" --no-wait
  cat <<EOF

${c_bold}Cấp quyền (chỉ làm một lần, lặp lại sau mỗi lần brew upgrade kanata):${c_off}
  System Settings → Privacy & Security (macOS 27: "Device Control and Data Access"), thêm kanata vào CẢ HAI mục:
    - Input Monitoring
    - Accessibility
  Mỗi mục: bấm + → Cmd+Shift+G, dán đường dẫn dưới đây → Open, rồi bật công tắc:
      $(cd "$(dirname "$bin")" && pwd -P)/kanata
  Sau đó: $0 restart, rồi $0 status (dòng "bàn phím" phải là "đang remap")
  (kanata bản brew ký ad-hoc, nên macOS coi mỗi bản nâng cấp là một chương trình mới)

Không gõ được phím: lctl + spc + esc để thoát kanata. Xem log: $0 log
EOF
  [[ $DRY == 1 ]] || open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility' || true
}

cmd_status() {
  local l
  for l in "$VHID_LABEL" "$KANATA_LABEL"; do
    if loaded "$l"; then
      printf '%-28s %s\n' "$l" "$(launchctl print "system/$l" | awk -F' = ' '/^\tstate/ {s=$2} /^\tpid/ {p=" (pid "$2")"} END {print s p}')"
    else
      printf '%-28s %s\n' "$l" "chưa nạp"
    fi
  done
  printf '%-28s %s\n' "driver" "v$(driver_version)"
  systemextensionsctl list 2>/dev/null | grep -i 'org.pqrs' || echo "driver extension: chưa kích hoạt"
  # launchd báo "running" cả khi kanata đang lỗi rồi tự chạy lại, nên đọc log của lần chạy gần nhất
  local last
  last=$(sed 's/\x1b\[[0-9;]*m//g' "$LOG" 2>/dev/null | awk '/kanata v.* starting/ {buf=""} {buf=buf $0 "\n"} END {printf "%s", buf}')
  if printf '%s' "$last" | grep -q 'Accessibility permission'; then
    printf '%-28s %s\n' "bàn phím" "LỖI: thiếu quyền Accessibility cho kanata"
  elif printf '%s' "$last" | grep -q -i 'not permitted'; then
    printf '%-28s %s\n' "bàn phím" "LỖI: thiếu quyền Input Monitoring cho kanata"
  elif printf '%s' "$last" | grep -q -E '\[ERROR\]|^Error'; then
    printf '%-28s %s\n' "bàn phím" "LỖI (xem: $0 log)"
  elif printf '%s' "$last" | grep -q 'entering the event loop'; then
    printf '%-28s %s\n' "bàn phím" "đang remap"
  else
    printf '%-28s %s\n' "bàn phím" "đang khởi động (đợi 3 giây rồi xem lại)"
  fi
}

case ${1:-} in
  install)   cmd_install ;;
  check)     check_cfg ;;
  # stop = gỡ khỏi launchd (KeepAlive sẽ bật lại nếu chỉ kill), start = nạp lại từ plist
  start)
    check_cfg
    for l in "$VHID_LABEL" "$KANATA_LABEL"; do
      [[ -f $PLIST_DIR/$l.plist ]] || die "Chưa có $PLIST_DIR/$l.plist: chạy $0 install"
      if loaded "$l"; then run sudo launchctl kickstart "system/$l"; else run sudo launchctl bootstrap system "$PLIST_DIR/$l.plist"; fi
    done ;;
  restart)   check_cfg; run sudo launchctl kickstart -k "system/$KANATA_LABEL" ;;
  stop)      if loaded "$KANATA_LABEL"; then run sudo launchctl bootout "system/$KANATA_LABEL"; fi ;;
  status)    cmd_status ;;
  log)       tail -n 50 -f "$LOG" ;;
  uninstall)
    for l in "$KANATA_LABEL" "$VHID_LABEL"; do
      loaded "$l" && run sudo launchctl bootout "system/$l"
      run sudo rm -f "$PLIST_DIR/$l.plist"
    done
    say "Đã gỡ LaunchDaemon. Gỡ driver: $MANAGER/Contents/MacOS/Karabiner-VirtualHIDDevice-Manager deactivate" ;;
  *) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
