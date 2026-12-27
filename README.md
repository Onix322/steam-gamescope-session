# plm-steam-entry

Steam Big Picture in a **gamescope DRM** session started from a **TTY**, which
**automatically takes over the right monitor** and runs it fullscreen, without
KDE on top.

What it does:

- forces `gamescope --backend drm` — so it cannot start "nested" in a window
  and takes over the monitor directly through DRM/KMS;
- auto-detects monitors from `/sys/class/drm` + EDID and picks the connected
  one with the **highest refresh rate** (here `DP-1`, MSI MPG341CX OLED,
  3440x1440 @ 240 Hz, not `DP-2` which is 165 Hz);
- reads resolution and refresh rate from the preferred mode + EDID; there is
  also a raw EDID fallback if `edid-decode` is missing;
- checks that you are on an active TTY session and explains clearly if not;
- saves the last session's log and has full diagnostics (`--check`);
- blocks a second simultaneous session (`flock`) and stops leftover processes
  on `Ctrl+C`/`SIGTERM`;
- inhibits idle/sleep for the duration of the session (`systemd-inhibit`);
- returns automatically to the graphical session on a normal Steam exit
  (`loginctl activate`, `chvt` fallback), when possible.

## Files

| File | Purpose |
| --- | --- |
| `steam-gamescope-session` | main script (starts the session) |
| `config.example.conf` | example user configuration |
| `install.sh` | installs to `/usr/local/bin` + checks dependencies |
| `uninstall.sh` | removes the installed files (optionally purges config and log) |
| `steam-gamescope-session.desktop` | optional: "Steam Big Picture (gamescope)" in the login screen |

## Usage (TTY)

1. From Plasma: `Ctrl+Alt+F3` (any free TTY, F3–F6).
2. Log in as `alex`.
3. Run:

   ```bash
   ~/Documents/Projects/plm-steam-entry/steam-gamescope-session
   ```

   or, after installing:

   ```bash
   ./install.sh          # asks for sudo password, copies the script to /usr/local/bin
   steam-gamescope-session
   ```

4. Steam Big Picture takes over the selected monitor. Exit Steam to return to
   the shell. On a normal exit, the script tries to return to Plasma
   automatically (`loginctl activate`); if it lacks permissions, you stay on
   the TTY and use `Ctrl+Alt+F2`.
5. If gamescope fails (non-zero exit code), the script does **not** return
   automatically, so you can read the error on screen and in the log.

> **Important:** do not start the script from a terminal inside Plasma
> (Konsole) — there `WAYLAND_DISPLAY`/`DISPLAY` are set and gamescope cannot
> get DRM master; the script refuses and tells you so. Switch to a TTY. When
> you log in on that TTY, the session becomes the active one on `seat0`, KWin
> releases DRM master, and gamescope takes over the monitor.

## Diagnostics and verification

```bash
./steam-gamescope-session --check
```

Shows: the config read, all DRM connectors (including disconnected ones), the
selected monitor, the session/TTY, whether you are in a graphical session, the
graphical session for automatic return, gamescope version, `edid-decode`,
Flatpak Steam, `flock`, `systemd-inhibit`, `mangoapp`, `pipewire`/`wireplumber`.
Exit code is `0` if the session can start, `1` if something essential is missing.

Other useful commands:

```bash
./steam-gamescope-session --print-display   # only the selected monitor
./steam-gamescope-session --dry-run         # final command, starts nothing
```

On this machine, `--dry-run` prints:

```
Monitor: DP-1 (MPG341CX OLED) — 3440x1440 @ 240 Hz
systemd-inhibit --what=idle:sleep --who=steam-gamescope-session --why="Steam Big Picture (gamescope)" --mode=block --no-ask-password gamescope --backend drm -O DP-1 -W 3440 -H 1440 -r 240 -e --adaptive-sync -- flatpak run com.valvesoftware.Steam -gamepadui -steamos3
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

`-r 240` only sets the monitor mode, it does **not** cap FPS. Without
`--framerate-limit` (disabled by default), the limit comes only from the
game's VSync or Steam's framerate limiter.

- **MangoHud** (`mangoapp` is already installed): set
  `STEAM_GAMESCOPE_MANGOAPP=1` in the config or run:
  ```bash
  STEAM_GAMESCOPE_MANGOAPP=1 steam-gamescope-session
  ```
- **gamescope built-in HUD**: `STEAM_GAMESCOPE_DEBUG_HUD=1`.
- **Steam overlay**: `Shift+Tab` in game (`-e` integration is active).

## Configuration

`./install.sh` creates `~/.config/steam-gamescope-session.conf` from the
example. You can change:

```bash
# force the second monitor
STEAM_GAMESCOPE_OUTPUT=DP-2

# force resolution / refresh rate
STEAM_GAMESCOPE_MODE=3440x1440
STEAM_GAMESCOPE_REFRESH=165

# no FreeSync / with HDR
STEAM_GAMESCOPE_ADAPTIVE_SYNC=0
STEAM_GAMESCOPE_HDR=1

# overlays
STEAM_GAMESCOPE_MANGOAPP=1
STEAM_GAMESCOPE_DEBUG_HUD=1

# no sleep inhibition / no automatic return
STEAM_GAMESCOPE_INHIBIT=0
STEAM_GAMESCOPE_RETURN_TO_PREVIOUS=0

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

On the next login, **"Steam Big Picture (gamescope)"** appears in
plasmalogin/SDDM. When selected there, the session still runs on DRM, on the
active TTY, so it takes over the monitor the same way — and when you close
Steam you return to the login screen.

Uninstall:

```bash
./uninstall.sh              # removes the installed files, keeps config and log
./uninstall.sh --purge      # also removes ~/.config/steam-gamescope-session.conf
                            # and ~/.local/state/steam-gamescope/
./uninstall.sh --dry-run    # only shows what would be removed
./install.sh --uninstall    # equivalent to ./uninstall.sh (keeps config)
```

## Troubleshooting

- **`Could not take control of session: Device or resource busy`** — the
  command was run inside the graphical session (Konsole/Plasma), where KWin
  already controls the seat. Run the script from an active TTY (Ctrl+Alt+F3,
  log in).
- **`drmSetMaster failed` / `Permission denied`** — you are not on the active
  TTY session. Check:

  ```bash
  loginctl show-seat seat0 -p ActiveSession
  loginctl show-session "$XDG_SESSION_ID" -p Active -p TTY
  ```

  `ActiveSession` must be `$XDG_SESSION_ID`, and `Active=yes`.
- **Wrong monitor selected** — see `--print-display`; force it in the config
  with `STEAM_GAMESCOPE_OUTPUT=DP-1` or `DP-2`.
- **`--check` reports something missing** — follow the `[err]`/`[warn]`
  messages; install the missing dependencies (`gamescope`, `edid-decode`,
  `mangohud`, etc.).
- **Does not return to Plasma automatically** — `loginctl activate` may need
  polkit permissions that are not available on a TTY; use `Ctrl+Alt+F2`. You
  can disable the attempt with `STEAM_GAMESCOPE_RETURN_TO_PREVIOUS=0`.
- **Audio / PipeWire** — start from your usual account after a normal login
  (not via `su`/`sudo`), so you have the `systemd --user` session and
  `XDG_RUNTIME_DIR`.
- **Another session is already running** — the lock in `$XDG_RUNTIME_DIR`
  blocks a second instance; check whether a `gamescope` process was left running.
