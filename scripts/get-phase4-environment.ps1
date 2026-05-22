param(
  [string[]]$JvmArgs = @("-Xms512m", "-Xmx512m"),
  [int]$DbPoolMax = 20,
  [int]$DbPoolMinIdle = 5,
  [int]$DbConnectionTimeoutMs = 30000,
  [int]$DbIdleTimeoutMs = 600000,
  [int]$DbMaxLifetimeMs = 1800000
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$composeFile = Join-Path $root "docker-compose.yml"

function Invoke-Capture {
  param(
    [scriptblock]$Command,
    [string]$Step
  )

  $previousErrorActionPreference = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  try {
    $output = & $Command 2>&1
    $exitCode = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $previousErrorActionPreference
  }

  $outputLines = @($output | ForEach-Object { $_.ToString() })
  if ($exitCode -ne 0) {
    throw "$Step failed: $($outputLines -join ' ')"
  }

  return $outputLines
}

function ConvertTo-SafeJvmArg {
  param([string]$Value)

  if ($Value -match "(?i)(password|passwd|pwd|secret|token|apikey|api_key|credential|credentials)=") {
    return ($Value -replace "(?i)(=).*", "=[REDACTED]")
  }

  return $Value
}

$javaVersion = Invoke-Capture { java -version } "java -version"
$postgresVersion = Invoke-Capture {
  docker compose -f $composeFile -p enterprise-runtime-lab exec -T postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -At -c "SHOW server_version;"
} "PostgreSQL version capture"

$postgresSharedMemory = Invoke-Capture {
  docker inspect enterprise-runtime-lab-postgres --format "{{.HostConfig.ShmSize}}"
} "PostgreSQL shared memory capture"

[pscustomobject]@{
  capturedAt = (Get-Date).ToUniversalTime().ToString("o")
  javaVersion = $javaVersion
  postgresVersion = ($postgresVersion -join "").Trim()
  postgresSharedMemoryBytes = [int64](($postgresSharedMemory -join "").Trim())
  jvmArgs = @($JvmArgs | ForEach-Object { ConvertTo-SafeJvmArg ([string]$_) })
  poolSettings = [pscustomobject]@{
    maximumPoolSize = $DbPoolMax
    minimumIdle = $DbPoolMinIdle
    connectionTimeoutMs = $DbConnectionTimeoutMs
    idleTimeoutMs = $DbIdleTimeoutMs
    maxLifetimeMs = $DbMaxLifetimeMs
  }
} | ConvertTo-Json -Depth 6
