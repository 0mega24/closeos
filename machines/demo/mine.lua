-- Rack demo (tools/rack-demo.sh): mine, a sensor with made-up values.
return {
  imports = { "roles/sensor", "roles/demo-net" },
  services = { "sim" },
  etc = { msg = { name = "mine" }, sim = { depth = { 40, 30, 120 } } },
}
