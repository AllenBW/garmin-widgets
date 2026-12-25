#!/usr/bin/env bash
# Build one app with its unit tests and run them in the simulator.
#
#   scripts/test.sh <app> [device] [test_name]
#   scripts/test.sh field
#   scripts/test.sh field fenix843mm
#
# Waits in line for a free simulator (scripts/simpool.py status says who has
# them). Output is the simulator console: one line per test and a RESULTS
# table at the end.
set -euo pipefail

APP="${1:?usage: scripts/test.sh <app> [device] [test_name]}"
DEVICE="${2:-fenix8pro47mm}"
TEST_NAME="${3:-}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/sdk-env.sh"

cd "$ROOT/apps/$APP"
mkdir -p bin
# monkeyc's temporary files in a folder of this build's own: two builds at once spoil each other's in the shared one
BUILD_TMP="$(mktemp -d "${TMPDIR:-/tmp}/ciq-build.XXXXXX")"
trap 'rm -rf "$BUILD_TMP"' EXIT
export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:+$JAVA_TOOL_OPTIONS }-Djava.io.tmpdir=$BUILD_TMP"
echo "monkeyc --unit-test -> apps/$APP/bin/$APP-test.prg ($DEVICE)"
set +e
"$SDK/bin/monkeyc" -d "$DEVICE" -f monkey.jungle -o "bin/$APP-test.prg" -y "$KEY" -w -l 3 --unit-test 2>&1 \
    | grep -v "The (:glance) annotation will be ignored"   # expected for Lib's glance-safe modules (CLAUDE.md)
STATUS=${PIPESTATUS[0]}
set -e
[ "$STATUS" -eq 0 ] || exit "$STATUS"

# The next free simulator, by scripts/simpool.py, which gives it back when the
# run is over, however it ends. monkeydo's exit code says nothing about the
# tests: the run passes when the simulator prints a PASSED line, and that is
# the exit code here. A run without one that had others beside it is made once
# more alone, and that one counts.
# shellcheck disable=SC2086  # an empty test name is no argument
rm -rf "$BUILD_TMP"
exec "$ROOT/scripts/simpool.py" do --what "$APP's tests on $DEVICE" --same --want PASSED --fresh --clear \
    --seconds "${TEST_SECONDS:-600}" "bin/$APP-test.prg" "$DEVICE" -t $TEST_NAME
