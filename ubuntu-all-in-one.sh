#!/usr/bin/env sh
set -eu

# SmartSchool Ubuntu all-in-one installer.
# Fresh server usage:
#   curl -fsSL https://raw.githubusercontent.com/Jejechris/SmartProfile/main/installer/ubuntu-all-in-one.sh | sudo sh

INSTALL_ROOT="${INSTALL_ROOT:-/opt/smartschool}"
BRANCH="${BRANCH:-main}"
SMARTPROFILE_REPO="${SMARTPROFILE_REPO:-https://github.com/Jejechris/SmartProfile.git}"
SMARTASSESSMENT_REPO="${SMARTASSESSMENT_REPO:-https://github.com/Jejechris/smartassestment.git}"
SMARTEXAM_REPO="${SMARTEXAM_REPO:-https://github.com/Jejechris/smartexam.git}"
SMARTCHAT_REPO="${SMARTCHAT_REPO:-https://github.com/Jejechris/smartchat.git}"
LOW_RESOURCE="${LOW_RESOURCE:-auto}"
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

 SmartProfile + SmartAssessment + SmartExam
 On-premise installer for Ubuntu school servers

===================================================
   SMARTSCHOOL DEPLOYMENT WIZARD (ON-PREMISE LAN)
===================================================
EOF
}

info() {
  printf '\n[SmartSchool] %s\n' "$1"
}

