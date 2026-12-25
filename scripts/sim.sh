#!/usr/bin/env bash
# Start the simulator (if needed) and load an app into it.
#
#   scripts/sim.sh <app> [device]
#
# In the simulator: Settings > Low Power Mode shows the always-on layout,
# File > View Memory shows peak memory, and Settings > Display > Burn-In
# Protection checks the 10 % rule.
set -euo pipefail

APP="${1:?usage: scripts/sim.sh <app> [device]}"
DEVICE="${2:-fenix8pro47mm}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/sdk-env.sh"

PRG="$ROOT/apps/$APP/bin/$APP.prg"
[ -f "$PRG" ] || "$ROOT/scripts/build.sh" "$APP" "$DEVICE"

# One of this computer's places in the pool while the app is up, until this
# script ends (Ctrl-C). The simulator itself is the shared one, not the
# pool's: those never come to the front, and this one is for looking at and
# pressing. scripts/simlock.sh is claimed for checkouts from before the pool.
eval "$("$ROOT/scripts/simpool.py" take --here --what "$APP on $DEVICE, to look at" --pid $$)" || exit 3
trap '"$ROOT/scripts/simlock.sh" release >/dev/null 2>&1; "$ROOT/scripts/simpool.py" give >/dev/null' EXIT
"$ROOT/scripts/simlock.sh" claim 60

if ! pgrep -f "ConnectIQ.app/Contents/MacOS/[s]imulator" >/dev/null 2>&1; then
    "$SDK/bin/connectiq" &
    sleep 14
fi
# monkeydo loads into whatever is on port 1234: the shared simulator, or it says why not
"$ROOT/scripts/sharedsim.sh" check || exit 1
"$SDK/bin/monkeydo" "$PRG" "$DEVICE"
