#!/usr/bin/env sh
set -eu

# SmartSchool Ubuntu all-in-one installer (6-repo consolidated ecosystem).
# Fresh server usage:
#   curl -fsSL https://raw.githubusercontent.com/Jejechris/smartschool-installer-/main/installer/ubuntu-all-in-one.sh | sudo sh
# Or for 2-server split (32 GB Server 1 = cbt-db, 16 GB Server 2 = lms-profile):
#   sudo DEPLOY_PROFILE=cbt-db sh ubuntu-all-in-one.sh
#   sudo DEPLOY_PROFILE=lms-profile sh ubuntu-all-in-one.sh

INSTALL_ROOT="${INSTALL_ROOT:-/opt/smartschool}"
BRANCH="${BRANCH:-main}"
INSTALLER_REPO="${INSTALLER_REPO:-https://github.com/Jejechris/smartschool-installer-.git}"
SMARTPROFILE_REPO="${SMARTPROFILE_REPO:-https://github.com/Jejechris/SmartProfile.git}"
SMARTASSESSMENT_REPO="${SMARTASSESSMENT_REPO:-https://github.com/Jejechris/smartassestment.git}"
SMARTEXAM_REPO="${SMARTEXAM_REPO:-https://github.com/Jejechris/smartexam.git}"
SMARTCHAT_REPO="${SMARTCHAT_REPO:-https://github.com/Jejechris/smartchat.git}"
SMARTTRINITY_REPO="${SMARTTRINITY_REPO:-https://github.com/Jejechris/SmartAttendance.git}"
LOW_RESOURCE="${LOW_RESOURCE:-auto}"
DEPLOY_PROFILE="${DEPLOY_PROFILE:-}"
AUTO_SELF_SIGNED_TLS="${AUTO_SELF_SIGNED_TLS:-1}"
NON_INTERACTIVE="${NON_INTERACTIVE:-0}"
MIN_CPU_CORES="${MIN_CPU_CORES:-4}"
MIN_RAM_GB="${MIN_RAM_GB:-8}"
MIN_DISK_FREE_GB="${MIN_DISK_FREE_GB:-80}"
RECOMMENDED_RAM_GB="${RECOMMENDED_RAM_GB:-16}"
RECOMMENDED_DISK_FREE_GB="${RECOMMENDED_DISK_FREE_GB:-150}"

if [ "$(id -u)" -ne 0 ]; then
  echo "Run this script as root, for example: curl -fsSL <url> | sudo sh" >&2
  exit 1
fi

banner() {
  cat <<'EOF'

  ____                       _   ____       _                 _
 / ___| _ __ ___   __ _ _ __| |_/ ___|  ___| |__   ___   ___ | |
 \___ \| '_ ` _ \ / _` | '__| __\___ \ / __| '_ \ / _ \ / _ \| |
  ___) | | | | | | (_| | |  | |_ ___) | (__| | | | (_) | (_) | |
 |____/|_| |_| |_|\__,_|_|   \__|____/ \___|_| |_|\___/ \___/|_|

 SmartHub + SmartAssessment + SmartExam + SmartChat + SmartTrinity
 On-premise installer for Ubuntu school servers (1-Server & 2-Server Split)

EOF
}

info() {
  printf '\n[SmartSchool] %s\n' "$1"
}

