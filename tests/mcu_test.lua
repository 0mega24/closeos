-- Host tests for the mcu mode (os/mcu.lua, os/mcu/*): EEPROM images run with fake components and a
-- virtual clock. Run from the repo root: lua tests/mcu_test.lua
local build = dofile("tools/build.lua")
local failed = 0

local function check(name, ok, detail)
  print((ok and "ok   " or "FAIL ") .. name .. (ok and "" or ": " .. tostring(detail)))
  if not ok then failed = failed + 1 end
end

local crypto = dofile("tests/sha256.lua")
local LONG = ("long key "):rep(10) -- longer than one hash block
local TIME = 1000 -- os.time() in the fake game

-- The signature that lib/msg.lua makes and checks, for packet fields name, id, kind, values...
local function sig(key, ...)
  local t = table.pack(...)
  for i = 1, t.n do t[i] = type(t[i]) == "number" and ("%.17g"):format(t[i]) or tostring(t[i]) end
  return crypto.hmac(key, table.concat(t, "\0"))
end

-- Runs the EEPROM image of machine until virtual time stop. devices: address -> proxy (with type).
-- Returns the packets sent ({time, values...}) and whether the machine turned off.
local function run(machine, stop, signals, devices)
  local now, queue, sent, off = 0, signals or {}, {}, false
  devices = devices or {}
  devices.m1 = { type = "modem", open = function() end,
    broadcast = function(...) sent[#sent + 1] = table.pack(now, ...) end }
  local env = setmetatable({}, { __index = _G })
  env._G = env
  env.os = setmetatable({ time = function() return TIME end }, { __index = os })
  env.component = {
    list = function(kind)
      local k
      return function()
        repeat k = next(devices, k) until k == nil or kind == nil or devices[k].type == kind
        if k then return k, devices[k].type end
      end
    end,
    proxy = function(a) return devices[a] end,
    type = function(a) return devices[a].type end,
    invoke = function(a, m, ...) return devices[a][m](...) end,
  }
  env.computer = {
    uptime = function() return now end,
    energy = function() return 500 end,
    address = function() return "mcu00000-0000" end,
    shutdown = function() off = true error("test off") end,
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
  local fn = assert(load(build.eeprom(machine), "=mcu", "t", env))
  local _, err = pcall(fn)
  assert(tostring(err):find("test "), err)
  return sent, off
end

local data = { type = "data", sha256 = crypto.sha256 }
local red = { type = "redstone", getInput = function() return 7 end }
local sensor = { mode = "mcu", services = { "sensor" }, etc = { msg = { name = "s1", key = "k" },
  sensor = { every = 5, values = { level = { "redstone", "getInput", 1 } } } } }

local sent, states = run(sensor, 5.5, nil, { d1 = data, r1 = red }), {}
for _, q in ipairs(sent) do if q[5] == "state" then states[#states + 1] = q end end
local p = states[1]
check("sensor sends a signed state packet every 5 s", #states == 2 and states[2][1] == 5 and p[2] == 4710
  and p[3] == "s1" and p[5] == "state" and p[6]:find("level=7", 1, true) and p[6]:find("energy=500", 1, true)
  and p[7] == sig("k", "s1", p[4], "state", p[6]), p and table.concat(p, " ", 2, p.n))

sent = run(sensor, 8, nil, { d1 = data })
local times = {}
for i, q in ipairs(sent) do times[i] = q[5] == "err" and q[1] end
check("a failing task restarts after 1, 2, 4 s and reports each error", table.concat(times, ",") == "0,1,3,7",
  table.concat(times, ","))

local set = {}
local rs = { type = "redstone", setOutput = function(side, level) set[#set + 1] = side .. ":" .. level end }
local switch = { mode = "mcu", services = { "switch" }, etc = { msg = { name = "door", key = LONG } } }
local id = TIME * 1000 + 1
run(switch, 10, {
  { 1, "modem_message", "m1", "far", 4710, 3, "hub", id, "rs", "door", 1, 15 }, -- no signature: ignored
  { 2, "modem_message", "m1", "far", 4710, 3, "hub", id + 1, "rs", "door", 1, 15, sig(LONG, "hub", id + 1, "rs", "door", 1, 15) },
  { 3, "modem_message", "m1", "far", 4710, 3, "hub", id + 1, "rs", "door", 1, 15, sig(LONG, "hub", id + 1, "rs", "door", 1, 15) },
  { 4, "modem_message", "m1", "far", 4710, 3, "hub", id + 2, "rs", "lamp", 2, 15, sig(LONG, "hub", id + 2, "rs", "lamp", 2, 15) },
}, { d1 = data, r1 = rs })
check("switch obeys signed packets for its name once", table.concat(set, " ") == "1:15", table.concat(set, " "))

set = {}
switch.etc.msg.key = nil
run(switch, 10, {
  { 1, "modem_message", "m1", "far", 4710, 3, "hub", id, "rs", "door", 1, 15 }, -- network, no key: ignored
  { 2, "modem_message", "t1", "pair", 0, 0, "hub", id + 1, "rs", "door", 3, 9 }, -- linked card: obeyed
}, { r1 = rs, t1 = { type = "tunnel", send = function() end } })
check("switch without a key obeys the linked card only", table.concat(set, " ") == "3:9", table.concat(set, " "))

local img = build.eeprom(sensor)
check("mcu image is small", #img < 1800, #img)
local ok, err = pcall(build.eeprom, { mode = "mcu", services = { "sensor", "switch" } })
check("mcu image takes one task", not ok and tostring(err):find("one task"), err)
ok, err = pcall(build.eeprom, { mode = "mcu", services = { "sensor" }, etc = { sensor = { pad = ("x"):rep(4000) } } })
check("too big mcu image fails", not ok and tostring(err):find("bytes"), err)

os.exit(failed == 0 and 0 or 1)
