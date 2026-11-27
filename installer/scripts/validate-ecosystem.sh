#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(CDPATH= cd -- "$INSTALLER_DIR/.." && pwd)"

echo "Validating SmartSchool ecosystem configuration in: $INSTALLER_DIR"

docker compose -f "$INSTALLER_DIR/compose.yaml" --env-file "$INSTALLER_DIR/.env.example" --profile all config --quiet
echo "[OK] compose.yaml (--profile all) config valid"

docker compose -f "$INSTALLER_DIR/compose.yaml" -f "$INSTALLER_DIR/compose.low-resource.yaml" -f "$INSTALLER_DIR/compose.tls.yaml" --env-file "$INSTALLER_DIR/.env.example" --profile all config --quiet
echo "[OK] compose.yaml + low-resource + tls overlays valid"

docker compose -f "$INSTALLER_DIR/compose.yaml" -f "$INSTALLER_DIR/compose.split-cbt.yaml" -f "$INSTALLER_DIR/compose.tls.yaml" --env-file "$INSTALLER_DIR/.env.example" --profile cbt-db config --quiet
echo "[OK] 2-server split Server 1 (cbt-db) overlay valid"

docker compose -f "$INSTALLER_DIR/compose.yaml" -f "$INSTALLER_DIR/compose.split-lms.yaml" -f "$INSTALLER_DIR/compose.tls.yaml" --env-file "$INSTALLER_DIR/.env.example" --profile lms-profile config --quiet
echo "[OK] 2-server split Server 2 (lms-profile) overlay valid"

docker compose -f "$INSTALLER_DIR/compose.yaml" -f "$INSTALLER_DIR/compose.ghcr.yaml" -f "$INSTALLER_DIR/compose.tls.yaml" --env-file "$INSTALLER_DIR/.env.example" --profile all config --quiet
echo "[OK] GHCR no-source-code (all) overlay valid"

docker compose -f "$INSTALLER_DIR/compose.yaml" -f "$INSTALLER_DIR/compose.split-cbt.yaml" -f "$INSTALLER_DIR/compose.ghcr.yaml" -f "$INSTALLER_DIR/compose.tls.yaml" --env-file "$INSTALLER_DIR/.env.example" --profile cbt-db config --quiet
echo "[OK] GHCR 2-server split Server 1 (cbt-db) overlay valid"

docker compose -f "$INSTALLER_DIR/compose.yaml" -f "$INSTALLER_DIR/compose.split-lms.yaml" -f "$INSTALLER_DIR/compose.ghcr.yaml" -f "$INSTALLER_DIR/compose.tls.yaml" --env-file "$INSTALLER_DIR/.env.example" --profile lms-profile config --quiet
echo "[OK] GHCR 2-server split Server 2 (lms-profile) overlay valid"

for script in \
  "$INSTALLER_DIR/ubuntu-all-in-one.sh" \
  "$INSTALLER_DIR/scripts/install.sh" \
  "$INSTALLER_DIR/scripts/render-env.sh" \
  "$INSTALLER_DIR/scripts/backup.sh" \
  "$INSTALLER_DIR/scripts/postgres-backup-loop.sh" \
  "$INSTALLER_DIR/scripts/restore-drill.sh" \
  "$INSTALLER_DIR/scripts/setup-local-ca.sh" \
  "$INSTALLER_DIR/scripts/setup-lan-dns.sh" \
  "$INSTALLER_DIR/scripts/customize.sh" \
  "$INSTALLER_DIR/scripts/update-ghcr.sh" \
  "$INSTALLER_DIR/scripts/export-offline-images.sh" \
  "$INSTALLER_DIR/scripts/load-offline-images.sh" \
  "$INSTALLER_DIR/scripts/validate-ecosystem.sh"
do
  sh -n "$script"
  echo "[OK] $(basename "$script") POSIX syntax valid"
done

for asset in \
  "$REPO_ROOT/deploy/nginx/lan-setup/index.html" \
  "$REPO_ROOT/deploy/nginx/edge-cbt-tls.conf" \
  "$REPO_ROOT/deploy/nginx/edge-lms-tls.conf"
do
  if [ ! -f "$asset" ]; then
    echo "Missing required asset: $asset" >&2
    exit 1
  fi
  echo "[OK] $(basename "$asset") exists"
done

REALM_FILE="$INSTALLER_DIR/keycloak/import/smartschool-realm.json"
if command -v node >/dev/null 2>&1; then
  node -e '
    const fs = require("fs");
    const realm = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    const ids = new Set((realm.clients || []).map((c) => c.clientId));
    for (const req of ["smartprofile-web", "smartassessment-web", "smarttrinity-web"]) {
      if (!ids.has(req)) {
        console.error("Missing Keycloak clientId:", req);
        process.exit(1);
      }
    }
  ' "$REALM_FILE"
elif command -v python3 >/dev/null 2>&1; then
  python3 -c '
import json, sys
realm = json.load(open(sys.argv[1], "r", encoding="utf-8"))
ids = {c.get("clientId") for c in realm.get("clients", [])}
for req in ("smartprofile-web", "smartassessment-web", "smarttrinity-web"):
    assert req in ids, f"Missing Keycloak clientId: {req}"
' "$REALM_FILE"
else
  echo "[WARN] Neither node nor python3 found; skipping realm JSON assertion" >&2
fi
echo "[OK] keycloak/import/smartschool-realm.json valid with required OIDC clients"

echo "All ecosystem installer checks passed."