check_server_profile() {
  info "Checking server profile before installation..."

  os_name="unknown"
  if [ -r /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    os_name="${PRETTY_NAME:-${NAME:-unknown}}"
  fi

  cpu_cores="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)"
  ram_kb="$(awk '/MemTotal/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)"
  ram_gb="$(awk -v kb="$ram_kb" 'BEGIN { printf "%.1f", kb/1024/1024 }')"
  disk_free_kb="$(df -Pk "$INSTALL_ROOT" 2>/dev/null | awk 'NR==2 {print $4}')"
  if [ -z "${disk_free_kb:-}" ]; then
    disk_free_kb="$(df -Pk / 2>/dev/null | awk 'NR==2 {print $4}')"
  fi
  disk_free_gb="$(awk -v kb="${disk_free_kb:-0}" 'BEGIN { printf "%.1f", kb/1024/1024 }')"
  disk_type="unknown"
  root_device="$(df -P "$INSTALL_ROOT" 2>/dev/null | awk 'NR==2 {print $1}' | sed 's/[0-9]*$//' | sed 's|/dev/||')"
  if [ -n "$root_device" ] && [ -r "/sys/block/$root_device/queue/rotational" ]; then
    if [ "$(cat "/sys/block/$root_device/queue/rotational")" = "0" ]; then
      disk_type="ssd/nvme"
    else
      disk_type="hdd"
    fi
  fi

  fail=0
  warn=0

  printf '\nServer readiness\n'
  printf '----------------\n'
  printf 'OS:             %s\n' "$os_name"
  case "$os_name" in
    *Ubuntu*) printf 'OS check:       OK\n' ;;
    *) printf 'OS check:       WARN - installer is tuned for Ubuntu Server\n'; warn=1 ;;
  esac

  printf 'CPU cores:      %s\n' "$cpu_cores"
  if [ "$cpu_cores" -lt "$MIN_CPU_CORES" ]; then
    printf 'CPU check:      FAIL - minimum is %s cores\n' "$MIN_CPU_CORES"
    fail=1
  else
    printf 'CPU check:      OK\n'
  fi

  printf 'RAM:            %s GB\n' "$ram_gb"
  if awk -v actual="$ram_gb" -v min="$MIN_RAM_GB" 'BEGIN { exit !(actual < min) }'; then
    printf 'RAM check:      FAIL - minimum is %s GB\n' "$MIN_RAM_GB"
    fail=1
  elif awk -v actual="$ram_gb" -v rec="$RECOMMENDED_RAM_GB" 'BEGIN { exit !(actual < rec) }'; then
    printf 'RAM check:      WARN - recommended is %s GB, low-resource mode will be used\n' "$RECOMMENDED_RAM_GB"
    warn=1
  else
    printf 'RAM check:      OK\n'
  fi

  printf 'Free disk:      %s GB\n' "$disk_free_gb"
  if awk -v actual="$disk_free_gb" -v min="$MIN_DISK_FREE_GB" 'BEGIN { exit !(actual < min) }'; then
    printf 'Disk check:     FAIL - minimum free disk is %s GB\n' "$MIN_DISK_FREE_GB"
    fail=1
  elif awk -v actual="$disk_free_gb" -v rec="$RECOMMENDED_DISK_FREE_GB" 'BEGIN { exit !(actual < rec) }'; then
    printf 'Disk check:     WARN - recommended free disk is %s GB for uploads/backups\n' "$RECOMMENDED_DISK_FREE_GB"
    warn=1
  else
    printf 'Disk check:     OK\n'
  fi

  printf 'Disk type:      %s\n' "$disk_type"
  if [ "$disk_type" = "hdd" ]; then
    printf 'Storage check:  WARN - SSD/NVMe is strongly recommended\n'
    warn=1
  elif [ "$disk_type" = "ssd/nvme" ]; then
    printf 'Storage check:  OK\n'
  else
    printf 'Storage check:  WARN - could not detect SSD/HDD type\n'
    warn=1
  fi

  if [ "$fail" -eq 1 ]; then
    printf '\nResult: NOT READY\n'
    printf 'This server does not meet the minimum profile.\n'
    printf 'Minimum: %s CPU cores, %s GB RAM, %s GB free disk.\n' "$MIN_CPU_CORES" "$MIN_RAM_GB" "$MIN_DISK_FREE_GB"
    exit 1
  fi

  if [ "$warn" -eq 1 ]; then
    printf '\nResult: READY WITH WARNINGS\n'
  else
    printf '\nResult: READY\n'
  fi

  if [ "${LOW_RESOURCE:-auto}" = "auto" ]; then
    if awk -v ram="$ram_gb" 'BEGIN { exit !(ram >= 16) }' && [ "$cpu_cores" -ge 6 ]; then
      LOW_RESOURCE=0
    else
      LOW_RESOURCE=1
    fi
    export LOW_RESOURCE
    printf 'Resource mode:  %s\n' "$(if [ "$LOW_RESOURCE" = "1" ]; then printf low-resource; else printf standard; fi)"
  fi
}

