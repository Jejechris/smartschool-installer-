#!/usr/bin/env sh
set -eu

# ==============================================================================
# SmartSchool Exam-Day Dedicated Mode Utility
# Sub-command:
#   sh scripts/exam-day.sh enable   -> Hentikan service non-ujian (LMS, Chat, Trinity) untuk membebaskan 100% RAM ke SmartExam & Postgres
#   sh scripts/exam-day.sh disable  -> Hidupkan kembali seluruh service ekosistem pasca-ujian
# ==============================================================================

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

cd "$INSTALLER_DIR"

COMPOSE_FILES="-f compose.yaml"
if [ -f "compose.low-resource.yaml" ] && grep -q "low-resource" .resource-mode 2>/dev/null; then
  COMPOSE_FILES="$COMPOSE_FILES -f compose.low-resource.yaml"
fi

ACTION="${1:-status}"

case "$ACTION" in
  enable)
    echo "======================================================================"
    echo " 🎯 MENGAKTIFKAN MODE DEDICATED HARI UJAN (EXAM-DAY MODE)"
    echo "======================================================================"
    echo "Menghentikan service non-esensial (SmartAssessment/LMS, SmartChat, SmartTrinity)..."
    echo "Memory & CPU server 100% didedikasikan untuk SmartExam & PostgreSQL DB."
    echo ""
    docker compose $COMPOSE_FILES stop smartassessment-app smartassessment-worker smartassessment-nginx smartchat-server smartchat-web smarttrinity 2>/dev/null || true
    echo ""
    echo "✓ EXAM-DAY MODE AKTIF! SmartExam & Database berjalan dengan alokasi RAM maksimal."
    echo "  Untuk mengembalikan seluruh service pasca-ujian, jalankan:"
    echo "  ./scripts/exam-day.sh disable"
    ;;

  disable)
    echo "======================================================================"
    echo " 🔄 MENONAKTIFKAN MODE EXAM-DAY (NORMAL ECOSYSTEM MODE)"
    echo "======================================================================"
    echo "Menyalakan kembali seluruh service ekosistem..."
    echo ""
    docker compose $COMPOSE_FILES start 2>/dev/null || true
    echo ""
    echo "✓ ECOSYSTEM MODE NORMAL AKTIF! Seluruh service kembali berjalan."
    ;;

  status)
    echo "======================================================================"
    echo " 📌 STATUS MODE EXAM-DAY SMARTSCHOOL"
    echo "======================================================================"
    docker compose $COMPOSE_FILES ps
    echo ""
    echo "Penggunaan:"
    echo "  ./scripts/exam-day.sh enable   -> Matikan LMS & Chat saat jam ujian"
    echo "  ./scripts/exam-day.sh disable  -> Nyalakan kembali setelah ujian selesai"
    ;;

  *)
    echo "Penggunaan: $0 {enable|disable|status}"
    exit 1
    ;;
esac
