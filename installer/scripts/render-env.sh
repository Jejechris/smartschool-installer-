#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(CDPATH= cd -- "$INSTALLER_DIR/.." && pwd)"

resolve_optional_dir() {
  primary="$1"
  secondary="$2"
  fallback="$3"
  if [ -d "$primary" ]; then
    CDPATH= cd -- "$primary" && pwd
  elif [ -d "$secondary" ]; then
    CDPATH= cd -- "$secondary" && pwd
  else
    printf '%s' "$fallback"
  fi
}

SMARTPROFILE_ROOT="${SMARTPROFILE_PATH:-}"
if [ -z "$SMARTPROFILE_ROOT" ]; then
  if [ -f "$INSTALLER_DIR/../package.json" ]; then
    SMARTPROFILE_ROOT="$(CDPATH= cd -- "$INSTALLER_DIR/.." && pwd)"
  else
    SMARTPROFILE_ROOT="$(resolve_optional_dir "$INSTALLER_DIR/../../SmartHub" "$INSTALLER_DIR/../../SmartProfile" "$INSTALLER_DIR/../../SmartHub")"
  fi
fi

SMARTASSESSMENT_ROOT="${SMARTASSESSMENT_PATH:-$(resolve_optional_dir "$SMARTPROFILE_ROOT/../SmartAssessment" "$SMARTPROFILE_ROOT/../smartassestment" "$SMARTPROFILE_ROOT/../SmartAssessment")}"
SMARTEXAM_ROOT="${SMARTEXAM_PATH:-$(resolve_optional_dir "$SMARTPROFILE_ROOT/../SmartExam" "$SMARTPROFILE_ROOT/../smartexam" "$SMARTPROFILE_ROOT/../SmartExam")}"
SMARTCHAT_ROOT="${SMARTCHAT_PATH:-$(resolve_optional_dir "$SMARTPROFILE_ROOT/../SmartChat" "$SMARTPROFILE_ROOT/../smartchat" "$SMARTPROFILE_ROOT/../SmartChat")}"
SMARTTRINITY_ROOT="${SMARTTRINITY_PATH:-$(resolve_optional_dir "$SMARTPROFILE_ROOT/../SmartTrinity" "$SMARTPROFILE_ROOT/../SmartAttendance" "$SMARTPROFILE_ROOT/../SmartTrinity")}"

SCHOOL_ENV="${1:-$INSTALLER_DIR/school.env}"
if [ ! -f "$SCHOOL_ENV" ]; then
  if [ -f "$INSTALLER_DIR/.env.school.example" ]; then
    cp "$INSTALLER_DIR/.env.school.example" "$SCHOOL_ENV"
  else
    echo "Missing $SCHOOL_ENV and .env.school.example" >&2
    exit 1
  fi
fi

# shellcheck disable=SC1090
. "$SCHOOL_ENV"

PREVIOUS_INSTALLER_ENV="$INSTALLER_DIR/.env.previous-render"
if [ -f "$INSTALLER_DIR/.env" ]; then
  cp "$INSTALLER_DIR/.env" "$PREVIOUS_INSTALLER_ENV"
else
  : > "$PREVIOUS_INSTALLER_ENV"
fi

secret_hex() {
  openssl rand -hex 32
}

laravel_key() {
  printf 'base64:%s' "$(openssl rand -base64 32)"
}

# Generate scrypt password hash using Node.js (required for SmartHub emergency login)
# Format: scrypt:<salt_hex>:<hash_hex>
scrypt_hash() {
  password="$1"
  if command -v node >/dev/null 2>&1; then
    node -e "
      const c = require('crypto');
      const s = c.randomBytes(16).toString('hex');
      c.scrypt('$(printf '%s' "$password" | sed "s/'/'\\''/g")', s, 64, (e, h) => {
        if (e) { process.stderr.write('scrypt failed\n'); process.exit(1); }
        process.stdout.write('scrypt:' + s + ':' + h.toString('hex'));
      });
    " 2>/dev/null
  else
    # Fallback: return empty (admin must set manually) 
    printf ''
  fi
}

set_env() {
  path="$1"
  key="$2"
  value="$3"
  case "$value" in
    \"*\"|'*'*) ;;
    *" "*) value="\"$value\"" ;;
  esac
  escaped="$(printf '%s' "$value" | sed 's/[&/\]/\\&/g')"
  if [ -f "$path" ] && grep -q "^${key}=" "$path"; then
    sed -i "s|^${key}=.*|${key}=${escaped}|" "$path"
  else
    printf '%s=%s\n' "$key" "$value" >> "$path"
  fi
}

get_or_make_secret() {
  key="$1"
  default="${2:-}"
  current="$(grep "^$key=" "$PREVIOUS_INSTALLER_ENV" 2>/dev/null | tail -n 1 | cut -d= -f2- || true)"
  if [ -n "$current" ] && ! printf '%s' "$current" | grep -Eiq 'change_me|replace_with|re_replace_me'; then
    printf '%s' "$current"
  elif [ -n "$default" ]; then
    printf '%s' "$default"
  else
    secret_hex
  fi
}

domain="${SCHOOL_DOMAIN:-school.local}"
scheme="${PUBLIC_SCHEME:-https}"
tenant_id="${SCHOOL_TENANT_ID:-tenant_school_local}"
school_name="${SCHOOL_NAME:-SmartSchool Local}"
school_city="${SCHOOL_CITY:-Kota Sekolah}"
school_level="${SCHOOL_LEVEL:-SMA}"
school_curriculum="${SCHOOL_CURRICULUM:-MERDEKA}"
school_mapel_preset="${SCHOOL_MAPEL_PRESET:-STANDARD}"

# Auto preset defaults based on Indonesian School Level regulations
case "$school_level" in
  SD)
    default_concurrent="500"
    default_heartbeat="180000"
    default_rate_id="15"
    default_img_bytes="3145728"
    default_integrity="off"
    ;;
  SMP)
    default_concurrent="1000"
    default_heartbeat="120000"
    default_rate_id="10"
    default_img_bytes="5242880"
    default_integrity="standard"
    ;;
  SMA|SMK|MA|*)
    default_concurrent="1500"
    default_heartbeat="90000"
    default_rate_id="8"
    default_img_bytes="10485760"
    default_integrity="strict"
    ;;
