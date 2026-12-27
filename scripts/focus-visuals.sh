#!/bin/sh
# Dead Signal contextual grayscale helper for Hyprland (0.55-0.57+ Lua and legacy .conf).
# Safely saves and restores decoration.screen_shader and decoration.dim_inactive (avoiding
# Hyprland Discussion #16658 unfocused-window flicker when screen_shader + dim_inactive overlap).
# Does not touch hyprsunset / night light (which uses hyprland-ctm-control-v1).
#
# Usage:
#   focus-visuals.sh on  <shader_path> [lua|conf]
#   focus-visuals.sh off [lua|conf]

set -eu

ACTION="${1:-off}"
if [ "$ACTION" = "on" ]; then
    SHADER="${2:-}"
    MODE="${3:-auto}"
else
    SHADER=""
    MODE="${2:-auto}"
fi

STATE="${XDG_RUNTIME_DIR:-/tmp}/deadsignal-focus-visuals.state"

command -v hyprctl >/dev/null 2>&1 || exit 0

if [ "$MODE" = "auto" ]; then
    if hyprctl eval 'return 1' >/dev/null 2>&1; then
        MODE="lua"
    else
        MODE="conf"
    fi
fi

validate_shader() {
    case "$1" in
        ""|*[!A-Za-z0-9_./-]*)
            echo "invalid shader path: $1" >&2
            return 2
            ;;
    esac
    if [ ! -f "$1" ]; then
        echo "shader not found: $1" >&2
        return 2
    fi
    return 0
}

if [ "$MODE" = "lua" ]; then
    if [ "$ACTION" = "on" ]; then
        validate_shader "$SHADER"
        hyprctl eval "if _G.__deadsignal_focus_saved == nil then local sh = hl.get_config('decoration.screen_shader'); local dm = hl.get_config('decoration.dim_inactive'); _G.__deadsignal_focus_saved = { shader = sh or '', dim = dm == true }; end; hl.config({ decoration = { screen_shader = '$SHADER', dim_inactive = false } })" >/dev/null 2>&1 || true
    else
        hyprctl eval "if _G.__deadsignal_focus_saved ~= nil then local s = _G.__deadsignal_focus_saved; _G.__deadsignal_focus_saved = nil; hl.config({ decoration = { screen_shader = s.shader or '', dim_inactive = s.dim == true } }); end" >/dev/null 2>&1 || true
    fi
    exit 0
fi

# Legacy hyprland.conf fallback
if [ "$ACTION" = "on" ]; then
    validate_shader "$SHADER"
    if [ ! -f "$STATE" ]; then
        CUR_SH="$(hyprctl getoption decoration:screen_shader -j 2>/dev/null | sed -n 's/.*"str"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
        CUR_DIM="$(hyprctl getoption decoration:dim_inactive -j 2>/dev/null | sed -n 's/.*"int"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' | head -n 1)"
        printf 'shader=%s\ndim=%s\n' "${CUR_SH:-}" "${CUR_DIM:-0}" > "$STATE"
    fi
    hyprctl --batch "keyword decoration:dim_inactive 0 ; keyword decoration:screen_shader $SHADER" >/dev/null 2>&1 || true
else
    if [ -f "$STATE" ]; then
        SAVED_SH="$(sed -n 's/^shader=//p' "$STATE" | head -n 1)"
        SAVED_DIM="$(sed -n 's/^dim=//p' "$STATE" | head -n 1)"
        [ -n "$SAVED_SH" ] || SAVED_SH="[[EMPTY]]"
        [ -n "$SAVED_DIM" ] || SAVED_DIM="0"
        hyprctl --batch "keyword decoration:screen_shader $SAVED_SH ; keyword decoration:dim_inactive $SAVED_DIM" >/dev/null 2>&1 || true
        rm -f "$STATE"
    fi
fi
