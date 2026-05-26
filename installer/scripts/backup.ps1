param(
  [string]$Label = "manual",
  [switch]$IncludeVolumes,
  [int]$RetentionDays = 14
)

$ErrorActionPreference = "Stop"
$composeDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$backupDir = Join-Path $composeDir "backups"
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$safeLabel = ($Label -replace "[^a-zA-Z0-9_.-]", "-").Trim("-")
if ([string]::IsNullOrWhiteSpace($safeLabel)) { $safeLabel = "manual" }

New-Item -ItemType Directory -Force -Path $backupDir | Out-Null

function Invoke-Checked {
  param([scriptblock]$Command)
  & $Command
  if ($LASTEXITCODE -ne 0) {
    throw "Command failed with exit code $LASTEXITCODE."
  }
}

function Assert-BackupFile {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) { throw "Backup file was not created: $Path" }
  $item = Get-Item -LiteralPath $Path
  if ($item.Length -le 0) { throw "Backup file is empty: $Path" }
  $hash = Get-FileHash -Algorithm SHA256 -LiteralPath $Path
  "$($hash.Hash)  $([System.IO.Path]::GetFileName($Path))" | Set-Content -Path "$Path.sha256"
}

Push-Location $composeDir
try {
  Invoke-Checked { docker compose ps postgres | Out-Null }

  $profileDump = Join-Path $backupDir "smartprofile-$safeLabel-$stamp.dump"
  $assessmentDump = Join-Path $backupDir "smartassessment-$safeLabel-$stamp.dump"
  $examDump = Join-Path $backupDir "smartexam-$safeLabel-$stamp.dump"
  $keycloakDump = Join-Path $backupDir "keycloak-$safeLabel-$stamp.dump"
  $profileTmp = "/tmp/smartprofile-$safeLabel-$stamp.dump"
  $assessmentTmp = "/tmp/smartassessment-$safeLabel-$stamp.dump"
  $examTmp = "/tmp/smartexam-$safeLabel-$stamp.dump"
  $keycloakTmp = "/tmp/keycloak-$safeLabel-$stamp.dump"

  Write-Host "Creating SmartProfile database backup: $profileDump"
  Invoke-Checked { docker compose exec -T postgres pg_dump -U smartschool -d smartprofile -Fc -f $profileTmp }
  Invoke-Checked { docker compose cp "postgres:$profileTmp" $profileDump }
  Invoke-Checked { docker compose exec -T postgres rm -f $profileTmp }
  Assert-BackupFile $profileDump

  Write-Host "Creating SmartAssessment database backup: $assessmentDump"
  Invoke-Checked { docker compose exec -T postgres pg_dump -U smartschool -d smartassessment -Fc -f $assessmentTmp }
  Invoke-Checked { docker compose cp "postgres:$assessmentTmp" $assessmentDump }
  Invoke-Checked { docker compose exec -T postgres rm -f $assessmentTmp }
  Assert-BackupFile $assessmentDump

  Write-Host "Creating SmartExam database backup: $examDump"
  Invoke-Checked { docker compose exec -T postgres pg_dump -U smartschool -d smartexam -Fc -f $examTmp }
  Invoke-Checked { docker compose cp "postgres:$examTmp" $examDump }
  Invoke-Checked { docker compose exec -T postgres rm -f $examTmp }
  Assert-BackupFile $examDump

  Write-Host "Creating Keycloak database backup: $keycloakDump"
  Invoke-Checked { docker compose exec -T postgres pg_dump -U smartschool -d keycloak -Fc -f $keycloakTmp }
  Invoke-Checked { docker compose cp "postgres:$keycloakTmp" $keycloakDump }
  Invoke-Checked { docker compose exec -T postgres rm -f $keycloakTmp }
  Assert-BackupFile $keycloakDump

  if ($IncludeVolumes) {
    $volumeManifest = Join-Path $backupDir "volumes-$safeLabel-$stamp.txt"
    Invoke-Checked { docker compose config --volumes | Set-Content -Path $volumeManifest }
    Write-Host "Volume manifest written: $volumeManifest"
  }

  Get-ChildItem -LiteralPath $backupDir -File -Filter "*.dump" |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$RetentionDays) } |
    Remove-Item -Force

  $summary = [ordered]@{
    label = $safeLabel
    timestamp = $stamp
    files = @($profileDump, $assessmentDump, $examDump, $keycloakDump)
  } | ConvertTo-Json -Depth 4
  $summaryPath = Join-Path $backupDir "backup-$safeLabel-$stamp.json"
  $summary | Set-Content -Path $summaryPath
  Write-Host "Backup summary written: $summaryPath"
  Write-Host "Backup complete."
}
finally {
  Pop-Location
}
