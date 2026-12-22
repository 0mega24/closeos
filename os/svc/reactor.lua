-- reactor: keeps a Big/Extreme Reactors energy buffer between low and high (/etc/reactor.lua)
-- by turning the reactor on and off. Does nothing when no reactor is connected.
local r = dev("br_reactor")
if not r then return end
local cfg = require("cfg").get("reactor") or {}
local log, status = require("log").write, require("status")
local low, high = cfg.low or 0.2, cfg.high or 0.8

while true do
  local cap = r.getEnergyCapacity and r.getEnergyCapacity() or 1e7 -- old Big Reactors: fixed 10M RF
  local fill = r.getEnergyStored() / cap
  if fill < low and not r.getActive() then
    r.setActive(true)
    log("reactor on at " .. math.floor(fill * 100) .. "%")
  elseif fill > high and r.getActive() then
    r.setActive(false)
    log("reactor off at " .. math.floor(fill * 100) .. "%")
  end
  status.reactor = ("%s  buffer %d%%  fuel %dC"):format(r.getActive() and "on" or "off",
    math.floor(fill * 100), math.floor(r.getFuelTemperature()))
  sleep(1)
end
