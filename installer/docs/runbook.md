# SmartSchool On-Premise Installer Runbook

This runbook wraps the SmartProfile + SmartAssessment Docker Compose stack into repeatable operator steps for a school server.

## Stage 1 - Prepare

Recommended folder layout:

```text
C:\SmartSchool\SmartProfile
C:\SmartSchool\SmartAssessment
```

The SmartAssessment folder may also be named `smartassestment` when cloned from a repository with that spelling. The scripts auto-detect both names; if your layout is different, set `SMARTASSESSMENT_PATH` in `SmartProfile\installer\.env` or pass `-SmartAssessmentPath C:\path\to\SmartAssessment`.

or on Linux:

```text
/opt/smartschool/SmartProfile
/opt/smartschool/SmartAssessment
```

Required software:

- Docker Desktop or Docker Engine with Compose v2.
- Git, when using remote update from GitHub.
- PowerShell 7 on Windows Server is recommended.

Create env files:

```powershell
cd C:\SmartSchool\SmartProfile\installer
.\scripts\install.ps1 -Environment development -AllowInsecurePlaceholders -SkipBuild -SkipMigrate
```

Then edit:

- `SmartProfile\.env.production`
- `SmartAssessment\.env.production`
- `SmartProfile\installer\.env`

Do not keep `change_me`, `replace_with`, or `re_replace_me` values for production.

Validate before installing production:

```powershell
.\scripts\preflight.ps1 -Environment production -EnableTls
```

## Stage 2 - First Install

HTTP development/staging install:

```powershell
cd C:\SmartSchool\SmartProfile\installer
.\scripts\install.ps1 -Environment development
```

Low-resource server install:

```powershell
.\scripts\install.ps1 -Environment production -EnableTls -LowResource
```

TLS production install:

```powershell
cd C:\SmartSchool\SmartProfile\installer
.\scripts\install.ps1 -Environment production -EnableTls
```

Low-resource HTTPS install:

```powershell
.\scripts\install.ps1 -EnableTls -LowResource
```

For TLS, place these files first:

```text
SmartProfile\installer\certs\smartschool.crt
SmartProfile\installer\certs\smartschool.key
```

The certificate must cover:

- `smartprofile.school.local`
- `smartassessment.school.local`
- `auth.school.local`
- `api.school.local`

TLS mode uses `compose.tls.yaml`, so port 443 is only opened when `-EnableTls` is used.

For internal school TLS, create a school CA, issue one certificate with Subject Alternative Names for `smartprofile.school.local`, `smartassessment.school.local`, `auth.school.local`, and `api.school.local`, install the root CA on managed devices, then place the server certificate and key in `SmartProfile\installer\certs`.

Generate each production secret with:

```powershell
[Convert]::ToBase64String((1..48 | ForEach-Object { Get-Random -Maximum 256 }))
```

Production requires `AUTH_PROVIDER=keycloak`, `NODE_ENV=production`, `APP_ENV=production`, `APP_DEBUG=false`, `PUBLIC_SCHEME=https`, `COOKIE_SECURE=true`, `SESSION_SECURE_COOKIE=true`, and a strong `SMARTASSESSMENT_WEBHOOK_SECRET`.

## Stage 3 - Backup And Restore

Manual backup before maintenance:

```powershell
cd C:\SmartSchool\SmartProfile\installer
.\scripts\backup.ps1 -Label before-maintenance
```

Each dump must have a matching `.sha256` checksum. If a dump or checksum is missing, do not start maintenance.

Restore:

```powershell
cd C:\SmartSchool\SmartProfile\installer
.\scripts\restore.ps1 `
  -SmartProfileDump .\backups\smartprofile-before-maintenance-YYYYMMDD-HHMMSS.dump `
  -SmartAssessmentDump .\backups\smartassessment-before-maintenance-YYYYMMDD-HHMMSS.dump `
  -KeycloakDump .\backups\keycloak-before-maintenance-YYYYMMDD-HHMMSS.dump `
  -YesIUnderstandDataWillBeReplaced
```

Restore drill to a temporary container:

```powershell
.\scripts\restore-drill.ps1 -Database smartassessment -Dump .\backups\smartassessment-before-maintenance-YYYYMMDD-HHMMSS.dump
```

Production readiness requires a documented restore drill for all three databases:

