# Your first machine

Write one file, build it, and boot a computer that runs a reactor controller with an admin console.
[Install](install.md) the tools first.

## Write the machine

```lua title="machines/boiler.lua"
return {
  imports = { "roles/admin" },                   -- adds the console service
  services = { "reactor" },
  etc = { reactor = { low = 0.2, high = 0.8 } }, -- becomes /etc/reactor.lua in the image
}
```

The `reactor` service needs a Big/Extreme Reactors reactor on an Adapter. Without one it ends, and the
console still works.

## Build it

```sh
make image M=boiler
```

The disk layout is now in `build/boiler/`. To try a build without writing a file, use one that is in the
repository: `make image M=reactor`.

## Put it on the disk

The disk of a computer is a folder in the world save (`saves/<world>/opencomputers/<disk address>/`), or in
the Ocelot workspace. Turn the computer off, then:

```sh
make install M=boiler DISK=<that folder>
```

If you cannot reach that folder, use the [installer floppy](guide.md#install). A machine can also fetch new
builds from a web server by itself: see [Update](guide.md#update).

## Boot

The computer needs a GPU, a screen and a keyboard for the console. Turn it on. Type `ps` to see the
services, and `help` for the other commands.
