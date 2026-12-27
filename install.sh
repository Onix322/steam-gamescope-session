#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BIN_SRC="$SCRIPT_DIR/steam-gamescope-session"
BIN_DST=/usr/local/bin/steam-gamescope-session
CONFIG_BIN_SRC="$SCRIPT_DIR/steam-gamescope-config"
CONFIG_BIN_DST=/usr/local/bin/steam-gamescope-config
SELECT_SRC="$SCRIPT_DIR/scripts/steamos-session-select"
SELECT_DST=/usr/local/bin/steamos-session-select
SWITCH_SRC="$SCRIPT_DIR/scripts/steam-gamescope-switch-desktop"
SWITCH_DST=/usr/local/bin/steam-gamescope-switch-desktop
FLATPAK_HOME="${HOME:-}/.var/app/com.valvesoftware.Steam"
FLATPAK_SELECT_DST="$FLATPAK_HOME/.local/bin/steamos-session-select"
FLATPAK_SWITCH_DST="$FLATPAK_HOME/.local/bin/steam-gamescope-switch-desktop"
FLATPAK_SWITCH_LINK="$FLATPAK_HOME/switch-to-desktop"
FLATPAK_DESKTOP_DST="$FLATPAK_HOME/.local/share/applications/steam-gamescope-switch-desktop.desktop"
NATIVE_DESKTOP_DST="${XDG_DATA_HOME:-$HOME/.local/share}/applications/steam-gamescope-switch-desktop.desktop"
SESSION_SRC="$SCRIPT_DIR/steam-gamescope-session.desktop"
SESSION_DST=/usr/share/wayland-sessions/steam-gamescope.desktop
CONFIG_EXAMPLE="$SCRIPT_DIR/config.example.conf"
CONFIG_USER="${XDG_CONFIG_HOME:-$HOME/.config}/steam-gamescope-session.conf"
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/steam-gamescope"

WITH_SESSION=0
UNINSTALL=0
REINSTALL=0
PURGE=0
STEAM_CHOICE=auto

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

  (no options)       install /usr/local/bin/steam-gamescope-session,
                     /usr/local/bin/steam-gamescope-config,
                     /usr/local/bin/steamos-session-select and the
                     "Switch to Desktop" shortcut entry/command
  --steam=MODE       Steam to use: auto (default), flatpak, or native.
                     auto detects installed Steam and asks you to choose if
                     both Flatpak and native Steam are found. With an existing
                     user config, an explicit flatpak/native also updates
                     STEAM_CMD and STEAM_ARGS in it.
  --wayland-session  also install the login screen entry
                     (/usr/share/wayland-sessions/steam-gamescope.desktop)
  --reinstall        remove previously installed files first, then install
                     fresh copies. Keeps the user config unless --purge is
                     also given.
  --purge            with --reinstall: also remove the user config and the
                     session log, then create a fresh config from
                     config.example.conf (the old config is backed up).
  --uninstall        remove installed files (keeps the user config)
  -h, --help         show this help
EOF
}

while (( $# )); do
    case "$1" in
        --wayland-session|--login-entry) WITH_SESSION=1 ;;
        --reinstall) REINSTALL=1 ;;
        --purge) REINSTALL=1; PURGE=1 ;;
        --uninstall) UNINSTALL=1 ;;
        --steam=*) STEAM_CHOICE=${1#--steam=} ;;
        --steam)
            [[ $# -ge 2 ]] || { echo "Missing value for --steam (expected auto, flatpak, or native)" >&2; exit 2; }
            STEAM_CHOICE=$2
            shift
            ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
    shift
done

case "$STEAM_CHOICE" in
    auto|flatpak|native) ;;
    *) echo "Invalid --steam value: $STEAM_CHOICE (expected auto, flatpak, or native)" >&2; exit 2 ;;
esac