esac

integrity_mode="${INTEGRITY_ENFORCEMENT_MODE:-$default_integrity}"
admin_username="${SMARTSCHOOL_ADMIN_USERNAME:-admin.school}"
admin_email="${SMARTSCHOOL_ADMIN_EMAIL:-admin@$domain}"
admin_password="${SMARTSCHOOL_ADMIN_PASSWORD:-$(secret_hex)}"
resend_api_key="${RESEND_API_KEY:-$(secret_hex)}"
gemini_api_key="${GEMINI_API_KEY:-}"
groq_api_key="${GROQ_API_KEY:-}"
openai_api_key="${OPENAI_API_KEY:-}"
anthropic_api_key="${ANTHROPIC_API_KEY:-}"
sentry_dsn="${SENTRY_DSN:-}"
blob_read_write_token="${BLOB_READ_WRITE_TOKEN:-}"
akshara_heartbeat_url="${AKSHARA_HEARTBEAT_URL:-https://akshara.biz.id/api/tenant/heartbeat}"
akshara_api_key="${AKSHARA_API_KEY:-}"
akshara_school_id="${AKSHARA_SCHOOL_ID:-}"
akshara_is_on_premise="${AKSHARA_IS_ON_PREMISE:-true}"
admin_fix_ai_questions="${ADMIN_FIX_AI_QUESTIONS:-false}"
prisma_connection_limit="${PRISMA_CONNECTION_LIMIT:-20}"
attempt_heartbeat_timeout_ms="${ATTEMPT_HEARTBEAT_TIMEOUT_MS:-$default_heartbeat}"
exam_target_concurrent_students="${EXAM_TARGET_CONCURRENT_STUDENTS:-$default_concurrent}"
auth_login_rate_limit_window_ms="${AUTH_LOGIN_RATE_LIMIT_WINDOW_MS:-60000}"
auth_login_rate_limit_identifier="${AUTH_LOGIN_RATE_LIMIT_IDENTIFIER_PER_WINDOW:-$default_rate_id}"
auth_login_rate_limit_ip="${AUTH_LOGIN_RATE_LIMIT_IP_PER_WINDOW:-120}"
auth_login_cooldown_window_ms="${AUTH_LOGIN_COOLDOWN_WINDOW_MS:-900000}"
auth_login_cooldown_identifier="${AUTH_LOGIN_COOLDOWN_IDENTIFIER_PER_WINDOW:-20}"
auth_login_cooldown_ip="${AUTH_LOGIN_COOLDOWN_IP_PER_WINDOW:-300}"
question_image_proxy_enabled="${NEXT_PUBLIC_QUESTION_IMAGE_PROXY_ENABLED:-1}"
question_image_proxy_allowed_hosts="${QUESTION_IMAGE_PROXY_ALLOWED_HOSTS:-}"
question_image_proxy_timeout_ms="${QUESTION_IMAGE_PROXY_TIMEOUT_MS:-8000}"
question_image_proxy_max_bytes="${QUESTION_IMAGE_PROXY_MAX_BYTES:-$default_img_bytes}"
question_image_proxy_cache_max_age="${QUESTION_IMAGE_PROXY_CACHE_MAX_AGE_SECONDS:-3600}"
question_image_proxy_cache_swr="${QUESTION_IMAGE_PROXY_CACHE_SWR_SECONDS:-86400}"
hybrid_observability_site_id="${HYBRID_OBSERVABILITY_SITE_ID:-}"
hybrid_observability_push_url="${HYBRID_OBSERVABILITY_PUSH_URL:-}"
hybrid_observability_push_token="${HYBRID_OBSERVABILITY_PUSH_TOKEN:-}"
hybrid_observability_push_timeout_ms="${HYBRID_OBSERVABILITY_PUSH_TIMEOUT_MS:-5000}"

profile_host="${SMARTPROFILE_HOSTNAME:-smartprofile.$domain}"
db_host="${DB_HOST:-postgres}"
assessment_host="${SMARTASSESSMENT_HOSTNAME:-smartassessment.$domain}"
exam_host="${SMARTEXAM_HOSTNAME:-smartexam.$domain}"
chat_host="${SMARTCHAT_HOSTNAME:-smartchat.$domain}"
api_chat_host="${SMARTCHAT_API_HOSTNAME:-api-chat.$domain}"
trinity_host="${SMARTTRINITY_HOSTNAME:-smarttrinity.$domain}"
minio_host="${MINIO_HOSTNAME:-minio.$domain}"
auth_host="${AUTH_HOSTNAME:-auth.$domain}"
api_host="${API_HOSTNAME:-api.$domain}"

minio_root_user="${MINIO_ROOT_USER:-minioadmin}"
minio_bucket="${MINIO_BUCKET:-smartchat}"

[ ! -f "$INSTALLER_DIR/.env" ] && [ -f "$INSTALLER_DIR/.env.example" ] && cp "$INSTALLER_DIR/.env.example" "$INSTALLER_DIR/.env"
if [ -d "$SMARTPROFILE_ROOT" ] && [ ! -f "$SMARTPROFILE_ROOT/.env.production" ] && [ -f "$SMARTPROFILE_ROOT/.env.production.example" ]; then
  cp "$SMARTPROFILE_ROOT/.env.production.example" "$SMARTPROFILE_ROOT/.env.production" || true
fi
if [ -d "$SMARTASSESSMENT_ROOT" ] && [ ! -f "$SMARTASSESSMENT_ROOT/.env.production" ] && [ -f "$SMARTASSESSMENT_ROOT/.env.production.example" ]; then
  cp "$SMARTASSESSMENT_ROOT/.env.production.example" "$SMARTASSESSMENT_ROOT/.env.production" || true
fi
if [ -d "$SMARTEXAM_ROOT" ] && [ ! -f "$SMARTEXAM_ROOT/.env.production" ] && [ -f "$SMARTEXAM_ROOT/.env.production.example" ]; then
  cp "$SMARTEXAM_ROOT/.env.production.example" "$SMARTEXAM_ROOT/.env.production" || true
