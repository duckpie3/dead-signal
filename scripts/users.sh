#!/bin/sh
# Normal accounts, one per line: <login> TAB <full name>. uid 1000 up to 59999, with a real login shell.
getent passwd | awk -F: '$3 >= 1000 && $3 < 60000 && $7 !~ /(nologin|false)$/ { split($5, g, ","); print $1 "\t" g[1] }'
