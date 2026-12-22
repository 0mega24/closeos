-- telemetry: posts machine state and the status table as JSON to cfg.url every cfg.every seconds.
-- Config /etc/telemetry.lua: { url = "http://host/path", every = 10, name = "boiler" }. Needs an internet card.
local cfg = require("cfg").get("telemetry")
if not (cfg and cfg.url and dev("internet")) then return end
local net, status = require("net"), require("status")

while true do
  local ok, code = pcall(net.request, cfg.url, net.json({
    name = cfg.name or computer.address(),
    uptime = computer.uptime(),
    memory = computer.freeMemory(),
    energy = computer.energy(),
    status = status,
  }), { ["Content-Type"] = "application/json" }, "POST")
  status.telemetry = ok and ("http " .. tostring(code)) or ("error: " .. tostring(code))
  sleep(cfg.every or 10)
end
