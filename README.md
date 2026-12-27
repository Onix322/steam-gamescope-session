# steam-gamescope-session

A small launcher that starts **Steam Big Picture in gamescope DRM mode** from a
**TTY**, automatically taking over a monitor, fullscreen, with no desktop
compositor on top. It is meant for Linux setups with DRM/KMS, logind, and
Flatpak or native Steam.

## What it does

- forces `gamescope --backend drm`, so it cannot start "nested" in a window and
  takes over the monitor directly through DRM/KMS;
- auto-detects monitors from `/sys/class/drm` + EDID and picks the connected
  one with the **highest refresh rate**; if you have several monitors, use
  `--print-display` to see which one it picked, or force one in the config;
- reads resolution and refresh rate from the monitor's preferred mode + EDID,
  with a raw EDID fallback when `edid-decode` is not installed;
- checks that it is running on an active TTY session and explains clearly if
  it is not;
- saves the last session's log and provides diagnostics (`--check`);
- blocks a second simultaneous session (`flock`) and stops leftover processes
  on `Ctrl+C`/`SIGTERM`;
- inhibits idle/sleep for the duration of the session (`systemd-inhibit`);
- returns automatically to the previous graphical session on a normal Steam
  exit (`loginctl activate`, with a `chvt` fallback) when possible;
- installs a `steamos-session-select` helper so Steam's **Switch to Desktop**
  closes the Steam session and returns to the login screen / session manager
  (where you can choose Plasma) when no other graphical session is active —
  otherwise the existing session is restored; also works for Flatpak Steam;
- provides an optional `STEAM_GAMESCOPE_STEAMOS_MODE` setting: with `1`
  (recommended for the native Switch to Desktop action) Steam gets
  `-steamos3`; with `0` the installed **Switch to Desktop** non-Steam shortcut
  is used instead.

## Requirements

- Linux with DRM/KMS and logind (`systemd-logind`)
- `gamescope`
- Steam, either as a Flatpak (`com.valvesoftware.Steam`) or installed
  natively (`steam`)
- `flock` (util-linux) and `systemd-inhibit`
- optional: `edid-decode` (monitor name and more accurate EDID parsing),
  `mangohud`/`mangoapp` (FPS overlay), PipeWire/WirePlumber (audio)

`./install.sh` checks these automatically after installing.

## Files

| File | Purpose |
| --- | --- |
| `steam-gamescope-session` | main script (starts the session) |
| `steam-gamescope-config` | interactive terminal configurator (change settings) |
| `scripts/steamos-session-select` | helper for Steam's "Switch to Desktop" (shuts Steam down cleanly) |
| `scripts/steam-gamescope-switch-desktop` | entry point for the optional non-Steam "Switch to Desktop" shortcut |
| `config.example.conf` | example user configuration |
| `install.sh` | installs to `/usr/local/bin` and the Flatpak Steam helper directory, detects/selects Flatpak or native Steam, checks dependencies |
| `uninstall.sh` | removes the installed files (optionally purges config and log) |
| `steam-gamescope-session.desktop` | optional: "Steam Big Picture (gamescope)" in the login screen |

## Usage (TTY)

1. Switch to a free TTY from your desktop with `Ctrl+Alt+F3` (F3–F6).
2. Log in with your normal user account.
3. Run the script from the project directory:

   ```bash
   ./steam-gamescope-session
   ```

   or install it first:

   ```bash
   ./install.sh          # asks for sudo password, copies the script to /usr/local/bin
   steam-gamescope-session
   ```

   `./install.sh` detects Flatpak and native Steam and asks which one to use
   if both are installed (see “Steam installation” below).

4. Steam Big Picture takes over the selected monitor. Exit Steam to return to
   the shell. On a normal exit, the script tries to return to your graphical
   session automatically (`loginctl activate`); if it lacks permissions, you
   stay on the TTY and switch back with `Ctrl+Alt+F2` (or whichever function
   key your desktop runs on).
5. If gamescope fails (non-zero exit code), the script does **not** return
   automatically, so you can read the error on screen and in the log.

> **Important:** do not start the script from a terminal inside your desktop
> session (Konsole, GNOME Terminal, etc.) — there `WAYLAND_DISPLAY`/`DISPLAY`
> are set and the desktop compositor already holds DRM master, so gamescope
> cannot take over the monitor; the script refuses and tells you so. Switch to
> a TTY. When you log in on that TTY, the session becomes the active one on
> `seat0`, the desktop compositor releases DRM master, and gamescope takes
> over the monitor.

