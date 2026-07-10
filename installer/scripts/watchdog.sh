#!/usr/bin/env sh
set -eu

# ──────────────────────────────────────────────────────────────────────────────
# SmartSchool Ecosystem — Auto-Healing Watchdog Daemon
# Checks container health, restarts unhealthy/stopped ones, and alerts IT staff.
# ──────────────────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
STATE_DIR="$INSTALLER_DIR/.state"
RESTART_STATE_FILE="$STATE_DIR/watchdog-restarts"
ENV_FILE="$INSTALLER_DIR/.env"

if [ -f "$ENV_FILE" ]; then
  # shellcheck disable=SC1090
  . "$ENV_FILE" 2>/dev/null || true
fi

mkdir -p "$STATE_DIR"
cd "$INSTALLER_DIR"

COMPOSE_FILES="-f compose.yaml"
if [ -f "compose.low-resource.yaml" ]; then
  COMPOSE_FILES="$COMPOSE_FILES -f compose.low-resource.yaml"
fi

# Dapatkan profile yang aktif
active_profile="${COMPOSE_PROFILES:-all}"
export COMPOSE_PROFILES="$active_profile"

# Cari container yang mati (exited/dead) atau unhealthy
UNHEALTHY_SERVICES="$(docker compose $COMPOSE_FILES ps --services --filter "status=exited" --filter "status=dead" --filter "health=unhealthy" 2>/dev/null || true)"

if [ -z "$UNHEALTHY_SERVICES" ]; then
  # Jika semua sehat, hapus berkas state restart
  rm -f "$RESTART_STATE_FILE"
  exit 0
fi

WEBHOOK_URL="${TELEMETRY_ALERT_WEBHOOK_URL:-${HYBRID_OBSERVABILITY_PUSH_URL:-}}"
SCHOOL_NAME_LABEL="${SCHOOL_NAME:-SmartSchool Local}"

for service in $UNHEALTHY_SERVICES; do
  # Abaikan service migrate yang memang didesain untuk exit setelah migrasi selesai
  if echo "$service" | grep -q "migrate"; then
    continue
  fi

  # Baca jumlah restart sebelumnya dari berkas state
  count=0
  if [ -f "$RESTART_STATE_FILE" ]; then
    count="$(grep "^$service=" "$RESTART_STATE_FILE" | cut -d= -f2 || echo 0)"
  fi

  if [ "$count" -ge 3 ]; then
    # Eskalasi ke tingkat CRITICAL jika sudah gagal berulang kali
    echo "[Watchdog] Service $service tetap gagal setelah 3 kali restart otomatis!"
    if [ -n "$WEBHOOK_URL" ]; then
      PAYLOAD=$(cat <<EOF
{
  "content": "🚨 **[SmartSchool Watchdog CRITICAL]**\n**Sekolah**: ${SCHOOL_NAME_LABEL}\n**Status**: CRITICAL FAILURE\n**Pesan**: Layanan **$service** dalam status mati/unhealthy dan gagal dipulihkan secara otomatis setelah $count kali percobaan. Butuh investigasi manual segera!"
}
EOF
)
      curl -s -X POST -H "Content-Type: application/json" -d "$PAYLOAD" "$WEBHOOK_URL" >/dev/null 2>&1 || true
    fi
  else
    count=$((count + 1))
    # Update status counter di berkas state
    if [ -f "$RESTART_STATE_FILE" ]; then
      sed -i "/^$service=/d" "$RESTART_STATE_FILE" 2>/dev/null || true
    fi
    echo "$service=$count" >> "$RESTART_STATE_FILE"

    echo "[Watchdog] Mendeteksi $service mati/unhealthy. Mencoba memulihkan (Percobaan $count/3)..."
    if [ -n "$WEBHOOK_URL" ]; then
      PAYLOAD=$(cat <<EOF
{
  "content": "⚠️ **[SmartSchool Watchdog]**\n**Sekolah**: ${SCHOOL_NAME_LABEL}\n**Status**: WARNING / RESTARTING\n**Pesan**: Layanan **$service** terdeteksi mati atau unhealthy. Mencoba melakukan restart otomatis (Percobaan $count/3)..."
}
EOF
)
      curl -s -X POST -H "Content-Type: application/json" -d "$PAYLOAD" "$WEBHOOK_URL" >/dev/null 2>&1 || true
    fi

    # Lakukan restart container
    docker compose $COMPOSE_FILES restart "$service" >/dev/null 2>&1 || true
  fi
done
