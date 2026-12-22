-- status: shows memory, energy, services, published values and the newest log lines on the screen.
local term = require("term")
if not term then return end
local log, status = require("log"), require("status")

while true do
  local total = computer.totalMemory()
  local rows = {
    ("closeos  up %ds  mem %d/%dK  energy %d"):format(math.floor(computer.uptime()),
      math.floor((total - computer.freeMemory()) / 1024), math.floor(total / 1024), math.floor(computer.energy())),
    "",
  }
  for _, s in ipairs(ps()) do rows[#rows + 1] = ("%-12s %-10s restarts %d"):format(s.name, s.state, s.restarts) end
  local keys = {}
  for k in pairs(status) do keys[#keys + 1] = k end
  table.sort(keys)
  if #keys > 0 then rows[#rows + 1] = "" end
  for _, k in ipairs(keys) do rows[#rows + 1] = ("%-12s %s"):format(k, tostring(status[k])) end
  rows[#rows + 1] = ""
  local lines = log.lines
  for i = math.max(1, #lines - (term.h - #rows) + 1), #lines do rows[#rows + 1] = lines[i]:match("[^\n]*") end
  term.draw(rows)
  sleep(1)
end