fi
if [ -d "$SMARTCHAT_ROOT/apps/server" ] && [ ! -f "$SMARTCHAT_ROOT/apps/server/.env" ] && [ -f "$SMARTCHAT_ROOT/.env.example" ]; then
  cp "$SMARTCHAT_ROOT/.env.example" "$SMARTCHAT_ROOT/apps/server/.env" || true
fi
if [ -d "$SMARTCHAT_ROOT/apps/web" ] && [ ! -f "$SMARTCHAT_ROOT/apps/web/.env.local" ] && [ -f "$SMARTCHAT_ROOT/.env.example" ]; then
  cp "$SMARTCHAT_ROOT/.env.example" "$SMARTCHAT_ROOT/apps/web/.env.local" || true
fi

postgres_password="$(get_or_make_secret POSTGRES_PASSWORD)"
profile_db_password="$(get_or_make_secret SMARTPROFILE_DB_PASSWORD)"
assessment_db_password="$(get_or_make_secret SMARTASSESSMENT_DB_PASSWORD)"
exam_db_password="$(get_or_make_secret SMARTEXAM_DB_PASSWORD)"
smartchat_db_password="$(get_or_make_secret SMARTCHAT_DB_PASSWORD)"
smarttrinity_db_password="$(get_or_make_secret SMARTTRINITY_DB_PASSWORD)"
keycloak_db_password="$(get_or_make_secret KEYCLOAK_DB_PASSWORD)"
keycloak_admin_password="$(get_or_make_secret KEYCLOAK_ADMIN_PASSWORD)"
assessment_client_secret="$(get_or_make_secret KEYCLOAK_SMARTASSESSMENT_CLIENT_SECRET)"
trinity_client_secret="$(get_or_make_secret KEYCLOAK_SMARTTRINITY_CLIENT_SECRET)"
webhook_secret="$(get_or_make_secret SMARTSCHOOL_WEBHOOK_SECRET)"
exam_nextauth_secret="$(get_or_make_secret SMARTEXAM_NEXTAUTH_SECRET)"
exam_cron_secret="$(get_or_make_secret SMARTEXAM_CRON_SECRET)"
smarttrinity_cron_secret="$(get_or_make_secret SMARTTRINITY_CRON_SECRET)"
smarttrinity_session_secret="$(get_or_make_secret SMARTTRINITY_SESSION_SECRET)"
smarttrinity_app_secret="$(get_or_make_secret SMARTTRINITY_APP_SECRET)"
smarthub_cron_secret="$(get_or_make_secret SMARTHUB_CRON_SECRET)"
exam_backup_key="$(get_or_make_secret SMARTEXAM_BACKUP_ENCRYPTION_KEY)"
backup_encryption_password="$(get_or_make_secret BACKUP_ENCRYPTION_PASSWORD)"
assessment_app_key="$(get_or_make_secret SMARTASSESSMENT_APP_KEY "$(laravel_key)")"
minio_root_password="$(get_or_make_secret MINIO_ROOT_PASSWORD)"

# ─── SmartHub Emergency Login Secrets ────────────────────────────────────────
# JWT secret: always regenerated fresh (64 bytes hex)
emergency_jwt_secret="$(get_or_make_secret SMARTHUB_EMERGENCY_JWT_SECRET)"
# Password hash: scrypt of admin_password, re-computed if admin_password changed
prev_emergency_hash="$(grep '^SMARTHUB_EMERGENCY_PASSWORD_HASH=' "$PREVIOUS_INSTALLER_ENV" 2>/dev/null | cut -d= -f2- || true)"
if [ -z "$prev_emergency_hash" ] || printf '%s' "$prev_emergency_hash" | grep -Eq 'change_me|replace_with|^$'; then
  printf 'Generating SmartHub emergency login hash (scrypt)...\n'
  emergency_password_hash="$(scrypt_hash "$admin_password")"
  if [ -z "$emergency_password_hash" ]; then
    printf '[WARN] Node.js not found - EMERGENCY_ADMIN_PASSWORD_HASH must be set manually.\n' >&2
    emergency_password_hash="REQUIRES_MANUAL_SETUP"
  fi
else
  emergency_password_hash="$prev_emergency_hash"
fi

compose_profile="${COMPOSE_PROFILE:-all}"
deploy_mode="${DEPLOY_MODE:-ghcr}"
whatsapp_api_key="${WHATSAPP_API_KEY:-}"
whatsapp_api_url="${WHATSAPP_API_URL:-https://api.fonnte.com/send}"
whatsapp_sender_name="${WHATSAPP_SENDER_NAME:-$school_name}"

domain_sed="$(printf '%s' "$domain" | sed 's/[&/\]/\\&/g')"
school_name_sed="$(printf '%s' "$school_name" | sed 's/[&/\]/\\&/g')"

if [ "$domain" != "school.local" ]; then
  gen_dir="$INSTALLER_DIR/.generated"
  mkdir -p "$gen_dir/lan-setup" "$gen_dir/keycloak"
  for tpl in edge-tls.conf edge-cbt-tls.conf edge-lms-tls.conf; do
    if [ -f "$REPO_ROOT/deploy/nginx/$tpl" ]; then
      sed "s|school\.local|${domain_sed}|g" "$REPO_ROOT/deploy/nginx/$tpl" > "$gen_dir/$tpl"
    fi
  done
  if [ -f "$REPO_ROOT/deploy/nginx/lan-setup/index.html" ]; then
    sed -e "s|SmartSchool Local|${school_name_sed}|g" -e "s|school\.local|${domain_sed}|g" "$REPO_ROOT/deploy/nginx/lan-setup/index.html" > "$gen_dir/lan-setup/index.html"
  fi
  if [ -f "$INSTALLER_DIR/keycloak/import/smartschool-realm.json" ]; then
    sed "s|school\.local|${domain_sed}|g" "$INSTALLER_DIR/keycloak/import/smartschool-realm.json" > "$gen_dir/keycloak/smartschool-realm.json"
  fi
  lan_setup_dir="./.generated/lan-setup"
  keycloak_import_dir="./.generated/keycloak"
  case "$compose_profile" in
    cbt-db) edge_conf_value="./.generated/edge-cbt-tls.conf" ;;
    lms-profile) edge_conf_value="./.generated/edge-lms-tls.conf" ;;
    *) edge_conf_value="./.generated/edge-tls.conf" ;;
  esac