check_server_profile() {
  info "Checking server profile before installation..."

  os_name="unknown"
  os_version="unknown"
  if [ -r /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    os_name="${PRETTY_NAME:-${NAME:-unknown}}"
    os_version="${VERSION_ID:-unknown}"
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
    printf 'This server does not meet the minimum profile for the 3-app stack.\n'
    printf 'Minimum: %s CPU cores, %s GB RAM, %s GB free disk.\n' "$MIN_CPU_CORES" "$MIN_RAM_GB" "$MIN_DISK_FREE_GB"
    exit 1
  fi

  if [ "$warn" -eq 1 ]; then
    printf '\nResult: READY WITH WARNINGS\n'
    printf 'Install can continue, but monitor RAM/disk after go-live.\n'
  else
    printf '\nResult: READY\n'
  fi

  if [ "${LOW_RESOURCE:-auto}" = "auto" ]; then
    if [ -f "$INSTALLER_DIR/.resource-mode" ]; then
      decided_mode="$(cat "$INSTALLER_DIR/.resource-mode" 2>/dev/null || echo "standard")"
      if [ "$decided_mode" = "low" ]; then
        LOW_RESOURCE=1
        printf 'Resource mode:  low-resource (DITETAPKAN PREFLIGHT CHECK)\n'
      else
        LOW_RESOURCE=0
        printf 'Resource mode:  standard\n'
      fi
    else
      LOW_RESOURCE=1
      printf 'Resource mode:  low-resource\n'
    fi
    export LOW_RESOURCE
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

parse_json() {
  key="$1"
  json="$2"
  python3 -c "import json, sys; d=json.loads(sys.argv[1]); print(d.get(sys.argv[2], ''))" "$json" "$key" 2>/dev/null || \
  node -e "const d=JSON.parse(process.argv[1]); console.log(d[process.argv[2]] || '');" "$json" "$key" 2>/dev/null || \
  echo "$json" | grep -o "\"$key\":\"[^\"]*\"" | head -n 1 | cut -d'"' -f4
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

make_self_signed_cert() {
  cert_dir="$1"
  profile_host="$2"
  assessment_host="$3"
  exam_host="$4"
  auth_host="$5"
  api_host="$6"
  chat_host="$7"
  api_chat_host="$8"
  minio_host="$9"
  mkdir -p "$cert_dir"
  if [ -f "$cert_dir/smartschool.crt" ] && [ -f "$cert_dir/smartschool.key" ]; then
    return
  fi
  echo "Creating temporary self-signed TLS certificate in $cert_dir"
  openssl req -x509 -nodes -newkey rsa:2048 -days 825 \
    -keyout "$cert_dir/smartschool.key" \
    -out "$cert_dir/smartschool.crt" \
    -subj "/CN=$profile_host" \
    -addext "subjectAltName=DNS:$profile_host,DNS:$assessment_host,DNS:$exam_host,DNS:$auth_host,DNS:$api_host,DNS:$chat_host,DNS:$api_chat_host,DNS:$minio_host"
}

# ─── ROLLBACK & CLEANUP HANDLER (KATEGORI 7) ──────────────────────────────────
if [ "${1:-}" = "--clean" ] || [ "${1:-}" = "--rollback" ]; then
  info "Menjalankan pembersihan aman kontainer setengah-jadi..."
  info "Catatan: Volume data database & storage DITETAPKAN UTUH DAN AMAN."
  if [ -f "$INSTALL_ROOT/installer/compose.yaml" ]; then
    (cd "$INSTALL_ROOT/installer" && docker compose down --remove-orphans) || true
  elif [ -f "./installer/compose.yaml" ]; then
    (cd ./installer && docker compose down --remove-orphans) || true
  fi
  success "Pembersihan selesai! Anda dapat menjalankan ulang installer sekarang."
  exit 0
fi

# ─── RUN WIZARD ──────────────────────────────────────────────────────────────

banner
info "This installer will prepare Docker, clone all repositories, and boot up your stack."
check_server_profile

printf '\nPilih Mode Pemasangan Server Ini:\n'
printf '1) TUNGGAL (All-in-One) - CBT, LMS, Dashboard & DB di 1 server ini.\n'
printf '2) SERVER A (CBT & Database Server) - Server CBT Utama & Database Pusat.\n'
printf '3) SERVER B (LMS & Profile Server) - Hanya LMS & Dashboard (terhubung ke Server A).\n'
printf '4) KUSTOM (Pilih Mandiri) - Pilih spesifik aplikasi/layanan yang ingin diaktifkan.\n'
deploy_choice="$(prompt "Pilihan Mode [1-4]" "1")"

DEPLOY_MODE="1"
if [ "$deploy_choice" = "2" ]; then
  DEPLOY_MODE="2"
elif [ "$deploy_choice" = "3" ]; then
  DEPLOY_MODE="3"
elif [ "$deploy_choice" = "4" ]; then
  DEPLOY_MODE="4"
fi

# Inisialisasi variabel kosong
school_domain=""
school_name=""
school_city=""
school_level=""
school_curriculum=""
school_mapel_preset=""
tenant_id=""
profile_host=""
assessment_host=""
exam_host=""
chat_host=""
api_chat_host=""
minio_host=""
auth_host=""
api_host=""
admin_user=""
school_admin_username=""
school_admin_email=""
resend_key=""
db_host=""
postgres_password=""
smartprofile_db_password=""
smartassessment_db_password=""
smartexam_db_password=""
keycloak_db_password=""
keycloak_admin_password=""
school_admin_password=""
smartassessment_client_secret=""
smartexam_nextauth_secret=""
smartexam_cron_secret=""
smartexam_backup_key=""
smartassessment_app_key=""
shared_webhook_secret=""
backup_encryption_password=""
backup_offsite_command=""

if [ "$DEPLOY_MODE" = "3" ]; then
  # Mode LMS client (Server B) - Meminta token koneksi dari Server A
  info "Menghubungkan ke Server A (Database/CBT)..."

  # 1. Coba deteksi token otomatis dari file lokal terlebih dahulu
  auto_token=""
  for token_file in "./token.txt" "/tmp/token.txt" "./install-summary.txt" "/tmp/install-summary.txt" "/opt/smartschool/token.txt"; do
    if [ -f "$token_file" ]; then
      if grep -q "TOKEN KONEKSI MULTI-SERVER" "$token_file" 2>/dev/null; then
        candidate_token="$(grep -E '^[A-Za-z0-9+/=]{100,}' "$token_file" | tr -d '[:space:]\r\n' | head -n 1)"
      else
        candidate_token="$(cat "$token_file" | tr -d '[:space:]\r\n')"
      fi
      
      decoded_test="$(printf '%s' "$candidate_token" | base64 -d 2>/dev/null || echo "")"
      if [ -n "$decoded_test" ] && printf '%s' "$decoded_test" | grep -q "school_domain" 2>/dev/null; then
        auto_token="$candidate_token"
        info "Token koneksi terdeteksi otomatis dari file lokal: $token_file"
        break
      fi
    fi
  done

  connection_token=""
  decoded_json=""

  # 2. Ambil token via Jaringan lokal (Server A) atau minta input manual dengan loop validasi
  while true; do
    if [ -n "$auto_token" ]; then
      connection_token="$auto_token"
      auto_token="" # Reset agar jika validasi gagal, user diprompt manual
    else
      use_auto="$(prompt "Apakah Anda ingin mengambil token koneksi secara otomatis dari jaringan Server A? (y/n)" "y")"
      if [ "$use_auto" = "y" ] || [ "$use_auto" = "Y" ]; then
        server_a_ip="$(prompt "Masukkan IP Address Server A" "")"
        if [ -n "$server_a_ip" ]; then
          info "Mencoba mengunduh token dari http://$server_a_ip:8080/token ..."
          connection_token="$(curl -sf --connect-timeout 10 "http://$server_a_ip:8080/token" || echo "")"
          if [ -n "$connection_token" ]; then
            info "Token berhasil diunduh dari Server A secara otomatis!"
          else
            echo "Error: Gagal mengunduh token. Pastikan IP Server A benar dan port 8080 tidak terblokir firewall." >&2
          fi
        fi
      fi
      
      if [ -z "$connection_token" ]; then
        printf '\nTempelkan (Paste) CONNECTION HANDSHAKE TOKEN dari Server A:\n'
        printf '(Atau ketik "kembali" untuk keluar)\n'
        printf 'Token: '
        read -r connection_token
        if [ "$connection_token" = "kembali" ]; then
          echo "Instalasi dibatalkan." >&2
          exit 1
        fi
      fi
    fi

    # Bersihkan whitespace, newlines, dan carriage returns (\r) akibat copy-paste terminal
    connection_token="$(printf '%s' "$connection_token" | tr -d '[:space:]\r\n')"

    if [ -z "$connection_token" ]; then
      continue
    fi

    decoded_json="$(printf '%s' "$connection_token" | base64 -d 2>/dev/null || echo "")"
    
    if [ -n "$decoded_json" ] && printf '%s' "$decoded_json" | grep -q "school_domain" 2>/dev/null; then
      break
    else
      echo "Error: Token Koneksi tidak valid atau ada typo. Silakan coba lagi." >&2
      connection_token=""
    fi
  done

  # Extract data dari token
  school_domain="$(parse_json school_domain "$decoded_json")"
  school_name="$(parse_json school_name "$decoded_json")"
  school_city="$(parse_json school_city "$decoded_json")"
  school_level="$(parse_json school_level "$decoded_json")"
  tenant_id="$(parse_json tenant_id "$decoded_json")"
  profile_host="$(parse_json profile_host "$decoded_json")"
  assessment_host="$(parse_json assessment_host "$decoded_json")"
  exam_host="$(parse_json exam_host "$decoded_json")"
  auth_host="$(parse_json auth_host "$decoded_json")"
  api_host="$(parse_json api_host "$decoded_json")"
  admin_user="$(parse_json admin_user "$decoded_json")"
  school_admin_username="$(parse_json school_admin_username "$decoded_json")"
  school_admin_email="$(parse_json school_admin_email "$decoded_json")"
  resend_key="$(parse_json resend_key "$decoded_json")"
  db_host="$(parse_json db_host "$decoded_json")"
  postgres_password="$(parse_json postgres_password "$decoded_json")"
  smartprofile_db_password="$(parse_json smartprofile_db_password "$decoded_json")"
  smartassessment_db_password="$(parse_json smartassessment_db_password "$decoded_json")"
  smartexam_db_password="$(parse_json smartexam_db_password "$decoded_json")"
  keycloak_db_password="$(parse_json keycloak_db_password "$decoded_json")"
  keycloak_admin_password="$(parse_json keycloak_admin_password "$decoded_json")"
  school_admin_password="$(parse_json school_admin_password "$decoded_json")"
  smartassessment_client_secret="$(parse_json smartassessment_client_secret "$decoded_json")"
  smartexam_nextauth_secret="$(parse_json smartexam_nextauth_secret "$decoded_json")"
  smartexam_cron_secret="$(parse_json smartexam_cron_secret "$decoded_json")"
  smartexam_backup_key="$(parse_json smartexam_backup_key "$decoded_json")"
  smartassessment_app_key="$(parse_json smartassessment_app_key "$decoded_json")"
  shared_webhook_secret="$(parse_json shared_webhook_secret "$decoded_json")"
  minio_host="$(parse_json minio_host "$decoded_json")"
  minio_root_password="$(parse_json minio_root_password "$decoded_json")"
  backup_encryption_password="$(parse_json backup_encryption_password "$decoded_json")"
  backup_offsite_command="$(parse_json backup_offsite_command "$decoded_json")"

  info "Token koneksi sekolah '$school_name' berhasil dibaca!"
  
  # Cek konektivitas database ke Server A
  info "Memeriksa konektivitas jaringan ke Server A ($db_host:5432)..."
  if ! timeout 5 sh -c "cat < /dev/null > /dev/tcp/$db_host/5432" 2>/dev/null; then
    echo "Warning: Database pada Server A ($db_host:5432) tidak terdeteksi aktif/terbuka."
    echo "Pastikan Server A sudah menyala dan port 5432 terbuka di LAN."
    echo "Instalasi Server B tetap dilanjutkan."
  else
    info "Koneksi database ke Server A berhasil!"
  fi
else
  # Mode 1, 2 & 4 (Tunggal, Server A, atau Kustom) - Mengisi wizard interaktif
  
  db_choice="y"
  auth_choice="y"
  exam_choice="y"
  assessment_choice="y"
  profile_choice="y"
  chat_choice="y"
  
  if [ "$DEPLOY_MODE" = "4" ]; then
    printf '\nPilih komponen yang ingin dijalankan di server ini:\n'
    db_choice="$(prompt "Jalankan Database lokal (PostgreSQL & Redis)? (y/n)" "y")"
    auth_choice="$(prompt "Jalankan Authentication Server lokal (Keycloak)? (y/n)" "y")"
    exam_choice="$(prompt "Jalankan SmartExam (CBT)? (y/n)" "y")"
    assessment_choice="$(prompt "Jalankan SmartAssessment (LMS)? (y/n)" "y")"
    profile_choice="$(prompt "Jalankan SmartProfile (Dashboard & SSO)? (y/n)" "y")"
    chat_choice="$(prompt "Jalankan SmartChat (Chat & MinIO)? (y/n)" "y")"
  fi

  school_domain="$(prompt "School local domain" "${SCHOOL_DOMAIN:-school.local}")"
  school_name="$(prompt "School name" "${SCHOOL_NAME:-SmartSchool Local}")"
  school_city="$(prompt "School city" "${SCHOOL_CITY:-Kota Sekolah}")"
  school_level="$(prompt "School level (SD/SMP/SMA/SMK/MA)" "${SCHOOL_LEVEL:-SMA}")"
  school_curriculum="$(prompt "School curriculum (MERDEKA/K13/AUTO)" "${SCHOOL_CURRICULUM:-MERDEKA}")"
  school_mapel_preset="$(prompt "School subject mapel preset (STANDARD/CUSTOM)" "${SCHOOL_MAPEL_PRESET:-STANDARD}")"
  tenant_id="$(prompt "Tenant ID" "${SCHOOL_TENANT_ID:-tenant_$(printf '%s' "$school_domain" | tr '.-' '__')}")"
  profile_host="$(prompt "SmartProfile hostname" "${SMARTPROFILE_HOSTNAME:-smartprofile.$school_domain}")"
  assessment_host="$(prompt "SmartAssessment hostname" "${SMARTASSESSMENT_HOSTNAME:-smartassessment.$school_domain}")"
  exam_host="$(prompt "SmartExam hostname" "${SMARTEXAM_HOSTNAME:-smartexam.$school_domain}")"
  chat_host="$(prompt "SmartChat hostname" "${SMARTCHAT_HOSTNAME:-smartchat.$school_domain}")"
  api_chat_host="$(prompt "SmartChat API/WS hostname" "${SMARTCHAT_API_HOSTNAME:-api-chat.$school_domain}")"
  minio_host="$(prompt "MinIO hostname" "${MINIO_HOSTNAME:-minio.$school_domain}")"
  auth_host="$(prompt "Auth/Keycloak hostname" "${AUTH_HOSTNAME:-auth.$school_domain}")"
  api_host="$(prompt "API gateway hostname" "${API_HOSTNAME:-api.$school_domain}")"
  admin_user="$(prompt "Keycloak admin username" "${KEYCLOAK_ADMIN_USERNAME:-admin}")"
  school_admin_username="$(prompt "SmartSchool first admin username" "${SMARTSCHOOL_ADMIN_USERNAME:-admin.school}")"
  school_admin_email="$(prompt "SmartSchool first admin email" "${SMARTSCHOOL_ADMIN_EMAIL:-admin@$school_domain}")"
  resend_key="$(prompt "Resend API key, or leave default for later email setup" "${RESEND_API_KEY:-$(secret_hex)}")"

  # Helper function untuk menggunakan kembali secret lama jika installer di-run ulang (Idempotent)
  get_or_gen_secret() {
    key="$1"
    gen_type="${2:-hex}"
    existing=""
    for target_env in "$INSTALL_ROOT/SmartProfile/installer/.env" "./installer/.env" "./.env"; do
      if [ -f "$target_env" ]; then
        existing="$(grep "^$key=" "$target_env" 2>/dev/null | tail -n 1 | cut -d= -f2- || true)"
        [ -n "$existing" ] && break
      fi
    done
    if [ -n "$existing" ] && ! printf '%s' "$existing" | grep -Eiq 'change_me|replace_with|re_replace_me|^$'; then
      printf '%s' "$existing"
    elif [ "$gen_type" = "laravel" ]; then
      laravel_key
    else
      secret_hex
    fi
  }

  # Generate rahasia secara otomatis (Reuse jika .env sudah ada)
  shared_webhook_secret="$(get_or_gen_secret SMARTSCHOOL_WEBHOOK_SECRET)"
  smartprofile_db_password="$(get_or_gen_secret SMARTPROFILE_DB_PASSWORD)"
  smartassessment_db_password="$(get_or_gen_secret SMARTASSESSMENT_DB_PASSWORD)"
  smartexam_db_password="$(get_or_gen_secret SMARTEXAM_DB_PASSWORD)"
  smartchat_db_password="$(get_or_gen_secret SMARTCHAT_DB_PASSWORD)"
  keycloak_db_password="$(get_or_gen_secret KEYCLOAK_DB_PASSWORD)"
  postgres_password="$(get_or_gen_secret POSTGRES_PASSWORD)"
  keycloak_admin_password="$(get_or_gen_secret KEYCLOAK_ADMIN_PASSWORD)"
  school_admin_password="$(get_or_gen_secret SMARTSCHOOL_ADMIN_PASSWORD)"
  smartassessment_client_secret="$(get_or_gen_secret KEYCLOAK_SMARTASSESSMENT_CLIENT_SECRET)"
  smartexam_nextauth_secret="$(get_or_gen_secret SMARTEXAM_NEXTAUTH_SECRET)"
  smartexam_cron_secret="$(get_or_gen_secret SMARTEXAM_CRON_SECRET)"
  smartexam_backup_key="$(get_or_gen_secret SMARTEXAM_BACKUP_ENCRYPTION_KEY)"
  smartassessment_app_key="$(get_or_gen_secret SMARTASSESSMENT_APP_KEY laravel)"
  minio_root_password="$(get_or_gen_secret MINIO_ROOT_PASSWORD)"
  db_host="postgres"
  backup_encryption_password="$(get_or_gen_secret BACKUP_ENCRYPTION_PASSWORD)"
  backup_offsite_command=""
fi

gemini_key="${GEMINI_API_KEY:-}"
groq_key="${GROQ_API_KEY:-}"
openai_key="${OPENAI_API_KEY:-}"
anthropic_key="${ANTHROPIC_API_KEY:-}"
sentry_dsn="${SENTRY_DSN:-}"
blob_token="${BLOB_READ_WRITE_TOKEN:-}"
prisma_connection_limit="${PRISMA_CONNECTION_LIMIT:-80}"
attempt_heartbeat_timeout_ms="${ATTEMPT_HEARTBEAT_TIMEOUT_MS:-120000}"
exam_target_concurrent_students="${EXAM_TARGET_CONCURRENT_STUDENTS:-1000}"
auth_login_rate_limit_window_ms="${AUTH_LOGIN_RATE_LIMIT_WINDOW_MS:-60000}"
auth_login_rate_limit_identifier="${AUTH_LOGIN_RATE_LIMIT_IDENTIFIER_PER_WINDOW:-8}"
auth_login_rate_limit_ip="${AUTH_LOGIN_RATE_LIMIT_IP_PER_WINDOW:-120}"
auth_login_cooldown_window_ms="${AUTH_LOGIN_COOLDOWN_WINDOW_MS:-900000}"
auth_login_cooldown_identifier="${AUTH_LOGIN_COOLDOWN_IDENTIFIER_PER_WINDOW:-20}"
auth_login_cooldown_ip="${AUTH_LOGIN_COOLDOWN_IP_PER_WINDOW:-300}"
question_image_proxy_enabled="${NEXT_PUBLIC_QUESTION_IMAGE_PROXY_ENABLED:-1}"
question_image_proxy_allowed_hosts="${QUESTION_IMAGE_PROXY_ALLOWED_HOSTS:-}"
question_image_proxy_timeout_ms="${QUESTION_IMAGE_PROXY_TIMEOUT_MS:-8000}"
question_image_proxy_max_bytes="${QUESTION_IMAGE_PROXY_MAX_BYTES:-5242880}"
question_image_proxy_cache_max_age="${QUESTION_IMAGE_PROXY_CACHE_MAX_AGE_SECONDS:-3600}"
question_image_proxy_cache_swr="${QUESTION_IMAGE_PROXY_CACHE_SWR_SECONDS:-86400}"
hybrid_observability_site_id="${HYBRID_OBSERVABILITY_SITE_ID:-}"
hybrid_observability_push_url="${HYBRID_OBSERVABILITY_PUSH_URL:-}"
hybrid_observability_push_token="${HYBRID_OBSERVABILITY_PUSH_TOKEN:-}"
hybrid_observability_push_timeout_ms="${HYBRID_OBSERVABILITY_PUSH_TIMEOUT_MS:-5000}"

ensure_packages

mkdir -p "$INSTALL_ROOT"
root="$(CDPATH= cd -- "$INSTALL_ROOT" && pwd)"
profile_path="$root/SmartProfile"
assessment_path="$root/smartassestment"
exam_path="$root/smartexam"
chat_path="$root/SmartChat"

profile_key="$(prepare_deploy_key smartprofile "$SMARTPROFILE_REPO")"
assessment_key="$(prepare_deploy_key smartassessment "$SMARTASSESSMENT_REPO")"
exam_key="$(prepare_deploy_key smartexam "$SMARTEXAM_REPO")"
chat_key="$(prepare_deploy_key smartchat "$SMARTCHAT_REPO")"

clone_or_update "$SMARTPROFILE_REPO" "$profile_path" "$BRANCH" "$profile_key"
clone_or_update "$SMARTASSESSMENT_REPO" "$assessment_path" "$BRANCH" "$assessment_key"
clone_or_update "$SMARTEXAM_REPO" "$exam_path" "$BRANCH" "$exam_key"
clone_or_update "$SMARTCHAT_REPO" "$chat_path" "$BRANCH" "$chat_key"

installer_dir="$profile_path/installer"
installer_env="$installer_dir/.env"
copy_example "$installer_dir/.env.example" "$installer_env"
copy_example "$profile_path/.env.production.example" "$profile_path/.env.production"
copy_example "$assessment_path/.env.production.example" "$assessment_path/.env.production"
copy_example "$exam_path/.env.production.example" "$exam_path/.env.production"

# Tulis environment pusat
set_env "$installer_env" "POSTGRES_PASSWORD" "$postgres_password"
set_env "$installer_env" "SMARTPROFILE_DB_PASSWORD" "$smartprofile_db_password"
set_env "$installer_env" "SMARTASSESSMENT_DB_PASSWORD" "$smartassessment_db_password"
set_env "$installer_env" "SMARTEXAM_DB_PASSWORD" "$smartexam_db_password"
set_env "$installer_env" "SMARTCHAT_DB_PASSWORD" "$smartchat_db_password"
set_env "$installer_env" "KEYCLOAK_DB_PASSWORD" "$keycloak_db_password"
set_env "$installer_env" "COMPOSE_PROJECT_NAME" "smartschool"
set_env "$installer_env" "SMARTASSESSMENT_PATH" "$assessment_path"
set_env "$installer_env" "SMARTEXAM_PATH" "$exam_path"
set_env "$installer_env" "SMARTCHAT_PATH" "$chat_path"
set_env "$installer_env" "PUBLIC_SCHEME" "https"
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
  set_env "$installer_env" "MINIO_HOSTNAME" "$minio_host"
  set_env "$installer_env" "MINIO_ROOT_USER" "minioadmin"
  set_env "$installer_env" "MINIO_ROOT_PASSWORD" "$minio_root_password"
  set_env "$installer_env" "MINIO_BUCKET" "smartchat"
  set_env "$installer_env" "AUTH_HOSTNAME" "$auth_host"
  set_env "$installer_env" "API_HOSTNAME" "$api_host"
set_env "$installer_env" "EDGE_CONF" "../deploy/nginx/edge-tls.conf"
set_env "$installer_env" "KEYCLOAK_ADMIN_USERNAME" "$admin_user"
set_env "$installer_env" "KEYCLOAK_ADMIN_PASSWORD" "$keycloak_admin_password"
set_env "$installer_env" "SMARTSCHOOL_ADMIN_USERNAME" "$school_admin_username"
set_env "$installer_env" "SMARTSCHOOL_ADMIN_EMAIL" "$school_admin_email"
set_env "$installer_env" "SMARTSCHOOL_ADMIN_PASSWORD" "$school_admin_password"
set_env "$installer_env" "KEYCLOAK_SMARTASSESSMENT_CLIENT_SECRET" "$smartassessment_client_secret"
set_env "$installer_env" "SMARTASSESSMENT_APP_KEY" "$smartassessment_app_key"
set_env "$installer_env" "SMARTSCHOOL_WEBHOOK_SECRET" "$shared_webhook_secret"
set_env "$installer_env" "SMARTEXAM_NEXTAUTH_SECRET" "$smartexam_nextauth_secret"
set_env "$installer_env" "SMARTEXAM_CRON_SECRET" "$smartexam_cron_secret"
set_env "$installer_env" "SMARTEXAM_BACKUP_ENCRYPTION_KEY" "$smartexam_backup_key"
set_env "$installer_env" "AKSHARA_HEARTBEAT_URL" "${AKSHARA_HEARTBEAT_URL:-https://akshara.biz.id/api/tenant/heartbeat}"
set_env "$installer_env" "AKSHARA_API_KEY" "${AKSHARA_API_KEY:-}"
set_env "$installer_env" "AKSHARA_SCHOOL_ID" "${AKSHARA_SCHOOL_ID:-}"
set_env "$installer_env" "AKSHARA_IS_ON_PREMISE" "${AKSHARA_IS_ON_PREMISE:-true}"
set_env "$installer_env" "RESEND_API_KEY" "$resend_key"
set_env "$installer_env" "BACKUP_ENCRYPTION_PASSWORD" "$backup_encryption_password"
set_env "$installer_env" "BACKUP_OFFSITE_COMMAND" "$backup_offsite_command"
set_env "$installer_env" "SMARTSCHOOL_OFFLINE_MODE" "false"
set_env "$installer_env" "SMARTEXAM_DAY_MODE" "false"

# Tulis file .env di level sub-aplikasi
set_env "$profile_path/.env.production" "SCHOOL_TENANT_ID" "$tenant_id"
set_env "$profile_path/.env.production" "SCHOOL_NAME" "$school_name"
set_env "$profile_path/.env.production" "SCHOOL_CITY" "$school_city"
set_env "$profile_path/.env.production" "SCHOOL_LEVEL" "$school_level"
set_env "$profile_path/.env.production" "SCHOOL_CURRICULUM" "$school_curriculum"
set_env "$profile_path/.env.production" "SCHOOL_MAPEL_PRESET" "$school_mapel_preset"
set_env "$profile_path/.env.production" "SMARTSCHOOL_ADMIN_USERNAME" "$school_admin_username"
set_env "$profile_path/.env.production" "SEED_ADMIN_AUTH_USER_ID" "$school_admin_username"

# Tentukan profiling dan db host dalam school.env
profile_mode="all"
active_db_host="postgres"
active_redis_host="redis"

if [ "$DEPLOY_MODE" = "2" ]; then
  profile_mode="cbt-db"
elif [ "$DEPLOY_MODE" = "3" ]; then
  profile_mode="lms-profile"
  active_db_host="$db_host"
  active_redis_host="$db_host"
  set_env "$installer_env" "DB_HOST" "$active_db_host"
  set_env "$installer_env" "REDIS_HOST" "$active_redis_host"
elif [ "$DEPLOY_MODE" = "4" ]; then
  # Konstruksi profile_mode kustom berdasarkan pilihan user
  profile_mode=""
  [ "$db_choice" = "y" ] && profile_mode="${profile_mode:+$profile_mode,}db"
  [ "$auth_choice" = "y" ] && profile_mode="${profile_mode:+$profile_mode,}auth"
  [ "$exam_choice" = "y" ] && profile_mode="${profile_mode:+$profile_mode,}smartexam"
  [ "$assessment_choice" = "y" ] && profile_mode="${profile_mode:+$profile_mode,}smartassessment"
  [ "$profile_choice" = "y" ] && profile_mode="${profile_mode:+$profile_mode,}smartprofile"
  [ "$chat_choice" = "y" ] && profile_mode="${profile_mode:+$profile_mode,}smartchat,minio"
  
  # Selalu sertakan Edge proxy/Nginx
  profile_mode="${profile_mode:+$profile_mode,}edge"
  
  if [ "$db_choice" = "n" ]; then
    # Jika tidak pakai DB lokal, tanyakan IP DB eksternal
    db_host="$(prompt "Masukkan Hostname/IP Database eksternal" "")"
    while [ -z "$db_host" ]; do
      db_host="$(prompt "Host database wajib diisi jika DB lokal mati. Masukkan Hostname/IP" "")"
    done
    active_db_host="$db_host"
    active_redis_host="$db_host"
    set_env "$installer_env" "DB_HOST" "$active_db_host"
    set_env "$installer_env" "REDIS_HOST" "$active_redis_host"
  fi
fi

cat > "$installer_dir/school.env" <<EOF
SCHOOL_DOMAIN=$school_domain
SCHOOL_NAME="$school_name"
SCHOOL_CITY="$school_city"
SCHOOL_LEVEL=$school_level
SCHOOL_TENANT_ID=$tenant_id
SMARTSCHOOL_ADMIN_USERNAME=$school_admin_username
SMARTSCHOOL_ADMIN_EMAIL=$school_admin_email
BRANCH=$BRANCH
SMARTPROFILE_REPO=$SMARTPROFILE_REPO
SMARTASSESSMENT_REPO=$SMARTASSESSMENT_REPO
SMARTEXAM_REPO=$SMARTEXAM_REPO
SMARTCHAT_REPO=$SMARTCHAT_REPO
PUBLIC_SCHEME=https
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
AUTH_LOGIN_RATE_LIMIT_WINDOW_MS=$auth_login_rate_limit_window_ms
AUTH_LOGIN_RATE_LIMIT_IDENTIFIER_PER_WINDOW=$auth_login_rate_limit_identifier
AUTH_LOGIN_RATE_LIMIT_IP_PER_WINDOW=$auth_login_rate_limit_ip
AUTH_LOGIN_COOLDOWN_WINDOW_MS=$auth_login_cooldown_window_ms
AUTH_LOGIN_COOLDOWN_IDENTIFIER_PER_WINDOW=$auth_login_cooldown_identifier
AUTH_LOGIN_COOLDOWN_IP_PER_WINDOW=$auth_login_cooldown_ip
NEXT_PUBLIC_QUESTION_IMAGE_PROXY_ENABLED=$question_image_proxy_enabled
QUESTION_IMAGE_PROXY_ALLOWED_HOSTS=$question_image_proxy_allowed_hosts
QUESTION_IMAGE_PROXY_TIMEOUT_MS=$question_image_proxy_timeout_ms
QUESTION_IMAGE_PROXY_MAX_BYTES=$question_image_proxy_max_bytes
QUESTION_IMAGE_PROXY_CACHE_MAX_AGE_SECONDS=$question_image_proxy_cache_max_age
QUESTION_IMAGE_PROXY_CACHE_SWR_SECONDS=$question_image_proxy_cache_swr
HYBRID_OBSERVABILITY_SITE_ID=$hybrid_observability_site_id
HYBRID_OBSERVABILITY_PUSH_URL=$hybrid_observability_push_url
HYBRID_OBSERVABILITY_PUSH_TOKEN=$hybrid_observability_push_token
HYBRID_OBSERVABILITY_PUSH_TIMEOUT_MS=$hybrid_observability_push_timeout_ms
DB_HOST=$active_db_host
REDIS_HOST=$active_redis_host
MINIO_HOSTNAME=$minio_host
MINIO_ROOT_USER=minioadmin
MINIO_ROOT_PASSWORD=$minio_root_password
MINIO_BUCKET=smartchat
EOF

sh "$installer_dir/scripts/render-env.sh" "$installer_dir/school.env"

if [ "$AUTO_SELF_SIGNED_TLS" = "1" ]; then
  make_self_signed_cert "$installer_dir/certs" "$profile_host" "$assessment_host" "$exam_host" "$auth_host" "$api_host" "$chat_host" "$api_chat_host" "$minio_host"
fi

cat <<EOF

SmartSchool install plan
------------------------
Install root:      $root
SmartProfile:      https://$profile_host
SmartAssessment:   https://$assessment_host
SmartExam:         https://$exam_host
Keycloak:          https://$auth_host
Gateway:           https://$api_host
Low resource mode: $LOW_RESOURCE
Compose Profile:   $profile_mode
Database Host:     $active_db_host

Starting containers now. First build can take several minutes.

EOF

cd "$installer_dir"
compose_files="-f compose.yaml"
if [ "$LOW_RESOURCE" = "1" ]; then
  compose_files="$compose_files -f compose.low-resource.yaml"
fi

# Exec Preflight validation first. Abort immediately if critical preflight check fails!
info "Running automated preflight validation check before launching containers..."
if [ -f "$installer_dir/scripts/preflight.sh" ]; then
  if ! sh "$installer_dir/scripts/preflight.sh"; then
    echo "❌ INSTALASI DIBATALKAN: Preflight check menemukan masalah kritis (RAM kurang, Docker mati, atau port bentrok). Perbaiki masalah tersebut terlebih dahulu." >&2
    exit 1
  fi
fi

# Set COMPOSE_PROFILES agar Docker hanya menghidupkan kontainer pilihan
export COMPOSE_PROFILES="$profile_mode"
set_env "$installer_env" "COMPOSE_PROFILES" "$profile_mode"

info "Menyalakan kontainer Docker ekosistem SmartSchool..."
if ! docker compose $compose_files up -d --build 2> "$installer_dir/.docker-up-error.log"; then
  err_log="$(cat "$installer_dir/.docker-up-error.log" 2>/dev/null)"
  echo ""
  echo "❌ ERROR SAAT MENJALANKAN DOCKER COMPOSE UP:" >&2
  echo "$err_log" >&2
  echo ""
  echo "💡 PANDUAN SOLUSI UNTUK OPERATOR SEKOLAH:" >&2
  if echo "$err_log" | grep -qiE "already in use|bind: address"; then
    echo "  • TERDETEKSI PORT BENTROK: Salah satu port (80, 443, 5432, 6379, atau 9000) sedang dipakai oleh aplikasi lain di server." >&2
    echo "  • Solusi: Hentikan service seperti Apache, Nginx, PostgreSQL, atau XAMPP bawaan OS." >&2
  elif echo "$err_log" | grep -qiE "failed to resolve|no such host|pull access denied|network is unreachable"; then
    echo "  • TERDETEKSI GAGAL DOWNLOAD IMAGE: Docker gagal mengunduh image dari Docker Hub." >&2
    echo "  • Solusi: Cek koneksi internet server sekolah Anda dan pastikan Docker Hub dapat diakses." >&2
  elif echo "$err_log" | grep -qiE "memory|killed|oom"; then
    echo "  • TERDETEKSI KEHABISAN MEMORI (OOM): RAM server tidak mencukupi untuk memuat seluruh kontainer." >&2
    echo "  • Solusi: Jalankan installer dalam mode hemat RAM: LOW_RESOURCE=1 ./ubuntu-all-in-one.sh" >&2
  else
    echo "  • Terjadi kesalahan pada sintaks/konfigurasi Docker. Periksa log lengkap di installer/.docker-up-error.log" >&2
  fi
  echo ""
  echo "Opsi Pemulihan Aman: Jalankan './ubuntu-all-in-one.sh --clean' untuk menghentikan kontainer setengah-jadi secara aman." >&2
  exit 1
fi

# Hanya jalankan Laravel Artisan jika aplikasi smartassessment-app aktif
if docker compose $compose_files ps --services --filter "status=running" | grep -q "smartassessment-app"; then
  info "Running Laravel migration & optimization..."
  docker compose $compose_files exec -T smartassessment-app php artisan migrate --force || true
  docker compose $compose_files exec -T smartassessment-app php artisan storage:link || true
  docker compose $compose_files exec -T smartassessment-app php artisan optimize || true
fi

docker compose $compose_files ps

# KATEGORI 8 — VALIDASI PASCA-INSTALASI OTOMATIS (SELF-CHECK)
HEALTH_CHECK_PASSED=1
info "Menjalankan pengujian kesehatan otomatis pasca-instalasi (Self-Check)..."
if [ -f "$installer_dir/scripts/health.sh" ]; then
  if ! sh "$installer_dir/scripts/health.sh"; then
    HEALTH_CHECK_PASSED=0
    echo "⚠️ WARNING: Beberapa service belum berstatus SEHAT (Healthy/Running)." >&2
    echo "Gunakan './scripts/control-center.sh' untuk mengecek status dan log kontainer." >&2
  fi
fi

# Generate Connection Token untuk Server B jika ini adalah Server Master/Tunggal (Mode 1 atau 2)
connection_token_output=""
if [ "$DEPLOY_MODE" = "1" ] || [ "$DEPLOY_MODE" = "2" ]; then
  local_ip="$(hostname -I 2>/dev/null | awk '{print $1}' || echo "127.0.0.1")"
  
  # Bungkus parameter sensitif menjadi objek JSON string
  token_json="{\"school_domain\":\"$school_domain\",\"school_name\":\"$school_name\",\"school_city\":\"$school_city\",\"school_level\":\"$school_level\",\"tenant_id\":\"$tenant_id\",\"profile_host\":\"$profile_host\",\"assessment_host\":\"$assessment_host\",\"exam_host\":\"$exam_host\",\"chat_host\":\"$chat_host\",\"api_chat_host\":\"$api_chat_host\",\"minio_host\":\"$minio_host\",\"auth_host\":\"$auth_host\",\"api_host\":\"$api_host\",\"admin_user\":\"$admin_user\",\"school_admin_username\":\"$school_admin_username\",\"school_admin_email\":\"$school_admin_email\",\"resend_key\":\"$resend_key\",\"postgres_password\":\"$postgres_password\",\"smartprofile_db_password\":\"$smartprofile_db_password\",\"smartassessment_db_password\":\"$smartassessment_db_password\",\"smartexam_db_password\":\"$smartexam_db_password\",\"smartchat_db_password\":\"$smartchat_db_password\",\"keycloak_db_password\":\"$keycloak_db_password\",\"keycloak_admin_password\":\"$keycloak_admin_password\",\"school_admin_password\":\"$school_admin_password\",\"smartassessment_client_secret\":\"$smartassessment_client_secret\",\"smartexam_nextauth_secret\":\"$smartexam_nextauth_secret\",\"smartexam_cron_secret\":\"$smartexam_cron_secret\",\"smartexam_backup_key\":\"$smartexam_backup_key\",\"smartassessment_app_key\":\"$smartassessment_app_key\",\"shared_webhook_secret\":\"$shared_webhook_secret\",\"minio_root_password\":\"$minio_root_password\",\"backup_encryption_password\":\"$backup_encryption_password\",\"backup_offsite_command\":\"$backup_offsite_command\",\"db_host\":\"$local_ip\"}"
  
  # Encode ke Base64
  connection_token_output="$(printf '%s' "$token_json" | base64 | tr -d '\n\r')"

  # Jalankan temporary one-time HTTP token server di port 8080 (background)
  # Setelah melayani satu request GET /token, Python server akan exit otomatis
  python3 -c '
import http.server, socketserver, sys
token = sys.argv[1]
class OneTimeHandler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/token":
            self.send_response(200)
            self.send_header("Content-type", "text/plain")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(token.encode())
            print("\n[SmartSchool] Token koneksi berhasil dikirim ke Server B. Menutup server token...", flush=True)
            sys.exit(0)
        else:
            self.send_response(404)
            self.end_headers()
PORT = 8080
socketserver.TCPServer.allow_reuse_address = True
try:
    with socketserver.TCPServer(("", PORT), OneTimeHandler) as httpd:
        print(f"\n[SmartSchool] Temporary token server running on port {PORT}...", flush=True)
        httpd.handle_request()
except Exception as e:
    pass
' "$connection_token_output" >/dev/null 2>&1 &
fi

cat > "$installer_dir/install-summary.txt" <<EOF
SmartSchool install complete
============================

SmartProfile:    https://$profile_host
SmartAssessment: https://$assessment_host
SmartExam:       https://$exam_host
Keycloak:        https://$auth_host
API gateway:     https://$api_host

Keycloak admin username: $admin_user
Keycloak admin password: $keycloak_admin_password
SmartSchool admin username: $school_admin_username
SmartSchool admin password: $school_admin_password

Installer env: $installer_env
Compact env:   $installer_dir/school.env
Install root:   $root
Active Profile: $profile_mode
Database Host:  $active_db_host

Next steps:
1. Point LAN DNS records to this server IP for all hostnames above.
2. Open SmartProfile and verify /api/ecosystem/status.
3. Replace the self-signed certificate with a trusted school certificate when ready.
4. Generate Control Center: cd $installer_dir && ./scripts/control-center.sh
5. Run a backup: cd $installer_dir && ./scripts/backup.sh initial-production
6. Configure Firewall Hardening: cd $installer_dir && sudo ./scripts/setup-firewall.sh
7. Configure Let's Encrypt SSL: cd $installer_dir && sudo ./scripts/setup-ssl.sh
8. Enable Watchdog (Auto-Healing): add "*/5 * * * * cd $installer_dir && ./scripts/watchdog.sh >/dev/null 2>&1" to root cron.
EOF

chmod 600 "$installer_dir/install-summary.txt" 2>/dev/null || true

# Simpan kredensial terpisah dengan proteksi chmod 600
cat > "$installer_dir/install-credentials.txt" <<EOF
======================================================================
 SMARTSCHOOL INITIAL ADMIN CREDENTIALS (SANGAT RAHASIA)
======================================================================
Keycloak Admin Username  : $admin_user
Keycloak Admin Password  : $keycloak_admin_password

SmartSchool Admin User   : $school_admin_username
SmartSchool Admin Pass   : $school_admin_password

PostgreSQL Password      : $postgres_password
MinIO Root Password      : $minio_root_password
======================================================================
WARNING: Simpan file ini di lokasi aman dan JANGAN dipublikasikan!
EOF
chmod 600 "$installer_dir/install-credentials.txt" 2>/dev/null || true

if [ -n "$connection_token_output" ]; then
  cat >> "$installer_dir/install-summary.txt" <<EOF

======================================================================
     TOKEN KONEKSI MULTI-SERVER (SERVER B)
======================================================================
Gunakan token di bawah ini saat menginstal Server B (LMS & Profile) 
untuk menghubungkannya secara instan ke server database ini:

$connection_token_output

----------------------------------------------------------------------
INFO INSTALASI OTOMATIS SERVER B (ANTI-TYPO):
Server A saat ini sedang menjalankan server token otomatis sementara pada:
👉 URL: http://$local_ip:8080/token

Saat menginstal Server B, pilih opsi otomatis dan masukkan IP berikut:
👉 IP Server A: $local_ip

Sistem akan mengunduh dan mengonfigurasi token tanpa copy-paste teks.
Server token otomatis ini akan mati secara mandiri setelah diakses sekali.
======================================================================
EOF
fi

printf '\n'
echo "======================================================================"
if [ "${HEALTH_CHECK_PASSED:-1}" = "1" ]; then
  echo "           INSTALASI SMARTSCHOOL BERHASIL DISELESAIKAN!               "
else
  echo "     INSTALASI SMARTSCHOOL SELESAI (ADA SERVICE MEMBUTUHKAN PERHATIAN) "
fi
echo "======================================================================"
echo "SmartProfile    : https://$profile_host"
echo "SmartAssessment : https://$assessment_host"
echo "SmartExam       : https://$exam_host"
echo "Keycloak        : https://$auth_host"
echo "API Gateway     : https://$api_host"
echo ""
echo "🔒 KREDENSIAL RAHASIA:"
echo "Username Admin  : $school_admin_username"
echo "Password Admin  : [DILINDUNGI — Lihat file: $installer_dir/install-credentials.txt]"
echo "Password KC     : [DILINDUNGI — Lihat file: $installer_dir/install-credentials.txt]"
echo ""
echo "📌 Rincian lengkap dan token koneksi disimpan di:"
echo "   $installer_dir/install-summary.txt (chmod 600)"
echo "   $installer_dir/install-credentials.txt (chmod 600)"
echo "======================================================================"

