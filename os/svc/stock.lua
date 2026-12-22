-- stock: keeps items in an AE2 network above a minimum by asking it to craft more (like NIDAS).
-- Needs an Adapter next to an ME controller or ME interface.
-- Config /etc/stock.lua:
--   { every = 10, items = { { name = "minecraft:iron_ingot", min = 512, batch = 64 }, ... } }
-- status["stock <name>"] shows the count and what it does. One craft per item at a time.
local devices, status, log = require("devices"), require("status"), require("log")
local cfg = require("cfg").get("stock") or {}
local items = cfg.items or {}
if #items == 0 then return end
local jobs = {} -- item name -> the AE2 craft request in progress

while true do
  local me = devices.find("getItemsInNetwork", "getCraftables")[1]
  for _, it in ipairs(items) do
    local key, text = "stock " .. it.name, nil
    if not me then
      text = "no ME network"
    else
      local count = 0
      for _, stack in ipairs(me.getItemsInNetwork({ name = it.name }) or {}) do count = count + stack.size end
      local job = jobs[it.name]
      if job and (job.isDone() or job.isCanceled()) then job, jobs[it.name] = nil, nil end
      if job then
        text = count .. "/" .. it.min .. " crafting"
      elseif count < it.min then
        local recipe = (me.getCraftables({ name = it.name }) or {})[1]
        if recipe then
          jobs[it.name] = recipe.request(it.batch or (it.min - count))
          log.write(("stock: craft %d %s (have %d)"):format(it.batch or (it.min - count), it.name, count))
          text = count .. "/" .. it.min .. " crafting"
        else
          text = count .. "/" .. it.min .. " no recipe"
        end
      else
        text = count .. "/" .. it.min .. " ok"
      end
    end
    status[key] = text
  end
  sleep(cfg.every or 10)
end
