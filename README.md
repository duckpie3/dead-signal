# Dead Signal — Quickshell bar and launcher

NASA-punk status bar for Hyprland on Arch. Chamfered cells, segmented meters,
dot-matrix clock, roman-numeral workspaces. Palette and geometry follow the
Dead Signal style guide.

## Install

```sh
sudo pacman -S quickshell wl-clipboard wtype grim libnotify curl ttf-jetbrains-mono ttf-ibm-plex \
    networkmanager brightnessctl upower power-profiles-daemon pipewire
# optional: hyprlock + hypridle (lock), foot (terminal for nmtui), hyprpicker (see Screenshots)

mkdir -p ~/.config/quickshell
cp -r deadsignal ~/.config/quickshell/
qs -c deadsignal
```

Autostart in `hyprland.conf`:

```
exec-once = qs -c deadsignal
```

Quickshell reloads on file save, so you can edit and watch it update.

## Interaction

| Module     | Left click        | Right / middle click | Scroll          |
| ---------- | ----------------- | -------------------- | --------------- |
| Workspace  | switch            |                      |                 |
| Volume     | audio popup       | mute                 | ±5 %            |
| Brightness |                   |                      | ±5 %            |
| Network    | network popup     |                      |                 |
| Battery    | power popup       |                      |                 |
| Keyboard   | next layout       |                      |                 |
| Tray       | activate          | menu / secondary     | forwarded       |
| CPU / MEM  | system popup      |                      |                 |
| Bell       | notification center |                    |                 |
| Clock      | calendar + weather |                    |                 |
| Power icon | session popup     |                      |                 |

Popups and the launcher open with a scan line: a thin brass line steps down the panel and the content appears behind it (about 0.4 s; closing is instant, and `DEADSIGNAL_REDUCE_MOTION=1` turns it off). It lives in `components/ScanReveal.qml`.

Popups close on an outside click or Escape. Inside them: Tab / Shift+Tab to move,
Up/Down between rows, Enter or Space to activate, Left/Right on sliders.
Hover is a steel fill; keyboard focus is an ivory outline.

## Launcher

Open it by clicking the emblem on the bar, or bind a key in `hyprland.conf`:

```
bind = SUPER, space, exec, qs -c deadsignal ipc call launcher toggle
bind = SUPER, C,     exec, qs -c deadsignal ipc call launcher mode calc
```

`ipc call launcher` also accepts `open`, `close` and `mode cmd|calc|win`.
It appears on the focused monitor only; clicking outside closes it.

| Mode | Prefix | What it does |
| ---- | ------ | ------------ |
| Apps | none  | fuzzy search of desktop entries; empty query shows pinned and recent |
| Cmd  | `>`   | actions (screenshots, colour picker, focus timer); text that matches none is run with `sh -c` |
| Calc | `=`   | evaluates math (`+ - * / % ^`, `sqrt`, `sin`, `log`, `pi` …), shows hex and binary |
| Win  | `@`   | focuses an open window by title |

Keys: Up/Down (or Ctrl+N/P) select, Enter opens, Tab / Shift+Tab switch mode,
Alt+1…8 launches a pinned app, Esc closes.
Calc results are copied with `wl-copy` or typed with `wtype` (change them in `Config.qml`).

Launch history is kept in `~/.local/state/deadsignal/usage.json`. It drives the
Recent list, the usage meter and, if `Config.pinned` is empty, the pinned tiles.
The category tag (NET / DEV / MEDIA / SYS) comes from the entry's `Categories`.
Row icons in Apps are letter tiles on purpose; they keep the look consistent with the bar.

## Notifications

The shell is the notification daemon, so stop `dunst` / `mako` first (only one can run).
New notifications appear as toasts at the top right, clear of the bar. The strip under a toast
is its timer; hovering pauses it, and critical ones stay until you close them.
Nothing is lost when a toast goes: everything waits in the notification center, opened from
the bell next to the clock. There you can filter (ALL / MSG / SYS), switch do not disturb,
click a row to mark it read or unread, and dismiss one, an app's group, or everything.

Do not disturb holds toasts back (critical ones still show). It can also be toggled from a key:

```
bind = SUPER, N, exec, qs -c deadsignal ipc call notifications toggleDnd
```

Which apps count as MSG is `Config.messageApps`; toast length is `Config.toastSeconds`.

## On-screen display

A small card at the bottom centre appears when the volume, brightness, microphone mute or keyboard
layout changes, whoever changed it. For instant feedback from the keyboard, point the keys at the shell:

