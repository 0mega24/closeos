-- Microcontroller demo (tools/mcu-demo.sh): reports its redstone input on the back every 3 s.
return {
  mode = "mcu",
  services = { "sensor" },
  etc = { msg = { name = "tank" }, sensor = { every = 3, values = { fill = { "redstone", "getInput", 2 } } } },
}
