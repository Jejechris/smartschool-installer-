#!/bin/sh
set -eu

RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"
MIN_FREE_MB="${BACKUP_MIN_FREE_MB:-10240}"

check_free_space() {
  free_mb="$(df -Pm /backups | awk 'NR==2 {print $4}')"
  if [ "${free_mb:-0}" -lt "$MIN_FREE_MB" ]; then
    echo "Backup skipped: free space ${free_mb:-0}MB is below ${MIN_FREE_MB}MB." >&2
    return 1
  fi
  return 0
}

dump_db() {
  db_name="$1"
  target="/backups/${db_name}-${stamp}.dump"
  tmp="${target}.tmp"
  pg_dump -h postgres -U smartschool -d "$db_name" -Fc > "$tmp"
  if [ ! -s "$tmp" ]; then
    rm -f "$tmp"
    echo "Backup failed or empty: $target" >&2
    return 1
  fi
  mv "$tmp" "$target"
  sha256sum "$target" > "$target.sha256"
}

while true; do
  stamp="$(date +%Y%m%d-%H%M%S)"
  mkdir -p /backups
  if check_free_space; then
    dump_db smartprofile || true
    dump_db smartassessment || true
    dump_db smartexam || true
    dump_db keycloak || true
  fi
  find /backups -type f -name "*.dump" -mtime "+${RETENTION_DAYS}" -delete
  find /backups -type f -name "*.dump.sha256" -mtime "+${RETENTION_DAYS}" -delete
  find /backups -type f -name "*.tmp" -mtime "+1" -delete
  sleep 86400
done
