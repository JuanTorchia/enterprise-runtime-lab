param(
  [string]$OutputPath = "shared\report\raw\postgres-query-stats.txt",
  [switch]$Reset,
  [switch]$Strict
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$composeFile = Join-Path $root "docker-compose.yml"

if ([System.IO.Path]::IsPathRooted($OutputPath)) {
  $fullOutputPath = $OutputPath
} else {
  $fullOutputPath = Join-Path $root $OutputPath
}

$outputDirectory = Split-Path -Parent $fullOutputPath
if (![string]::IsNullOrWhiteSpace($outputDirectory)) {
  New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null
}

function Invoke-PostgresScalar {
  param([string]$Sql)

  $output = docker compose -f $composeFile -p enterprise-runtime-lab exec -T postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -At -c $Sql 2>&1
  if ($LASTEXITCODE -ne 0) {
    throw "PostgreSQL command failed: $($output -join ' ')"
  }
  return ($output -join "").Trim()
}

function Write-UnavailableNote {
  param(
    [string]$Reason
  )

  @(
    "pg_stat_statements unavailable"
    ""
    "Reason: $Reason"
    ""
    "Enable pg_stat_statements in the PostgreSQL Docker configuration to capture top query statistics."
  ) | Set-Content -Path $fullOutputPath
}

try {
  Invoke-PostgresScalar "SELECT count(*) FROM pg_stat_statements;" | Out-Null

  if ($Reset) {
    Invoke-PostgresScalar "SELECT pg_stat_statements_reset();" | Out-Null
    "pg_stat_statements reset at $((Get-Date).ToUniversalTime().ToString("o"))" | Set-Content -Path $fullOutputPath
    exit 0
  }
} catch {
  if ($Strict) {
    throw
  }
  Write-UnavailableNote $_.Exception.Message
  exit 0
}

$query = @"
SELECT query,
       calls,
       round(total_exec_time::numeric, 2) AS total_exec_time_ms,
       round(mean_exec_time::numeric, 2) AS mean_exec_time_ms,
       rows
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 20;
"@

$statsOutput = docker compose -f $composeFile -p enterprise-runtime-lab exec -T postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -c $query 2>&1

if ($LASTEXITCODE -ne 0) {
  if ($Strict) {
    throw "Could not query pg_stat_statements: $($statsOutput -join ' ')"
  }
  Write-UnavailableNote "Could not query pg_stat_statements: $($statsOutput -join ' ')"
  exit 0
}

$cleanStatsOutput = @($statsOutput | ForEach-Object { $_.ToString().TrimEnd() })
Set-Content -Path $fullOutputPath -Value ($cleanStatsOutput -join [Environment]::NewLine) -NoNewline
