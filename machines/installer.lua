-- An installer floppy: put build/installer/ on a floppy, boot it, pick the target disk.
-- payload: the profile that the installer puts on the target.
return { services = { "install" }, payload = "reactor" }
