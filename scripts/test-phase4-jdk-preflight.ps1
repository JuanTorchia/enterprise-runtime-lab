param(
  [string]$DateStamp = "2026-05-22",
  [string]$Dataset = "large",
  [string]$Scenario = "realistic-operational-day",
  [int]$Port = 18082,
  [string[]]$JvmArgs = @("-Xms512m", "-Xmx512m"),
  [switch]$Force
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$rawOutputDir = Join-Path $root "shared\report\raw"
New-Item -ItemType Directory -Force -Path $rawOutputDir | Out-Null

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

  Get-DescendantProcesses -ParentProcessId $RootProcessId |
    Sort-Object ProcessId -Descending |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Stop-Process -Id $RootProcessId -Force -ErrorAction SilentlyContinue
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

  $stderr = if (Test-Path -LiteralPath $stderrPath) {
    Get-Content -Raw -LiteralPath $stderrPath
  } else {
    ""
  }
  $unsupportedPattern = "unsupported JDK|unsupported Java|not supported"
  $unsupportedJdkDetected = $stderr -match $unsupportedPattern

  [pscustomobject]@{
    runtime = "payara-micro"
    port = $Port
    dataset = $Dataset
    scenario = $Scenario
    jvmArgs = $allJvmArgs
    unsupportedJdkDetected = [bool]$unsupportedJdkDetected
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
