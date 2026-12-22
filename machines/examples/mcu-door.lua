-- A microcontroller that opens a door on command over a linked card (no key needed: a linked card
-- has one pair). From the console of the paired machine: =require("msg").send("rs", "door", 1, 15)
return { mode = "mcu", services = { "switch" }, etc = { msg = { name = "door" } } }