prompt() {
  label="$1"
  default="$2"
  if [ "$NON_INTERACTIVE" = "1" ]; then
    printf '%s' "$default"
    return
  fi
  printf "%s [%s]: " "$label" "$default" >&2
  read -r value || value=""
  if [ -z "$value" ]; then
    printf '%s' "$default"
  else
    printf '%s' "$value"
  fi
}

secret_hex() {
  openssl rand -hex 32
}

laravel_key() {
  printf 'base64:%s' "$(openssl rand -base64 32)"
}

ensure_packages() {
  export DEBIAN_FRONTEND=noninteractive
  apt-get update
  apt-get install -y ca-certificates curl git openssl openssh-client
  if ! command -v docker >/dev/null 2>&1; then
    echo "Installing Docker Engine from Ubuntu packages..."
    apt-get install -y docker.io docker-compose-v2
    systemctl enable --now docker
  fi
  if ! docker compose version >/dev/null 2>&1; then
    apt-get install -y docker-compose-v2
  fi
}

clone_or_update() {
  repo="$1"
  path="$2"
  branch="$3"
  key_path="${4:-}"
  if [ -d "$path/.git" ]; then
    echo "Updating $path"
    if [ -n "$key_path" ]; then
      GIT_SSH_COMMAND="ssh -i $key_path -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new" git -C "$path" fetch origin "$branch"
      GIT_SSH_COMMAND="ssh -i $key_path -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new" git -C "$path" checkout "$branch"
      GIT_SSH_COMMAND="ssh -i $key_path -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new" git -C "$path" pull --ff-only origin "$branch"
    else
      git -C "$path" fetch origin "$branch"
      git -C "$path" checkout "$branch"
      git -C "$path" pull --ff-only origin "$branch"
    fi
  else
    echo "Cloning $repo -> $path"
    if [ -n "$key_path" ]; then
      GIT_SSH_COMMAND="ssh -i $key_path -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new" git clone --branch "$branch" --single-branch "$repo" "$path"
    else
      git clone --branch "$branch" --single-branch "$repo" "$path"
    fi
  fi
}

is_ssh_repo() {
  case "$1" in
    git@github.com:*|ssh://git@github.com/*) return 0 ;;
    *) return 1 ;;
  esac
}

deploy_key_path_for() {
  printf '%s/.ssh/%s_deploy_key' "$INSTALL_ROOT" "$1"
}

prepare_deploy_key() {
  label="$1"
  repo="$2"
  key_path="$(deploy_key_path_for "$label")"
  if ! is_ssh_repo "$repo"; then
    printf '%s' ""
    return
  fi
  mkdir -p "$(dirname "$key_path")"
  chmod 700 "$(dirname "$key_path")"
  if [ ! -f "$key_path" ]; then
    ssh-keygen -t ed25519 -N "" -C "smartschool-$label-readonly" -f "$key_path" >/dev/null
  fi
  chmod 600 "$key_path"
  printf '\nDeploy key untuk %s:\n\n' "$label"
  cat "$key_path.pub"
  printf '\n\nTambahkan public key di GitHub repo %s: Settings -> Deploy keys -> Add deploy key -> Allow write access JANGAN dicentang.\n' "$repo"
  printf 'Jika sudah ditambahkan, tekan Enter untuk lanjut clone %s...' "$label"
  read -r _confirm || true
  printf '%s' "$key_path"
}

copy_example() {
  src="$1"
  dst="$2"
  if [ ! -f "$dst" ]; then
    cp "$src" "$dst"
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
  if grep -q "^${key}=" "$path"; then
    sed -i "s|^${key}=.*|${key}=${escaped}|" "$path"
  else
    printf '\n%s=%s\n' "$key" "$value" >> "$path"
  fi
}

