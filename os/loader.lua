-- closeos loader: /init.lua on the disk. It boots the current generation, /gen/<id>/init.lua.
-- An update writes /trial with the number of boots the new generation gets. The kernel removes
-- /trial when the generation ran 60 s without a kernel fault. When the boots run out first, the
-- loader goes back to /previous and names the failed one in /bad. Updates do not replace this file, so keep it small and plain.
local fs = component.proxy(computer.getBootAddress())

local function read(path)
  local h = fs.open(path, "r")
  if not h then return nil end
  local buf = {}
  while true do
    local chunk = fs.read(h, math.huge)
    if not chunk then break end
    buf[#buf + 1] = chunk
  end
  fs.close(h)
  return table.concat(buf)
end

local function write(path, s)
  local h = fs.open(path, "w")
  fs.write(h, s)
  fs.close(h)
end

local cur = assert(read("/current"), "closeos: no /current on the boot disk"):match("%w+")
local tries = tonumber(read("/trial") or "")
if tries then
  local prev = (read("/previous") or ""):match("%w+")
  if tries < 1 and prev then
    write("/bad", cur) -- the update service does not install this one again
    write("/current", prev)
    fs.remove("/trial")
    cur = prev
  else
    write("/trial", tostring(tries - 1))
  end
end

ROOT = "/gen/" .. cur .. "/" -- the kernel loads lib/ and svc/ from here
local path = ROOT .. "init.lua"
local _, err = pcall(function() assert(load(assert(read(path), "missing " .. path), "=" .. path, "t", _G))() end)
-- The kernel does not return; it failed before its own handler ran (a broken generation).
-- Reboot rather than halt, so a generation on trial uses up its boots and rolls back.
write("/crash.txt", "loader: " .. tostring(err))
computer.shutdown(true)
