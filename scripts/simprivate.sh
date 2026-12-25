#!/usr/bin/env bash
# A Connect IQ simulator of this worktree's own, beside the shared one, so a
# session can test and capture without waiting on scripts/simlock.sh.
#
#   scripts/simprivate.sh start     # start it (if it isn't running); prints its port
#   scripts/simprivate.sh port      # its port, or nothing (exit 1) when it isn't running
#   scripts/simprivate.sh pid       # its process id, likewise
#   scripts/simprivate.sh stop      # quit it
#   scripts/simprivate.sh do <prg> <device> [-t [test]]   # monkeydo, on it
#
# While it runs, scripts/test.sh and the review skill's sim-shot.sh use it
# instead of the shared simulator, and skip the lock.
#
# How: the simulator allows one instance per home folder (a lock file,
# ~/Sim-<user>), keeps the watch's storage under $TMPDIR/com.garmin.connectiq,
# and listens on $SHELL_SERVER_PORT (1234 by default). So this one gets its own home (linking back only the
# Garmin folders: SDKs, devices, fonts, the developer key), its own TMPDIR,
# its own port, and its own copy of the app under another program name. monkeydo itself ignores $SHELL_SERVER_PORT: it tries
# ports 1234 to 1238 and takes the first that answers, which is the shared
# simulator. So `do` runs monkeydo's Java with a shell of our own
# (scripts/simprivate-shell) that connects to this simulator's port
# whatever port it is handed, and refuses to run without one. Never call
# the SDK's monkeydo for the private simulator. Needs the sandbox off (it
# opens a window).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ME="${CIQ_SIM_ID:-$(basename "$ROOT")}"
DIR="${CIQ_PRIVATE_DIR:-/tmp/ciq-private-$ME}"
source "$ROOT/scripts/sdk-env.sh"

running() {
    [ -f "$DIR/pid" ] && kill -0 "$(cat "$DIR/pid")" 2>/dev/null
}