detect_lan_ip() {
  ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") {print $(i+1); exit}}' || hostname -I 2>/dev/null | awk '{print $1}' || echo "127.0.0.1"
}

banner
info "Installer 6-Repo SmartSchool (1-Server 'all' atau 2-Server Split 'cbt-db' + 'lms-profile')."
info "Pakai domain .school.local untuk LAN on-premise."
check_server_profile

if [ -z "$DEPLOY_PROFILE" ]; then
  DEPLOY_PROFILE="$(prompt "Deploy profile (all / cbt-db [Server 1 32GB] / lms-profile [Server 2 16GB])" "all")"
fi
case "$DEPLOY_PROFILE" in
  all|cbt-db|lms-profile) ;;
  *) echo "Invalid DEPLOY_PROFILE: $DEPLOY_PROFILE (expected all, cbt-db, or lms-profile)" >&2; exit 1 ;;
esac

detected_ip="$(detect_lan_ip)"
server_lan_ip="$(prompt "LAN IP server ini (dipakai SAN sertifikat HTTPS & /lan-setup)" "${SERVER_LAN_IP:-$detected_ip}")"
cbt_server_ip="127.0.0.1"
lms_server_ip="127.0.0.1"
db_host="postgres"
redis_host="redis"

if [ "$DEPLOY_PROFILE" = "cbt-db" ]; then
  cbt_server_ip="$server_lan_ip"
  lms_server_ip="$(prompt "LAN IP Server 2 (lms-profile 16GB)" "${LMS_SERVER_IP:-192.168.1.11}")"
elif [ "$DEPLOY_PROFILE" = "lms-profile" ]; then
  lms_server_ip="$server_lan_ip"
  cbt_server_ip="$(prompt "LAN IP Server 1 (cbt-db 32GB — PostgreSQL, Redis, Keycloak)" "${CBT_SERVER_IP:-192.168.1.10}")"
  db_host="$cbt_server_ip"
  redis_host="$cbt_server_ip"
fi

school_domain="$(prompt "School local domain" "${SCHOOL_DOMAIN:-school.local}")"
school_name="$(prompt "School name" "${SCHOOL_NAME:-SmartSchool Local}")"
school_city="$(prompt "School city" "${SCHOOL_CITY:-Kota Sekolah}")"
school_level="$(prompt "School level (SD/SMP/SMA/SMK/MA)" "${SCHOOL_LEVEL:-SMA}")"
school_curriculum="$(prompt "School curriculum (MERDEKA/K13/AUTO)" "${SCHOOL_CURRICULUM:-MERDEKA}")"
school_mapel_preset="$(prompt "School subject mapel preset (STANDARD/CUSTOM)" "${SCHOOL_MAPEL_PRESET:-STANDARD}")"
tenant_id="$(prompt "Tenant ID" "${SCHOOL_TENANT_ID:-tenant_$(printf '%s' "$school_domain" | tr '.-' '__')}")"

profile_host="${SMARTPROFILE_HOSTNAME:-smartprofile.$school_domain}"
assessment_host="${SMARTASSESSMENT_HOSTNAME:-smartassessment.$school_domain}"
exam_host="${SMARTEXAM_HOSTNAME:-smartexam.$school_domain}"
chat_host="${SMARTCHAT_HOSTNAME:-smartchat.$school_domain}"
api_chat_host="${SMARTCHAT_API_HOSTNAME:-api-chat.$school_domain}"
trinity_host="${SMARTTRINITY_HOSTNAME:-smarttrinity.$school_domain}"
minio_host="${MINIO_HOSTNAME:-minio.$school_domain}"
auth_host="${AUTH_HOSTNAME:-auth.$school_domain}"
api_host="${API_HOSTNAME:-api.$school_domain}"

