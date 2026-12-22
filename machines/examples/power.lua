-- A power room monitor: fill and rate of every energy store on its Adapters, a status screen, and a
-- redstone alarm (top side) when the main store falls below 20%. Name the store in /etc/devices.lua:
-- { ["<first characters of its address>"] = "core" }.
return {
  services = { "status", "power", "alarm" },
  etc = { alarm = { rules = { { key = "power core", below = 20, side = "top" } } } },
}
