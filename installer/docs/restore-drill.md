# Restore Drill Runbook

Use this procedure before a school server is declared production-ready. A restore drill proves that backup files are not just present, but can actually be restored into PostgreSQL.

## Requirements

- Docker Engine is installed and running.
- Docker Compose v2 is available through `docker compose`.
- The SmartSchool stack has been installed at least once.
- Backup files exist under `SmartProfile/installer/backups`.
- Each `.dump` file has a matching `.sha256` checksum.
- Run this on a staging/test server or a production server only when you are restoring into the temporary drill container.

Never use `restore.ps1` against the real production database unless you intentionally want to replace current data and have explicit approval.

## Create A Backup

```powershell
cd C:\SmartSchool\SmartProfile\installer
.\scripts\backup.ps1 -Label restore-drill
```

Expected evidence:

- `backups\smartprofile-restore-drill-YYYYMMDD-HHMMSS.dump`
- `backups\smartprofile-restore-drill-YYYYMMDD-HHMMSS.dump.sha256`
- `backups\smartassessment-restore-drill-YYYYMMDD-HHMMSS.dump`
- `backups\smartassessment-restore-drill-YYYYMMDD-HHMMSS.dump.sha256`
- `backups\keycloak-restore-drill-YYYYMMDD-HHMMSS.dump`
- `backups\keycloak-restore-drill-YYYYMMDD-HHMMSS.dump.sha256`
- `backups\backup-restore-drill-YYYYMMDD-HHMMSS.json`

## Run Restore Drill

Run each database dump into a temporary PostgreSQL container:

```powershell
.\scripts\restore-drill.ps1 -Database smartprofile -Dump .\backups\smartprofile-restore-drill-YYYYMMDD-HHMMSS.dump
.\scripts\restore-drill.ps1 -Database smartassessment -Dump .\backups\smartassessment-restore-drill-YYYYMMDD-HHMMSS.dump
.\scripts\restore-drill.ps1 -Database keycloak -Dump .\backups\keycloak-restore-drill-YYYYMMDD-HHMMSS.dump
```

Validate dump metadata without starting Docker restore:

```powershell
.\scripts\restore-drill.ps1 -Database smartassessment -Dump .\backups\smartassessment-restore-drill-YYYYMMDD-HHMMSS.dump -DryRun
```

For a production TLS stack, also run the normal stack health check after the temporary restore:

```powershell
.\scripts\restore-drill.ps1 -Database smartassessment -Dump .\backups\smartassessment-restore-drill-YYYYMMDD-HHMMSS.dump -RunStackHealthCheck -EnableTls
```

Use `-SkipHealthCheck` only when the temporary restore is being validated before the full stack is started. A production acceptance run should include health check evidence.

Expected output:

- `Restore drill completed for smartprofile dump.`
- `Restore drill completed for smartassessment dump.`
- `Restore drill completed for keycloak dump.`
- Health check shows SmartProfile, SmartAssessment, Keycloak, PostgreSQL, Redis, and queue worker are reachable.

## Run Health Check

```powershell
.\scripts\health.ps1 -EnableTls
```

For a non-TLS development/staging server:

```powershell
.\scripts\health.ps1
```

## Failure Handling

- If Docker is missing, install Docker Engine/Desktop and retry.
- If checksum fails, discard the backup and create a new one. Do not restore it.
- If `pg_restore` fails, save the log and create a fresh backup before another maintenance window.
- If health check fails after the drill, inspect containers with `docker compose ps` and logs with `docker compose logs --tail=200 <service>`.

## Real Restore Warning

The temporary restore drill does not overwrite production. A real restore does:

```powershell
.\scripts\restore.ps1 `
  -SmartProfileDump .\backups\smartprofile-restore-drill-YYYYMMDD-HHMMSS.dump `
  -SmartAssessmentDump .\backups\smartassessment-restore-drill-YYYYMMDD-HHMMSS.dump `
  -KeycloakDump .\backups\keycloak-restore-drill-YYYYMMDD-HHMMSS.dump `
  -YesIUnderstandDataWillBeReplaced
```

Only run the real restore after confirming data overwrite is intended.
