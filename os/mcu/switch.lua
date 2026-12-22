-- switch: sets a redstone output on command. A packet ("rs", <this name>, side, level) does it, for
-- example from a console: =require("msg").send("rs", "door", 1, 15). Sides: 0 bottom, 1 top,
-- 2 back, 3 front, 4 right, 5 left. It obeys signed packets (a msg key and a data card on both
-- machines) and packets over a linked card; with insecure = true in its config, any packet.
-- After each change it sends a "state" packet, so dash shows the output.
local rs = assert(dev("redstone"), "no redstone card")
while true do
  local p = recv()
  if p.kind == "rs" and p[1] == name and (p.trusted or cfg.insecure) then
    rs.setOutput(p[2], p[3])
    send("state", ("side%d=%d"):format(p[2], p[3]))
  end
end