if (( UNINSTALL )); then
    sudo rm -f "$BIN_DST" "$CONFIG_BIN_DST" "$SELECT_DST" "$SWITCH_DST" "$SESSION_DST"
    rm -f "$FLATPAK_SELECT_DST" "$FLATPAK_SWITCH_DST" "$FLATPAK_SWITCH_LINK" \
        "$FLATPAK_DESKTOP_DST" "$NATIVE_DESKTOP_DST"
    echo "Uninstalled: $BIN_DST, $CONFIG_BIN_DST, $SELECT_DST, $SWITCH_DST, $SESSION_DST"
    echo "Removed Flatpak/native Switch to Desktop entries"
    exit 0
fi

if (( REINSTALL )); then
    echo "Full reinstall: removing previously installed files..."
    sudo rm -f "$BIN_DST" "$CONFIG_BIN_DST" "$SELECT_DST" "$SWITCH_DST" "$SESSION_DST"
    rm -f "$FLATPAK_SELECT_DST" "$FLATPAK_SWITCH_DST" "$FLATPAK_SWITCH_LINK" \
        "$FLATPAK_DESKTOP_DST" "$NATIVE_DESKTOP_DST"
    if (( PURGE )); then
        if [[ -e "$CONFIG_USER" ]]; then
            CONFIG_BACKUP="${CONFIG_USER}.bak.$(date +%Y%m%d-%H%M%S)"
            cp -a "$CONFIG_USER" "$CONFIG_BACKUP"
            rm -f "$CONFIG_USER"
            echo "Reset config: $CONFIG_USER (backup: $CONFIG_BACKUP)"
        fi
        rm -rf "$LOG_DIR"
        echo "Removed log directory: $LOG_DIR"
    else
        if [[ -e "$CONFIG_USER" ]]; then
            echo "Keeping config: $CONFIG_USER (use --purge to reset it)"
        fi
    fi
fi

# --- Steam detection / selection --------------------------------------------

flatpak_steam_installed() {
    command -v flatpak >/dev/null 2>&1 && flatpak info com.valvesoftware.Steam >/dev/null 2>&1
}

# Prints the native Steam command (path to binary or steam.sh), or nothing.
native_steam_cmd() {
    if command -v steam >/dev/null 2>&1; then
        command -v steam
    elif [[ -x "${HOME:-}/.steam/steam/steam.sh" ]]; then
        printf '%s\n' "$HOME/.steam/steam/steam.sh"
    fi
}

quote_config_value() {
    local s=$1 q="'"
    q+=${s//\'/\'\\\'\'}
    q+="'"
    printf '%s' "$q"
}

set_config_value() {
    local file=$1 key=$2 value=$3 quoted tmp
    quoted=$(quote_config_value "$value")
    tmp=$(mktemp)
    CONFIG_KEY=$key CONFIG_VALUE=$quoted awk '
        BEGIN {
            key = ENVIRON["CONFIG_KEY"]
            val = ENVIRON["CONFIG_VALUE"]
            done = 0
            re = "^[ \t]*" key "="
        }
        $0 ~ re {
            if (!done) { print key "=" val; done = 1 }
            next
        }
        { print }
        END { if (!done) print key "=" val }
    ' "$file" > "$tmp"
    cat "$tmp" > "$file"
    rm -f "$tmp"
}

HAS_FLATPAK=0
HAS_NATIVE=0
NATIVE_CMD=""
if flatpak_steam_installed; then HAS_FLATPAK=1; fi
NATIVE_CMD=$(native_steam_cmd || true)
if [[ -n "$NATIVE_CMD" ]]; then HAS_NATIVE=1; fi

if [[ "$STEAM_CHOICE" != auto ]]; then
    STEAM_MODE=$STEAM_CHOICE
else
    if (( HAS_FLATPAK && HAS_NATIVE )); then
        if [[ -t 0 ]]; then
            echo "Detected Steam installations:"
            echo "  1) flatpak  (Flatpak com.valvesoftware.Steam)"
            echo "  2) native   ($NATIVE_CMD)"
            while true; do
                read -r -p "Steam to use [1-2] (default: 1): " answer || answer=""
                case "${answer:-1}" in
                    1) STEAM_MODE=flatpak; break ;;
                    2) STEAM_MODE=native; break ;;
                    *) echo "Please enter 1 or 2." ;;
                esac
            done
        else
            STEAM_MODE=flatpak
            echo "Both Flatpak and native Steam detected; non-interactive install defaults to flatpak."
            echo "Use --steam=native or --steam=flatpak to choose explicitly."
        fi
    elif (( HAS_FLATPAK )); then
        STEAM_MODE=flatpak
        echo "Detected Flatpak Steam (com.valvesoftware.Steam)."
    elif (( HAS_NATIVE )); then
        STEAM_MODE=native
        echo "Detected native Steam ($NATIVE_CMD)."
    else
        STEAM_MODE=flatpak
        echo "Warning: no Steam installation detected (neither Flatpak com.valvesoftware.Steam nor native steam)."
        echo "         Defaulting to flatpak; install Steam or rerun with --steam=flatpak|native."
    fi
