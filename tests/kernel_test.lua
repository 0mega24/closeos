-- Host tests: run init.lua against fake component/computer APIs with a virtual clock.
-- Run from the repo root: lua tests/kernel_test.lua
local failed = 0

local function check(name, ok, detail)
  print((ok and "ok   " or "FAIL ") .. name .. (ok and "" or ": " .. tostring(detail)))
  if not ok then failed = failed + 1 end
end

-- A filesystem proxy over a host folder.
local function fakefs(root)
  local handles, n = {}, 0
  return {
    type = "filesystem",
    open = function(path, mode)
      local f = io.open(root .. path, (mode or "r") .. "b")
      if not f then return nil, path end
      n = n + 1
      handles[n] = f
      return n
    end,
    read = function(h) return handles[h]:read(4096) end,
    write = function(h, s) return handles[h]:write(s) ~= nil end,
    close = function(h) handles[h]:close() handles[h] = nil end,
    list = function(path)
      local out = {}
      for f in io.popen('ls "' .. root .. path .. '" 2>/dev/null'):lines() do out[#out + 1] = f end
      return out
    end,
    isReadOnly = function() return false end,
    size = function(path)
      local f = io.open(root .. path)
      if not f then return 0 end
      local s = f:seek("end")
      f:close()
      return s
    end,
    remove = function(path) return os.remove(root .. path) ~= nil end,
    rename = function(a, b) return os.rename(root .. a, root .. b) ~= nil end,
    exists = function(path) local f = io.open(root .. path) if f then f:close() end return f ~= nil end,
    makeDirectory = function(path) return os.execute('mkdir -p "' .. root .. path .. '"') end,
  }
end

local roots = {} -- fake disks, removed at the end

-- Boots init.lua with the given /svc files until virtual time stop. signals: {{time, name, ...}}.
-- Returns the log text, the argument of computer.shutdown, and read(path) for other files.
-- nolib: boot without /lib, to show that the kernel needs no module.
local function boot(svcs, stop, signals, nolib, extra, put)
  local root = os.tmpname()
  os.remove(root)
  os.execute('mkdir -p "' .. root .. '/svc"')
  if not nolib then os.execute('cp -r os/lib "' .. root .. '/"') end
  for path, data in pairs(put or {}) do
    os.execute('mkdir -p "' .. (root .. path):match("^(.*)/") .. '"')
    local f = assert(io.open(root .. path, "w"))
    f:write(data)
    f:close()
  end
  for name, src in pairs(svcs) do
    local f = assert(io.open(root .. "/svc/" .. name .. ".lua", "w"))
    f:write(src)
    f:close()
  end
  local devices = { fs = fakefs(root) }
  for addr, d in pairs(extra or {}) do devices[addr] = d end
  local now, queue, rebooted = 0, signals or {}, nil
  local env = setmetatable({}, { __index = _G })
  env._G = env
  env.os = setmetatable({}, { __index = os })
  env.component = {
    list = function(kind)
      local k
      return function()
        repeat
          k = next(devices, k)
        until k == nil or kind == nil or devices[k].type == kind
        return k
      end
    end,
    proxy = function(addr) return devices[addr] end,
    type = function(addr) return devices[addr].type end,
    methods = function(addr)
      local m = {}
      for k, v in pairs(devices[addr]) do
        if type(v) == "function" then m[k] = true end
      end
      return m
    end,
  }
  env.computer = {
    uptime = function() return now end,
    freeMemory = function() return 65536 end,
    address = function() return "self0000-0000" end,
    getBootAddress = function() return "fs" end,
    shutdown = function(r) rebooted = r end,
    pullSignal = function(timeout)
      local s = queue[1]
      if s and s[1] <= now + timeout then
        table.remove(queue, 1)
        now = math.max(now, s[1])
        return table.unpack(s, 2)
      end
      if now + timeout > stop then error("test stop") end
      now = now + timeout
    end,
  }
  assert(loadfile("os/kernel.lua", "t", env))()
  roots[#roots + 1] = root
  local function read(path) -- "" when the file is not there
    local f = io.open(root .. path)
    local s = f and f:read("a") or ""
    if f then f:close() end
    return s
  end
  return read("/log.txt"), rebooted, read
end

local L = 'local log = require("log").write '


local function count(text, pat)
  local n = 0
  for _ in text:gmatch(pat) do n = n + 1 end
  return n
end

local log, rebooted = boot({ a = L .. 'log("tick") sleep(5) log("tock")' }, 10)
check("sleep wakes on time", log:find("[    5.0] tock", 1, true), log)
local _, _, read = boot({}, 1, nil, true)
check("boots with no modules", read("/crash.txt"):find("test stop"), read("/crash.txt"))
check("kernel fault reboots", rebooted == true, rebooted)

_, _, read = boot({ a = 'local cfg = require("cfg") cfg.save("t", { n = 1.5, s = "a\\nb", t = { true } })'
  .. ' local v = cfg.load("t") require("log").write(v.n, v.s == "a\\nb", v.t[1])' }, 1)
check("cfg save and load", read("/log.txt"):find("1.5 true true", 1, true), read("/log.txt"))

log = boot({ a = L .. 'log("run") error("boom")' }, 10)
check("crash restarts with backoff 1,2,4 s", count(log, "run\n") == 4 and log:find("[    7.0] run", 1, true), log)

log = boot({ a = L .. 'local _, v = pull(nil, "ping") log("got", v)' }, 10, { { 2, "other", "x" }, { 3, "ping", "y" } })
check("pull filters signals", log:find("[    3.0] got y", 1, true), log)

log = boot({ a = L .. 'spawn(function() sleep(1) error("child") end) log("main") sleep(100)' }, 2.5)
check("child crash restarts its service", count(log, "main\n") == 2 and log:find("[    2.0] main", 1, true), log)

log = boot({ a = L .. 'error("a down")', b = L .. 'sleep(3) log("b alive")' }, 5)
check("a crash does not stop other services", log:find("b alive"), log)

_, _, read = boot({}, 59, nil, false, nil, { ["/trial"] = "2" })
check("a new generation stays on trial for 60 s", read("/trial") == "2", read("/trial"))
_, _, read = boot({}, 61, nil, false, nil, { ["/trial"] = "2" })
check("after 60 s the kernel keeps the new generation", read("/trial") == "", read("/trial"))

log = boot({ a = L .. 'sleep(1) stop("b") sleep(5) restart("b")', b = L .. 'log("b runs") while true do sleep(1) end' }, 8)
check("stop and restart a service", count(log, "b runs") == 2 and log:find("[    6.0] b runs", 1, true), log)

-- Runs os/loader.lua on a disk with these files. Returns the ROOT the loader booted and read(path).
local function loader(files)
  local root = os.tmpname()
  os.remove(root)
  os.execute('mkdir -p "' .. root .. '/gen/aaa" "' .. root .. '/gen/bbb"')
  files["/gen/aaa/init.lua"], files["/gen/bbb/init.lua"] = "BOOTED = ROOT", "BOOTED = ROOT"
  for path, data in pairs(files) do
    local f = assert(io.open(root .. path, "w"))
    f:write(data)
    f:close()
  end
  local disk = fakefs(root)
  local env = setmetatable({ component = { proxy = function() return disk end },
    computer = { getBootAddress = function() return "fs" end, shutdown = function() end } }, { __index = _G })
  env._G = env
  assert(loadfile("os/loader.lua", "t", env))()
  local function read(path)
    local f = io.open(root .. path)
    local s = f and f:read("a")
    if f then f:close() end
    return s
  end
  return env.BOOTED, read
end

local booted, lread = loader({ ["/current"] = "aaa\n" })
check("loader boots the current generation", booted == "/gen/aaa/", booted)
booted, lread = loader({ ["/current"] = "aaa", ["/previous"] = "bbb", ["/trial"] = "2" })
check("loader counts down the trial boots", booted == "/gen/aaa/" and lread("/trial") == "1", lread("/trial"))
booted, lread = loader({ ["/current"] = "aaa", ["/previous"] = "bbb", ["/trial"] = "0" })
check("loader rolls back when the trial boots run out", booted == "/gen/bbb/" and lread("/current") == "bbb"
  and lread("/trial") == nil and lread("/bad") == "aaa", booted)
booted, lread = loader({ ["/current"] = "ccc" })
check("loader reboots, not halts, when the generation is missing", lread("/crash.txt"):find("missing /gen/ccc/init.lua", 1, true),
  lread("/crash.txt"))

local sent = {}
local modem = { type = "modem", open = function() return true end,
  broadcast = function(...) sent[#sent + 1] = table.pack(...) end }
log = boot({ a = L .. [[local msg = require("msg")
  msg.send("hello", 1)
  while true do local p = msg.recv() log("got", p.name, p.kind, p[1], p.n) end]] }, 10, {
  { 1, "modem_message", "m1", "far", 4710, 0, "b", 7, "state", "x" },
  { 2, "modem_message", "m1", "far", 4710, 0, "b", 7, "state", "x" }, -- a copy: dropped
  { 3, "modem_message", "m1", "far", 99, 0, "b", 8, "state", "y" }, -- other port: dropped
}, false, { m1 = modem })
check("msg drops copies and other ports", count(log, "got b state") == 1 and log:find("got b state x 1", 1, true), log)
check("msg send broadcasts on the port", sent[1] and sent[1][1] == 4710 and sent[1][4] == "hello" and sent[1][5] == 1,
  sent[1] and table.concat({ tostring(sent[1][1]), tostring(sent[1][4]) }, " "))

-- Two services on one machine both get a packet.
log = boot({ a = L .. 'local msg = require("msg") local p = msg.recv() log("a got", p[1])',
  b = L .. 'local msg = require("msg") local p = msg.recv() log("b got", p[1])' }, 3,
  { { 1, "modem_message", "m1", "far", 4710, 0, "x", 5, "state", "v" } }, false, { m1 = modem })
check("every service that waits gets the packet", log:find("a got v", 1, true) and log:find("b got v", 1, true), log)

-- Signed packets: a fake data card, and the same signature as msg.lua makes.
local crypto = dofile("tests/sha256.lua")
local KEY = ("long key "):rep(10) -- longer than one hash block
local fakedata = { type = "data", sha256 = crypto.sha256 }
local function signed(...)
  local t = table.pack(...)
  local parts = {}
  for i = 1, t.n do parts[i] = type(t[i]) == "number" and ("%.17g"):format(t[i]) or tostring(t[i]) end
  return crypto.hmac(KEY, table.concat(parts, "\0"))
end
local now = math.floor(os.time()) * 1000
local keyed = { ["/etc/msg.lua"] = 'return { key = "' .. KEY .. '", name = "me" }' }
log = boot({ a = L .. 'local msg = require("msg") while true do local p = msg.recv() log("got", p[1], p.signed) end' }, 5, {
  { 1, "modem_message", "m1", "far", 4710, 0, "x", now + 1, "state", "plain" },
  { 2, "modem_message", "m1", "far", 4710, 0, "x", now + 2, "state", "good", signed("x", now + 2, "state", "good") },
  { 3, "modem_message", "m1", "far", 4710, 0, "x", now + 3, "state", "bad", signed("x", now + 3, "state", "good") },
}, false, { m1 = modem, d = fakedata }, keyed)
check("with a key, only well signed packets come through", count(log, "got ") == 1 and log:find("got good true", 1, true), log)

local replies = {}
modem.send = function(to, port, ...) replies[#replies + 1] = table.pack(...) end
boot({ remote = io.open("os/svc/remote.lua"):read("a") }, 3, {
  { 1, "modem_message", "m1", "far", 4710, 0, "x", now + 4, "cmd", "me", 7, "ps" },
}, false, { m1 = modem }, { ["/etc/msg.lua"] = 'return { name = "me" }' })
check("remote refuses commands that are not signed", replies[1] and tostring(replies[1][5]):find("refused", 1, true),
  replies[1] and replies[1][5])
replies = {}
boot({ remote = io.open("os/svc/remote.lua"):read("a") }, 3, {
  { 1, "modem_message", "m1", "far", 4710, 0, "x", now + 5, "cmd", "me", 7, "ps", signed("x", now + 5, "cmd", "me", 7, "ps") },
}, false, { m1 = modem, d = fakedata }, keyed)
check("remote runs signed commands and answers", replies[1] and replies[1][4] == 7 and tostring(replies[1][5]):find("remote", 1, true),
  replies[1] and replies[1][5])

local m = loadfile("os/lib/msg.lua", "t", setmetatable({ require = function() return { get = function() end } end,
  computer = { address = function() return "abcdefgh12" end }, component = { list = function() return function() end end } },
  { __index = _G }))()
local back = m.decode(m.encode({ temp = 5, ["a=b"] = "x\ny", ok = true }))
check("msg encode and decode", back.temp == "5" and back.a_b == "x y" and back.ok == "true", m.encode({ temp = 5 }))

local net = assert(loadfile("os/lib/net.lua"))()
check("json object", net.json({ a = 1 }) == '{"a":1}', net.json({ a = 1 }))
check("json array", net.json({ 1, "x", true }) == '[1,"x",true]', net.json({ 1, "x", true }))
check("json escapes", net.json('a"\n\1') == '"a\\"\\n\\u0001"', net.json('a"\n\1'))
check("json nan is null", net.json(0 / 0) == "null", net.json(0 / 0))

-- A fake internet card that serves pages: url -> body.
local function web(pages)
  return { type = "internet", request = function(url)
    local body = pages[url]
    return { finishConnect = function() return true end, response = function() return body and 200 or 404 end,
      read = function() local b = body body = nil return b end, close = function() end }
  end }
end
local U = "http://b/m"
local upd = { ["/etc/update.lua"] = 'return { url = "' .. U .. '", every = 100 }', ["/current"] = "old" }
local reboot
_, reboot, read = boot({ update = io.open("os/svc/update.lua"):read("a") }, 5, nil, false, { net = web({ [U .. "/current"] = "new\n",
  [U .. "/gen/new/manifest.txt"] = "gen new\n5 svc/x.lua\n", [U .. "/gen/new/svc/x.lua"] = "hello" }) }, upd)
check("update installs a new generation on trial", read("/gen/new/svc/x.lua") == "hello" and read("/current") == "new"
  and read("/previous") == "old" and read("/trial") == "3", read("/log.txt"))
_, reboot, read = boot({ update = io.open("os/svc/update.lua"):read("a") }, 5, nil, false, { net = web({ [U .. "/current"] = "new\n",
  [U .. "/gen/new/manifest.txt"] = "gen new\n9 svc/x.lua\n", [U .. "/gen/new/svc/x.lua"] = "hello" }) }, upd)
check("update keeps the old generation when a file is wrong", read("/current") == "old" and read("/log.txt"):find("9", 1, true),
  read("/log.txt"))

upd["/bad"] = "new"
_, _, read = boot({ update = io.open("os/svc/update.lua"):read("a") }, 5, nil, false, { net = web({ [U .. "/current"] = "new\n",
  [U .. "/gen/new/manifest.txt"] = "gen new\n5 svc/x.lua\n", [U .. "/gen/new/svc/x.lua"] = "hello" }) }, upd)
check("update does not install a generation that failed to boot", read("/current") == "old", read("/current"))

-- Hardware services with fake mod blocks.
local dump = L .. 'sleep(2.5) local st = require("status") local ks = {} for k in pairs(st) do ks[#ks + 1] = k end'
  .. ' table.sort(ks) for _, k in ipairs(ks) do log(k .. "=" .. tostring(st[k])) end'
local pylon = { type = "draconic_rf_storage", address = "p1aa", getEnergyStored = function() return 500 end,
  getMaxEnergyStored = function() return 1000 end }
local sub_ = { type = "power_substation", address = "s1bb", getStored = function() return "2000000000000" end,
  getCapacity = function() return "4000000000000" end }
log = boot({ power = io.open("os/svc/power.lua"):read("a"), z = dump }, 3, nil, false, { p1aa = pylon, s1bb = sub_ },
  { ["/etc/devices.lua"] = 'return { p1 = "core" }' })
check("power reads RF stores and the GT substation", log:find("power core=50% 500/1.0k +0/s", 1, true)
  and log:find("power power_substation-s1bb=50% 2.0T/4.0T", 1, true), log)

local outputs = {}
local redstone = { type = "redstone", setOutput = function(side, level) outputs[#outputs + 1] = side .. ":" .. level end }
log = boot({ alarm = io.open("os/svc/alarm.lua"):read("a"),
  feed = 'local st = require("status") st.temp = "800 C" sleep(2) st.temp = 600 sleep(100)' }, 4, nil, false,
  { rs1 = redstone }, { ["/etc/alarm.lua"] = 'return { rules = { { key = "temp", above = 700, side = "top" } } }' })
check("alarm sets and clears its redstone output", table.concat(outputs, " ") == "1:15 1:0", table.concat(outputs, " "))

local requests = {}
local me = { type = "me_controller", address = "me00",
  getItemsInNetwork = function() return { { size = 10 } } end,
  getCraftables = function() return { { request = function(n)
    requests[#requests + 1] = n
    return { isDone = function() return false end, isCanceled = function() return false end }
  end } } end }
log = boot({ stock = io.open("os/svc/stock.lua"):read("a"), z = dump }, 25, nil, false, { me00 = me },
  { ["/etc/stock.lua"] = 'return { every = 1, items = { { name = "x:ingot", min = 100, batch = 64 } } }' })
check("stock asks for one craft and waits for it", #requests == 1 and requests[1] == 64
  and log:find("stock x:ingot=10/100 crafting", 1, true), table.concat(requests, ",") .. " " .. log)

for _, root in ipairs(roots) do os.execute('rm -rf "' .. root .. '"') end
os.exit(failed == 0 and 0 or 1)
