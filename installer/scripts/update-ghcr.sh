#!/usr/bin/env sh
set -eu

# 1-Command Safe Update untuk deploy No-Source-Code (GHCR)
# Penggunaan:
#   sudo sh scripts/update-ghcr.sh
#   sudo IMAGE_TAG=v2.2.0 sh scripts/update-ghcr.sh

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

if [ -r "$INSTALLER_DIR/.env" ]; then
  set -a
  # shellcheck disable=SC1090
  . "$INSTALLER_DIR/.env"
  set +a
fi

PROFILE="${COMPOSE_PROFILE:-all}"
if [ -n "${IMAGE_TAG:-}" ]; then
  export IMAGE_TAG
fi

compose_files="-f compose.yaml"
if [ "$PROFILE" = "cbt-db" ]; then
  compose_files="$compose_files -f compose.split-cbt.yaml"
elif [ "$PROFILE" = "lms-profile" ]; then
  compose_files="$compose_files -f compose.split-lms.yaml"
fi
compose_files="$compose_files -f compose.ghcr.yaml"
if [ -f "$INSTALLER_DIR/certs/smartschool.crt" ] && [ -f "$INSTALLER_DIR/certs/smartschool.key" ]; then
  compose_files="$compose_files -f compose.tls.yaml"
fi

cd "$INSTALLER_DIR"

if [ "$PROFILE" = "all" ] || [ "$PROFILE" = "cbt-db" ]; then
  echo "[Update GHCR] Membuat backup database sebelum update..."
  sh "$SCRIPT_DIR/backup.sh" "pre-update" || true
fi

echo "[Update GHCR] Menarik image terbaru untuk profile '$PROFILE' (tag: ${IMAGE_TAG:-latest})..."
# shellcheck disable=SC2086
docker compose $compose_files --profile "$PROFILE" pull

echo "[Update GHCR] Rolling restart hanya untuk container yang berubah (--no-build)..."
# shellcheck disable=SC2086
docker compose $compose_files --profile "$PROFILE" up -d --no-build --remove-orphans

if [ "$PROFILE" = "all" ] || [ "$PROFILE" = "lms-profile" ]; then
  echo "[Update GHCR] Menjalankan migrasi & cache optimize SmartAssessment..."
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan migrate --force
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan optimize || true
fi

# shellcheck disable=SC2086
docker compose $compose_files --profile "$PROFILE" ps
echo "[Update GHCR] Selesai. Database, Keycloak realm, dan upload siswa tetap utuh."
