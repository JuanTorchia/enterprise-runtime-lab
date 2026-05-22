param(
  [string]$Pattern = "shared\report\raw\2026-05-22-*-large-realistic-operational-day-vu-*-run-*-metadata.json"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$fullPatternPath = if ([System.IO.Path]::IsPathRooted($Pattern)) {
  $Pattern
} else {
  Join-Path $root $Pattern
}

$patternDirectory = Split-Path -Parent $fullPatternPath
if (!(Test-Path -LiteralPath $patternDirectory -PathType Container)) {
  throw "Phase 3 raw directory does not exist: $patternDirectory"
}

$files = Get-ChildItem -Path $fullPatternPath | Sort-Object Name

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

function Get-RequiredValue {
  param(
    $Object,
    [string]$FieldPath,
    [string]$SourcePath
  )

  $current = $Object
  foreach ($field in ($FieldPath -split "\.")) {
    if ($null -eq $current) {
      throw "Missing required field '$FieldPath' in '$SourcePath'."
    }

    $property = $current.PSObject.Properties[$field]
    if ($null -eq $property -or $null -eq $property.Value) {
      throw "Missing required field '$FieldPath' in '$SourcePath'."
    }

    $current = $property.Value
  }

  return $current
}

function Get-RequiredString {
  param(
    $Object,
    [string]$FieldPath,
    [string]$SourcePath
  )

  $value = Get-RequiredValue -Object $Object -FieldPath $FieldPath -SourcePath $SourcePath
  if ([string]::IsNullOrWhiteSpace([string]$value)) {
    throw "Missing required field '$FieldPath' in '$SourcePath'."
  }

  return [string]$value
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
  $runtime = Get-RequiredString -Object $metadata -FieldPath "runtime" -SourcePath $file.FullName
  $vus = Get-RequiredValue -Object $metadata -FieldPath "vus" -SourcePath $file.FullName
  $run = Get-RequiredValue -Object $metadata -FieldPath "run" -SourcePath $file.FullName
  $k6Path = Resolve-RepoPath (Get-RequiredString -Object $metadata -FieldPath "k6Path" -SourcePath $file.FullName)
  $rssBeforeMb = Get-RequiredValue -Object $metadata -FieldPath "rssBefore.rssMb" -SourcePath $file.FullName
  $rssAfterMb = Get-RequiredValue -Object $metadata -FieldPath "rssAfter.rssMb" -SourcePath $file.FullName
  $k6 = Get-Content -Raw -LiteralPath $k6Path | ConvertFrom-Json
  $httpFailed = Get-RequiredValue -Object $k6 -FieldPath "metrics.http_req_failed" -SourcePath $k6Path

  [pscustomobject]@{
    runtime = $runtime
    vus = [int]$vus
    run = [int]$run
    p50 = [double](Get-RequiredValue -Object $k6 -FieldPath "metrics.http_req_duration.med" -SourcePath $k6Path)
    p95 = [double](Get-RequiredValue -Object $k6 -FieldPath "metrics.http_req_duration.p(95)" -SourcePath $k6Path)
    p99 = [double](Get-RequiredValue -Object $k6 -FieldPath "metrics.http_req_duration.p(99)" -SourcePath $k6Path)
    rps = [double](Get-RequiredValue -Object $k6 -FieldPath "metrics.http_reqs.rate" -SourcePath $k6Path)
    errorRate = (FailedRate $httpFailed) * 100
    checkFailures = [int](Get-RequiredValue -Object $k6 -FieldPath "metrics.checks.fails" -SourcePath $k6Path)
    rssBeforeMb = [double]$rssBeforeMb
    rssAfterMb = [double]$rssAfterMb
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
