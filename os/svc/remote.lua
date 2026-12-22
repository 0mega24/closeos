-- remote: runs admin commands (lib/admin.lua) that other machines send: `remote <machine> <cmd>`
-- in their console, or msg.request in code. It obeys only packets that are signed (a msg key and a
-- data card on both machines) or that came over a linked card. With insecure = true in
-- /etc/remote.lua it obeys anyone on the network: use that only on a network that is yours alone.
local msg, admin = require("msg"), require("admin")
local cfg = require("cfg").get("remote") or {}
local MAX_TEXT = 7000 -- bytes; a packet holds 8192

while true do
  local p = msg.recv()
  if p.kind == "cmd" and p[1] == msg.name then
    local out = {}
    local function collect(...)
      local t = table.pack(...)
      for i = 1, t.n do t[i] = tostring(t[i]) end
      out[#out + 1] = table.concat(t, " ")
    end
    if not (p.signed or component.type(p.via) == "tunnel" or cfg.insecure) then
      collect("refused: give both machines a msg key and a data card, or use a linked card")
    elseif not admin.run(tostring(p[3]), collect) then
      collect("unknown command; try help")
    end
    local text = table.concat(out, "\n")
    if #text > MAX_TEXT then text = text:sub(1, MAX_TEXT) .. "\n(cut)" end
    msg.reply(p, "res", p[2], text)
  end
end
