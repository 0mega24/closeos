-- log: lines to /log.txt (kept below MAX_BYTES) and the newest LINES lines in RAM.
-- The kernel writes service crashes here once a service has loaded this module.
local FILE, MAX_BYTES, LINES = "/log.txt", 16384, 20
local log = { lines = {} }

function log.write(...)
  local t = table.pack(...)
  for i = 1, t.n do t[i] = tostring(t[i]) end
  local line = ("[%7.1f] %s"):format(computer.uptime(), table.concat(t, " "))
  local lines = log.lines
  lines[#lines + 1] = line
  if #lines > LINES then table.remove(lines, 1) end
  if boot.isReadOnly() then return end
  if boot.size(FILE) > MAX_BYTES then
    boot.remove(FILE .. ".old")
    boot.rename(FILE, FILE .. ".old")
  end
  local h = boot.open(FILE, "a")
  if h then
    boot.write(h, line .. "\n")
    boot.close(h)
  end
end

return log
