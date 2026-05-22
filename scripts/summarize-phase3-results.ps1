param(
  [string]$Pattern = "shared\report\raw\2026-05-22-*-large-realistic-operational-day-vu-*-run-*-metadata.json"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$files = Get-ChildItem -Path (Join-Path $root $Pattern) -ErrorAction SilentlyContinue | Sort-Object Name

function Median {
  param([double[]]$Values)

  if ($null -eq $Values -or $Values.Count -eq 0) {
    return $null
  }

  $sorted = $Values | Sort-Object
  $middle = [math]::Floor($sorted.Count / 2)
  if ($sorted.Count % 2 -eq 1) {
    return $sorted[$middle]
  }

  return ($sorted[$middle - 1] + $sorted[$middle]) / 2
}

function FailedRate {
  param($Metric)

  if ($null -ne $Metric -and $null -ne $Metric.rate) {
    return [double]$Metric.rate
  }
  if ($null -ne $Metric -and $null -ne $Metric.value) {
    return [double]$Metric.value
  }
  return 0
}

function Resolve-RepoPath {
  param([string]$Path)

  if ([string]::IsNullOrWhiteSpace($Path)) {
    return $Path
  }

  if ([System.IO.Path]::IsPathRooted($Path)) {
    return $Path
  }

  $relativePath = $Path -replace "^\.[\\/]", ""
  return Join-Path $root $relativePath
}

$records = foreach ($file in $files) {
  $metadata = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Json
  $k6Path = Resolve-RepoPath $metadata.k6Path
  $k6 = Get-Content -Raw -LiteralPath $k6Path | ConvertFrom-Json

  [pscustomobject]@{
    runtime = $metadata.runtime
    vus = [int]$metadata.vus
    run = [int]$metadata.run
    p50 = [double]$k6.metrics.http_req_duration.med
    p95 = [double]$k6.metrics.http_req_duration.'p(95)'
    p99 = [double]$k6.metrics.http_req_duration.'p(99)'
    rps = [double]$k6.metrics.http_reqs.rate
    errorRate = (FailedRate $k6.metrics.http_req_failed) * 100
    checkFailures = [int]$k6.metrics.checks.fails
    rssBeforeMb = [double]$metadata.rssBefore.rssMb
    rssAfterMb = [double]$metadata.rssAfter.rssMb
  }
}

$groups = $records | Group-Object runtime, vus

$rows = foreach ($group in $groups) {
  $items = @($group.Group)
  $first = $items[0]

  [pscustomobject]@{
    runtime = $first.runtime
    vus = $first.vus
    runs = $items.Count
    medianP50 = [math]::Round((Median ([double[]]$items.p50)), 2)
    medianP95 = [math]::Round((Median ([double[]]$items.p95)), 2)
    medianP99 = [math]::Round((Median ([double[]]$items.p99)), 2)
    medianRps = [math]::Round((Median ([double[]]$items.rps)), 2)
    worstErrorRate = [math]::Round((($items | Measure-Object errorRate -Maximum).Maximum), 2)
    checkFailures = [int](($items | Measure-Object checkFailures -Sum).Sum)
    medianRssBeforeMb = [math]::Round((Median ([double[]]$items.rssBeforeMb)), 1)
    medianRssAfterMb = [math]::Round((Median ([double[]]$items.rssAfterMb)), 1)
  }
}

$rows |
  Sort-Object runtime, vus |
  Format-Table `
    runtime,
    vus,
    runs,
    medianP50,
    medianP95,
    medianP99,
    medianRps,
    worstErrorRate,
    checkFailures,
    medianRssBeforeMb,
    medianRssAfterMb `
    -AutoSize
