#!/usr/bin/env sh
set -eu

# ──────────────────────────────────────────────────────────────────────────────
# SmartSchool Ecosystem — Real-Time Telemetry & Webhook Alert Dispatcher
# Monitors RAM, CPU, Disk, and container health, dispatching alerts to IT staff.
# ──────────────────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$INSTALLER_DIR/.env"

if [ -f "$ENV_FILE" ]; then
  # shellcheck disable=SC1090
  . "$ENV_FILE" 2>/dev/null || true
fi

WEBHOOK_URL="${TELEMETRY_ALERT_WEBHOOK_URL:-${HYBRID_OBSERVABILITY_PUSH_URL:-}}"
SCHOOL_NAME_LABEL="${SCHOOL_NAME:-SmartSchool Local}"

if [ -z "$WEBHOOK_URL" ]; then
  echo "[Telemetry] Note: TELEMETRY_ALERT_WEBHOOK_URL diset kosong. Notifikasi webhook dilewati."
  exit 0
fi

# Gather vitals
RAM_USAGE="$(free | awk '/Mem:/ {printf "%d", $3/$2 * 100}')"
DISK_FREE_GB="$(df -BG "$INSTALLER_DIR" | awk 'NR==2 {print $4}' | tr -d 'G')"
LOAD_AVG="$(uptime | awk -F'load average:' '{ print $2 }' | cut -d, -f1 | tr -d ' ')"

ALERT_LEVEL="INFO"
ALERT_MSG="Sistem SmartSchool berjalan normal."

if [ "$RAM_USAGE" -gt 90 ]; then
  ALERT_LEVEL="WARNING"
  ALERT_MSG="RAM usage sangat tinggi (${RAM_USAGE}%). Pertimbangkan restart atau kurangi beban worker."
elif [ "$DISK_FREE_GB" -lt 10 ]; then
  ALERT_LEVEL="CRITICAL"
  ALERT_MSG="Ruang disk sangat rendah (${DISK_FREE_GB}GB free). Segera lakukan pembersihan log/backup."
fi

PAYLOAD=$(cat <<EOF
{
  "content": "🚨 **[SmartSchool Telemetry Alert]**\n**Sekolah**: ${SCHOOL_NAME_LABEL}\n**Status**: ${ALERT_LEVEL}\n**Pesan**: ${ALERT_MSG}\n**Vitals**: RAM ${RAM_USAGE}%, Disk Free ${DISK_FREE_GB}GB, Load ${LOAD_AVG}"
}
EOF
)

curl -s -X POST -H "Content-Type: application/json" -d "$PAYLOAD" "$WEBHOOK_URL" >/dev/null 2>&1 || true
echo "[Telemetry] Alert dispatched ($ALERT_LEVEL): $ALERT_MSG"
