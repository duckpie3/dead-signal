#!/bin/sh
# Wayland sessions, one per line: <Name> TAB <Exec> TAB <DesktopNames, colon separated>.
for f in /usr/share/wayland-sessions/*.desktop; do
    [ -f "$f" ] || continue
    awk -F= '
        /^\[/ { sec = $0 }
        sec != "[Desktop Entry]" { next }
        $1 == "Name" && n == "" { n = substr($0, 6) }
        $1 == "Exec" && e == "" { e = substr($0, 6) }
        $1 == "DesktopNames" && d == "" { d = substr($0, 14); gsub(/;$/, "", d); gsub(/;/, ":", d) }
        $1 == "Hidden" && $2 == "true" { h = 1 }
        $1 == "NoDisplay" && $2 == "true" { h = 1 }
        END { if (!h && n != "" && e != "") print n "\t" e "\t" d }
    ' "$f"
done
