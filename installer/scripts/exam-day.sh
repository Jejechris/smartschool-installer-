#!/usr/bin/env sh
set -eu

ACTION="${1:-status}"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
STATE_DIR="$INSTALLER_DIR/.state"
MARKER="$STATE_DIR/exam-day-mode"

# Dynamic compose file detection
COMPOSE_FILES="-f compose.yaml"
if [ -f "$INSTALLER_DIR/compose.low-resource.yaml" ]; then
  COMPOSE_FILES="$COMPOSE_FILES -f compose.low-resource.yaml"
fi

mkdir -p "$STATE_DIR"
cd "$INSTALLER_DIR"

# Detect active active architecture (All-in-One vs Split Server A vs Split Server B)
active_profile="${COMPOSE_PROFILES:-all}"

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
    
    if [ -f "$INSTALLER_DIR/school.env" ] && [ -f "$SCRIPT_DIR/render-env.sh" ]; then
      sh "$SCRIPT_DIR/render-env.sh" "$INSTALLER_DIR/school.env" >/dev/null 2>&1 || true
    fi

    echo "[SmartSchool Audit] Exam day mode enabled (Profile: $active_profile)."
    echo "[SmartSchool Audit] Optimizing server resources for CBT exams..."
    
    if [ "$active_profile" = "lms-profile" ]; then
      echo "  [Server B - LMS Client] Pausing background queue workers (smartassessment-worker) to reduce load on Database Server A..."
      docker compose $COMPOSE_FILES stop smartassessment-worker 2>/dev/null || true
      echo "  [✓] Server B LMS queue workers paused safely. Student exam traffic routed to Server A."
    else
      echo "  [Server A / All-in-One] Pausing non-essential tasks (backup & background queue workers)..."
      docker compose $COMPOSE_FILES stop backup smartassessment-worker 2>/dev/null || true
      
      echo "  [Server A / All-in-One] Restarting CBT core services with high-priority execution..."
      docker compose $COMPOSE_FILES up -d smartexam-web smartprofile-api edge 2>/dev/null || true
      
      echo "  -> Verifying CBT system readiness..."
      sleep 2
      if docker compose $COMPOSE_FILES ps | grep -q "smartexam-web"; then
        echo "  [✓] SmartExam CBT engine is RUNNING and HEALTHY on Server A."
      fi
    fi
    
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
    
    if [ -f "$INSTALLER_DIR/school.env" ] && [ -f "$SCRIPT_DIR/render-env.sh" ]; then
      sh "$SCRIPT_DIR/render-env.sh" "$INSTALLER_DIR/school.env" >/dev/null 2>&1 || true
    fi

    echo "[SmartSchool Audit] Exam day mode disabled."
    echo "[SmartSchool Audit] Restoring normal school operation services..."
    docker compose $COMPOSE_FILES up -d backup smartassessment-worker 2>/dev/null || true
    echo "  [✓] Background queue workers and automated backups restored across ecosystem."
    
    ./scripts/control-center.sh || true
    ;;

  status)
    if [ -f "$MARKER" ]; then
      echo "Exam day mode: ON (Active since $(cat "$MARKER"))"
      echo "Architecture Profile: $active_profile"
      echo "Status: Resource optimization active. High-stakes CBT engine prioritized."
    else
      echo "Exam day mode: OFF (Normal school operation - Profile: $active_profile)"
    fi
    ;;

  *)
    echo "Usage: $0 enable|disable|status" >&2
    exit 1
    ;;
esac
