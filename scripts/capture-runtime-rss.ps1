param(
  [int]$RootProcessId,
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime,
  [int]$Port
)

$ErrorActionPreference = "Stop"

$rootProcess = Get-Process -Id $RootProcessId -ErrorAction SilentlyContinue
if (!$rootProcess) {
  throw "Root process $RootProcessId was not found."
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

$javaProcesses = Get-DescendantProcesses -ParentProcessId $RootProcessId |
  Where-Object { $_.Name -ieq "java.exe" -or $_.Name -ieq "java" }

$rssBytes = 0
$processes = @()

foreach ($javaProcess in $javaProcesses) {
  $liveProcess = Get-Process -Id $javaProcess.ProcessId -ErrorAction SilentlyContinue
  if ($liveProcess) {
    $rssBytes += $liveProcess.WorkingSet64
    $processes += [pscustomobject]@{
      processId = $liveProcess.Id
      processName = $liveProcess.ProcessName
      rssMb = [math]::Round($liveProcess.WorkingSet64 / 1MB, 1)
    }
  }
}

if (@($processes).Count -eq 0) {
  throw "No live Java descendant processes found for root process $RootProcessId."
}

[pscustomobject]@{
  runtime = $Runtime
  port = $Port
  rootProcessId = $RootProcessId
  javaProcessCount = @($processes).Count
  rssMb = [math]::Round($rssBytes / 1MB, 1)
  sampledAt = (Get-Date).ToUniversalTime().ToString("o")
  processes = $processes
} | ConvertTo-Json -Depth 5
