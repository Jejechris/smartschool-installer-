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

echo "🔍 1. Pengecekan Dependency CLI & Service Docker"
require_cmd "docker"
require_cmd "git"
require_cmd "openssl"

if docker info >/dev/null 2>&1; then
  pass "Docker Engine sedang berjalan (Active)"
else
  fail "Docker Engine TIDAK AKTIF! Pastikan Docker Desktop / service docker sudah dinyalakan."
fi
echo ""

echo "📂 2. Pengecekan Struktur File & Konfigurasi"
require_file "$INSTALLER_DIR/compose.yaml"
require_file "$INSTALLER_DIR/.env"
require_file "$INSTALLER_DIR/keycloak/import/smartschool-realm.json"
echo ""

echo "💾 3. Pengecekan Memori RAM & Ruang Penyimpanan Disk"
# Cek RAM bebas (Available RAM)
RAM_AVAIL_MB=0
if [ -f /proc/meminfo ]; then
  RAM_AVAIL_KB="$(awk '/MemAvailable/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)"
  RAM_AVAIL_MB=$((RAM_AVAIL_KB / 1024))
fi

STACK_ALL_STD_MB=16064   # Total mem_limit profile 'all' Standard Mode (~16.0 GB)
STACK_ALL_LOW_MB=7248    # Total mem_limit profile 'all' Low-Resource Mode (~7.2 GB)
STACK_MINIMAL_MB=4200    # Total mem_limit Core DB + Keycloak + 1 App (~4.2 GB)

RESOURCE_MODE_DECISION="standard"

if [ "$RAM_AVAIL_MB" -gt 0 ]; then
  echo "    • RAM Bebas Tersedia  : ${RAM_AVAIL_MB} MB"
  echo "    • Estimasi Stack 'all' (Standard)     : ${STACK_ALL_STD_MB} MB (~16.0 GB)"
  echo "    • Estimasi Stack 'all' (Low-Resource) : ${STACK_ALL_LOW_MB} MB (~7.2 GB)"
  echo "    • Estimasi Minimal (DB+KC+1 App)       : ${STACK_MINIMAL_MB} MB (~4.2 GB)"
  
  if [ "$RAM_AVAIL_MB" -lt "$STACK_MINIMAL_MB" ]; then
    fail "RAM Bebas (${RAM_AVAIL_MB} MB) SANGAT TIDAK CUKUP untuk instalasi apapun (Minimal butuh ${STACK_MINIMAL_MB} MB free). Matikan aplikasi lain di server."
  elif [ "$RAM_AVAIL_MB" -lt "$STACK_ALL_LOW_MB" ]; then
    fail "RAM Bebas (${RAM_AVAIL_MB} MB) TIDAK CUKUP bahkan untuk mode Low-Resource (${STACK_ALL_LOW_MB} MB). Tutup aplikasi lain atau install produk satu per satu secara manual."
  elif [ "$RAM_AVAIL_MB" -lt "$STACK_ALL_STD_MB" ]; then
    RESOURCE_MODE_DECISION="low"
    pass "RAM Bebas (${RAM_AVAIL_MB} MB) cukup untuk Low-Resource Mode. OTOMATIS BERALIH KE LOW-RESOURCE MODE (compose.low-resource.yaml)! ✓"
  else
    RESOURCE_MODE_DECISION="standard"
    pass "RAM Bebas melimpah (${RAM_AVAIL_MB} MB). Cukup untuk menjalankan seluruh ekosistem dalam Standard Mode! ✓"
  fi
else
  pass "Pemeriksaan RAM selesai"
fi

printf '%s' "$RESOURCE_MODE_DECISION" > "$INSTALLER_DIR/.resource-mode"

FREE_GB="$(df -BG "$INSTALLER_DIR" 2>/dev/null | awk 'NR==2 {print $4}' | tr -d 'G' || echo 0)"
if [ "${FREE_GB:-0}" -lt 20 ]; then
  warn "Sisa ruang disk rendah: ${FREE_GB}GB (Disarankan minimal 20GB free untuk backup & log)"
else
  pass "Ruang disk mencukupi (${FREE_GB}GB free)"
fi
echo ""

echo "🔌 4. Pengecekan Port Jaringan (Port Conflicts)"
check_port() {
  port="$1"
  name="$2"
  if command -v nc >/dev/null 2>&1; then
    if nc -z 127.0.0.1 "$port" 2>/dev/null; then
      fail "Port $port ($name) SUDAH DIPAKAI oleh aplikasi lain! Hentikan aplikasi tersebut terlebih dahulu."
    else
      pass "Port $port ($name) Bebas"
    fi
  elif command -v ss >/dev/null 2>&1; then
    if ss -tuln | grep -q ":$port "; then
      fail "Port $port ($name) SUDAH DIPAKAI oleh aplikasi lain!"
    else
      pass "Port $port ($name) Bebas"
    fi
  elif command -v netstat >/dev/null 2>&1; then
    if netstat -tuln | grep -q ":$port "; then
      fail "Port $port ($name) SUDAH DIPAKAI oleh aplikasi lain!"
    else
      pass "Port $port ($name) Bebas"
    fi
  else
    pass "Port $port ($name) - Pemindai port tidak tersedia (dianggap bebas)"
  fi
}

check_port 80 "HTTP Nginx"
check_port 443 "HTTPS Nginx"
check_port 5432 "PostgreSQL"
check_port 6379 "Redis"
check_port 9000 "MinIO"
echo ""

echo "🌐 5. Pengecekan Konektivitas Internet & Offline Mode"
if ping -c 1 -W 2 8.8.8.8 >/dev/null 2>&1 || ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1; then
  pass "Koneksi internet aktif (Siap pull Docker image dari hub)"
else
  warn "Internet TIDAK TERHUBUNG (Offline Mode)."
  echo "    Memeriksa ketersediaan image lokal..."
  if docker images --format '{{.Repository}}' | grep -q "postgres"; then
    pass "Docker image lokal terdeteksi (Dapat melanjutkan instalasi offline)"
  else
    warn "Koneksi offline dan image lokal belum ada. Download image terlebih dahulu saat online."
  fi
fi
echo ""

echo "🐳 6. Validasi Sintaks Docker Compose"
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

