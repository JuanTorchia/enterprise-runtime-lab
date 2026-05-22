param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro", "all")]
  [string]$Runtime = "all",
  [int[]]$VuLevels = @(10, 25, 50, 100),
  [int]$Runs = 3,
  [string]$Dataset = "large",
  [string]$Scenario = "realistic-operational-day",
  [string]$DateStamp = "2026-05-22",
  [string]$Duration = "30s",
  [switch]$Force,
  [switch]$UseDockerK6
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$rawOutputDir = Join-Path $root "shared\report\raw"
Set-Location $root

if ($Runs -le 0) {
  throw "Runs must be greater than zero."
}

if ($null -eq $VuLevels -or @($VuLevels).Count -eq 0) {
  throw "VuLevels must contain at least one value."
}

foreach ($vus in $VuLevels) {
  if ($vus -le 0) {
    throw "VuLevels must contain only positive values."
  }
}

$runtimePorts = [ordered]@{
  "spring-boot" = 18080
  "embedded-glassfish" = 18081
  "payara-micro" = 18082
}

function Get-DescendantProcesses {
  param([int]$ParentProcessId)

  $allProcesses = Get-CimInstance Win32_Process
  $pending = @($ParentProcessId)
  $descendants = @()

  while ($pending.Count -gt 0) {
    $current = $pending[0]
    if ($pending.Count -eq 1) {
      $pending = @()
    } else {
      $pending = $pending[1..($pending.Count - 1)]
    }

    $children = $allProcesses | Where-Object { $_.ParentProcessId -eq $current }
    foreach ($child in $children) {
      $descendants += $child
      $pending += $child.ProcessId
    }
  }

  return $descendants
}

function Stop-ProcessTree {
  param([int]$RootProcessId)

  $descendants = Get-DescendantProcesses -ParentProcessId $RootProcessId | Sort-Object ProcessId -Descending
  foreach ($process in $descendants) {
    Stop-Process -Id $process.ProcessId -Force -ErrorAction SilentlyContinue
  }
  Stop-Process -Id $RootProcessId -Force -ErrorAction SilentlyContinue
}

function Wait-Ready {
  param(
    [string]$RuntimeName,
    [int]$Port,
    [System.Diagnostics.Process]$RuntimeProcess,
    [int]$TimeoutSeconds = 120
  )

  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  $readyUrl = "http://localhost:$Port/ready"
  $lastObserved = "no response observed"

  while ((Get-Date) -lt $deadline) {
    if ($null -ne $RuntimeProcess) {
      $RuntimeProcess.Refresh()
      if ($RuntimeProcess.HasExited) {
        throw "$RuntimeName exited before becoming ready. Exit code: $($RuntimeProcess.ExitCode). Last observed: $lastObserved"
      }
    }

    try {
      $response = Invoke-WebRequest -UseBasicParsing -Uri $readyUrl -TimeoutSec 2
      if ($response.StatusCode -eq 200) {
        Start-Sleep -Seconds 2
        return
      }
      $lastObserved = "HTTP status $($response.StatusCode)"
    } catch {
      $lastObserved = $_.Exception.Message
      if ($null -ne $_.Exception.Response -and $null -ne $_.Exception.Response.StatusCode) {
        $lastObserved = "HTTP status $([int]$_.Exception.Response.StatusCode)"
      }
    }

    Start-Sleep -Milliseconds 250
  }

  throw "$RuntimeName did not become ready on $readyUrl within $TimeoutSeconds seconds. Last observed: $lastObserved"
}

function Assert-NewFile {
  param(
    [string]$Path
  )

  if (Test-Path -LiteralPath $Path) {
    throw "Output already exists: $Path. Pass -Force to overwrite."
  }
}

function Prepare-OutputFile {
  param(
    [string]$Path,
    [switch]$ForceOverwrite
  )

  if ((Test-Path -LiteralPath $Path) -and $ForceOverwrite) {
    Remove-Item -LiteralPath $Path -Force
  }
}

function Invoke-Native {
  param(
    [Parameter(Mandatory = $true)]
    [string]$FilePath,
    [string[]]$ArgumentList = @()
  )

  & powershell -NoProfile -ExecutionPolicy Bypass -File $FilePath @ArgumentList
  if ($LASTEXITCODE -ne 0) {
    throw "$FilePath failed with exit code $LASTEXITCODE"
  }
}

function ConvertTo-RelativePath {
  param([string]$Path)

  try {
    return Resolve-Path -LiteralPath $Path -Relative
  } catch {
    return $Path
  }
}

New-Item -ItemType Directory -Force -Path $rawOutputDir | Out-Null

$selectedRuntimes = if ($Runtime -eq "all") {
  @($runtimePorts.Keys)
} else {
  @($Runtime)
}

