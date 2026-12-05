#!/usr/bin/env bash
# sharedsim.sh check|restart: the shared simulator (the SDK's ConnectIQ.app,
# one for every session on this Mac) must be the one on port 1234, because
# the SDK's monkeydo tries 1234 first and loads into whatever answers there.
#
#   check     wait for the shared simulator to listen, then exit 0 if it is
#             on 1234; else say who is there and exit 1 (test.sh and sim.sh
#             run this before every load, instead of hanging on a load that
#             goes to the wrong simulator or nowhere)
#   restart   stop the shared simulator, wait until 1234 is free, start a new
#             one in the background and check it took 1234. It ends whatever
#             another session has loaded in it: only when it is not on 1234.
#
# Why (2026-12-05): a private simulator came up on 1234 (scripts/simprivate.sh)
# while the shared one restarted, so the shared one took 1235. Every monkeydo
# then went to the private one or hung, for every session, until the shared
# one was restarted with 1234 free. Needs the shell sandbox off.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/sdk-env.sh"

shared_pid() {
    pgrep -f "ConnectIQ.app/Contents/MacOS/[s]imulator" | head -1
}
listens() {   # listens <pid> [port]: the pid listens on that port (any port without one)
    if [ -n "${2:-}" ]; then
        lsof -nP -a -p "$1" -iTCP:"$2" -sTCP:LISTEN >/dev/null 2>&1
    else
        lsof -nP -a -p "$1" -iTCP -sTCP:LISTEN >/dev/null 2>&1
    fi
}
holder() {   # who listens on 1234, "name (pid n)", or nothing
    lsof -nP -iTCP:1234 -sTCP:LISTEN 2>/dev/null | awk 'NR==2 {print $1 " (pid " $2 ")"; exit}'
}

check() {
    local pid
    pid="$(shared_pid)"
    [ -n "$pid" ] || { echo "sharedsim.sh: the shared simulator is not running" >&2; return 1; }
    for _ in $(seq 40); do   # a simulator just started takes a while to listen
        listens "$pid" && break
        sleep 1
    done
    listens "$pid" 1234 && return 0
    local there; there="$(holder)"
    echo "sharedsim.sh: the shared simulator (pid $pid) is not on port 1234, where monkeydo loads; ${there:-nothing} is there instead. A load would land in that one or hang. scripts/sharedsim.sh restart, once nothing of yours is loaded in it." >&2
    return 1
}

restart() {
    local pid
    pid="$(shared_pid)"
    if [ -n "$pid" ]; then
        kill "$pid" 2>/dev/null
        for _ in $(seq 30); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
        kill -0 "$pid" 2>/dev/null && kill -9 "$pid" 2>/dev/null
    fi
    # a private simulator may be on 1234 a moment (simprivate.sh stops one there):
    # the shared one must start while it is free, or it takes 1235
    local free=""
    for _ in $(seq 300); do
        [ -z "$(holder)" ] && { free=1; break; }
        sleep 1
    done
    [ -n "$free" ] || { echo "sharedsim.sh: port 1234 stayed taken by $(holder) for five minutes; not started" >&2; return 1; }
    open -g -a "$SDK/bin/ConnectIQ.app"   # in the background: never over what the owner is in
    for _ in $(seq 40); do
        pid="$(shared_pid)"
        [ -n "$pid" ] && listens "$pid" 1234 && { echo "shared simulator $pid on 1234"; return 0; }
        sleep 1
    done
    check
}

case "${1:-}" in
    check) check ;;
    restart) restart ;;
    *) echo "usage: sharedsim.sh check|restart" >&2; exit 2 ;;
esac
