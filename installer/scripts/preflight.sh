#!/usr/bin/env sh
set -eu

# ──────────────────────────────────────────────────────────────────────────────
# SmartSchool Ecosystem — Production Preflight Validation Script (Linux/Ubuntu)
# Checks hardware readiness, required commands, configuration files, and Compose.
# ──────────────────────────────────────────────────────────────────────────────

GREEN="\033[0;32m"
RED="\033[0;31m"
YELLOW="\033[0;33m"
NC="\033[0m"

ERRORS=0
WARNINGS=0

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
SMARTPROFILE_ROOT="$(CDPATH= cd -- "$INSTALLER_DIR/.." && pwd)"

pass() { printf "  ${GREEN}✓${NC} %s\n" "$1"; }
fail() { printf "  ${RED}✗${NC} %s\n" "$1"; ERRORS=$((ERRORS + 1)); }
warn() { printf "  ${YELLOW}⚠${NC} %s\n" "$1"; WARNINGS=$((WARNINGS + 1)); }

require_cmd() {
  if command -v "$1" >/dev/null 2>&1; then
    pass "Command '$1' tersedia"
  else
    fail "Command '$1' tidak ditemukan! Install dulu sebelum melanjutkan."
  fi
}

require_file() {
  if [ -f "$1" ]; then
    pass "File $(basename "$1") ada"
  else
    fail "File penting hilang: $1"
  fi
}

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo " SmartSchool Ecosystem Preflight Inspection"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

echo "🔍 1. Pengecekan Dependency CLI"
require_cmd "docker"
require_cmd "git"
require_cmd "openssl"
echo ""

echo "📂 2. Pengecekan Struktur File & Konfigurasi"
require_file "$INSTALLER_DIR/compose.yaml"
require_file "$INSTALLER_DIR/.env"
require_file "$INSTALLER_DIR/keycloak/import/smartschool-realm.json"
echo ""

echo "💾 3. Pengecekan Ruang Penyimpanan Disk"
FREE_GB="$(df -BG "$INSTALLER_DIR" 2>/dev/null | awk 'NR==2 {print $4}' | tr -d 'G' || echo 0)"
if [ "${FREE_GB:-0}" -lt 20 ]; then
  warn "Sisa ruang disk rendah: ${FREE_GB}GB (Disarankan minimal 20GB free untuk backup & log)"
else
  pass "Ruang disk mencukupi (${FREE_GB}GB free)"
fi
echo ""

echo "🐳 4. Validasi Sintaks Docker Compose"
cd "$INSTALLER_DIR"
if docker compose config --quiet 2>/dev/null; then
  pass "Sintaks docker-compose.yaml valid dan bebas syntax error"
else
  fail "Sintaks docker compose mengalami error! Periksa file .env atau compose.yaml"
fi
echo ""

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
if [ "$ERRORS" -gt 0 ]; then
  printf " ${RED}PREFLIGHT GAGAL: %d error, %d warning${NC}\n" "$ERRORS" "$WARNINGS"
  echo " Perbaiki semua error di atas sebelum menjalankan instalasi."
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  exit 1
else
  printf " ${GREEN}PREFLIGHT BERHASIL! System siap di-deploy. ✓${NC}\n"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  exit 0
fi
