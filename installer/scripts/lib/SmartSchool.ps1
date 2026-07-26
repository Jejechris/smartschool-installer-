function Resolve-SmartAssessmentPath {
  param(
    [string]$SmartProfileRoot,
    [string]$SmartAssessmentPath
  )

  $candidates = @()
  if (-not [string]::IsNullOrWhiteSpace($SmartAssessmentPath)) {
    $candidates += $SmartAssessmentPath
  }
  if (-not [string]::IsNullOrWhiteSpace($env:SMARTASSESSMENT_PATH)) {
    $candidates += $env:SMARTASSESSMENT_PATH
  }
  $candidates += @(
    (Join-Path $SmartProfileRoot "../SmartAssessment"),
    (Join-Path $SmartProfileRoot "../smartassestment")
  )

  foreach ($candidate in $candidates) {
    if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
    $expanded = [Environment]::ExpandEnvironmentVariables($candidate)
    $path = if ([System.IO.Path]::IsPathRooted($expanded)) {
      $expanded
    } else {
      Join-Path $SmartProfileRoot $expanded
    }
    if (Test-Path -LiteralPath $path -PathType Container) {
      return (Resolve-Path -LiteralPath $path).Path
    }
  }

  throw "SmartAssessment path not found. Set -SmartAssessmentPath or SMARTASSESSMENT_PATH. Expected one of: ../SmartAssessment, ../smartassestment."
}

function Resolve-SmartExamPath {
  param(
    [string]$SmartProfileRoot,
    [string]$SmartExamPath
  )

  $candidates = @()
  if (-not [string]::IsNullOrWhiteSpace($SmartExamPath)) {
    $candidates += $SmartExamPath
  }
  if (-not [string]::IsNullOrWhiteSpace($env:SMARTEXAM_PATH)) {
    $candidates += $env:SMARTEXAM_PATH
  }
  $candidates += @(
    (Join-Path $SmartProfileRoot "../SmartExam"),
    (Join-Path $SmartProfileRoot "../smartexam")
  )

  foreach ($candidate in $candidates) {
    if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
    $expanded = [Environment]::ExpandEnvironmentVariables($candidate)
    $path = if ([System.IO.Path]::IsPathRooted($expanded)) {
      $expanded
    } else {
      Join-Path $SmartProfileRoot $expanded
    }
    if (Test-Path -LiteralPath $path -PathType Container) {
      return (Resolve-Path -LiteralPath $path).Path
    }
  }

  throw "SmartExam path not found. Set -SmartExamPath or SMARTEXAM_PATH. Expected one of: ../SmartExam, ../smartexam."
}

function Resolve-SmartChatPath {
  param(
    [string]$SmartProfileRoot,
    [string]$SmartChatPath
  )

  $candidates = @()
  if (-not [string]::IsNullOrWhiteSpace($SmartChatPath)) {
    $candidates += $SmartChatPath
  }
  if (-not [string]::IsNullOrWhiteSpace($env:SMARTCHAT_PATH)) {
    $candidates += $env:SMARTCHAT_PATH
  }
  $candidates += @(
    (Join-Path $SmartProfileRoot "../SmartChat"),
    (Join-Path $SmartProfileRoot "../smartchat")
  )

  foreach ($candidate in $candidates) {
    if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
    $expanded = [Environment]::ExpandEnvironmentVariables($candidate)
    $path = if ([System.IO.Path]::IsPathRooted($expanded)) {
      $expanded
    } else {
      Join-Path $SmartProfileRoot $expanded
    }
    if (Test-Path -LiteralPath $path -PathType Container) {
      return (Resolve-Path -LiteralPath $path).Path
    }
  }

  throw "SmartChat path not found. Set -SmartChatPath or SMARTCHAT_PATH. Expected one of: ../SmartChat, ../smartchat."
}

function Set-EnvValue {
  param(
    [string]$Path,
    [string]$Key,
    [string]$Value
  )

  $line = "$Key=$Value"
  $content = if (Test-Path -LiteralPath $Path) { Get-Content -LiteralPath $Path } else { @() }
  $found = $false
  $next = foreach ($item in $content) {
    if ($item -match "^\s*$([regex]::Escape($Key))=") {
      $found = $true
      $line
    } else {
      $item
    }
  }
  if (-not $found) { $next += $line }
  Set-Content -Path $Path -Value $next
}

