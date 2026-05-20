param(
  [ValidateSet("read-tracking", "event-ingestion", "mixed-operational-day")]
  [string]$Scenario = "read-tracking",
  [string]$BaseUrl = "http://localhost:8080"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$script = Join-Path $root "shared\benchmark\k6\$Scenario.js"

if (!(Get-Command k6 -ErrorAction SilentlyContinue)) {
  throw "k6 is not installed or not on PATH"
}

k6 run -e BASE_URL=$BaseUrl $script
