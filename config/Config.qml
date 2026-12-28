pragma Singleton

import Quickshell
import QtQuick

// User-editable settings. Everything else in the config reads from here.
Singleton {
    // Where the bar sits: "top" or "bottom". Popups and the tray menu open away from the bar.
    readonly property string barPosition: "top"
    readonly property bool barAtBottom: barPosition === "bottom"

    // Workspaces shown as roman numerals (I … X supported).
    readonly property int workspaceCount: 6
    readonly property var roman: ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

    // Host pinged for the latency sparkline.
    readonly property string pingHost: "1.1.1.1"

    // Keyboard layouts, in the order you configured them in Hyprland.
    // `match` is a case-insensitive substring of the layout name Hyprland reports.
    readonly property var keyboardLayouts: [
        { code: "EN", match: "english" },
        { code: "ES", match: "spanish" }
    ]

    // Terminal used to launch nmtui from the network popup.
    readonly property var terminal: ["alacritty", "-e"]

    // Session commands.
    readonly property var lockCommand:     ["qs", "-c", "dead-signal", "ipc", "call", "lock", "lock"]
    readonly property var suspendCommand:  ["systemctl", "suspend"]
    readonly property var logoutCommand:   ["hyprctl", "dispatch", "exit"]
    readonly property var rebootCommand:   ["systemctl", "reboot"]
    readonly property var shutdownCommand: ["systemctl", "poweroff"]

    // Launcher: style ("flight" | "classic") and real desktop icons framed in chamfered tiles.
    readonly property string launcherStyle: "flight"
    readonly property bool launcherIcons: true
    // Apps pinned in the empty state (desktop-entry names, case-insensitive).
    // Leave empty to pin your eight most used apps instead.
    readonly property var pinned: []
    readonly property var copyCommand: ["wl-copy"]     // wl-clipboard
    readonly property var typeCommand: ["wtype"]       // wtype

    // Clipboard mode (needs cliphist and wl-clipboard). Enter copies the entry, then runs this
    // to paste it. Terminals usually want ctrl+shift+v: ["wtype","-M","ctrl","-M","shift","-k","v","-m","shift","-m","ctrl"].
    readonly property var clipPasteCommand: ["wtype", "-M", "ctrl", "-k", "v", "-m", "ctrl"]
    // Run `wl-paste --watch cliphist store` from the shell. Turn off if you already start it in Hyprland.
    readonly property bool clipWatch: true

    // Opened in `terminal` from the telemetry popup.
    readonly property var monitorCommand: ["btop"]

    // ── Notifications ─────────────────────────────────────
    // Seconds a toast stays when the app does not say. Critical ones stay until dismissed.
    readonly property real toastSeconds: 8
    // An app whose name contains one of these counts as a message (MSG filter); the rest is SYS.
    readonly property var messageApps: ["signal", "telegram", "discord", "element", "matrix", "slack",
                                        "whatsapp", "mail", "thunderbird", "geary", "evolution", "fractal", "dino"]
    // Notification chimes (relative to the shell folder, or an absolute path). Played with pw-play.
    readonly property bool notifSoundEnabled: true
    readonly property real notifSoundVolume: 0.65
    readonly property string notifSoundNormal:   "sounds/notify.wav"
    readonly property string notifSoundMessage:  "sounds/message.wav"
    readonly property string notifSoundCritical: "sounds/critical.wav"

    // ── Battery alerts ────────────────────────────────────
    // Sends desktop notifications when discharging past these thresholds (critical stays pinned).
    readonly property bool batteryAlertEnabled: true
    readonly property int batteryLowPercent: 20
    readonly property int batteryCriticalPercent: 10

    // ── On-screen display ─────────────────────────────────
    readonly property int osdMs: 1600                  // how long it stays
    readonly property int osdMargin: 64                // distance from the bottom edge

    // ── Weather (Open-Meteo, no key needed) ───────────────
    readonly property bool weatherEnabled: true
    readonly property real weatherLat: 19.43
    readonly property real weatherLon: -99.13
    readonly property string weatherPlace: "Mexico City"
    readonly property string weatherUnit: "celsius"    // or "fahrenheit"

    // ── Display ───────────────────────────────────────────
    // Night light runs this while it is on. {temp} is the colour temperature in kelvin.
    // hyprsunset keeps running and restores the screen when it is stopped.
    readonly property var nightCommand: ["hyprsunset", "-t", "{temp}"]
    readonly property int nightTemp: 3400

    // ── Tray ──────────────────────────────────────────────
    // Tray items whose id or title contains one of these (lowercase) are hidden, because the bar
    // already has a cell for them (Bluetooth and network have their own popups).
    readonly property var trayHidden: ["blueman", "bluetooth", "nm-applet", "networkmanager"]
    // Tray items that open their menu on left click (e.g. Steam ignores D-Bus Activate on Linux).
    readonly property var trayMenuOnClick: ["steam"]

    // ── Wallpapers ────────────────────────────────────────
    // Folder scanned for images (jpg, png, webp, bmp, gif, avif, jxl; one level of sub-folders).
    readonly property string wallpaperDir: "~/Pictures/Wallpapers"
    // Set again when the shell starts.
    readonly property bool wallpaperRestore: true
    // Command that sets a wallpaper. {file} and {fit} are filled in; {fit} comes from wallpaperFitNames.
    // Default is hyprpaper (0.8+) on the eDP-1 monitor; change eDP-1 to your monitor, or leave it empty (",{file},{fit}") for all.
    // with fill -> "cover", fit -> "contain", tile -> "tile".
    // For swww try:  ["swww", "img", "--resize", "{fit}", "{file}"] with fill -> "crop", fit -> "fit", tile -> "no"
    // (start its daemon first, newer builds are called awww: change the first word).
    // hyprpaper before 0.8 has no fit modes; use a list of commands, and only {file}:
    //   [["hyprctl", "hyprpaper", "preload", "{file}"], ["hyprctl", "hyprpaper", "wallpaper", ",{file}"]]
    // Whatever the command prints is written to the Quickshell log (qs -c deadsignal log).
    readonly property var wallpaperCommand: ["hyprctl", "hyprpaper", "wallpaper", "eDP-1,{file},{fit}"]
    // The picker's Fill / Fit / Tile as your wallpaper tool names them (swww has no tiling; "no" keeps the original size).
    readonly property var wallpaperFitNames: ({ fill: "cover", fit: "contain", tile: "tile" })

    // MPRIS players that never show up in the media cell. Matched as a lowercase substring of the
    // player's D-Bus name or identity. playerctld only mirrors the other players, so it is hidden.
    readonly property var mediaIgnore: ["playerctld"]

    // ── Screenshots, recordings and colour picker ─────────
    // Screenshots are saved here (created when needed) and also copied to the clipboard.
    readonly property string screenshotDir: "~/Pictures/Screenshots"
    // Screen recordings (MP4) are saved here (created when needed).
    readonly property string recordingDir: "~/Videos/Recordings"
    // Target framerate and default audio source for recordings ("none" | "system" | "mic").
    readonly property int recordFps: 60
    readonly property string recordAudio: "system"
    // Recorder backend: "auto" (prefers wf-recorder, then wl-screenrec), "wf-recorder", or "wl-screenrec".
    readonly property string recordBackend: "auto"
    // Seconds the capture / colour / recording result toast stays. Hovering it holds the countdown.
    readonly property real captureToastSeconds: 30
    // Needs grim (screen capture) and wl-clipboard. The picker is built in and reads the frozen
    // screenshot; set this to "hyprpicker" to use that tool instead (it has no loupe).
    readonly property string pickerBackend: "builtin"
    // Shown on the right of the `>` actions. They are labels only: bind the keys in Hyprland
    // (see the README) and keep this list in step with them.
    readonly property var actionKeys: ({
        region: "Print", screen: "Shift Print", window: "Alt Print", picker: "Super Shift C",
        recRegion: "Super Shift R", recScreen: "Super Alt R", wallpaper: "Super W", theme: "Super T",
        focus: "Super F", offload: "Super Shift O"
    })

    // ── Themes ────────────────────────────────────────────
    // Themes are files in the `themes` folder, one each (dark, light, monolith, orbital, phosphor,
    // tungsten, nocturne). Copy one, rename it, change the colours, and it appears in the launcher's
    // theme selector (`>` then "Theme selector").
    // To switch from a key, bind  qs -c deadsignal ipc call theme next  (the label below is only a hint).

    // ── Lock screen ───────────────────────────────────────
    // How much the wallpaper is dimmed behind the lock screen (0 – 1).
    readonly property real lockDim: 0.74
    // After this many wrong passwords in a row the lock screen refuses input for lockoutSeconds.
    readonly property int lockoutAfter: 3
    readonly property int lockoutSeconds: 30

    // ── Login screen (greetd) ─────────────────────────────
    // The screen shown at boot. It reuses lockDim, lockoutAfter and lockoutSeconds from above.
    // Accounts offered: leave empty to list every normal account (uid 1000 and up, with a login shell).
    readonly property var greeterUsers: []
    // Wallpaper behind it. Empty uses the copy that `scripts/greeter.sh sync` makes of your current one.
    readonly property string greeterWallpaper: ""
    // Add a TTY entry (a login shell, no desktop) to the session chips.
    readonly property bool greeterTty: true
    // Used only if no session files are found in /usr/share/wayland-sessions.
    readonly property var greeterFallbackSession: ["Hyprland"]

    // ── Deep Focus Engine ─────────────────────────────────
    // Default session mode: "ignition" (graded micro-start) | "pomodoro" | "flow"
    readonly property string focusDefaultMode: "ignition"
    readonly property int focusIgnitionMinutes: 3
    readonly property int focusFlowBreakDivisor: 5        // proportional break = elapsed / 5 (clamped 5..25 min)
    readonly property int focusFlowCueMinutes: 60         // gentle non-blocking effort cue (0 = off)
    readonly property int focusIdleSeconds: 180           // Wayland IdleMonitor timeout (ignores video inhibitors)
    readonly property int focusDriftDebounceMs: 2000      // grace window when cycling past windows
    readonly property int focusFrictionDelaySeconds: 10   // One Sec countdown before override unlocks
    readonly property int focusOverrideMinutes: 5         // temporary snooze pass after deliberate override
    readonly property int focusLoosenDelayMinutes: 15     // asymmetric cooldown when weakening active guards

    // Window classes (case-insensitive substring) and titles that count as drift during Focus Lock.
    readonly property var focusDistractionClasses: [
        "discord", "vesktop", "webcord", "steam", "lutris", "heroic"
    ]
    readonly property var focusDistractionTitles: [
        "youtube shorts", "shorts - youtube", "reddit", "x.com", "/ x",
        "twitter", "twitch", "tiktok", "instagram", "facebook", "hacker news"
    ]
    // Optional productive-procrastination patterns (e.g. [".config/quickshell", ".config/hypr"]).
    // Empty by default; add paths here to flag dotfile tinkering during focus blocks.
    readonly property var focusMetaTinkeringPatterns: []

    // Value-aligned phrases for TypeOut on repeat overrides or rotated intervention #3.
    readonly property var focusAffirmations: [
        "I choose meaningful progress over easy relief",
        "Five minutes of honest work beats an hour of scrolling",
        "I am stepping away briefly and returning to my goal"
    ]

    // Scheduled notification digests (fixed release windows). Non-critical alerts are held
    // during Focus Lock and between digest times, then released together on breaks or at these times.
    readonly property bool focusDigestEnabled: true
    readonly property var focusDigestTimes: ["12:00", "15:30", "18:30"]
    // Apps whose notifications bypass digest batching (lowercase substring of appName / desktopEntry).
    readonly property var focusBypassNotifApps: [
        "focus timer", "dead signal", "battery", "upower", "alarm", "calendar"
    ]
}
