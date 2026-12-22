-- A machine that keeps itself current from a build server, managed from its console.
-- Serve the build folder (for example: cd build && python3 -m http.server 8099) and install it once.
return {
  imports = { "roles/admin" },
  services = { "update", "sim" },
  etc = { update = { url = "http://127.0.0.1:8099/examples/updating", every = 10 } },
}
