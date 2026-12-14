#!/bin/sh
# Dead Signal screen recorder wrapper.
# Usage: record.sh <backend> <output_file> <pid_file> <monitor> <geom> <audio_mode> <fps>
#   backend:    auto | wf-recorder | wl-screenrec
#   monitor:    output name (e.g. eDP-1) or ""
#   geom:       "x,y WxH" (logical global coords) or "" for full monitor
#   audio_mode: none | system | mic
#   fps:        integer framerate (e.g. 60)

set -eu

BACKEND="${1:-auto}"
OUT="${2:?missing output path}"
PIDFILE="${3:?missing pid file}"
MONITOR="${4:-}"
GEOM="${5:-}"
AUDIO="${6:-none}"
FPS="${7:-60}"

mkdir -p "$(dirname "$OUT")" "$(dirname "$PIDFILE")"

pick_backend() {
    if [ "$BACKEND" != "auto" ]; then
        if command -v "$BACKEND" >/dev/null 2>&1; then
            echo "$BACKEND"
            return 0
        fi
        echo "Recorder '$BACKEND' is not installed." >&2
        return 1
    fi
    if command -v wf-recorder >/dev/null 2>&1; then
        echo "wf-recorder"
        return 0
    fi
    if command -v wl-screenrec >/dev/null 2>&1; then
        echo "wl-screenrec"
        return 0
    fi
    echo "No Wayland screen recorder found. Install wf-recorder (sudo pacman -S wf-recorder) or wl-screenrec." >&2
    return 1
}

BIN="$(pick_backend)"

audio_dev=""
if [ "$AUDIO" = "system" ] && command -v pactl >/dev/null 2>&1; then
    sink="$(pactl get-default-sink 2>/dev/null || true)"
    [ -n "$sink" ] && audio_dev="${sink}.monitor"
elif [ "$AUDIO" = "mic" ] && command -v pactl >/dev/null 2>&1; then
    src="$(pactl get-default-source 2>/dev/null || true)"
    [ -n "$src" ] && audio_dev="$src"
fi

# Record our own PID so Recorder.qml can send SIGINT directly to the exec'd recorder process.
echo "$$" > "$PIDFILE"

if [ "$BIN" = "wf-recorder" ]; then
    set -- wf-recorder -f "$OUT" -r "$FPS" -c libx264 -x yuv420p -p preset=veryfast -p crf=20
    if [ -n "$GEOM" ]; then
        set -- "$@" -g "$GEOM"
    elif [ -n "$MONITOR" ]; then
        set -- "$@" -o "$MONITOR"
    fi
    if [ -n "$audio_dev" ]; then
        set -- "$@" --audio="$audio_dev"
    elif [ "$AUDIO" != "none" ]; then
        set -- "$@" --audio
    fi
    exec "$@"
else
    set -- wl-screenrec -f "$OUT"
    if [ -n "$GEOM" ]; then
        set -- "$@" -g "$GEOM"
    elif [ -n "$MONITOR" ]; then
        set -- "$@" -o "$MONITOR"
    fi
    if [ -n "$audio_dev" ]; then
        set -- "$@" --audio --audio-device "$audio_dev"
    elif [ "$AUDIO" != "none" ]; then
        set -- "$@" --audio
    fi
    exec "$@"
fi
