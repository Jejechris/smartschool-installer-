#!/usr/bin/env sh
set -eu

# Muat arsip Docker image offline (.tar.gz) dari Flashdisk ke server sekolah (0 MB internet).
# Penggunaan:
#   sudo sh scripts/load-offline-images.sh /mnt/usb/smartschool-offline-images-latest.tar.gz

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
ARCHIVE_PATH="${1:-}"

if [ -z "$ARCHIVE_PATH" ] || [ ! -f "$ARCHIVE_PATH" ]; then
  echo "Usage: sudo sh $0 <path-to-smartschool-offline-images.tar.gz>" >&2
  exit 1
fi

if [ -f "${ARCHIVE_PATH}.sha256" ] && command -v sha256sum >/dev/null 2>&1; then
  echo "[Offline Load] Memverifikasi checksum SHA-256..."
  (cd "$(dirname "$ARCHIVE_PATH")" && sha256sum -c "$(basename "${ARCHIVE_PATH}.sha256")")
fi

echo "[Offline Load] Memuat seluruh Docker image ke daemon lokal..."
gunzip -c "$ARCHIVE_PATH" | docker load

echo ""
echo "[Offline Load] Selesai! Jalankan stack TANPA build dan TANPA pull:"
echo "  cd $INSTALLER_DIR"
echo "  1 Server (all):       sudo docker compose -f compose.yaml -f compose.ghcr.yaml -f compose.tls.yaml --profile all up -d --no-build"
echo "  2 Server #1 (32GB):   sudo docker compose -f compose.yaml -f compose.split-cbt.yaml -f compose.ghcr.yaml -f compose.tls.yaml --profile cbt-db up -d --no-build"
echo "  2 Server #2 (16GB):   sudo docker compose -f compose.yaml -f compose.split-lms.yaml -f compose.ghcr.yaml -f compose.tls.yaml --profile lms-profile up -d --no-build"
