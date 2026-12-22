-- update: keeps this machine on the newest generation that a build server offers.
-- Config /etc/update.lua or the machine definition: { url = "http://host:port/<machine>", every = 60 }.
-- The URL serves build/<machine>/ from `make image` (any static web server works).
-- Each check reads <url>/current. When it names another generation, the service downloads
-- <url>/gen/<id>/manifest.txt and every file in it, checks the sizes, then makes it /current with
-- /trial = 3 and reboots. The loader goes back to /previous if the new one does not boot, and
-- writes it to /bad; this service does not install a generation named in /bad again.
-- Needs an internet card.
local cfg = require("cfg").get("update")
if not (cfg and cfg.url and dev("internet")) then return end
local net, fs, log, status = require("net"), require("fs"), require("log"), require("status")
local KEEP_TRIES = 3

local function get(path)
  local code, body = net.request(cfg.url .. path)
  if code ~= 200 then error(("GET %s: HTTP %s"):format(path, tostring(code)), 0) end
  return body
end

-- Removes every generation but these two, so the disk does not fill up.
local function prune(keep1, keep2)
  for _, name in ipairs(boot.list("/gen") or {}) do
    local id = name:gsub("/$", "")
    if id ~= keep1 and id ~= keep2 then boot.remove("/gen/" .. id) end
  end
end

local function check()
  local cur = (readfile("/current") or ""):match("%w+")
  local id = get("/current"):match("%w+")
  if not id or id == cur then return "up to date (" .. tostring(cur) .. ")" end
  if id == (readfile("/bad") or ""):match("%w+") then return "skips " .. id .. ": it failed to boot here" end
  local manifest = get("/gen/" .. id .. "/manifest.txt")
  local dir = "/gen/" .. id .. "/"
  for size, path in manifest:gmatch("(%d+) ([^\n]+)") do
    local data = get("/gen/" .. id .. "/" .. path)
    if #data ~= tonumber(size) then error(("%s: %d bytes, the manifest says %s"):format(path, #data, size), 0) end
    fs.write(boot, dir .. path, data)
  end
  fs.write(boot, dir .. "manifest.txt", manifest)
  prune(id, cur)
  if cur then fs.write(boot, "/previous", cur) end
  fs.write(boot, "/trial", tostring(KEEP_TRIES))
  fs.write(boot, "/current", id)
  log.write("update: " .. tostring(cur) .. " -> " .. id .. ", rebooting")
  sleep(1) -- let the log and status show it
  computer.shutdown(true)
end

while true do
  local ok, result = pcall(check)
  status.update = ok and result or ("error: " .. tostring(result))
  if not ok then log.write("update: " .. tostring(result)) end
  sleep(cfg.every or 60)
end