## Diagnostics and verification

```bash
./steam-gamescope-session --check
```

Shows: the config read, all DRM connectors (including disconnected ones), the
selected monitor, the session/TTY, whether you are in a graphical session, the
graphical session for automatic return, gamescope version, `edid-decode`,
Flatpak Steam, the `steamos-session-select` helper, `flock`,
`systemd-inhibit`, `mangoapp`, `pipewire`/`wireplumber`.
Exit code is `0` if the session can start, `1` if something essential is
missing.

Other useful commands:

```bash
./steam-gamescope-session --print-display   # only the selected monitor
./steam-gamescope-session --dry-run         # final command, starts nothing
```

Example `--dry-run` output (monitor and mode depend on your hardware):

```
Monitor: DP-1 (Generic Monitor) — 2560x1440 @ 144 Hz
systemd-inhibit --what=idle:sleep --who=steam-gamescope-session --why="Steam Big Picture (gamescope)" --mode=block --no-ask-password gamescope --backend drm -O DP-1 -W 2560 -H 1440 -r 144 -e --adaptive-sync -- flatpak run --env=PATH=/app/bin:/app/utils/bin:/usr/bin:/home/USER/.local/bin com.valvesoftware.Steam -gamepadui
```

## Automatic log

The last session is saved by default to:

```
~/.local/state/steam-gamescope/last-session.log
```

It contains the header (date, monitor, command) + all gamescope/Steam output.
To disable logging: `STEAM_GAMESCOPE_LOG=none` in the config.

```bash
grep -iE 'error|warn|fail' ~/.local/state/steam-gamescope/last-session.log
```

## FPS, MangoHud, debug

`-r <refresh>` only sets the monitor mode; it does **not** cap FPS. Without
`--framerate-limit` (disabled by default), the limit comes only from the
game's VSync or Steam's framerate limiter.

- **MangoHud**: if `mangoapp` is installed, set
  `STEAM_GAMESCOPE_MANGOAPP=1` in the config or run:
  ```bash
  STEAM_GAMESCOPE_MANGOAPP=1 steam-gamescope-session
  ```
- **gamescope built-in HUD**: `STEAM_GAMESCOPE_DEBUG_HUD=1`.
- **SDL games on Wayland**: set
  `STEAM_GAMESCOPE_SDL_VIDEO_DRIVER="wayland"` in the config to export
  `SDL_VIDEO_DRIVER=wayland`. Some games (CS2, for example) force
  `SDL_VIDEO_DRIVER=x11` in their launcher script when the variable is unset;
  this makes them run as Wayland clients inside gamescope instead.
