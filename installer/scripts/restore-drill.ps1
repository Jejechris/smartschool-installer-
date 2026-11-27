param(
  [Parameter(Mandatory = $true)]
  [string]$Dump,
  [ValidateSet("smartprofile", "smartassessment", "smartexam", "smartchat", "smarttrinity", "keycloak")]
  [string]$Database = "smartassessment",
  [switch]$RunStackHealthCheck,
  [switch]$EnableTls,
  [switch]$DryRun,
  [switch]$SkipHealthCheck
)

$ErrorActionPreference = "Stop"
$composeDir = Resolve-Path (Join-Path $PSScriptRoot "..")

if (-not (Test-Path -LiteralPath $Dump)) { throw "Dump not found: $Dump" }
$item = Get-Item -LiteralPath $Dump
if ($item.Length -le 0) { throw "Dump is empty: $Dump" }
$checksumStatus = "missing"
if (Test-Path -LiteralPath "$Dump.sha256") {
  $expected = ((Get-Content -LiteralPath "$Dump.sha256" -Raw) -split "\s+")[0]
  $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $Dump).Hash
  if (-not [string]::Equals($expected, $actual, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Checksum mismatch for $Dump."
  }
  $checksumStatus = "verified"
} else {
  Write-Warning "Checksum file not found for $Dump. Drill will continue, but production backups must include .sha256 evidence."
}

if ($DryRun) {
  Write-Host "Dry run complete. Dump exists, size is $($item.Length) bytes, checksum status: $checksumStatus."
  exit 0
}

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
  throw "Docker CLI was not found. Restore drill must run on a Docker host with Docker Compose v2."
}

docker version | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Docker CLI is installed but Docker Engine is not reachable." }
docker compose version | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Docker Compose v2 is required for restore drill validation." }

$container = "smartschool-restore-drill-$Database-$(Get-Date -Format yyyyMMddHHmmss)"

Push-Location $composeDir
try {
  docker run --rm --name $container `
    --network smartschool-onprem_data_net `
    -e POSTGRES_PASSWORD=drill `
    -d postgres:16.6-alpine | Out-Null

  Start-Sleep -Seconds 5
  docker cp $Dump "${container}:/tmp/drill.dump"
  docker exec $container createdb -U postgres drill
  docker exec $container pg_restore -U postgres -d drill --clean --if-exists /tmp/drill.dump
  $tableCount = (docker exec $container psql -U postgres -d drill -t -c "SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public';").Trim()
  Write-Host "Restore drill completed for $Database dump. Restored $tableCount tables successfully."

  if ($RunStackHealthCheck -and -not $SkipHealthCheck) {
    $healthScript = Join-Path $PSScriptRoot "health.ps1"
    if (-not (Test-Path -LiteralPath $healthScript)) { throw "Health script not found: $healthScript" }
    & $healthScript -EnableTls:$EnableTls
  }
}
finally {
  docker rm -f $container 2>$null | Out-Null
  Pop-Location
}
