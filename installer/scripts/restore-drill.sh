#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
COMPOSE_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

DUMP=""
DATABASE="smartassessment"
DRY_RUN="false"

usage() {
  cat <<'EOF'
Usage: restore-drill.sh --dump <path> [--database <db>] [--dry-run]
       restore-drill.sh <path> [database]

Supported databases:
  smartprofile | smartassessment | smartexam | smartchat | smarttrinity | keycloak
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --dump)
      DUMP="${2:-}"
      shift 2
      ;;
    --database|-d)
      DATABASE="${2:-}"
      shift 2
      ;;
    --dry-run)
      DRY_RUN="true"
      shift 1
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
      if [ -z "$DUMP" ]; then
        DUMP="$1"
      else
        DATABASE="$1"
      fi
      shift 1
      ;;
  esac
done

case "$DATABASE" in
  smartprofile|smartassessment|smartexam|smartchat|smarttrinity|keycloak)
    ;;
  *)
    echo "Invalid database '$DATABASE'. Allowed: smartprofile, smartassessment, smartexam, smartchat, smarttrinity, keycloak." >&2
    exit 1
    ;;
esac

if [ -z "$DUMP" ] || [ ! -f "$DUMP" ]; then
  echo "Dump file not found: ${DUMP:-<empty>}" >&2
  exit 1
fi

if [ ! -s "$DUMP" ]; then
  echo "Dump file is empty: $DUMP" >&2
  exit 1
fi

if [ -r "$COMPOSE_DIR/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$COMPOSE_DIR/.env"
  set +a
fi

checksum_status="missing"
if [ -f "${DUMP}.sha256" ]; then
  expected_hash="$(awk 'NR==1 {print $1}' "${DUMP}.sha256")"
  actual_hash="$(sha256sum "$DUMP" | awk '{print $1}')"
  if [ "$expected_hash" != "$actual_hash" ]; then
    echo "Checksum mismatch for $DUMP (expected $expected_hash, got $actual_hash)" >&2
    exit 1
  fi
  checksum_status="verified"
else
  echo "Warning: Checksum file not found for $DUMP." >&2
fi

TMP_DECRYPTED=""
CONTAINER_NAME=""
cleanup() {
  if [ -n "$TMP_DECRYPTED" ] && [ -f "$TMP_DECRYPTED" ]; then
    rm -f "$TMP_DECRYPTED"
  fi
  if [ -n "$CONTAINER_NAME" ]; then
    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

PLAIN_DUMP="$DUMP"
case "$DUMP" in
  *.enc)
    if [ -z "${BACKUP_ENCRYPTION_PASSWORD:-}" ]; then
      echo "Encrypted dump requires BACKUP_ENCRYPTION_PASSWORD in environment or .env." >&2
      exit 1
    fi
    if ! command -v openssl >/dev/null 2>&1; then
      echo "openssl is required to decrypt $DUMP." >&2
      exit 1
    fi
    TMP_DECRYPTED="$(mktemp "${TMPDIR:-/tmp}/smartschool-drill-XXXXXX.dump")"
    openssl enc -d -aes-256-cbc -pbkdf2 -pass "pass:${BACKUP_ENCRYPTION_PASSWORD}" -in "$DUMP" -out "$TMP_DECRYPTED"
    if [ ! -s "$TMP_DECRYPTED" ]; then
      echo "Decryption produced empty dump file." >&2
      exit 1
    fi
    PLAIN_DUMP="$TMP_DECRYPTED"
    ;;
esac

if [ "$DRY_RUN" = "true" ]; then
  if command -v pg_restore >/dev/null 2>&1; then
    pg_restore --list "$PLAIN_DUMP" >/dev/null
  elif command -v docker >/dev/null 2>&1; then
    docker run --rm -i postgres:16.6-alpine pg_restore --list < "$PLAIN_DUMP" >/dev/null
  else
    echo "Neither pg_restore nor docker found; skipping archive list verification." >&2
  fi
  echo "Dry run complete for $DATABASE. Checksum status: $checksum_status."
  exit 0
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker CLI is required for full restore drill." >&2
  exit 1
fi

CONTAINER_NAME="smartschool-restore-drill-${DATABASE}-$(date +%Y%m%d%H%M%S)"
docker run --rm --name "$CONTAINER_NAME" \
  -e POSTGRES_PASSWORD=drill \
  -d postgres:16.6-alpine >/dev/null

sleep 5
docker cp "$PLAIN_DUMP" "${CONTAINER_NAME}:/tmp/drill.dump"
docker exec "$CONTAINER_NAME" createdb -U postgres drill
docker exec "$CONTAINER_NAME" pg_restore -U postgres -d drill --clean --if-exists /tmp/drill.dump
table_count="$(docker exec "$CONTAINER_NAME" psql -U postgres -d drill -t -c "SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public';" | tr -d '[:space:]')"
echo "Restore drill completed for $DATABASE (checksum: $checksum_status). Restored ${table_count:-0} tables successfully."