case "${1:-}" in
    start)
        if running; then
            cat "$DIR/port"
            exit 0
        fi
        mkdir -p "$DIR/home/Library/Application Support" "$DIR/tmp"
        # a lock file a killed simulator left (Sim-<user>) makes the next one
        # quit at once; none of ours is running, so it is stale
        rm -f "$DIR/home"/Sim-*
        ln -sfn "$HOME/Library/Application Support/Garmin" "$DIR/home/Library/Application Support/Garmin"
        ln -sfn "$HOME/.garmin" "$DIR/home/.garmin"
        # the first free port from 1241
        PORT="${CIQ_PRIVATE_PORT_FROM:-1241}"   # the pool gives each of its places its own
        while lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; do
            PORT=$((PORT + 1))
        done
        # a copy of the app with its program renamed, so that restarting the
        # shared simulator by name (killall simulator, pkill -f ConnectIQ.app)
        # leaves this one running. It sits in a folder that mirrors the SDK's
        # bin (links to everything else there), since it reads version.txt
        # and the like from beside itself.
        APP="$DIR/bin/CIQPrivate.app"
        if [ "$(cat "$DIR/sdk" 2>/dev/null)" != "$SDK" ] || [ ! -x "$APP/Contents/MacOS/ciqprivate" ] \
            || [ "$(plutil -extract LSBackgroundOnly raw "$APP/Contents/Info.plist" 2>/dev/null)" != true ]; then
            rm -rf "$DIR/bin" "$DIR/CIQPrivate.app"
            mkdir -p "$DIR/bin"
            for f in "$SDK/bin/"*; do
                [ "$(basename "$f")" = "ConnectIQ.app" ] || ln -s "$f" "$DIR/bin/$(basename "$f")"
            done
            cp -R "$SDK/bin/ConnectIQ.app" "$APP"
            mv "$APP/Contents/MacOS/simulator" "$APP/Contents/MacOS/ciqprivate"
            plutil -replace CFBundleExecutable -string ciqprivate "$APP/Contents/Info.plist"
            # An app macOS will never make the active one (LSBackgroundOnly):
            # no Dock icon, no place in the app switcher, and it cannot take
            # the front or the keyboard, while its window still opens, draws
            # and can be captured. A test run starts one of these per app and
            # watch, and each took the front for about three seconds from
            # whatever the owner was in. LSUIElement (2026-11-29) only took
            # the Dock icon away; `open -g` alone held only while the owner
            # was typing. Measured 2026-12-01: five starts, the front taken 0
            # times, while other sessions' LSUIElement simulators took it in
            # the same seconds.
            plutil -replace LSBackgroundOnly -bool true "$APP/Contents/Info.plist"
            codesign --force --deep --sign - "$APP" 2>/dev/null   # an edited bundle must be re-signed to run
            echo "$SDK" >"$DIR/sdk"
        fi
        # Started through `open -g`, a launch in the background, so its window
        # opens behind the one being worked in (run straight from the shell it
        # opened on top of everything). Not `open -j` (hidden): a hidden
        # simulator never opens its port. A load into a running simulator
        # never took the front, either way.
        : >"$DIR/log"
        if open -g -n --env HOME="$DIR/home" --env TMPDIR="$DIR/tmp/" --env SHELL_SERVER_PORT="$PORT" \
                --stdout "$DIR/log" --stderr "$DIR/log" "$APP" --args -ApplePersistenceIgnoreState YES 2>>"$DIR/log"; then
            for _ in $(seq 40); do
                pgrep -f "$APP/Contents/MacOS/ciqprivate" >"$DIR/pid" 2>/dev/null && break
                sleep 0.25
            done
        else
            # where `open` can't be used (no session with a window server to ask), as before
            (cd "$DIR/tmp" && HOME="$DIR/home" TMPDIR="$DIR/tmp/" SHELL_SERVER_PORT="$PORT" \
                exec nohup "$APP/Contents/MacOS/ciqprivate" -ApplePersistenceIgnoreState YES >"$DIR/log" 2>&1) &
            echo $! >"$DIR/pid"
        fi
        echo "$PORT" >"$DIR/port"
        # A simulator macOS offers to "reopen windows" for never listens until
        # the dialog is answered: ApplePersistenceIgnoreState skips it
        # (2026-11-26, every private simulator stuck that way under load).
        # A loaded machine can take most of a minute to listen.
        for _ in $(seq 60); do
            lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1 && break
            # on another port instead (below): stopped at once, not after the minute's
            # wait. On 1234 every other session's monkeydo loaded into it through that
            # minute, and the shared simulator, restarting, was pushed to 1235 (2026-12-05)
            if [ -f "$DIR/pid" ] && [ -n "$(cat "$DIR/pid")" ] \
                    && lsof -nP -a -p "$(cat "$DIR/pid")" -iTCP -sTCP:LISTEN 2>/dev/null | grep -v ":$PORT " | grep -q LISTEN; then
                break
            fi
            sleep 1
        done
        running || { echo "the private simulator didn't start; see $DIR/log" >&2; exit 1; }
        # It must be this simulator that listens there. One started a
        # moment after its predecessor was stopped came up on 1234 instead
        # of the port it was given (2026-11-27): the port every monkeydo
        # tries first, so other sessions' loads would have landed in it,
        # while `do` here found nobody on the port in the file. Never leave
        # one like that running.
        if ! lsof -nP -a -p "$(cat "$DIR/pid")" -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; then
            kill "$(cat "$DIR/pid")" 2>/dev/null || true
            rm -f "$DIR/pid" "$DIR/port" "$DIR/home"/Sim-*
            echo "the private simulator didn't take port $PORT (see $DIR/log); stopped it: wait a few seconds and start again" >&2
            exit 1
        fi
        echo "$PORT"
        ;;
    port)
        running && cat "$DIR/port" || exit 1
        ;;
    pid)
        running && cat "$DIR/pid" || exit 1
        ;;
    do)
        running || { echo "the private simulator isn't running: scripts/simprivate.sh start" >&2; exit 1; }
        shift
        PRG="${1:?usage: simprivate.sh do <prg> <device> [-t [test]]}"
        DEVICE="${2:?usage: simprivate.sh do <prg> <device> [-t [test]]}"
        shift 2
        CIQ_PRIVATE_PORT="$(cat "$DIR/port")" exec java -classpath "$SDK/bin/monkeybrains.jar" \
            com.garmin.monkeybrains.monkeydodeux.MonkeyDoDeux -f "$PRG" -d "$DEVICE" \
            -s "$ROOT/scripts/simprivate-shell" "$@"
        ;;
    stop)
        if running; then
            kill "$(cat "$DIR/pid")"
            for _ in $(seq 10); do running || break; sleep 1; done
        fi
        rm -f "$DIR/pid" "$DIR/port" "$DIR/home"/Sim-*
        ;;
    *)
        echo "usage: scripts/simprivate.sh start|port|pid|stop|do" >&2
        exit 2
        ;;
esac
