-- Microcontroller demo (tools/mcu-demo.sh): a computer with a wireless card and the console, to talk
-- to the microcontroller. No msg key: the microcontroller has no data card, so it cannot sign.
return { imports = { "roles/admin" }, etc = { msg = { name = "lab" } } }
