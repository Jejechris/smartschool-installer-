param(
  [ValidateSet("production", "development")]
  [string]$Environment = "production",
  [string]$SmartAssessmentPath = "",
  [string]$SmartExamPath = "",
  [switch]$EnableTls,
  [switch]$LowResource,
  [switch]$AllowInsecurePlaceholders
)

$ErrorActionPreference = "Stop"
$installerDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$smartProfileRoot = Resolve-Path (Join-Path $installerDir "..")
. (Join-Path $PSScriptRoot "lib/SmartSchool.ps1")
$smartAssessmentRoot = Resolve-SmartAssessmentPath -SmartProfileRoot $smartProfileRoot -SmartAssessmentPath $SmartAssessmentPath
$smartExamRoot = Resolve-SmartExamPath -SmartProfileRoot $smartProfileRoot -SmartExamPath $SmartExamPath
Export-ComposeEnvironment -SmartAssessmentRoot $smartAssessmentRoot -SmartExamRoot $smartExamRoot

function Require-Command($name) {
  if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
    throw "$name is required."
  }
}

function Require-File($path) {
  if (-not (Test-Path $path)) {
    throw "Missing required file: $path"
  }
}

Require-Command docker
Require-Command git

# 1. Cek Docker Engine Daemon Active
$dockerCheck = docker ps 2>&1
if ($LASTEXITCODE -ne 0) {
  throw "ERROR: Docker Engine Daemon is NOT running! Please open Docker Desktop and wait until Engine is running."
}
Write-Host "[OK] Docker Engine is running." -ForegroundColor Green

# 2. Cek Available RAM & Stack Estimation
$resourceModeDecision = "standard"
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
if ($os) {
  $freeRamMb = [math]::Round($os.FreePhysicalMemory / 1024, 0)
  $stackAllStdMb = 16064   # Total mem_limit profile 'all' Standard Mode (~16.0 GB)
  $stackAllLowMb = 7248    # Total mem_limit profile 'all' Low-Resource Mode (~7.2 GB)
  $stackMinimalMb = 4200   # Total mem_limit Core DB + Keycloak + 1 App (~4.2 GB)

  Write-Host "[INFO] RAM Available: $($freeRamMb) MB"
  Write-Host "[INFO] Stack 'all' (Standard Mode) Needs : $($stackAllStdMb) MB (~16.0 GB)"
  Write-Host "[INFO] Stack 'all' (Low-Resource) Needs  : $($stackAllLowMb) MB (~7.2 GB)"
  Write-Host "[INFO] Minimal Stack (DB+KC+1 App) Needs : $($stackMinimalMb) MB (~4.2 GB)"

  if ($freeRamMb -lt $stackMinimalMb) {
    throw "ERROR: RAM Bebas ($($freeRamMb)MB) SANGAT TIDAK CUKUP untuk instalasi apapun (Minimal butuh $($stackMinimalMb)MB free). Matikan aplikasi lain di server."
  } elseif ($freeRamMb -lt $stackAllLowMb) {
    throw "ERROR: RAM Bebas ($($freeRamMb)MB) TIDAK CUKUP bahkan untuk mode Low-Resource ($($stackAllLowMb)MB). Tutup aplikasi lain atau install produk satu per satu secara manual."
  } elseif ($freeRamMb -lt $stackAllStdMb) {
    $resourceModeDecision = "low"
    Write-Host "[OK] Available RAM ($($freeRamMb)MB) -> AUTO-SWITCH TO LOW-RESOURCE MODE (compose.low-resource.yaml)." -ForegroundColor Yellow
  } else {
    $resourceModeDecision = "standard"
    Write-Host "[OK] Available RAM ($($freeRamMb)MB) is sufficient for full ecosystem in Standard Mode!" -ForegroundColor Green
  }
}
Set-Content -Path (Join-Path $installerDir ".resource-mode") -Value $resourceModeDecision

# 3. Cek Port Conflicts
$portsToCheck = @(80, 443, 5432, 6379, 9000)
$occupied = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $_.LocalPort -in $portsToCheck }
if ($occupied) {
  foreach ($conn in $occupied) {
    Write-Warning "Port $($conn.LocalPort) is currently IN USE by process PID $($conn.OwningProcess)!"
  }
  throw "Port conflict detected! Please stop processes using required ports before continuing."
} else {
  Write-Host "[OK] Required ports (80, 443, 5432, 6379, 9000) are free." -ForegroundColor Green
}

Require-File (Join-Path $installerDir "compose.yaml")
Require-File (Join-Path $installerDir ".env")
Require-File (Join-Path $smartProfileRoot ".env.production")
Require-File (Join-Path $smartAssessmentRoot ".env.production")
Require-File (Join-Path $smartExamRoot ".env.production")
Require-File (Join-Path $installerDir "keycloak/import/smartschool-realm.json")
Require-File (Join-Path $installerDir "keycloak/themes/smartschool/login/theme.properties")

if ($EnableTls) {
  Require-File (Join-Path $installerDir "compose.tls.yaml")
  Require-File (Join-Path $installerDir "certs/smartschool.crt")
  Require-File (Join-Path $installerDir "certs/smartschool.key")
}

if ($LowResource) {
  Require-File (Join-Path $installerDir "compose.low-resource.yaml")
}

if ($Environment -eq "production" -and -not $EnableTls) {
  throw "Production preflight requires -EnableTls. Use -Environment development for local HTTP staging only."
}

if ($Environment -eq "production") {
  Assert-ProductionEnv `
    -InstallerEnvPath (Join-Path $installerDir ".env") `
    -SmartProfileEnvPath (Join-Path $smartProfileRoot ".env.production") `
    -SmartAssessmentEnvPath (Join-Path $smartAssessmentRoot ".env.production") `
    -SmartExamEnvPath (Join-Path $smartExamRoot ".env.production") `
    -EnableTls:$EnableTls
} elseif (-not $AllowInsecurePlaceholders) {
  Assert-NoPlaceholders (Join-Path $installerDir ".env")
  Assert-NoPlaceholders (Join-Path $smartProfileRoot ".env.production")
  Assert-NoPlaceholders (Join-Path $smartAssessmentRoot ".env.production")
  Assert-NoPlaceholders (Join-Path $smartExamRoot ".env.production")
}

$drive = Get-PSDrive -Name ((Resolve-Path $installerDir).Path.Substring(0,1)) -ErrorAction SilentlyContinue
if ($drive -and $drive.Free -lt 20GB) {
  Write-Warning "Disk free space is below 20GB. Production schools should keep enough space for uploads, logs, and backups."
}

Push-Location $installerDir
try {
  docker compose -f compose.yaml config --quiet
  if ($EnableTls) {
    docker compose -f compose.yaml -f compose.tls.yaml config --quiet
  }
  if ($LowResource) {
    docker compose -f compose.yaml -f compose.low-resource.yaml config --quiet
  }
  if ($EnableTls -and $LowResource) {
    docker compose -f compose.yaml -f compose.tls.yaml -f compose.low-resource.yaml config --quiet
  }
}
finally {
  Pop-Location
}

Write-Host "Preflight OK."
