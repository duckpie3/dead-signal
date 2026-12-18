#!/bin/sh
# Dead Signal night light helper for hyprsunset v0.3/v0.4+.
# Uses live `hyprctl hyprsunset` IPC when a daemon is running (instant, zero flicker),
# and spawns `hyprsunset` cleanly in the background if none is running yet.
#
# Usage:
#   nightlight.sh on <temp_kelvin>
#   nightlight.sh off

set -eu

ACTION="${1:-off}"
TEMP="${2:-3400}"
LOG="${XDG_RUNTIME_DIR:-/tmp}/deadsignal-hyprsunset.log"

ipc() {
    command -v hyprctl >/dev/null 2>&1 || return 1
    out="$(hyprctl hyprsunset "$@" 2>&1)" || return 1
    case "$out" in
        *Couldn\'t*|*couldn\'t*|*Invalid*|*invalid*|*error*|*Error*|*failed*|*Failed*)
            return 1
            ;;
    esac
    return 0
}

if [ "$ACTION" = "off" ]; then
    if ipc identity; then
        exit 0
    fi
    pkill -x hyprsunset 2>/dev/null || true
    exit 0
fi

# Fast path: talk to an already-running hyprsunset daemon (zero flicker).
if ipc temperature "$TEMP"; then
    exit 0
fi

if ! command -v hyprsunset >/dev/null 2>&1; then
    echo "hyprsunset is not installed" >&2
    exit 1
fi

# If a stale hyprsunset process exists without a working IPC socket, replace it.
if pgrep -x hyprsunset >/dev/null 2>&1; then
    pkill -x hyprsunset 2>/dev/null || true
    sleep 0.2
fi

: > "$LOG"
setsid hyprsunset -t "$TEMP" </dev/null >"$LOG" 2>&1 &
pid=$!

sleep 0.3

if kill -0 "$pid" 2>/dev/null; then
    exit 0
fi

# One last IPC check in case an external daemon came up at the same time.
if ipc temperature "$TEMP"; then
    exit 0
fi

err="$(grep -iE 'error|fail|already|support|invalid|couldn' "$LOG" | tail -n 1 || true)"
if [ -z "$err" ]; then
    err="$(tail -n 1 "$LOG" 2>/dev/null || true)"
fi
echo "${err:-hyprsunset exited unexpectedly}" >&2
exit 1
