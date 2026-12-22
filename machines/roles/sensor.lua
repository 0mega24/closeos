-- Role: a machine that reports its values (probe) and takes admin commands over the network (remote).
return { services = { "probe", "remote" }, etc = { probe = { every = 3 } } }
