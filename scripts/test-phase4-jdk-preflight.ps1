param(
  [string]$DateStamp = "2026-05-22",
  [string]$Dataset = "large",
  [string]$Scenario = "realistic-operational-day",
  [int]$Port = 18082,
  [string[]]$JvmArgs = @("-Xms512m", "-Xmx512m"),
  [string]$JvmArgsBase64 = "",
  [switch]$Force
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$rawOutputDir = Join-Path $root "shared\report\raw"
New-Item -ItemType Directory -Force -Path $rawOutputDir | Out-Null

if (![string]::IsNullOrWhiteSpace($JvmArgsBase64)) {
  $jvmArgsJson = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($JvmArgsBase64))
  $decodedJvmArgsJson = ConvertFrom-Json -InputObject $jvmArgsJson
  $JvmArgs = @($decodedJvmArgsJson | ForEach-Object { [string]$_ })
}

$prefix = "$DateStamp-phase4-payara-jdk-preflight-$Dataset-$Scenario"
$stdoutPath = Join-Path $rawOutputDir "$prefix-runtime-out.log"
$stderrPath = Join-Path $rawOutputDir "$prefix-runtime-err.log"
$gcPath = Join-Path $rawOutputDir "$prefix-runtime-gc.log"
$metadataPath = Join-Path $rawOutputDir "$prefix-metadata.json"
$outputPaths = @($stdoutPath, $stderrPath, $gcPath, $metadataPath)

foreach ($path in $outputPaths) {
  if ((Test-Path -LiteralPath $path) -and !$Force) {
    throw "Output already exists: $path. Use -Force to overwrite intentionally."
  }
}

if ($Force) {
  foreach ($path in $outputPaths) {
    if (Test-Path -LiteralPath $path) {
      Remove-Item -LiteralPath $path -Force
    }
  }
}

function Get-DescendantProcesses {
  param([int]$ParentProcessId)

  $allProcesses = @(Get-CimInstance Win32_Process)
  $pending = @($ParentProcessId)
  $descendants = @()

  while ($pending.Count -gt 0) {
    $current = $pending[0]
    if ($pending.Count -eq 1) {
      $pending = @()
    } else {
      $pending = @($pending[1..($pending.Count - 1)])
    }

    foreach ($child in @($allProcesses | Where-Object { $_.ParentProcessId -eq $current })) {
      $descendants += $child
      $pending += $child.ProcessId
    }
  }

  return $descendants
}

