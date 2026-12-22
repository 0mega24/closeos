-- dash: shows the "state" packets of every machine on the network, with their age, and the
-- round-trip time of a "ping" through each path (wired, relay, linked card).
local msg, term = require("msg"), require("term")
local machines = {} -- name -> {values, seen = uptime, via = card type, distance, rtt}
local nextping = 0

local function draw()
  local now = computer.uptime()
  local names = {}
  for n in pairs(machines) do names[#names + 1] = n end
  table.sort(names)
  local rows = { ("dash %s  up %ds  %d machines"):format(msg.name, math.floor(now), #names) }
  for _, n in ipairs(names) do
    local m = machines[n]
    rows[#rows + 1] = ("%-8s via %-7s rtt %-6s %ds ago"):format(n, m.via,
      m.rtt and math.floor(m.rtt * 1000) .. "ms" or "-", math.floor(now - m.seen))
    local keys, vals = {}, {}
    for k in pairs(m.values) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do vals[#vals + 1] = k .. "=" .. m.values[k] end
    rows[#rows + 1] = "  " .. table.concat(vals, " ")
  end
  if term then term.draw(rows) end
end

while true do
  if computer.uptime() >= nextping then
    msg.send("ping", computer.uptime())
    nextping = computer.uptime() + 5
  end
  local p = msg.recv(1)
  if p then
    local m = machines[p.name] or { values = {} }
    machines[p.name] = m
    m.seen, m.via = computer.uptime(), component.type(p.via) == "tunnel" and "linked" or "network"
    if p.kind == "state" then m.values = msg.decode(p[1]) end
    if p.kind == "pong" then m.rtt = computer.uptime() - p[1] end
  end
  draw()
end
