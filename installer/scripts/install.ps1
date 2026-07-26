param(
  [ValidateSet("production", "development")]
  [string]$Environment = "production",
  [string]$SmartAssessmentPath = "",
  [string]$SmartExamPath = "",
  [string]$SmartChatPath = "",
  [switch]$EnableTls,
  [switch]$LowResource,
  [switch]$AllowInsecurePlaceholders,
  [switch]$SkipBuild,
  [switch]$SkipMigrate
)

$ErrorActionPreference = "Stop"
$composeDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$smartProfileRoot = Resolve-Path (Join-Path $composeDir "..")
. (Join-Path $PSScriptRoot "lib/SmartSchool.ps1")
$smartAssessmentRoot = Resolve-SmartAssessmentPath -SmartProfileRoot $smartProfileRoot -SmartAssessmentPath $SmartAssessmentPath
$smartExamRoot = Resolve-SmartExamPath -SmartProfileRoot $smartProfileRoot -SmartExamPath $SmartExamPath
$smartChatRoot = Resolve-SmartChatPath -SmartProfileRoot $smartProfileRoot -SmartChatPath $SmartChatPath
Export-ComposeEnvironment -SmartAssessmentRoot $smartAssessmentRoot -SmartExamRoot $smartExamRoot -SmartChatRoot $smartChatRoot

function Require-Command($name) {
  if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
    throw "$name is required. Install it first, then rerun this script."
  }
}

function Copy-Example($source, $target) {
  if (-not (Test-Path $target)) {
    Copy-Item $source $target
    Write-Host "Created $target from example. Review secrets before production."
  }
}

Copy-Example (Join-Path $composeDir ".env.example") (Join-Path $composeDir ".env")
Copy-Example (Join-Path $smartProfileRoot ".env.production.example") (Join-Path $smartProfileRoot ".env.production")
Copy-Example (Join-Path $smartAssessmentRoot ".env.production.example") (Join-Path $smartAssessmentRoot ".env.production")
Copy-Example (Join-Path $smartExamRoot ".env.production.example") (Join-Path $smartExamRoot ".env.production")
Copy-Example (Join-Path $smartChatRoot ".env.example") (Join-Path $smartChatRoot "apps/server/.env")
Copy-Example (Join-Path $smartChatRoot ".env.example") (Join-Path $smartChatRoot "apps/web/.env.local")

$schoolEnvPath = Join-Path $composeDir "school.env"
if (-not (Test-Path $schoolEnvPath)) { $schoolEnvPath = Join-Path $composeDir ".env.school.example" }
Render-SchoolEnv -InstallerDir $composeDir -SchoolEnvPath $schoolEnvPath

Set-EnvValue (Join-Path $composeDir ".env") "SMARTASSESSMENT_PATH" $smartAssessmentRoot
Set-EnvValue (Join-Path $composeDir ".env") "SMARTEXAM_PATH" $smartExamRoot
Set-EnvValue (Join-Path $composeDir ".env") "SMARTCHAT_PATH" $smartChatRoot

if ($SkipBuild) {
  Write-Host "Env bootstrap complete. Review the generated env files before running the full install."
  return
}

Require-Command docker

Write-Host "Running automated preflight validation check..."
& (Join-Path $PSScriptRoot "preflight.ps1") -Environment $Environment -SmartAssessmentPath $smartAssessmentRoot -SmartExamPath $smartExamRoot -EnableTls:$EnableTls -LowResource:$LowResource -AllowInsecurePlaceholders:$AllowInsecurePlaceholders

# Inherit resource mode decision from preflight single source of truth
$resourceModeFile = Join-Path $composeDir ".resource-mode"
if (Test-Path $resourceModeFile) {
  $decidedMode = (Get-Content $resourceModeFile -ErrorAction SilentlyContinue).Trim()
  if ($decidedMode -eq "low" -and -not $PSBoundParameters.ContainsKey("LowResource")) {
    Write-Host "[AUTO-SWITCH] Low-resource mode enabled based on Preflight single source of truth decision." -ForegroundColor Yellow
    $LowResource = $true
  }
}

if ($Environment -eq "production" -and -not $EnableTls) {
  throw "Production install requires -EnableTls. Use -Environment development for local HTTP staging only."
}

