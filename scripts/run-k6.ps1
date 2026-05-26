param(
  [ValidateSet("read-tracking", "event-ingestion", "mixed-operational-day", "bounded-operational-day", "realistic-operational-day")]
  [string]$Scenario = "read-tracking",
  [string]$BaseUrl = "http://localhost:8080",
  [string]$SummaryPath = "",
  [int]$OperationsLimit = 100,
  [int]$Vus = 10,
  [string]$Duration = "30s",
  [string]$ConsoleOutputPath = "",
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

function Invoke-K6Command {
  param(
    [string]$Executable,
    [string[]]$Arguments,
    [string]$OutputPath
  )

  if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    & $Executable @Arguments
    return $LASTEXITCODE
  }

  $outputDirectory = Split-Path -Parent $OutputPath
  if (![string]::IsNullOrWhiteSpace($outputDirectory)) {
    New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null
  }

  $tempStdout = Join-Path ([System.IO.Path]::GetTempPath()) "enterprise-runtime-lab-k6-$PID-$([Guid]::NewGuid().ToString("N")).out"
  $tempStderr = Join-Path ([System.IO.Path]::GetTempPath()) "enterprise-runtime-lab-k6-$PID-$([Guid]::NewGuid().ToString("N")).err"

  function Read-TextFileOrEmpty {
    param([string]$Path)

    if (!(Test-Path -LiteralPath $Path)) {
      return ""
    }

    $content = Get-Content -Raw -LiteralPath $Path
    if ($null -eq $content) {
      return ""
    }

    return [string]$content
  }

  try {
    $process = Start-Process -FilePath $Executable `
      -ArgumentList $Arguments `
      -NoNewWindow `
      -Wait `
      -PassThru `
      -RedirectStandardOutput $tempStdout `
      -RedirectStandardError $tempStderr

    $stdout = Read-TextFileOrEmpty -Path $tempStdout
    $stderr = Read-TextFileOrEmpty -Path $tempStderr
    $combined = @(
      "## stdout"
      $stdout.TrimEnd()
      ""
      "## stderr"
      $stderr.TrimEnd()
    ) -join [Environment]::NewLine
    Set-Content -LiteralPath $OutputPath -Value $combined.TrimEnd()

    if (![string]::IsNullOrWhiteSpace($stdout)) {
      Write-Host $stdout.TrimEnd()
    }
    if (![string]::IsNullOrWhiteSpace($stderr)) {
      Write-Host $stderr.TrimEnd()
    }

    return $process.ExitCode
  } finally {
    Remove-Item -LiteralPath $tempStdout -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $tempStderr -Force -ErrorAction SilentlyContinue
  }
}

if ($UseDocker) {
  $relativeScript = "shared/benchmark/k6/$Scenario.js"
  $relativeSummaryPath = Resolve-Path -Path $summaryDirectory -Relative
  $summaryFileName = Split-Path -Leaf $SummaryPath
  $dockerSummaryPath = ($relativeSummaryPath.TrimStart(".\").Replace("\", "/") + "/" + $summaryFileName).TrimStart("/")
  $dockerArgs = @(
    "run",
    "--rm",
    "-i",
    "-v",
    "$($root):/work",
    "-w",
    "/work",
    "grafana/k6",
    "run",
    "--summary-export",
    $dockerSummaryPath,
    "-e",
    "BASE_URL=$BaseUrl",
    "-e",
    "OPERATIONS_LIMIT=$OperationsLimit",
    "-e",
    "VUS=$Vus",
    "-e",
    "DURATION=$Duration",
    $relativeScript
  )
  exit (Invoke-K6Command -Executable "docker" -Arguments $dockerArgs -OutputPath $ConsoleOutputPath)
}

if (!(Get-Command k6 -ErrorAction SilentlyContinue)) {
  throw "k6 is not installed or not on PATH"
}

$k6Args = @(
  "run",
  "--summary-export",
  $SummaryPath,
  "-e",
  "BASE_URL=$BaseUrl",
  "-e",
  "OPERATIONS_LIMIT=$OperationsLimit",
  "-e",
  "VUS=$Vus",
  "-e",
  "DURATION=$Duration",
  $script
)
exit (Invoke-K6Command -Executable "k6" -Arguments $k6Args -OutputPath $ConsoleOutputPath)
