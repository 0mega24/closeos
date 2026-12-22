-- Host tests for tools/build.lua. Run from the repo root: lua tests/build_test.lua
local build = dofile("tools/build.lua")
local failed = 0

local function check(name, ok, detail)
  print((ok and "ok   " or "FAIL ") .. name .. (ok and "" or ": " .. tostring(detail)))
  if not ok then failed = failed + 1 end
end

local src = [==[
-- comment
local a = "x -- not a comment" --[[ long
comment ]] local b = [[long -- string]]
local c = 5 - -3 local d = 1 .. 2
return a, b, c, d, 'q\'--'
]==]
local min = build.minify(src)
check("minify drops comments", not min:find("comment ]]", 1, true) and not min:find("-- comment", 1, true), min)
check("minify is smaller", #min < #src, #min)
local ok, a, b, c, d, e = pcall(assert(load(min)))
check("minify keeps meaning", ok and a == "x -- not a comment" and b == "long -- string" and c == 8 and d == "12"
  and e == "q'--", min)

local files = build.disk({ services = { "status" } })
check("disk image has the needed modules only", files["lib/term.lua"] and files["lib/log.lua"]
  and not files["lib/net.lua"] and not files["lib/cfg.lua"], files)
files = build.disk({ services = { "reactor" }, etc = { reactor = { low = 0.3 } } })
check("disk image writes etc", files["etc/reactor.lua"] == "return {low=0.3}", files["etc/reactor.lua"])
local ser = dofile("os/lib/cfg.lua").ser
local text = ser({ 3, 2, x = { true }, ["a b"] = 1, ["end"] = 2, [5] = 0 })
check("config text is short and reads back", text == "{3,2,[\"a b\"]=1,[\"end\"]=2,[5]=0,x={true}}", text)

files = build.disk({ services = { "install" }, payload = "reactor" })
local pid = files["image/current"]
check("installer image holds the payload layout", files["svc/install.lua"] and files["lib/fs.lua"] and pid
  and files["image/gen/" .. pid .. "/svc/reactor.lua"] and files["image/init.lua"], pid)

local img = build.eeprom({ services = {} })
check("empty eeprom image loads", load(img) ~= nil, img)
check("eeprom image fits", #img <= build.EEPROM_MAX, #img)
local okbig, err = pcall(build.eeprom, { services = { "status", "telemetry", "reactor" } })
check("too big eeprom image fails", not okbig and tostring(err):find("bytes"), err)

local defs = {
  base = { services = { "status" }, etc = { msg = { port = 1, name = "base" } } },
  mid = { imports = { "base" }, services = { "probe" }, etc = { msg = { name = "mid" } } },
  top = { imports = { "mid", "base" }, services = { "status", "sim" }, etc = { sim = { a = { 1, 2, 3 } } } },
}
local p = build.resolve("top", function(n) return defs[n] end)
check("imports merge services in order without repeats", table.concat(p.services, ",") == "status,probe,sim",
  table.concat(p.services, ","))
check("imports merge config, the importer wins", p.etc.msg.port == 1 and p.etc.msg.name == "mid" and p.etc.sim.a[3] == 3,
  p.etc.msg.name)

local lay = build.layout({ services = { "status" } })
local id = lay["current"]
check("layout: loader at the root, kernel in the generation", lay["init.lua"] == build.read("os/loader.lua")
  and lay["gen/" .. id .. "/init.lua"] == build.read("os/kernel.lua"), id)
check("layout: manifest lists the generation files", lay["gen/" .. id .. "/manifest.txt"]:find("svc/status.lua", 1, true),
  lay["gen/" .. id .. "/manifest.txt"])
check("generation id comes from the content", build.layout({ services = { "status" } })["current"] == id
  and build.layout({ services = { "probe" } })["current"] ~= id, id)

-- Table order changes from one Lua process to the next, so build in new processes.
local ids, out = {}, nil
for _ = 1, 4 do
  local p = io.popen("lua tools/build.lua examples/updating")
  out = p:read("a")
  p:close()
  ids[out:match("generation (%x+)") or "?"] = true
end
check("the same machine always gives the same generation", next(ids) ~= "?" and next(ids, next(ids)) == nil, out)

-- Shadowing (ROOT), a key that is also a local name, fields, methods, numbers, varargs and a local
-- in a function inside a table constructor.
local long = build.minify([==[
ROOT = "/g/"
local ROOT = ROOT or "/"
local name, count = "x", 0x1f
local function add(first, ...) local total = first for _, v in ipairs({ ... }) do total = total + v end return total end
local t = { name = name, count = 1e1, f = function() local a, b = 2, 3 return a * b end }
if count > 1 then count = count + 1 elseif count then count = 0 else count = -1 end
repeat local stop = true until stop
return ROOT, t.name, ("%s"):format(t.count), add(1, 2, 3), t.f(), count, [[name]]
]==])
local short = build.rename(long)
local r1, r2 = table.pack(load(long)()), table.pack(load(short)())
local same = r1.n == r2.n
for i = 1, r1.n do same = same and r1[i] == r2[i] end
check("rename keeps meaning", same and #short < #long, short)

os.exit(failed == 0 and 0 or 1)
