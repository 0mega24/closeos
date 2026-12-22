-- alarm: turns redstone outputs on and off from values in the status table (from power, probe, sim,
-- or your own services). A value counts by the number at its start ("73% ..." is 73).
-- Config /etc/alarm.lua:
--   { every = 1, rules = { { key = "power core", below = 20, side = "top" },
--                          { key = "temp", above = 700, side = "back", color = "red" } } }
-- side: lib/rs names; color: a bundled cable color (else the plain output). On: 15 (255 bundled).
local rs, status, log = require("rs"), require("status"), require("log")
local cfg = require("cfg").get("alarm") or {}
local rules = cfg.rules or {}
if #rules == 0 then return end
local on = {} -- rule -> true while it fires

while true do
  local firing = {}
  for _, r in ipairs(rules) do
    local v = tonumber(tostring(status[r.key] or ""):match("^%-?[%d.]+"))
    local fire = v ~= nil and ((r.below and v < r.below) or (r.above and v > r.above)) or false
    if fire ~= (on[r] or false) then
      on[r] = fire
      if r.color then rs.setBundled(r.side, r.color, fire and 255 or 0) else rs.set(r.side, fire and 15 or 0) end
      log.write(("alarm %s: %s = %s"):format(fire and "on" or "off", r.key, tostring(status[r.key])))
    end
    if fire then firing[#firing + 1] = r.key end
  end
  status.alarm = #firing > 0 and table.concat(firing, ", ") or "ok"
  sleep(cfg.every or 1)
end
