# Compact Env and Resource Profile

For on-premise school installs, treat `installer/.env` as the only file operators normally edit.

The older per-app env files still exist because each framework expects one, but Docker Compose overrides the important production values from `installer/.env`:

- database passwords and service URLs
- Keycloak hostnames
- SmartProfile, SmartAssessment, and SmartExam webhook secrets
- SmartExam compact JSON packs
- SmartAssessment `APP_KEY`

## Required Installer Values

```env
POSTGRES_PASSWORD=...
SMARTPROFILE_DB_PASSWORD=...
SMARTASSESSMENT_DB_PASSWORD=...
SMARTEXAM_DB_PASSWORD=...
KEYCLOAK_DB_PASSWORD=...
KEYCLOAK_ADMIN_PASSWORD=...
KEYCLOAK_SMARTASSESSMENT_CLIENT_SECRET=...
SMARTASSESSMENT_APP_KEY=base64:...
SMARTSCHOOL_WEBHOOK_SECRET=...
SMARTEXAM_NEXTAUTH_SECRET=...
SMARTEXAM_CRON_SECRET=...
SMARTEXAM_BACKUP_ENCRYPTION_KEY=...
RESEND_API_KEY=...
```

## Hostnames

```env
SMARTPROFILE_HOSTNAME=smartprofile.school.local
SMARTASSESSMENT_HOSTNAME=smartassessment.school.local
SMARTEXAM_HOSTNAME=smartexam.school.local
AUTH_HOSTNAME=auth.school.local
API_HOSTNAME=api.school.local
```

## Recommended First Run

Use low resource mode first, then raise limits only after real monitoring says it is needed:

```powershell
.\scripts\install.ps1 -Environment production -EnableTls -LowResource
```

This caps the heaviest services:

- PostgreSQL: 2 GB
- Keycloak: 1.5 GB
- SmartAssessment PHP-FPM: 1.5 GB
- SmartExam Next.js: 1 GB
- SmartProfile API: 768 MB
- Redis: 384 MB

That shape is deliberately conservative for an 8-16 GB school server.
