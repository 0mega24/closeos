# Reference

Look up the functions, modules, services, commands and keys that closeos has.

## Kernel functions

These are globals in every service and module.

| Function | What it does |
|---|---|
| `sleep(s)` | Waits s seconds. Other services run meanwhile. `os.sleep` is the same. |
| `pull(timeout, name)` | Waits for a signal (name nil: any signal). Returns the signal, or nothing on timeout. |
| `spawn(fn, ...)` | Starts a second task in this service. When it fails, the whole service restarts. |
| `require(name)` | Loads `lib/<name>.lua` one time and returns its value. |
| `dev(type)` | The proxy of the first component of that type, or nil. Cached. |
| `readfile(path, disk)` | The whole file, or nil and a reason. Default disk: `boot`. |
| `ps()` | The services: `{name, state, restarts, err}`. State: starting, running, done, stopped. |
| `stop(name)`, `restart(name)` | Stops or restarts a service. |
| `boot` | The proxy of the boot disk (nil in an EEPROM image). |
| `ROOT` | The folder of the current generation, for example `/gen/a9d736e4/`. |

## Modules

| Module | Functions | Needs |
|---|---|---|
| `log` | `log.write(...)` adds a line to `/log.txt` (kept small) and to `log.lines` (the newest lines, in RAM). After a service loads `log`, the kernel writes crashes there. | disk |
| `cfg` | `cfg.get(name)`: `/etc/<name>.lua`, else the config in the machine file, else nil. `cfg.save(name, t)` and `cfg.load(name)`: state in `/var/<name>.lua`. `cfg.ser(t)`: Lua text of a table. | disk |
| `status` | A shared table of published values. `status.boiler = "on 45%"`. | |
| `term` | `term.draw(rows)` draws a list of text rows on the screen; only changed rows. `term.w`, `term.h`. The module is `false` without a GPU and a screen. | GPU, screen |
| `fs` | `fs.disks()`: the disks `{proxy, address, label, total, used, readonly, boot}`. `fs.write(disk, path, data)` makes the folders. `fs.copy(a, from, b, to, keep)`. | |
| `net` | `net.request(url, body, headers, method)` returns code, body, headers (body nil: GET). `net.connect(host, port)`, `net.read(h)`, `net.json(v)`. Waits stop after 10 s. | internet card |
| `msg` | Messages between machines: `send`, `recv`, `reply`, `forward`, `request`, `encode`, `decode`. See [Networking](networking.md). | network, wireless or linked card |
| `admin` | `admin.commands` and `admin.run(line, out)`: the console commands. | |
| `devices` | `devices.find(method, ...)`: proxies that have all these methods. `devices.label(p)`: the name from `/etc/devices.lua`, else type and address start. | Adapter |
| `rs` | `rs.set(side, level)`, `rs.get(side)`, `rs.setBundled(side, color, level)`, `rs.getBundled(side, color)`. Sides: bottom, top, back, front, right, left (or 0-5). Colors: white ... black (or 0-15). | redstone card or I/O block |
| `inv` | `inv.list(side)`, `inv.count(side, name)`, `inv.move(from, to, name, amount)`. | transposer |

## Services and their config

Each service reads `/etc/<service>.lua` (or `etc.<service>` in the machine file). `reactor`,
`status` and `console` end without an error when their hardware is missing. `alarm`, `stock`,
`telemetry` and `update` do the same without their required config.

| Service | What it does | Config (defaults) | Needs |
|---|---|---|---|
| `status` | Screen: memory, energy, services, `status` values, newest log lines. | | GPU, screen |
| `console` | Admin shell (see below). Use it instead of `status`. | | GPU, screen, keyboard |
| `reactor` | Keeps a Big/Extreme Reactors buffer between low and high. | `low = 0.2, high = 0.8` | reactor on an Adapter |
| `power` | Fill and rate of each energy store: `status["power <label>"] = "73% 1.2G/1.6G +4.1k/s"`. RF stores, GregTech containers and substation, AE2. | `every = 5` | Adapter |
| `alarm` | Redstone output from `status` values. | `every = 1`, `rules = { { key, below or above, side, color } }` | redstone |
| `stock` | Keeps AE2 items above a minimum: asks the network to craft more. | `every = 10`, `items = { { name, min, batch } }` | Adapter on ME controller or interface |
| `probe` | Sends this machine's state and `status` to the network. Answers pings. | `every = 5` | network card |
| `dash` | Screen: all machines that `probe` hears, with age and ping per path. | | GPU, screen, network card |
| `remote` | Runs console commands that other machines send. | `insecure = false` | network card |
| `relay` | Passes packets between all cards of this machine. | | two cards |
| `telemetry` | POSTs state and `status` as JSON to a URL. | `url`, `every = 10`, `name` | internet card |
| `update` | Installs new generations from a build server. | `url`, `every = 60` | internet card |
| `install` | The installer (`machines/installer.lua`). | | GPU, screen, keyboard |
| `sim` | Made-up values for demos without mods. | `{ key = { base, swing, period } }` (default: `level = { 50, 40, 30 }`) | |

Other config files:

| File | Keys |
|---|---|
| `/etc/msg.lua` | `name` (default: the start of the computer address), `port = 4710`, `key` (signs packets; needs a data card) |
| `/etc/devices.lua` | `{ ["<address start>"] = "label" }` names for `devices.label` (and so for `power`) |

## Console commands

| Command | What it does |
|---|---|
| `help` | the command list |
| `ps` | services, state, restarts |
| `why <service>` | the last error of a service |
| `restart <service>`, `stop <service>` | start again, stop |
| `log [n]` | the newest n log lines (10; at most 20 are kept in memory) |
| `status` | the published values |
| `config <name>` | a config table |
| `set <name> <key> <value>` | write a value to `/etc/<name>.lua` (number, true, false or text) |
| `ls [path]`, `cat <path>`, `rm <path>` | files on the boot disk |
| `gen` | `/current`, `/previous`, `/trial`, `/bad` |
| `components [type]` | the hardware |
| `remote <machine> <command>` | run a command on another machine (console only) |
| `reboot`, `off` | restart or stop the machine |

Any other line runs as Lua. A line that starts with `=` shows the value.

## Machine file

| Key | What it is |
|---|---|
| `imports` | list of machine names (paths below `machines/`) to merge first |
| `services` | list of service names, in start order |
| `etc` | config tables: `etc.<name>` becomes `etc/<name>.lua` in the generation |
| `payload` | installer only: the machine that the installer puts on the target disk |
| `mode` | `"mcu"`: one task from `os/mcu/` with the microcontroller runtime, built as an EEPROM file |

## Make targets

| Command | What it does |
|---|---|
| `make check` | syntax check and host tests |
| `make image M=<machine>` | `build/<machine>/`: the disk of `machines/<machine>.lua` |
| `make eeprom M=<machine>` | `build/<machine>.eeprom.lua`: one file of 4096 bytes or less |
| `make install M=<machine> DISK=<folder>` | write the disk into a folder; `/etc` and `/var` stay |
| `make images` | build every machine |

## Builder

`lua tools/build.lua <machine>` writes `build/<machine>/`: `init.lua` (loader), `current` and
`gen/<id>/`. With `--eeprom` it writes `build/<machine>.eeprom.lua`. It fails when the image is
more than 4096 bytes. The generation id is the FNV-1a hash of the files of the generation.
