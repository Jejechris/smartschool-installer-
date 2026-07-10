#!/usr/bin/env sh
set -eu

# ──────────────────────────────────────────────────────────────────────────────
# SmartSchool Ecosystem — Let's Encrypt SSL Standalone Auto-Setup Wizard
# Automatically registers SSL certificates and installs renewal hooks.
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

# Pastikan dijalankan sebagai root atau sudo
if [ "$(id -u)" -ne 0 ]; then
  echo "${RED}✗ Error: Skrip ini harus dijalankan sebagai root atau menggunakan sudo.${NC}"
  exit 1
fi

# Cek atau install certbot
if ! command -v certbot >/dev/null 2>&1; then
  echo "Certbot tidak terdeteksi. Menginstall certbot..."
  apt-get update && apt-get install -y certbot
fi

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo " SmartSchool Let's Encrypt SSL Auto-Wizard"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Ambil seluruh domain yang digunakan di .env
DOMAINS=""
for var in SMARTPROFILE_HOSTNAME SMARTASSESSMENT_HOSTNAME SMARTEXAM_HOSTNAME AUTH_HOSTNAME SMARTCHAT_HOSTNAME SMARTCHAT_API_HOSTNAME MINIO_HOSTNAME API_HOSTNAME; do
  val="$(grep "^$var=" "$ENV_FILE" 2>/dev/null | cut -d= -f2- | tr -d '"\'' || echo "")"
  if [ -n "$val" ] && [ "$val" != "school.local" ] && ! echo "$val" | grep -q '\.local$'; then
    DOMAINS="$DOMAINS $val"
  fi
done

# Hapus duplikat domain
DOMAINS="$(echo "$DOMAINS" | tr ' ' '\n' | sort -u | tr '\n' ' ')"

if [ -z "$DOMAINS" ]; then
  echo "${RED}✗ Error: Tidak ada domain publik tepercaya yang ditemukan di .env.${NC}"
  echo "Pemberitahuan: Skrip ini hanya berjalan untuk domain publik riil (bukan *.local)."
  exit 1
fi

echo "Domain terdeteksi untuk didaftarkan:"
PRIMARY_DOMAIN=""
CERTBOT_ARGS=""
for d in $DOMAINS; do
  echo "  - $d"
  if [ -z "$PRIMARY_DOMAIN" ]; then
    PRIMARY_DOMAIN="$d"
  fi
  CERTBOT_ARGS="$CERTBOT_ARGS -d $d"
done

echo ""
printf "${YELLOW}Apakah Anda ingin mendaftarkan sertifikat Let's Encrypt untuk domain di atas? (y/n): ${NC}"
read -r CONFIRM || CONFIRM=""

if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
  echo "Registrasi SSL dibatalkan."
  exit 0
fi

# Stop container Edge Proxy untuk membebaskan port 80/443
echo "Menghentikan Edge Proxy sementara..."
(cd "$INSTALLER_DIR" && docker compose stop edge || true)

echo "Memulai negosiasi sertifikat Let's Encrypt (Standalone mode)..."
if certbot certonly --standalone --non-interactive --agree-tos --register-unsafely-without-email $CERTBOT_ARGS; then
  echo "Sertifikat berhasil diterbitkan!"

  # Salin berkas sertifikat asli ke folder certs installer
  mkdir -p "$INSTALLER_DIR/certs"
  cp -L "/etc/letsencrypt/live/$PRIMARY_DOMAIN/fullchain.pem" "$INSTALLER_DIR/certs/smartschool.crt"
  cp -L "/etc/letsencrypt/live/$PRIMARY_DOMAIN/privkey.pem" "$INSTALLER_DIR/certs/smartschool.key"
  chmod 644 "$INSTALLER_DIR/certs/smartschool.crt" "$INSTALLER_DIR/certs/smartschool.key"

  # Konfigurasi hook pembaruan otomatis (Renewal Hook)
  HOOK_DIR="/etc/letsencrypt/renewal-hooks/deploy"
  mkdir -p "$HOOK_DIR"
  HOOK_FILE="$HOOK_DIR/smartschool-renew.sh"

  cat > "$HOOK_FILE" <<EOF
#!/usr/bin/env sh
# Certbot deploy hook untuk menyalin sertifikat baru ke SmartSchool
cp -L /etc/letsencrypt/live/$PRIMARY_DOMAIN/fullchain.pem $INSTALLER_DIR/certs/smartschool.crt
cp -L /etc/letsencrypt/live/$PRIMARY_DOMAIN/privkey.pem $INSTALLER_DIR/certs/smartschool.key
chmod 644 $INSTALLER_DIR/certs/smartschool.crt $INSTALLER_DIR/certs/smartschool.key
docker compose -f $INSTALLER_DIR/compose.yaml exec -T edge nginx -s reload || true
EOF
  chmod +x "$HOOK_FILE"

  echo "Renewal hook berhasil dipasang di: $HOOK_FILE"
  echo "Nginx Edge Proxy akan otomatis memuat ulang sertifikat baru saat certbot melakukan pembaruan."

  # Jalankan kembali Edge Proxy
  (cd "$INSTALLER_DIR" && docker compose start edge)

  echo ""
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo " ${GREEN}SSL Let's Encrypt Berhasil Dipasang! ✓${NC}"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
else
  echo "${RED}✗ Error: Kegagalan terjadi selama registrasi Let's Encrypt.${NC}"
  # Pastikan edge dinyalakan kembali meskipun gagal
  (cd "$INSTALLER_DIR" && docker compose start edge)
  exit 1
fi
