# Guide

Run your machines day to day: define them, install and update them, find faults and write your own
services. The lists of functions, services and config keys are in the [reference](reference.md).

## How a machine boots

1. The EEPROM (Lua BIOS) runs `/init.lua` from the boot disk. This is the closeos loader.
2. The loader reads `/current`. It holds a generation id, for example `a9d736e4`.
3. The loader runs `/gen/<id>/init.lua`. This is the kernel.
4. The kernel starts each file in `/gen/<id>/svc/` as a service, in its own coroutine.
5. A service calls `require("name")`. The kernel then loads `/gen/<id>/lib/name.lua`, one time.

The kernel itself gives only a few functions: `sleep`, `pull`, `spawn`, `dev`, `require`,
`readfile`, `ps`, `stop`, `restart`. Everything else is a module. A module that no service
requires is not on the disk and does not use RAM.

## Machines

A machine is a file `machines/<name>.lua` that returns a table:

```lua
return {
  imports = { "roles/admin", "roles/sensor" }, -- other machine files to merge in first
  services = { "status", "power", "alarm" },   -- the services, in start order
  etc = {                                      -- config: etc.alarm becomes /etc/alarm.lua
    alarm = { rules = { { key = "power core", below = 20, side = "top" } } },
  },
}
```

Merge rules for `imports`:

- The imports merge first, in order. The machine file itself merges last, so its values win.
- `services` from all files join into one list. Each service is in the list one time.
- Config tables merge key by key. A list (for example `rules`) replaces the list from an import.

Use roles for parts that many machines share. `roles/admin` adds the console. `roles/sensor`
adds `probe` (send values to the network) and `remote` (accept commands from the network).

`make image M=<name>` builds `build/<name>/`. The builder follows the `require("...")` calls in the
services, and it copies only the modules that they need. Write `require` with a literal string,
because the builder does not see a name that is made at run time.

## Generations

Each build has a generation id: a hash of all its files. The same machine file and the same OS
code always give the same id. The disk of an installed machine looks like this:

| File | What it is |
|---|---|
| `/init.lua` | the loader |
| `/current` | the id of the generation that boots |
| `/previous` | the id of the generation before; the loader goes back to it on a failed update |
| `/gen/<id>/` | one generation: `init.lua` (kernel), `lib/`, `svc/`, `etc/`, `manifest.txt` |
| `/trial` | exists while a new generation is on trial: the boots that it has left |
| `/bad` | the id of a generation that failed to boot; the update service does not install it again |
| `/etc/<name>.lua` | your config on this machine; it wins over `/gen/<id>/etc/<name>.lua` |
| `/var/<name>.lua` | state that services save (`cfg.save`); updates do not change it |
| `/log.txt` | the log |
| `/crash.txt` | the last kernel fault |

An install or an update never changes `/etc` and `/var`.

## Install

Use the installer floppy or a direct copy for a computer with a disk. Both give the same disk.

**Installer floppy.** Use this in a normal game.

1. Set the machine to install: `payload = "<machine>"` in `machines/installer.lua`.
2. `make image M=installer`, then copy `build/installer/` to a floppy. (A floppy is a folder in
   `saves/<world>/opencomputers/<address>/`. Put an empty floppy in a disk drive one time to
   make the folder.)
3. Put the floppy in a computer that has a GPU, a screen, a keyboard and the target disk. Boot.
4. Select the target disk with Up/Down and push Enter. Push Y to confirm. The installer copies
   the machine and sets the EEPROM to boot from that disk.

When the target has closeos already, the old generation becomes `/previous`.

**Direct copy.** Use this in Ocelot Desktop or on a server where you can get to the save folder.
`make install M=<machine> DISK=<disk folder>`. The computer must be off.

**EEPROM only** (microcontrollers, drones, computers without a disk). See "Microcontrollers"
below. `make eeprom M=<machine>` writes `build/<machine>.eeprom.lua`; for a machine with `mode = "mcu"`,
`make image` does the same. With the full kernel, few machines fit in 4096 bytes. Flash it to an EEPROM: in a
computer with OpenOS, `flash -q <file>`; in Ocelot, the EEPROM file of the item. A microcontroller
gets a new EEPROM when you craft it together with the EEPROM.

## Microcontrollers

A microcontroller has no disk, no screen and only the cards built into it. It cannot use an
Adapter or other blocks next to it. Its whole program is the EEPROM: 4096 bytes. So it does one
small job with redstone and network messages. Good jobs:

- Report a fill level: a comparator on a chest or tank gives a redstone signal (0-15).
- Switch a redstone output on command: a door, a lamp, the on/off input of a machine.
- Pass a redstone signal to another place, also across dimensions with a linked card.
- A heartbeat that shows that an area has power.

For a job that reads mod blocks (reactor, AE2, energy stores), use a computer with an Adapter and
the normal kernel.

A machine with `mode = "mcu"` runs one task from `os/mcu/` and a small runtime in place of the
kernel:

```lua
return { mode = "mcu", services = { "sensor" },
  etc = { msg = { name = "tank1" }, sensor = { every = 10, values = { fill = { "redstone", "getInput", 2 } } } } }
```