- **Steam overlay**: `Shift+Tab` in game (`-e` integration is active). See
  [SteamOS mode and the overlay](#steamos-mode-and-the-overlay) if the
  overlay or the in-game Steam button does not respond.

## Steam installation (Flatpak or native)

Both Steam variants are supported. At install time, `./install.sh` detects
which ones are present:

- only Flatpak Steam (`flatpak info com.valvesoftware.Steam`) → selects
  Flatpak;
- only native Steam (`steam` in `PATH`, or `~/.steam/steam/steam.sh`) →
  selects native;
- both installed → lists them and asks you to choose;
- none installed → warns and keeps the Flatpak default.

You can skip the prompt or override the detection:

```bash
./install.sh --steam=flatpak   # force Flatpak Steam
./install.sh --steam=native    # force native Steam
./install.sh --steam=auto      # default: auto-detect (asks if both are found)
```

To replace an existing installation instead of only overwriting the binaries
(useful after switching branches or Steam variants), use a full reinstall:

```bash
./install.sh --reinstall --steam=flatpak
```

This removes the installed binaries, both `steamos-session-select` copies and
the login-screen entry first, then installs fresh copies. The user config is
kept. Add `--purge` to also reset the config and log (the old config is backed
up to `~/.config/steam-gamescope-session.conf.bak.<timestamp>`):

```bash
./install.sh --reinstall --purge --steam=flatpak --wayland-session
```

The choice is written to `~/.config/steam-gamescope-session.conf`:

```bash
# Flatpak Steam
STEAM_CMD="flatpak run com.valvesoftware.Steam"
STEAM_ARGS="-gamepadui"

# Native Steam
STEAM_CMD="steam"
STEAM_ARGS="-gamepadui"
```

If the config already exists, `./install.sh --steam=flatpak` or
`--steam=native` updates only `STEAM_CMD` and `STEAM_ARGS` in it; the other
settings are kept. You can also edit those two lines by hand. If `STEAM_CMD`
is omitted or set to `auto`, the script auto-detects at startup (Flatpak
first, then native).

`./install.sh` also installs `/usr/local/bin/steamos-session-select` and
`/usr/local/bin/steam-gamescope-switch-desktop` for native Steam and, when
Flatpak Steam is selected, copies in
`~/.var/app/com.valvesoftware.Steam/.local/bin/` (the app's `~/.local/bin`
inside the sandbox). It also creates the convenience symlink
`~/.var/app/com.valvesoftware.Steam/switch-to-desktop` and a
`Switch to Desktop` `.desktop` entry so the shortcut can be added to Steam
without `-steamos3`. The launcher adds the Flatpak helper directory to the
sandbox `PATH` with `--env=PATH=...`, because the Flatpak sandbox cannot see
host `/usr/local/bin`.

## SteamOS mode and the overlay

`STEAM_ARGS` normally contains `-gamepadui`, which starts Steam's Big Picture
interface on a regular desktop Linux system. The launcher also manages
`-steamos3` through `STEAM_GAMESCOPE_STEAMOS_MODE`:

- `STEAM_GAMESCOPE_STEAMOS_MODE=1` (default, recommended for the native
  Switch to Desktop action): adds `-steamos3`. Steam then runs in
  SteamOS / Deck Game Mode, so it expects `SteamOSManager`,
  `steamos-mandatory-update`, `steamos-select-branch`, etc. The session log
  shows harmless "not found" messages, and:
  - some regular Steam settings are hidden or replaced by Deck-only options;
  - the in-game overlay and the Steam / Xbox guide button may take SteamOS
    code paths (test after changing this);
  - Steam's built-in **Switch to Desktop** works and calls
    `steamos-session-select`.
- `STEAM_GAMESCOPE_STEAMOS_MODE=0`: removes `-steamos3`, keeps full desktop
  Steam settings, and requires the installed **Switch to Desktop** non-Steam
  shortcut instead.

Change it with:

```bash
steam-gamescope-config          # option 13, SteamOS mode
# or edit ~/.config/steam-gamescope-session.conf:
STEAM_GAMESCOPE_STEAMOS_MODE=1
```

Keep in mind that Big Picture itself does not show every desktop Steam
setting; options that only exist in the desktop client are still available
by starting Steam normally on Plasma.

### Flatpak Steam and gamescope's Wayland socket

gamescope exposes its Wayland socket as `GAMESCOPE_WAYLAND_DISPLAY`
(`gamescope-0`) and does not set `WAYLAND_DISPLAY`. Flatpak, however, decides
which host socket to expose from `WAYLAND_DISPLAY`, and renames it to
`wayland-0` inside the sandbox. Without help, Steam inside Flatpak sees
`GAMESCOPE_WAYLAND_DISPLAY=gamescope-0`, which does not exist in the sandbox,
so it logs `wayland: init failed to connect to display` and falls back to X11.
That can break the overlay and Steam Input integration in the DRM session.

The launcher handles this for Flatpak Steam: it exports
`WAYLAND_DISPLAY=$GAMESCOPE_WAYLAND_DISPLAY` for the `flatpak` process (so
Flatpak mounts the gamescope socket) and passes
`--env=GAMESCOPE_WAYLAND_DISPLAY=wayland-0` into the sandbox (so Steam
connects to the mounted socket). Native Steam does not need this because it
runs outside the Flatpak sandbox and can use `gamescope-0` directly.

If you still see `wayland: init failed to connect to display` in
`~/.local/state/steam-gamescope/last-session.log`, check that your config
uses the launcher's Flatpak command (`flatpak run com.valvesoftware.Steam`)
and not a custom wrapper, then reinstall.

### Switching between a game and Big Picture

gamescope's DRM backend is a fullscreen session, not a desktop window
manager. There is no taskbar, no minimize button, and no Alt+Tab window
switcher. While a game runs, Big Picture is hidden behind it. To get back to
Big Picture without quitting the game, use the Steam overlay:

- `Shift+Tab` on a keyboard, or
- the Steam / Xbox guide button on a controller (Steam Input must be active).

From the overlay you can open the Steam menu or close the game. Alt+Tab and
minimizing only work when Steam and gamescope run nested on a desktop session
such as Plasma.

## Changing settings (terminal configurator)

After installing (or directly from the project directory), run:

```bash
steam-gamescope-config        # installed command
./steam-gamescope-config      # from the project directory
```

It shows a numbered menu with the current values and lets you change them
without editing files by hand:

1. Monitor (`auto` or a connector such as `DP-1`, `HDMI-A-1`; detected
   connectors are listed)
2. Resolution (`auto` or `WIDTHxHEIGHT`)
3. Refresh rate (`auto` or a number)
4. Adaptive sync (on/off)
5. HDR (on/off)
6. MangoHud overlay (on/off)
7. gamescope debug HUD (on/off)
8. Inhibit idle/sleep (on/off)
9. Return to desktop (on/off)
10. Log file path (or `none`)
11. Extra gamescope arguments
12. Steam launcher (`flatpak`, `native`, or `auto`)

When you choose a setting, its current value is **prefilled** in the prompt:
press Enter (or clear the line and press Enter) to go back without changing
it, or edit the value and press Enter to stage the new one. Booleans use the
same prefill (`0` or `1`). Invalid values are rejected with a short message
and you return to the menu.

Changes are **staged in memory**, not written immediately. The menu shows
`Pending changes: yes` while something is staged, and offers three exit
options:

- `save` — write pending changes to `~/.config/steam-gamescope-session.conf`
  and stay in the menu;
- `quit` — exit and discard pending changes;
- `quit-save` — write pending changes and exit.

Only the changed keys are written; comments and all other lines in the file
are preserved. If the file does not exist yet, it is created on save.
System-wide settings in `/etc/steam-gamescope-session.conf` are shown as
defaults and are never modified.

`steam-gamescope-config --help` shows usage; it takes no other arguments.
Changes take effect on the next `steam-gamescope-session` start.

## Configuration

`./install.sh` creates `~/.config/steam-gamescope-session.conf` from the
example. You can use `steam-gamescope-config` for common changes, edit the
file by hand, or pass values through the environment:

```bash
# pick a specific monitor (see --print-display for connector names)
STEAM_GAMESCOPE_OUTPUT=DP-1

# force resolution / refresh rate
STEAM_GAMESCOPE_MODE=2560x1440
STEAM_GAMESCOPE_REFRESH=144

# no adaptive sync / with HDR
STEAM_GAMESCOPE_ADAPTIVE_SYNC=0
STEAM_GAMESCOPE_HDR=1

# overlays
STEAM_GAMESCOPE_MANGOAPP=1
STEAM_GAMESCOPE_DEBUG_HUD=1

# no sleep inhibition / no automatic return
STEAM_GAMESCOPE_INHIBIT=0
STEAM_GAMESCOPE_RETURN_TO_PREVIOUS=0

# SteamOS mode: 1 adds -steamos3 (native Switch to Desktop, recommended),
# 0 keeps full desktop Steam settings and uses the non-Steam shortcut
STEAM_GAMESCOPE_STEAMOS_MODE=1

# no log
STEAM_GAMESCOPE_LOG=none

# extra gamescope arguments
STEAM_GAMESCOPE_EXTRA_ARGS="--mangoapp"
```

All variables can also be passed directly from the environment:

```bash
STEAM_GAMESCOPE_OUTPUT=DP-2 steam-gamescope-session
```

## Optional: start directly from the login screen

If you do not want to go through a TTY, you can install the entry as a Wayland
session:

```bash
./install.sh --wayland-session
```

On the next login, **"Steam Big Picture (gamescope)"** appears in your display
manager (SDDM, plasmalogin, GDM, etc.). When selected there, the session still
runs on DRM, on the active TTY, so it takes over the monitor the same way — and
when you close Steam you return to the login screen (unless another graphical
session for your user is still active; then that session is restored
automatically).

Steam's **Switch to Desktop** button runs `steamos-session-select`, which does
not exist on distributions other than SteamOS. The installed helper handles
that call by sending a shutdown request through Steam's command pipe (with
`steam -shutdown` as fallback), which ends the gamescope session and brings
the display manager/login screen back so you can choose Plasma (or another
desktop session). If another graphical session is still active for your user,
the launcher returns to that session instead. This automatic return only
happens when the session was started from a display-manager entry: a manual
launch from a text TTY stays on that TTY. Set
`STEAM_GAMESCOPE_RETURN_TO_PREVIOUS=0` (or option 9 in
`steam-gamescope-config`) to disable the automatic return entirely.

