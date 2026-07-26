# ==============================================================================
# SmartSchool Exam-Day Dedicated Mode Utility (Windows PowerShell)
# Usage:
#   .\installer\scripts\exam-day.ps1 -Action enable
#   .\installer\scripts\exam-day.ps1 -Action disable
# ==============================================================================
[CmdletBinding()]
param(
  [ValidateSet("enable", "disable", "status")]
  [string]$Action = "status"
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$installerDir = Resolve-Path (Join-Path $scriptDir "..")

Push-Location $installerDir
try {
  $composeFiles = @("-f", "compose.yaml")
  $resourceFile = Join-Path $installerDir ".resource-mode"
  if ((Test-Path $resourceFile) -and ((Get-Content $resourceFile) -eq "low")) {
    $composeFiles += @("-f", "compose.low-resource.yaml")
  }

  switch ($Action) {
    "enable" {
      Write-Host "======================================================================" -ForegroundColor Cyan
      Write-Host " 🎯 MENGAKTIFKAN MODE DEDICATED HARI UJIAN (EXAM-DAY MODE)" -ForegroundColor Cyan
      Write-Host "======================================================================" -ForegroundColor Cyan
      Write-Host "Menghentikan service non-esensial (SmartAssessment, SmartChat, SmartTrinity)..."
      docker compose @composeFiles stop smartassessment-app smartassessment-worker smartassessment-nginx smartchat-server smartchat-web smarttrinity
      Write-Host "[OK] EXAM-DAY MODE AKTIF! SmartExam & DB berjalan dengan headroom RAM maksimal." -ForegroundColor Green
      Write-Host "Jalankan '.\installer\scripts\exam-day.ps1 -Action disable' setelah ujian selesai."
    }
    "disable" {
      Write-Host "======================================================================" -ForegroundColor Cyan
      Write-Host " 🔄 MENONAKTIFKAN MODE EXAM-DAY (NORMAL ECOSYSTEM MODE)" -ForegroundColor Cyan
      Write-Host "======================================================================" -ForegroundColor Cyan
      Write-Host "Menyalakan kembali seluruh service ekosistem..."
      docker compose @composeFiles start
      Write-Host "[OK] ECOSYSTEM MODE NORMAL AKTIF!" -ForegroundColor Green
    }
    "status" {
      Write-Host "======================================================================" -ForegroundColor Cyan
      Write-Host " 📌 STATUS CONTAINER EXAM-DAY SMARTSCHOOL" -ForegroundColor Cyan
      Write-Host "======================================================================" -ForegroundColor Cyan
      docker compose @composeFiles ps
    }
  }
}
finally {
  Pop-Location
}
