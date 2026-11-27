#!/bin/sh
set -eu

RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"
MIN_FREE_MB="${BACKUP_MIN_FREE_MB:-10240}"
DBS="smartprofile smartassessment smartexam smartchat smarttrinity keycloak"

check_free_space() {
  free_mb="$(df -Pm /backups | awk 'NR==2 {print $4}')"
  if [ "${free_mb:-0}" -lt "$MIN_FREE_MB" ]; then
    echo "Backup skipped: free space ${free_mb:-0}MB is below ${MIN_FREE_MB}MB." >&2
    return 1
  fi
  return 0
}

encrypt_file_if_configured() {
  src="$1"
  if [ -n "${BACKUP_ENCRYPTION_PASSWORD:-}" ] && [ "${BACKUP_ENCRYPTION_PASSWORD}" != "change_me_backup_encryption_pass" ]; then
    if command -v openssl >/dev/null 2>&1; then
      openssl enc -aes-256-cbc -salt -pbkdf2 -pass "pass:${BACKUP_ENCRYPTION_PASSWORD}" -in "$src" -out "${src}.enc"
      sha256sum "${src}.enc" > "${src}.enc.sha256"
    else
      echo "Warning: BACKUP_ENCRYPTION_PASSWORD is set but openssl is not installed in backup container." >&2
    fi
  fi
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
  encrypt_file_if_configured "$target"
}

while true; do
  stamp="$(date +%Y%m%d-%H%M%S)"
  mkdir -p /backups
  if check_free_space; then
    for db in $DBS; do
      dump_db "$db" || true
    done

    if [ -r /keycloak-import/smartschool-realm.json ]; then
      realm_target="/backups/keycloak-realm-${stamp}.json"
      cp /keycloak-import/smartschool-realm.json "$realm_target"
      sha256sum "$realm_target" > "${realm_target}.sha256"
      encrypt_file_if_configured "$realm_target"
    fi
  fi

  find /backups -type f \( -name "*.dump" -o -name "*.enc" -o -name "*.sha256" -o -name "*.json" \) -mtime "+${RETENTION_DAYS}" -delete
  find /backups -type f -name "*.tmp" -mtime "+1" -delete
  sleep 86400
done