### SteamOS mode (`-steamos3`)

`STEAM_GAMESCOPE_STEAMOS_MODE` controls the Steam arguments:

- `1` (default, recommended for the native action): the launcher adds
  `-steamos3`. Steam's built-in **Switch to Desktop** then calls
  `steamos-session-select` and the helper/marker path works. Steam runs in
  Deck/Game Mode, so some desktop-oriented settings are hidden and it logs
  missing SteamOS services (harmless).
- `0`: the launcher removes `-steamos3` and keeps `-gamepadui` only. All
  desktop Steam settings stay visible, but the built-in **Switch to Desktop**
  is inert. Use the installed non-Steam shortcut instead: in Steam choose
  *Add a Non-Steam Game* and select **Switch to Desktop** (or browse to
  `~/switch-to-desktop` inside the Flatpak sandbox). `install.sh` creates the
  script, symlink and `.desktop` entry; the one-time add still happens in
  Steam. Launching that shortcut writes the return marker and shuts Steam
  down, so the session returns to the desktop without `-steamos3`.

## Uninstall

```bash
./uninstall.sh              # removes installed binaries, helpers and entry; keeps config and log
./install.sh --reinstall    # removes and reinstalls the files, keeps the config
./uninstall.sh --purge      # also removes ~/.config/steam-gamescope-session.conf
                            # and ~/.local/state/steam-gamescope/
./uninstall.sh --dry-run    # only shows what would be removed
./install.sh --uninstall    # equivalent to ./uninstall.sh (keeps config)
```

