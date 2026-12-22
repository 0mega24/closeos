-- console: an admin shell on the screen and keyboard. Type `help` for the commands (lib/admin.lua);
-- `remote <machine> <command>` runs a command on another machine (see svc/remote.lua); any other
-- line runs as Lua (`=expr` shows a value). It owns the screen: use it in place of `status`.
-- Keys: Enter runs the line, Backspace, Up/Down go through the history.
local term = require("term")
if not (term and dev("keyboard")) then return end
local admin, cfg = require("admin"), require("cfg")

local lines, history, input, hpos = {}, {}, "", 0
local MAX_LINES = 200
local BS, ENTER, UP, DOWN = 14, 28, 200, 208 -- key codes

-- Adds text to the output, cut into lines of the screen width.
local function out(...)
  local t = table.pack(...)
  for i = 1, t.n do t[i] = tostring(t[i]) end
  for whole in (table.concat(t, " ") .. "\n"):gmatch("([^\n]*)\n") do
    local line = whole
    repeat
      lines[#lines + 1] = line:sub(1, term.w)
      line = line:sub(term.w + 1)
    until line == ""
  end
  while #lines > MAX_LINES do table.remove(lines, 1) end
end

local function draw()
  local total = computer.totalMemory()
  local rows = { ("closeos  up %ds  mem %d/%dK  energy %d"):format(math.floor(computer.uptime()),
    math.floor((total - computer.freeMemory()) / 1024), math.floor(total / 1024), math.floor(computer.energy())) }
  for i = math.max(1, #lines - term.h + 3), #lines do rows[#rows + 1] = lines[i] end
  for y = #rows + 1, term.h - 1 do rows[y] = "" end
  local prompt = "> " .. input
  rows[term.h] = prompt:sub(math.max(1, #prompt - term.w + 2)) .. "_"
  term.draw(rows)
end

admin.commands.remote = { "<machine> <cmd>", "run a command there", function(o, name, ...)
  local msg = require("msg")
  local text, err = msg.request(name, table.concat({ ... }, " "), 5)
  o(text or ("error: " .. tostring(err)))
end }

local env = setmetatable({ print = out }, { __index = _G })

local function lua(line)
  local fn, err = load("return " .. line:gsub("^=", ""), "=console", "t", env)
  if not fn then fn, err = load(line, "=console", "t", env) end
  if not fn then return out("error: " .. err) end
  local r = table.pack(pcall(fn))
  if not r[1] then return out("error: " .. tostring(r[2])) end
  for i = 2, r.n do
    local v = r[i]
    out(type(v) == "table" and select(2, pcall(cfg.ser, v)) or tostring(v))
  end
end

out("closeos console. Type help.")
while true do
  draw()
  local _, _, char, code = pull(1, "key_down") -- the 1 s timeout keeps the header current
  if code == ENTER then
    if input ~= "" then
      history[#history + 1] = input
      out("> " .. input)
      if not admin.run(input, out) then lua(input) end
    end
    input, hpos = "", #history + 1
  elseif code == BS then
    input = input:sub(1, -2)
  elseif code == UP or code == DOWN then
    hpos = math.max(1, math.min(#history + 1, hpos + (code == UP and -1 or 1)))
    input = history[hpos] or ""
  elseif char and char >= 32 and char < 127 then
    input = input .. string.char(char)
  end
end
