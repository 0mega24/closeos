# Other mods in 1.12.2

Read and control AE2, GregTech and Draconic Evolution blocks from a closeos machine. The method names come from the sources of OpenComputers `master-MC1.12`, GTCEu 2.8.7 and Draconic
Evolution 1.12.2.
NIDAS: https://wiki.gtnewhorizons.com/wiki/NIDAS (GTNH, 1.7.10).

## How a block becomes a component

An Adapter block touches the mod block (or an OC cable connects them). Every driver that knows
the block adds methods. When more than one driver matches, OC merges them into one component, and
its type is the `preferredName` of the first named driver. So the type is not always the name in
the mod's driver class. Find devices by their methods, not only by their type name.

Most mod methods are indirect calls: each one waits for the next server tick (50 ms). A loop
that makes 20 calls takes 1 s, on every OS. Keep the calls per cycle low and poll slowly.

## Applied Energistics 2 (built into OC 1.12; AE2 rv6 API, also AE2 Extended Life)

| Type | Methods |
|---|---|
| `me_controller`, `me_interface` (block or part) | `getItemsInNetwork(filter)`, `getFluidsInNetwork()`, `getCraftables(filter)`, `getCpus()`, `store(filter, db, slot, count)`, `getStoredPower()`, `getMaxStoredPower()`, `getAvgPowerUsage()`, `getAvgPowerInjection()`, `getIdlePowerUsage()`, `isNetworkPowered()`, `getEnergyDemand()` |
| `me_interface` only | `getInterfaceConfiguration(slot)`, `setInterfaceConfiguration(slot, db, entry, size)` |
| `me_exportbus`, `me_importbus` | get/set configuration per side; `exportIntoSlot(side, slot)` |
| a craftable (from `getCraftables`) | `getItemStack()`, `requesting()`, `request(amount, prioritizePower, cpuName)` |
| a craft request | `isDone()`, `isCanceled()`, `cancel()` |

- Always give `getItemsInNetwork` and `getCraftables` a filter, for example `{name = "minecraft:iron_ingot"}`.
  Without one, they return the whole network as one Lua table, which can need more RAM than the
  machine has.
- Auto-stocking (as NIDAS does): for each item in a list, read the amount with a filter; when it is
  below the minimum and `requesting()` is 0, `request(n)`. Keep the request objects to report
  progress. Configuration that uses `db` needs a Database upgrade in an Adapter.

## GregTech CE Unofficial (GTCEu)

| Driver | Methods (short) |
|---|---|
| `gt_energyContainer` | stored, capacity, input and output per second, voltage and amperage |
| `gt_workable` | `getProgress`, `getMaxProgress`, `isActive`, `isWorkingEnabled`, `setWorkingEnabled` |
| `gt_recipeLogic` | previous recipe, energy, progress |
| `gt_multiblockRecipeLogic` | input and output inventories and tanks, `getMaintenanceProblems` |
| `gt_powerSubstation` | `getStored`, `getCapacity` (strings: the values can be bigger than a Lua number), `getPassiveDrain`, `getAverageInLastSec`, `getAverageOutLastSec`, `getMaintenanceProblems` |
| `gt_fusionReactor` | energy, `getHeat` |
| `gt_coverable` | the cover on a side (conveyor, pump, robotic arm, filters, ender fluid link) and its modes |
| also | `gt_machine`, `gt_converter`, `gt_worldAccelerator` |

Because of the merge rule above, the component type in game is the machine's id (for example
`power_substation`), not `gt_powerSubstation`. To check in game: `component.list()` on a machine
with an Adapter.

## Draconic Evolution 1.12.2

| Type | Methods |
|---|---|
| `draconic_rf_storage` (energy pylon) | `getEnergyStored`, `getMaxEnergyStored`, `getTransferPerTick` |
| `draconic_reactor` (stabilizer or injector) | `getReactorInfo` (table: temperature, field strength, saturation, fuel conversion, status), `chargeReactor`, `activateReactor`, `stopReactor`, `setFailSafe` |
| `flux_gate`, `fluid_gate` | flow limits |

A Draconic reactor controller must react within seconds when the field drops. It should be its own
small machine that does only that: one closeos service on a microcontroller-sized machine.

## A NIDAS-like system on closeos

What NIDAS does in GTNH: power display, machine and maintenance alarms, AE2 auto-stocking, an AR
overlay, and a main server with local servers for big bases. On closeos:

| Part | closeos piece |
|---|---|
| Find machines by what they can do | module `devices`, with names from `/etc/devices.lua` |
| Power display | service `power`: RF stores, GT substations and energy containers, AE2 |
| AE2 auto-stocking | service `stock`, with the list in `/etc/stock.lua` |
| Main and local servers | `probe` on the local machines, `dash` on the display server, `relay` between networks |
| Alarms | service `alarm` (redstone), `telemetry` to an HTTP endpoint |
| Screen | `status` or `dash` |
| Maintenance and stopped machines | not built in: write a service with `getMaintenanceProblems` and `isActive` |
| AR overlay | not built in |

Each local machine runs one or two services and sends its values. The display server draws them.
This splits the indirect calls over many machines, so one machine does not wait on 100 ticks
per cycle.
