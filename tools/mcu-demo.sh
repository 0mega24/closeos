#!/usr/bin/env bash
# Builds the microcontroller demo in a running Ocelot (the fork with the control port) and checks
# it, one EEPROM after the other:
#   lab: a computer with a wireless card and the console (machines/demo/lab.lua)
#   a microcontroller with a wireless card and a redstone card. Its EEPROM reads its code from
#   build/demo/<machine>.eeprom.lua, so a new build needs only a power off and on.
#   1. mcu-sensor: redstone input 7 on its back; lab receives "state" packets with fill=7
#   2. mcu-switch: lab sends ("rs", "door", 1, 15); the switch answers, and its top output is 15
#   3. mcu-broken: lab receives the "err" packet of the task that fails
#
# Usage: tools/mcu-demo.sh   (run from the repo root)
set -euo pipefail
PORT=${OCELOT_CONTROL_PORT:-7791}

oc() { # oc '<json>': one control command; prints the result, stops on an error
  exec 3<>/dev/tcp/127.0.0.1/"$PORT"
  printf '%s\n' "$1" >&3
  local reply
  IFS= read -r -t 60 reply <&3
  exec 3>&-
  case $reply in
  '{"ok":true'*) printf '%s\n' "$reply" ;;
  *) echo "control: $1 -> $reply" >&2 && exit 1 ;;
  esac
}
result() { sed -E 's/.*"result":"?([^"}]*)"?}$/\1/'; }

for m in lab mcu-sensor mcu-switch mcu-broken; do lua tools/build.lua "demo/$m"; done

put() { # put <node> <item>...: each item in the first free slot that takes it
  local m=$1
  shift
  for item in "$@"; do oc "{\"cmd\":\"slot.put\",\"id\":\"$m\",\"item\":\"$item\"}" >/dev/null; done
}

empty() { # empty <node>: takes out every item (Ocelot fills some new nodes with default parts)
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

LAB=$(oc '{"cmd":"node.add","type":"Computer Case (Tier 3)","x":100,"y":620}' | result)
SCREEN=$(oc '{"cmd":"node.add","type":"Screen (Tier 2)","x":240,"y":620}' | result)
MCU=$(oc '{"cmd":"node.add","type":"Microcontroller","x":420,"y":620}' | result)
oc "{\"cmd\":\"connect\",\"a\":\"$LAB\",\"b\":\"$SCREEN\"}" >/dev/null
empty "$LAB"
put "$LAB" "CPU (Tier 2)" "Memory (Tier 2)" "Lua BIOS" "Graphics Card (Tier 1)" "Wireless Net. Card (Tier 2)"
disk "$LAB" demo/lab
empty "$MCU"
put "$MCU" "CPU (Tier 1)" "Memory (Tier 1)" "EEPROM" "Wireless Net. Card (Tier 2)" "Redstone Card (Tier 1)"
slot_of() { # slot_of <node> <item>: the slot that holds the item
  oc "{\"cmd\":\"slots\",\"id\":\"$1\"}" | grep -o "\"item\":\"$2\",\"kind\":\"[A-Za-z]*\",\"slot\":[0-9]*" | grep -o '[0-9]*$'
}
EEPROM_SLOT=$(slot_of "$MCU" EEPROM)
REDSTONE_SLOT=$(slot_of "$MCU" "Redstone Card (Tier 1)")
oc "{\"cmd\":\"redstone.input\",\"id\":\"$MCU\",\"slot\":$REDSTONE_SLOT,\"side\":\"back\",\"level\":7}" >/dev/null

oc "{\"cmd\":\"power\",\"id\":\"$LAB\",\"state\":\"on\"}" >/dev/null
sleep 5

# run <mcu machine> <console line>: flashes the machine, starts the microcontroller, types the
# line in the lab console and shows the newest lines of the lab screen.
run() {
  oc "{\"cmd\":\"power\",\"id\":\"$MCU\",\"state\":\"off\"}" >/dev/null
  oc "{\"cmd\":\"eeprom.source\",\"id\":\"$MCU\",\"slot\":$EEPROM_SLOT,\"source\":\"$PWD/build/demo/$1.eeprom.lua\"}" >/dev/null
  oc "{\"cmd\":\"power\",\"id\":\"$MCU\",\"state\":\"on\"}" >/dev/null
  oc "$(printf '{"cmd":"type","id":"%s","keys":"%s<CR>"}' "$SCREEN" "$2")" >/dev/null
  sleep "${3:-12}"
  echo "== $1"
  oc "{\"cmd\":\"screen\",\"id\":\"$SCREEN\"}" | grep -o '"lines":\[.*\]' | sed 's/","/\n/g' | grep -v '^ *$' | tail -4
  oc "{\"cmd\":\"machine\",\"id\":\"$MCU\"}" | grep -o '"error":[^,]*,\|"memory":{[^}]*}' | tr '\n' ' '
  echo
}

# The console line: wait for 3 packets and show name, kind and first value of each.
LISTEN='=(function() local m, out = require(\"msg\"), {} for i = 1, 3 do local p = m.recv(4) if p then out[#out + 1] = p.name .. \" \" .. p.kind .. \" \" .. (tostring(p[1]):gsub(\"\\n\", \" \")) end end return table.concat(out, \" | \") end)()'
run mcu-sensor "$LISTEN"
run mcu-switch "$(sed 's/local m, out = require(\\"msg\\"), {}/local m, out = require(\\"msg\\"), {} os.sleep(1) m.send(\\"rs\\", \\"door\\", 1, 15)/' <<<"$LISTEN")"
echo "redstone outputs (0 bottom ... 5 left):" $(oc "{\"cmd\":\"redstone\",\"id\":\"$MCU\",\"slot\":$REDSTONE_SLOT}" | grep -o '"output":\[[^]]*\]')
run mcu-broken "$LISTEN"
echo "lab $LAB, screen $SCREEN, microcontroller $MCU"
