#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

echo "Validating SmartSchool ecosystem configuration in: $INSTALLER_DIR"

docker compose -f "$INSTALLER_DIR/compose.yaml" --env-file "$INSTALLER_DIR/.env.example" --profile all config --quiet
echo "[OK] compose.yaml (--profile all) config valid"

docker compose -f "$INSTALLER_DIR/compose.yaml" -f "$INSTALLER_DIR/compose.low-resource.yaml" -f "$INSTALLER_DIR/compose.tls.yaml" --env-file "$INSTALLER_DIR/.env.example" --profile all config --quiet
echo "[OK] compose.yaml + low-resource + tls overlays valid"

for script in render-env.sh backup.sh postgres-backup-loop.sh restore-drill.sh setup-local-ca.sh setup-lan-dns.sh validate-ecosystem.sh; do
  sh -n "$INSTALLER_DIR/scripts/$script"
  echo "[OK] scripts/$script POSIX syntax valid"
done

LAN_SETUP_INDEX="$INSTALLER_DIR/../deploy/nginx/lan-setup/index.html"
if [ ! -f "$LAN_SETUP_INDEX" ]; then
  echo "Missing LAN onboarding page: $LAN_SETUP_INDEX" >&2
  exit 1
fi
echo "[OK] deploy/nginx/lan-setup/index.html exists"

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
