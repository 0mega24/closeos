-- Rack demo (tools/rack-demo.sh): outpost, a sensor with made-up values.
return {
  imports = { "roles/sensor", "roles/demo-net" },
  services = { "sim" },
  etc = { msg = { name = "outpost" }, sim = { ore = { 80, 20, 90 } } },
}
