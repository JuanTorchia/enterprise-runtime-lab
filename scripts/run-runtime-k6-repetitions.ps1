param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime,
  [int]$Port,
  [string]$Scenario = "realistic-operational-day",
  [int]$Runs = 3,
  [string]$Dataset = "large"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

for ($run = 1; $run -le $Runs; $run++) {
  & "$PSScriptRoot\init-db.ps1" -Dataset $Dataset
  if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
  }

  $summaryPath = Join-Path $root "shared\report\raw\2026-05-21-$Runtime-$Dataset-$Scenario-run-$run.json"
  & "$PSScriptRoot\run-k6.ps1" `
    -Scenario $Scenario `
    -BaseUrl "http://host.docker.internal:$Port" `
    -SummaryPath $summaryPath `
    -OperationsLimit 100 `
    -UseDocker

  if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
  }
}
