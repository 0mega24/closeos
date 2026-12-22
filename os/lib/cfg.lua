-- cfg: config tables, and state in /var/<name>.lua that survives reboots and updates.
local cfg = {}

local function eval(path)
  local src = readfile(path)
  return src and assert(load(src, "=" .. path, "t", {}))() or nil
end

-- The config table <name>: /etc/<name>.lua on the disk (your changes, kept over updates), else the
-- one the machine definition built into the generation (ROOT/etc), else nil.
function cfg.get(name)
  if IMAGE then return IMAGE.etc[name] end
  return eval("/etc/" .. name .. ".lua") or eval((ROOT or "/") .. "etc/" .. name .. ".lua")
end

-- The table saved with cfg.save, or nil. The .tmp copy is there when a reboot came during save.
function cfg.load(name)
  local path = "/var/" .. name .. ".lua"
  return eval(path) or eval(path .. ".tmp")
end

-- Lua source for v; tools/build.lua writes /etc files with it too.
function cfg.ser(v)
  local t = type(v)
  if t == "table" then
    local list, out, n = {}, {}, 1
    while v[n] ~= nil do -- the list part, in order and without keys
      list[n] = cfg.ser(v[n])
      n = n + 1
    end
    for k, x in pairs(v) do
      if not (type(k) == "number" and k >= 1 and k < n and k % 1 == 0) then
        -- name=, when Lua takes the key without brackets (not for keywords such as end)
        local bare = type(k) == "string" and k:match("^[%a_][%w_]*$") and load("return{" .. k .. "=0}")
        out[#out + 1] = (bare and k or "[" .. cfg.ser(k) .. "]") .. "=" .. cfg.ser(x)
      end
    end
    table.sort(out) -- the same table always gives the same text (generation ids depend on it)
    for _, s in ipairs(out) do list[#list + 1] = s end
    return "{" .. table.concat(list, ",") .. "}"
  elseif t == "string" then
    return ("%q"):format(v)
  elseif t == "number" then
    if v ~= v then return "0/0" end
    if v == math.huge then return "1/0" end
    if v == -math.huge then return "-1/0" end
    local s = ("%.14g"):format(v) -- short when it reads back the same, else all 17 digits
    return tonumber(s) == v and s or ("%.17g"):format(v)
  elseif t == "boolean" then
    return tostring(v)
  end
  error("cfg.save: cannot save a " .. t)
end

-- Saves a table of strings, numbers, booleans and tables. Writes a .tmp file first, so a
-- reboot during the save keeps the old or the new state.
function cfg.save(name, value)
  local path = "/var/" .. name .. ".lua"
  boot.makeDirectory("/var")
  local h = assert(boot.open(path .. ".tmp", "w"))
  boot.write(h, "return " .. cfg.ser(value))
  boot.close(h)
  boot.remove(path)
  boot.rename(path .. ".tmp", path)
end

return cfg
