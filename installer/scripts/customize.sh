#!/usr/bin/env sh
set -eu

# Post-install Interactive Customization Wizard for SmartSchool Ecosystem
# Mengubah domain, nama sekolah, IP 2-server, atau API Key (AI/Resend/WhatsApp)
# tanpa menghapus database maupun volume upload.

if [ "$(id -u)" -ne 0 ]; then
  echo "Jalankan sebagai root: sudo sh scripts/customize.sh" >&2
  exit 1
fi

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
SCHOOL_ENV="$INSTALLER_DIR/school.env"

if [ ! -f "$SCHOOL_ENV" ]; then
  if [ -f "$INSTALLER_DIR/.env.school.example" ]; then
    cp "$INSTALLER_DIR/.env.school.example" "$SCHOOL_ENV"
  else
    echo "File $SCHOOL_ENV tidak ditemukan." >&2
    exit 1
  fi
fi

# Load existing installer .env then school.env (school.env takes precedence for school params)
if [ -r "$INSTALLER_DIR/.env" ]; then
  set -a
  # shellcheck disable=SC1090
  . "$INSTALLER_DIR/.env"
  set +a
fi
set -a
# shellcheck disable=SC1090
. "$SCHOOL_ENV"
set +a

prompt() {
  label="$1"
  default="$2"
  printf "%s [%s]: " "$label" "$default" >&2
  read -r value || value=""
  if [ -z "$value" ]; then
    printf '%s' "$default"
  else
    printf '%s' "$value"
  fi
}

prompt_secret() {
  label="$1"
  default="$2"
  if [ -n "$default" ]; then
    printf "%s [sudah terisi, Enter untuk pertahankan]: " "$label" >&2
  else
    printf "%s [kosong = skip]: " "$label" >&2
  fi
  if [ -t 0 ] && command -v stty >/dev/null 2>&1; then
    stty -echo 2>/dev/null || true
    read -r value || value=""
    stty echo 2>/dev/null || true
    printf '\n' >&2
  else
    read -r value || value=""
  fi
  if [ -z "$value" ]; then
    printf '%s' "$default"
  else
    printf '%s' "$value"
  fi
}

set_kv() {
  file="$1"
  key="$2"
  value="$3"
  case "$value" in
    \"*\"|'*'*) ;;
    *" "*) value="\"$value\"" ;;
  esac
  escaped="$(printf '%s' "$value" | sed 's/[&/\]/\\&/g')"
  if grep -q "^${key}=" "$file"; then
    sed -i "s|^${key}=.*|${key}=${escaped}|" "$file"
  else
    printf '\n%s=%s\n' "$key" "$value" >> "$file"
  fi
}

old_domain="${SCHOOL_DOMAIN:-school.local}"
old_ip="${SERVER_LAN_IP:-}"

printf '\n====================================================================\n'
printf '  SmartSchool Post-Install Customization Wizard\n'
printf '  Tekan Enter pada nilai apa pun untuk mempertahankan setting saat ini.\n'
printf '====================================================================\n\n'

deploy_mode="${DEPLOY_MODE:-ghcr}"
compose_profile="${COMPOSE_PROFILE:-all}"
server_lan_ip="$(prompt "LAN IP server ini" "${SERVER_LAN_IP:-127.0.0.1}")"
cbt_server_ip="${CBT_SERVER_IP:-127.0.0.1}"
lms_server_ip="${LMS_SERVER_IP:-127.0.0.1}"
db_host="${DB_HOST:-postgres}"
redis_host="${REDIS_HOST:-redis}"

if [ "$compose_profile" = "cbt-db" ]; then
  cbt_server_ip="$server_lan_ip"
  lms_server_ip="$(prompt "LAN IP Server 2 (lms-profile 16GB)" "${LMS_SERVER_IP:-192.168.1.11}")"
