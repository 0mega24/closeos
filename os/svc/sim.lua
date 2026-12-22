-- sim: made-up sensor values for demos in Ocelot, where no other mods are. Writes the keys of
-- /etc/sim.lua ({temp = {base, swing, period}}) to the status table every second.
local status = require("status")
local cfg = require("cfg").get("sim") or { level = { 50, 40, 30 } }

while true do
  local t = computer.uptime()
  for k, w in pairs(cfg) do
    status[k] = math.floor(w[1] + w[2] * math.sin(2 * math.pi * t / w[3]))
  end
  sleep(1)
end