$composeFiles = Get-ComposeFiles -EnableTls:$EnableTls -LowResource:$LowResource

if ($EnableTls) {
  $cert = Join-Path $composeDir "certs/smartschool.crt"
  $key = Join-Path $composeDir "certs/smartschool.key"
  if (-not ((Test-Path $cert) -and (Test-Path $key))) {
    throw "TLS requested, but certs/smartschool.crt and certs/smartschool.key are missing."
  }
  Set-EnvValue (Join-Path $composeDir ".env") "EDGE_CONF" "../deploy/nginx/edge-tls.conf"
  Set-EnvValue (Join-Path $composeDir ".env") "PUBLIC_SCHEME" "https"
  $env:EDGE_CONF = "../deploy/nginx/edge-tls.conf"
  $env:PUBLIC_SCHEME = "https"
}

if ($Environment -eq "production") {
  Assert-ProductionEnv `
    -InstallerEnvPath (Join-Path $composeDir ".env") `
    -SmartProfileEnvPath (Join-Path $smartProfileRoot ".env.production") `
    -SmartAssessmentEnvPath (Join-Path $smartAssessmentRoot ".env.production") `
    -SmartExamEnvPath (Join-Path $smartExamRoot ".env.production") `
    -EnableTls:$EnableTls
} elseif (-not $AllowInsecurePlaceholders) {
  Assert-NoPlaceholders (Join-Path $composeDir ".env")
  Assert-NoPlaceholders (Join-Path $smartProfileRoot ".env.production")
  Assert-NoPlaceholders (Join-Path $smartAssessmentRoot ".env.production")
  Assert-NoPlaceholders (Join-Path $smartExamRoot ".env.production")
}

Push-Location $composeDir
try {
  Write-Host "[INFO] Starting Docker containers..."
  try {
    if ($SkipBuild) {
      docker compose @composeFiles up -d
    } else {
      docker compose @composeFiles up -d --build
    }
  } catch {
    Write-Host ""
    Write-Host "❌ ERROR SAAT MENJALANKAN DOCKER COMPOSE UP:" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host ""
    Write-Host "💡 PANDUAN SOLUSI RAMAH OPERATOR SEKOLAH:" -ForegroundColor Yellow
    Write-Host "  • Port Bentrok   : Pastikan port 80, 443, 5432, 6379, dan 9000 tidak dipakai aplikasi lain (Apache, XAMPP)."
    Write-Host "  • Connection     : Pastikan koneksi internet aktif untuk mendownload image."
    Write-Host "  • Pemulihan Aman : Jalankan 'docker compose down --remove-orphans' untuk membersihkan kontainer setengah jadi."
    throw $_
  }

  if (-not $SkipMigrate) {
    docker compose @composeFiles exec -T smartassessment-app php artisan migrate --force
    docker compose @composeFiles exec -T smartassessment-app php artisan db:seed --force
    docker compose @composeFiles exec -T smartassessment-app php artisan storage:link
    docker compose @composeFiles exec -T smartassessment-app php artisan optimize
    docker compose @composeFiles exec -T smartexam-web npx prisma db seed
    docker compose @composeFiles exec -T smartprofile-api node prisma/seed.mjs
  }

  docker compose @composeFiles ps

  # KATEGORI 8 — VALIDASI PASCA-INSTALASI OTOMATIS (SELF-CHECK)
  Write-Host "[INFO] Running automated post-install health check (Self-Check)..."
  $healthScript = Join-Path $PSScriptRoot "health.ps1"
  if (Test-Path $healthScript) {
    try {
      & $healthScript -Environment $Environment -SmartAssessmentPath $smartAssessmentRoot -SmartExamPath $smartExamRoot -EnableTls:$EnableTls -AllowInsecurePlaceholders:$AllowInsecurePlaceholders
      Write-Host "[SUCCESS] SmartSchool Installation & Health Check Complete!" -ForegroundColor Green
    } catch {
      Write-Warning "Health check detected degraded services. Please review container status using 'docker compose ps'."
    }
  } else {
    Write-Host "[SUCCESS] SmartSchool Installation Complete!" -ForegroundColor Green
  }
}
finally {
  Pop-Location
}
