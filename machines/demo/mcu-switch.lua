-- Microcontroller demo (tools/mcu-demo.sh): a redstone switch. insecure: the demo has no key and no
-- linked card; do not use insecure on a network that others can reach.
return { mode = "mcu", services = { "switch" }, etc = { msg = { name = "door" }, switch = { insecure = true } } }
