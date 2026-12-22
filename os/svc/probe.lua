-- probe: sends this machine's state and its status table to the network every cfg.every seconds
-- (kind "state", msg.encode text), and answers "ping" with "pong". Config: /etc/probe.lua.
local msg, status = require("msg"), require("status")
local cfg = require("cfg").get("probe") or {}
local every = cfg.every or 5

while true do
  local t = { mem = math.floor(computer.freeMemory() / 1024) .. "K free", up = math.floor(computer.uptime()) .. "s" }
  for k, v in pairs(status) do t[k] = v end
  msg.send("state", msg.encode(t))
  local next = computer.uptime() + every
  repeat
    local p = msg.recv(next - computer.uptime())
    if p and p.kind == "ping" then msg.reply(p, "pong", p[1]) end
  until computer.uptime() >= next
end