else
  lan_setup_dir="../deploy/nginx/lan-setup"
  keycloak_import_dir="./keycloak/import"
  case "$compose_profile" in
    cbt-db) edge_conf_value="../deploy/nginx/edge-cbt-tls.conf" ;;
    lms-profile) edge_conf_value="../deploy/nginx/edge-lms-tls.conf" ;;
    *) edge_conf_value="../deploy/nginx/edge-tls.conf" ;;
  esac
fi

installer_env="$INSTALLER_DIR/.env"
set_env "$installer_env" COMPOSE_PROJECT_NAME "${COMPOSE_PROJECT_NAME:-smartschool}"
set_env "$installer_env" DEPLOY_MODE "$deploy_mode"
set_env "$installer_env" LAN_SETUP_DIR "$lan_setup_dir"
set_env "$installer_env" KEYCLOAK_IMPORT_DIR "$keycloak_import_dir"
set_env "$installer_env" SMARTHUB_EMERGENCY_JWT_SECRET "$emergency_jwt_secret"
set_env "$installer_env" SMARTHUB_EMERGENCY_PASSWORD_HASH "$emergency_password_hash"
set_env "$installer_env" WHATSAPP_API_KEY "$whatsapp_api_key"
set_env "$installer_env" WHATSAPP_API_URL "$whatsapp_api_url"
set_env "$installer_env" WHATSAPP_SENDER_NAME "$whatsapp_sender_name"
set_env "$installer_env" POSTGRES_PASSWORD "$postgres_password"
set_env "$installer_env" SMARTPROFILE_DB_PASSWORD "$profile_db_password"
set_env "$installer_env" SMARTASSESSMENT_DB_PASSWORD "$assessment_db_password"
set_env "$installer_env" SMARTEXAM_DB_PASSWORD "$exam_db_password"
set_env "$installer_env" SMARTCHAT_DB_PASSWORD "$smartchat_db_password"
set_env "$installer_env" SMARTTRINITY_DB_PASSWORD "$smarttrinity_db_password"
set_env "$installer_env" KEYCLOAK_DB_PASSWORD "$keycloak_db_password"
set_env "$installer_env" SMARTPROFILE_PATH "$SMARTPROFILE_ROOT"
set_env "$installer_env" SMARTASSESSMENT_PATH "$SMARTASSESSMENT_ROOT"
set_env "$installer_env" SMARTEXAM_PATH "$SMARTEXAM_ROOT"
set_env "$installer_env" SMARTCHAT_PATH "$SMARTCHAT_ROOT"
set_env "$installer_env" SMARTTRINITY_PATH "$SMARTTRINITY_ROOT"
set_env "$installer_env" SMARTSCHOOL_DEPLOY_KEY_DIR "${SMARTSCHOOL_DEPLOY_KEY_DIR:-/opt/smartschool/.ssh}"
set_env "$installer_env" PUBLIC_SCHEME "$scheme"
set_env "$installer_env" SCHOOL_TENANT_ID "$tenant_id"
set_env "$installer_env" SCHOOL_NAME "$school_name"
set_env "$installer_env" SCHOOL_CITY "$school_city"
set_env "$installer_env" SCHOOL_LEVEL "$school_level"
set_env "$installer_env" SCHOOL_CURRICULUM "$school_curriculum"
set_env "$installer_env" SCHOOL_MAPEL_PRESET "$school_mapel_preset"
set_env "$installer_env" INTEGRITY_ENFORCEMENT_MODE "$integrity_mode"
set_env "$installer_env" SMARTPROFILE_HOSTNAME "$profile_host"
set_env "$installer_env" SMARTASSESSMENT_HOSTNAME "$assessment_host"
set_env "$installer_env" SMARTEXAM_HOSTNAME "$exam_host"
set_env "$installer_env" SMARTCHAT_HOSTNAME "$chat_host"
set_env "$installer_env" SMARTCHAT_API_HOSTNAME "$api_chat_host"
set_env "$installer_env" SMARTTRINITY_HOSTNAME "$trinity_host"
set_env "$installer_env" MINIO_HOSTNAME "$minio_host"
set_env "$installer_env" MINIO_ROOT_USER "$minio_root_user"
set_env "$installer_env" MINIO_ROOT_PASSWORD "$minio_root_password"
set_env "$installer_env" MINIO_BUCKET "$minio_bucket"
set_env "$installer_env" AUTH_HOSTNAME "$auth_host"
set_env "$installer_env" API_HOSTNAME "$api_host"
set_env "$installer_env" EDGE_CONF "$edge_conf_value"
set_env "$installer_env" KEYCLOAK_ADMIN_USERNAME "${KEYCLOAK_ADMIN_USERNAME:-admin}"
set_env "$installer_env" KEYCLOAK_ADMIN_PASSWORD "$keycloak_admin_password"
set_env "$installer_env" SMARTSCHOOL_ADMIN_USERNAME "$admin_username"
set_env "$installer_env" SMARTSCHOOL_ADMIN_EMAIL "$admin_email"
set_env "$installer_env" SMARTSCHOOL_ADMIN_PASSWORD "$admin_password"
set_env "$installer_env" KEYCLOAK_SMARTASSESSMENT_CLIENT_SECRET "$assessment_client_secret"
set_env "$installer_env" KEYCLOAK_SMARTTRINITY_CLIENT_SECRET "$trinity_client_secret"
set_env "$installer_env" SMARTASSESSMENT_APP_KEY "$assessment_app_key"
set_env "$installer_env" SMARTSCHOOL_WEBHOOK_SECRET "$webhook_secret"
set_env "$installer_env" SMARTEXAM_NEXTAUTH_SECRET "$exam_nextauth_secret"
set_env "$installer_env" SMARTEXAM_CRON_SECRET "$exam_cron_secret"
set_env "$installer_env" SMARTTRINITY_CRON_SECRET "$smarttrinity_cron_secret"
set_env "$installer_env" SMARTTRINITY_SESSION_SECRET "$smarttrinity_session_secret"
set_env "$installer_env" SMARTTRINITY_APP_SECRET "$smarttrinity_app_secret"
set_env "$installer_env" SMARTHUB_CRON_SECRET "$smarthub_cron_secret"
set_env "$installer_env" SMARTEXAM_BACKUP_ENCRYPTION_KEY "$exam_backup_key"
set_env "$installer_env" BACKUP_ENCRYPTION_PASSWORD "$backup_encryption_password"
set_env "$installer_env" TZ "${TZ:-Asia/Jakarta}"
set_env "$installer_env" APP_DOMAIN "$domain"
set_env "$installer_env" COMPOSE_PROFILE "${COMPOSE_PROFILE:-all}"
set_env "$installer_env" DB_HOST "$db_host"
set_env "$installer_env" REDIS_HOST "${REDIS_HOST:-redis}"
set_env "$installer_env" CBT_SERVER_IP "${CBT_SERVER_IP:-127.0.0.1}"
set_env "$installer_env" LMS_SERVER_IP "${LMS_SERVER_IP:-127.0.0.1}"
set_env "$installer_env" SMARTTRINITY_KEYCLOAK_ENABLED "${SMARTTRINITY_KEYCLOAK_ENABLED:-true}"
set_env "$installer_env" GHCR_REGISTRY "${GHCR_REGISTRY:-ghcr.io/jejechris}"
set_env "$installer_env" IMAGE_TAG "${IMAGE_TAG:-latest}"
set_env "$installer_env" RESEND_API_KEY "$resend_api_key"
set_env "$installer_env" GEMINI_API_KEY "$gemini_api_key"
set_env "$installer_env" GROQ_API_KEY "$groq_api_key"
set_env "$installer_env" OPENAI_API_KEY "$openai_api_key"
set_env "$installer_env" ANTHROPIC_API_KEY "$anthropic_api_key"
set_env "$installer_env" SENTRY_DSN "$sentry_dsn"
set_env "$installer_env" BLOB_READ_WRITE_TOKEN "$blob_read_write_token"
set_env "$installer_env" AKSHARA_HEARTBEAT_URL "$akshara_heartbeat_url"
set_env "$installer_env" AKSHARA_API_KEY "$akshara_api_key"
set_env "$installer_env" AKSHARA_SCHOOL_ID "$akshara_school_id"
set_env "$installer_env" AKSHARA_IS_ON_PREMISE "$akshara_is_on_premise"
set_env "$installer_env" PRISMA_CONNECTION_LIMIT "$prisma_connection_limit"
set_env "$installer_env" ATTEMPT_HEARTBEAT_TIMEOUT_MS "$attempt_heartbeat_timeout_ms"
set_env "$installer_env" EXAM_TARGET_CONCURRENT_STUDENTS "$exam_target_concurrent_students"
set_env "$installer_env" AUTH_LOGIN_RATE_LIMIT_WINDOW_MS "$auth_login_rate_limit_window_ms"
set_env "$installer_env" AUTH_LOGIN_RATE_LIMIT_IDENTIFIER_PER_WINDOW "$auth_login_rate_limit_identifier"
set_env "$installer_env" AUTH_LOGIN_RATE_LIMIT_IP_PER_WINDOW "$auth_login_rate_limit_ip"
set_env "$installer_env" AUTH_LOGIN_COOLDOWN_WINDOW_MS "$auth_login_cooldown_window_ms"
set_env "$installer_env" AUTH_LOGIN_COOLDOWN_IDENTIFIER_PER_WINDOW "$auth_login_cooldown_identifier"
set_env "$installer_env" AUTH_LOGIN_COOLDOWN_IP_PER_WINDOW "$auth_login_cooldown_ip"
set_env "$installer_env" NEXT_PUBLIC_QUESTION_IMAGE_PROXY_ENABLED "$question_image_proxy_enabled"
set_env "$installer_env" QUESTION_IMAGE_PROXY_ALLOWED_HOSTS "$question_image_proxy_allowed_hosts"
set_env "$installer_env" QUESTION_IMAGE_PROXY_TIMEOUT_MS "$question_image_proxy_timeout_ms"
set_env "$installer_env" QUESTION_IMAGE_PROXY_MAX_BYTES "$question_image_proxy_max_bytes"
set_env "$installer_env" QUESTION_IMAGE_PROXY_CACHE_MAX_AGE_SECONDS "$question_image_proxy_cache_max_age"
set_env "$installer_env" QUESTION_IMAGE_PROXY_CACHE_SWR_SECONDS "$question_image_proxy_cache_swr"
set_env "$installer_env" HYBRID_OBSERVABILITY_SITE_ID "$hybrid_observability_site_id"
set_env "$installer_env" HYBRID_OBSERVABILITY_PUSH_URL "$hybrid_observability_push_url"
set_env "$installer_env" HYBRID_OBSERVABILITY_PUSH_TOKEN "$hybrid_observability_push_token"
set_env "$installer_env" HYBRID_OBSERVABILITY_PUSH_TIMEOUT_MS "$hybrid_observability_push_timeout_ms"
set_env "$installer_env" SMARTSCHOOL_OFFLINE_MODE "false"
set_env "$installer_env" SMARTEXAM_DAY_MODE "false"
set_env "$installer_env" SMARTSCHOOL_WEB_UPDATE_MODE "${SMARTSCHOOL_WEB_UPDATE_MODE:-enabled}"