fi

case "$STEAM_MODE" in
    flatpak)
        STEAM_CMD_VALUE="flatpak run com.valvesoftware.Steam"
        STEAM_ARGS_VALUE="-gamepadui"
        ;;
    native)
        STEAM_CMD_VALUE=${NATIVE_CMD:-steam}
        STEAM_ARGS_VALUE="-gamepadui"
        ;;
esac

# --- Installation -----------------------------------------------------------

[[ -f "$BIN_SRC" ]] || { echo "Missing $BIN_SRC" >&2; exit 1; }
[[ -f "$CONFIG_BIN_SRC" ]] || { echo "Missing $CONFIG_BIN_SRC" >&2; exit 1; }
[[ -f "$SELECT_SRC" ]] || { echo "Missing $SELECT_SRC" >&2; exit 1; }
[[ -f "$SWITCH_SRC" ]] || { echo "Missing $SWITCH_SRC" >&2; exit 1; }

sudo install -Dm755 "$BIN_SRC" "$BIN_DST"
echo "Installed: $BIN_DST"
sudo install -Dm755 "$CONFIG_BIN_SRC" "$CONFIG_BIN_DST"
echo "Installed: $CONFIG_BIN_DST"
sudo install -Dm755 "$SELECT_SRC" "$SELECT_DST"
echo "Installed: $SELECT_DST (Switch to Desktop helper)"
sudo install -Dm755 "$SWITCH_SRC" "$SWITCH_DST"
echo "Installed: $SWITCH_DST (Switch to Desktop shortcut command)"

if [[ "$STEAM_MODE" == flatpak ]]; then
    install -Dm755 "$SELECT_SRC" "$FLATPAK_SELECT_DST"
    install -Dm755 "$SWITCH_SRC" "$FLATPAK_SWITCH_DST"
    ln -sfn .local/bin/steam-gamescope-switch-desktop "$FLATPAK_SWITCH_LINK"
    mkdir -p "$(dirname "$FLATPAK_DESKTOP_DST")"
    cat > "$FLATPAK_DESKTOP_DST" <<EOF
[Desktop Entry]
Type=Application
Name=Switch to Desktop
Comment=Close Steam and return to the desktop session
Exec=$HOME/.local/bin/steam-gamescope-switch-desktop
Terminal=false
NoDisplay=false
EOF
    echo "Installed: $FLATPAK_SELECT_DST (Switch to Desktop helper for Flatpak Steam)"
    echo "Installed: $FLATPAK_SWITCH_DST and $FLATPAK_SWITCH_LINK"
    echo "Installed: $FLATPAK_DESKTOP_DST (add it once as a Non-Steam Game if SteamOS mode is off)"
else
    mkdir -p "$(dirname "$NATIVE_DESKTOP_DST")"
    cat > "$NATIVE_DESKTOP_DST" <<EOF
[Desktop Entry]
Type=Application
Name=Switch to Desktop
Comment=Close Steam and return to the desktop session
Exec=$SWITCH_DST
Terminal=false
NoDisplay=false
EOF
    echo "Installed: $NATIVE_DESKTOP_DST (add it once as a Non-Steam Game if SteamOS mode is off)"
