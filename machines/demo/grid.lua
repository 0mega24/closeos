-- Rack demo (tools/rack-demo.sh): grid, a sensor with made-up values.
return {
  imports = { "roles/sensor", "roles/demo-net" },
  services = { "sim" },
  etc = { msg = { name = "grid" }, sim = { stored = { 50, 45, 60 }, load = { 300, 200, 17 } } },
}
