-- Microcontroller demo (tools/mcu-demo.sh): a sensor that asks for hardware it does not have, to
-- show the restart: it sends an "err" packet after 1, 2, 4 ... s.
return { mode = "mcu", services = { "sensor" }, etc = { msg = { name = "broken" }, sensor = { values = { x = { "geolyzer", "scan" } } } } }