admin_user="$(prompt "Keycloak admin username" "${KEYCLOAK_ADMIN_USERNAME:-admin}")"
school_admin_username="$(prompt "SmartSchool first admin username" "${SMARTSCHOOL_ADMIN_USERNAME:-admin.school}")"
school_admin_email="$(prompt "SmartSchool first admin email" "${SMARTSCHOOL_ADMIN_EMAIL:-admin@$school_domain}")"
resend_key="$(prompt "Resend API key, or leave default for later email setup" "${RESEND_API_KEY:-$(secret_hex)}")"
gemini_key="${GEMINI_API_KEY:-}"
groq_key="${GROQ_API_KEY:-}"
openai_key="${OPENAI_API_KEY:-}"
anthropic_key="${ANTHROPIC_API_KEY:-}"
sentry_dsn="${SENTRY_DSN:-}"
blob_token="${BLOB_READ_WRITE_TOKEN:-}"
prisma_connection_limit="${PRISMA_CONNECTION_LIMIT:-20}"
attempt_heartbeat_timeout_ms="${ATTEMPT_HEARTBEAT_TIMEOUT_MS:-120000}"
exam_target_concurrent_students="${EXAM_TARGET_CONCURRENT_STUDENTS:-1000}"

ensure_packages

mkdir -p "$INSTALL_ROOT"
root="$(CDPATH= cd -- "$INSTALL_ROOT" && pwd)"
installer_repo_path="$root/smartschool-installer-public"
profile_path="$root/SmartHub"
assessment_path="$root/SmartAssessment"
exam_path="$root/SmartExam"
chat_path="$root/SmartChat"
trinity_path="$root/SmartTrinity"

installer_key="$(prepare_deploy_key installer "$INSTALLER_REPO")"
profile_key="$(prepare_deploy_key smartprofile "$SMARTPROFILE_REPO")"
assessment_key="$(prepare_deploy_key smartassessment "$SMARTASSESSMENT_REPO")"
exam_key="$(prepare_deploy_key smartexam "$SMARTEXAM_REPO")"
chat_key="$(prepare_deploy_key smartchat "$SMARTCHAT_REPO")"
trinity_key="$(prepare_deploy_key smarttrinity "$SMARTTRINITY_REPO")"

clone_or_update "$INSTALLER_REPO" "$installer_repo_path" "$BRANCH" "$installer_key"
clone_or_update "$SMARTPROFILE_REPO" "$profile_path" "$BRANCH" "$profile_key"
clone_or_update "$SMARTASSESSMENT_REPO" "$assessment_path" "$BRANCH" "$assessment_key"
clone_or_update "$SMARTEXAM_REPO" "$exam_path" "$BRANCH" "$exam_key"
clone_or_update "$SMARTCHAT_REPO" "$chat_path" "$BRANCH" "$chat_key"
clone_or_update "$SMARTTRINITY_REPO" "$trinity_path" "$BRANCH" "$trinity_key"

installer_dir="$installer_repo_path/installer"
installer_env="$installer_dir/.env"
copy_example "$installer_dir/.env.example" "$installer_env"
copy_example "$profile_path/.env.production.example" "$profile_path/.env.production" 2>/dev/null || true
copy_example "$assessment_path/.env.production.example" "$assessment_path/.env.production" 2>/dev/null || true
copy_example "$exam_path/.env.production.example" "$exam_path/.env.production" 2>/dev/null || true

edge_conf="../deploy/nginx/edge-tls.conf"
if [ "$DEPLOY_PROFILE" = "cbt-db" ]; then
  edge_conf="../deploy/nginx/edge-cbt-tls.conf"
elif [ "$DEPLOY_PROFILE" = "lms-profile" ]; then
  edge_conf="../deploy/nginx/edge-lms-tls.conf"
fi

