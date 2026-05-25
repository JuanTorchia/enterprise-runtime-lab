param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro", "all")]
  [string]$Runtime = "all",
  [int[]]$VuLevels = @(25, 100),
  [int]$Runs = 3,
  [string]$Dataset = "large",
  [string]$Scenario = "realistic-operational-day",
  [string]$DateStamp = "2026-05-22",
  [string]$WarmupDuration = "60s",
  [string]$Duration = "180s",
  [int]$OperationsLimit = 100,
  [string[]]$JvmArgs = @("-Xms512m", "-Xmx512m"),
  [int]$DbPoolMax = 20,
  [int]$DbPoolMinIdle = 5,
  [int]$DbConnectionTimeoutMs = 30000,
  [int]$DbIdleTimeoutMs = 600000,
  [int]$DbMaxLifetimeMs = 1800000,
  [switch]$Force,
  [switch]$UseDockerK6,
  [switch]$SkipJdkPreflight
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

if ($OperationsLimit -le 0) {
  throw "OperationsLimit must be greater than zero."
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

function Assert-NewFiles {
  param(
    [string[]]$Paths
  )

  foreach ($path in $Paths) {
    Assert-NewFile -Path $path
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

function Invoke-K6Run {
  param(
    [string[]]$ArgumentList,
    [string]$SummaryPath,
    [string]$ConsoleOutputPath
  )

  $effectiveArgs = @($ArgumentList)
  if (![string]::IsNullOrWhiteSpace($ConsoleOutputPath)) {
    $effectiveArgs += @("-ConsoleOutputPath", $ConsoleOutputPath)
  }

  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "run-k6.ps1") @effectiveArgs | Out-Host
  $exitCode = $LASTEXITCODE
  $global:LASTEXITCODE = 0
  if ($exitCode -eq 0) {
    return $exitCode
  }

  if ($exitCode -eq 99 -and (Test-Path -LiteralPath $SummaryPath)) {
    return $exitCode
  }

  throw "run-k6.ps1 failed with exit code $exitCode"
}

function ConvertTo-RelativePath {
  param([string]$Path)

  $fullRoot = [System.IO.Path]::GetFullPath($root)
  $fullPath = [System.IO.Path]::GetFullPath($Path)

  if (!$fullRoot.EndsWith([System.IO.Path]::DirectorySeparatorChar) -and !$fullRoot.EndsWith([System.IO.Path]::AltDirectorySeparatorChar)) {
    $fullRoot = "$fullRoot$([System.IO.Path]::DirectorySeparatorChar)"
  }

  $rootUri = New-Object System.Uri($fullRoot)
  $pathUri = New-Object System.Uri($fullPath)
  $relativePath = [System.Uri]::UnescapeDataString($rootUri.MakeRelativeUri($pathUri).ToString())
  return $relativePath.Replace("\", "/")
}

function ConvertTo-SafeJvmArg {
  param([string]$Value)

  $safeValue = $Value
  if ($safeValue -match "(?i)(password|passwd|pwd|secret|token|apikey|api_key|credential|credentials)=") {
    $safeValue = $safeValue -replace "(?i)(=).*", "=[REDACTED]"
  }

  $rootPattern = [regex]::Escape($root.Replace("\", "/"))
  return ($safeValue.Replace("\", "/") -replace $rootPattern, "<repo>")
}

function Sanitize-LogFile {
  param([string]$Path)

  if (!(Test-Path -LiteralPath $Path)) {
    return
  }

  $content = Get-Content -Raw -LiteralPath $Path
  if ($null -eq $content) {
    return
  }

  $escapedRoot = [regex]::Escape($root)
  $escapedRootUnix = [regex]::Escape($root.Replace("\", "/"))
  $escapedUserProfile = [regex]::Escape($env:USERPROFILE)
  $escapedUserProfileUnix = [regex]::Escape($env:USERPROFILE.Replace("\", "/"))
  $escapedUserName = [regex]::Escape($env:USERNAME)
  $escapedTempAlias = [regex]::Escape("<user-home>\AppData\Local\Temp")
  $escapedTempAliasUnix = [regex]::Escape("<user-home>/AppData/Local/Temp")
  $machineName = [regex]::Escape($env:COMPUTERNAME)
  $ansiEscapePattern = "$([char]27)\[[0-9;]*m"
  $sanitized = $content `
    -replace $escapedRoot, "<repo>" `
    -replace $escapedRootUnix, "<repo>" `
    -replace $escapedUserProfile, "<user-home>" `
    -replace $escapedUserProfileUnix, "<user-home>" `
    -replace $escapedUserName, "<user>" `
    -replace $machineName, "<host>" `
    -replace $escapedTempAlias, "<temp>" `
    -replace $escapedTempAliasUnix, "<temp>" `
    -replace $ansiEscapePattern, ""
  $sanitized = (($sanitized -split "\r?\n") | ForEach-Object { $_.TrimEnd() }) -join [Environment]::NewLine

  Set-Content -LiteralPath $Path -Value $sanitized.TrimEnd() -NoNewline
}

function Sanitize-LogFiles {
  param([string[]]$Paths)

  foreach ($path in $Paths) {
    Sanitize-LogFile -Path $path
  }
}

function Invoke-WarmUpRequest {
  param(
    [string]$RuntimeName,
    [int]$Port
  )

  $warmUpUrl = "http://localhost:$Port/shipments/TRK-00000001"

  try {
    $response = Invoke-WebRequest -UseBasicParsing -Uri $warmUpUrl -TimeoutSec 10
  } catch {
    $message = $_.Exception.Message
    if ($null -ne $_.Exception.Response -and $null -ne $_.Exception.Response.StatusCode) {
      $message = "HTTP status $([int]$_.Exception.Response.StatusCode)"
    }
    throw "$RuntimeName warm-up request failed for $warmUpUrl. Last observed: $message"
  }

  if ($response.StatusCode -ne 200) {
    throw "$RuntimeName warm-up request failed for $warmUpUrl. Expected HTTP 200, got HTTP $($response.StatusCode)."
  }
}

function New-TempOutputPath {
  param([string]$FinalPath)

  $directory = Split-Path -Parent $FinalPath
  $leaf = Split-Path -Leaf $FinalPath
  $token = [Guid]::NewGuid().ToString("N")
  return Join-Path $directory ".$leaf.$PID.$token.tmp"
}

function Remove-TempOutputs {
  param([string[]]$Paths)

  foreach ($path in $Paths) {
    if (![string]::IsNullOrWhiteSpace($path) -and (Test-Path -LiteralPath $path)) {
      Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    }
  }
}

function Publish-OutputBundle {
  param(
    [hashtable]$TempPaths,
    [hashtable]$FinalPaths
  )

  $publishOrder = @("warmupK6", "warmupK6Console", "postgresReset", "k6", "k6Console", "postgresStats", "metadata")
  $backupPaths = @{}
  $publishedKeys = @()

  try {
    foreach ($key in $publishOrder) {
      if (Test-Path -LiteralPath $FinalPaths[$key]) {
        $backupPath = New-TempOutputPath "$($FinalPaths[$key]).backup"
        Copy-Item -LiteralPath $FinalPaths[$key] -Destination $backupPath -Force
        $backupPaths[$key] = $backupPath
      }
    }

    foreach ($key in $publishOrder) {
      Move-Item -LiteralPath $TempPaths[$key] -Destination $FinalPaths[$key] -Force
      $publishedKeys += $key
    }

    Remove-TempOutputs -Paths @($backupPaths.Values)
  } catch {
    foreach ($key in $publishOrder) {
      if ($backupPaths.ContainsKey($key)) {
        Copy-Item -LiteralPath $backupPaths[$key] -Destination $FinalPaths[$key] -Force
      } elseif (($publishedKeys -contains $key) -and (Test-Path -LiteralPath $FinalPaths[$key])) {
        Remove-Item -LiteralPath $FinalPaths[$key] -Force -ErrorAction SilentlyContinue
      }
    }

    Remove-TempOutputs -Paths @($backupPaths.Values)
    throw
  }
}

New-Item -ItemType Directory -Force -Path $rawOutputDir | Out-Null

$selectedRuntimes = if ($Runtime -eq "all") {
  @($runtimePorts.Keys)
} else {
  @($Runtime)
}

if (!$Force) {
  $preflightPaths = @()
  foreach ($runtimeName in $selectedRuntimes) {
    $runtimeLogPrefix = Join-Path $rawOutputDir "$DateStamp-$runtimeName-phase4-$Dataset-$Scenario"
    $preflightPaths += "$runtimeLogPrefix-runtime-gc.log"
    $preflightPaths += "$runtimeLogPrefix-runtime-out.log"
    $preflightPaths += "$runtimeLogPrefix-runtime-err.log"

    foreach ($vus in $VuLevels) {
      for ($run = 1; $run -le $Runs; $run++) {
        $prefix = "$DateStamp-$runtimeName-phase4-$Dataset-$Scenario-vu-$vus-run-$run"
        $preflightPaths += Join-Path $rawOutputDir "$prefix-warmup-k6.json"
        $preflightPaths += Join-Path $rawOutputDir "$prefix-warmup-k6-console.log"
        $preflightPaths += Join-Path $rawOutputDir "$prefix-k6.json"
        $preflightPaths += Join-Path $rawOutputDir "$prefix-k6-console.log"
        $preflightPaths += Join-Path $rawOutputDir "$prefix-metadata.json"
        $preflightPaths += Join-Path $rawOutputDir "$prefix-postgres-stats.txt"
        $preflightPaths += Join-Path $rawOutputDir "$prefix-postgres-reset.txt"
      }
    }
  }

  Assert-NewFiles -Paths $preflightPaths
}

if (!$SkipJdkPreflight -and ($Runtime -eq "all" -or $Runtime -eq "payara-micro")) {
  $preflightJvmArgsJson = ConvertTo-Json -InputObject $JvmArgs -Compress
  $preflightJvmArgsBase64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($preflightJvmArgsJson))
  $jdkPreflightArgs = @(
    "-DateStamp",
    $DateStamp,
    "-Dataset",
    $Dataset,
    "-Scenario",
    $Scenario,
    "-JvmArgsBase64",
    $preflightJvmArgsBase64
  )
  if ($Force) {
    $jdkPreflightArgs += "-Force"
  }

  Invoke-Native -FilePath (Join-Path $PSScriptRoot "test-phase4-jdk-preflight.ps1") -ArgumentList $jdkPreflightArgs
}

$environmentJson = & (Join-Path $PSScriptRoot "get-phase4-environment.ps1") `
  -JvmArgs $JvmArgs `
  -DbPoolMax $DbPoolMax `
  -DbPoolMinIdle $DbPoolMinIdle `
  -DbConnectionTimeoutMs $DbConnectionTimeoutMs `
  -DbIdleTimeoutMs $DbIdleTimeoutMs `
  -DbMaxLifetimeMs $DbMaxLifetimeMs
if ($LASTEXITCODE -ne 0) {
  throw "get-phase4-environment.ps1 failed with exit code $LASTEXITCODE"
}
$environment = $environmentJson | ConvertFrom-Json

$poolSettings = [pscustomobject]@{
  maximumPoolSize = $DbPoolMax
  minimumIdle = $DbPoolMinIdle
  connectionTimeoutMs = $DbConnectionTimeoutMs
  idleTimeoutMs = $DbIdleTimeoutMs
  maxLifetimeMs = $DbMaxLifetimeMs
}

foreach ($runtimeName in $selectedRuntimes) {
  $port = $runtimePorts[$runtimeName]
  $baseUrl = if ($UseDockerK6) { "http://host.docker.internal:$port" } else { "http://localhost:$port" }
  $runtimePrefix = "$DateStamp-$runtimeName-phase4-$Dataset-$Scenario"
  if ($Force) {
    $runtimePrefix = "$runtimePrefix-force-$PID-$([Guid]::NewGuid().ToString("N"))"
  }

  $runtimeLogPrefix = Join-Path $rawOutputDir $runtimePrefix
  $gcLogPath = "$runtimeLogPrefix-runtime-gc.log"
  $runtimeOutPath = "$runtimeLogPrefix-runtime-out.log"
  $runtimeErrPath = "$runtimeLogPrefix-runtime-err.log"

  if (!$Force) {
    Assert-NewFile -Path $gcLogPath
    Assert-NewFile -Path $runtimeOutPath
    Assert-NewFile -Path $runtimeErrPath
  }

  Invoke-Native -FilePath (Join-Path $PSScriptRoot "init-db.ps1") -ArgumentList @("-Dataset", $Dataset)

  $gcLogPathForJvm = $gcLogPath.Replace("\", "/")
  $runtimeJvmArgs = @($JvmArgs) + @("-Xlog:gc*:file=$($gcLogPathForJvm):time,uptime,level,tags")
  $metadataJvmArgs = @($runtimeJvmArgs | ForEach-Object { ConvertTo-SafeJvmArg ([string]$_) })
  $jvmArgsJson = ConvertTo-Json -InputObject $runtimeJvmArgs -Compress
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
      $jvmArgsBase64,
      "-DbPoolMax",
      "$DbPoolMax",
      "-DbPoolMinIdle",
      "$DbPoolMinIdle",
      "-DbConnectionTimeoutMs",
      "$DbConnectionTimeoutMs",
      "-DbIdleTimeoutMs",
      "$DbIdleTimeoutMs",
      "-DbMaxLifetimeMs",
      "$DbMaxLifetimeMs"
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
        $prefix = "$DateStamp-$runtimeName-phase4-$Dataset-$Scenario-vu-$vus-run-$run"
        $warmupK6Path = Join-Path $rawOutputDir "$prefix-warmup-k6.json"
        $warmupK6ConsolePath = Join-Path $rawOutputDir "$prefix-warmup-k6-console.log"
        $measuredK6Path = Join-Path $rawOutputDir "$prefix-k6.json"
        $measuredK6ConsolePath = Join-Path $rawOutputDir "$prefix-k6-console.log"
        $metadataPath = Join-Path $rawOutputDir "$prefix-metadata.json"
        $postgresStatsPath = Join-Path $rawOutputDir "$prefix-postgres-stats.txt"
        $postgresResetPath = Join-Path $rawOutputDir "$prefix-postgres-reset.txt"
        $finalPaths = @{
          warmupK6 = $warmupK6Path
          warmupK6Console = $warmupK6ConsolePath
          k6 = $measuredK6Path
          k6Console = $measuredK6ConsolePath
          metadata = $metadataPath
          postgresStats = $postgresStatsPath
          postgresReset = $postgresResetPath
        }

        if (!$Force) {
          Assert-NewFiles -Paths @($warmupK6Path, $warmupK6ConsolePath, $measuredK6Path, $measuredK6ConsolePath, $metadataPath, $postgresStatsPath, $postgresResetPath)
        }

        $tempPaths = @{
          warmupK6 = New-TempOutputPath $warmupK6Path
          warmupK6Console = New-TempOutputPath $warmupK6ConsolePath
          k6 = New-TempOutputPath $measuredK6Path
          k6Console = New-TempOutputPath $measuredK6ConsolePath
          metadata = New-TempOutputPath $metadataPath
          postgresStats = New-TempOutputPath $postgresStatsPath
          postgresReset = New-TempOutputPath $postgresResetPath
        }

        try {
          Invoke-Native -FilePath (Join-Path $PSScriptRoot "init-db.ps1") -ArgumentList @("-Dataset", $Dataset)
          Invoke-WarmUpRequest -RuntimeName $runtimeName -Port $port

          $warmupArgs = @(
            "-Scenario",
            $Scenario,
            "-BaseUrl",
            $baseUrl,
            "-SummaryPath",
            $tempPaths.warmupK6,
            "-OperationsLimit",
            "$OperationsLimit",
            "-Vus",
            "$vus",
            "-Duration",
            $WarmupDuration
          )
          if ($UseDockerK6) {
            $warmupArgs += "-UseDocker"
          }

          $warmupStartedAt = (Get-Date).ToUniversalTime().ToString("o")
          $warmupK6ExitCode = Invoke-K6Run -ArgumentList $warmupArgs -SummaryPath $tempPaths.warmupK6 -ConsoleOutputPath $tempPaths.warmupK6Console
          $warmupFinishedAt = (Get-Date).ToUniversalTime().ToString("o")

          Invoke-Native -FilePath (Join-Path $PSScriptRoot "capture-postgres-stats.ps1") -ArgumentList @(
            "-OutputPath",
            $tempPaths.postgresReset,
            "-Reset",
            "-Strict"
          )

          $rssBeforeJson = & (Join-Path $PSScriptRoot "capture-runtime-rss.ps1") `
            -RootProcessId $runtimeProcess.Id `
            -Runtime $runtimeName `
            -Port $port
          if ($LASTEXITCODE -ne 0) {
            throw "capture-runtime-rss.ps1 failed before measured k6 with exit code $LASTEXITCODE"
          }
          $rssBefore = $rssBeforeJson | ConvertFrom-Json

          $measuredArgs = @(
            "-Scenario",
            $Scenario,
            "-BaseUrl",
            $baseUrl,
            "-SummaryPath",
            $tempPaths.k6,
            "-OperationsLimit",
            "$OperationsLimit",
            "-Vus",
            "$vus",
            "-Duration",
            $Duration
          )
          if ($UseDockerK6) {
            $measuredArgs += "-UseDocker"
          }

          $k6StartedAt = (Get-Date).ToUniversalTime().ToString("o")
          $k6ExitCode = Invoke-K6Run -ArgumentList $measuredArgs -SummaryPath $tempPaths.k6 -ConsoleOutputPath $tempPaths.k6Console
          $k6FinishedAt = (Get-Date).ToUniversalTime().ToString("o")

          $rssAfterJson = & (Join-Path $PSScriptRoot "capture-runtime-rss.ps1") `
            -RootProcessId $runtimeProcess.Id `
            -Runtime $runtimeName `
            -Port $port
          if ($LASTEXITCODE -ne 0) {
            throw "capture-runtime-rss.ps1 failed after measured k6 with exit code $LASTEXITCODE"
          }
          $rssAfter = $rssAfterJson | ConvertFrom-Json

          Invoke-Native -FilePath (Join-Path $PSScriptRoot "capture-postgres-stats.ps1") -ArgumentList @(
            "-OutputPath",
            $tempPaths.postgresStats,
            "-Strict"
          )

          [pscustomobject]@{
            phase = "phase4"
            runtime = $runtimeName
            port = $port
            dataset = $Dataset
            scenario = $Scenario
            vus = $vus
            run = $run
            warmupDuration = $WarmupDuration
            duration = $Duration
            operationsLimit = $OperationsLimit
            jvmArgs = $metadataJvmArgs
            poolSettings = $poolSettings
            environment = $environment
            warmupK6Path = ConvertTo-RelativePath $warmupK6Path
            warmupK6ConsolePath = ConvertTo-RelativePath $warmupK6ConsolePath
            k6Path = ConvertTo-RelativePath $measuredK6Path
            k6ConsolePath = ConvertTo-RelativePath $measuredK6ConsolePath
            postgresResetPath = ConvertTo-RelativePath $postgresResetPath
            postgresStatsPath = ConvertTo-RelativePath $postgresStatsPath
            gcLogPath = ConvertTo-RelativePath $gcLogPath
            runtimeStdoutPath = ConvertTo-RelativePath $runtimeOutPath
            runtimeStderrPath = ConvertTo-RelativePath $runtimeErrPath
            baseUrl = $baseUrl
            useDockerK6 = [bool]$UseDockerK6
            warmupStartedAt = $warmupStartedAt
            warmupFinishedAt = $warmupFinishedAt
            warmupK6ExitCode = $warmupK6ExitCode
            k6StartedAt = $k6StartedAt
            k6FinishedAt = $k6FinishedAt
            k6ExitCode = $k6ExitCode
            rssBefore = $rssBefore
            rssAfter = $rssAfter
            measuredAt = (Get-Date).ToUniversalTime().ToString("o")
          } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $tempPaths.metadata

          Publish-OutputBundle -TempPaths $tempPaths -FinalPaths $finalPaths
        } catch {
          Remove-TempOutputs -Paths @($tempPaths.Values)
          throw
        }
      }
    }
  } finally {
    Stop-ProcessTree -RootProcessId $runtimeProcess.Id
    Sanitize-LogFiles -Paths @($gcLogPath, $runtimeOutPath, $runtimeErrPath)
  }
}