fi

if (( WITH_SESSION )); then
    sudo install -Dm644 "$SESSION_SRC" "$SESSION_DST"
    echo "Installed: $SESSION_DST (login screen entry 'Steam Big Picture (gamescope)')"
fi

if [[ ! -e "$CONFIG_USER" ]]; then
    if [[ -f "$CONFIG_EXAMPLE" ]]; then
        install -Dm644 "$CONFIG_EXAMPLE" "$CONFIG_USER"
        set_config_value "$CONFIG_USER" STEAM_CMD "$STEAM_CMD_VALUE"
        set_config_value "$CONFIG_USER" STEAM_ARGS "$STEAM_ARGS_VALUE"
        echo "Created config: $CONFIG_USER (Steam: $STEAM_MODE — $STEAM_CMD_VALUE)"
    else
        echo "Warning: $CONFIG_EXAMPLE is missing; user config was not created."
    fi
elif [[ "$STEAM_CHOICE" != auto ]]; then
    set_config_value "$CONFIG_USER" STEAM_CMD "$STEAM_CMD_VALUE"
    set_config_value "$CONFIG_USER" STEAM_ARGS "$STEAM_ARGS_VALUE"
    echo "Updated existing config: $CONFIG_USER (Steam: $STEAM_MODE — $STEAM_CMD_VALUE)"
elif ! grep -q '^STEAM_CMD=' "$CONFIG_USER"; then
    set_config_value "$CONFIG_USER" STEAM_CMD "$STEAM_CMD_VALUE"
    set_config_value "$CONFIG_USER" STEAM_ARGS "$STEAM_ARGS_VALUE"
    echo "Added Steam settings to existing config: $CONFIG_USER (Steam: $STEAM_MODE)"
else
    echo "Keeping existing config: $CONFIG_USER (Steam settings unchanged; use --steam=flatpak|native to update them)"
fi

echo
echo "Dependency check:"
MISSING_REQUIRED=0
for dep in gamescope flock systemd-inhibit; do
    if command -v "$dep" >/dev/null 2>&1; then
        echo "  [ok]   $dep"
    else
        echo "  [warn] $dep is missing"
        MISSING_REQUIRED=1
    fi
done

if command -v edid-decode >/dev/null 2>&1; then
    echo "  [ok]   edid-decode"
else
    echo "  [warn] edid-decode is missing — refresh rate will come from the raw EDID fallback"
    echo "         install: install your distribution's edid-decode package"
fi

if [[ "$STEAM_MODE" == flatpak ]]; then
    if ! command -v flatpak >/dev/null 2>&1; then
        echo "  [warn] flatpak is missing (needed for Flatpak Steam)"
        MISSING_REQUIRED=1
    elif flatpak info com.valvesoftware.Steam >/dev/null 2>&1; then
        echo "  [ok]   Flatpak com.valvesoftware.Steam"
    else
        echo "  [warn] Flatpak com.valvesoftware.Steam is not installed"
        echo "         install: flatpak install flathub com.valvesoftware.Steam"
        MISSING_REQUIRED=1
    fi
else
    if [[ -n "$NATIVE_CMD" ]]; then
        echo "  [ok]   native Steam ($NATIVE_CMD)"
    else
        echo "  [warn] native Steam is not installed ('steam' not found in PATH)"
        echo "         install Steam with your distribution's package manager, or use --steam=flatpak"
        MISSING_REQUIRED=1
    fi
fi

if command -v mangoapp >/dev/null 2>&1; then
    echo "  [ok]   mangoapp (optional, for the FPS overlay)"
else
    echo "  [info] mangoapp is missing (optional; install your distribution's mangohud package)"
fi

if (( MISSING_REQUIRED )); then
    echo
    echo "Warning: required dependencies are missing. See the [warn] messages above."
fi

cat <<EOF

Done. Run from a TTY (Ctrl+Alt+F3, log in):
  steam-gamescope-session
Full diagnostic without starting Steam:
  steam-gamescope-session --check
Change settings later:
  steam-gamescope-config
EOF
