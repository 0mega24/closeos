-- power: reads every energy store it can find and publishes fill and rate in the status table
-- (status["power <label>"] = "73% 1.2G/1.6G +4.1k/s"). Labels: /etc/devices.lua (lib/devices).
-- Knows: RF stores (getEnergyStored/getMaxEnergyStored: Draconic pylons, most RF mods), GregTech
-- energy containers (getEnergyStored/getEnergyCapacity), the GregTech power substation
-- (getStored/getCapacity), AE2 networks (getStoredPower/getMaxStoredPower).
-- Config /etc/power.lua: { every = 5 } seconds.
local devices, status = require("devices"), require("status")
local every = (require("cfg").get("power") or {}).every or 5
local KINDS = { -- stored, capacity
  { "getEnergyStored", "getMaxEnergyStored" }, { "getEnergyStored", "getEnergyCapacity" },
  { "getStored", "getCapacity" }, { "getStoredPower", "getMaxStoredPower" },
}

local function short(n)
  for _, u in ipairs({ { 1e12, "T" }, { 1e9, "G" }, { 1e6, "M" }, { 1e3, "k" } }) do
    if math.abs(n) >= u[1] then return ("%.1f%s"):format(n / u[1], u[2]) end
  end
  return tostring(math.floor(n))
end

local last = {} -- address -> {stored, uptime}
while true do
  local seen = {}
  for _, kind in ipairs(KINDS) do
    for _, p in ipairs(devices.find(kind[1], kind[2])) do
      if not seen[p.address] then
        seen[p.address] = true
        local stored, cap = tonumber(p[kind[1]]()), tonumber(p[kind[2]]()) -- the substation gives strings
        local now, prev = computer.uptime(), last[p.address]
        local rate = prev and (stored - prev[1]) / math.max(now - prev[2], 0.05) or 0
        last[p.address] = { stored, now }
        status["power " .. devices.label(p)] = ("%d%% %s/%s %s%s/s"):format(cap > 0 and stored / cap * 100 or 0,
          short(stored), short(cap), rate >= 0 and "+" or "", short(rate))
      end
    end
  end
  sleep(every)
end
