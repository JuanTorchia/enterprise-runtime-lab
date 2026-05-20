param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime,
  [int]$Port,
  [int]$TimeoutSeconds = 120,
  [string]$OutputPath = "",
  [switch]$Packaged
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$healthUrl = "http://localhost:$Port/ready"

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

$start = Get-Date
$runner = if ($Packaged) { "scripts\run-packaged-app.ps1" } else { "scripts\run-app.ps1" }
$process = Start-Process -FilePath "powershell" `
  -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $runner, "-Runtime", $Runtime, "-Port", "$Port") `
  -WorkingDirectory $root `
  -PassThru `
  -WindowStyle Hidden

try {
  $deadline = $start.AddSeconds($TimeoutSeconds)
  $lastObserved = "no response observed"
  $ready = $false

  while ((Get-Date) -lt $deadline) {
    try {
      $response = Invoke-WebRequest -UseBasicParsing -Uri $healthUrl -TimeoutSec 2
      if ($response.StatusCode -eq 200) {
        $ready = $true
        break
      }
      $lastObserved = "HTTP status $($response.StatusCode)"
    } catch {
      $lastObserved = $_.Exception.Message
      if ($null -ne $_.Exception.Response -and $null -ne $_.Exception.Response.StatusCode) {
        $lastObserved = "HTTP status $([int]$_.Exception.Response.StatusCode)"
      }
    } finally {
      Start-Sleep -Milliseconds 250
    }
  }

  if (-not $ready) {
    throw "$Runtime did not become ready within $TimeoutSeconds seconds. Last observed: $lastObserved"
  }

  Start-Sleep -Seconds 2
  $elapsed = ((Get-Date) - $start).TotalMilliseconds
  $javaProcesses = Get-DescendantProcesses -ParentProcessId $process.Id |
    Where-Object { $_.Name -ieq "java.exe" -or $_.Name -ieq "java" }

  $rssBytes = 0
  foreach ($javaProcess in $javaProcesses) {
    $liveProcess = Get-Process -Id $javaProcess.ProcessId -ErrorAction SilentlyContinue
    if ($liveProcess) {
      $rssBytes += $liveProcess.WorkingSet64
    }
  }

  $measurement = [pscustomobject]@{
    runtime = $Runtime
    port = $Port
    healthUrl = $healthUrl
    readyAfterMs = [math]::Round($elapsed, 0)
    javaProcessCount = @($javaProcesses).Count
    rssMb = [math]::Round($rssBytes / 1MB, 1)
    measuredAt = (Get-Date).ToUniversalTime().ToString("o")
    note = if ($Packaged) { "Uses prebuilt artifacts via scripts/run-packaged-app.ps1." } else { "Includes scripts/run-app.ps1 startup path for this lab command." }
  }

  if (![string]::IsNullOrWhiteSpace($OutputPath)) {
    $outputDirectory = Split-Path -Parent $OutputPath
    if (![string]::IsNullOrWhiteSpace($outputDirectory)) {
      New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null
    }
    $measurement | ConvertTo-Json | Set-Content -Path $OutputPath
  }

  $measurement | ConvertTo-Json
} finally {
  Stop-ProcessTree -RootProcessId $process.Id
}
