-- closeos kernel: the scheduler, the supervisor and the module loader.
-- The loader (os/loader.lua) runs it from the current generation, /gen/<id>/init.lua, and sets ROOT
-- to that folder. Each ROOT/svc/*.lua runs as a service. Everything else is a ROOT/lib module that
-- loads at its first require. An EEPROM image (tools/build.lua --eeprom) puts this file after a
-- global IMAGE that holds the modules, services and config, so it needs no disk.
local component, computer = component, computer
local pack, unpack = table.pack, table.unpack

-- The boot filesystem; nil in an EEPROM image, where no BIOS gives getBootAddress.
boot = computer.getBootAddress and component.proxy(computer.getBootAddress())
local ROOT = ROOT or "/" -- "/" when the kernel runs without the loader (tests, EEPROM)

local BACKOFF_MAX = 60 -- seconds; the restart delay doubles per crash up to this
local STABLE_AFTER = 60 -- seconds; a service that ran this long starts its backoff again from 1 s;
-- a new generation that ran this long without a kernel fault is kept (see os/loader.lua)

-- The whole file at path on disk (a filesystem proxy; default: the boot disk), or nil, reason.
function readfile(path, disk)
  disk = disk or boot
  local h, err = disk.open(path, "r")
  if not h then return nil, err end
  local buf = {}
  while true do
    local chunk = disk.read(h, math.huge)
    if not chunk then break end
    buf[#buf + 1] = chunk
  end
  disk.close(h)
  return table.concat(buf)
end

local loaded = {}

-- Loads ROOT/lib/<name>.lua once. A module that returns nil gives true, so it is not loaded again.
function require(name)
  local m = loaded[name]
  if m == nil then
    local path = ROOT .. "lib/" .. name .. ".lua"
    m = (IMAGE and IMAGE.lib[name] or assert(load(assert(readfile(path)), "=" .. path, "t", _G)))()
    if m == nil then m = true end
    loaded[name] = m
  end
  return m
end

local proxies = {} -- component type -> proxy, or false when absent; cleared when hardware changes

-- The proxy of the first component of this type, or nil.
function dev(kind)
  local p = proxies[kind]
  if p == nil then
    local addr = component.list(kind, true)()
    p = addr and component.proxy(addr) or false
    proxies[kind] = p
  end
  return p or nil
end

-- Waits up to timeout seconds (nil: forever) for a signal named filter (nil: any signal).
-- Returns the signal, or nothing on timeout. Other tasks run while this one waits.
function pull(timeout, filter) return coroutine.yield(timeout, filter) end

function sleep(seconds) coroutine.yield(seconds or 0, false) end -- false matches no signal

os.sleep = sleep -- for code copied from OpenOS

local tasks = {} -- {co, svc, wake = uptime, filter, args (first resume only), dead}
local services = {} -- {name, path, fn (EEPROM image), state, restarts, started, err}
local current -- the task that runs now

-- The services: {name, state, restarts, err}. state: starting, running, done, stopped.
function ps() return services end

local function find(name)
  for _, svc in ipairs(services) do
    if svc.name == name then return svc end
  end
  error("no service " .. tostring(name), 2)
end

-- Runs fn(...) as a new task of the calling service. A crash in it restarts the whole service.
function spawn(fn, ...)
  local t = { co = coroutine.create(fn), svc = current and current.svc, wake = 0, args = pack(...) }
  tasks[#tasks + 1] = t
  return t
end

local start

local function kill(svc)
  for _, t in ipairs(tasks) do
    if t.svc == svc then t.dead = true end
  end
end

-- Stops a service and all its tasks until restart(name) or a reboot.
function stop(name)
  local svc = find(name)
  kill(svc)
  svc.state = "stopped"
end

-- Starts a service again at once, with a fresh copy of its file.
function restart(name)
  local svc = find(name)
  kill(svc)
  svc.restarts = 0
  start(svc, 0)
end

local function crash(svc, err)
  kill(svc)
  local now = computer.uptime()
  if now - (svc.started or now) > STABLE_AFTER then svc.restarts = 0 end
  svc.restarts = svc.restarts + 1
  svc.err = err
  local delay = math.min(BACKOFF_MAX, math.floor(2 ^ (svc.restarts - 1)))
  if loaded.log then loaded.log.write(svc.name .. " crashed, restart in " .. delay .. "s: " .. err) end
  start(svc, delay)
end

-- The file is read again at each start, so a fixed service loads without a reboot.
function start(svc, delay)
  svc.state = "starting"
  local t = spawn(function()
    sleep(delay)
    local fn = svc.fn or assert(load(assert(readfile(svc.path)), "=" .. svc.path, "t", setmetatable({}, { __index = _G })))
    svc.state, svc.started = "running", computer.uptime()
    fn()
    svc.state = "done"
  end)
  t.svc = svc
end

local function resume(t, ...)
  current = t
  local ok, a, b = coroutine.resume(t.co, ...)
  current = nil
  if coroutine.status(t.co) == "dead" then
    t.dead = true
    if not ok and t.svc then
      crash(t.svc, debug.traceback(t.co, tostring(a)))
    elseif not ok then
      error(a, 0) -- a kernel task failed: a kernel fault
    end
  else
    t.wake = type(a) == "number" and computer.uptime() + a or math.huge
    t.filter = b
  end
end

local function run()
  local names = IMAGE and {} or boot.list(ROOT .. "svc") or {}
  for n in pairs(IMAGE and IMAGE.svc or {}) do names[#names + 1] = n .. ".lua" end
  table.sort(names)
  for _, f in ipairs(names) do
    if f:match("%.lua$") then
      local name = f:sub(1, -5)
      local svc = { name = name, path = ROOT .. "svc/" .. f, fn = IMAGE and IMAGE.svc[name], restarts = 0 }
      services[#services + 1] = svc
      start(svc, 0)
    end
  end
  if boot and boot.exists("/trial") then
    spawn(function() -- a new generation on trial: keep it once it ran STABLE_AFTER without a fault
      sleep(STABLE_AFTER)
      boot.remove("/trial")
    end)
  end

  while true do
    local wake = math.huge
    for _, t in ipairs(tasks) do
      if t.wake < wake then wake = t.wake end
    end
    local sig = pack(computer.pullSignal(math.max(0, wake - computer.uptime())))
    if sig[1] == "component_added" or sig[1] == "component_removed" then proxies = {} end
    local now = computer.uptime()
    for _, t in ipairs({ unpack(tasks) }) do -- a copy: tasks can spawn during this pass
      if t.dead then
      elseif t.args then
        local a = t.args
        t.args = nil
        resume(t, unpack(a, 1, a.n))
      elseif sig.n > 0 and (t.filter == nil or t.filter == sig[1]) then
        resume(t, unpack(sig, 1, sig.n))
      elseif t.wake <= now then
        resume(t)
      end
    end
    local live = {}
    for _, t in ipairs(tasks) do
      if not t.dead then live[#live + 1] = t end
    end
    tasks = live
  end
end

-- A fault in the kernel itself: keep the reason in /crash.txt and reboot instead of halting.
local _, err = xpcall(run, debug.traceback)
pcall(function()
  local h = boot.open("/crash.txt", "w")
  boot.write(h, tostring(err))
  boot.close(h)
end)
computer.shutdown(true)