foreach ($runtimeName in $selectedRuntimes) {
  $port = $runtimePorts[$runtimeName]
  $operationsLimit = 100
  $baseUrl = if ($UseDockerK6) { "http://host.docker.internal:$port" } else { "http://localhost:$port" }
  $runtimeLogPrefix = Join-Path $rawOutputDir "$DateStamp-$runtimeName-$Dataset-$Scenario"
  $gcLogPath = Join-Path $rawOutputDir "$DateStamp-$runtimeName-$Dataset-$Scenario-runtime-gc.log"
  $runtimeOutPath = "$runtimeLogPrefix-runtime-out.log"
  $runtimeErrPath = "$runtimeLogPrefix-runtime-err.log"

  if (!$Force) {
    Assert-NewFile -Path $gcLogPath
    Assert-NewFile -Path $runtimeOutPath
    Assert-NewFile -Path $runtimeErrPath
  }

  Invoke-Native -FilePath (Join-Path $PSScriptRoot "init-db.ps1") -ArgumentList @("-Dataset", $Dataset)

  Prepare-OutputFile -Path $gcLogPath -ForceOverwrite:$Force
  Prepare-OutputFile -Path $runtimeOutPath -ForceOverwrite:$Force
  Prepare-OutputFile -Path $runtimeErrPath -ForceOverwrite:$Force

  $gcLogPathForJvm = $gcLogPath.Replace("\", "/")
  $jvmArgs = @("-Xlog:gc*:file=$($gcLogPathForJvm):time,uptime,level,tags")
  $jvmArgsJson = ConvertTo-Json -InputObject $jvmArgs -Compress
  $jvmArgsBase64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($jvmArgsJson))

  $runner = Join-Path $root "scripts\run-packaged-app.ps1"
  $runtimeProcess = Start-Process -FilePath "powershell" `
    -ArgumentList @(
      "-NoProfile",
      "-ExecutionPolicy",
      "Bypass",
      "-File",
      $runner,
      "-Runtime",
      $runtimeName,
      "-Port",
      "$port",
      "-JvmArgsBase64",
      $jvmArgsBase64
    ) `
    -WorkingDirectory $root `
    -PassThru `
    -RedirectStandardOutput $runtimeOutPath `
    -RedirectStandardError $runtimeErrPath `
    -WindowStyle Hidden

  try {
    Wait-Ready -RuntimeName $runtimeName -Port $port -RuntimeProcess $runtimeProcess

    foreach ($vus in $VuLevels) {
      for ($run = 1; $run -le $Runs; $run++) {
        $prefix = "$DateStamp-$runtimeName-$Dataset-$Scenario-vu-$vus-run-$run"
        $k6Path = Join-Path $rawOutputDir "$prefix-k6.json"
        $metadataPath = Join-Path $rawOutputDir "$prefix-metadata.json"
        $postgresStatsPath = Join-Path $rawOutputDir "$prefix-postgres-stats.txt"
        $postgresResetPath = Join-Path $rawOutputDir "$prefix-postgres-reset.txt"

        if (!$Force) {
          Assert-NewFile -Path $k6Path
          Assert-NewFile -Path $metadataPath
          Assert-NewFile -Path $postgresStatsPath
          Assert-NewFile -Path $postgresResetPath
        }

        Invoke-Native -FilePath (Join-Path $PSScriptRoot "init-db.ps1") -ArgumentList @("-Dataset", $Dataset)

        Prepare-OutputFile -Path $postgresResetPath -ForceOverwrite:$Force
        Invoke-Native -FilePath (Join-Path $PSScriptRoot "capture-postgres-stats.ps1") -ArgumentList @(
          "-OutputPath",
          $postgresResetPath,
          "-Reset",
          "-Strict"
        )

        $rssBeforeJson = & (Join-Path $PSScriptRoot "capture-runtime-rss.ps1") `
          -RootProcessId $runtimeProcess.Id `
          -Runtime $runtimeName `
          -Port $port
        if ($LASTEXITCODE -ne 0) {
          throw "capture-runtime-rss.ps1 failed before k6 with exit code $LASTEXITCODE"
        }
        $rssBefore = $rssBeforeJson | ConvertFrom-Json

        $k6Args = @(
          "-Scenario",
          $Scenario,
          "-BaseUrl",
          $baseUrl,
          "-SummaryPath",
          $k6Path,
          "-OperationsLimit",
          "$operationsLimit",
          "-Vus",
          "$vus",
          "-Duration",
          $Duration
        )
        if ($UseDockerK6) {
          $k6Args += "-UseDocker"
        }

        Prepare-OutputFile -Path $k6Path -ForceOverwrite:$Force
        Invoke-Native -FilePath (Join-Path $PSScriptRoot "run-k6.ps1") -ArgumentList $k6Args

        $rssAfterJson = & (Join-Path $PSScriptRoot "capture-runtime-rss.ps1") `
          -RootProcessId $runtimeProcess.Id `
          -Runtime $runtimeName `
          -Port $port
        if ($LASTEXITCODE -ne 0) {
          throw "capture-runtime-rss.ps1 failed after k6 with exit code $LASTEXITCODE"
        }
        $rssAfter = $rssAfterJson | ConvertFrom-Json

        Prepare-OutputFile -Path $postgresStatsPath -ForceOverwrite:$Force
        Invoke-Native -FilePath (Join-Path $PSScriptRoot "capture-postgres-stats.ps1") -ArgumentList @(
          "-OutputPath",
          $postgresStatsPath,
          "-Strict"
        )

        [pscustomobject]@{
          runtime = $runtimeName
          port = $port
          dataset = $Dataset
          scenario = $Scenario
          vus = $vus
          run = $run
          duration = $Duration
          k6Path = ConvertTo-RelativePath $k6Path
          postgresResetPath = ConvertTo-RelativePath $postgresResetPath
          postgresStatsPath = ConvertTo-RelativePath $postgresStatsPath
          gcLogPath = ConvertTo-RelativePath $gcLogPath
          runtimeStdoutPath = ConvertTo-RelativePath $runtimeOutPath
          runtimeStderrPath = ConvertTo-RelativePath $runtimeErrPath
          baseUrl = $baseUrl
          operationsLimit = $operationsLimit
          useDockerK6 = [bool]$UseDockerK6
          rssBefore = $rssBefore
          rssAfter = $rssAfter
          measuredAt = (Get-Date).ToUniversalTime().ToString("o")
        } | ConvertTo-Json -Depth 8 | Set-Content -Path $metadataPath
      }
    }
  } finally {
    Stop-ProcessTree -RootProcessId $runtimeProcess.Id
  }
}
