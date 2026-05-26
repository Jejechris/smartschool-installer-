param(
  [string]$Branch = "main",
  [string]$Remote = "origin",
  [ValidateSet("production", "development")]
  [string]$Environment = "production",
  [string]$SmartAssessmentPath = "",
  [string]$SmartExamPath = "",
  [switch]$SkipPull,
  [switch]$SkipBackup,
  [switch]$AllowDirty,
  [switch]$EnableTls,
  [switch]$LowResource,
  [switch]$NoBuildCache,
  [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$composeDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$smartProfileRoot = Resolve-Path (Join-Path $composeDir "..")
. (Join-Path $PSScriptRoot "lib/SmartSchool.ps1")
$smartAssessmentRoot = Resolve-SmartAssessmentPath -SmartProfileRoot $smartProfileRoot -SmartAssessmentPath $SmartAssessmentPath
$smartExamRoot = Resolve-SmartExamPath -SmartProfileRoot $smartProfileRoot -SmartExamPath $SmartExamPath
Export-ComposeEnvironment -SmartAssessmentRoot $smartAssessmentRoot -SmartExamRoot $smartExamRoot

function Require-Command($name) {
  if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
    throw "$name is required. Install it first, then rerun this script."
  }
}

function Assert-CleanGit($repo) {
  Push-Location $repo
  try {
    $dirty = git status --porcelain
    if ($dirty -and -not $AllowDirty) {
      throw "Repository has local changes: $repo. Commit/stash them or rerun with -AllowDirty."
    }
  }
  finally {
    Pop-Location
  }
}

function Pull-Latest($repo) {
  Push-Location $repo
  try {
    Assert-CleanGit $repo
    git fetch $Remote $Branch
    git checkout $Branch
    git pull --ff-only $Remote $Branch
  }
  finally {
    Pop-Location
  }
}

Require-Command docker
Require-Command git

if ($Environment -eq "production" -and -not $EnableTls) {
  throw "Production update requires -EnableTls. Use -Environment development for local HTTP staging only."
}

$composeFiles = Get-ComposeFiles -EnableTls:$EnableTls -LowResource:$LowResource

if ($DryRun) {
  Write-Host "Dry run: preflight, backup requirement, pull/build/migrate/health steps will be checked but not executed."
}

if (-not $DryRun) {
  & (Join-Path $PSScriptRoot "preflight.ps1") -Environment $Environment -SmartAssessmentPath $smartAssessmentRoot -SmartExamPath $smartExamRoot -EnableTls:$EnableTls -LowResource:$LowResource
}

if ($DryRun) {
  Write-Host "Dry run: would create and verify a pre-update backup."
} elseif (-not $SkipBackup) {
  $before = Get-ChildItem -LiteralPath (Join-Path $composeDir "backups") -File -Filter "*.dump" -ErrorAction SilentlyContinue
  & (Join-Path $PSScriptRoot "backup.ps1") -Label "pre-update"
  $after = Get-ChildItem -LiteralPath (Join-Path $composeDir "backups") -File -Filter "*.dump" -ErrorAction SilentlyContinue |
    Where-Object { $before.FullName -notcontains $_.FullName -and $_.Length -gt 0 }
  if ($after.Count -lt 4) {
    throw "Pre-update backup did not produce all expected non-empty dumps. Update aborted."
  }
} else {
  Write-Warning "Skipping pre-update backup. Only use -SkipBackup after a verified manual backup exists."
}

if (-not $SkipPull) {
  if ($DryRun) {
    Write-Host "Dry run: would pull $Remote/$Branch in $smartProfileRoot, $smartAssessmentRoot, and $smartExamRoot."
  } else {
    Pull-Latest $smartProfileRoot
    Pull-Latest $smartAssessmentRoot
    Pull-Latest $smartExamRoot
  }
}

if ($EnableTls) {
  Set-EnvValue (Join-Path $composeDir ".env") "EDGE_CONF" "../deploy/nginx/edge-tls.conf"
  Set-EnvValue (Join-Path $composeDir ".env") "PUBLIC_SCHEME" "https"
  $env:EDGE_CONF = "../deploy/nginx/edge-tls.conf"
  $env:PUBLIC_SCHEME = "https"
}

Push-Location $composeDir
try {
  if ($DryRun) {
    docker compose @composeFiles config --quiet
    Write-Host "Dry run complete."
    return
  }

  if ($NoBuildCache) {
    docker compose @composeFiles build --no-cache
    docker compose @composeFiles up -d
  } else {
    docker compose @composeFiles up -d --build
  }

  docker compose @composeFiles exec -T smartassessment-app php artisan migrate --force
  docker compose @composeFiles exec -T smartassessment-app php artisan storage:link
  docker compose @composeFiles exec -T smartassessment-app php artisan optimize

  if ($EnableTls -and $LowResource) {
    & (Join-Path $PSScriptRoot "health.ps1") -EnableTls -LowResource
  } elseif ($EnableTls) {
    & (Join-Path $PSScriptRoot "health.ps1") -EnableTls
  } elseif ($LowResource) {
    & (Join-Path $PSScriptRoot "health.ps1") -LowResource
  } else {
    & (Join-Path $PSScriptRoot "health.ps1")
  }
  Write-Host "Update complete."
  Write-Host "If health fails after a future update, keep the pre-update backup and restore with scripts/restore.ps1 using the generated dumps."
}
finally {
  Pop-Location
}