```
bindel = , XF86AudioRaiseVolume,  exec, qs -c deadsignal ipc call osd volume up
bindel = , XF86AudioLowerVolume,  exec, qs -c deadsignal ipc call osd volume down
bindl  = , XF86AudioMute,         exec, qs -c deadsignal ipc call osd volume mute
bindl  = , XF86AudioMicMute,      exec, qs -c deadsignal ipc call osd mic mute
bindel = , XF86MonBrightnessUp,   exec, qs -c deadsignal ipc call osd brightness up
bindel = , XF86MonBrightnessDown, exec, qs -c deadsignal ipc call osd brightness down
```

Volume goes up to 150 %; the part past 100 % is copper. Duration and distance from the edge are
`Config.osdMs` and `Config.osdMargin`.

## Weather

The calendar popup shows the current weather, the next 12 hours and the next three days, from
Open-Meteo (no account or key). Set your place in `config/Config.qml`: `weatherLat`, `weatherLon`,
`weatherPlace` and `weatherUnit` (`"celsius"` or `"fahrenheit"`). It needs `curl`, refreshes every
20 minutes and when the popup opens, and `weatherEnabled: false` removes the section.

## Configure

Edit `config/Config.qml`: bar position (`"top"` or `"bottom"`), workspace count, ping host, keyboard layouts
(`match` is a substring of the layout name Hyprland reports), terminal,
and the lock / suspend / logout / reboot / shutdown commands.

Fonts and geometry are in `config/Theme.qml`; colours come from the active theme (see Themes).
Set `DEADSIGNAL_REDUCE_MOTION=1` to turn off colour transitions.

Lock uses `loginctl lock-session`, so it needs a locker bound to that event
(hypridle with `lock_cmd = pidof hyprlock || hyprlock`).

## Themes

Seven are built in: **Dead Signal** (dark, the default), **Ceramic** (light), **Monolith** (noir),
**Orbital** (midnight), **Nostromo** (phosphor), **Tungsten** (amber) and **Nocturne** (rose). Every colour in the shell comes from the active theme, so the bar, popups, launcher,
notifications, lock screen and pickers all change together.

Pick one in the launcher: type `>`, choose **Theme selector**, then Enter on a theme. Each row shows a small
preview and the theme's palette (bar, panel, steel, text, signal colours). Applying keeps the launcher open so you
can try several; Backspace goes back to the `>` list and Esc closes. Or bind a key to the next theme:

```
bind = SUPER, T, exec, qs -c deadsignal ipc call theme next
```

`ipc call theme set light` picks one by id (the file name: `dark`, `light`, `monolith`, `orbital`, `phosphor`,
`tungsten`, `nocturne`, or yours) and
`ipc call theme current` prints the active id. The choice is remembered in `~/.local/state/deadsignal/theme.json`.

**Your own theme:** every theme is one file in the `themes` folder. Copy `themes/dark.json` to
`themes/moss.json` (the file name is the id), change the label and the colours, and open the theme selector:
it is listed straight away, no restart. Colours are `#RRGGBB`. Anything you leave out comes from `base`, a
theme id (default `dark`), so a theme can be a label and a few colours.

| Key | Used for |
| --- | --- |
| `label` | name shown in the selector |
| `order` | position in the list (optional, built-ins are 1–7, the rest sort by name after them) |
| `base` | theme that supplies any missing colour (optional) |
| `stage` | backdrop behind the lock screen, wallpaper picker and screenshot overlay |
| `bg` `panel` `steel` | bar background, cells and popups, hover / borders / empty segments |
| `ivory` `ash` `dust` | main text, secondary text and icons, labels and inactive |
| `copper` `teal` `brass` `sage` `rust` | warning, audio and network, clock and numbers, healthy, errors |

Keep text readable on `panel`: `ivory` about 9:1, `ash` 5:1, `dust` and the accents 4:1 or better.

## Wallpaper picker

A full-screen overlay on the focused monitor. The highlighted wallpaper previews behind a flat dim,
and chamfered thumbnails sit in a carousel in front of it.

```
bind = SUPER, W, exec, qs -c deadsignal ipc call wallpaper toggle
bind = SUPER SHIFT, W, exec, qs -c deadsignal ipc call wallpaper random
```

`ipc call wallpaper` also accepts `open`, `close` and `random` (sets one without opening the picker).

Keys: Left/Right (or the mouse wheel) browse, Enter applies and keeps the picker open, R picks a random one,
Tab cycles Fill / Fit / Tile, Esc closes. Double-clicking a thumbnail applies it.

