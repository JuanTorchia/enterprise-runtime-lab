param(
  [ValidateSet("read-tracking", "event-ingestion", "mixed-operational-day", "bounded-operational-day", "realistic-operational-day")]
  [string]$Scenario = "read-tracking",
  [string]$BaseUrl = "http://localhost:8080",
  [string]$SummaryPath = "",
  [int]$OperationsLimit = 100,
  [int]$Vus = 10,
  [string]$Duration = "30s",
  [switch]$UseDocker
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$script = Join-Path $root "shared\benchmark\k6\$Scenario.js"

# Vus and Duration apply only to k6 scenarios that read __ENV.VUS and __ENV.DURATION.
if ([string]::IsNullOrWhiteSpace($SummaryPath)) {
  $SummaryPath = Join-Path $root "results\k6\$Scenario-summary.json"
}

$summaryDirectory = Split-Path -Parent $SummaryPath
if (![string]::IsNullOrWhiteSpace($summaryDirectory)) {
  New-Item -ItemType Directory -Force -Path $summaryDirectory | Out-Null
}

if ($UseDocker) {
  $relativeScript = "shared/benchmark/k6/$Scenario.js"
  $relativeSummaryPath = Resolve-Path -Path $summaryDirectory -Relative
  $summaryFileName = Split-Path -Leaf $SummaryPath
  $dockerSummaryPath = ($relativeSummaryPath.TrimStart(".\").Replace("\", "/") + "/" + $summaryFileName).TrimStart("/")
  docker run --rm -i -v ${root}:/work -w /work grafana/k6 run --summary-export $dockerSummaryPath -e BASE_URL=$BaseUrl -e OPERATIONS_LIMIT=$OperationsLimit -e VUS=$Vus -e DURATION=$Duration $relativeScript
  exit $LASTEXITCODE
}

if (!(Get-Command k6 -ErrorAction SilentlyContinue)) {
  throw "k6 is not installed or not on PATH"
}

k6 run --summary-export $SummaryPath -e BASE_URL=$BaseUrl -e OPERATIONS_LIMIT=$OperationsLimit -e VUS=$Vus -e DURATION=$Duration $script
exit $LASTEXITCODE