set_env "$installer_env" "COMPOSE_PROJECT_NAME" "smartschool"
set_env "$installer_env" "COMPOSE_PROFILE" "$DEPLOY_PROFILE"
set_env "$installer_env" "DB_HOST" "$db_host"
set_env "$installer_env" "REDIS_HOST" "$redis_host"
set_env "$installer_env" "CBT_SERVER_IP" "$cbt_server_ip"
set_env "$installer_env" "LMS_SERVER_IP" "$lms_server_ip"
set_env "$installer_env" "SMARTPROFILE_PATH" "$profile_path"
set_env "$installer_env" "SMARTASSESSMENT_PATH" "$assessment_path"
set_env "$installer_env" "SMARTEXAM_PATH" "$exam_path"
set_env "$installer_env" "SMARTCHAT_PATH" "$chat_path"
set_env "$installer_env" "SMARTTRINITY_PATH" "$trinity_path"
set_env "$installer_env" "PUBLIC_SCHEME" "https"
set_env "$installer_env" "EDGE_CONF" "$edge_conf"
set_env "$installer_env" "SCHOOL_TENANT_ID" "$tenant_id"
set_env "$installer_env" "SCHOOL_NAME" "$school_name"
set_env "$installer_env" "SCHOOL_CITY" "$school_city"
set_env "$installer_env" "SCHOOL_LEVEL" "$school_level"
set_env "$installer_env" "SCHOOL_CURRICULUM" "$school_curriculum"
set_env "$installer_env" "SCHOOL_MAPEL_PRESET" "$school_mapel_preset"
set_env "$installer_env" "SMARTPROFILE_HOSTNAME" "$profile_host"
set_env "$installer_env" "SMARTASSESSMENT_HOSTNAME" "$assessment_host"
set_env "$installer_env" "SMARTEXAM_HOSTNAME" "$exam_host"
set_env "$installer_env" "SMARTCHAT_HOSTNAME" "$chat_host"
set_env "$installer_env" "SMARTCHAT_API_HOSTNAME" "$api_chat_host"
set_env "$installer_env" "SMARTTRINITY_HOSTNAME" "$trinity_host"
set_env "$installer_env" "MINIO_HOSTNAME" "$minio_host"
set_env "$installer_env" "AUTH_HOSTNAME" "$auth_host"
set_env "$installer_env" "API_HOSTNAME" "$api_host"
set_env "$installer_env" "KEYCLOAK_ADMIN_USERNAME" "$admin_user"
set_env "$installer_env" "SMARTSCHOOL_ADMIN_USERNAME" "$school_admin_username"
set_env "$installer_env" "SMARTSCHOOL_ADMIN_EMAIL" "$school_admin_email"
set_env "$installer_env" "RESEND_API_KEY" "$resend_key"

cat > "$installer_dir/school.env" <<EOF
SCHOOL_DOMAIN=$school_domain
SCHOOL_NAME="$school_name"
SCHOOL_CITY="$school_city"
SCHOOL_LEVEL=$school_level
SCHOOL_CURRICULUM=$school_curriculum
SCHOOL_MAPEL_PRESET=$school_mapel_preset
SCHOOL_TENANT_ID=$tenant_id
SMARTSCHOOL_ADMIN_USERNAME=$school_admin_username
SMARTSCHOOL_ADMIN_EMAIL=$school_admin_email
BRANCH=$BRANCH
SMARTPROFILE_REPO=$SMARTPROFILE_REPO
SMARTASSESSMENT_REPO=$SMARTASSESSMENT_REPO
SMARTEXAM_REPO=$SMARTEXAM_REPO
SMARTCHAT_REPO=$SMARTCHAT_REPO
SMARTTRINITY_REPO=$SMARTTRINITY_REPO
PUBLIC_SCHEME=https
DB_HOST=$db_host
REDIS_HOST=$redis_host
CBT_SERVER_IP=$cbt_server_ip
LMS_SERVER_IP=$lms_server_ip
RESEND_API_KEY=$resend_key
RESOURCE_PROFILE=$(if [ "$LOW_RESOURCE" = "1" ]; then printf low; else printf standard; fi)
GEMINI_API_KEY=$gemini_key
GROQ_API_KEY=$groq_key
OPENAI_API_KEY=$openai_key
ANTHROPIC_API_KEY=$anthropic_key
SENTRY_DSN=$sentry_dsn
BLOB_READ_WRITE_TOKEN=$blob_token
PRISMA_CONNECTION_LIMIT=$prisma_connection_limit
ATTEMPT_HEARTBEAT_TIMEOUT_MS=$attempt_heartbeat_timeout_ms
EXAM_TARGET_CONCURRENT_STUDENTS=$exam_target_concurrent_students
EOF