if [ -d "$SMARTPROFILE_ROOT" ]; then
  profile_env="$SMARTPROFILE_ROOT/.env.production"
  set_env "$profile_env" DATABASE_URL "postgresql://smartprofile:$profile_db_password@$db_host:5432/smartprofile?schema=public"
  set_env "$profile_env" KEYCLOAK_ISSUER_URL "$scheme://$auth_host/realms/smartschool"
  set_env "$profile_env" VITE_KEYCLOAK_URL "$scheme://$auth_host"
  set_env "$profile_env" VITE_SMARTPROFILE_URL "$scheme://$profile_host"
  set_env "$profile_env" VITE_SMARTASSESSMENT_URL "$scheme://$assessment_host"
  set_env "$profile_env" SMARTASSESSMENT_URL "$scheme://$assessment_host"
  set_env "$profile_env" SMARTASSESSMENT_HEALTH_URL "$scheme://$assessment_host/ecosystem-health"
  set_env "$profile_env" SMARTEXAM_URL "$scheme://$exam_host"
  set_env "$profile_env" SMARTEXAM_HEALTH_URL "$scheme://$exam_host/api/ecosystem-health"
  set_env "$profile_env" VITE_SMARTEXAM_URL "$scheme://$exam_host"
  set_env "$profile_env" SMARTPROFILE_WEBHOOK_SECRET "$webhook_secret"
  set_env "$profile_env" SMARTSCHOOL_WEBHOOK_SECRET "$webhook_secret"
  set_env "$profile_env" KEYCLOAK_ADMIN_URL "http://keycloak:8080"
  set_env "$profile_env" KEYCLOAK_ADMIN_USERNAME "${KEYCLOAK_ADMIN_USERNAME:-admin}"
  set_env "$profile_env" KEYCLOAK_ADMIN_PASSWORD "$keycloak_admin_password"
  set_env "$profile_env" VITE_SCHOOL_TENANT_ID "$tenant_id"
  set_env "$profile_env" VITE_SCHOOL_NAME "$school_name"
  set_env "$profile_env" VITE_SCHOOL_CITY "$school_city"
  set_env "$profile_env" VITE_SCHOOL_LEVEL "$school_level"
  set_env "$profile_env" VITE_SCHOOL_CURRICULUM "$school_curriculum"
  set_env "$profile_env" VITE_SCHOOL_CHOICES "'[{\"id\":\"$tenant_id\",\"name\":\"$school_name\",\"city\":\"$school_city\",\"level\":\"$school_level\"}]'"
  set_env "$profile_env" CORS_ORIGIN "$scheme://$profile_host,$scheme://$assessment_host,$scheme://$exam_host"
  set_env "$profile_env" SEED_ADMIN_AUTH_USER_ID "$admin_username"
  set_env "$profile_env" SMARTSCHOOL_ADMIN_USERNAME "$admin_username"
  set_env "$profile_env" SCHOOL_TENANT_ID "$tenant_id"
  set_env "$profile_env" SCHOOL_NAME "$school_name"
  set_env "$profile_env" SCHOOL_CITY "$school_city"
  set_env "$profile_env" SCHOOL_LEVEL "$school_level"
  set_env "$profile_env" SCHOOL_CURRICULUM "$school_curriculum"
  set_env "$profile_env" SCHOOL_MAPEL_PRESET "$school_mapel_preset"
  set_env "$profile_env" RESEND_API_KEY "$resend_api_key"
  set_env "$profile_env" GEMINI_API_KEY "$gemini_api_key"
  set_env "$profile_env" GROQ_API_KEY "$groq_api_key"
  set_env "$profile_env" OPENAI_API_KEY "$openai_api_key"
  set_env "$profile_env" ANTHROPIC_API_KEY "$anthropic_api_key"
  set_env "$profile_env" SENTRY_DSN "$sentry_dsn"
  set_env "$profile_env" SMARTSCHOOL_WEB_UPDATE_MODE "${SMARTSCHOOL_WEB_UPDATE_MODE:-enabled}"
  set_env "$profile_env" SMARTCHAT_URL "$scheme://$api_chat_host"
  set_env "$profile_env" SMARTCHAT_HEALTH_URL "$scheme://$api_chat_host/api/health"
  set_env "$profile_env" SMARTATTENDANCE_URL "$scheme://$trinity_host"
  set_env "$profile_env" SMARTATTENDANCE_HEALTH_URL "$scheme://$trinity_host/api/health"
  set_env "$profile_env" SMARTEXAM_INTERNAL_URL "http://smartexam-web:3000"
  set_env "$profile_env" SMARTTRINITY_INTERNAL_URL "http://smarttrinity:3000"
  set_env "$profile_env" SMARTASSESSMENT_INTERNAL_URL "http://smartassessment-nginx"
  set_env "$profile_env" SMARTCHAT_INTERNAL_URL "http://smartchat-server:4100"
  set_env "$profile_env" SMARTASSESSMENT_WEBHOOK_URL "http://smartassessment-nginx/api/webhooks/ecosystem"
  set_env "$profile_env" EMERGENCY_LOGIN_ENABLED "true"
  set_env "$profile_env" EMERGENCY_ADMIN_USERNAME "$admin_username"
  set_env "$profile_env" EMERGENCY_ADMIN_PASSWORD_HASH "$emergency_password_hash"
  set_env "$profile_env" EMERGENCY_JWT_SECRET "$emergency_jwt_secret"
  chmod 600 "$profile_env" 2>/dev/null || true