Set the folder and the command that applies a wallpaper in `Config.qml` (`wallpaperDir`, `wallpaperCommand`,
`wallpaperFitNames`). The default is hyprpaper (0.8+) on the `eDP-1` monitor, so start it at login (`exec-once = hyprpaper`) and change `eDP-1` in
`wallpaperCommand` to your monitor name if it differs. For swww see the comment above `wallpaperCommand`.
The choice is kept in `~/.local/state/deadsignal/wallpaper.json` and set again at startup.
Image sizes come from ImageMagick's `identify` when it is installed.

## Lock screen

A real Wayland session lock (`ext-session-lock`, via Quickshell's `WlSessionLock`), so nothing can be
reached until the password is accepted. The password is checked with PAM (`pam/password.conf`, your account
password only). It needs Quickshell 0.2 or newer built with PAM support (the Arch package has it).

```
bind = SUPER, L, exec, qs -c deadsignal ipc call lock lock
```

The power menu's Lock entry runs the same command (`Config.lockCommand`). For idle and suspend with hypridle:

```
general {
    lock_cmd = qs -c deadsignal ipc call lock lock
    before_sleep_cmd = qs -c deadsignal ipc call lock lock
}
listener { timeout = 300  on-timeout = loginctl lock-session }
```

Press any key to wake it, type, Enter to unlock. Esc clears. The wallpaper (the one set from the picker)
sits under a flat dim (`Config.lockDim`) with the dot-matrix clock, the date, your account and a status
line (battery, waiting notifications, weather, host). Nothing is shown that is not real.

The line under your name is an oscilloscope. It scrolls left, and each key press sends a burst through it,
different for every key; backspace kicks it downward. It turns brass while the password is checked, flashes
rust when it is refused and settles to a sage line when it is accepted. After `Config.lockoutAfter` wrong
passwords in a row the screen refuses input for `Config.lockoutSeconds`, with a draining strip.

The lock draws itself in from the top behind one copper line. On unlock the session is released while
an overlay window already shows the identical picture, so nothing jumps; a beat later the same line
sweeps down and clears it, and your desktop is there behind the line. Caps Lock is read from the keyboard
LED in `/sys/class/leds`. With reduced motion on, both sweeps are skipped.

Try it with a second TTY (Ctrl+Alt+F3) logged in first. If the lock ever fails to accept your password,
run `pkill quickshell` there and start the shell again: the compositor keeps the screen locked until a
lock client unlocks it, so restart it and enter your password normally.


## Login screen

The screen you see at boot, before you are logged in. It is a separate entry point, `greeter.qml`, that runs
as a [greetd](https://sr.ht/~kennylevinsen/greetd/) greeter (Quickshell's `Quickshell.Services.Greetd`), so it does
not touch the desktop shell. It shares the theme, components and oscilloscope with the lock screen: the same
emblem hero, the account, the trace under it, and the copper line that draws the screen in and clears it.

Type your password and press Enter. Esc clears. Accounts are listed when there is more than one (normal
accounts, uid 1000 up; set `Config.greeterUsers` to choose), and each account remembers the session it used
last. Sessions come from `/usr/share/wayland-sessions` plus a TTY entry (`Config.greeterTty`). The corner
buttons reboot and shut down, with a second click to confirm. Keys: Tab next account, Shift+Tab next session.
Three wrong passwords lock the screen for 30 s (`Config.lockoutAfter`, `Config.lockoutSeconds`).
When the password is accepted the line sweeps the screen clear and greetd starts the session.

Try it from your normal session first; nothing is started, the password is `signal`, Ctrl+Q quits:

```
DEADSIGNAL_GREETER_DEMO=1 qs -p ~/.config/quickshell/deadsignal/greeter.qml
```

To use it for real (needs `greetd`, and Hyprland as the greeter's own compositor):

```
sudo sh scripts/greeter.sh install
```

That copies the config to `/usr/local/share/deadsignal-greeter`, makes `/var/lib/deadsignal-greeter` for
the greeter's state, writes `/etc/greetd/deadsignal-hyprland.lua` (or `.conf` on Hyprland older than 0.55; force one with `FORMAT=lua` or `FORMAT=conf`) and prints the lines to add to
`/etc/greetd/config.toml` (it never edits that file). Set your keyboard layout in the Hyprland file it wrote.
The greeter cannot read your home, so `sudo sh scripts/greeter.sh sync` copies your themes, active theme
and wallpaper into `/var/lib/deadsignal-greeter` and makes `theme.json` and `wallpaper` writable by your
user. After running it once, switching themes or wallpapers in the desktop shell updates the login screen
automatically (or set `Config.greeterWallpaper`).
Reboot and shut down use `Config.rebootCommand` and `Config.shutdownCommand`. Keep a second TTY open
(Ctrl+Alt+F3) the first time you reboot into it. I could not run it under a real greetd, so check that first.

## Bluetooth, display, power profile, airplane mode

Each of these lives in the popup of the cell it belongs to, so nothing is controlled from two places.

- **Bluetooth cell** (after the network cell, hidden without an adapter). Click for the popup: adapter switch,
  connected / paired / available devices with battery, Scan and Stop. Scanning runs only while the popup is open.
  Click a device to connect, disconnect, or pair. Needs BlueZ running (`bluetooth.service`).
- **Brightness cell**: click for the display popup (brightness slider, night light with a temperature slider).
  Scrolling the cell and the brightness keys still adjust by 5 %. Night light runs `Config.nightCommand`,
  `hyprsunset -t {temp}` by default (install `hyprsunset`). The cell shows a moon and a brass pixel while it is on.
- **Battery popup**: Saver / Balanced / Perf selector (needs `power-profiles-daemon`; Perf only shows when the
  hardware has it).
- **Network popup**: Airplane mode switch. It runs `rfkill block|unblock wifi bluetooth`, and reads the state
  from `rfkill -J` while the popup is open.
- **Tray**: items matching `Config.trayHidden` (blueman, nm-applet by default) are hidden, since the bar has cells
  for them.

## Media

- **Bar:** a now-playing cell sits at the right end of the window-title zone (play/pause icon, title, artist, and a
  progress line). It is hidden when no MPRIS player is running. Click opens the popup, middle click plays or pauses,
  scroll skips tracks. Window title, track and artist scroll back and forth when they do not fit
  (an ellipsis with `DEADSIGNAL_REDUCE_MOTION=1`).
- **Popup:** cover art, seek bar, shuffle / previous / play / next / repeat, player tabs
  when more than one player is running, and an "Open <player>" row.
- **Players:** `Config.mediaIgnore` hides players by D-Bus name or identity (`playerctld` by default).
- **Keys:** `qs -c deadsignal ipc call media toggle|next|previous`.
- **Status cluster:** brightness, Bluetooth and network share one cell, each part opening its own popup. The brightness
  meter, network name and ping history live in the popups only.

## Clipboard and emoji modes

Two more launcher modes, reached with the `Clip` and `Emoji` tabs, Tab, or a prefix:

- **`#` clipboard history.** Needs `cliphist` and `wl-clipboard`. The shell runs
  `wl-paste --watch cliphist store` for text and images while it is up (`Config.clipWatch = false` if you already
  start that in Hyprland). Rows show a type chip (thumbnail for images, swatch for `#hex` colours), the match
  underlined, type and age; the strip under the list shows the selected entry in full.
  **Enter** copies and pastes (`Config.clipPasteCommand`, ctrl+v by default; terminals want ctrl+shift+v),
  **Shift+Enter** only copies, **Ctrl P** pins (text only; pins are kept as copies), **Ctrl D** removes.
  cliphist keeps no timestamps, so ages count from when this shell first saw the entry (`--` for older ones), and no
  source app is shown. Password managers that set the sensitive hint are skipped by `wl-paste`/`cliphist` themselves.
- **`:` emoji.** About 1 900 emoji from emojibase (`launcher/Emoji.js`), by category or search (name and keywords).
  Arrow keys move through the grid, **Enter** copies the emoji and types it into the window that had focus
  (`Config.typeCommand`, wtype). Hands and people take a skin tone (picker in the detail strip, remembered).
  The last twelve you used are under the clock icon. Install `noto-fonts-emoji`.
- State (pins, entry ages, recent emoji, tone) is in `$XDG_STATE_HOME/deadsignal/launcher.json`.
- Bindings: `bind = SUPER, V, exec, qs -c deadsignal ipc call launcher mode clip` and
  `bind = SUPER, period, exec, qs -c deadsignal ipc call launcher mode emoji`.

## Actions, screenshots, colour picker

`>` with nothing after it lists the actions: **Screenshot region / screen / window**,
**Pick colour**, **Wallpaper picker** (opens the overlay, same as `ipc call wallpaper toggle`) and **Start focus session**. Typing filters them by name and keywords;
when nothing matches, the row becomes "Run … as command". The keycaps on the right are
labels only (`Config.actionKeys`); bind the real keys in `hyprland.conf`:

```
bind = , Print,        exec, qs -c deadsignal ipc call capture region
bind = SHIFT, Print,   exec, qs -c deadsignal ipc call capture screen
bind = ALT, Print,     exec, qs -c deadsignal ipc call capture window
bind = SUPER SHIFT, C, exec, qs -c deadsignal ipc call capture picker
```

**Screenshots.** `grim` grabs one frozen frame of the focused monitor and the overlay works on
that frame, so menus and animations cannot change under you. Tabs on top (or Tab) switch
Region / Screen / Window. Region: drag, then Enter or the Capture button. Window: click
the highlighted window. Screen: Enter. Esc or right click cancels.
The PNG is saved to `Config.screenshotDir` (`~/Pictures/Screenshots`, named
`2026-10-24_21-12-08.png`) and copied to the clipboard, so it also shows up in `#` mode.
A toast with a preview offers Open / Folder / Delete and closes after
`Config.captureToastSeconds`; hovering it holds the countdown.
Window mode reads window positions from `hyprctl clients -j`.

**Colour picker.** A 9×9 loupe follows the pointer on the frozen frame; click (or Enter)
copies the hex. The toast shows `rgb()` and `hsl()` with a Copy button for each.
Set `Config.pickerBackend` to `"hyprpicker"` to use that tool's own overlay instead
(it copies the hex and still shows the toast).

## Focus timer

Start it from `>` → Start focus session, the Focus timer row in the clock popup, or
`ipc call focus toggle`. While it exists a cell appears left of the clock:
tomato, `FOC` / `BRK`, the time and a progress line (teal for focus, brass for a break, dim when
paused, a copper pixel and DONE when a phase ended and waits for you). Click it for the popup:
phase tabs, countdown, round pips, reset / pause / skip, the four durations and
"Start next phase automatically". Every phase end sends a notification (`notify-send`).

Focus runs for the set rounds, then a long break, and the round counter starts again.
Reset hides the cell. Durations, auto-start and today's count are stored in
`~/.local/state/deadsignal/launcher.json`, and are changed only in the popup.

```
bind = SUPER, F, exec, qs -c deadsignal ipc call focus toggle
```

`ipc call focus` also accepts `start`, `pause`, `reset` and `skip`.

## Layout

```
shell.qml          one Bar per screen
bar/Bar.qml        window, shell shape, module order, popups
modules/           one file per bar cell
popups/            audio, network, calendar, battery, session, telemetry, notifications
notify/            ToastWindow, ToastCard, CaptureToast
capture/           CaptureWindow (screenshot and colour picker overlay)
osd/               OsdWindow
wallpaper/         WallpaperWindow, WallCard
lock/              LockSurface, LockScene, UnlockOverlay, Trace, CornerMark
greeter.qml        login screen entry point (greetd)
greeter/           GreeterWindow, GreeterScene, Chip
pam/               password.conf (PAM stack for the lock screen)
launcher/          LauncherWindow, ResultRow, ActionRow, PinTile, CalcView, Fuzzy.js, Calc.js
components/        Cell, Chamfer, SegMeter, SegSlider, Spark, DotClock, Glyph …
services/          LauncherStore, Capture, Pomodoro, Clip, Emoji, Media, Bt, NightLight, Airplane, Audio, Net, Stats, Brightness, HyprInfo, Time, Apps, LauncherState, Notifs, Weather, Osd, Wallpapers, LockState, LockTrace, GreeterState
config/            Config (your settings), Theme (tokens) and Themes (loader)
themes/            one file per colour theme
scripts/           netinfo.sh (nmcli), ping.sh, sysinfo.sh (freq, temp, disk, top), wallpapers.sh, themes.sh, users.sh, sessions.sh, greeter.sh
```

## Notes

- The CPU / MEM popup reads `/proc` every second. Frequency, temperature, disk and the top
  processes are only collected while it is open (`top` takes about a second per sample).
  Temperature comes from the first `k10temp`, `coretemp`, `zenpower` or `acpitz` sensor; it is hidden if none is found.
  `procps-ng` (`top`, `ps`) is required, and `btop` for the monitor row (`Config.monitorCommand`).
- Cells that have nothing to show hide themselves (no battery, no backlight, empty tray).
- Tray icons keep their own colours; recolouring them reliably is not possible
  without per-app knowledge.
- The bar is a layer-shell surface without keyboard focus, so keyboard navigation
  applies inside popups, not on the bar itself.
- Only Hyprland is supported (workspaces, keyboard layout and focus grab use its IPC).
- Lucide icons (ISC licence) are embedded as SVG path data in `components/Icons.qml`.

## If something does not load

Run `qs -c deadsignal` in a terminal; QML errors print with file and line.
