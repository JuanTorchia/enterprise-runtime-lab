param(
  [string]$OutputPath = "shared\report\raw\postgres-query-stats.txt"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

if ([System.IO.Path]::IsPathRooted($OutputPath)) {
  $fullOutputPath = $OutputPath
} else {
  $fullOutputPath = Join-Path $root $OutputPath
}

$outputDirectory = Split-Path -Parent $fullOutputPath
if (![string]::IsNullOrWhiteSpace($outputDirectory)) {
  New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null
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

$availabilitySql = "SELECT CASE WHEN to_regclass('pg_stat_statements') IS NULL THEN 'unavailable' ELSE 'available' END;"
$availabilityOutput = docker compose -p enterprise-runtime-lab exec -T postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -At -c $availabilitySql 2>&1

if ($LASTEXITCODE -ne 0) {
  Write-UnavailableNote "Could not check pg_stat_statements: $($availabilityOutput -join ' ')"
  exit 0
}

if (($availabilityOutput -join "").Trim() -ne "available") {
  Write-UnavailableNote "The pg_stat_statements relation is not available in the shipments database."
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

$statsOutput = docker compose -p enterprise-runtime-lab exec -T postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -c $query 2>&1

if ($LASTEXITCODE -ne 0) {
  Write-UnavailableNote "Could not query pg_stat_statements: $($statsOutput -join ' ')"
  exit 0
}

$statsOutput | Set-Content -Path $fullOutputPath
