-- inv: items through a transposer. Sides are numbers (bottom 0, top 1, back 2, front 3, right 4,
-- left 5; lib/rs has names). A slot is an item table {name, damage, size, label} or nil.
--   inv.count(side, "minecraft:iron_ingot")   inv.move(from, to, "minecraft:coal", 16)
local inv = {}

local function tp() return assert(dev("transposer"), "no transposer") end

-- Every item in the inventory on side: {slot = item}.
function inv.list(side)
  local t, items = tp(), {}
  for slot = 1, t.getInventorySize(side) or 0 do
    local item = t.getStackInSlot(side, slot)
    if item then items[slot] = item end
  end
  return items
end

function inv.count(side, name)
  local n = 0
  for _, item in pairs(inv.list(side)) do
    if item.name == name then n = n + item.size end
  end
  return n
end

-- Moves up to amount (default: all) items called name from side from to side to. Returns how many.
function inv.move(from, to, name, amount)
  local t, moved = tp(), 0
  amount = amount or math.huge
  for slot, item in pairs(inv.list(from)) do
    if moved >= amount then break end
    if item.name == name then moved = moved + t.transferItem(from, to, math.min(item.size, amount - moved), slot) end
  end
  return moved
end

return inv
