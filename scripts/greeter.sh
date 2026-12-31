#!/bin/sh
# Installs the Dead Signal login screen for greetd, and keeps its theme and wallpaper in step with yours.
#
#   sudo sh scripts/greeter.sh install     copy the config, make the state folder, write the Hyprland config
#   sudo sh scripts/greeter.sh sync        sync themes, current theme and wallpaper (and enable auto-sync)
#
# It never edits /etc/greetd/config.toml: `install` prints the lines to put there.
set -eu

SRC=$(cd "$(dirname "$0")/.." && pwd)
SHARE=/usr/local/share/deadsignal-greeter
STATE=/var/lib/deadsignal-greeter
# Hyprland 0.55 and newer read a Lua config, older ones the .conf format. Force one with FORMAT=lua or FORMAT=conf.
FORMAT=${FORMAT:-}
GUSER=${GREETD_USER:-greeter}
WHO=${SUDO_USER:-$(id -un)}

if [ "$(id -u)" -ne 0 ]; then echo "run this with sudo" >&2; exit 1; fi
HOME_DIR=$(getent passwd "$WHO" | cut -d: -f6)
if [ -z "$FORMAT" ]; then
    FORMAT=conf
    ver=$(Hyprland --version 2>/dev/null | grep -o '[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*' | head -n1 | cut -d. -f1,2)
    minor=${ver#*.}
    if [ -f "$HOME_DIR/.config/hypr/hyprland.lua" ] || { [ -n "$ver" ] && [ "${ver%%.*}" -eq 0 ] && [ "$minor" -ge 55 ]; } || { [ -n "$ver" ] && [ "${ver%%.*}" -gt 0 ]; }; then
        FORMAT=lua
    fi
fi
if [ "$FORMAT" = lua ]; then HCONF=/etc/greetd/deadsignal-hyprland.lua; else HCONF=/etc/greetd/deadsignal-hyprland.conf; fi
if command -v start-hyprland >/dev/null 2>&1; then LAUNCH="start-hyprland -- -c $HCONF"; else LAUNCH="Hyprland --config $HCONF"; fi
USTATE=${XDG_STATE_HOME:-$HOME_DIR/.local/state}/deadsignal

sync_state() {
    mkdir -p "$STATE"
    if [ -d "$SHARE" ]; then
        mkdir -p "$SHARE/themes"
        rm -f "$SHARE"/themes/*.json
        cp -a "$SRC"/themes/*.json "$SHARE/themes/"
        chmod 644 "$SHARE"/themes/*.json
        if [ -d "$SHARE/config" ] && [ -f "$SRC/config/Themes.qml" ]; then
            cp "$SRC/config/Themes.qml" "$SHARE/config/Themes.qml"
            chmod 644 "$SHARE/config/Themes.qml"
        fi
    fi
    if [ -f "$USTATE/theme.json" ]; then
        cp "$USTATE/theme.json" "$STATE/theme.json"
    elif [ ! -f "$STATE/theme.json" ]; then
        printf '{"id":"dark"}\n' > "$STATE/theme.json"
    fi
    if [ -f "$USTATE/wallpaper.json" ]; then
        f=$(sed -n 's/.*"file" *: *"\([^"]*\)".*/\1/p' "$USTATE/wallpaper.json")
        if [ -n "$f" ] && [ -f "$f" ]; then cp "$f" "$STATE/wallpaper"; else echo "wallpaper not found: $f" >&2; fi
    fi
    chown "$GUSER": "$STATE" 2>/dev/null || echo "note: user '$GUSER' not found, set GREETD_USER" >&2
    [ -f "$STATE/greeter.json" ] && chown "$GUSER": "$STATE/greeter.json" 2>/dev/null || true
    # Make synced theme & wallpaper files writable by the desktop user and readable by greeter,
    # so future theme and wallpaper switches in the shell update the greeter automatically.
    chown "$WHO:$GUSER" "$STATE/theme.json" 2>/dev/null || chown "$WHO": "$STATE/theme.json" 2>/dev/null || true
    chmod 644 "$STATE/theme.json"
    if [ -f "$STATE/wallpaper" ]; then
        chown "$WHO:$GUSER" "$STATE/wallpaper" 2>/dev/null || chown "$WHO": "$STATE/wallpaper" 2>/dev/null || true
        chmod 644 "$STATE/wallpaper"
    fi
    echo "synced themes, state and wallpaper from $USTATE to $STATE"
}

case "${1:-}" in
install)
    rm -rf "$SHARE"
    mkdir -p "$SHARE"
    cp -a "$SRC"/. "$SHARE"/
    rm -f "$SHARE"/*.tar.gz
    chmod -R a+rX "$SHARE"
    mkdir -p "$STATE"
    chown "$GUSER": "$STATE" 2>/dev/null || echo "note: user '$GUSER' not found, set GREETD_USER" >&2
    rm -f /etc/greetd/deadsignal-hyprland.conf /etc/greetd/deadsignal-hyprland.lua
    END="qs -p $SHARE/greeter.qml; hyprctl dispatch exit; sleep 1; pkill -x Hyprland"
    if [ "$FORMAT" = lua ]; then
        cat > "$HCONF" <<EOF
-- Hyprland for the login screen only. It starts the greeter and exits when the greeter does.
hl.env("DEADSIGNAL_STATE_DIR", "$STATE")
hl.env("XDG_CACHE_HOME", "/tmp/deadsignal-greeter-cache")
hl.config({
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
    },
    animations = { enabled = false },
    -- Set your keyboard layout(s) here, as in your own Hyprland config:
    -- input = { kb_layout = "us,es" },
})
hl.on("hyprland.start", function()
    hl.exec_cmd("sh -c '$END'")
end)
EOF
    else
        cat > "$HCONF" <<EOF
# Hyprland for the login screen only. It starts the greeter and exits when the greeter does.
env = DEADSIGNAL_STATE_DIR,$STATE
env = XDG_CACHE_HOME,/tmp/deadsignal-greeter-cache
# Set your keyboard layout(s) here, as in your own Hyprland config:
# input { kb_layout = us,es }
misc {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    force_default_wallpaper = 0
}
animations { enabled = false }
exec-once = $END
EOF
    fi
    sync_state
    cat <<EOF

Installed. Now point greetd at it, in /etc/greetd/config.toml:

[default_session]
command = "$LAUNCH"
user = "$GUSER"

Try it first without greetd:  DEADSIGNAL_GREETER_DEMO=1 qs -p $SRC/greeter.qml
(password: signal, Ctrl+Q quits). Keep a second TTY open the first time you reboot.
EOF
    ;;
sync)
    sync_state
    ;;
*)
    echo "usage: sudo sh $0 install | sync" >&2
    exit 1
    ;;
esac