elif [ "$compose_profile" = "lms-profile" ]; then
  lms_server_ip="$server_lan_ip"
  cbt_server_ip="$(prompt "LAN IP Server 1 (cbt-db 32GB)" "${CBT_SERVER_IP:-192.168.1.10}")"
  db_host="$cbt_server_ip"
  redis_host="$cbt_server_ip"
fi

school_name="$(prompt "Nama sekolah" "${SCHOOL_NAME:-SmartSchool Local}")"
school_city="$(prompt "Kota / Kabupaten" "${SCHOOL_CITY:-Kota Sekolah}")"
school_level="$(prompt "Jenjang (SD/SMP/SMA/SMK/MA)" "${SCHOOL_LEVEL:-SMA}")"
school_curriculum="$(prompt "Kurikulum (MERDEKA/K13/AUTO)" "${SCHOOL_CURRICULUM:-MERDEKA}")"
school_mapel_preset="$(prompt "Preset mapel (STANDARD/CUSTOM)" "${SCHOOL_MAPEL_PRESET:-STANDARD}")"
school_domain="$(prompt "Domain lokal sekolah" "${SCHOOL_DOMAIN:-school.local}")"
tenant_id="$(prompt "Tenant ID" "${SCHOOL_TENANT_ID:-tenant_school_local}")"

edit_integrations="$(prompt "Ubah API Key (Gemini/Groq/OpenAI/Resend/WhatsApp/Akshara)? (y/N)" "N")"
gemini_key="${GEMINI_API_KEY:-}"
groq_key="${GROQ_API_KEY:-}"
openai_key="${OPENAI_API_KEY:-}"
resend_key="${RESEND_API_KEY:-}"
whatsapp_api_key="${WHATSAPP_API_KEY:-}"
whatsapp_api_url="${WHATSAPP_API_URL:-https://api.fonnte.com/send}"
whatsapp_sender_name="${WHATSAPP_SENDER_NAME:-$school_name}"
akshara_school_id="${AKSHARA_SCHOOL_ID:-}"
akshara_api_key="${AKSHARA_API_KEY:-}"

case "$edit_integrations" in
  y|Y|yes|YES)
    gemini_key="$(prompt_secret "GEMINI_API_KEY" "$gemini_key")"
    groq_key="$(prompt_secret "GROQ_API_KEY" "$groq_key")"
    openai_key="$(prompt_secret "OPENAI_API_KEY" "$openai_key")"
    resend_key="$(prompt_secret "RESEND_API_KEY" "$resend_key")"
    whatsapp_api_key="$(prompt_secret "WHATSAPP_API_KEY (Fonnte)" "$whatsapp_api_key")"
    whatsapp_api_url="$(prompt "WHATSAPP_API_URL" "$whatsapp_api_url")"
    whatsapp_sender_name="$(prompt "WHATSAPP_SENDER_NAME" "$whatsapp_sender_name")"
    akshara_school_id="$(prompt "AKSHARA_SCHOOL_ID" "$akshara_school_id")"
    akshara_api_key="$(prompt_secret "AKSHARA_API_KEY" "$akshara_api_key")"
    ;;
esac

