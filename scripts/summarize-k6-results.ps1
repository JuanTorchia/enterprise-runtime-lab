param(
  [string]$Pattern = "shared\report\raw\2026-05-21-*-large-realistic-operational-day-run-*.json"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$files = Get-ChildItem -Path (Join-Path $root $Pattern) | Sort-Object Name

$rows = foreach ($file in $files) {
  $json = Get-Content -Raw $file.FullName | ConvertFrom-Json
  $duration = $json.metrics.http_req_duration
  $failedRate = if ($null -ne $json.metrics.http_req_failed.rate) {
    $json.metrics.http_req_failed.rate
  } elseif ($null -ne $json.metrics.http_req_failed.value) {
    $json.metrics.http_req_failed.value
  } else {
    0
  }

  [pscustomobject]@{
    file = $file.Name
    p50 = [math]::Round($duration.med, 2)
    p95 = [math]::Round($duration.'p(95)', 2)
    p99 = [math]::Round($duration.'p(99)', 2)
    rps = [math]::Round($json.metrics.http_reqs.rate, 2)
    errorRate = [math]::Round($failedRate * 100, 2)
    checkFails = $json.metrics.checks.fails
  }
}

$rows | Format-Table -AutoSize
