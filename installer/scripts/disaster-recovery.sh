#!/usr/bin/env sh
set -eu

# ──────────────────────────────────────────────────────────────────────────────
# SmartSchool Ecosystem — One-Click Automated Disaster Recovery Script
# Finds the latest valid SHA256-verified backup and restores all databases.
# ──────────────────────────────────────────────────────────────────────────────

GREEN="\033[0;32m"
RED="\033[0;31m"
YELLOW="\033[0;33m"
NC="\033[0m"

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
BACKUP_DIR="$INSTALLER_DIR/backups"

COMPOSE_FILES="-f compose.yaml"
if [ -f "$INSTALLER_DIR/compose.low-resource.yaml" ]; then
  COMPOSE_FILES="$COMPOSE_FILES -f compose.low-resource.yaml"
fi

cd "$INSTALLER_DIR"

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo " SmartSchool One-Click Disaster Recovery (Restore)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

ENV_FILE="$INSTALLER_DIR/.env"
if [ -f "$ENV_FILE" ]; then
  # shellcheck disable=SC1090
  . "$ENV_FILE" 2>/dev/null || true
fi

if [ ! -d "$BACKUP_DIR" ]; then
  echo "  ${RED}✗ Error: Direktori backup ($BACKUP_DIR) tidak ditemukan!${NC}" >&2
  exit 1
fi

echo "🔍 Mencari file cadangan terbaru yang valid..."
LATEST_DUMP="$(find "$BACKUP_DIR" -type f \( -name '*.dump' -o -name '*.enc' \) 2>/dev/null | sort | tail -n 1 || true)"

if [ -z "$LATEST_DUMP" ]; then
  echo "  ${RED}✗ Error: Tidak ada file .dump atau .enc ditemukan di $BACKUP_DIR${NC}" >&2
  exit 1
fi

echo "  ${GREEN}✓ Backup Terdeteksi:${NC} $(basename "$LATEST_DUMP")"

# Verify SHA256 if available
if [ -f "$LATEST_DUMP.sha256" ]; then
  printf "  🔒 Verifikasi Integritas SHA256 : "
  if (cd "$BACKUP_DIR" && sha256sum -c "$(basename "$LATEST_DUMP.sha256")" >/dev/null 2>&1); then
    printf "${GREEN}[VERIFIED / MATCH]${NC}\n"
  else
    printf "${RED}[FAILED / CORRUPTED]${NC}\n"
    echo "  ${RED}✗ Error: File backup rusak atau telah dimodifikasi! Restore dibatalkan.${NC}" >&2
    exit 1
  fi
fi

echo ""
printf "${YELLOW}⚠️ WARN: Pemulihan bencana akan menimpa data saat ini dengan data backup!${NC}\n"
printf "Apakah Anda yakin ingin melanjutkan proses restore? (ketik 'ya' untuk konfirmasi): "
read -r CONFIRM || CONFIRM=""

if [ "$CONFIRM" != "ya" ] && [ "$CONFIRM" != "YA" ]; then
  echo "Restore dibatalkan oleh user."
  exit 0
fi

echo ""
echo "🔄 Memulai Proses Pemulihan Database..."

