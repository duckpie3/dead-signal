# Dead Signal — Deep Focus Engine User Guide

A practical manual for using Dead Signal's shell-native Focus Engine on Hyprland and Quickshell.

---

## 1. Quick Start

### Recommended Keybinds

Add these to your Hyprland config so starting, offloading thoughts, and closing blocks take a single chord:

**Hyprland 0.55–0.57+ (`~/.config/hypr/hyprland.lua`)**
```lua
hl.bind("SUPER + F",         hl.dsp.exec_cmd("qs -c dead-signal ipc call focus toggle"))
hl.bind("SUPER + SHIFT + O", hl.dsp.exec_cmd("qs -c dead-signal ipc call focus offload"))
hl.bind("SUPER + SHIFT + F", hl.dsp.exec_cmd("qs -c dead-signal ipc call focus close"))
hl.bind("SUPER + ALT + F",   hl.dsp.exec_cmd("qs -c dead-signal ipc call focus ignite"))
```

**Legacy Hyprland (`~/.config/hypr/hyprland.conf`)**
```ini
bind = SUPER, F,       exec, qs -c dead-signal ipc call focus toggle
bind = SUPER SHIFT, O, exec, qs -c dead-signal ipc call focus offload
bind = SUPER SHIFT, F, exec, qs -c dead-signal ipc call focus close
bind = SUPER ALT, F,   exec, qs -c dead-signal ipc call focus ignite
```

### Starting Without Keybinds
You can also launch and control everything directly from the bar:
- **Bar beacon cell** (always visible left of the clock):
  - **When idle**: glows with a hairline accent chamfer, breathing beacon pip, and periodic phosphor sweep showing `FOCUS 03` (or `TASKS 00`). **Left click** opens the **Today Queue + Focus Hub** directly.
  - **When active**: expands into the live timer, truncated 1-line goal, and ACTrain 5-segment meter.
  - **Right click**: open the 2-second Thought Offload scratchpad.
  - **Middle click**: pause / resume (or open the Start prompt when idle).
- **Launcher**: open the launcher, type `>`, and select **Start focus session**, **Tie-break & start focus**, **Thought offload**, **End block & log next step**, or **Flush notification digest**.
- **Clock popup**: click **Open** on the **Deep Focus** row to jump into the Focus Hub.

---

## 2. The Three Timer Modes

Choose the mode that matches how much resistance you feel right now:

| Mode | Bar Tag | Best Used When | How It Works |
| --- | --- | --- | --- |
| **Ignition** (default `3m`) | `IGN` | Procrastination, dread, cold starts, or unclear first step | Runs a tiny 2–5 min micro-start with genuine permission to stop. When it finishes, the popup offers 1-click **`→ Flowtime`**, **`→ 25m`**, or **`Done`**. |
| **Pomodoro** (`25m / 5m / 15m × 4`) | `FOC` / `BRK` | Structured sprints, routine tasks, or steady pacing | Classic countdown rounds with short breaks and a long break after the final round. |
| **Flowtime** (count-up) | `FLW` / `BRK` | Deep debugging, architecture, or tasks ruined by rigid alarms | Counts **up** cleanly with no hard cutoff. Emits one gentle cue at the effort ceiling (`60m` default) and automatically computes a proportional break (`elapsed / 5`, clamped `5–25 min`) when you close the block. |

You can switch modes anytime with `Tab` / `Shift+Tab` inside the Start prompt or via the top mode tabs in the Deep Focus popup.

---

## 3. The 5-Step Daily Workflow

