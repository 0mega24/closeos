# Networking

closeos machines talk with the `msg` module. It uses every network card, wireless card and linked
card in the machine at the same time. Services build on it: `probe` sends values, `dash` shows
them, `remote` accepts commands, `relay` joins networks.

## Packets

A packet is `(name, id, kind, values...[, sig])` on port 4710:

| Field | What it is |
|---|---|
| `name` | the sender: `name` in `/etc/msg.lua`, else the first 8 characters of the computer address |
| `id` | in-game time * 1000 + a random number. A task gets each id one time, so copies from two paths (two relays, a rack, a relay service) are dropped. |
| `kind` | what the packet is: `state`, `ping`, `pong`, `cmd`, `res`, or your own |
| `values` | up to 5 values (4 when signed): nil, boolean, number or string |
| `sig` | only with a key: the signature |

OpenComputers limits: 8 values and 8192 bytes for each packet. For more data, put it in one string
with `msg.encode(t)` (`key=value` lines) and read it with `msg.decode(s)`. These are not Lua code,
so a received packet cannot run code on your machine.

```lua
local msg = require("msg")
msg.send("temp", 812)                 -- to every machine that one of our cards reaches
local p = msg.recv(5)                 -- wait up to 5 s; nil on timeout
if p and p.kind == "temp" then
  print(p.name, p[1], p.distance)     -- sender, first value, distance (nil on a linked card)
  msg.reply(p, "ok")                  -- to the sender only, over the card that the packet came on
end
```

Each task gets each packet one time. Two services can both call `msg.recv`, and both get the
packet. A task gets only packets that come while it waits in `msg.recv`.

## Signed packets

Without a key, any machine on the network can send packets with any name. To prevent this, give
all your machines the same key and a data card:

```lua
etc = { msg = { key = "a long secret of your own" } }
```

Each packet then has an HMAC-SHA-256 signature, made from the key and its fields. A tier 1 data card
is enough. A machine with a key drops
packets that have no good signature, and packets that are more than 3600 in-game seconds old
(about 50 real seconds), so an old packet cannot be sent again later. The key is in plain text in
`/gen/<id>/etc/msg.lua` on each disk: a player who can open the computer can read it.

## Remote commands

The `remote` service runs console commands from other machines. In a console:

```
remote boiler status
remote boiler restart reactor
```

In code: `local text, err = msg.request("boiler", "status", 5)`.

`remote` obeys a command only when it is signed (key and data card on both machines) or when it
came over a linked card. A linked card has only one pair, so its packets cannot come from a
stranger. `insecure = true` in `/etc/remote.lua` makes it obey all packets. Use that only on a
network that nobody else can get to.

## Hardware

| Hardware | How it works with closeos |
|---|---|
| Network card | Wired. Reaches all machines on the same cable network. |
| Wireless card | Reaches machines in its range (T1 16 blocks, T2 up to 400). |
| Linked card | Reaches its one pair, at any distance and across dimensions. It has no ports. Needs a T3 slot (or a server). Make the pair in a crafting grid. |
| Relay block | Joins cable networks. It forwards one packet per 5 ticks, keeps 20 in its queue and drops a packet after 5 hops. With a wireless card in it, it also joins wireless. |
| `relay` service | A machine with two or more cards that passes packets between them. No 5-tick limit, and it joins linked cards too. Copies are dropped by id, so loops do no harm. |
| Server rack | Each server has its cards on one of the rack sides (set in the rack GUI). Servers hear each other only when their cards are on the same side. In relay mode, the rack also passes packets to the other sides. |

## Rack demo

`tools/rack-demo.sh` builds a network in Ocelot Desktop and starts it. It needs an Ocelot build with
a control port, which is not published yet. The machine files in `machines/demo/` work without it:
build them with `make image M=demo/<name>` and install them by hand on this network:

- A rack with three servers: `hub` (GPU, screen and the console), `boiler` (also a linked card)
  and `grid`. All three have network and data cards.
- `outpost`, a computer behind a relay block.
- `mine`, a computer with a linked card (paired with `boiler`) and no network card. `boiler` runs `relay`,
  so `mine` is on the network.

`boiler`, `grid`, `outpost` and `mine` run `probe`, `remote` and `sim`. All machines sign with the
demo key (`machines/roles/demo-net.lua`). On the hub console, try `remote mine status` or
`remote grid ps`. Add `dash` to the hub to see all machines and their ping on each path.
