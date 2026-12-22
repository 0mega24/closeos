-- Rack demo (tools/rack-demo.sh): boiler, a sensor with made-up values.
-- It also relays between its linked card (to mine) and the rack network.
return {
  imports = { "roles/sensor", "roles/demo-net" },
  services = { "relay", "sim" },
  etc = { msg = { name = "boiler" }, sim = { temp = { 600, 150, 40 }, pressure = { 12, 4, 25 } } },
}