## Troubleshooting

- **`Could not take control of session: Device or resource busy`** — the
  command was run inside the graphical session, where the desktop compositor
  already controls the seat. Run the script from an active TTY
  (`Ctrl+Alt+F3`, log in).
- **`drmSetMaster failed` / `Permission denied`** — you are not on the active
  TTY session. Check:

  ```bash
  loginctl show-seat seat0 -p ActiveSession
  loginctl show-session "$XDG_SESSION_ID" -p Active -p TTY
  ```

  `ActiveSession` must be `$XDG_SESSION_ID`, and `Active=yes`.
- **Wrong monitor selected** — see `--print-display`; force it in the config
  with `STEAM_GAMESCOPE_OUTPUT=<connector>` (for example `DP-1`, `DP-2`,
  `HDMI-A-1`).
- **Steam command not found / wrong Steam variant** — run `--check` to see
  which command is configured. Switch with `./install.sh --steam=flatpak` or
  `./install.sh --steam=native`, or edit `STEAM_CMD`/`STEAM_ARGS` in
  `~/.config/steam-gamescope-session.conf`.
- **`--check` reports something missing** — follow the `[err]`/`[warn]`
  messages; install the missing packages (`gamescope`, `edid-decode`,
  `mangohud`, etc.) with your distribution's package manager.
- **"Switch to Desktop" in Big Picture does nothing** — without `-steamos3`
  Steam never calls `steamos-session-select`; the menu item is inert by
  design. Use the **Switch to Desktop** non-Steam shortcut described above,
  or start Steam with `-steamos3` (accepting Deck/Game Mode behavior). If you
  use the shortcut and it still does not return, check `--check` for the
  "Switch to Desktop helper" line and re-run `./install.sh --steam=flatpak`
  (or `--steam=native`). The helper shuts Steam down and writes a marker; the
  launcher returns to the desktop even if the session was started from a
  manual TTY. Set `STEAM_GAMESCOPE_RETURN_TO_PREVIOUS=0` only if you want to
  disable the normal automatic return; the shortcut still forces it.
- **Does not return to the desktop automatically** — `loginctl activate` may
  need polkit permissions that are not available on a TTY; switch back with
  `Ctrl+Alt+F2` (or your desktop's TTY). You can disable the attempt with
  `STEAM_GAMESCOPE_RETURN_TO_PREVIOUS=0`.
- **Audio / PipeWire** — start from your usual account after a normal login
  (not via `su`/`sudo`), so you have the `systemd --user` session and
  `XDG_RUNTIME_DIR`.
- **Steam is already running** — the launcher refuses to start when another
  Steam instance is active (for example in your Plasma session). Steam is
  single-instance, so `flatpak run`/`steam` would only activate the existing
  window and gamescope would exit immediately. Close Steam first, or log out
  of the desktop session.
- **Another session is already running** — the lock in `$XDG_RUNTIME_DIR`
  blocks a second instance; check whether a `gamescope` process was left
  running.
