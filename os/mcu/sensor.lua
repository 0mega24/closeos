-- sensor: reads values from components and sends them as a "state" packet, as svc/probe does, so
-- dash shows this machine. Energy and uptime always go. It does not answer pings (no recv: smaller).
-- Config: { every = 5, values = { level = { "redstone", "getInput", 1 } } }:
-- each value is a component type, a method and its arguments. A comparator on a chest or tank
-- sends its fill level (0-15) as a redstone signal, which a redstone card reads.
local every = cfg.every or 5
while true do
  local t = { "energy=" .. floor(computer.energy()), "up=" .. floor(uptime()) .. "s" }
  for k, v in pairs(cfg.values or {}) do
    local c = assert(dev(v[1]), "no " .. v[1])
    t[#t + 1] = k .. "=" .. tostring(c[v[2]](unpack(v, 3)))
  end
  send("state", concat(t, "\n"))
  sleep(every)
end