### Step 1 — Pick a Task & Start (Bar Beacon or `SUPER + F`)
To avoid staring at a blank prompt when deciding what to do next, use the **Two-Bucket Task Queue** built directly into the Focus popup:
- **TODAY QUEUE (capped at 3 slots: `01 Flagship`, `02`, `03`)**: Type into the quick-add bar and press `Enter`. Tasks fill Today up to 3 items and automatically spill into **Backlog** once Today is full.
- **Start directly**: Pick your mode tab at the top (**Ignition**, **Pomodoro**, or **Flow**), then click **`▶`** on any task row to lock into that exact task immediately.
- **Frozen between 2–3 tasks?**: Click **Tie-break** (or run `qs -c dead-signal ipc call focus tieBreak`) to pick one of your Today tasks and launch right away.
- **Manage tasks calmly**: Hover a Today row to pin it to `#1` (`↑`), park it in Backlog (`↓`), or delete (`×`), or hover its slot number (`01`) to check it off (`✓`). Open the **Backlog** drawer to promote parked tasks (`↑ Today`), launch them directly, or clear completed tasks. In the **Thought offload** drawer, click **`→ Task`** on any captured thought to turn it into a task.
- **Keyboard launch (`SUPER + F`)**: Shows your Today tasks right underneath the prompt — press `↑`/`↓` (or `Alt+1..3`) + `Enter` to launch immediately, or type a brand-new task and press `Enter` to add and start it.

### Step 2 — Deep Flow Lock
While your focus block is running (`IGN`, `FOC`, or `FLW`):
- The bar pill stays quiet and compact: mode tag, truncated 1-line goal, clock, and a 5-segment live focus meter.
- **Notifications are automatically held** (`HOLD` on the bell cell). Critical alerts (e.g., low battery) still break through immediately.
- Active work is live-reload safe — editing Quickshell files will not drop your running timer or goal.
- Idle detection uses Wayland's native `IdleMonitor` with `respectInhibitors: false` (default `180s`), so stepping away from the keyboard pauses active focus accumulation without being fooled by video playback inhibitors.

### Step 3 — Dump Intrusive Thoughts (`SUPER + SHIFT + O`)
Whenever a random side-quest, bug idea, or urge to look something up hits mid-block:
- Press `SUPER + SHIFT + O` (or **right-click** the bar pill).
- Type one line and press `Enter` — the note saves and focus snaps straight back to your active window without switching workspaces.
- Use `Shift+Enter` to park multiple thoughts in a row.
- Review, check off, or clear parked thoughts on break from the **Thought offload** drawer in the Deep Focus popup.

### Step 4 — Ready-to-Resume Closure (`SUPER + SHIFT + F`)
When you finish a block or decide to step away for a break:
- Press `SUPER + SHIFT + F`, click the green **check** button in the popup transport row, or run `qs -c dead-signal ipc call focus close`.
- Write one concrete line naming your exact next step (e.g., `parser.rs:142 handle empty token list`). If your block was launched from a task, that line is saved directly onto that task (`NEXT · ...` shown under the task title next time you open the popup).
- If you finished the task during the block, toggle **Mark done** (or press **`Ctrl+D`**) to check it off on closure and automatically promote `#2` into `#1`.
- Press **`Enter`** to save the note, start your break (proportional break in Flowtime, or short/long break in Pomodoro), and flush held notifications.
- Press **`Shift+Enter`** to save the note and return to idle.
- Press **`Esc`** to keep working, or click **Skip note** if you want to exit without logging one.

### Step 5 — Restorative Break & Notification Digest
When a break starts:
- Any notifications held during Focus Lock flush together as a single brass **Notification Digest** banner in the top-right toast stack.
- Click **Review** on the banner (or click the bell cell) to open the Notification Center.
- Step away from the screen for your break (`5–25m`), hydrate/stretch, and start your next block with zero cold-start friction using the saved Ready-to-Resume line.

---

## 4. Drift Interception, Grayscale & Calibrated Friction

During an active focus block, the engine watches Hyprland window/title events with zero polling:

- **2-second grace window**: Briefly Alt+Tabbing or cycling workspaces past a flagged app will not trigger a false alarm.
- **ACTrain live feedback** (starts at `100` each block):
  - Silent while you stay on-task.
  - Staying on a flagged distraction window for ≥2s deducts **`-2.5`** points and softly pulses the bar pill copper.
  - Remaining distracted while active at the keyboard deducts **`-1.3`** every 7 seconds.
  - Returning to work immediately awards **`+1.0`**, flashes the bar pill calm sage, and logs a **Comeback**.
