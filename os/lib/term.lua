-- term: text rows on the first screen. Only changed rows are drawn, as GPU calls are rationed.
-- Gives false when there is no GPU or screen.
local gpu, screen = dev("gpu"), dev("screen")
if not (gpu and screen) then return false end
gpu.bind(screen.address)

local term = {}
term.w, term.h = gpu.getResolution()
local shown = {} -- row -> text on screen

-- Draws rows[1..h]; rows past the end of the list become blank.
function term.draw(rows)
  for y = 1, term.h do
    local text = (rows[y] or ""):sub(1, term.w)
    text = text .. (" "):rep(term.w - #text)
    if shown[y] ~= text then
      gpu.set(1, y, text)
      shown[y] = text
    end
  end
end

return term
