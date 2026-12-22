-- Rack demo (tools/rack-demo.sh): the admin terminal. Try `remote boiler status` in its console.
return { imports = { "roles/admin", "roles/demo-net" }, etc = { msg = { name = "hub" } } }
