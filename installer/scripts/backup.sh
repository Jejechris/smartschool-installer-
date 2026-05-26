#!/usr/bin/env sh
set -eu

LABEL="${1:-manual}"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
COMPOSE_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
BACKUP_DIR="$COMPOSE_DIR/backups"
STAMP="$(date +%Y%m%d-%H%M%S)"
MIN_FREE_MB="${BACKUP_MIN_FREE_MB:-10240}"
LOCK_DIR="$BACKUP_DIR/.manual-backup.lock"

mkdir -p "$BACKUP_DIR"
if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  echo "Backup already running. Try again after the current backup finishes." >&2
  exit 1
fi
trap 'rm -rf "$LOCK_DIR"' EXIT

FREE_MB="$(df -Pm "$BACKUP_DIR" | awk 'NR==2 {print $4}')"
if [ "${FREE_MB:-0}" -lt "$MIN_FREE_MB" ]; then
  echo "Backup aborted: free space ${FREE_MB:-0}MB is below ${MIN_FREE_MB}MB." >&2
  exit 1
fi

cd "$COMPOSE_DIR"

for db in smartprofile smartassessment smartexam keycloak; do
  target="$BACKUP_DIR/$db-$LABEL-$STAMP.dump"
  tmp="$target.tmp"
  docker compose exec -T postgres pg_dump -U smartschool -d "$db" -Fc > "$tmp"
  if [ ! -s "$tmp" ]; then
    rm -f "$tmp"
    echo "Backup failed or empty: $target" >&2
    exit 1
  fi
  mv "$tmp" "$target"
done

for dump in "$BACKUP_DIR"/*-"$LABEL"-"$STAMP".dump; do
  if [ ! -s "$dump" ]; then
    echo "Backup failed or empty: $dump" >&2
    exit 1
  fi
  sha256sum "$dump" > "$dump.sha256"
done
echo "Backup complete: $BACKUP_DIR"
