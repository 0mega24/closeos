#!/usr/bin/env bash
# Builds the rack demo in a running Ocelot (the fork with the control port, rack commands
# included) and starts it.
#
#   rack servers 0-2 (hub, boiler, grid): network cards on the rack's left side
#   hub: the admin console; its own side (GPU) on the right, where the screen is
#   boiler: a linked card to "mine", and the relay service between it and the rack network
#   Relay block on the rack's left side -> "outpost" computer
#   "mine": a computer that only has the linked card
#   every machine: a data card, so all packets are signed (machines/roles/demo-net.lua)
#
# Usage: tools/rack-demo.sh   (run from the repo root; it builds machines/demo/*)
set -euo pipefail
PORT=${OCELOT_CONTROL_PORT:-7791}
CHANNEL=closeos-demo

oc() { # oc '<json>': one control command; prints the result, stops on an error
  exec 3<>/dev/tcp/127.0.0.1/"$PORT"
  printf '%s\n' "$1" >&3
  local reply
  IFS= read -r -t 30 reply <&3
  exec 3>&-
  case $reply in
  '{"ok":true'*) printf '%s\n' "$reply" ;;
  *) echo "control: $1 -> $reply" >&2 && exit 1 ;;
  esac
}
result() { sed -E 's/.*"result":"?([^"}]*)"?}$/\1/'; }

for p in hub boiler grid outpost mine; do lua tools/build.lua "demo/$p" >/dev/null; done

# put <machine> <item>...: puts each item in the first free slot that takes it
put() {
  local m=$1
  shift
  for item in "$@"; do oc "{\"cmd\":\"slot.put\",\"id\":\"$m\",\"item\":\"$item\"}" >/dev/null; done
}

# empty <machine>: takes out every item (Ocelot fills a new server with default parts)
empty() {
  local slot
  for slot in $(oc "{\"cmd\":\"slots\",\"id\":\"$1\"}" | grep -o '"item":"[^"]*","kind":"[A-Za-z]*","slot":[0-9]*' | grep -o '[0-9]*$'); do
    oc "{\"cmd\":\"slot.clear\",\"id\":\"$1\",\"slot\":$slot}" >/dev/null
  done
}

disk() { # disk <node> <machine>: adds a hard disk and copies build/<machine> into its host folder
  local slot dir
  slot=$(oc "{\"cmd\":\"slot.put\",\"id\":\"$1\",\"item\":\"Hard Disk Drive (Tier 1)\"}" | result)
  dir=$(oc "{\"cmd\":\"disk\",\"id\":\"$1\",\"slot\":$slot}" | sed -E 's/.*"path":"([^"]*)".*/\1/')
  mkdir -p "$dir"
  cp -r "build/$2/." "$dir/"
}

BASE=("CPU (Tier 2)" "Memory (Tier 2)" "Lua BIOS")

RACK=$(oc '{"cmd":"node.add","type":"Rack","x":500,"y":60}' | result)
SCREEN=$(oc '{"cmd":"node.add","type":"Screen (Tier 2)","x":640,"y":60}' | result)
RELAY=$(oc '{"cmd":"node.add","type":"Relay","x":500,"y":200}' | result)
OUTPOST=$(oc '{"cmd":"node.add","type":"Computer Case (Tier 2)","x":500,"y":320}' | result)
MINE=$(oc '{"cmd":"node.add","type":"Computer Case (Tier 3)","x":700,"y":320}' | result) # a linked card needs a tier 3 slot
oc "{\"cmd\":\"connect\",\"a\":\"$RACK\",\"aPort\":\"right\",\"b\":\"$SCREEN\"}" >/dev/null
oc "{\"cmd\":\"connect\",\"a\":\"$RACK\",\"aPort\":\"left\",\"b\":\"$RELAY\"}" >/dev/null
oc "{\"cmd\":\"connect\",\"a\":\"$RELAY\",\"b\":\"$OUTPOST\"}" >/dev/null

i=0
for p in hub boiler grid; do
  oc "{\"cmd\":\"rack.put\",\"id\":\"$RACK\",\"slot\":$i,\"item\":\"Server (Tier 2)\"}" >/dev/null
  empty "$RACK/$i"
  put "$RACK/$i" "${BASE[@]}" "Network Card" "Data Card (Tier 1)"
  [ $p = hub ] && put "$RACK/$i" "Graphics Card (Tier 1)"
  [ $p = boiler ] && put "$RACK/$i" "Linked Card"
  disk "$RACK/$i" "demo/$p"
  oc "{\"cmd\":\"rack.connect\",\"id\":\"$RACK\",\"slot\":$i,\"card\":0,\"side\":\"left\"}" >/dev/null
  i=$((i + 1))
done
oc "{\"cmd\":\"rack.connect\",\"id\":\"$RACK\",\"slot\":0,\"side\":\"right\"}" >/dev/null

put "$OUTPOST" "${BASE[@]}" "Network Card" "Data Card (Tier 1)"
disk "$OUTPOST" demo/outpost
put "$MINE" "${BASE[@]}" "Linked Card" "Data Card (Tier 1)"
disk "$MINE" demo/mine

# A linked pair is two cards with the same channel.
for m in "$RACK/1" "$MINE"; do
  slot=$(oc "{\"cmd\":\"slots\",\"id\":\"$m\"}" | grep -o '{[^{}]*"item":"Linked Card"[^{}]*}' | grep -o '"slot":[0-9]*' | cut -d: -f2)
  oc "{\"cmd\":\"card.channel\",\"id\":\"$m\",\"slot\":$slot,\"channel\":\"$CHANNEL\"}" >/dev/null
done

oc '{"cmd":"resume"}' >/dev/null
for m in "$RACK/0" "$RACK/1" "$RACK/2" "$OUTPOST" "$MINE"; do
  oc "{\"cmd\":\"power\",\"id\":\"$m\",\"state\":\"on\"}" >/dev/null
done
oc "{\"cmd\":\"rack\",\"id\":\"$RACK\"}"
echo "rack=$RACK screen=$SCREEN relay=$RELAY outpost=$OUTPOST mine=$MINE"
