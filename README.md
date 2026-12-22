# closeos

closeos is an operating system for OpenComputers machines that do one job: a reactor controller,
a power monitor, an AE2 stocker, a sensor, a status screen. It replaces OpenOS on these machines.

- **Declarative.** A machine is one file in `machines/`: the services it runs and their config.
  The builder makes a disk image that has only the code those services need.
- **Repeatable.** The same machine file always gives the same image, with the same generation id.
  Rebuild it and install it again on a new computer, and you get the same machine.
- **Small.** The kernel is a scheduler, a supervisor and a module loader. A status screen with a
  reactor controller uses about 26K of RAM. OpenOS uses about 170K before it runs anything
  ([docs/bench.md](docs/bench.md)).
- **Stable.** A service that crashes restarts alone, after a delay. An update that does not boot
  rolls back by itself.
- **No shell, no OpenOS code.** For a terminal, add the `console` service.

> [!NOTE]
> closeos is new. It boots and runs in Ocelot Desktop, an OpenComputers emulator, and has host tests.
> The services for other mods have not run in a game with those mods yet: see [Limits](#limits).

## Quick start

You need `lua` and `luac` (5.3 or newer) and `make` on your computer. In game you need a computer
with a disk, or a microcontroller (see "Microcontrollers" in [docs/guide.md](docs/guide.md)).

1. Pick a machine in `machines/`, or write one:

   ```lua
   -- machines/boiler.lua
   return {
     imports = { "roles/admin" },                   -- adds the console service
     services = { "reactor" },
     etc = { reactor = { low = 0.2, high = 0.8 } }, -- becomes /etc/reactor.lua in the image
   }
   ```

2. Build it: `make image M=boiler`. The disk layout is now in `build/boiler/`.
   To try it without writing a file, build one that is here: `make image M=reactor`.
3. Put it on the machine's disk. Use one of these:
   - **Installer floppy.** Set `payload = "boiler"` in `machines/installer.lua` and run
     `make image M=installer`. Copy `build/installer/` to a floppy and boot from it. Select the
     target disk with Up/Down and Enter, then push Y.
   - **Direct copy.** The disk of a computer is a folder in the world save
     (`saves/<world>/opencomputers/<disk address>/`, or the Ocelot workspace).
     Run `make install M=boiler DISK=<that folder>`.
   - **Update server.** A machine with the `update` service gets new builds from a web server
     by itself. See [docs/guide.md](docs/guide.md).
4. Boot the computer. The `status` or `console` screen shows the services and their values.

## Where things are

| Path | What it holds |
|---|---|
| `machines/` | Machine definitions. `make image M=<path without .lua>` builds one. |
| `machines/roles/` | Parts that machines import: `admin` (console), `sensor` (probe and remote). |
| `machines/examples/` | Examples: power monitor with alarm, AE2 stocker, self-updating machine. |
| `machines/demo/` | The machines of the rack demo and the microcontroller demo. |
| `os/loader.lua` | `/init.lua` on the disk. Boots the current generation and rolls back bad ones. |
| `os/kernel.lua` | Scheduler, supervisor, module loader. |
| `os/lib/` | Modules. A module loads only when a service calls `require` for it. |
| `os/svc/` | Services. A machine runs the services that its definition names. |
| `os/mcu.lua`, `os/mcu/` | The microcontroller runtime and its tasks (`mode = "mcu"`). |
| `tools/build.lua` | The builder: machine file to disk image or EEPROM image. |
| `tools/rack-demo.sh` | Builds a server rack network in Ocelot Desktop. |
| `tools/mcu-demo.sh` | Builds a microcontroller and a lab computer in Ocelot Desktop and checks the mcu tasks. |
| `tests/` | Host tests with fake hardware. `make check` runs them. |
| `build/` | Output of the builder. Not in git. |

On the game disk, `lib/` and `svc/` keep their short names, because the kernel reads them there.

## Documentation

- [docs/guide.md](docs/guide.md): how to build, install, update and manage machines, and how to write a service.
- [docs/reference.md](docs/reference.md): kernel functions, modules, services and their config, console commands.
- [docs/networking.md](docs/networking.md): messages between machines, signed commands, relays, racks, linked cards.
- [docs/integrations.md](docs/integrations.md): other mods (AE2, GregTech, Draconic Evolution).
- [docs/bench.md](docs/bench.md): RAM and speed compared with OpenOS and Plan9k.

## Limits

- `reactor`, `power`, `alarm` and `stock` are tested with fake components on the host only. Their
  method names come from the mod sources and docs ([docs/integrations.md](docs/integrations.md)).
- The microcontroller tasks ran in Ocelot, not yet in Minecraft.
- A service that crashes does not close its open sockets and files.
- An EEPROM image must fit in 4096 bytes. The full kernel alone takes about 3300, so use
  `mode = "mcu"` for microcontrollers.
- `tools/rack-demo.sh` and `tools/mcu-demo.sh` need an Ocelot build with a control port, which is not
  published yet.

## Commands

```
make check                      syntax check and host tests
make image M=<machine>          build/<machine>/: the disk of machines/<machine>.lua
make eeprom M=<machine>         build/<machine>.eeprom.lua: one file of 4096 bytes or less
make install M=<machine> DISK=<folder>   write the disk into a folder; /etc and /var stay
make images                     build every machine
```

## Licence

MIT, see [LICENSE](LICENSE).
