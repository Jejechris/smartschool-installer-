#!/usr/bin/env sh
set -eu

# ──────────────────────────────────────────────────────────────────────────────
# SmartSchool Ecosystem — Automated Host Firewall Hardening (UFW)
# Locks down all ports except SSH, HTTP, and HTTPS. Opens DB ports selectively.
# ──────────────────────────────────────────────────────────────────────────────

GREEN="\033[0;32m"
RED="\033[0;31m"
YELLOW="\033[0;33m"
NC="\033[0m"

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$INSTALLER_DIR/.env"

if [ -f "$ENV_FILE" ]; then
  # shellcheck disable=SC1090
  . "$ENV_FILE" 2>/dev/null || true
fi

# Pastikan ufw terinstall
if ! command -v ufw >/dev/null 2>&1; then
  echo "${RED}✗ Error: ufw (Uncomplicated Firewall) tidak terinstall di server ini.${NC}"
  echo "Silakan install terlebih dahulu: sudo apt update && sudo apt install ufw"
  exit 1
fi

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo " SmartSchool Host Firewall Hardening (UFW)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Deteksi mode server aktif
DEPLOY_MODE="1"
if [ -f "$INSTALLER_DIR/school.env" ]; then
  if grep -q "cbt-db" "$INSTALLER_DIR/school.env"; then
    DEPLOY_MODE="2" # Server A
  elif grep -q "lms-profile" "$INSTALLER_DIR/school.env"; then
    DEPLOY_MODE="3" # Server B
  fi
fi

echo "Mendeteksi Mode Deployment Server..."
case "$DEPLOY_MODE" in
  "2")
    echo "  ${GREEN}✓ Server A (CBT & Database Server)${NC}"
    ;;
  "3")
    echo "  ${GREEN}✓ Server B (LMS & Profile Server)${NC}"
    ;;
  *)
    echo "  ${GREEN}✓ Server Tunggal (All-in-One)${NC}"
    ;;
esac

echo ""
echo "Mengatur aturan firewall default..."
ufw default deny incoming
ufw default allow outgoing

echo "Mengizinkan port standar:"
echo "  - Port 22 (SSH)"
ufw allow ssh

echo "  - Port 80 (HTTP) & 443 (HTTPS)"
ufw allow 80/tcp
ufw allow 443/tcp

# Buka akses DB & cache secara selektif jika di Server A (Split Mode)
if [ "$DEPLOY_MODE" = "2" ]; then
  echo ""
  echo "⚠️  Ini adalah Server A (Database Server). Anda perlu mengizinkan Server B untuk mengakses database."
  printf "Masukkan IP Address dari Server B: "
  read -r SERVER_B_IP || SERVER_B_IP=""

  if [ -n "$SERVER_B_IP" ]; then
    echo "Mengizinkan akses database & cache dari Server B ($SERVER_B_IP):"
    ufw allow from "$SERVER_B_IP" to any port 5432 proto tcp comment "SmartSchool Postgres Server B"
    ufw allow from "$SERVER_B_IP" to any port 6379 proto tcp comment "SmartSchool Redis Server B"
  else
    echo "${YELLOW}! Warning: IP Server B tidak dimasukkan. Port database tetap tertutup untuk jaringan luar.${NC}"
  fi
fi

echo ""
printf "${YELLOW}Apakah Anda ingin mengaktifkan UFW sekarang? (y/n): ${NC}"
read -r CONFIRM || CONFIRM=""

if [ "$CONFIRM" = "y" ] || [ "$CONFIRM" = "Y" ]; then
  echo "Mengaktifkan UFW..."
  ufw --force enable
  echo ""
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo " ${GREEN}Firewall Berhasil Dikonfigurasi & Aktif! ✓${NC}"
  ufw status verbose
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
else
  echo "Konfigurasi aturan disimpan tetapi UFW tidak diaktifkan."
fi