function Get-EnvMap {
  param([string]$Path)

  $map = @{}
  if (-not (Test-Path -LiteralPath $Path)) {
    return $map
  }
  foreach ($line in Get-Content -LiteralPath $Path) {
    if ($line -match '^\s*#' -or $line -notmatch '=') { continue }
    $parts = $line -split '=', 2
    $key = $parts[0].Trim()
    $value = if ($parts.Count -gt 1) { $parts[1].Trim().Trim('"') } else { "" }
    if ($key) { $map[$key] = $value }
  }
  return $map
}

function Assert-NoPlaceholders {
  param([string]$Path)

  if (-not (Test-Path -LiteralPath $Path)) { throw "Missing required env file: $Path" }
  $content = Get-Content -Raw -LiteralPath $Path
  if ($content -match "(?i)change_me|replace_with|re_replace_me|default_password|admin/admin|password\s*=\s*secret|secret\s*=\s*secret") {
    throw "$Path still contains placeholder or obvious default secrets."
  }
}

function Assert-MinSecret {
  param(
    [hashtable]$Env,
    [string]$Key,
    [int]$MinLength = 24
  )

  $value = ""
  if ($Env.ContainsKey($Key)) { $value = [string]$Env[$Key] }
  if ([string]::IsNullOrWhiteSpace($value)) {
    throw "$Key is required."
  }
  if ($value.Length -lt $MinLength) {
    throw "$Key must be at least $MinLength characters."
  }
}

function Assert-ProductionEnv {
  param(
    [string]$InstallerEnvPath,
    [string]$SmartProfileEnvPath,
    [string]$SmartAssessmentEnvPath,
    [string]$SmartExamEnvPath,
    [switch]$EnableTls
  )

  $installerEnv = Get-EnvMap $InstallerEnvPath
  $profileEnv = Get-EnvMap $SmartProfileEnvPath
  $assessmentEnv = Get-EnvMap $SmartAssessmentEnvPath
  $examEnv = Get-EnvMap $SmartExamEnvPath

  foreach ($item in @($InstallerEnvPath, $SmartProfileEnvPath, $SmartAssessmentEnvPath, $SmartExamEnvPath)) {
    Assert-NoPlaceholders $item
  }

  foreach ($key in @("POSTGRES_PASSWORD", "SMARTPROFILE_DB_PASSWORD", "SMARTASSESSMENT_DB_PASSWORD", "SMARTEXAM_DB_PASSWORD", "KEYCLOAK_DB_PASSWORD", "KEYCLOAK_ADMIN_PASSWORD", "KEYCLOAK_SMARTASSESSMENT_CLIENT_SECRET", "SMARTSCHOOL_WEBHOOK_SECRET", "SMARTEXAM_NEXTAUTH_SECRET", "SMARTEXAM_CRON_SECRET", "SMARTEXAM_BACKUP_ENCRYPTION_KEY", "RESEND_API_KEY")) {
    Assert-MinSecret $installerEnv $key 24
  }
  Assert-MinSecret $assessmentEnv "SMARTASSESSMENT_WEBHOOK_SECRET" 32
  Assert-MinSecret $assessmentEnv "KEYCLOAK_CLIENT_SECRET" 24
  Assert-MinSecret $examEnv "NEXTAUTH_SECRET" 32

  if ((Get-EnvOrEmpty $profileEnv "NODE_ENV") -ne "production") { throw "SmartProfile NODE_ENV must be production." }
  if ((Get-EnvOrEmpty $profileEnv "AUTH_PROVIDER") -ne "keycloak") { throw "SmartProfile AUTH_PROVIDER must be keycloak in production." }
  if ((Get-EnvOrEmpty $profileEnv "COOKIE_SECURE") -ne "true") { throw "SmartProfile COOKIE_SECURE must be true in production." }
  if ((Get-EnvOrEmpty $assessmentEnv "APP_DEBUG") -ne "false") { throw "SmartAssessment APP_DEBUG must be false in production." }
  if ((Get-EnvOrEmpty $assessmentEnv "APP_ENV") -ne "production") { throw "SmartAssessment APP_ENV must be production." }
  if ((Get-EnvOrEmpty $examEnv "NODE_ENV") -ne "production") { throw "SmartExam NODE_ENV must be production." }

  if ($EnableTls) {
    if ((Get-EnvOrEmpty $installerEnv "PUBLIC_SCHEME") -ne "https") { throw "PUBLIC_SCHEME=https is required when TLS is enabled." }
    if ((Get-EnvOrEmpty $profileEnv "CORS_ORIGIN") -match "http://") { throw "SmartProfile CORS_ORIGIN must use https in TLS production." }
    if ((Get-EnvOrEmpty $profileEnv "KEYCLOAK_ISSUER_URL") -match "http://") { throw "KEYCLOAK_ISSUER_URL must use https externally in TLS production." }
    if ((Get-EnvOrEmpty $assessmentEnv "APP_URL") -match "http://") { throw "SmartAssessment APP_URL must use https in TLS production." }
    if ((Get-EnvOrEmpty $assessmentEnv "KEYCLOAK_BASE_URL") -match "http://") { throw "SmartAssessment KEYCLOAK_BASE_URL must use https in TLS production." }
    if ((Get-EnvOrEmpty $examEnv "NEXTAUTH_URL") -match "http://") { throw "SmartExam NEXTAUTH_URL must use https in TLS production." }
  }
}