SMARTPROFILE_PATH="$profile_path" \
SMARTASSESSMENT_PATH="$assessment_path" \
SMARTEXAM_PATH="$exam_path" \
SMARTCHAT_PATH="$chat_path" \
SMARTTRINITY_PATH="$trinity_path" \
DB_HOST="$db_host" \
REDIS_HOST="$redis_host" \
CBT_SERVER_IP="$cbt_server_ip" \
LMS_SERVER_IP="$lms_server_ip" \
sh "$installer_dir/scripts/render-env.sh" "$installer_dir/school.env"

if [ "$AUTO_SELF_SIGNED_TLS" = "1" ]; then
  if [ ! -f "$installer_dir/certs/smartschool.crt" ] || [ ! -f "$installer_dir/certs/smartschool.key" ]; then
    sh "$installer_dir/scripts/setup-local-ca.sh" --lan-ip "$server_lan_ip"
  fi
fi

cd "$installer_dir"
compose_files="-f compose.yaml"
if [ "$DEPLOY_PROFILE" = "cbt-db" ]; then
  compose_files="$compose_files -f compose.split-cbt.yaml"
elif [ "$DEPLOY_PROFILE" = "lms-profile" ]; then
  compose_files="$compose_files -f compose.split-lms.yaml"
elif [ "$LOW_RESOURCE" = "1" ]; then
  compose_files="$compose_files -f compose.low-resource.yaml"
fi
compose_files="$compose_files -f compose.tls.yaml"

cat <<EOF

SmartSchool install plan
------------------------
Deploy profile:    $DEPLOY_PROFILE
Install root:      $root
Server LAN IP:     $server_lan_ip
DB/Redis Host:     $db_host / $redis_host
Low resource mode: $LOW_RESOURCE
LAN CA Setup URL:  http://$server_lan_ip/lan-setup

Starting Docker Compose stack (--profile $DEPLOY_PROFILE)...
EOF

# shellcheck disable=SC2086
docker compose $compose_files --profile "$DEPLOY_PROFILE" up -d --build

if [ "$DEPLOY_PROFILE" = "all" ] || [ "$DEPLOY_PROFILE" = "lms-profile" ]; then
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan migrate --force
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan db:seed --force || true
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan storage:link || true
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan optimize
fi

# shellcheck disable=SC2086
docker compose $compose_files --profile "$DEPLOY_PROFILE" ps

cat > "$installer_dir/install-summary.txt" <<EOF
SmartSchool install complete (Profile: $DEPLOY_PROFILE)
=======================================================

SmartHub:        https://$profile_host
SmartAssessment: https://$assessment_host
SmartExam:       https://$exam_host
SmartChat:       https://$chat_host (WS: wss://$api_chat_host)
SmartTrinity:    https://$trinity_host
Keycloak SSO:    https://$auth_host
LAN CA Setup:    http://$server_lan_ip/lan-setup

Install root:    $root
Installer dir:   $installer_dir
Credentials:     $installer_dir/install-credentials.txt
Compact config:  $installer_dir/school.env

Next steps:
1. Arahkan DNS lokal/MikroTik untuk *.$school_domain ke IP server sesuai peran.
2. Untuk 2-Server Split: salin POSTGRES_PASSWORD, *_DB_PASSWORD, REDIS/Keycloak/Webhook secrets & installer/certs/* dari Server 1 (cbt-db) ke Server 2 (lms-profile) sebelum menyalakan lms-profile.
3. Dari HP siswa/guru, buka http://$server_lan_ip/lan-setup untuk pasang Root CA lokal sekali saja.
4. Login SmartHub -> Control Center -> klik "Test Ecosystem Mesh (Ping HMAC)" & "Sync Roster 4 App".
EOF

printf '\n'
cat "$installer_dir/install-summary.txt"