fi

if [ -d "$SMARTASSESSMENT_ROOT" ]; then
  assessment_env="$SMARTASSESSMENT_ROOT/.env.production"
  set_env "$assessment_env" APP_KEY "$assessment_app_key"
  set_env "$assessment_env" APP_URL "$scheme://$assessment_host"
  set_env "$assessment_env" SMARTPROFILE_URL "$scheme://$profile_host"
  set_env "$assessment_env" SMARTPROFILE_HEALTH_URL "$scheme://$profile_host/api/health"
  set_env "$assessment_env" SMARTASSESSMENT_URL "$scheme://$assessment_host"
  set_env "$assessment_env" SMARTASSESSMENT_HEALTH_URL "$scheme://$assessment_host/ecosystem-health"
  set_env "$assessment_env" SMARTEXAM_URL "$scheme://$exam_host"
  set_env "$assessment_env" SMARTEXAM_HEALTH_URL "$scheme://$exam_host/api/ecosystem-health"
  set_env "$assessment_env" VITE_SMARTPROFILE_URL "$scheme://$profile_host"
  set_env "$assessment_env" KEYCLOAK_BASE_URL "$scheme://$auth_host"
  set_env "$assessment_env" KEYCLOAK_CLIENT_SECRET "$assessment_client_secret"
  set_env "$assessment_env" KEYCLOAK_REDIRECT_URI "$scheme://$assessment_host/auth/keycloak/callback"
  set_env "$assessment_env" SMARTASSESSMENT_WEBHOOK_SECRET "$webhook_secret"
  set_env "$assessment_env" SMARTSCHOOL_WEBHOOK_SECRET "$webhook_secret"
  set_env "$assessment_env" QUEUE_CONNECTION "database"
  set_env "$assessment_env" SMARTPROFILE_WEBHOOK_URL "$scheme://$profile_host/api/webhooks/ecosystem"
  set_env "$assessment_env" SMARTPROFILE_WEBHOOK_SECRET "$webhook_secret"
  set_env "$assessment_env" DB_PASSWORD "$assessment_db_password"
  set_env "$assessment_env" MAIL_FROM_ADDRESS "no-reply@$domain"
  set_env "$assessment_env" GEMINI_API_KEY "$gemini_api_key"
  set_env "$assessment_env" GROQ_API_KEY "$groq_api_key"
  set_env "$assessment_env" OPENAI_API_KEY "$openai_api_key"
  set_env "$assessment_env" ANTHROPIC_API_KEY "$anthropic_api_key"
  set_env "$assessment_env" SENTRY_DSN "$sentry_dsn"
  chmod 600 "$assessment_env" 2>/dev/null || true
