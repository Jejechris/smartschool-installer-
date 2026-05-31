#!/usr/bin/env sh
set -eu

ACTION="${1:-status}"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
STATE_DIR="$INSTALLER_DIR/.state"
COMPOSE_FILES="-f compose.yaml -f compose.low-resource.yaml"
MARKER="$STATE_DIR/exam-day-mode"

mkdir -p "$STATE_DIR"
cd "$INSTALLER_DIR"

case "$ACTION" in
  enable)
    date -Iseconds > "$MARKER"
    if [ -f "$INSTALLER_DIR/.env" ]; then
      if grep -q '^SMARTEXAM_DAY_MODE=' "$INSTALLER_DIR/.env"; then
        sed -i.bak 's|^SMARTEXAM_DAY_MODE=.*|SMARTEXAM_DAY_MODE=true|' "$INSTALLER_DIR/.env"
      else
        printf '\nSMARTEXAM_DAY_MODE=true\n' >> "$INSTALLER_DIR/.env"
      fi
    fi
    echo "Exam day mode enabled."
    echo "Pausing backup and smartassessment-worker containers to optimize resource usage during exams."
    docker compose $COMPOSE_FILES stop backup smartassessment-worker || true
    docker compose $COMPOSE_FILES up -d smartexam-web smartprofile-api edge
    ./scripts/control-center.sh || true
    ;;
  disable)
    rm -f "$MARKER"
    if [ -f "$INSTALLER_DIR/.env" ]; then
      if grep -q '^SMARTEXAM_DAY_MODE=' "$INSTALLER_DIR/.env"; then
        sed -i.bak 's|^SMARTEXAM_DAY_MODE=.*|SMARTEXAM_DAY_MODE=false|' "$INSTALLER_DIR/.env"
      else
        printf '\nSMARTEXAM_DAY_MODE=false\n' >> "$INSTALLER_DIR/.env"
      fi
    fi
    echo "Exam day mode disabled."
    docker compose $COMPOSE_FILES up -d backup smartassessment-worker
    ./scripts/control-center.sh || true
    ;;
  status)
    if [ -f "$MARKER" ]; then
      echo "Exam day mode: ON since $(cat "$MARKER")"
    else
      echo "Exam day mode: OFF"
    fi
    ;;
  *)
    echo "Usage: $0 enable|disable|status" >&2
    exit 1
    ;;
esac
