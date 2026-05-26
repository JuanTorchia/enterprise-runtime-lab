param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro", "all")]
  [string]$Runtime = "all",
  [string]$Dataset = "large",
  [string]$Scenario = "realistic-operational-day",
  [int]$Vus = 25,
  [string]$Duration = "60s",
  [int]$OperationsLimit = 100,
  [switch]$RunK6,
  [switch]$Build,
  [switch]$DownFirst
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$composeFile = Join-Path $root "compose.phase5.yml"
$project = "enterprise-runtime-lab-phase5"

Set-Location $root

if ($DownFirst) {
  docker compose -p $project -f $composeFile down --remove-orphans
  if ($LASTEXITCODE -ne 0) {
    throw "docker compose down failed with exit code $LASTEXITCODE"
  }
}

$services = if ($Runtime -eq "all") {
  @("spring-boot", "embedded-glassfish", "payara-micro")
} else {
  @($Runtime)
}

$env:SEED_DATASET = $Dataset

if ($Build) {
  $buildArgs = @("compose", "-p", $project, "-f", $composeFile, "build", "db-seed") + $services
  & docker @buildArgs
  if ($LASTEXITCODE -ne 0) {
    throw "docker compose build failed with exit code $LASTEXITCODE"
  }
}

docker compose -p $project -f $composeFile up -d postgres
if ($LASTEXITCODE -ne 0) {
  throw "docker compose up postgres failed with exit code $LASTEXITCODE"
}

docker compose -p $project -f $composeFile run --rm db-seed
if ($LASTEXITCODE -ne 0) {
  throw "db-seed failed with exit code $LASTEXITCODE"
}

$upRuntimeArgs = @("compose", "-p", $project, "-f", $composeFile, "up", "-d") + $services
& docker @upRuntimeArgs
if ($LASTEXITCODE -ne 0) {
  throw "docker compose up runtimes failed with exit code $LASTEXITCODE"
}

$ports = @{
  "spring-boot" = 18080
  "embedded-glassfish" = 18081
  "payara-micro" = 18082
}

foreach ($service in $services) {
  $readyUrl = "http://localhost:$($ports[$service])/ready"
  $deadline = (Get-Date).AddMinutes(3)
  $ready = $false

  while ((Get-Date) -lt $deadline -and !$ready) {
    try {
      $response = Invoke-WebRequest -UseBasicParsing -Uri $readyUrl -TimeoutSec 3
      $ready = $response.StatusCode -eq 200
    } catch {
      Start-Sleep -Seconds 2
    }
  }

  if (!$ready) {
    throw "$service did not become ready at $readyUrl"
  }

  Write-Host "$service ready at $readyUrl"
}

if ($RunK6) {
  New-Item -ItemType Directory -Force -Path (Join-Path $root "shared\report\replications") | Out-Null

  foreach ($service in $services) {
    $env:TARGET_BASE_URL = "http://$service`:8080"
    $env:OPERATIONS_LIMIT = "$OperationsLimit"
    $env:VUS = "$Vus"
    $env:DURATION = $Duration
    $env:SCENARIO = $Scenario
    $env:K6_SUMMARY_PATH = "shared/report/replications/phase5-compose-$service-$Scenario-vu-$Vus.json"

    docker compose -p $project -f $composeFile --profile benchmark run --rm k6
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 99) {
      throw "k6 failed for $service with exit code $LASTEXITCODE"
    }
  }
}
