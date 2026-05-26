param(
  [switch]$EnableTls,
  [switch]$LowResource
)

$ErrorActionPreference = "Stop"
$composeDir = Resolve-Path (Join-Path $PSScriptRoot "..")
. (Join-Path $PSScriptRoot "lib/SmartSchool.ps1")
$composeFiles = Get-ComposeFiles -EnableTls:$EnableTls -LowResource:$LowResource

if ($EnableTls) {
  $env:EDGE_CONF = "../deploy/nginx/edge-tls.conf"
  $env:PUBLIC_SCHEME = "https"
}

Push-Location $composeDir
try {
  $drive = Get-PSDrive -Name ((Resolve-Path $composeDir).Path.Substring(0,1)) -ErrorAction SilentlyContinue
  if ($drive) {
    $usedPct = [math]::Round((($drive.Used / ($drive.Used + $drive.Free)) * 100), 1)
    if ($usedPct -ge 90) { Write-Host "FAIL disk usage $usedPct%"; exit 1 }
    if ($usedPct -ge 80) { Write-Warning "WARN disk usage $usedPct%" } else { Write-Host "PASS disk usage $usedPct%" }
  }

  docker compose @composeFiles ps
  docker compose @composeFiles exec -T postgres pg_isready -U smartschool -d smartschool
  docker compose @composeFiles exec -T redis redis-cli ping
  docker compose @composeFiles exec -T smartprofile-api node -e "fetch('http://127.0.0.1:4000/api/health/ready').then(async r=>{console.log(await r.text()); process.exit(r.ok?0:1)}).catch(e=>{console.error(e); process.exit(1)})"
  docker compose @composeFiles exec -T smartassessment-app php -r "echo file_get_contents('http://smartassessment-nginx/ecosystem-health');"
  docker compose @composeFiles exec -T smartexam-web node -e "fetch('http://127.0.0.1:3000/api/ecosystem-health').then(async r=>{console.log(await r.text()); process.exit(r.ok?0:1)}).catch(e=>{console.error(e); process.exit(1)})"
  docker compose @composeFiles exec -T smartassessment-app php artisan about --only=environment
  docker compose @composeFiles exec -T smartassessment-app php artisan queue:failed
  docker compose @composeFiles exec -T keycloak sh -c "command -v curl >/dev/null && curl -fsS http://127.0.0.1:9000/health/ready || /opt/keycloak/bin/kcadm.sh --help >/dev/null"
  $worker = docker compose @composeFiles ps --status running smartassessment-worker
  if ($worker -notmatch "smartassessment-worker") {
    throw "SmartAssessment queue worker is not running."
  }

  $latestBackup = Get-ChildItem -LiteralPath (Join-Path $composeDir "backups") -File -Filter "*.dump" -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1
  if ($latestBackup) {
    $ageHours = [math]::Round(((Get-Date) - $latestBackup.LastWriteTime).TotalHours, 1)
    if ($ageHours -gt 30) { Write-Warning "WARN last backup is $ageHours hours old: $($latestBackup.Name)" } else { Write-Host "PASS last backup age $ageHours hours: $($latestBackup.Name)" }
    if (-not (Test-Path -LiteralPath "$($latestBackup.FullName).sha256")) { Write-Warning "WARN checksum missing for $($latestBackup.Name)" }
  } else {
    Write-Warning "WARN no backup dump found in installer/backups."
  }
  Write-Host "Health check complete."
}
finally {
  Pop-Location
}
