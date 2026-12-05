#!/usr/bin/env bash
# Build one app with its unit tests and run them in the simulator.
#
#   scripts/test.sh <app> [device] [test_name]
#   scripts/test.sh field
#   scripts/test.sh field fenix843mm
#
# The simulator must be running (scripts/sim.sh starts it). Output is the
# simulator console: one line per test and a RESULTS table at the end.
set -euo pipefail

APP="${1:?usage: scripts/test.sh <app> [device] [test_name]}"
DEVICE="${2:-fenix8pro47mm}"
TEST_NAME="${3:-}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/sdk-env.sh"

cd "$ROOT/apps/$APP"
mkdir -p bin
echo "monkeyc --unit-test -> apps/$APP/bin/$APP-test.prg ($DEVICE)"
set +e
"$SDK/bin/monkeyc" -d "$DEVICE" -f monkey.jungle -o "bin/$APP-test.prg" -y "$KEY" -w -l 3 --unit-test 2>&1 \
    | grep -v "The (:glance) annotation will be ignored"   # expected for Lib's glance-safe modules (CLAUDE.md)
STATUS=${PIPESTATUS[0]}
set -e
[ "$STATUS" -eq 0 ] || exit "$STATUS"

# The simulator is one process shared by every session on this Mac: claim
# it by ID for the run (scripts/simlock.sh), and give it back afterwards.
# A private simulator of this worktree's own (scripts/simprivate.sh) needs
# no claim.
# monkeydo's exit code says nothing about the tests: the run passes when
# the simulator prints a PASSED line, and that is the exit code here.
run_tests() {
    # to a file, not a pipe: the simulator shell leaves a process holding the
    # pipe open, so a capture or a tee would wait on it after the tests end
    local out; out=$(mktemp)
    "$@" > "$out" 2>&1 || true   # monkeydo exits non-zero even on a pass; under set -e that would end the script here
    cat "$out"
    grep -q "PASSED" "$out"
    local ok=$?; rm -f "$out"; return $ok
}
if "$ROOT/scripts/simprivate.sh" port >/dev/null 2>&1; then
    run_tests "$ROOT/scripts/simprivate.sh" do "bin/$APP-test.prg" "$DEVICE" -t $TEST_NAME
    exit $?
fi
"$ROOT/scripts/simlock.sh" claim 5
trap '"$ROOT/scripts/simlock.sh" release >/dev/null 2>&1 || true' EXIT

if ! pgrep -f "ConnectIQ.app/Contents/MacOS/[s]imulator" >/dev/null 2>&1; then
    # in the background (`open -g`): the SDK's connectiq brings the simulator
    # to the front, over whatever the owner is working in, and tests need no eyes
    open -g -a "$SDK/bin/ConnectIQ.app" 2>/dev/null || "$SDK/bin/connectiq" &
    sleep 14
fi
# monkeydo loads into whatever is on port 1234: the shared simulator, or it says why not
"$ROOT/scripts/sharedsim.sh" check || exit 1
run_tests "$SDK/bin/monkeydo" "bin/$APP-test.prg" "$DEVICE" -t $TEST_NAME