function Stop-ProcessTree {
  param([int]$RootProcessId)

  $processIds = @(
    Get-DescendantProcesses -ParentProcessId $RootProcessId |
      Sort-Object ProcessId -Descending |
      ForEach-Object { [int]$_.ProcessId }
  ) + @($RootProcessId)

  foreach ($processId in $processIds | Select-Object -Unique) {
    Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
  }

  foreach ($processId in $processIds | Select-Object -Unique) {
    try {
      Wait-Process -Id $processId -Timeout 10 -ErrorAction Stop
    } catch {
      if (Get-Process -Id $processId -ErrorAction SilentlyContinue) {
        throw "Process $processId did not exit after stop request."
      }
    }
  }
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
  $escapedUserProfile = [regex]::Escape($env:USERPROFILE)
  $machineName = [regex]::Escape($env:COMPUTERNAME)
  $ansiEscapePattern = "$([char]27)\[[0-9;]*m"
  $sanitized = $content `
    -replace $escapedRoot, "<repo>" `
    -replace $escapedUserProfile, "<user-home>" `
    -replace $machineName, "<host>" `
    -replace "<user-home>\\AppData\\Local\\Temp", "<temp>" `
    -replace $ansiEscapePattern, ""
  $sanitized = (($sanitized -split "\r?\n") | ForEach-Object { $_.TrimEnd() }) -join [Environment]::NewLine

  Set-Content -LiteralPath $Path -Value $sanitized.TrimEnd() -NoNewline
}

function Sanitize-LogFiles {
  foreach ($path in @($stdoutPath, $stderrPath, $gcPath)) {
    Sanitize-LogFile -Path $path
  }
}

function Get-JdkUnsupportedWarning {
  param([string]$Content)

  $warning = ($Content -split "\r?\n") |
    Select-String -Pattern "unsupported (JDK|Java)( runtime)? version|JDK version.*unsupported|Java version.*unsupported" |
    Select-Object -First 1

  if ($null -eq $warning) {
    return ""
  }

  return [string]$warning.Line
}

function Get-LivePayaraProcessIds {
  $javaProcesses = @(Get-CimInstance Win32_Process | Where-Object {
      ($_.Name -ieq "java.exe" -or $_.Name -ieq "java") -and
      $_.CommandLine -like "*payara-micro*"
    })

  return @($javaProcesses | ForEach-Object { [int]$_.ProcessId })
}

function Assert-NoPayaraProcesses {
  $liveProcessIds = @(Get-LivePayaraProcessIds)
  if ($liveProcessIds.Count -gt 0) {
    throw "Payara process(es) still running after preflight stop: $($liveProcessIds -join ', ')"
  }
}

function Wait-Ready {
  param(
    [int]$Port,
    [System.Diagnostics.Process]$Process,
    [int]$TimeoutSeconds = 120
  )

  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  $readyUrl = "http://localhost:$Port/ready"

  while ((Get-Date) -lt $deadline) {
    $Process.Refresh()
    if ($Process.HasExited) {
      throw "Payara exited before readiness. Exit code: $($Process.ExitCode)"
    }

    try {
      $response = Invoke-WebRequest -UseBasicParsing -Uri $readyUrl -TimeoutSec 2
      if ($response.StatusCode -eq 200) {
        return
      }
    } catch {
    }

    Start-Sleep -Milliseconds 250
  }

  throw "Payara did not become ready on $readyUrl within $TimeoutSeconds seconds."
}

function ConvertTo-RelativePath {
  param([string]$Path)

  $fullRoot = [System.IO.Path]::GetFullPath($root)
  $fullPath = [System.IO.Path]::GetFullPath($Path)
  if (!$fullRoot.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
    $fullRoot = "$fullRoot$([System.IO.Path]::DirectorySeparatorChar)"
  }

  $rootUri = New-Object System.Uri($fullRoot)
  $pathUri = New-Object System.Uri($fullPath)
  return [System.Uri]::UnescapeDataString($rootUri.MakeRelativeUri($pathUri).ToString()).Replace("\", "/")
}

function ConvertTo-PowerShellSingleQuotedString {
  param([string]$Value)

  return "'$($Value.Replace("'", "''"))'"
}

function Write-Metadata {
  param(
    [string]$StartupError = "",
    [System.Nullable[int]]$ExitCode = $null
  )

  Sanitize-LogFiles

  $stderr = if (Test-Path -LiteralPath $stderrPath) {
    Get-Content -Raw -LiteralPath $stderrPath
  } else {
    ""
  }
  $unsupportedJdkWarning = Get-JdkUnsupportedWarning -Content $stderr
  $unsupportedJdkDetected = ![string]::IsNullOrWhiteSpace($unsupportedJdkWarning)

  [pscustomobject]@{
    runtime = "payara-micro"
    port = $Port
    dataset = $Dataset
    scenario = $Scenario
    jvmArgs = $allJvmArgs
    unsupportedJdkDetected = [bool]$unsupportedJdkDetected
    unsupportedJdkWarning = $unsupportedJdkWarning
    startupError = $StartupError
    exitCode = $ExitCode
    runtimeStdoutPath = ConvertTo-RelativePath $stdoutPath
    runtimeStderrPath = ConvertTo-RelativePath $stderrPath
    gcLogPath = ConvertTo-RelativePath $gcPath
    checkedAt = (Get-Date).ToUniversalTime().ToString("o")
  } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $metadataPath

  return [bool]$unsupportedJdkDetected
}

& "$PSScriptRoot\init-db.ps1" -Dataset small
if ($LASTEXITCODE -ne 0) {
  throw "init-db preflight failed."
}

$gcJvmArg = "-Xlog:gc*:file=$(ConvertTo-RelativePath $gcPath):time,uptime,level,tags"
$allJvmArgs = @($JvmArgs) + @($gcJvmArg)

$runner = Join-Path $root "scripts\run-packaged-app.ps1"
$quotedRunner = ConvertTo-PowerShellSingleQuotedString $runner
$quotedJvmArgs = @($allJvmArgs | ForEach-Object { ConvertTo-PowerShellSingleQuotedString $_ }) -join ", "
$encodedCommandText = "& $quotedRunner -Runtime payara-micro -Port $Port -JvmArgs @($quotedJvmArgs)"
$encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($encodedCommandText))
$process = Start-Process -FilePath "powershell" `
  -ArgumentList @(
    "-NoProfile", "-ExecutionPolicy", "Bypass", "-EncodedCommand", $encodedCommand
  ) `
  -WorkingDirectory $root `
  -PassThru `
  -RedirectStandardOutput $stdoutPath `
  -RedirectStandardError $stderrPath `
  -WindowStyle Hidden

$startupError = ""
try {
  Wait-Ready -Port $Port -Process $process
  Start-Sleep -Seconds 2
} catch {
  $startupError = $_.Exception.Message
} finally {
  Stop-ProcessTree -RootProcessId $process.Id
}

Assert-NoPayaraProcesses

$process.Refresh()
$exitCode = $null
if ($process.HasExited) {
  $exitCode = $process.ExitCode
}

$unsupportedJdkDetected = Write-Metadata -StartupError $startupError -ExitCode $exitCode

if ($unsupportedJdkDetected) {
  throw "Payara Micro still reports an unsupported JDK. See $stderrPath"
}

if (![string]::IsNullOrWhiteSpace($startupError)) {
  throw $startupError
}