- **Contextual grayscale**: While drifting, Hyprland applies a grayscale shader (`shaders/grayscale.frag`) and temporarily disables `dim_inactive` to prevent unfocused-window flicker. Your exact prior `screen_shader` and `dim_inactive` settings are saved and restored the moment you return to work, enter break, or stop. `hyprsunset` night light is never disturbed.
- **Exit-First Friction Overlay**:
  - Opens above fullscreen windows with keyboard focus already on **`[ENTER] Return to <Last Productive App>`**.
  - Pressing **`Enter`**, **`Space`**, **`Esc`**, or clicking outside immediately closes the overlay, restores full color, and switches focus right back to your previous work window.
  - **Deliberate override (5-minute pass)**:
    - Wait out the calm countdown bar (`10s` on first override; `20s` on 3rd+ override in the same session), then click **Continue anyway (5m)**.
    - On **repeat overrides** (or when intervention #3 rotates in), you must also type a short value-aligned intention phrase (live color-coded character match) to unlock the 5-minute pass. Pressing `Esc` still returns you to work at any moment.
    - When the 5-minute pass expires, if you are still on the distracting window, friction gently re-engages.
- **Transparent 3-intervention rotation**: To prevent banner blindness without surprising you, the overlay rotates calmly across 3 modes — **Pause**, **Anchor**, and **TypeOut** — and you can toggle individual modes on/off in the popup's **Calibration & guards** drawer (at least one mode always stays active).

---

## 5. Scheduled Notification Digests & Inline Reply

Notifications are handled inside Dead Signal's built-in notification daemon:

- **During Focus Lock**: Non-critical alerts are held silently (`HOLD` in the bar bell cell) and released together when your break begins.
- **Between fixed daily windows** (when **Scheduled notification digests** is enabled, default `12:00`, `15:30`, `18:30`): Non-critical alerts are batched quietly instead of pinging intermittently. When items are waiting, the bar bell cell shows the next release time (e.g., `15:30`) so you know exactly when they will arrive.
- **Always-through bypass**: Critical notifications and apps listed in `Config.focusBypassNotifApps` (battery alerts, alarms, calendar, focus timer cues) are never held back.
- **Manual flush**: Click **Flush N** in the Notification Center or run `qs -c dead-signal ipc call focus digest` anytime.
- **Inline reply**: In the Notification Center, hover any chat notification that supports inline replies and click the **reply** icon (left of `×`) to answer directly from the popup without opening Discord, Element, or Slack. Press `Enter` to send or `Esc` to close the reply box.

---

## 6. Asymmetric Guardrails ("Tighten Instant, Loosen Delayed")

To prevent weakening your setup during a weak moment:
- **Tightening** any guard (turning on Friction Overlay, Drift Grayscale, Rotation, Scheduled Digests, enabling a rotated intervention, or increasing the loosen delay) applies **immediately** and cancels any pending relaxation.
- **Loosening** a guard queues a delayed change instead of turning off immediately:
  - **While locked in**: waits `focusLoosenDelayMinutes` (default **15 min**).
  - **While idle / on break**: waits up to **5 min**.
- Queued changes appear in a copper banner inside the Deep Focus popup with a live countdown and a 1-click **`Cancel`** button if the urge passes.

---

## 7. Zero-Shame Metrics

In the Deep Focus popup's hero panel:
- **Today**: completed focus blocks and total focused minutes (`03 · 78m`).
- **Comebacks**: how many times you returned from drift today, alongside your rolling 14-day **`Xd` returned** count (days with meaningful focus or comebacks). There are no punitive streak resets.

---

## 8. CLI & IPC Reference

Every action is scriptable via Quickshell IPC:

```sh
qs -c dead-signal ipc call focus toggle                       # Start prompt if idle, else pause/resume
qs -c dead-signal ipc call focus start                        # Open Start prompt (default mode)
qs -c dead-signal ipc call focus ignite                       # Open Start prompt on Ignition (3m)
qs -c dead-signal ipc call focus flow                         # Open Start prompt on Flowtime (∞)
qs -c dead-signal ipc call focus startQuick "Fix auth" "flow" # Start immediately with no modal
qs -c dead-signal ipc call focus pause                        # Pause active timer
qs -c dead-signal ipc call focus resume                       # Resume paused timer (or start directly)
qs -c dead-signal ipc call focus close                        # Open Ready-to-Resume closure prompt
qs -c dead-signal ipc call focus offload                      # Toggle 2-second Thought Offload modal
qs -c dead-signal ipc call focus addTask "Write auth tests"   # Add task to Today (or Backlog if 3/3)
qs -c dead-signal ipc call focus tieBreak                     # Pick a Today task and launch in current mode
qs -c dead-signal ipc call focus digest                       # Flush held notification digest now
qs -c dead-signal ipc call focus skip                         # Skip break (or open closure during focus)
qs -c dead-signal ipc call focus reset                        # Stop and clear active session
qs -c dead-signal ipc call focus status                       # Print JSON snapshot for scripts/statuslines
```

Example `status` output:
```json
{"active":true,"running":true,"lockedIn":true,"mode":"flow","phase":"focus","goal":"Fix parser","resumeNote":"...","score":98,"drift":false,"elapsedSec":842,"secsLeft":842,"heldNotifs":2}
```

---

## 9. Customization & State Files

### Editing Defaults (`config/Config.qml`)
Open [Config.qml](file:///home/david/.config/quickshell/dead-signal/config/Config.qml) and look for `// ── Deep Focus Engine`:

- **Add or remove distracting apps/sites**: edit `focusDistractionClasses` (matched against window class) and `focusDistractionTitles` (matched against window title). By default, `"youtube shorts"` is flagged while plain `"youtube"` is allowed so coding tutorials work uninterrupted.
- **Flag dotfile/shell tinkering during focus** (opt-in): add paths to `focusMetaTinkeringPatterns`, e.g.:
  ```qml
  readonly property var focusMetaTinkeringPatterns: [".config/quickshell", ".config/hypr"]
  ```
- **Change digest schedule**: edit `focusDigestTimes: ["12:00", "15:30", "18:30"]`.
- **Customize TypeOut phrases**: edit `focusAffirmations`.
- **Tune timers & delays**: adjust `focusIgnitionMinutes`, `focusFlowCueMinutes`, `focusFlowBreakDivisor`, `focusDriftDebounceMs`, `focusFrictionDelaySeconds`, `focusOverrideMinutes`, or `focusLoosenDelayMinutes`.

Durations, guard toggles, Ready-to-Resume notes, parked thoughts, and daily comeback logs can also be tuned live inside the popup and are saved automatically.

### Persistent State Locations
- `~/.local/state/deadsignal/focus.json` — focus settings, Ready-to-Resume note, Thought Offload list, daily stats, 14-day history, and pending loosen queue.
- `~/.local/state/deadsignal/notifs.json` — notification volume, mute state, and scheduled digest toggle.

---

## 10. Troubleshooting

- **Check shell logs**: `qs -c dead-signal log`
- **Grayscale stuck after a crash or forced kill**: Run `sh ~/.config/quickshell/dead-signal/scripts/focus-visuals.sh off` (also runs automatically on clean startup/reload).
- **No notifications appearing**: Check whether `HOLD` (Focus Lock), a digest time (e.g., `15:30`), or `DND` is shown next to the bell cell; click the bell cell to inspect held items or click **Flush**.
- **Distraction overlay not triggering on a specific browser tab**: Window matching checks the window's class and title (`Hyprland.rawEvent`). Add a lowercase substring from that tab's window title to `focusDistractionTitles` in `config/Config.qml`.
