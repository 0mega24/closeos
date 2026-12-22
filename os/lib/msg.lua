-- msg: messages between machines over every network card (wired or wireless) and linked card in
-- this machine. A packet is (name, id, kind, ...[, sig]):
--   name  the sender, from /etc/msg.lua (default: the start of the computer address)
--   id    in-game time * 1000 + a random number; drops copies (two relays, a rack in relay mode)
--   sig   only when /etc/msg.lua has a key: HMAC-SHA-256 of the packet with that key. Machines with a
--         key drop every packet that has no good signature or is older than WINDOW. Needs a data card.
-- OC limits: 8 values per packet (5 after name, id, kind; 4 when signed), 8192 bytes; values are nil,
-- boolean, number or string. A relay block forwards one packet per 5 ticks and drops it after 5 hops.
local c = require("cfg").get("msg") or {}
local msg = { port = c.port or 4710, name = c.name or computer.address():sub(1, 8) }
local key = c.key
local data = key and assert(dev("data"), "msg: a key needs a data card to sign packets")
local inner, outer -- the two HMAC pads of the key
if key then
  if #key > 64 then key = data.sha256(key) end
  key = key .. ("\0"):rep(64 - #key)
  local function pad(x) -- key xor x, byte by byte; Lua 5.2 has no xor operator
    return (key:gsub(".", function(ch)
      local b, r = ch:byte(), 0
      for i = 0, 7 do
        local bit = 2 ^ i
        if math.floor(b / bit) % 2 ~= math.floor(x / bit) % 2 then r = r + bit end
      end
      return string.char(r)
    end))
  end
  inner, outer = pad(0x36), pad(0x5c)
end
local WINDOW = 3600 -- in-game seconds (about 50 real seconds) that a signed packet is accepted

local seen = setmetatable({}, { __mode = "k" }) -- task -> ids it got already (each task gets each packet once)

local function each(kind, fn)
  for addr in component.list(kind, true) do fn(component.proxy(addr)) end
end

-- Opens the port again, as a network card added later starts closed.
local function open() each("modem", function(m) m.open(msg.port) end) end
open()

-- HMAC by hand: data.sha256(text, key) needs a tier 2 card, and a tier 1 card ignores the key without
-- an error. Numbers use one format: OC delivers every number as a float.
local function signature(t, first, last)
  local parts = {}
  for i = first, last do
    local v = t[i]
    parts[#parts + 1] = type(v) == "number" and ("%.17g"):format(v) or tostring(v)
  end
  return data.sha256(outer .. data.sha256(inner .. table.concat(parts, "\0")))
end

local function packet(kind, ...)
  local p = table.pack(msg.name, math.floor(os.time()) * 1000 + math.random(0, 999), kind, ...)
  if key then
    p[p.n + 1] = signature(p, 1, p.n)
    p.n = p.n + 1
  end
  return p
end

-- Sends a packet on every card, or on every card but the one with address skip.
local function sendp(p, skip)
  each("modem", function(m)
    if skip == nil or m.address ~= skip then m.broadcast(msg.port, table.unpack(p, 1, p.n)) end
  end)
  each("tunnel", function(t)
    if skip == nil or t.address ~= skip then t.send(table.unpack(p, 1, p.n)) end
  end)
end

-- Sends to every machine that one of our cards reaches.
function msg.send(kind, ...) sendp(packet(kind, ...)) end

-- Sends to the sender of packet p only (back over the card it came on).
function msg.reply(p, kind, ...)
  local q = packet(kind, ...)
  local card = component.proxy(p.via)
  if card.type == "tunnel" then card.send(table.unpack(q, 1, q.n)) else card.send(p.from, msg.port, table.unpack(q, 1, q.n)) end
end

-- Sends packet p, as it came, on every other card (for svc/relay).
function msg.forward(p) sendp(p.raw, p.via) end

-- Waits up to timeout seconds (nil: forever) for a packet. Returns
-- {name, kind, from = sender card, via = our card, distance, signed, n, [1..n] = values, raw}, or nil.
-- Each task gets each packet once. A task that is not waiting when a packet comes does not get it.
function msg.recv(timeout)
  local co = coroutine.running()
  local mine = seen[co] or { ids = {}, order = {} }
  seen[co] = mine
  local deadline = computer.uptime() + (timeout or math.huge)
  while true do
    local sig = table.pack(pull(deadline - computer.uptime()))
    local s, via, from, port, distance, name, id, kind = table.unpack(sig, 1, 8)
    if s == nil then return nil end
    if s == "component_added" then open() end
    local tunnel = s == "modem_message" and component.type(via) == "tunnel"
    if s == "modem_message" and (port == msg.port or tunnel) and type(id) == "number" and not mine.ids[id] then
      local last, good = sig.n, true
      if key then
        good = type(sig[last]) == "string" and sig[last] == signature(sig, 6, last - 1)
          and math.abs(os.time() - id / 1000) < WINDOW
        last = last - 1
      end
      if good then
        mine.ids[id] = true
        mine.order[#mine.order + 1] = id
        if #mine.order > 64 then mine.ids[table.remove(mine.order, 1)] = nil end
        local p = { name = name, kind = kind, from = from, via = via, distance = distance, signed = key ~= nil,
          n = last - 8, raw = table.pack(table.unpack(sig, 6, sig.n)) }
        for i = 9, last do p[i - 8] = sig[i] end
        return p
      end
    end
  end
end

-- Runs an admin command on machine name (its remote service) and gives the output text, or nil, reason.
function msg.request(name, line, timeout)
  local req = math.random(1, 2 ^ 30)
  msg.send("cmd", name, req, line)
  local deadline = computer.uptime() + (timeout or 5)
  while true do
    local p = msg.recv(deadline - computer.uptime())
    if not p then return nil, "no answer from " .. name end
    if p.kind == "res" and p[1] == req then return p[2] end
  end
end

-- Text for a table of string keys and string, number or boolean values: one "key=value" per line.
-- Simple to read back and safe: it is not Lua code that the receiver runs.
function msg.encode(t)
  local out = {}
  for k, v in pairs(t) do
    out[#out + 1] = tostring(k):gsub("[=\n]", "_") .. "=" .. tostring(v):gsub("\n", " ")
  end
  return table.concat(out, "\n")
end

function msg.decode(s)
  local t = {}
  for k, v in s:gmatch("([^=\n]*)=([^\n]*)") do t[k] = v end
  return t
end

return msg
