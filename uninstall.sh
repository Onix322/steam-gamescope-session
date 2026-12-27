#!/usr/bin/env bash
set -euo pipefail

BIN_DST=/usr/local/bin/steam-gamescope-session
CONFIG_BIN_DST=/usr/local/bin/steam-gamescope-config
SELECT_DST=/usr/local/bin/steamos-session-select
SWITCH_DST=/usr/local/bin/steam-gamescope-switch-desktop
FLATPAK_HOME="${HOME:-}/.var/app/com.valvesoftware.Steam"
FLATPAK_SELECT_DST="$FLATPAK_HOME/.local/bin/steamos-session-select"
FLATPAK_SWITCH_DST="$FLATPAK_HOME/.local/bin/steam-gamescope-switch-desktop"
FLATPAK_SWITCH_LINK="$FLATPAK_HOME/switch-to-desktop"
FLATPAK_DESKTOP_DST="$FLATPAK_HOME/.local/share/applications/steam-gamescope-switch-desktop.desktop"
NATIVE_DESKTOP_DST="${XDG_DATA_HOME:-$HOME/.local/share}/applications/steam-gamescope-switch-desktop.desktop"
SESSION_DST=/usr/share/wayland-sessions/steam-gamescope.desktop
CONFIG_USER="${XDG_CONFIG_HOME:-$HOME/.config}/steam-gamescope-session.conf"
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/steam-gamescope"

PURGE=0
DRY_RUN=0

for arg in "$@"; do
    case "$arg" in
        --purge) PURGE=1 ;;
        -n|--dry-run) DRY_RUN=1 ;;
        -h|--help)
            cat <<'EOF'
Usage: ./uninstall.sh [--purge] [--dry-run]

  (no options)  remove the installed files
                (/usr/local/bin/steam-gamescope-session,
                /usr/local/bin/steam-gamescope-config,
                /usr/local/bin/steamos-session-select,
                /usr/local/bin/steam-gamescope-switch-desktop, the Flatpak
                helpers/switch shortcut in ~/.var/app/com.valvesoftware.Steam
                and the optional /usr/share/wayland-sessions/steam-gamescope.desktop)
                and keep the user config and log
  --purge       also remove the user config and the session log directory
  -n, --dry-run show what would be removed, without removing anything
EOF
            exit 0
            ;;
        *) echo "Unknown argument: $arg" >&2; exit 2 ;;
    esac
done

run() {
    (( DRY_RUN )) || "$@"
}

remove_system_file() {
    local path=$1
    if [[ -e "$path" || -L "$path" ]]; then
        (( DRY_RUN )) && echo "Would remove: $path" || echo "Removing: $path"
        run sudo rm -f "$path"
    else
        echo "Not present: $path"
    fi
}

remove_user_path() {
    local path=$1
    if [[ -e "$path" || -L "$path" ]]; then
        (( DRY_RUN )) && echo "Would remove: $path" || echo "Removing: $path"
        run rm -rf "$path"
    else
        echo "Not present: $path"
    fi
}

remove_system_file "$BIN_DST"
remove_system_file "$CONFIG_BIN_DST"
remove_system_file "$SELECT_DST"
remove_system_file "$SWITCH_DST"
remove_system_file "$SESSION_DST"
remove_user_path "$FLATPAK_SELECT_DST"
remove_user_path "$FLATPAK_SWITCH_DST"
remove_user_path "$FLATPAK_SWITCH_LINK"
remove_user_path "$FLATPAK_DESKTOP_DST"
remove_user_path "$NATIVE_DESKTOP_DST"

if (( PURGE )); then
    remove_user_path "$CONFIG_USER"
    remove_user_path "$LOG_DIR"
else
    [[ -e "$CONFIG_USER" ]] && echo "Keeping config: $CONFIG_USER (use --purge to remove it)"
    [[ -e "$LOG_DIR" ]] && echo "Keeping log:    $LOG_DIR (use --purge to remove it)"
fi

if (( DRY_RUN )); then
    echo "Dry run: nothing was removed."
else
    echo "Uninstall complete."
fi
