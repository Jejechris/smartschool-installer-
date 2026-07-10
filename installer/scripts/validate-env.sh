#!/usr/bin/env sh
set -eu

# ──────────────────────────────────────────────────────────────────────────────
# SmartSchool Ecosystem — Environment Validation Script
# Run BEFORE `docker compose up` to catch misconfigurations early.
#
# Usage:
#   cd installer && sh scripts/validate-env.sh
#   cd installer && sh scripts/validate-env.sh /path/to/.env
# ──────────────────────────────────────────────────────────────────────────────

GREEN="\033[0;32m"
RED="\033[0;31m"
YELLOW="\033[0;33m"
NC="\033[0m"

ERRORS=0
WARNINGS=0

ENV_FILE="${1:-.env}"

if [ ! -f "$ENV_FILE" ]; then
  printf "${RED}ERROR: File %s tidak ditemukan!${NC}\n" "$ENV_FILE"
  echo "  Salin dari .env.example:"
  echo "  cp .env.example .env"
  exit 1
fi

# shellcheck disable=SC1090
. "$ENV_FILE" 2>/dev/null || true

pass() {
  printf "  ${GREEN}✓${NC} %s\n" "$1"
}

fail() {
  printf "  ${RED}✗${NC} %s\n" "$1"
  ERRORS=$((ERRORS + 1))
}

warn() {
  printf "  ${YELLOW}⚠${NC} %s\n" "$1"
  WARNINGS=$((WARNINGS + 1))
}

check_required() {
  VAR_NAME="$1"
  LABEL="${2:-$1}"
  eval "VAL=\${${VAR_NAME}:-}"
  if [ -z "$VAL" ]; then
    fail "$LABEL ($VAR_NAME) belum diset."
  else
    pass "$LABEL"
  fi
}

check_secret() {
  VAR_NAME="$1"
  MIN_LEN="${2:-32}"
  LABEL="${3:-$1}"
  eval "VAL=\${${VAR_NAME}:-}"
  if [ -z "$VAL" ]; then
    fail "$LABEL ($VAR_NAME) belum diset."
    return
  fi
  LEN=$(printf "%s" "$VAL" | wc -c)
  if [ "$LEN" -lt "$MIN_LEN" ]; then
    fail "$LABEL ($VAR_NAME) terlalu pendek: ${LEN} chars (min ${MIN_LEN})."
  elif echo "$VAL" | grep -qE "^(change_me|replace_with|re_replace)"; then
    fail "$LABEL ($VAR_NAME) masih menggunakan nilai default!"
  else
    pass "$LABEL (${LEN} chars)"
  fi
}

check_url() {
  VAR_NAME="$1"
  LABEL="${2:-$1}"
  eval "VAL=\${${VAR_NAME}:-}"
  if [ -z "$VAL" ]; then
    fail "$LABEL ($VAR_NAME) belum diset."
    return
  fi
  case "$VAL" in
    http://*|https://*) pass "$LABEL → $VAL" ;;
    *) fail "$LABEL ($VAR_NAME) bukan URL valid: $VAL" ;;
  esac
}

check_path() {
  VAR_NAME="$1"
  LABEL="${2:-$1}"
  eval "VAL=\${${VAR_NAME}:-}"
  if [ -z "$VAL" ]; then
    fail "$LABEL ($VAR_NAME) belum diset."
    return
  fi
  if [ -d "$VAL" ]; then
    pass "$LABEL → $VAL"
  else
    warn "$LABEL ($VAR_NAME) path tidak ditemukan: $VAL (pastikan path benar di server)"
  fi
}

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo " SmartSchool Environment Validation"
echo " File: $ENV_FILE"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

echo "📦 Database Passwords"
check_secret "POSTGRES_PASSWORD" 12 "PostgreSQL root"
check_secret "SMARTPROFILE_DB_PASSWORD" 12 "SmartProfile DB"
check_secret "SMARTASSESSMENT_DB_PASSWORD" 12 "SmartAssessment DB"
check_secret "SMARTEXAM_DB_PASSWORD" 12 "SmartExam DB"
check_secret "SMARTCHAT_DB_PASSWORD" 12 "SmartChat DB"
check_secret "KEYCLOAK_DB_PASSWORD" 12 "Keycloak DB"
echo ""

