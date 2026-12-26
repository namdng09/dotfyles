-- winkeys: dùng Ctrl như Windows/Linux trên macOS.
-- Ở app thường, Ctrl+phím (trong danh sách KEYS) được gửi đi thành Cmd+phím: Ctrl+C copy, Ctrl+T tab mới…
-- Ở terminal (TERMINAL_APPS) / remote desktop (REMOTE_APPS) thì giữ nguyên Ctrl thật (vim, tmux, Ctrl+C dừng lệnh,
-- máy từ xa cần Ctrl).
-- Chạy sau kanata: đọc phím kanata đã gửi ra, nên home-row mods (giữ a = Ctrl) cũng hưởng luôn.
--
-- translate() là hàm thuần (không gọi hs.*) để test bằng luajit: luajit hammerspoon/test_winkeys.lua

local M = {}

-- Ctrl+<phím> → Cmd+<phím>. Không có trong danh sách thì để nguyên Ctrl
-- (ví dụ Ctrl+←/→ mà kanata dùng để chuyển Space, Ctrl+Tab đổi tab, Ctrl+Space).
M.KEYS = {
  a = true, -- chọn hết
  b = true, i = true, u = true, -- đậm, nghiêng, gạch chân
  c = true, v = true, x = true, -- copy, dán, cắt
  z = true, -- hoàn tác (Ctrl+Shift+Z: làm lại)
  s = true, o = true, n = true, p = true, -- lưu, mở, mới, in
  f = true, g = true, -- tìm, tìm tiếp
  t = true, w = true, r = true, l = true, d = true, -- tab mới, đóng tab, tải lại, thanh địa chỉ, bookmark
  k = true, -- chèn link
  ["="] = true, ["-"] = true, ["0"] = true, -- phóng to, thu nhỏ, cỡ gốc
}

-- Phím đổi riêng (khác Ctrl → Cmd đơn thuần). Khoá: "<shift?>+<phím>".
M.SPECIAL = {
  -- Ctrl+Y (làm lại kiểu Windows) → Cmd+Shift+Z
  ["y"] = { mods = { cmd = true, shift = true }, key = "z" },
  -- Ctrl+Shift+V (dán không định dạng) → Cmd+Option+Shift+V.
  -- KHÔNG để thành Cmd+Shift+V: đó là phím bật/tắt tiếng Việt của XKey.
  ["shift+v"] = { mods = { cmd = true, alt = true, shift = true }, key = "v" },
}

-- App giữ Ctrl thật (bundle ID). Xem bundle ID: osascript -e 'id of app "Tên App"'
-- Terminal: giữ Ctrl thật, thêm phím riêng TERMINAL_SPECIAL.
M.TERMINAL_APPS = {
  ["com.apple.Terminal"] = true,
  ["net.kovidgoyal.kitty"] = true,
  ["com.mitchellh.ghostty"] = true,
  ["com.googlecode.iterm2"] = true,
  ["org.alacritty"] = true,
  ["com.github.wez.wezterm"] = true,
  ["dev.warp.Warp-Stable"] = true,
}

-- Remote desktop / máy ảo: giữ nguyên mọi phím, máy bên kia tự hiểu Ctrl/Option.
M.REMOTE_APPS = {
  ["com.carriez.rustdesk"] = true,
  ["com.microsoft.rdc.macos"] = true,
  ["tv.parsec.www"] = true,
  ["com.utmapp.UTM"] = true,
  ["com.parallels.desktop.console"] = true,
  ["com.vmware.fusion"] = true,
}

-- Phím đổi riêng trong terminal. Khoá: "<mods>+<phím>".
M.TERMINAL_SPECIAL = {
  -- Option+⌫ (kanata: giữ f + h) xoá cả từ ở app thường; terminal không hiểu (trừ khi bật
  -- "Option as Meta") → gửi Ctrl+W, phím xoá từ chuẩn của shell, fish, vim, Claude Code.
  ["alt+delete"] = { mods = { ctrl = true }, key = "w" },
}

local function modsKey(flags, key)
  local t = {}
  for _, m in ipairs({ "cmd", "ctrl", "alt", "shift" }) do if flags[m] then t[#t + 1] = m end end
  t[#t + 1] = key
  return table.concat(t, "+")
end

function M.excluded(bundleID)
  return bundleID ~= nil and (M.TERMINAL_APPS[bundleID] or M.REMOTE_APPS[bundleID]) or false
end

-- flags: bảng {ctrl=, shift=, alt=, cmd=, fn=} của sự kiện phím; key: tên phím (hs.keycodes.map).
-- Trả về (mods mới, phím mới) nếu cần đổi, hoặc nil nếu giữ nguyên.
function M.translate(key, flags, bundleID)
  if bundleID and M.TERMINAL_APPS[bundleID] then
    local t = M.TERMINAL_SPECIAL[modsKey(flags, key)]
    if t then return t.mods, t.key end
    return nil
  end
  if not flags.ctrl or flags.cmd or flags.alt then return nil end -- chỉ Ctrl (± Shift)
  if M.excluded(bundleID) then return nil end
  local special = M.SPECIAL[(flags.shift and "shift+" or "") .. key]
  if special then return special.mods, special.key end
  if M.KEYS[key] then return { cmd = true, shift = flags.shift or nil }, key end
  return nil
end

-- ───────────────────────── phần chạy trong Hammerspoon ─────────────────────────
function M.start()
  local eventtap, types = hs.eventtap, hs.eventtap.event.types
  local keycodes = hs.keycodes.map
  local enabled = true

  local function frontBundle()
    local app = hs.application.frontmostApplication()
    return app and app:bundleID()
  end

  M.tap = eventtap.new({ types.keyDown, types.keyUp }, function(e)
    if not enabled then return false end
    local key = keycodes[e:getKeyCode()]
    if not key then return false end
    local mods, newKey = M.translate(key, e:getFlags(), frontBundle())
    if not mods then return false end
    -- Sửa sự kiện tại chỗ: giữ nguyên lặp phím khi giữ, keyUp khớp keyDown
    if newKey ~= key then e:setKeyCode(keycodes[newKey]) end
    e:setFlags(mods)
    return false
  end):start()

  -- macOS tự tắt event tap nếu callback chậm; kiểm tra định kỳ và bật lại.
  M.watchdog = hs.timer.doEvery(5, function()
    if enabled and not M.tap:isEnabled() then M.tap:start() end
  end)

  -- Cmd+Option+Ctrl+W: bật/tắt winkeys; Cmd+Option+Ctrl+R: nạp lại config Hammerspoon
  hs.hotkey.bind({ "cmd", "alt", "ctrl" }, "w", function()
    enabled = not enabled
    hs.alert.show(enabled and "winkeys: Ctrl = Cmd" or "winkeys: tắt (Ctrl thật)")
  end)
end

return M
