param(
  [string]$SpringBootUrl = "",
  [string]$EmbeddedGlassFishUrl = "",
  [string]$PayaraMicroUrl = "",
  [string]$Scenario = "realistic-operational-day",
  [int]$Vus = 1,
  [string]$Duration = "10s",
  [int]$OperationsLimit = 100,
  [switch]$RunK6
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$resultsDir = Join-Path $root "shared\report\replications"

function Normalize-BaseUrl {
  param([string]$Url)

  return $Url.Trim().TrimEnd("/")
}

function Test-RuntimeUrl {
  param(
    [string]$Runtime,
    [string]$BaseUrl
  )

  if ([string]::IsNullOrWhiteSpace($BaseUrl)) {
    return
  }

  $normalizedUrl = Normalize-BaseUrl -Url $BaseUrl
  $readyUrl = "$normalizedUrl/ready"
  $trackingUrl = "$normalizedUrl/shipments/TRK-00000001"

  $readyResponse = Invoke-WebRequest -UseBasicParsing -Uri $readyUrl -TimeoutSec 20
  if ($readyResponse.StatusCode -ne 200) {
    throw "$Runtime /ready returned HTTP $($readyResponse.StatusCode)"
  }

  $trackingResponse = Invoke-WebRequest -UseBasicParsing -Uri $trackingUrl -TimeoutSec 20
  if ($trackingResponse.StatusCode -ne 200) {
    throw "$Runtime tracking read returned HTTP $($trackingResponse.StatusCode)"
  }

  Write-Host "$Runtime Railway smoke OK at $normalizedUrl"

  if ($RunK6) {
    New-Item -ItemType Directory -Force -Path $resultsDir | Out-Null
    $summaryPath = "shared/report/replications/phase5-railway-$Runtime-$Scenario-vu-$Vus.json"

    docker run --rm -i `
      -v ${root}:/work `
      -w /work `
      grafana/k6:0.54.0 run `
      --summary-export $summaryPath `
      -e BASE_URL=$normalizedUrl `
      -e OPERATIONS_LIMIT=$OperationsLimit `
      -e VUS=$Vus `
      -e DURATION=$Duration `
      "shared/benchmark/k6/$Scenario.js"

    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 99) {
      throw "k6 Railway smoke failed for $Runtime with exit code $LASTEXITCODE"
    }
  }
}

Test-RuntimeUrl -Runtime "spring-boot" -BaseUrl $SpringBootUrl
Test-RuntimeUrl -Runtime "embedded-glassfish" -BaseUrl $EmbeddedGlassFishUrl
Test-RuntimeUrl -Runtime "payara-micro" -BaseUrl $PayaraMicroUrl
