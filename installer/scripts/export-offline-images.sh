#!/usr/bin/env sh
set -eu

# Kemas seluruh Docker image SmartSchool menjadi 1 arsip .tar.gz untuk deploy 100% offline via Flashdisk.
# Jalankan dari laptop/mesin yang sudah punya image (hasil docker compose pull / build):
#   sh scripts/export-offline-images.sh [tag] [output_tar_gz]

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

REGISTRY="${GHCR_REGISTRY:-ghcr.io/jejechris}"
TAG="${1:-${IMAGE_TAG:-latest}}"
OUT_FILE="${2:-$INSTALLER_DIR/smartschool-offline-images-${TAG}.tar.gz}"

APP_IMAGES="
$REGISTRY/smarthub-api:$TAG
$REGISTRY/smarthub-web:$TAG
$REGISTRY/smartassessment-app:$TAG
$REGISTRY/smartassessment-nginx:$TAG
$REGISTRY/smartexam-migrate:$TAG
$REGISTRY/smartexam-web:$TAG
$REGISTRY/smartchat-migrate:$TAG
$REGISTRY/smartchat-server:$TAG
$REGISTRY/smartchat-web:$TAG
$REGISTRY/smarttrinity-migrate:$TAG
$REGISTRY/smarttrinity:$TAG
"

INFRA_IMAGES="
postgres:16.6-alpine
redis:7.4-alpine
quay.io/keycloak/keycloak:26.4.5
minio/minio:latest
nginx:1.27.3-alpine
tecnativa/docker-socket-proxy:0.3
curlimages/curl:latest
"

ALL_IMAGES="$APP_IMAGES $INFRA_IMAGES"

echo "[Offline Export] Memastikan semua image tersedia di Docker lokal..."
for img in $ALL_IMAGES; do
  if ! docker image inspect "$img" >/dev/null 2>&1; then
    echo "  -> Pulling $img"
    docker pull "$img"
  else
    echo "  -> OK cached: $img"
  fi
done

echo "[Offline Export] Menyimpan arsip ke $OUT_FILE ..."
# shellcheck disable=SC2086
docker save $ALL_IMAGES | gzip -c > "$OUT_FILE"

if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$OUT_FILE" > "${OUT_FILE}.sha256"
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 "$OUT_FILE" > "${OUT_FILE}.sha256"
fi

ls -lh "$OUT_FILE"
echo "[Offline Export] Selesai! Salin '$OUT_FILE' (dan .sha256) beserta folder installer/ (tanpa source code repo) ke flashdisk."