| Task | What it does |
|---|---|
| `sensor` | Sends component values as a `state` packet every `every` seconds. `dash` shows it. |
| `switch` | Sets a redstone output on a packet `("rs", <name>, side, level)` that is signed or came over a linked card. `insecure = true` in its config takes any packet. |

The runtime gives a task these names: `cfg` (its config), `name`, `dev(type)`, `sleep(s)`,
`pull(timeout, name)`, `send(kind, ...)`, `recv(timeout)`, and `uptime`, `floor`, `pack`,
`unpack`, `concat`. Packets are the same as those of `lib/msg`, also the signature, so
the other machines see a microcontroller as one of them. When the task raises an error, the
runtime sends an `err` packet and starts the task again after 1, 2, 4 ... 60 s. When it returns,
the microcontroller turns off.

The builder gives all local variables short names, so write readable code. It leaves out what the
machine does not use: the signature code without a msg key, and the receive code when the task
does not call `recv`. A sensor image is about 1.2K (1.7K signed). It fails when the image
is more than 4096 bytes.

## Update

The `update` service keeps a machine on the newest build of its machine file.

1. Add the service and the URL to the machine:

   ```lua
   services = { "update" },
   etc = { update = { url = "http://build.example.org:8099/boiler", every = 60 } },
   ```

2. Serve the `build/` folder with any static web server, for example
   `cd build && python3 -m http.server 8099`. OpenComputers must allow that address (the
   `internet` section of the OC config blocks local addresses by default).
3. Install the machine one time. After that, `make image M=boiler` is enough: the machine sees the
   new `/current` at its next check, downloads the generation, checks the file sizes and reboots.

> [!WARNING]
> Everyone who can reach that web server can read the builds, and so the message key in them.

The new generation is on trial for 3 boots. When it runs 60 s without a kernel fault, the kernel
removes `/trial` and the generation stays. When it fails 3 times, the loader goes back to
`/previous` and writes the failed id to `/bad`. The update service does not install that id again.
The console command `gen` shows these files.

The update service keeps only the current and the previous generation on the disk.

## Manage a machine

Add `roles/admin` to get the `console` service: a shell on the screen and keyboard.

- `help` lists the commands. `ps` shows the services, `why <service>` shows its last error,
  `log 20` shows the log, `status` shows the values that services publish.
- `config <name>` shows a config, `set <name> <key> <value>` writes it to `/etc/<name>.lua`.
  Then `restart <service>`.
- `ls`, `cat`, `rm` for files. `components` lists the hardware. `gen` shows the generations.
- A line that is not a command runs as Lua. `=computer.freeMemory()` shows a value.
- `remote <machine> <command>` runs a command on another machine. See [Networking](networking.md).

When something does not work:

1. `ps`: the state of each service: `running`, `starting` (it waits for its restart delay),
   `stopped` (by `stop`) or `done`. A service that ends without an error
   (for example, because its hardware is missing) shows `done`.
2. `why <service>`: its last error and traceback.
3. `cat /crash.txt`: the last kernel fault, when the whole machine rebooted.

Without a console, read `/log.txt` and `/crash.txt` from the disk folder on your computer.

## Write a service

A service is a file `os/svc/<name>.lua`. It runs from top to bottom, one time. Most services are a
loop:

```lua
-- svc/heat: reads a temperature sensor and publishes it.
local cfg = require("cfg").get("heat") or {}  -- /etc/heat.lua, or etc.heat in the machine file
local status = require("status")
local sensor = dev("temperature_sensor")      -- your mod's component type
if not sensor then return end                 -- no hardware: end; the service shows "done"

while true do
  status.heat = ("%.0f C"):format(sensor.getTemperature())
  sleep(cfg.every or 1)
end
```

Then add `"heat"` to the `services` of a machine.

Rules:

- Wait only with `sleep(s)` or `pull(timeout, name)`. Never call `computer.pullSignal`: it stops
  all services and takes their signals.
- Yield at least every few seconds. OpenComputers stops a machine that runs more than 5 s without
  a yield ("too long without yielding"). The kernel cannot catch this.
- Let errors happen. When a service raises an error, the kernel logs it and starts the service
  again after 1, 2, 4 ... 60 s. The other services continue. When it ran 60 s before the crash,
  the delay starts again at 1 s. The kernel reads the file again at each start.
- Use `spawn(fn)` for a second loop in the same service. When the task fails, the whole service
  restarts.
- Publish values in `status` (a shared table). The `status` screen, `probe` and `telemetry`
  show and send them, and `alarm` can switch redstone on them.
- Find mod blocks by their methods with `require("devices").find(...)`, not by their type name.
  Type names change between mods and versions (see [Other mods](integrations.md)).
- Put the config in the machine file. Read it with `cfg.get`. Save state that must survive a
  reboot with `cfg.save(name, table)` and read it with `cfg.load(name)`.

To test without a game, add a test to `tests/kernel_test.lua`. It has fake components, a fake
filesystem and a virtual clock. See the tests for `power`, `alarm` and `stock` there.

## Write a module

A module is `os/lib/<name>.lua` that returns a table. Keep a module free of work at load time
when it can be: it runs in the first service that requires it. A module must not wait at load
time.
