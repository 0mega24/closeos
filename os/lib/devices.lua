-- devices: finds components by the methods they have, not by their type name. Other mods name
-- their components in ways that are hard to guess (see docs/integrations.md), but the methods stay.
--   devices.find("getEnergyStored", "getMaxEnergyStored") -> proxies that have all these methods
--   devices.label(proxy) -> the name from /etc/devices.lua ({ ["<address start>"] = "name" }), or the
--   type and the first 4 characters of the address
local cfg = require("cfg")
local devices = {}

function devices.find(...)
  local want, found = table.pack(...), {}
  for addr in component.list() do
    local methods = component.methods(addr)
    local all = true
    for i = 1, want.n do all = all and methods[want[i]] ~= nil end
    if all then found[#found + 1] = component.proxy(addr) end
  end
  table.sort(found, function(a, b) return a.address < b.address end)
  return found
end

function devices.label(p)
  for prefix, name in pairs(cfg.get("devices") or {}) do
    if p.address:sub(1, #prefix) == prefix then return name end
  end
  return p.type .. "-" .. p.address:sub(1, 4)
end

return devices
