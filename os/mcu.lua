-- closeos mcu runtime: runs one task (os/mcu/<task>.lua) from an EEPROM, for microcontrollers,
-- drones and computers without a disk. The builder puts CFG (the machine's etc) and NAME (the task)
-- before this file, and the task as a function at "-- @task". No scheduler, no modules, no disk.
-- The task sees these locals: cfg (etc.<task>), name, dev, pull, sleep, send, recv.
-- Packets are those of lib/msg, so dash, relay and the console of other machines work with it.
-- Every byte counts here (4096 for all), so all names are locals (the builder shortens local
-- names, not global ones), and the builder leaves out each "-- @if <x>" ... "-- @end" part that
-- the machine does not use: key (it has a msg key), recv (its task calls recv).
local list, invoke, proxy = component.list, component.invoke, component.proxy
local uptime, pullSignal = computer.uptime, computer.pullSignal
local pack, unpack, concat, floor = table.pack, table.unpack, table.concat, math.floor
local m = CFG.msg or {}
local key, port = m.key, m.port or 4710
local cfg, name = CFG[NAME] or {}, m.name or computer.address():sub(1, 8)

local function dev(t)
  local a = list(t)()
  return a and proxy(a)
end

-- Waits up to timeout seconds (nil: forever) for a signal named f (nil: any); nothing on timeout.
local function pull(timeout, f)
  local deadline = uptime() + (timeout or math.huge)
  repeat
    local s = pack(pullSignal(deadline - uptime()))
    if s[1] and (f == nil or s[1] == f) then return unpack(s, 1, s.n) end
  until uptime() >= deadline
end
local function sleep(s) pull(s, false) end -- false matches no signal

-- @if key
local data = assert(dev("data"), "no data card")
if #key > 64 then key = data.sha256(key) end
key = key .. ("\0"):rep(64 - #key)
local function pad(x) -- key xor x, for the HMAC (see lib/msg)
  return (key:gsub(".", function(c)
    local b, r = c:byte(), 0
    for i = 0, 7 do
      local v = 2 ^ i
      if floor(b / v) % 2 ~= floor(x / v) % 2 then r = r + v end
    end
    return string.char(r)
  end))
end
local inner, outer = pad(0x36), pad(0x5c)
local function sign(t, a, b) -- as lib/msg: every number in one format
  local p = {}
  for i = a, b do p[#p + 1] = type(t[i]) == "number" and ("%.17g"):format(t[i]) or tostring(t[i]) end
  return data.sha256(outer .. data.sha256(inner .. concat(p, "\0")))
end
-- @end

-- Sends (name, id, kind, ...[, sig]) on every network and linked card.
local function send(kind, ...)
  local p = pack(name, floor(os.time()) * 1000 + math.random(0, 999), kind, ...)
  -- @if key
  p.n = p.n + 1
  p[p.n] = sign(p, 1, p.n - 1)
  -- @end
  for a, t in list() do
    if t == "modem" then invoke(a, "broadcast", port, unpack(p, 1, p.n))
    elseif t == "tunnel" then invoke(a, "send", unpack(p, 1, p.n)) end
  end
end

-- @if recv
local seen, nseen = {}, 0
for a in list("modem") do invoke(a, "open", port) end -- only to receive: broadcast needs no open port

-- Waits up to timeout seconds for a packet: {name, kind, trusted, values...}, or nil.
-- With a key, packets without a good signature or older than 3600 game seconds are dropped.
-- trusted: signed, or over a linked card (it has one pair only, so no stranger can send on it).
local function recv(timeout)
  local deadline = uptime() + (timeout or math.huge)
  while true do
    local s = pack(pull(deadline - uptime(), "modem_message"))
    if not s[1] then return end
    local linked, id, last = component.type(s[2]) == "tunnel", s[7], s.n
    if (s[4] == port or linked) and type(id) == "number" and not seen[id]
      and (not key or s[last] == sign(s, 6, last - 1) and math.abs(os.time() - id / 1000) < 3600) then
      if nseen > 64 then seen, nseen = {}, 0 end
      seen[id], nseen = true, nseen + 1
      return { name = s[6], kind = s[8], trusted = key or linked, unpack(s, 9, key and last - 1 or last) }
    end
  end
end
-- @end

-- @task

-- The supervisor: a task that fails sends ("err", text) and starts again after 1, 2, 4 ... 60 s.
-- A task that returns turns the machine off.
local wait = 1
while true do
  local t = uptime()
  local ok, err = pcall(task)
  if ok then computer.shutdown() end
  pcall(send, "err", tostring(err))
  if uptime() - t > 60 then wait = 1 end
  sleep(wait)
  wait = math.min(wait * 2, 60)
end