```powershell
.\scripts\restore-drill.ps1 -Database smartprofile -Dump .\backups\smartprofile-before-maintenance-YYYYMMDD-HHMMSS.dump
.\scripts\restore-drill.ps1 -Database smartassessment -Dump .\backups\smartassessment-before-maintenance-YYYYMMDD-HHMMSS.dump
.\scripts\restore-drill.ps1 -Database keycloak -Dump .\backups\keycloak-before-maintenance-YYYYMMDD-HHMMSS.dump
.\scripts\health.ps1 -EnableTls
```

Detailed restore-drill steps live in `docs/restore-drill.md`.

The always-on `backup` service also creates daily dumps under:

```text
SmartProfile\installer\backups
```

Copy this folder to an external disk or NAS.

## Stage 4 - Remote Update From GitHub

Normal update:

```powershell
cd C:\SmartSchool\SmartProfile\installer
.\scripts\update.ps1 -Branch main
```

For smaller servers:

```powershell
.\scripts\update.ps1 -Branch main -LowResource
```

What it does:

- Creates a pre-update PostgreSQL backup.
- Verifies the backup produced non-empty dump files.
- Pulls latest `main` from GitHub for SmartProfile and SmartAssessment.
- Rebuilds containers.
- Runs SmartAssessment migrations and optimization.
- Shows container status.

If the server has intentional local changes:

```powershell
.\scripts\update.ps1 -Branch main -AllowDirty
```

For HTTPS production:

```powershell
.\scripts\update.ps1 -Branch main -EnableTls
```

For a deeper rebuild after dependency or Dockerfile changes:

```powershell
.\scripts\update.ps1 -Branch main -NoBuildCache
```

Health check:

```powershell
.\scripts\health.ps1
```

Production load smoke from the server or an operator workstation:

```powershell
$env:LOAD_SMARTPROFILE_URL='https://smartprofile.school.local'
$env:LOAD_SMARTASSESSMENT_URL='https://smartassessment.school.local'
$env:LOAD_USERS='100'
$env:LOAD_REQUESTS_PER_USER='5'
$env:LOAD_CONCURRENCY_LIMIT='50'
$env:LOAD_WARMUP_REQUESTS='10'
node C:\SmartSchool\SmartProfile\scripts\load-smoke.mjs

$env:LOAD_USERS='300'
$env:LOAD_REQUESTS_PER_USER='3'
$env:LOAD_CONCURRENCY_LIMIT='75'
node C:\SmartSchool\SmartProfile\scripts\load-smoke.mjs
```

If SmartAssessment fails under load, check the stack in this order:

- `docker compose ps smartassessment-nginx smartassessment-app smartassessment-worker`
- `docker compose logs --tail=200 smartassessment-nginx smartassessment-app`
- PHP-FPM worker capacity in `SmartAssessment/deploy/php/www.conf`
- Redis health and queue worker status
- PostgreSQL connection count and CPU/RAM pressure
- whether Laravel config/cache has been optimized

The production Nginx container answers `/ecosystem-health` directly to keep public readiness checks cheap under load. Application-level health still runs through `health.ps1`.

Queue worker operations:

```powershell
docker compose exec smartassessment-app php artisan queue:failed
docker compose exec smartassessment-app php artisan queue:retry all
docker compose exec smartassessment-app php artisan queue:flush
```

Webhook integrators must sign exam results:

```text
X-SmartSchool-Timestamp: <unix timestamp>
X-SmartSchool-Signature: sha256=<hmac_sha256(timestamp + "." + raw_json_body, SMARTASSESSMENT_WEBHOOK_SECRET)>
```

Requests older than five minutes are rejected.

## Linux Shortcuts

Linux servers can use:

```sh
cd /opt/smartschool/SmartProfile/installer
sh scripts/install.sh
sh scripts/update.sh main
sh scripts/backup.sh before-maintenance
```

The PowerShell scripts are more defensive and are preferred on Windows.

## Remote Operation Notes

- Use GitHub as the source of truth for release updates.
- Keep school-specific secrets only in `.env.production` and `installer/.env`.
- Do not commit real `.env` files.
- Always run `backup.ps1` before large imports or upgrades.
- Test restore at least once before real school rollout.
- Keep a UPS on the server; sudden power loss during database writes is one of the most common on-premise risks.