set_kv "$SCHOOL_ENV" "DEPLOY_MODE" "$deploy_mode"
set_kv "$SCHOOL_ENV" "COMPOSE_PROFILE" "$compose_profile"
set_kv "$SCHOOL_ENV" "SERVER_LAN_IP" "$server_lan_ip"
set_kv "$SCHOOL_ENV" "CBT_SERVER_IP" "$cbt_server_ip"
set_kv "$SCHOOL_ENV" "LMS_SERVER_IP" "$lms_server_ip"
set_kv "$SCHOOL_ENV" "DB_HOST" "$db_host"
set_kv "$SCHOOL_ENV" "REDIS_HOST" "$redis_host"
set_kv "$SCHOOL_ENV" "SCHOOL_NAME" "$school_name"
set_kv "$SCHOOL_ENV" "SCHOOL_CITY" "$school_city"
set_kv "$SCHOOL_ENV" "SCHOOL_LEVEL" "$school_level"
set_kv "$SCHOOL_ENV" "SCHOOL_CURRICULUM" "$school_curriculum"
set_kv "$SCHOOL_ENV" "SCHOOL_MAPEL_PRESET" "$school_mapel_preset"
set_kv "$SCHOOL_ENV" "SCHOOL_DOMAIN" "$school_domain"
set_kv "$SCHOOL_ENV" "SCHOOL_TENANT_ID" "$tenant_id"
set_kv "$SCHOOL_ENV" "GEMINI_API_KEY" "$gemini_key"
set_kv "$SCHOOL_ENV" "GROQ_API_KEY" "$groq_key"
set_kv "$SCHOOL_ENV" "OPENAI_API_KEY" "$openai_key"
if [ -n "$resend_key" ]; then
  set_kv "$SCHOOL_ENV" "RESEND_API_KEY" "$resend_key"
fi
set_kv "$SCHOOL_ENV" "WHATSAPP_API_KEY" "$whatsapp_api_key"
set_kv "$SCHOOL_ENV" "WHATSAPP_API_URL" "$whatsapp_api_url"
set_kv "$SCHOOL_ENV" "WHATSAPP_SENDER_NAME" "$whatsapp_sender_name"
set_kv "$SCHOOL_ENV" "AKSHARA_SCHOOL_ID" "$akshara_school_id"
set_kv "$SCHOOL_ENV" "AKSHARA_API_KEY" "$akshara_api_key"

COMPOSE_PROFILE="$compose_profile" DEPLOY_MODE="$deploy_mode" sh "$SCRIPT_DIR/render-env.sh" "$SCHOOL_ENV"

if [ "$school_domain" != "$old_domain" ] || [ "$server_lan_ip" != "$old_ip" ]; then
  printf '\n[Customize] Domain/IP berubah (%s/%s -> %s/%s). Memperbarui sertifikat TLS lokal...\n' \
    "$old_domain" "${old_ip:-none}" "$school_domain" "$server_lan_ip"
  sh "$SCRIPT_DIR/setup-local-ca.sh" --lan-ip "$server_lan_ip" --domain "$school_domain"
fi

apply_now="$(prompt "Terapkan perubahan ke container Docker yang sedang berjalan sekarang? (Y/n)" "Y")"
case "$apply_now" in
  y|Y|yes|YES)
    cd "$INSTALLER_DIR"
    compose_files="-f compose.yaml"
    if [ "$compose_profile" = "cbt-db" ]; then
      compose_files="$compose_files -f compose.split-cbt.yaml"
    elif [ "$compose_profile" = "lms-profile" ]; then
      compose_files="$compose_files -f compose.split-lms.yaml"
    fi
    if [ "$deploy_mode" = "ghcr" ] || [ "$deploy_mode" = "offline" ]; then
      compose_files="$compose_files -f compose.ghcr.yaml"
    fi
    if [ -f "$INSTALLER_DIR/certs/smartschool.crt" ] && [ -f "$INSTALLER_DIR/certs/smartschool.key" ]; then
      compose_files="$compose_files -f compose.tls.yaml"
    fi

    if [ "$deploy_mode" = "source" ]; then
      # shellcheck disable=SC2086
      docker compose $compose_files --profile "$compose_profile" up -d --build
    else
      # shellcheck disable=SC2086
      docker compose $compose_files --profile "$compose_profile" up -d --no-build --force-recreate
    fi
    # shellcheck disable=SC2086
    docker compose $compose_files --profile "$compose_profile" ps
    printf '\n[Customize] Perubahan aktif! Semua database & upload tetap utuh.\n'
    ;;
  *)
    printf '\n[Customize] Konfigurasi tersimpan di %s dan .env. Terapkan kapan saja dengan docker compose up -d.\n' "$SCHOOL_ENV"
    ;;
esac
