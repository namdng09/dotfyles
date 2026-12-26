-- Test winkeys.translate() không cần Hammerspoon: luajit hammerspoon/test_winkeys.lua
package.path = arg[0]:gsub("[^/]+$", "") .. "?.lua;" .. package.path
local W = require("winkeys")

local fails, n = 0, 0
local function mods_str(m)
  if not m then return "nil" end
  local t = {}
  for _, k in ipairs({ "cmd", "ctrl", "alt", "shift" }) do if m[k] then t[#t + 1] = k end end
  return table.concat(t, "+")
end
local function check(desc, key, flags, app, wantMods, wantKey)
  n = n + 1
  local mods, k = W.translate(key, flags, app)
  local got = mods and (mods_str(mods) .. " " .. k) or "nil"
  local want = wantMods and (wantMods .. " " .. (wantKey or key)) or "nil"
  if got ~= want then
    fails = fails + 1
    print(("FAIL %-40s got %-18s want %s"):format(desc, got, want))
  end
end

local chrome, kitty, term, rd = "com.google.Chrome", "net.kovidgoyal.kitty", "com.apple.Terminal", "com.carriez.rustdesk"

check("Ctrl+C ở Chrome → Cmd+C", "c", { ctrl = true }, chrome, "cmd")
check("Ctrl+V ở Chrome → Cmd+V", "v", { ctrl = true }, chrome, "cmd")
check("Ctrl+Shift+T → Cmd+Shift+T", "t", { ctrl = true, shift = true }, chrome, "cmd+shift")
check("Ctrl+Shift+Z → Cmd+Shift+Z", "z", { ctrl = true, shift = true }, chrome, "cmd+shift")
check("Ctrl+Y → Cmd+Shift+Z", "y", { ctrl = true }, chrome, "cmd+shift", "z")
check("Ctrl+Shift+V → Cmd+Opt+Shift+V (không đụng XKey)", "v", { ctrl = true, shift = true }, chrome, "cmd+alt+shift")
check("Ctrl+= phóng to", "=", { ctrl = true }, chrome, "cmd")
check("Ctrl+C ở kitty giữ nguyên", "c", { ctrl = true }, kitty, nil)
check("Ctrl+A ở Terminal giữ nguyên (tmux)", "a", { ctrl = true }, term, nil)
check("Ctrl+C ở RustDesk giữ nguyên", "c", { ctrl = true }, rd, nil)
check("Ctrl+← (chuyển Space) giữ nguyên", "left", { ctrl = true }, chrome, nil)
check("Ctrl+Tab giữ nguyên", "tab", { ctrl = true }, chrome, nil)
check("Ctrl+Space giữ nguyên", "space", { ctrl = true }, chrome, nil)
check("Ctrl+E (không trong danh sách) giữ nguyên", "e", { ctrl = true }, chrome, nil)
check("Cmd+C thật giữ nguyên", "c", { cmd = true }, chrome, nil)
check("Cmd+Shift+V (XKey) giữ nguyên", "v", { cmd = true, shift = true }, chrome, nil)
check("Ctrl+Cmd+Q giữ nguyên", "q", { ctrl = true, cmd = true }, chrome, nil)
check("Ctrl+Opt+C giữ nguyên", "c", { ctrl = true, alt = true }, chrome, nil)
check("chữ c không mod giữ nguyên", "c", {}, chrome, nil)
check("không biết app → vẫn đổi", "c", { ctrl = true }, nil, "cmd")

check("Option+⌫ ở Terminal → Ctrl+W", "delete", { alt = true }, term, "ctrl", "w")
check("Option+⌫ ở kitty → Ctrl+W", "delete", { alt = true }, kitty, "ctrl", "w")
check("Option+⌫ ở Chrome giữ nguyên (đã xoá từ)", "delete", { alt = true }, chrome, nil)
check("Option+⌫ ở RustDesk giữ nguyên", "delete", { alt = true }, rd, nil)
check("Option+Shift+⌫ ở Terminal giữ nguyên", "delete", { alt = true, shift = true }, term, nil)
check("⌫ thường ở Terminal giữ nguyên", "delete", {}, term, nil)
check("Ctrl+W ở Terminal giữ nguyên", "w", { ctrl = true }, term, nil)

print(("%d/%d ca đạt"):format(n - fails, n))
os.exit(fails == 0 and 0 or 1)
