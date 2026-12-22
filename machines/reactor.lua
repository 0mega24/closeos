-- A reactor controller with a status screen.
return {
  services = { "status", "reactor" },
  etc = { reactor = { low = 0.2, high = 0.8 } },
}