for db in smartprofile smartassessment smartexam keycloak; do
  db_dump="$(find "$BACKUP_DIR" -type f \( -name "${db}-*.dump" -o -name "${db}-*.enc" \) 2>/dev/null | sort | tail -n 1 || true)"
  if [ -n "$db_dump" ] && [ -s "$db_dump" ]; then
    actual_dump="$db_dump"

    # Verifikasi SHA256 individual jika berkas checksum tersedia
    if [ -f "$db_dump.sha256" ]; then
      printf "  🔒 Verifikasi SHA256 %s: " "$(basename "$db_dump")"
      if (cd "$BACKUP_DIR" && sha256sum -c "$(basename "$db_dump.sha256")" >/dev/null 2>&1); then
        printf "${GREEN}[OK]${NC}\n"
      else
        printf "${RED}[GAGAL]${NC}\n"
        echo "  ${RED}✗ Error: Berkas backup $db_dump rusak atau termodifikasi! Restore dibatalkan.${NC}" >&2
        exit 1
      fi
    fi

    # Dekripsi berkas jika berformat .enc
    case "$db_dump" in
      *.enc)
        printf "  🔓 Berkas terenkripsi terdeteksi. Mendekripsi %s...\n" "$(basename "$db_dump")"
        decrypted_temp="/tmp/$(basename "$db_dump" .enc).decrypted.dump"

        # Dapatkan password dari env atau minta manual
        DEC_PASS="${BACKUP_ENCRYPTION_PASSWORD:-}"
        if [ -z "$DEC_PASS" ]; then
          printf "  Masukkan password dekripsi untuk %s: " "$(basename "$db_dump")"
          stty -echo
          read -r DEC_PASS
          stty echo
          printf "\n"
        fi

        if ! openssl enc -d -aes-256-cbc -pbkdf2 -pass "pass:$DEC_PASS" -in "$db_dump" -out "$decrypted_temp" 2>/dev/null; then
          echo "  ${RED}✗ Error: Gagal mendekripsi berkas backup (password salah).${NC}" >&2
          rm -f "$decrypted_temp"
          exit 1
        fi
        actual_dump="$decrypted_temp"
        ;;
    esac

    printf "  -> Memulihkan database ${GREEN}%s${NC} dari %s...\n" "$db" "$(basename "$actual_dump")"
    if ! docker compose $COMPOSE_FILES exec -T postgres pg_restore -U smartschool -d "$db" --clean --if-exists "$actual_dump"; then
      printf "  ${RED}✗ Error: pg_restore gagal untuk database %s!${NC}\n" "$db" >&2
      rm -f "$decrypted_temp" 2>/dev/null || true
      exit 1
    fi

    # Hapus file sementara hasil dekripsi
    if [ "$actual_dump" != "$db_dump" ]; then
      rm -f "$actual_dump"
    fi
  fi
done

echo ""
echo "✨ Menyegarkan cache, menjalankan migrasi skema, dan merekonsiliasi index..."

echo "  -> Menjalankan migrasi database SmartAssessment..."
if ! docker compose $COMPOSE_FILES exec -T smartassessment-app php artisan migrate --force; then
  printf "  ${RED}✗ Error: Migrasi Laravel SmartAssessment gagal!${NC}\n" >&2
  exit 1
fi
docker compose $COMPOSE_FILES exec -T smartassessment-app php artisan optimize:clear || true
docker compose $COMPOSE_FILES exec -T smartassessment-app php artisan optimize || true

echo "  -> Menjalankan migrasi Prisma SmartExam..."
if ! docker compose $COMPOSE_FILES exec -T smartexam-web npx prisma migrate deploy; then
  printf "  ${RED}✗ Error: Migrasi Prisma SmartExam gagal!${NC}\n" >&2
  exit 1
fi

echo "  -> Merekonsiliasi index partial SmartExam..."
if ! docker compose $COMPOSE_FILES exec -T smartexam-web npm run reconcile:tenant-indexes; then
  printf "  ${RED}⚠️ Warning: Rekonsiliasi tenant index SmartExam menemui catatan (cek log).${NC}\n" >&2
fi

echo "  -> Menjalankan migrasi Prisma SmartChat..."
if ! docker compose $COMPOSE_FILES exec -T smartchat-server npx prisma migrate deploy; then
  printf "  ${RED}✗ Error: Migrasi Prisma SmartChat gagal!${NC}\n" >&2
  exit 1
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
printf "${GREEN} Pemulihan Bencana (Disaster Recovery) Selesai! ✓${NC}\n"
echo "Seluruh database ekosistem telah dipulihkan dan disinkronkan ke skema terbaru."
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

