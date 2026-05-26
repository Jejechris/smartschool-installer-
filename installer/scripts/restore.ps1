param(
  [string]$SmartProfileDump,
  [string]$SmartAssessmentDump,
  [string]$SmartExamDump,
  [string]$KeycloakDump,
  [ValidateSet("all", "smartprofile", "smartassessment", "smartexam", "keycloak")]
  [string]$Database = "all",
  [switch]$YesIUnderstandDataWillBeReplaced
)

$ErrorActionPreference = "Stop"
if (-not $YesIUnderstandDataWillBeReplaced) {
  throw "Restore replaces current databases. Rerun with -YesIUnderstandDataWillBeReplaced."
}

function Assert-RestoreDump {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) { throw "Missing restore dump: $Path" }
  $item = Get-Item -LiteralPath $Path
  if ($item.Length -le 0) { throw "Restore dump is empty: $Path" }
  $checksum = "$Path.sha256"
  if (Test-Path -LiteralPath $checksum) {
    $expected = ((Get-Content -LiteralPath $checksum -Raw) -split "\s+")[0]
    $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash
    if ($expected -ne $actual) { throw "Checksum mismatch for $Path." }
  } else {
    Write-Warning "Checksum file not found for $Path. Restore will continue only because the dump itself exists and is non-empty."
  }
}

function Invoke-Checked {
  param([scriptblock]$Command)
  & $Command
  if ($LASTEXITCODE -ne 0) {
    throw "Command failed with exit code $LASTEXITCODE."
  }
}

if ($Database -in @("all", "smartprofile")) {
  if ([string]::IsNullOrWhiteSpace($SmartProfileDump)) { throw "-SmartProfileDump is required for this restore." }
  Assert-RestoreDump $SmartProfileDump
}
if ($Database -in @("all", "smartassessment")) {
  if ([string]::IsNullOrWhiteSpace($SmartAssessmentDump)) { throw "-SmartAssessmentDump is required for this restore." }
  Assert-RestoreDump $SmartAssessmentDump
}
if ($Database -in @("all", "smartexam")) {
  if ([string]::IsNullOrWhiteSpace($SmartExamDump)) { throw "-SmartExamDump is required for this restore." }
  Assert-RestoreDump $SmartExamDump
}
if ($Database -in @("all", "keycloak")) {
  if ([string]::IsNullOrWhiteSpace($KeycloakDump)) { throw "-KeycloakDump is required for this restore." }
  Assert-RestoreDump $KeycloakDump
}

$composeDir = Resolve-Path (Join-Path $PSScriptRoot "..")

Push-Location $composeDir
try {
  Invoke-Checked { docker compose stop smartprofile-api smartassessment-app smartassessment-worker smartexam-web keycloak }

  if ($Database -in @("all", "smartprofile")) {
    Invoke-Checked { docker compose cp $SmartProfileDump postgres:/tmp/smartprofile-restore.dump }
    Invoke-Checked { docker compose exec -T postgres sh -c "dropdb -U smartschool --if-exists smartprofile && createdb -U smartschool smartprofile && pg_restore -U smartschool -d smartprofile --clean --if-exists /tmp/smartprofile-restore.dump && rm -f /tmp/smartprofile-restore.dump" }
  }

  if ($Database -in @("all", "smartassessment")) {
    Invoke-Checked { docker compose cp $SmartAssessmentDump postgres:/tmp/smartassessment-restore.dump }
    Invoke-Checked { docker compose exec -T postgres sh -c "dropdb -U smartschool --if-exists smartassessment && createdb -U smartschool smartassessment && pg_restore -U smartschool -d smartassessment --clean --if-exists /tmp/smartassessment-restore.dump && rm -f /tmp/smartassessment-restore.dump" }
  }

  if ($Database -in @("all", "smartexam")) {
    Invoke-Checked { docker compose cp $SmartExamDump postgres:/tmp/smartexam-restore.dump }
    Invoke-Checked { docker compose exec -T postgres sh -c "dropdb -U smartschool --if-exists smartexam && createdb -U smartschool smartexam && pg_restore -U smartschool -d smartexam --clean --if-exists /tmp/smartexam-restore.dump && rm -f /tmp/smartexam-restore.dump" }
  }

  if ($Database -in @("all", "keycloak")) {
    Invoke-Checked { docker compose cp $KeycloakDump postgres:/tmp/keycloak-restore.dump }
    Invoke-Checked { docker compose exec -T postgres sh -c "dropdb -U smartschool --if-exists keycloak && createdb -U smartschool keycloak && pg_restore -U smartschool -d keycloak --clean --if-exists /tmp/keycloak-restore.dump && rm -f /tmp/keycloak-restore.dump" }
  }

  Invoke-Checked { docker compose up -d }
  Invoke-Checked { docker compose exec -T smartassessment-app php artisan migrate --force }
  Invoke-Checked { docker compose exec -T smartassessment-app php artisan optimize }
  Invoke-Checked { docker compose ps }
  Write-Host "Restore complete."
}
finally {
  Pop-Location
}
