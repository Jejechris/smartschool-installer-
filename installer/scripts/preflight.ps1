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