fi

if [ -d "$SMARTEXAM_ROOT" ]; then
  exam_env="$SMARTEXAM_ROOT/.env.production"
  set_env "$exam_env" DATABASE_URL "postgresql://smartexam:$exam_db_password@$db_host:5432/smartexam?schema=public"
  set_env "$exam_env" DIRECT_URL "postgresql://smartexam:$exam_db_password@$db_host:5432/smartexam?schema=public"
  set_env "$exam_env" NEXTAUTH_URL "$scheme://$exam_host"
  set_env "$exam_env" NEXTAUTH_SECRET "$exam_nextauth_secret"
  set_env "$exam_env" APP_DOMAIN "$domain"
  set_env "$exam_env" SMARTPROFILE_WEBHOOK_URL "$scheme://$profile_host/api/webhooks/ecosystem"
  set_env "$exam_env" SMARTPROFILE_WEBHOOK_SECRET "$webhook_secret"
  set_env "$exam_env" SMARTASSESSMENT_WEBHOOK_URL "$scheme://$assessment_host/api/webhooks/ecosystem"
  set_env "$exam_env" SMARTASSESSMENT_WEBHOOK_SECRET "$webhook_secret"
  set_env "$exam_env" SMARTTRINITY_WEBHOOK_URL "http://smarttrinity:3000/api/webhooks/ecosystem"
  set_env "$exam_env" SMARTCHAT_WEBHOOK_URL "http://smartchat-server:4100/api/webhooks/ecosystem"
  set_env "$exam_env" SMARTSCHOOL_WEBHOOK_SECRET "$webhook_secret"
  set_env "$exam_env" SMARTCHAT_SERVER_URL "http://smartchat-server:4100"
  set_env "$exam_env" PRISMA_CONNECTION_LIMIT "$prisma_connection_limit"
  set_env "$exam_env" ATTEMPT_HEARTBEAT_TIMEOUT_MS "$attempt_heartbeat_timeout_ms"
  set_env "$exam_env" EXAM_TARGET_CONCURRENT_STUDENTS "$exam_target_concurrent_students"
  set_env "$exam_env" SMARTEXAM_ALLOW_PRIVATE_WEBHOOKS "1"
  set_env "$exam_env" AKSHARA_HEARTBEAT_URL "$akshara_heartbeat_url"
  set_env "$exam_env" AKSHARA_API_KEY "$akshara_api_key"
  set_env "$exam_env" AKSHARA_SCHOOL_ID "$akshara_school_id"
  set_env "$exam_env" AKSHARA_IS_ON_PREMISE "$akshara_is_on_premise"
  set_env "$exam_env" SMARTEXAM_ENV_PACK "{\"CRON_SECRET\":\"$exam_cron_secret\",\"INTEGRITY_ENFORCEMENT_MODE\":\"$integrity_mode\",\"API_STRICT_ORIGIN_CHECK\":\"1\",\"GEMINI_API_KEY\":\"$gemini_api_key\",\"GROQ_API_KEY\":\"$groq_api_key\",\"OPENAI_API_KEY\":\"$openai_api_key\",\"ANTHROPIC_API_KEY\":\"$anthropic_api_key\",\"ADMIN_FIX_AI_QUESTIONS\":\"$admin_fix_ai_questions\",\"AUTH_LOGIN_RATE_LIMIT_WINDOW_MS\":\"$auth_login_rate_limit_window_ms\",\"AUTH_LOGIN_RATE_LIMIT_IDENTIFIER_PER_WINDOW\":\"$auth_login_rate_limit_identifier\",\"AUTH_LOGIN_RATE_LIMIT_IP_PER_WINDOW\":\"$auth_login_rate_limit_ip\",\"AUTH_LOGIN_COOLDOWN_WINDOW_MS\":\"$auth_login_cooldown_window_ms\",\"AUTH_LOGIN_COOLDOWN_IDENTIFIER_PER_WINDOW\":\"$auth_login_cooldown_identifier\",\"AUTH_LOGIN_COOLDOWN_IP_PER_WINDOW\":\"$auth_login_cooldown_ip\",\"QUESTION_IMAGE_PROXY_ALLOWED_HOSTS\":\"$question_image_proxy_allowed_hosts\",\"QUESTION_IMAGE_PROXY_TIMEOUT_MS\":\"$question_image_proxy_timeout_ms\",\"QUESTION_IMAGE_PROXY_MAX_BYTES\":\"$question_image_proxy_max_bytes\",\"QUESTION_IMAGE_PROXY_CACHE_MAX_AGE_SECONDS\":\"$question_image_proxy_cache_max_age\",\"QUESTION_IMAGE_PROXY_CACHE_SWR_SECONDS\":\"$question_image_proxy_cache_swr\",\"HYBRID_OBSERVABILITY_SITE_ID\":\"$hybrid_observability_site_id\",\"HYBRID_OBSERVABILITY_PUSH_URL\":\"$hybrid_observability_push_url\",\"HYBRID_OBSERVABILITY_PUSH_TOKEN\":\"$hybrid_observability_push_token\",\"HYBRID_OBSERVABILITY_PUSH_TIMEOUT_MS\":\"$hybrid_observability_push_timeout_ms\",\"RESEND_API_KEY\":\"$resend_api_key\",\"RESEND_FROM_EMAIL\":\"SmartExam <no-reply@$domain>\",\"SENTRY_DSN\":\"$sentry_dsn\",\"SENTRY_ENVIRONMENT\":\"production\",\"BACKUP_ENCRYPTION_KEY\":\"$exam_backup_key\",\"BLOB_READ_WRITE_TOKEN\":\"$blob_read_write_token\"}"
  set_env "$exam_env" NEXT_PUBLIC_SMARTEXAM_PUBLIC_PACK "{\"NEXT_PUBLIC_ADMIN_REALTIME_MODE\":\"sse\",\"NEXT_PUBLIC_SENTRY_DSN\":\"$sentry_dsn\",\"NEXT_PUBLIC_SENTRY_TRACES_SAMPLE_RATE\":\"0.1\",\"NEXT_PUBLIC_QUESTION_IMAGE_PROXY_ENABLED\":\"$question_image_proxy_enabled\"}"
  chmod 600 "$exam_env" 2>/dev/null || true
