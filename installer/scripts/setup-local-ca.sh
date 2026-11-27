#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
CERTS_DIR="$INSTALLER_DIR/certs"
PUBLIC_DIR="$CERTS_DIR/public"

LAN_IP="${LAN_IP:-}"
DOMAIN="school.local"
FORCE="false"

usage() {
  cat <<'EOF'
Usage: setup-local-ca.sh [--lan-ip <IP>] [--domain <domain>] [--force]

Generates a local SmartSchool Root CA (3650 days) and a wildcard + SAN leaf
certificate (825 days) covering all 9 SmartSchool LAN hostnames.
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
    --force)
      FORCE="true"
      shift 1
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if ! command -v openssl >/dev/null 2>&1; then
  echo "openssl is required to generate local CA and TLS certificates." >&2
  exit 1
fi

mkdir -p "$CERTS_DIR" "$PUBLIC_DIR"

CA_KEY="$CERTS_DIR/smartschool-root-ca.key"
CA_CRT="$CERTS_DIR/smartschool-root-ca.crt"
LEAF_KEY="$CERTS_DIR/smartschool.key"
LEAF_CRT="$CERTS_DIR/smartschool.crt"
PUBLIC_CA_CRT="$PUBLIC_DIR/smartschool-root-ca.crt"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/smartschool-ca-XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

CA_EXT="$TMP_DIR/ca.ext"
LEAF_CSR="$TMP_DIR/smartschool.csr"
LEAF_EXT="$TMP_DIR/leaf.ext"

if [ "$FORCE" = "true" ] || [ ! -f "$CA_KEY" ] || [ ! -f "$CA_CRT" ]; then
  echo "Generating SmartSchool Local Root CA (3650 days)..."
  cat > "$CA_EXT" <<'EOF'
[req]
distinguished_name = req_dn
x509_extensions = v3_ca
prompt = no

[req_dn]
C = ID
O = SmartSchool Local
CN = SmartSchool Local Root CA

[v3_ca]
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints = critical, CA:TRUE, pathlen:0
keyUsage = critical, digitalSignature, cRLSign, keyCertSign
EOF

  openssl genrsa -out "$CA_KEY" 4096
  chmod 600 "$CA_KEY"
  openssl req -x509 -new -nodes -key "$CA_KEY" -sha256 -days 3650 \
    -config "$CA_EXT" -extensions v3_ca -out "$CA_CRT"
  chmod 644 "$CA_CRT"
else
  echo "Reusing existing SmartSchool Root CA at $CA_CRT (pass --force to rotate)."
fi

SAN_LIST="DNS:*.${DOMAIN},DNS:${DOMAIN}"
SAN_LIST="${SAN_LIST},DNS:smartprofile.${DOMAIN}"
SAN_LIST="${SAN_LIST},DNS:smartassessment.${DOMAIN}"
SAN_LIST="${SAN_LIST},DNS:smartexam.${DOMAIN}"
SAN_LIST="${SAN_LIST},DNS:smartchat.${DOMAIN}"
SAN_LIST="${SAN_LIST},DNS:api-chat.${DOMAIN}"
SAN_LIST="${SAN_LIST},DNS:smarttrinity.${DOMAIN}"
SAN_LIST="${SAN_LIST},DNS:auth.${DOMAIN}"
SAN_LIST="${SAN_LIST},DNS:api.${DOMAIN}"
SAN_LIST="${SAN_LIST},DNS:minio.${DOMAIN}"

if [ -n "$LAN_IP" ]; then
  SAN_LIST="${SAN_LIST},IP:${LAN_IP}"
fi

echo "Generating SAN leaf certificate (825 days)..."
cat > "$LEAF_EXT" <<EOF
basicConstraints = CA:FALSE
nsCertType = server
nsComment = "SmartSchool Local LAN Certificate"
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid,issuer
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = ${SAN_LIST}
EOF

openssl genrsa -out "$LEAF_KEY" 2048
chmod 600 "$LEAF_KEY"
openssl req -new -key "$LEAF_KEY" \
  -subj "/C=ID/O=SmartSchool Local/CN=*.${DOMAIN}" \
  -out "$LEAF_CSR"

openssl x509 -req -in "$LEAF_CSR" -CA "$CA_CRT" -CAkey "$CA_KEY" \
  -CAcreateserial -out "$LEAF_CRT" -days 825 -sha256 -extfile "$LEAF_EXT"
chmod 644 "$LEAF_CRT"
rm -f "$CERTS_DIR/smartschool-root-ca.srl"

# Export ONLY the public root CA certificate for LAN device download
cp "$CA_CRT" "$PUBLIC_CA_CRT"
chmod 644 "$PUBLIC_CA_CRT"

echo "Local CA & SAN certificates ready:"
echo "  Root CA (public) : $PUBLIC_CA_CRT"
echo "  Leaf certificate : $LEAF_CRT"
echo "  SAN entries      : $SAN_LIST"
