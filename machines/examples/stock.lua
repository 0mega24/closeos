-- An AE2 stocker: an Adapter next to an ME controller or interface keeps these items above min.
-- Change the item list in the machine (rebuild) or on the machine in /etc/stock.lua.
return {
  imports = { "roles/admin" },
  services = { "stock" },
  etc = { stock = { every = 10, items = {
    { name = "minecraft:iron_ingot", min = 512, batch = 64 },
    { name = "minecraft:redstone", min = 256, batch = 64 },
  } } },
}
