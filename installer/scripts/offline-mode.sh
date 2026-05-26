#!/usr/bin/env sh
set -eu

ACTION="${1:-status}"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
STATE_DIR="$INSTALLER_DIR/.state"
MARKER="$STATE_DIR/offline-mode"

mkdir -p "$STATE_DIR"

case "$ACTION" in
  enable)
    date -Iseconds > "$MARKER"
    if [ -f "$INSTALLER_DIR/.env" ]; then
      if grep -q '^SMARTSCHOOL_OFFLINE_MODE=' "$INSTALLER_DIR/.env"; then
        sed -i.bak 's|^SMARTSCHOOL_OFFLINE_MODE=.*|SMARTSCHOOL_OFFLINE_MODE=true|' "$INSTALLER_DIR/.env"
      else
        printf '\nSMARTSCHOOL_OFFLINE_MODE=true\n' >> "$INSTALLER_DIR/.env"
      fi
    fi
    echo "Offline/LAN mode marker enabled."
    echo "The stack stays LAN-first. External email/AI/DNS dependencies should be treated as optional."
    ;;
  disable)
    rm -f "$MARKER"
    if [ -f "$INSTALLER_DIR/.env" ]; then
      if grep -q '^SMARTSCHOOL_OFFLINE_MODE=' "$INSTALLER_DIR/.env"; then
        sed -i.bak 's|^SMARTSCHOOL_OFFLINE_MODE=.*|SMARTSCHOOL_OFFLINE_MODE=false|' "$INSTALLER_DIR/.env"
      else
        printf '\nSMARTSCHOOL_OFFLINE_MODE=false\n' >> "$INSTALLER_DIR/.env"
      fi
    fi
    echo "Offline/LAN mode marker disabled."
    ;;
  status)
    if [ -f "$MARKER" ]; then
      echo "Offline/LAN mode: ON since $(cat "$MARKER")"
    else
      echo "Offline/LAN mode: OFF"
    fi
    ;;
  *)
    echo "Usage: $0 enable|disable|status" >&2
    exit 1
    ;;
esac
