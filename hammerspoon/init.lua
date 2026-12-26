-- Hammerspoon (dotfyles/hammerspoon, stow → ~/.hammerspoon)

-- Cho phép hỏi trạng thái từ terminal bằng lệnh `hs` (vd: hs -c 'return hs.accessibilityState()').
-- Đừng nạp lại config qua `hs -c`: lệnh hs bị treo vì IPC đóng giữa chừng, dùng Cmd+Option+Ctrl+R.
require("hs.ipc")

-- Tự chạy khi đăng nhập macOS
hs.autoLaunch(true)

-- Ctrl kiểu Windows/Linux ở app thường, Ctrl thật ở terminal (xem winkeys.lua)
require("winkeys").start()

-- Cmd+Option+Ctrl+R: nạp lại config sau khi sửa
hs.hotkey.bind({ "cmd", "alt", "ctrl" }, "r", hs.reload)
hs.alert.show("Hammerspoon: đã nạp config")