fi

if [ -d "$SMARTCHAT_ROOT/apps/server" ]; then
  chat_server_env="$SMARTCHAT_ROOT/apps/server/.env"
  set_env "$chat_server_env" DATABASE_URL "postgresql://smartchat:$smartchat_db_password@$db_host:5432/smartchat?schema=public"
  set_env "$chat_server_env" REDIS_URL "redis://${REDIS_HOST:-redis}:6379"
  set_env "$chat_server_env" SHARED_WEBHOOK_SECRET "$webhook_secret"
  set_env "$chat_server_env" SMARTSCHOOL_WEBHOOK_SECRET "$webhook_secret"
  set_env "$chat_server_env" NEXTAUTH_SECRET "$exam_nextauth_secret"
  set_env "$chat_server_env" PORT "4100"
  set_env "$chat_server_env" MINIO_ENDPOINT "$scheme://$minio_host"
  set_env "$chat_server_env" MINIO_ACCESS_KEY "$minio_root_user"
  set_env "$chat_server_env" MINIO_SECRET_KEY "$minio_root_password"
  set_env "$chat_server_env" MINIO_BUCKET "$minio_bucket"
  set_env "$chat_server_env" SMARTEXAM_INTERNAL_URL "http://smartexam-web:3000"
  set_env "$chat_server_env" SMARTASSESSMENT_INTERNAL_URL "http://smartassessment-nginx:80"
  chmod 600 "$chat_server_env" 2>/dev/null || true
fi

if [ -d "$SMARTCHAT_ROOT/apps/web" ]; then
  chat_web_env="$SMARTCHAT_ROOT/apps/web/.env.local"
  set_env "$chat_web_env" NEXTAUTH_URL "$scheme://$chat_host"
  set_env "$chat_web_env" NEXTAUTH_SECRET "$exam_nextauth_secret"
  set_env "$chat_web_env" NEXT_PUBLIC_SOCKET_URL "$scheme://$api_chat_host"
  set_env "$chat_web_env" SMARTCHAT_API_INTERNAL_URL "http://smartchat-server:4100"
  set_env "$chat_web_env" SMARTEXAM_URL "$scheme://$exam_host"
  set_env "$chat_web_env" SMARTASSESSMENT_URL "$scheme://$assessment_host"
  set_env "$chat_web_env" NEXT_PUBLIC_SCHOOL_TENANT_ID "$tenant_id"
  chmod 600 "$chat_web_env" 2>/dev/null || true
fi


cat > "$INSTALLER_DIR/install-credentials.txt" <<EOF
SmartSchool generated credentials
=================================

SmartSchool admin username: $admin_username
SmartSchool admin email:    $admin_email
SmartSchool admin password: $admin_password

Keycloak admin username: ${KEYCLOAK_ADMIN_USERNAME:-admin}
Keycloak admin password: $keycloak_admin_password

─── SmartHub Emergency Login (Disaster Recovery) ───
Emergency login URL:      $scheme://$profile_host (klik tombol 'Login Darurat' saat Keycloak down)
Emergency username:       $admin_username
Emergency password:       $admin_password  (sama dengan password admin)
Emergency JWT secret:     $emergency_jwt_secret
Emergency password hash:  $emergency_password_hash

─── Backup Database (AES-256) ───
Backup encryption pass:   $backup_encryption_password

Keep this file offline. Rotate these passwords after handover.
EOF

chmod 600 "$INSTALLER_DIR/.env" "$INSTALLER_DIR/install-credentials.txt" 2>/dev/null || true
rm -f "$PREVIOUS_INSTALLER_ENV"

# Sync active curriculum template into microservices data directories (only if source trees exist)
level_lower="$(printf '%s' "$school_level" | tr '[:upper:]' '[:lower:]')"
case "$level_lower" in
  sd|smp|sma) template_file="subjects-${level_lower}.json" ;;
  *) template_file="subjects-sma.json" ;;
esac

if [ -f "$INSTALLER_DIR/templates/curriculum/$template_file" ]; then
  if [ -d "$SMARTASSESSMENT_ROOT" ]; then
    mkdir -p "$SMARTASSESSMENT_ROOT/database/data" 2>/dev/null || true
    cp "$INSTALLER_DIR/templates/curriculum/$template_file" "$SMARTASSESSMENT_ROOT/database/data/active-curriculum.json" 2>/dev/null || true
  fi
  if [ -d "$SMARTEXAM_ROOT" ]; then
    mkdir -p "$SMARTEXAM_ROOT/prisma/seeds" 2>/dev/null || true
    cp "$INSTALLER_DIR/templates/curriculum/$template_file" "$SMARTEXAM_ROOT/prisma/seeds/active-curriculum.json" 2>/dev/null || true
  fi
  if [ -d "$SMARTPROFILE_ROOT" ]; then
    mkdir -p "$SMARTPROFILE_ROOT/data" 2>/dev/null || true
    cp "$INSTALLER_DIR/templates/curriculum/$template_file" "$SMARTPROFILE_ROOT/data/active-curriculum.json" 2>/dev/null || true
  fi
  echo "Synced active curriculum template ($template_file) where applicable."
fi

echo "Rendered production env files from $SCHOOL_ENV"
echo "Compact config: $SCHOOL_ENV"
echo "Generated credentials: $INSTALLER_DIR/install-credentials.txt"
