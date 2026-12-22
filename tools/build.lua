-- build: makes the disk image of one machine from machines/<name>.lua. It takes only the modules
-- that the machine's services require (static `require("name")` calls only).
--   lua tools/build.lua <machine>           build/<machine>/: a disk layout, copy it onto a disk
--   lua tools/build.lua <machine> --eeprom  build/<machine>.eeprom.lua: flash it (microcontroller, drone)
-- dofile("tools/build.lua") gives the functions for the tests. Run it from the repo root.
local build = { EEPROM_MAX = 4096 }
local OS, MACHINES = "os/", "machines/"

function build.read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("a")
  f:close()
  return s
end
local read = build.read

local function sorted(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  return keys
end

local function copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copy(x) end
  return t
end

-- Merges config table from into into: tables merge key by key, anything else (lists too) replaces.
local function merge(into, from)
  for k, v in pairs(from) do
    if type(v) == "table" and type(into[k]) == "table" and v[1] == nil then merge(into[k], v) else into[k] = copy(v) end
  end
end

-- The machine definition name with its imports applied: imports first, then the machine itself,
-- so the machine wins. Services keep their first position and appear once.
-- load(name) gives a definition (default: dofile machines/<name>.lua).
function build.resolve(name, load)
  load = load or function(n) return dofile(MACHINES .. n .. ".lua") end
  local out, listed, done = { name = name, services = {}, etc = {} }, {}, {}
  local function visit(n)
    if done[n] then return end
    done[n] = true
    local def = assert(load(n), "no machine " .. n)
    for _, i in ipairs(def.imports or {}) do visit(i) end
    for _, s in ipairs(def.services or {}) do
      if not listed[s] then
        listed[s] = true
        out.services[#out.services + 1] = s
      end
    end
    merge(out.etc, def.etc or {})
    if def.payload then out.payload = def.payload end
    if def.mode then out.mode = def.mode end
  end
  visit(name)
  return out
end

-- Lua source without comments and with whitespace only where a token needs it.
function build.minify(src)
  local out, i, n = {}, 1, #src
  local gap = false -- whitespace or a comment came before the next token
  local function emit(tok)
    local p, c = (out[#out] or ""):sub(-1), tok:sub(1, 1)
    if gap and ((p:match("[%w_.]") and c:match("[%w_.]")) or (p == "-" and c == "-") or (p == "[" and c:match("[%[=]"))) then
      out[#out + 1] = " "
    end
    gap = false
    out[#out + 1] = tok
  end
  local function close(from, eq) -- end of a long bracket that opened before from
    return assert(src:find("]" .. eq .. "]", from, true), "unclosed long bracket") + #eq + 1
  end
  while i <= n do
    local c = src:sub(i, i)
    if c:match("%s") then
      gap, i = true, i + 1
    elseif src:sub(i, i + 1) == "--" then
      local eq = src:match("^%[(=*)%[", i + 2)
      i = (eq and close(i + 4 + #eq, eq) or src:find("\n", i, true) or n) + 1
      gap = true
    elseif c == '"' or c == "'" then
      local j = i + 1
      while src:sub(j, j) ~= c do
        assert(j <= n, "unclosed string")
        j = j + (src:sub(j, j) == "\\" and 2 or 1)
      end
      emit(src:sub(i, j))
      i = j + 1
    elseif src:match("^%[=*%[", i) then
      local eq = src:match("^%[(=*)%[", i)
      local j = close(i + 2 + #eq, eq)
      emit(src:sub(i, j))
      i = j + 1
    else
      emit(c)
      i = i + 1
    end
  end
  return table.concat(out)
end

local KEYWORDS = {}
for w in ("and break do else elseif end false for function goto if in local nil not or repeat return then true until while")
  :gmatch("%a+") do KEYWORDS[w] = true end

-- The global names that a chunk uses, from the listing of the host luac.
local function globals(src)
  local path = os.tmpname()
  local f = assert(io.open(path, "wb"))
  f:write(src)
  f:close()
  local p = io.popen('luac -l -l -o /dev/null "' .. path .. '" 2>&1')
  local out = p:read("a")
  local ok = p:close()
  os.remove(path)
  assert(ok, out)
  local g = {}
  for n in out:gmatch('_ENV "([%w_]+)"') do g[n] = true end
  return g
end

-- The source as tokens; whitespace is a token too, so concat gives the source back.
local function tokens(src)
  local out, i = {}, 1
  while i <= #src do
    local c, tok = src:sub(i, i), nil
    if c == '"' or c == "'" then
      local j = i + 1
      while src:sub(j, j) ~= c do j = j + (src:sub(j, j) == "\\" and 2 or 1) end
      tok = src:sub(i, j)
    elseif src:match("^%[=*%[", i) then
      local eq = src:match("^%[(=*)%[", i)
      tok = src:sub(i, select(2, src:find("]" .. eq .. "]", i, true)))
    else
      tok = src:match("^[%a_][%w_]*", i) or src:match("^0[xX][%x%.]*", i) or src:match("^%d*%.?%d+[eE][+-]?%d+", i)
        or src:match("^%d+%.?%d*", i) or src:match("^%.%d+", i) or src:match("^%s+", i)
        or src:match("^%.%.%.?", i) or src:match("^[=~<>/:]=", i) or src:match("^//", i) or src:match("^<<", i)
        or src:match("^>>", i) or src:match("^::", i) or c
    end
    out[#out + 1] = tok
    i = i + #tok
  end
  return out
end

-- Short names for the locals of a minified chunk. A name that the chunk also uses as a global
-- (`local ROOT = ROOT`) keeps its name, so renaming cannot change what a global refers to;
-- the build fails if the globals change all the same.
function build.rename(src)
  local keep, toks, stack, uses = globals(src), tokens(src), {}, {}
  local function near(i, step) -- the next token that is not whitespace
    repeat i = i + step until not (toks[i] or ""):match("^%s")
    return toks[i]
  end
  local names = {} -- token index -> true for each identifier that is a local name
  for i, t in ipairs(toks) do
    if t == "(" or t == "[" or t == "{" or t == "function" or t == "do" or t == "then" or t == "repeat" then
      stack[#stack + 1] = t
    elseif t == ")" or t == "]" or t == "}" or t == "end" or t == "until" or t == "elseif" then
      stack[#stack] = nil
    end
    local prev = near(i, -1)
    local key = stack[#stack] == "{" and near(i, 1) == "=" and (prev == "{" or prev == "," or prev == ";")
    if t:match("^[%a_][%w_]*$") and not KEYWORDS[t] and not keep[t] and prev ~= "." and prev ~= ":" and not key then
      names[i] = true
      uses[t] = (uses[t] or 0) + 1
    end
  end
  local order = {}
  for n in pairs(uses) do order[#order + 1] = n end
  table.sort(order, function(a, b) return uses[a] > uses[b] or (uses[a] == uses[b] and a < b) end)
  local map, n = {}, 0
  local ABC = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
  for _, old in ipairs(order) do
    local new
    repeat
      n = n + 1
      local k = n
      new = ""
      repeat
        new = ABC:sub((k - 1) % 52 + 1, (k - 1) % 52 + 1) .. new
        k = math.floor((k - 1) / 52)
      until k == 0
    until not (KEYWORDS[new] or keep[new])
    map[old] = new
  end
  for i in pairs(names) do toks[i] = map[toks[i]] end
  local out = table.concat(toks)
  local after = globals(out)
  for g in pairs(after) do assert(keep[g], "rename made a new global " .. g) end
  for g in pairs(keep) do assert(after[g], "rename lost the global " .. g) end
  return out
end

-- Sources of the machine's services and of every module they need, directly or through other modules.
local function sources(machine)
  local svcs, libs = {}, {}
  local function scan(src)
    for m in src:gmatch('require%(%s*"([%w_]+)"%s*%)') do
      if not libs[m] then
        libs[m] = read(OS .. "lib/" .. m .. ".lua")
        scan(libs[m])
      end
    end
  end
  for _, s in ipairs(machine.services) do
    svcs[s] = read(OS .. "svc/" .. s .. ".lua")
    scan(svcs[s])
  end
  return svcs, libs
end

local ser = dofile(OS .. "lib/cfg.lua").ser

-- Files of one generation: relative path -> content. machine.payload names another machine whose
-- disk layout goes in image/ (for the installer).
function build.disk(machine)
  local svcs, libs = sources(machine)
  local files = { ["init.lua"] = read(OS .. "kernel.lua") }
  for m, src in pairs(libs) do files["lib/" .. m .. ".lua"] = src end
  for s, src in pairs(svcs) do files["svc/" .. s .. ".lua"] = src end
  for name, t in pairs(machine.etc or {}) do files["etc/" .. name .. ".lua"] = "return " .. ser(t) end
  if machine.payload then
    for path, src in pairs(build.layout(build.resolve(machine.payload))) do files["image/" .. path] = src end
  end
  return files
end

-- Generation id: FNV-1a (32 bits) of every path and content, so the same input gives the same id.
function build.id(files)
  local h = 2166136261
  for _, path in ipairs(sorted(files)) do
    local data = path .. "\0" .. files[path] .. "\0"
    for i = 1, #data do h = ((h ~ data:byte(i)) * 16777619) & 0xffffffff end
  end
  return ("%08x"):format(h)
end

-- A whole disk: the loader as /init.lua, the generation in gen/<id>/ with a manifest ("gen <id>",
-- then "<size> <path>" per file, for the update service), and current naming it.
function build.layout(machine)
  local files = build.disk(machine)
  local id = build.id(files)
  local out = { ["init.lua"] = read(OS .. "loader.lua"), current = id }
  local lines = { "gen " .. id }
  for _, path in ipairs(sorted(files)) do
    out["gen/" .. id .. "/" .. path] = files[path]
    lines[#lines + 1] = #files[path] .. " " .. path
  end
  out["gen/" .. id .. "/manifest.txt"] = table.concat(lines, "\n") .. "\n"
  return out
end

local function fits(img)
  img = build.rename(img)
  assert(load(img, "=eeprom"))
  if #img > build.EEPROM_MAX then
    error(("EEPROM image is %d bytes, the limit is %d"):format(#img, build.EEPROM_MAX), 0)
  end
  return img
end

-- mode = "mcu": one task from os/mcu/ and the mcu runtime, without the kernel.
local function mcu(machine)
  local task = machine.services
  if #task ~= 1 then error("an mcu machine runs one task, not " .. #task, 0) end
  local src = read(OS .. "mcu/" .. task[1] .. ".lua")
  local on = { key = ((machine.etc or {}).msg or {}).key ~= nil, recv = src:find("recv%(") ~= nil }
  local runtime = read(OS .. "mcu.lua"):gsub("\n%s*%-%- @if (%w+)\n(.-\n)%s*%-%- @end\n", function(x, part)
    assert(on[x] ~= nil, "mcu.lua: unknown @if " .. x)
    return "\n" .. (on[x] and part or "")
  end):gsub("\n%-%- @task\n", function()
    return "\nlocal function task(...)\n" .. src .. "\nend\n"
  end)
  return fits(build.minify(("local CFG, NAME = %s, %q\n%s"):format(ser(machine.etc or {}), task[1], runtime)))
end

-- One minified file: IMAGE (modules, services, config) and then the kernel. Errors when too big.
function build.eeprom(machine)
  if machine.mode == "mcu" then return mcu(machine) end
  local svcs, libs = sources(machine)
  local parts = { "IMAGE={lib={},svc={},etc=" .. ser(machine.etc or {}) .. "}" }
  for _, m in ipairs(sorted(libs)) do parts[#parts + 1] = ("IMAGE.lib[%q]=function(...)\n%s\nend"):format(m, libs[m]) end
  for _, s in ipairs(sorted(svcs)) do parts[#parts + 1] = ("IMAGE.svc[%q]=function(...)\n%s\nend"):format(s, svcs[s]) end
  parts[#parts + 1] = read(OS .. "kernel.lua")
  return fits(build.minify(table.concat(parts, "\n")))
end

local function main(name, flag)
  assert(name, "usage: lua tools/build.lua <machine> [--eeprom]")
  local machine = build.resolve(name)
  if flag == "--eeprom" or machine.mode == "mcu" then
    local img = build.eeprom(machine)
    local path = "build/" .. name .. ".eeprom.lua"
    os.execute('mkdir -p "' .. path:match("^(.*)/") .. '"')
    local f = assert(io.open(path, "wb"))
    f:write(img)
    f:close()
    print(("%s: %d of %d bytes"):format(path, #img, build.EEPROM_MAX))
    return
  end
  local out = "build/" .. name
  os.execute('rm -rf "' .. out .. '"')
  local files = build.layout(machine)
  local total = 0
  for _, path in ipairs(sorted(files)) do
    local src = files[path]
    local dir = (out .. "/" .. path):match("^(.*)/")
    os.execute('mkdir -p "' .. dir .. '"')
    local f = assert(io.open(out .. "/" .. path, "wb"))
    f:write(src)
    f:close()
    total = total + #src
  end
  print(("%s/: generation %s, %d files, %d bytes"):format(out, files.current, #sorted(files), total))
end

if arg and arg[0] and arg[0]:match("build%.lua$") then
  main(...)
else
  return build
end
