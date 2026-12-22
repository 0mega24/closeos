# Benchmarks: closeos, OpenOS 1.8.9, Plan9k

Ocelot Desktop, OC 1.8.9a, Lua 5.3. One machine for all runs: Creative case, CPU T2, Memory T2
(1 or 2 sticks), GPU T1, HDD T2, Lua BIOS. OpenOS and Plan9k booted from their loot floppies; closeos
booted from the HDD. Workload: `tools/bench.lua` (the same file on both systems).

"Settled" RAM: OC has no `collectgarbage`, so the script makes garbage until the GC runs and keeps
the lowest reading. A machine that only sleeps never collects, so idle readings from outside
(`machine` in Ocelot) include garbage from boot.

| | closeos | OpenOS 1.8.9 | Plan9k |
|---|---|---|---|
| Boots and runs the benchmark with 384K (1 stick) | yes | no: "not enough memory" when `lua` starts | not tried |
| Time from power-on until services or shell run | 0.6-2.8 s | ~8-10 s | ~14 s |
| Idle RAM, read from outside (not settled) | 63K | 151K | 335K |
| RAM with a small program loaded, settled | 23K | 169K | - |
| CPU per `pushSignal` | 8 us | 10 us | - |
| CPU per signal pulled (200 signals) | 292 us | 444 us | - |
| CPU per `sleep(0)` | 239 us | 399 us | - |
| CPU to start a task / thread | 5 us | 293 us | - |
| RAM for 50 sleeping tasks / threads | +36K (0.7K each) | +241K (4.8K each) | - |

Numbers are from 768K (2 sticks) unless noted, so OpenOS could run the benchmark at all.

## What it means

- RAM is the large gain: about 7x less for the base system and about 7x less for each task. A
  machine with one T1 stick (192K) has room for real work on closeos, and not much on OpenOS.
- Signal and sleep costs are only 1.5-1.7x lower. Most of the time is in OC itself: each
  `computer.pullSignal` leaves the Lua machine and resumes it later (about 12 ms of wall time per
  pull in Ocelot, even with signals already in the queue). An OS cannot remove that.
- Component calls (GPU, redstone, AE2, GT) cost the same on every OS: OC's call budget limits them.
  Fewer calls is the only way to make them faster.

## Possible kernel gains (not done)

- The main loop makes two new tables for each signal (the copy of the task list and the list of
  live tasks). With few tasks, reusing them would cut some of the 292 us.
