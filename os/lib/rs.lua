-- rs: names for redstone sides and bundled cable colors (redstone card, redstone I/O block).
--   rs.set("top", 15)  rs.get("left")  rs.setBundled("back", "red", 255)
local rs = {
  sides = { bottom = 0, top = 1, back = 2, front = 3, right = 4, left = 5 },
  colors = { white = 0, orange = 1, magenta = 2, lightblue = 3, yellow = 4, lime = 5, pink = 6, gray = 7,
    silver = 8, cyan = 9, purple = 10, blue = 11, brown = 12, green = 13, red = 14, black = 15 },
}

local function card() return assert(dev("redstone"), "no redstone card or block") end
local function side(s) return rs.sides[s] or tonumber(s) or error("unknown side " .. tostring(s), 3) end
local function color(c) return rs.colors[c] or tonumber(c) or error("unknown color " .. tostring(c), 3) end

function rs.set(s, level) return card().setOutput(side(s), level) end
function rs.get(s) return card().getInput(side(s)) end
function rs.setBundled(s, c, level) return card().setBundledOutput(side(s), color(c), level) end
function rs.getBundled(s, c) return card().getBundledInput(side(s), color(c)) end

return rs
