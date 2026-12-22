-- admin: the management commands that the console and the remote service share.
-- admin.run(line, out) runs one command line and calls out(text) for each line of output.
-- It returns false when the first word is not a command.
local cfg, status, log = require("cfg"), require("status"), require("log")
local admin = {}

local function file(path) return path:sub(1, 1) == "/" and path or "/" .. path end

local function value(s) -- a typed config value: number, true, false, or text
  if tonumber(s) then return tonumber(s) end
  if s == "true" or s == "false" then return s == "true" end
  return s
end

-- name -> {arguments, what it does, function(out, ...)}
admin.commands = {
  ps = { "", "services", function(out)
    for _, s in ipairs(ps()) do out(("%-12s %-9s restarts %d"):format(s.name, s.state, s.restarts)) end
  end },
  restart = { "<service>", "start it again", function(_, name) restart(name) end },
  stop = { "<service>", "stop it", function(_, name) stop(name) end },
  why = { "<service>", "its last crash", function(out, name)
    for _, s in ipairs(ps()) do
      if s.name == name then return out(s.err or "no crash") end
    end
    out("no service " .. tostring(name))
  end },
  log = { "[n]", "newest log lines", function(out, n)
    local all = log.lines
    for i = math.max(1, #all - (tonumber(n) or 10) + 1), #all do out(all[i]) end
  end },
  status = { "", "published values", function(out)
    local keys = {}
    for k in pairs(status) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do out(("%-12s %s"):format(k, tostring(status[k]))) end
  end },
  ls = { "[path]", "files", function(out, path)
    path = file(path or "/")
    for _, name in ipairs(boot.list(path) or {}) do
      local full = path:gsub("/$", "") .. "/" .. name
      out(name, boot.isDirectory(full) and "" or boot.size(full))
    end
  end },
  cat = { "<path>", "show a file", function(out, path) out(assert(readfile(file(path)))) end },
  rm = { "<path>", "remove a file or folder", function(_, path) assert(boot.remove(file(path)), "cannot remove " .. path) end },
  config = { "<name>", "a config table", function(out, name) out(cfg.ser(cfg.get(name) or {})) end },
  set = { "<name> <key> <value>", "change config in /etc", function(out, name, key, v)
    local t = cfg.get(name) or {}
    t[key] = value(v)
    boot.makeDirectory("/etc")
    local h = assert(boot.open("/etc/" .. name .. ".lua", "w"))
    boot.write(h, "return " .. cfg.ser(t))
    boot.close(h)
    out("saved /etc/" .. name .. ".lua; restart the service that uses it")
  end },
  gen = { "", "generations", function(out)
    for _, f in ipairs({ "current", "previous", "trial", "bad" }) do
      out(("%-9s %s"):format(f, (readfile("/" .. f) or "-"):match("%S*")))
    end
  end },
  components = { "[type]", "the hardware", function(out, kind)
    for addr, t in component.list(kind) do out(addr:sub(1, 8), t) end
  end },
  reboot = { "", "restart the machine", function() computer.shutdown(true) end },
  off = { "", "turn the machine off", function() computer.shutdown(false) end },
}

admin.commands.help = { "", "this list", function(out)
  local names = {}
  for name in pairs(admin.commands) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local c = admin.commands[name]
    out(("%-10s %-14s %s"):format(name, c[1], c[2]))
  end
end }

function admin.run(line, out)
  local words = {}
  for w in line:gmatch("%S+") do words[#words + 1] = w end
  local cmd = admin.commands[words[1] or ""]
  if not cmd then return false end
  local ok, err = pcall(cmd[3], out, table.unpack(words, 2))
  if not ok then out("error: " .. tostring(err)) end
  return true
end

return admin
