# Source layout

Find the file to read or change.

| Path | What it holds |
|---|---|
| `machines/` | Machine definitions. `make image M=<path without .lua>` builds one. |
| `machines/roles/` | Parts that machines import: `admin` (console), `sensor` (probe and remote), `demo-net` (the demo key). |
| `machines/examples/` | Examples: power monitor with alarm, AE2 stocker, self-updating machine, two microcontrollers. |
| `machines/demo/` | The machines of the rack demo and the microcontroller demo. |
| `os/loader.lua` | `/init.lua` on the disk. Boots the current generation and rolls back bad ones. |
| `os/kernel.lua` | Scheduler, supervisor, module loader. |
| `os/lib/` | Modules. A module loads only when a service calls `require` for it. |
| `os/svc/` | Services. A machine runs the services that its definition names. |
| `os/mcu.lua`, `os/mcu/` | The microcontroller runtime and its tasks (`mode = "mcu"`). |
| `tools/build.lua` | The builder: machine file to disk image or EEPROM image. |
| `tools/bench.lua` | The workload of the [benchmarks](bench.md). |
| `tools/rack-demo.sh` | Builds a server rack network in Ocelot Desktop. |
| `tools/mcu-demo.sh` | Builds a microcontroller and a lab computer in Ocelot Desktop and checks the mcu tasks. |
| `tests/` | Host tests with fake hardware. `make check` runs them. |
| `build/` | Output of the builder. Not in git. |

On the game disk, `lib/` and `svc/` keep their short names, because the kernel reads them there.
