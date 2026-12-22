-- A microcontroller that reports the fill level of a tank or chest: a comparator on the tank, the
-- microcontroller next to it with a redstone card (comparator on its back) and a wireless card.
-- `make image M=examples/mcu-tank` writes an EEPROM file; flash it and put it in the microcontroller.
return {
  mode = "mcu",
  services = { "sensor" },
  etc = { msg = { name = "tank1" }, sensor = { every = 10, values = { fill = { "redstone", "getInput", 2 } } } },
}
