#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

LAN_IP="${LAN_IP:-}"
DOMAIN="school.local"
OUT_DIR="$INSTALLER_DIR/dns"

usage() {
  cat <<'EOF'
Usage: setup-lan-dns.sh [--lan-ip <IP>] [--domain <domain>] [--out-dir <dir>]

Generates dnsmasq wildcard DNS configuration, /etc/hosts & Windows hosts
snippets, and Avahi/mDNS guidance for all 9 SmartSchool LAN hostnames.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --lan-ip)
      LAN_IP="${2:-}"
      shift 2
      ;;
    --domain)
      DOMAIN="${2:-school.local}"
      shift 2
      ;;
    --out-dir)
      OUT_DIR="${2:-$OUT_DIR}"
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      if [ -z "$LAN_IP" ]; then
        LAN_IP="$1"
      fi
      shift 1
      ;;
  esac
done

detect_lan_ip() {
  if command -v ip >/dev/null 2>&1; then
    ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") {print $(i+1); exit}}' || true
    return
  fi
  if command -v hostname >/dev/null 2>&1; then
    hostname -I 2>/dev/null | awk '{print $1}' || true
  fi
}

if [ -z "$LAN_IP" ]; then
  LAN_IP="$(detect_lan_ip)"
fi

if [ -z "$LAN_IP" ]; then
  echo "Unable to auto-detect LAN IP. Pass --lan-ip <SERVER_LAN_IP>." >&2
  exit 1
fi

mkdir -p "$OUT_DIR"

HOSTNAMES="smartprofile.${DOMAIN} smartassessment.${DOMAIN} smartexam.${DOMAIN} smartchat.${DOMAIN} api-chat.${DOMAIN} smarttrinity.${DOMAIN} auth.${DOMAIN} api.${DOMAIN} minio.${DOMAIN}"

DNSMASQ_FILE="$OUT_DIR/dnsmasq-smartschool.conf"
HOSTS_FILE="$OUT_DIR/hosts-smartschool.txt"
AVAHI_FILE="$OUT_DIR/avahi-smartschool.hosts"

cat > "$DNSMASQ_FILE" <<EOF
# SmartSchool On-Premise Wildcard DNS (dnsmasq / OpenWrt / Pi-hole)
# Copy to /etc/dnsmasq.d/smartschool.conf and restart dnsmasq.
address=/.${DOMAIN}/${LAN_IP}
EOF

{
  echo "# SmartSchool LAN Hosts Snippet (${LAN_IP})"
  echo "# Linux/macOS: append to /etc/hosts"
  echo "# Windows    : append to C:\\Windows\\System32\\drivers\\etc\\hosts"
  printf '%s %s %s\n' "$LAN_IP" "$DOMAIN" "$HOSTNAMES"
} > "$HOSTS_FILE"

{
  echo "# Avahi /etc/avahi/hosts snippet (single-host mDNS fallback)"
  for host in $HOSTNAMES; do
    printf '%s %s\n' "$LAN_IP" "$host"
  done
} > "$AVAHI_FILE"

cat <<EOF
Generated SmartSchool LAN DNS artifacts in: $OUT_DIR
  1. dnsmasq config : $DNSMASQ_FILE
  2. Hosts snippet  : $HOSTS_FILE
  3. Avahi hosts    : $AVAHI_FILE

Router / LAN Setup Instructions (Server IP: ${LAN_IP}):
  - Option A (dnsmasq / OpenWrt / Pi-hole):
      Copy $DNSMASQ_FILE to /etc/dnsmasq.d/smartschool.conf
      and set DHCP Option 6 (DNS Server) on the school router to ${LAN_IP}.
  - Option B (MikroTik RouterOS):
      /ip dns static add regexp=".*\\\\.${DOMAIN}\$" address=${LAN_IP}
  - Option C (Client hosts file):
      Append $HOSTS_FILE on lab PCs / laptops without router DNS control.
  - Device Onboarding URL:
      http://${LAN_IP}/lan-setup/
EOF
