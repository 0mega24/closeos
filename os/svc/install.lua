-- install: copies the machine in image/ of this generation (built in by machines/installer.lua)
-- to a disk that you pick with the keyboard, and makes the EEPROM boot from it. On a disk that
-- has closeos already, the old generation stays as /previous, and /etc and /var stay as they are.
-- Needs a GPU, a screen and a keyboard.
local term, fs = require("term"), require("fs")
if not term then return end
local UP, DOWN, ENTER, Y = 200, 208, 28, 21 -- key codes

-- Waits for a key press and gives its code. any: other signals (a disk added or removed) end the
-- wait too and give nil, so the list is drawn again.
local function key(any)
  local s, _, _, code = pull(nil, not any and "key_down" or nil)
  return s == "key_down" and code or nil
end

local sel = 1
while true do
  local disks = {}
  for _, d in ipairs(fs.disks()) do
    if not d.boot and not d.readonly then disks[#disks + 1] = d end
  end
  sel = math.max(1, math.min(sel, #disks))
  local rows = { "closeos installer", "", "Up/Down: select a disk   Enter: install there", "" }
  if #disks == 0 then rows[#rows + 1] = "No writable disk. Add a hard disk, a RAID or a floppy." end
  for i, d in ipairs(disks) do
    local closeos = d.proxy.exists("/init.lua") and "  has an OS" or ""
    rows[#rows + 1] = ("%s %-16s %s  %dK of %dK used%s"):format(i == sel and ">" or " ", d.label or "(no label)",
      d.address:sub(1, 8), math.floor(d.used / 1024), math.floor(d.total / 1024), closeos)
  end
  term.draw(rows)
  local k = key(true)
  if k == UP then sel = sel - 1 elseif k == DOWN then sel = sel + 1 end
  local d = disks[sel]
  if k == ENTER and d then
    rows[#rows + 1] = ""
    rows[#rows + 1] = ("Install to %s? Y: yes, other key: no"):format(d.address:sub(1, 8))
    rows[#rows + 1] = "Its OS files are replaced; /etc and /var stay."
    term.draw(rows)
    if key() == Y then
      term.draw({ "Installing to " .. d.address:sub(1, 8) .. " ..." })
      local old = readfile("/current", d.proxy)
      if old then fs.write(d.proxy, "/previous", old) end
      fs.copy(boot, (ROOT or "/") .. "image/", d.proxy, "/", function(path) return path:match("^/etc/") or path:match("^/var/") end)
      if dev("eeprom") then dev("eeprom").setData(d.address) end -- the Lua BIOS boots this address
      term.draw({ "Installed. Remove the installer disk if you like. Reboot in 3 s." })
      sleep(3)
      computer.shutdown(true)
    end
  end
end
