# closeos

closeos is an operating system for OpenComputers machines that do one job: a reactor controller, a power
monitor, an AE2 stocker, a sensor, a status screen. It is for Minecraft players who want to replace OpenOS
on these machines.

```mermaid
flowchart LR
  file["machines/boiler.lua"] --> build["make image M=boiler"]
  build --> disk["build/boiler/"]
  disk --> computer["in-game computer"]
```

- **Declarative.** A machine is one file in `machines/`: the services it runs and their config. The image
  has only the code those services need.
- **Repeatable.** The same machine file and OS code give the same image, with the same generation id.
- **Small.** With a small program loaded, closeos used 23K of RAM and OpenOS 169K
  ([benchmarks](https://docs.omega24.dev/closeos/bench/)).
- **Stable.** A service that crashes restarts alone, after a delay. An update that does not boot rolls back
  by itself.
- **No OpenOS code.** For an admin console, add the `console` service.

> [!NOTE]
> closeos is new. It boots and runs in Ocelot Desktop, an OpenComputers emulator, and has host tests.
> The services for other mods have not run in a game with those mods yet: see [Limits](#limits).

## Install

You need `lua` and `luac` (5.3 or newer) and `make`. In game you need a computer with a disk, or a
microcontroller.

```sh
git clone https://github.com/0mega24/closeos
cd closeos
make check
```

## First use

```lua
-- machines/boiler.lua
return {
  imports = { "roles/admin" },                   -- adds the console service
  services = { "reactor" },
  etc = { reactor = { low = 0.2, high = 0.8 } }, -- becomes /etc/reactor.lua in the image
}
```

```sh
make image M=boiler
make install M=boiler DISK=<disk folder of the computer>
```

Then boot the computer. [Your first machine](https://docs.omega24.dev/closeos/first-machine/) says where the
disk folder is, and what to do when you cannot reach it.

## Limits

- `reactor`, `power`, `alarm` and `stock` are tested with fake components on the host only. Their method
  names come from the mod sources and docs.
- The microcontroller tasks ran in Ocelot, not yet in Minecraft.
- A service that crashes does not close its open sockets and files.
- An EEPROM image must fit in 4096 bytes. The kernel alone takes about 3300, so use `mode = "mcu"` for
  microcontrollers.
- `tools/rack-demo.sh` and `tools/mcu-demo.sh` need an Ocelot build with a control port, which is not
  published yet.

## Documentation

All pages: [docs.omega24.dev/closeos](https://docs.omega24.dev/closeos/)

- [Install](https://docs.omega24.dev/closeos/install/) and
  [first machine](https://docs.omega24.dev/closeos/first-machine/)
- [Guide](https://docs.omega24.dev/closeos/guide/): define, install, update and manage machines, write a service
- [Networking](https://docs.omega24.dev/closeos/networking/): messages, signed commands, relays, racks
- [Other mods](https://docs.omega24.dev/closeos/integrations/): AE2, GregTech, Draconic Evolution
- [Reference](https://docs.omega24.dev/closeos/reference/): functions, services, config, commands
- [Benchmarks](https://docs.omega24.dev/closeos/bench/): memory and speed next to OpenOS and Plan9k

## Build from source

There is nothing to compile for your computer: the builder is a Lua script. `make images` builds every
machine into `build/`, and `make check` runs the tests. [Source layout](docs/layout.md) says what each folder holds.

## Licence

MIT, see [LICENSE](LICENSE).
