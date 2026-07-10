param(
  [string]$InstallRoot = "C:\SmartSchool",
  [string]$Branch = "main",
  [string]$SmartProfileRepo = "https://github.com/Jejechris/SmartProfile.git",
  [string]$SmartAssessmentRepo = "https://github.com/Jejechris/smartassestment.git",
  [string]$SmartExamRepo = "https://github.com/Jejechris/smartexam.git",
  [string]$SmartChatRepo = "https://github.com/Jejechris/smartchat.git",
  [ValidateSet("production", "development")]
  [string]$Environment = "production",
  [switch]$EnableTls,
  [switch]$LowResource,
  [switch]$NoInstall,
  [switch]$AllowInsecurePlaceholders
)

$ErrorActionPreference = "Stop"

function Require-Command($name) {
  if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
    throw "$name is required. Install it first, then rerun this bootstrap."
  }
}

function Clone-Or-Update($repo, $path, $branch) {
  if (Test-Path -LiteralPath $path -PathType Container) {
    Write-Host "Updating $path"
    Push-Location $path
    try {
      git fetch origin $branch
      git checkout $branch
      git pull --ff-only origin $branch
    }
    finally {
      Pop-Location
    }
    return
  }

  Write-Host "Cloning $repo -> $path"
  git clone --branch $branch --single-branch $repo $path
}

function Copy-Example($source, $target) {
  if (-not (Test-Path -LiteralPath $target)) {
    Copy-Item -LiteralPath $source -Destination $target
    Write-Host "Created $target"
  }
}

function Set-EnvValue($path, $key, $value) {
  $line = "$key=$value"
  $content = if (Test-Path -LiteralPath $path) { Get-Content -LiteralPath $path } else { @() }
  $found = $false
  $next = foreach ($item in $content) {
    if ($item -match "^\s*$([regex]::Escape($key))=") {
      $found = $true
      $line
    } else {
      $item
    }
  }
  if (-not $found) { $next += $line }
  Set-Content -LiteralPath $path -Value $next
}

Require-Command git
Require-Command docker

New-Item -ItemType Directory -Force -Path $InstallRoot | Out-Null
$root = (Resolve-Path -LiteralPath $InstallRoot).Path
$profilePath = Join-Path $root "SmartProfile"
$assessmentPath = Join-Path $root "smartassestment"
$examPath = Join-Path $root "smartexam"
$chatPath = Join-Path $root "SmartChat"

Clone-Or-Update $SmartProfileRepo $profilePath $Branch
Clone-Or-Update $SmartAssessmentRepo $assessmentPath $Branch
Clone-Or-Update $SmartExamRepo $examPath $Branch
Clone-Or-Update $SmartChatRepo $chatPath $Branch

$installerDir = Join-Path $profilePath "installer"
$installerEnv = Join-Path $installerDir ".env"
Copy-Example (Join-Path $installerDir ".env.example") $installerEnv
Copy-Example (Join-Path $profilePath ".env.production.example") (Join-Path $profilePath ".env.production")
Copy-Example (Join-Path $assessmentPath ".env.production.example") (Join-Path $assessmentPath ".env.production")
Copy-Example (Join-Path $examPath ".env.production.example") (Join-Path $examPath ".env.production")
Copy-Example (Join-Path $chatPath ".env.example") (Join-Path $chatPath "apps/server/.env")
Copy-Example (Join-Path $chatPath ".env.example") (Join-Path $chatPath "apps/web/.env.local")

Set-EnvValue $installerEnv "SMARTASSESSMENT_PATH" $assessmentPath
Set-EnvValue $installerEnv "SMARTEXAM_PATH" $examPath
Set-EnvValue $installerEnv "SMARTCHAT_PATH" $chatPath

Write-Host ""
Write-Host "Bootstrap complete."
Write-Host "Installer env: $installerEnv"
Write-Host "Edit installer/.env secrets and hostnames before production install."

if ($NoInstall) {
  Write-Host "NoInstall selected. Next command:"
  Write-Host "  cd `"$installerDir`""
  Write-Host "  .\scripts\install.ps1 -Environment $Environment -EnableTls:$EnableTls -LowResource:$LowResource"
  exit 0
}

$argsList = @(
  "-Environment", $Environment,
  "-SmartAssessmentPath", $assessmentPath,
  "-SmartExamPath", $examPath,
  "-SmartChatPath", $chatPath
)
if ($EnableTls) { $argsList += "-EnableTls" }
if ($LowResource) { $argsList += "-LowResource" }
if ($AllowInsecurePlaceholders) { $argsList += "-AllowInsecurePlaceholders" }

& (Join-Path $installerDir "scripts/install.ps1") @argsList