function Get-EnvOrEmpty {
  param(
    [hashtable]$Env,
    [string]$Key
  )

  if ($Env.ContainsKey($Key)) { return [string]$Env[$Key] }
  return ""
}

function Export-ComposeEnvironment {
  param(
    [string]$SmartAssessmentRoot,
    [string]$SmartExamRoot,
    [string]$SmartChatRoot
  )

  $env:SMARTASSESSMENT_PATH = $SmartAssessmentRoot
  $env:SMARTEXAM_PATH = $SmartExamRoot
  $env:SMARTCHAT_PATH = $SmartChatRoot
}

function Get-ComposeFiles {
  param(
    [switch]$EnableTls,
    [switch]$LowResource
  )

  $composeFiles = @("-f", "compose.yaml")
  if ($EnableTls) { $composeFiles += @("-f", "compose.tls.yaml") }
  if ($LowResource) { $composeFiles += @("-f", "compose.low-resource.yaml") }
  return $composeFiles
}

function Get-OrMake-Secret {
  param(
    [string]$InstallerEnvPath,
    [string]$Key,
    [string]$DefaultType = "hex"
  )

  $map = Get-EnvMap $InstallerEnvPath
  if ($map.ContainsKey($Key) -and -not [string]::IsNullOrWhiteSpace($map[$Key]) -and $map[$Key] -notmatch "(?i)change_me|replace_with|re_replace_me") {
    return $map[$Key]
  }
  $rng = New-Object System.Security.Cryptography.RNGCryptoServiceProvider
  $bytes = New-Object byte[] 32
  $rng.GetBytes($bytes)
  if ($DefaultType -eq "laravel") {
    return "base64:" + [Convert]::ToBase64String($bytes)
  }
  return -join ($bytes | ForEach-Object { "{0:x2}" -f $_ })
}

function Render-SchoolEnv {
  param(
    [string]$InstallerDir,
    [string]$SchoolEnvPath
  )

  $targetEnv = Join-Path $InstallerDir ".env"
  if (-not (Test-Path -LiteralPath $targetEnv)) {
    $example = Join-Path $InstallerDir ".env.example"
    if (Test-Path $example) { Copy-Item $example $targetEnv }
  }

  $secretKeys = @(
    "POSTGRES_PASSWORD", "SMARTPROFILE_DB_PASSWORD", "SMARTASSESSMENT_DB_PASSWORD",
    "SMARTEXAM_DB_PASSWORD", "SMARTCHAT_DB_PASSWORD", "KEYCLOAK_DB_PASSWORD",
    "KEYCLOAK_ADMIN_PASSWORD", "SMARTSCHOOL_ADMIN_PASSWORD", "KEYCLOAK_SMARTASSESSMENT_CLIENT_SECRET",
    "SMARTSCHOOL_WEBHOOK_SECRET", "SMARTEXAM_NEXTAUTH_SECRET", "SMARTEXAM_CRON_SECRET",
    "SMARTEXAM_BACKUP_ENCRYPTION_KEY", "MINIO_ROOT_PASSWORD", "BACKUP_ENCRYPTION_PASSWORD"
  )
  foreach ($k in $secretKeys) {
    $val = Get-OrMake-Secret -InstallerEnvPath $targetEnv -Key $k
    Set-EnvValue -Path $targetEnv -Key $k -Value $val
  }
  $appKey = Get-OrMake-Secret -InstallerEnvPath $targetEnv -Key "SMARTASSESSMENT_APP_KEY" -DefaultType "laravel"
  Set-EnvValue -Path $targetEnv -Key "SMARTASSESSMENT_APP_KEY" -Value $appKey

  if (Test-Path -LiteralPath $SchoolEnvPath) {
    $schoolMap = Get-EnvMap $SchoolEnvPath
    foreach ($k in $schoolMap.Keys) {
      Set-EnvValue -Path $targetEnv -Key $k -Value $schoolMap[$k]
    }
  }
}
