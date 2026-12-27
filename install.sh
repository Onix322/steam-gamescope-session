#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BIN_SRC="$SCRIPT_DIR/steam-gamescope-session"
BIN_DST=/usr/local/bin/steam-gamescope-session
SESSION_SRC="$SCRIPT_DIR/steam-gamescope-session.desktop"
SESSION_DST=/usr/share/wayland-sessions/steam-gamescope.desktop
CONFIG_EXAMPLE="$SCRIPT_DIR/config.example.conf"
CONFIG_USER="${XDG_CONFIG_HOME:-$HOME/.config}/steam-gamescope-session.conf"

WITH_SESSION=0
UNINSTALL=0

for arg in "$@"; do
    case "$arg" in
        --wayland-session|--login-entry) WITH_SESSION=1 ;;
        --uninstall) UNINSTALL=1 ;;
        -h|--help)
            cat <<'EOF'
Usage: ./install.sh [--wayland-session] [--uninstall]

  (no options)       install /usr/local/bin/steam-gamescope-session
  --wayland-session  also install the login screen entry
                     (/usr/share/wayland-sessions/steam-gamescope.desktop)
  --uninstall        remove installed files (keeps the user config)
EOF
            exit 0
            ;;
        *) echo "Unknown argument: $arg" >&2; exit 2 ;;
    esac
done

if (( UNINSTALL )); then
    sudo rm -f "$BIN_DST" "$SESSION_DST"
    echo "Uninstalled: $BIN_DST, $SESSION_DST"
    exit 0
fi

[[ -f "$BIN_SRC" ]] || { echo "Missing $BIN_SRC" >&2; exit 1; }

sudo install -Dm755 "$BIN_SRC" "$BIN_DST"
echo "Installed: $BIN_DST"

if (( WITH_SESSION )); then
    sudo install -Dm644 "$SESSION_SRC" "$SESSION_DST"
    echo "Installed: $SESSION_DST (login screen entry 'Steam Big Picture (gamescope)')"
fi

if [[ ! -e "$CONFIG_USER" && -f "$CONFIG_EXAMPLE" ]]; then
    install -Dm644 "$CONFIG_EXAMPLE" "$CONFIG_USER"
    echo "Created config: $CONFIG_USER"
else
    echo "Keeping existing config: $CONFIG_USER"
fi

echo
echo "Dependency check:"
MISSING_REQUIRED=0
for dep in gamescope flatpak flock systemd-inhibit; do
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
    echo "         install: sudo pacman -S edid-decode"
fi

if command -v flatpak >/dev/null 2>&1; then
    if flatpak info com.valvesoftware.Steam >/dev/null 2>&1; then
        echo "  [ok]   Flatpak com.valvesoftware.Steam"
    else
        echo "  [warn] Flatpak com.valvesoftware.Steam is not installed"
        echo "         install: flatpak install flathub com.valvesoftware.Steam"
        MISSING_REQUIRED=1
    fi
fi

if command -v mangoapp >/dev/null 2>&1; then
    echo "  [ok]   mangoapp (optional, for the FPS overlay)"
else
    echo "  [info] mangoapp is missing (optional; sudo pacman -S mangohud)"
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
EOF