echo "🔐 Application Secrets"
check_secret "KEYCLOAK_ADMIN_PASSWORD" 12 "Keycloak admin"
check_secret "SMARTSCHOOL_ADMIN_PASSWORD" 12 "SmartSchool admin"
check_secret "KEYCLOAK_SMARTASSESSMENT_CLIENT_SECRET" 20 "OIDC client secret"
check_secret "SMARTASSESSMENT_APP_KEY" 20 "Laravel APP_KEY"
check_secret "SMARTSCHOOL_WEBHOOK_SECRET" 32 "Ecosystem webhook secret"
check_secret "SMARTEXAM_NEXTAUTH_SECRET" 32 "NextAuth secret"
check_secret "SMARTEXAM_CRON_SECRET" 32 "Cron secret"
check_secret "SMARTEXAM_BACKUP_ENCRYPTION_KEY" 32 "Backup encryption key"
check_secret "MINIO_ROOT_PASSWORD" 12 "MinIO root password"
echo ""

echo "🌐 Hostnames"
check_required "SMARTPROFILE_HOSTNAME" "SmartProfile hostname"
check_required "SMARTASSESSMENT_HOSTNAME" "SmartAssessment hostname"
check_required "SMARTEXAM_HOSTNAME" "SmartExam hostname"
check_required "SMARTCHAT_HOSTNAME" "SmartChat hostname"
check_required "SMARTCHAT_API_HOSTNAME" "SmartChat API/WS hostname"
check_required "MINIO_HOSTNAME" "MinIO hostname"
check_required "AUTH_HOSTNAME" "Auth (Keycloak) hostname"
check_required "PUBLIC_SCHEME" "Public scheme (http/https)"
echo ""

echo "📂 Project Paths"
check_path "SMARTASSESSMENT_PATH" "SmartAssessment source"
check_path "SMARTEXAM_PATH" "SmartExam source"
check_path "SMARTCHAT_PATH" "SmartChat source"
echo ""

echo "📧 Email (Resend)"
RESEND_KEY="${RESEND_API_KEY:-}"
if [ -z "$RESEND_KEY" ]; then
  warn "RESEND_API_KEY tidak diset. Email notifikasi tidak akan berfungsi."
elif echo "$RESEND_KEY" | grep -qE "^re_replace"; then
  fail "RESEND_API_KEY masih menggunakan nilai default!"
else
  pass "RESEND_API_KEY configured"
fi
echo ""

echo "🏫 School Info & Curriculum"
check_required "SCHOOL_TENANT_ID" "Tenant ID"
check_required "SCHOOL_NAME" "Nama sekolah"
check_required "SMARTSCHOOL_ADMIN_USERNAME" "Admin username"
check_required "SMARTSCHOOL_ADMIN_EMAIL" "Admin email"
check_required "SCHOOL_LEVEL" "Jenjang sekolah (SD/SMP/SMA)"
check_required "SCHOOL_CURRICULUM" "Kurikulum (MERDEKA/K13/AUTO)"
LEVEL_VAL="${SCHOOL_LEVEL:-SMA}"
case "$LEVEL_VAL" in
  SD|SMP|SMA|SMK|MA) pass "SCHOOL_LEVEL valid ($LEVEL_VAL)" ;;
  *) warn "SCHOOL_LEVEL ($LEVEL_VAL) bukan nilai rekomendasi standar (SD/SMP/SMA/SMK/MA)" ;;
esac
CURR_VAL="${SCHOOL_CURRICULUM:-MERDEKA}"
case "$CURR_VAL" in
  MERDEKA|K13|AUTO) pass "SCHOOL_CURRICULUM valid ($CURR_VAL)" ;;
  *) warn "SCHOOL_CURRICULUM ($CURR_VAL) bukan nilai standar (MERDEKA/K13/AUTO)" ;;
esac
INTEG_VAL="${INTEGRITY_ENFORCEMENT_MODE:-auto}"
case "$INTEG_VAL" in
  off|relaxed|standard|strict|auto) pass "INTEGRITY_ENFORCEMENT_MODE valid ($INTEG_VAL)" ;;
  *) warn "INTEGRITY_ENFORCEMENT_MODE ($INTEG_VAL) bukan nilai standar (off/relaxed/standard/strict/auto)" ;;
esac
echo ""

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
if [ "$ERRORS" -gt 0 ]; then
  printf " ${RED}GAGAL: %d error, %d warning${NC}\n" "$ERRORS" "$WARNINGS"
  echo " Perbaiki semua error di atas sebelum menjalankan docker compose up."
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  exit 1
elif [ "$WARNINGS" -gt 0 ]; then
  printf " ${YELLOW}OK dengan %d warning${NC}\n" "$WARNINGS"
  echo " Environment sudah cukup untuk deploy, tapi periksa warning di atas."
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  exit 0
else
  printf " ${GREEN}SEMUA OK! ✓${NC}\n"
  echo " Environment siap untuk docker compose up."
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  exit 0
fi
