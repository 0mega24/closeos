-- bench: the same workload on closeos and OpenOS, for docs/bench.md.
--   closeos: put this file in /svc; it writes /bench.txt.
--   OpenOS:  lua <path>/bench.lua <output file>
local closeos = spawn ~= nil
local computer = computer or require("computer")
local wait, nap, task, out
if closeos then
  wait = function(name) return pull(nil, name) end
  nap = sleep
  task = spawn
  out = function(s)
    local h = boot.open("/bench.txt", "w")
    boot.write(h, s)
    boot.close(h)
  end
else
  local event, thread = require("event"), require("thread")
  local path = ...
  wait = event.pull
  nap = os.sleep
  task = function(fn) thread.create(fn):detach() end
  out = function(s)
    local f = io.open(path, "w")
    f:write(s)
    f:close()
  end
end

local function used() return math.floor((computer.totalMemory() - computer.freeMemory()) / 1024) end

-- OC has no collectgarbage: make garbage until the GC has run, and keep the lowest reading.
local function settled()
  local low = math.huge
  for _ = 1, 20 do
    for _ = 1, 50 do
      local t = {}
      for j = 1, 200 do t[j] = j end
    end
    low = math.min(low, used())
    nap(0)
  end
  return low
end

local r = { ("start uptime=%.2fs used=%dK settled=%dK"):format(computer.uptime(), used(), settled()) }
local function time(name, n, fn)
  local c0, u0 = os.clock(), computer.uptime()
  for i = 1, n do fn(i) end
  local cpu = os.clock() - c0
  r[#r + 1] = ("%-14s cpu=%.4fs (%.1f us each) wall=%.2fs"):format(name, cpu, cpu / n * 1e6, computer.uptime() - u0)
end

time("pushSignal", 200, function(i) computer.pushSignal("bench", i) end)
time("pull signal", 200, function() wait("bench") end)
time("sleep(0)", 100, function() nap(0) end)
local m0 = settled()
time("start task", 50, function() task(function() nap(1e9) end) end)
r[#r + 1] = ("50 tasks       +%dK"):format(settled() - m0)
out(table.concat(r, "\n") .. "\n")
