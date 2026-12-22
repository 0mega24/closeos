-- relay: passes msg packets between the cards of this machine (wired network, wireless card, linked
-- card), so separate networks act as one. Copies are dropped by id, so loops do no harm.
-- Unlike the Relay block, it has no 5 ticks per packet limit and works across a linked card.
local msg = require("msg")

while true do msg.forward(msg.recv()) end
